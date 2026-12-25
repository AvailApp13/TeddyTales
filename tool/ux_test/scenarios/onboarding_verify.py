"""Независимая проверка находок области «Первые 10 минут» (06.12).

    UX_TESTER=onboarding-verify python3 tool/ux_test/scenarios/onboarding_verify.py later small zh
    UX_TESTER=onboarding-verify python3 tool/ux_test/scenarios/onboarding_verify.py later small ru
    UX_TESTER=onboarding-verify python3 tool/ux_test/scenarios/onboarding_verify.py named small ru
    UX_TESTER=onboarding-verify python3 tool/ux_test/scenarios/onboarding_verify.py named tablet ru

later — гость, «Позже» в окне имени, пустой код друга, «Сегодня» с рамками
        зон, главный экран, перезагрузка без смены языка (что всплывает снова).
named — гость с именем «Тедди», кадры первых секунд, окна, главный экран
        через 1/3/6 с после окон (кольца), ожидание ~70 с и перезагрузка
        (реплика мишки при возвращении).

Кадры — <UX_OUT>/onboarding/verify/<прогон>_<экран>_<язык>/, журнал run.json.
"""
import json
import os
import re
import sys
import time

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
os.environ.setdefault('UX_TESTER', 'onboarding-verify')
import ux  # noqa: E402

SKIP = ['Пропустить и посмотреть приложение', 'Skip and explore the app', '跳过，先看看应用']
GIVE = ['Дать имя', 'Give a name', '起名字']
LATER = ['Позже', 'Later', '稍后']
NAME = ['Назвать', 'Name', '起名']
FRIEND = ['Тебя пригласил друг?', 'Did a friend invite you?', '是好友邀请你的吗？']
FSKIP = ['Пропустить', 'Skip', '跳过']
CLAIM100 = [re.compile(r'(Получить|Get|领取) \+100')]
CLOSE = ['Закрыть', 'Close', '关闭']
PAW = ['Главная', 'Home', '首页']


class Run:
    def __init__(self, kind, vp, lang):
        self.dir = ux.out('onboarding', 'verify', '%s_%s_%s' % (kind, vp, lang))
        os.makedirs(self.dir, exist_ok=True)
        self.t0 = time.time()
        self.journal = []
        self.n = 0

    def fr(self, u, tag, zones=False, labels=True):
        self.n += 1
        path = os.path.join(self.dir, '%02d_%s.jpg' % (self.n, tag))
        u.shot(path, zones=zones)
        rec = {'t': round(time.time() - self.t0, 2), 'frame': path, 'tag': tag}
        if labels:
            rec['labels'] = [l.replace('\n', ' / ')[:90] for l in u.labels()
                             if not re.match(r'^\d+\n', l)][:40]
        self.journal.append(rec)
        print('%6.2f %s' % (rec['t'], tag), flush=True)
        return path

    def note(self, what, **kw):
        kw.update(t=round(time.time() - self.t0, 2), note=what)
        self.journal.append(kw)
        print('%6.2f NOTE %s %s' % (kw['t'], what, {k: v for k, v in kw.items() if k not in ('t', 'note')}),
              flush=True)

    def save(self):
        with open(os.path.join(self.dir, 'run.json'), 'w', encoding='utf-8') as f:
            json.dump(self.journal, f, ensure_ascii=False, indent=1)


def tap_any(u, variants, timeout=20, role='button', exact=True):
    end = time.time() + timeout
    while time.time() < end:
        n = u.find(variants, exact=exact, role=role)
        if n:
            u.tap_node(n)
            return n
        time.sleep(0.3)
    raise ux.UXError('не нашёл %s; на экране %s' % (variants, u.labels()[:20]))


def first_seconds(u, r, secs=4.0, step=0.4):
    """Кадры сразу после «Пропустить…»."""
    t = time.time()
    i = 0
    while time.time() - t < secs:
        r.fr(u, 'first_%.1fs' % (time.time() - t))
        i += 1
        time.sleep(step)


def onboard_windows(u, r, name, later):
    """Рождение → имя → друг → «Сегодня» → главный экран; снимок каждого окна."""
    u.wait_for(GIVE, timeout=40)
    u.sleep(2.5)
    r.fr(u, 'birth')
    r.fr(u, 'birth_zones', zones=True, labels=False)
    tap_any(u, GIVE)
    u.sleep(1.5)
    r.fr(u, 'name')
    if later:
        tap_any(u, LATER)
    else:
        f = u.fields()
        u.tap_node(f[0])
        u.sleep(0.3)
        u.page.keyboard.type(name, delay=30)
        u.sleep(0.5)
        r.fr(u, 'name_typed')
        tap_any(u, NAME)
    u.sleep(1.5)
    r.note('после имени')
    try:
        u.wait_for(FRIEND, timeout=15)
        has_friend = True
    except ux.UXError:
        has_friend = False
        r.note('окна друга нет')
    if has_friend:
        u.sleep(0.8)
        r.fr(u, 'friend')
        n = u.find(CLAIM100, role='button')
        if n:
            u.tap_node(n)
            u.sleep(1.5)
            r.fr(u, 'friend_claim_empty')
        tap_any(u, FSKIP)
        u.sleep(1.5)
    end = time.time() + 20
    while time.time() < end:
        n = u.find(CLOSE, exact=True, role='button')
        if n:
            u.sleep(0.8)
            r.fr(u, 'daily')
            r.fr(u, 'daily_zones', zones=True, labels=False)
            u.tap_node(n)
            break
        time.sleep(0.4)
    t_close = time.time()
    for d in (0.5, 1.5, 3.0, 5.0):
        while time.time() - t_close < d:
            time.sleep(0.1)
        r.fr(u, 'main_%.1fs_after_close' % d, zones=(d == 1.5))


def run(kind, vp, lang):
    r = Run(kind, vp, lang)
    u = ux.open(vp, lang=lang)
    try:
        u.wait_for(SKIP, timeout=60)
        u.sleep(1.0)
        r.fr(u, 'start')
        tap_any(u, SKIP)
        first_seconds(u, r, secs=4.5)
        onboard_windows(u, r, 'Тедди', later=(kind == 'later'))
        uid = u.user_id()
        r.note('учётка', user_id=uid)
        u.account = ux.log_account('guest', tester=ux.TESTER, user_id=uid, viewport=vp, lang=lang,
                                   name=None if kind == 'later' else 'Тедди', note='verify ' + kind)
        if kind == 'later':
            u.sleep(3)
            r.fr(u, 'main_before_reload')
            u.page.reload(wait_until='load')
            u.page.wait_for_function(
                "() => !!document.querySelector('flt-semantics-placeholder, flt-semantics')", timeout=120000)
            u.enable_semantics()
            t = time.time()
            seen = []
            while time.time() - t < 25:
                labs = u.labels()
                for key, v in (('birth', GIVE), ('friend', FRIEND), ('close', CLOSE)):
                    if u.find(v, exact=True) and key not in seen:
                        seen.append(key)
                        u.sleep(1.5)
                        r.fr(u, 'reload_' + key)
                if 'birth' in seen and u.find(GIVE, exact=True, role='button'):
                    tap_any(u, GIVE)
                    u.sleep(1.2)
                    r.fr(u, 'reload_name')
                    tap_any(u, LATER)
                    u.sleep(1.5)
                    seen.append('name_later')
                time.sleep(0.4)
            r.note('после перезагрузки всплыло', seen=seen)
            r.fr(u, 'reload_end')
        else:
            # ждём ~70 с без касаний и перезагружаем: что скажет мишка
            r.note('ждём 70 с')
            for i in range(7):
                time.sleep(10)
            r.fr(u, 'main_70s')
            u.page.reload(wait_until='load')
            u.page.wait_for_function(
                "() => !!document.querySelector('flt-semantics-placeholder, flt-semantics')", timeout=120000)
            u.enable_semantics()
            t = time.time()
            while time.time() - t < 9:
                r.fr(u, 'reload_%.1fs' % (time.time() - t))
                time.sleep(0.8)
        r.note('ошибки страницы', errors=u.errors[:5])
    except Exception as e:  # noqa: BLE001
        r.note('СБОЙ', err=str(e)[:400])
        try:
            r.fr(u, 'fail')
        except Exception:  # noqa: BLE001
            pass
    finally:
        r.save()
        u.close()




def run_zh_windows(vp='small'):
    """Окна первого запуска по-китайски: гость («Позже»), 中文 в настройках,
    перезагрузка — рождение, имя и друг приходят снова уже на китайском."""
    r = Run('zhwin', vp, 'zh')
    u = ux.open(vp, lang='zh')
    try:
        u.wait_for(SKIP, timeout=60)
        tap_any(u, SKIP)
        u.wait_for(GIVE, timeout=40)
        u.sleep(2.0)
        tap_any(u, GIVE)
        u.sleep(1.5)
        tap_any(u, LATER)
        u.sleep(1.5)
        try:
            u.wait_for(FRIEND, timeout=12)
            tap_any(u, FSKIP)
        except ux.UXError:
            pass
        u.sleep(1.5)
        n = u.find(CLOSE, exact=True, role='button')
        if n:
            u.tap_node(n)
        u.sleep(1.5)
        uid = u.user_id()
        ux.log_account('guest', tester=ux.TESTER, user_id=uid, viewport=vp, lang='zh', name=None,
                       note='verify zhwin')
        r.note('учётка', user_id=uid)
        u.ensure_main()
        u.set_language('zh')
        u.sleep(1.0)
        r.fr(u, 'after_set_zh')
        u.page.reload(wait_until='load')
        u.page.wait_for_function(
            "() => !!document.querySelector('flt-semantics-placeholder, flt-semantics')", timeout=120000)
        u.enable_semantics()
        u.wait_for(GIVE, timeout=40)
        u.sleep(3.0)
        r.fr(u, 'zh_birth')
        tap_any(u, GIVE)
        u.sleep(1.8)
        r.fr(u, 'zh_name')
        tap_any(u, LATER)
        u.wait_for(FRIEND, timeout=12)
        u.sleep(1.5)
        r.fr(u, 'zh_friend')
        tap_any(u, FSKIP)
        u.sleep(2.0)
        r.fr(u, 'zh_daily')
    except Exception as e:  # noqa: BLE001
        r.note('СБОЙ', err=str(e)[:400])
        try:
            r.fr(u, 'fail')
        except Exception:  # noqa: BLE001
            pass
    finally:
        r.save()
        u.close()




def run_offline(vp='small', lang='ru'):
    """Новый игрок без связи: «Пропустить…» — что видно (учётку не создаёт)."""
    r = Run('offline', vp, lang)
    u = ux.open(vp, lang=lang, offline=True)
    try:
        u.wait_for(SKIP, timeout=60)
        u.sleep(1.0)
        r.fr(u, 'start')
        tap_any(u, SKIP)
        t = time.time()
        while time.time() - t < 14:
            time.sleep(2.0)
            r.fr(u, 'after_skip_%.0fs' % (time.time() - t))
        for b in (GIVE, CLOSE):
            n = u.find(b, exact=True, role='button')
            if n:
                u.tap_node(n)
                u.sleep(2.0)
                r.fr(u, 'after_' + b[0])
        u.sleep(2.0)
        r.fr(u, 'end')
        r.note('учётка', user_id=u.user_id(), failed=len(u.failed))
    except Exception as e:  # noqa: BLE001
        r.note('СБОЙ', err=str(e)[:400])
        try:
            r.fr(u, 'fail')
        except Exception:  # noqa: BLE001
            pass
    finally:
        r.save()
        u.close()


if __name__ == '__main__':
    if sys.argv[1] == 'zhwin':
        run_zh_windows(sys.argv[2] if len(sys.argv) > 2 else 'small')
    elif sys.argv[1] == 'offline':
        run_offline(sys.argv[2] if len(sys.argv) > 2 else 'small')
    else:
        run(sys.argv[1], sys.argv[2], sys.argv[3])
