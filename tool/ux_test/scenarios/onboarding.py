"""Область «Первые 10 минут»: стартовая страница, регистрация по почте, имя,
рождение, первый экран, возвращение игрока (тест 06.12).

    UX_TESTER=onboarding python3 tool/ux_test/scenarios/onboarding.py start small ru
    UX_TESTER=onboarding python3 tool/ux_test/scenarios/onboarding.py signup small ru <почта>
    UX_TESTER=onboarding python3 tool/ux_test/scenarios/onboarding.py timeline small ru
    UX_TESTER=onboarding python3 tool/ux_test/scenarios/onboarding.py guest large ru [имя] [later]
    UX_TESTER=onboarding python3 tool/ux_test/scenarios/onboarding.py legal small ru
    UX_TESTER=onboarding python3 tool/ux_test/scenarios/onboarding.py friend small ru

Весь прогон 06.12 (9 учёток, ~25 мин в два браузера):
    start small ru; legal small ru; timeline small ru; signup small ru <новая почта>;
    guest large ru; guest tablet ru; guest small en "Mister Snuggles" later;
    guest small zh 小熊宝宝 later; friend small ru

Шаги:
  start    — стартовая страница: все кнопки (Apple, Google, правовые ссылки),
             экран почты и ошибки ввода (пусто, кривая почта, короткий пароль,
             уже занятая почта, неверный пароль). Учёток не создаёт.
  signup   — НОВАЯ учётка по почте (создаёт одну): карточка рождения, проверки
             имени (пусто, 1 знак, длинное, цифры, брань — сито телефона и
             список сервера, китайское имя), код друга, «Сегодня» с подарком,
             главный экран, перезагрузка, выход и вход той же почтой,
             «Кто будет играть?».
  timeline — гость, как живой игрок: кадр каждые 0,5 с от «Пропустить» через
             все окна и 20 с главного экрана, дальше каждые 2 с до 60 с;
             журнал всего, что всплывало (создаёт одного гостя).
  guest    — гость: снимок каждого окна первого запуска (старт, рождение, имя,
             друг, «Сегодня», главный экран с рамками зон); later — нажать
             «Позже» в окне имени. Если после входа язык не тот, что у
             браузера, — отметка в журнале, смена языка в настройках и
             перезагрузка: окна первого запуска приходят снова на нужном языке.
  legal    — ссылки «условия использования» и «политику конфиденциальности».
  friend   — «Получить +100» с пустым полем и с неверным кодом; конверт
             подарка дня целиком.

Кадры — <UX_OUT>/onboarding/<шаг>_<экран>_<язык>/…, журнал — run.json там же.
"""
import json
import os
import re
import sys
import time

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
os.environ.setdefault('UX_TESTER', 'onboarding')
import ux  # noqa: E402

AREA = 'onboarding'

# Подписи окон первого запуска (lib/l10n/app_*.arb)
T = {
    'skip': ['Пропустить и посмотреть приложение', 'Skip and explore the app', '跳过，先看看应用'],
    'email': ['Регистрация по почте', 'Sign up with e-mail', '邮箱注册'],
    'apple': ['Войти через Apple', 'Sign in with Apple', '通过 Apple 登录'],
    'google': ['Войти через Google', 'Sign in with Google', '通过 Google 登录'],
    'soon': ['Данная функция ещё в разработке', 'This feature is still in development', '该功能仍在开发中'],
    'birth_btn': ['Дать имя', 'Give a name', '起名字'],
    'birth_title': ['Родился малыш!', 'Your little one is born!', '小宝宝出生了！'],
    'name_title': ['Как зовут малыша?', "What's the little one's name?", '宝宝叫什么名字？'],
    'name_save': ['Назвать', 'Name', '起名'],
    'name_later': ['Позже', 'Later', '稍后'],
    'friend_title': ['Тебя пригласил друг?', 'Did a friend invite you?', '是好友邀请你的吗？'],
    'friend_skip': ['Пропустить', 'Skip', '跳过'],
    'daily_title': ['Сегодня', 'Today', '今天'],
    'daily_claim': [re.compile(r'^(Забрать|Claim|领取) \+\d+')],
    'close': ['Закрыть', 'Close', '关闭'],
    'collect': ['Забрать', 'Collect', '收下'],
    'notify': ['Напоминать о малыше?', 'Remind you about your cub?', '要提醒你照顾宝宝吗？'],
    'paw': ['Главная', 'Home', '首页'],
    'tab_signup': ['Регистрация', 'Sign up', '注册'],
    'tab_signin': ['Вход', 'Sign in', '登录'],
    'submit_signup': ['Зарегистрироваться', 'Create account', '注册'],
    'submit_signin': ['Войти', 'Sign in', '登录'],
    'signout': ['Выйти', 'Sign out', '退出登录'],
    'age_gate': ['Кто будет играть?', "Who's playing?", '谁来玩？'],
}
LI = {'ru': 0, 'en': 1, 'zh': 2}


def tl(key, lang):
    """Подпись на языке lang первой, остальные языки — следом: после входа
    приложение может заговорить на другом языке (язык с сервера)."""
    v = T[key]
    if len(v) != 3:
        return v
    return [v[LI[lang]]] + [x for i, x in enumerate(v) if i != LI[lang]]


def ui_lang(u):
    """На каком языке сейчас интерфейс (по лапе «Главная» или кнопке «Пропустить…»)."""
    for key in ('paw', 'skip', 'birth_btn', 'name_title', 'daily_title'):
        for i, v in enumerate(T[key]):
            if u.find(v, exact=True):
                return ['ru', 'en', 'zh'][i]
    return None


def is_strip(label):
    """Плитки ленты эмоций — не предмет теста, в журнал не пишем."""
    return bool(re.match(r'^\d+\n', label)) or 'показать' in label or 'позже' in label or \
        label.startswith(('Подрос', 'Подросла'))


def screen_of(u, ns, lang):
    """Какой экран первого запуска сейчас наверху."""
    f = lambda k, **kw: u.find(tl(k, lang), nodes=ns, **kw)  # noqa: E731
    if f('birth_btn', exact=True, role='button'):
        return 'birth'
    if f('name_title') and f('name_save', exact=True, role='button'):
        return 'name'
    if f('friend_title'):
        return 'friend'
    if f('notify'):
        return 'notify'
    if f('daily_title', exact=True) and f('close', exact=True, role='button'):
        return 'daily'
    if f('email', exact=True, role='button') and f('skip', exact=True, role='button'):
        return 'start'
    if u.find(T['collect'], exact=True, role='button', nodes=ns):
        return 'reward'
    if f('paw', exact=True, role='button'):
        return 'main'
    return 'other'


def clean_labels(ns):
    out = []
    for n in ns:
        lab = n['label']
        if lab and not is_strip(lab):
            out.append(lab.replace('\n', ' / ')[:90])
    return out


class Run:
    """Папка кадров и журнал одного прогона."""

    def __init__(self, name):
        self.name = name
        self.dir = ux.out(AREA, name)
        os.makedirs(self.dir, exist_ok=True)
        self.journal = {'run': name, 'started': time.strftime('%Y-%m-%d %H:%M:%S'), 'steps': [], 'checks': []}

    def step(self, u, tag, note='', zones=False, clip=None, settle=True):
        if settle:
            u.wait_settle(0.8, timeout=6)
        p = os.path.join(self.dir, '%02d_%s.jpg' % (len(self.journal['steps']), tag))
        u.shot(p, zones=zones, clip=clip)
        ns = u.nodes()
        rec = {'tag': tag, 'note': note, 'frame': p, 'labels': clean_labels(ns)[:60]}
        self.journal['steps'].append(rec)
        print('  [%s] %s %s' % (tag, p, note), flush=True)
        return rec

    def check(self, what, ok, detail='', frame=None):
        rec = {'what': what, 'ok': ok, 'detail': detail, 'frame': frame}
        self.journal['checks'].append(rec)
        print('  %s %s — %s' % ('OK ' if ok else 'BAD', what, detail), flush=True)
        return rec

    def save(self):
        self.journal['finished'] = time.strftime('%Y-%m-%d %H:%M:%S')
        with open(os.path.join(self.dir, 'run.json'), 'w', encoding='utf-8') as f:
            json.dump(self.journal, f, ensure_ascii=False, indent=1)


def header_text(u):
    """Монеты и имя/возраст из шапки главного экрана."""
    ns = u.nodes()
    top = [n for n in ns if n['y'] < 60 and n['label'] and n['role'] in ('text', '', 'group', 'button')]
    return [n['label'].replace('\n', ' / ') for n in sorted(top, key=lambda n: n['x'])]


def hero_from_labels(labels):
    s = ' '.join(labels)
    if 'JOY' in s:
        return 'girl/JOY'
    if 'SLOW' in s:
        return 'boy/SLOW'
    return None


# ----------------------------------------------------------------- start
def run_start(vp='small', lang='ru'):
    r = Run('start_%s_%s' % (vp, lang))
    u = ux.open(vp, lang=lang)
    try:
        r.journal['boot_s'] = round(u.boot_seconds, 1)
        u.wait_for(tl('skip', lang), timeout=60)
        r.step(u, 'start_page')
        r.journal['start_labels'] = u.labels()
        # Apple, Google — «в разработке»
        for key in ('apple', 'google'):
            n = u.find(tl(key, lang), exact=True, role='button')
            if not n:
                r.check('кнопка %s на стартовой' % key, False, 'нет кнопки')
                continue
            u.tap_node(n)
            u.sleep(0.8)
            rec = r.step(u, 'tap_%s' % key, settle=False)
            soon = any(any(s in l for s in tl('soon', lang)) for l in rec['labels'])
            r.check('%s → «в разработке»' % key, soon, '; '.join(rec['labels'][:8]), rec['frame'])
            u.sleep(2.5)
            u.ensure_main_like = None
            # закрыть окно, если это окно, а не плашка
            u.try_tap(['Понятно', 'OK', 'Got it', '好的', 'Закрыть', 'Close', '关闭'], timeout=1.0)
            u.sleep(0.8)
            r.step(u, 'after_%s' % key)
        # правовые ссылки
        for link in (['Условия', 'Terms', '条款', 'пользовательск'], ['Политик', 'Privacy', '隐私']):
            n = u.find(link)
            if n:
                u.tap_node(n)
                u.sleep(1.5)
                rec = r.step(u, 'legal_%s' % link[1].lower())
                r.check('правовая ссылка %s открывается' % link[1], len(rec['labels']) > 0,
                        '; '.join(rec['labels'][:6]), rec['frame'])
                u.back()
                u.sleep(1.0)
                if not u.find(tl('skip', lang)):
                    u.page.keyboard.press('Escape')
                    u.sleep(1.0)
                r.check('после правовой ссылки — снова стартовая', bool(u.find(tl('skip', lang))),
                        '', r.step(u, 'legal_back')['frame'])
            else:
                r.check('правовая ссылка %s есть на стартовой' % link[1], False, 'не нашёл узел')
        # экран почты
        u.tap_label(tl('email', lang), exact=True, role='button')
        u.wait_settle(0.8)
        r.step(u, 'email_screen')
        submit = lambda keys: u._pick(tl(keys, lang))  # noqa: E731

        def try_form(tag, email, pw, signin=False):
            tab = u._pick(tl('tab_signin' if signin else 'tab_signup', lang), top=True)
            if tab:
                u.tap_node(tab)
                u.sleep(0.6)
            fs = sorted(u.fields(), key=lambda n: (n['y'], n['x']))
            u.fill_field(0, email)
            u.fill_field(1, pw)
            before = set(u.labels())
            b = submit('submit_signin' if signin else 'submit_signup')
            u.tap_node(b)
            t0 = time.time()
            got = []
            while time.time() - t0 < 12:
                u.sleep(0.5)
                new = [l for l in u.labels() if l not in before]
                if new and not any('…' == l for l in new):
                    got = new
                    if time.time() - t0 > 2.5:
                        break
            rec = r.step(u, tag, note='почта=%r пароль=%r' % (email, pw), settle=False)
            rec['new_labels'] = [g.replace('\n', ' / ') for g in got]
            return rec

        rec = try_form('err_empty', '', '')
        r.check('пустая форма → подсказки ошибок', bool(rec['new_labels']), '; '.join(rec['new_labels']), rec['frame'])
        rec = try_form('err_bad_email', 'uxtest@@example', 'UxTest-pass1')
        r.check('кривая почта → «Проверьте адрес почты»', any('почт' in l or 'e-mail' in l or '邮箱' in l
                                                              for l in rec['new_labels']),
                '; '.join(rec['new_labels']), rec['frame'])
        rec = try_form('err_short_pw', 'uxtest.0612.onboarding.x@example.com', '12345')
        r.check('короткий пароль → «не короче 6»', any('6' in l for l in rec['new_labels']),
                '; '.join(rec['new_labels']), rec['frame'])
        rec = try_form('err_exists', 'uxtest.0612.harness.1@example.com', 'Wrong-pass-1')
        r.check('занятая почта → «уже зарегистрирована — войдите»',
                any('зарегистр' in l or 'registered' in l or '已注册' in l for l in rec['new_labels']),
                '; '.join(rec['new_labels']), rec['frame'])
        # кнопка «Войти» под ошибкой (переключает на вкладку «Вход»)
        n = u.find(tl('submit_signin', lang), exact=True, role='button')
        r.journal['exists_has_signin_link'] = bool(n)
        rec = try_form('err_wrong_pw', 'uxtest.0612.harness.1@example.com', 'Wrong-pass-1', signin=True)
        r.check('неверный пароль при входе → «Неверная почта или пароль»',
                any('Неверн' in l or 'Wrong' in l or '错误' in l for l in rec['new_labels']),
                '; '.join(rec['new_labels']), rec['frame'])
        rec = try_form('err_unknown_email', 'uxtest.0612.nobody.%d@example.com' % int(time.time()),
                       'Some-pass-1', signin=True)
        r.check('незнакомая почта при входе → та же ошибка', bool(rec['new_labels']),
                '; '.join(rec['new_labels']), rec['frame'])
        # кнопка-глаз
        eye = [n for n in u.nodes() if n['role'] == 'button' and not n['label']]
        r.journal['eye_buttons'] = len(eye)
        if eye:
            pw_field = sorted(u.fields(), key=lambda n: n['y'])[1]
            cand = [e for e in eye if abs((e['y'] + e['h'] / 2) - (pw_field['y'] + pw_field['h'] / 2)) < 30]
            if cand:
                u.tap_node(cand[0])
                u.sleep(0.5)
                r.step(u, 'eye_shown', settle=False, clip=(0, pw_field['y'] - 20, u.viewport[0], pw_field['h'] + 60))
        # «Назад»
        u.back()
        u.sleep(1.0)
        rec = r.step(u, 'email_back')
        r.check('«Назад» с экрана почты → стартовая', bool(u.find(tl('skip', lang))), '', rec['frame'])
    except Exception as e:  # noqa: BLE001
        r.journal['error'] = '%s: %s' % (type(e).__name__, str(e)[:500])
        try:
            r.step(u, 'error', settle=False)
        except Exception:  # noqa: BLE001
            pass
    finally:
        r.journal['console_errors'] = u.errors[:10]
        r.save()
        u.close()
    return r


# --------------------------------------------------- проход окон первого запуска
def walk_first_run(u, r, lang, name, policy=None, timeline=False, tick=0.5, max_s=150, main_hold=0):
    """Проход окон первого запуска как игрок. На каждом новом экране — снимок
    (после успокоения), потом действие по policy[экран]. timeline=True —
    кадр каждые tick секунд от начала. Возвращает события [(t, экран, действие)]."""
    policy = policy or {}
    events = []
    t0 = time.time()
    cur, since, acted, shot_done = None, t0, False, False
    frames = []
    k = 0
    main_at = None
    typed = False
    while time.time() - t0 < max_s:
        tnow = time.time() - t0
        if timeline:
            fp = os.path.join(r.dir, 'tl', 't%06.2f.jpg' % tnow)
            os.makedirs(os.path.dirname(fp), exist_ok=True)
            u.shot(fp, quality=70)
            frames.append((round(tnow, 2), fp))
        ns = u.nodes()
        scr = screen_of(u, ns, lang)
        if scr != cur:
            events.append({'t': round(tnow, 2), 'screen': scr, 'labels': clean_labels(ns)[:25]})
            cur, since, acted, shot_done = scr, time.time(), False, False
            if scr == 'main':
                main_at = tnow
        dwell = time.time() - since
        act = policy.get(scr)
        if not shot_done and dwell >= 1.2 and scr not in ('other',):
            rec = r.step(u, 'fr_%s' % scr, settle=not timeline, zones=(scr == 'main'))
            events[-1]['frame'] = rec['frame']
            events[-1]['labels_settled'] = rec['labels'][:30]
            shot_done = True
        # главный экран мелькает до «Родился малыш!» (1–2 с) — конец пути
        # только после окон первого запуска или через 25 с
        seen_birth = any(e.get('screen') == 'birth' for e in events)
        if scr == 'main' and main_at is not None and tnow - main_at >= main_hold and \
                (seen_birth or tnow > 25) and dwell >= 1.0:
            break
        if scr == 'main' and not seen_birth:
            main_at = None
        if act and not acted and shot_done and dwell >= act.get('dwell', 1.5):
            what = act['do']
            if what == 'type_and':
                fs = [n for n in ns if n['role'] == 'textbox']
                if fs and not typed:
                    u.tap_node(fs[0])
                    u.sleep(0.3)
                    u.page.keyboard.type(name, delay=40)
                    typed = True
                    events.append({'t': round(time.time() - t0, 2), 'screen': scr, 'action': 'ввёл имя %r' % name})
                    u.sleep(0.5)
                    if not timeline:
                        r.step(u, 'fr_name_typed', settle=True)
                    continue
                what = act['then']
            n = u.find(tl(what, lang) if what in T else what, exact=True, role='button')
            if n:
                u.tap_node(n)
                events.append({'t': round(time.time() - t0, 2), 'screen': scr, 'action': 'нажал «%s»' % n['label']})
                acted = True
                u.sleep(0.3 if timeline else 1.2)
                continue
        k += 1
        # ровный шаг кадров
        rest = tick - ((time.time() - t0) - tnow)
        if rest > 0:
            u.sleep(rest)
    return events, frames, main_at


DEFAULT_POLICY = {
    'birth': {'do': 'birth_btn', 'dwell': 2.5},           # читает карточку
    'name': {'do': 'type_and', 'then': 'name_save', 'dwell': 1.0},
    'friend': {'do': 'friend_skip', 'dwell': 2.0},
    'daily': {'do': 'close', 'dwell': 2.5},
    'notify': {'do': 'name_later', 'dwell': 2.0},
    'reward': {'do': 'collect', 'dwell': 1.5},
}


def watch_main(u, r, seconds=60, fast_until=20, fast=0.5, slow=2.0, sub='main60'):
    """Главный экран без касаний: кадр каждые fast с до fast_until, дальше каждые slow с.
    Журнал: что появлялось и исчезало (подписи), где были окна/плашки."""
    d = os.path.join(r.dir, sub)
    os.makedirs(d, exist_ok=True)
    t0 = time.time()
    prev = None
    log = []
    frames = []
    while True:
        t = time.time() - t0
        if t > seconds:
            break
        fp = os.path.join(d, 't%05.1f.jpg' % t)
        u.shot(fp, quality=70)
        frames.append((round(t, 1), fp))
        cur = set(clean_labels(u.nodes()))
        if prev is not None:
            app = sorted(cur - prev)
            gone = sorted(prev - cur)
            # проценты колец меняются сами — их не считаем событием
            app = [a for a in app if not re.search(r'\d+%$', a)]
            gone = [g for g in gone if not re.search(r'\d+%$', g)]
            if app or gone:
                log.append({'t': round(t, 1), 'appeared': app, 'gone': gone, 'frame': fp})
        prev = cur
        step = fast if t < fast_until else slow
        rest = step - (time.time() - t0 - t)
        if rest > 0:
            u.sleep(rest)
    return log, frames


def sheets(r, frames, title, name, cols=8, cell_w=150, chunk=40):
    outs = []
    for i in range(0, len(frames), chunk):
        part = frames[i:i + chunk]
        p = os.path.join(r.dir, '%s_%d.jpg' % (name, i // chunk))
        ux.contact_sheet([f for _, f in part], p, cols=cols, cell_w=cell_w,
                         labels=['%.1f с' % t for t, _ in part], title=title)
        outs.append(p)
    return outs


# ----------------------------------------------------------------- timeline
def run_timeline(vp='small', lang='ru', name='Тедди'):
    """Живой игрок: кадр каждые 0,5 с от «Пропустить» до главного экрана и
    первые 20 с на нём, дальше каждые 2 с до 60 с."""
    r = Run('timeline_%s_%s' % (vp, lang))
    u = ux.open(vp, lang=lang)
    try:
        u.wait_for(tl('skip', lang), timeout=60)
        r.step(u, 'start_page')
        t_click = time.time()
        u.tap_label(tl('skip', lang), exact=True, role='button', settle=0)
        events, frames, main_at = walk_first_run(u, r, lang, name, DEFAULT_POLICY, timeline=True, main_hold=0)
        r.journal['onboarding_events'] = events
        r.journal['to_main_s'] = round(time.time() - t_click, 1)
        r.journal['user_id'] = u.user_id()
        ux.log_account('guest', tester=ux.TESTER, user_id=u.user_id(), name=name, viewport=vp, lang=lang,
                       note='timeline')
        r.journal['hero'] = hero_from_labels(sum((e.get('labels_settled', []) for e in events), []))
        r.journal['sheets_onboarding'] = sheets(r, frames, 'Первый запуск, кадр каждые 0,5 с (%s, %s)' % (vp, lang),
                                                'sheet_onboarding')
        log, mframes = watch_main(u, r, seconds=60)
        r.journal['main_log'] = log
        r.journal['sheets_main'] = sheets(r, mframes[:40], 'Главный экран 0–20 с, кадр 0,5 с (%s)' % vp,
                                          'sheet_main_0_20') + \
            sheets(r, mframes[40:], 'Главный экран 20–60 с, кадр 2 с (%s)' % vp, 'sheet_main_20_60')
        r.step(u, 'main_60s', zones=True)
        r.journal['header'] = header_text(u)
    except Exception as e:  # noqa: BLE001
        r.journal['error'] = '%s: %s' % (type(e).__name__, str(e)[:500])
        try:
            r.step(u, 'error', settle=False)
        except Exception:  # noqa: BLE001
            pass
    finally:
        r.journal['console_errors'] = u.errors[:10]
        r.save()
        u.close()
    return r


# ----------------------------------------------------------------- guest
def run_guest(vp='small', lang='ru', name='Тедди', later=False):
    r = Run('guest_%s_%s%s' % (vp, lang, '_later' if later else ''))
    u = ux.open(vp, lang=lang)
    try:
        r.journal['boot_s'] = round(u.boot_seconds, 1)
        u.wait_for(tl('skip', lang), timeout=60)
        u.sleep(1.5)
        r.step(u, 'start_page')
        u.tap_label(tl('skip', lang), exact=True, role='button', settle=0)
        pol = dict(DEFAULT_POLICY)
        if later:
            pol['name'] = {'do': 'name_later', 'dwell': 1.5}
        events, _, _ = walk_first_run(u, r, lang, name, pol, timeline=False, main_hold=0)
        r.journal['onboarding_events'] = events
        r.journal['user_id'] = u.user_id()
        ux.log_account('guest', tester=ux.TESTER, user_id=u.user_id(), name=None if later else name,
                       viewport=vp, lang=lang, note='guest%s' % (' later' if later else ''))
        r.journal['hero'] = hero_from_labels(sum((e.get('labels_settled', []) for e in events), []))
        u.sleep(4)
        r.step(u, 'main_after_4s', zones=True)
        now_lang = ui_lang(u)
        r.journal['ui_lang_after_login'] = now_lang
        if lang != 'ru' or now_lang != lang:
            r.check('язык интерфейса после входа остался %s' % lang, now_lang == lang,
                    'стартовая на %s, после входа %s' % (lang, now_lang), r.journal['steps'][-1]['frame'])
        if now_lang != lang:
            # сменить язык в настройках и перезагрузить: окна первого запуска
            # (имя не дано — «Позже») придут снова, уже на нужном языке
            u.set_language(lang)
            u.sleep(1.0)
            r.step(u, 'main_lang_%s' % lang, zones=True)
            if later:
                u.page.reload(wait_until='load')
                u.page.wait_for_function(
                    "() => !!document.querySelector('flt-semantics-placeholder, flt-semantics')", timeout=120000)
                u.enable_semantics()
                pol2 = dict(DEFAULT_POLICY)
                ev2, _, _ = walk_first_run(u, r, lang, name, pol2, timeline=False, max_s=90, main_hold=0)
                r.journal['onboarding_events_lang'] = ev2
                u.sleep(3)
                r.step(u, 'main_named_%s' % lang, zones=True)
                r.journal['header_named'] = header_text(u)
                later = False   # имя уже дано — ниже перезагрузка просто проверяет вход
        r.journal['header'] = header_text(u)
        # меню лапы — что закрывает
        u.open_paw_menu()
        u.sleep(0.6)
        rec = r.step(u, 'paw_menu', zones=True)
        u.ensure_main()
        # перезагрузка страницы — тот же игрок, снова ли спросят имя
        uid = u.user_id()
        u.page.reload(wait_until='load')
        u.page.wait_for_function("() => !!document.querySelector('flt-semantics-placeholder, flt-semantics')",
                                 timeout=120000)
        u.enable_semantics()
        t0 = time.time()
        seen = []
        while time.time() - t0 < 40:
            ns = u.nodes()
            s = screen_of(u, ns, lang)
            if not seen or seen[-1] != s:
                seen.append(s)
                if s not in ('other',):
                    u.sleep(1.0)
                    r.step(u, 'reload_%s' % s, settle=False)
            if s == 'main' and time.time() - t0 > 8:
                break
            if s in ('name', 'daily', 'friend', 'birth'):
                break
            u.sleep(0.5)
        r.journal['reload_screens'] = seen
        r.check('после перезагрузки — тот же игрок', u.user_id() == uid, '%s → %s' % (uid, u.user_id()))
    except Exception as e:  # noqa: BLE001
        r.journal['error'] = '%s: %s' % (type(e).__name__, str(e)[:500])
        try:
            r.step(u, 'error', settle=False)
        except Exception:  # noqa: BLE001
            pass
    finally:
        r.journal['console_errors'] = u.errors[:10]
        r.save()
        u.close()
    return r


# ----------------------------------------------------------------- signup
NAME_CASES = [
    # (имя, что ждём)
    ('', 'пусто: «Назвать» неактивна, ошибки нет'),
    ('Т', 'один знак: «Не короче 2 знаков»'),
    ('Тедди2', 'цифра: «Только буквы, пробел и дефис»'),
    ('🐻🐻', 'эмодзи: «Только буквы…»'),
    ('Медвежонок Тедди Большой', 'длинное: ввод обрезается, «Не длиннее 15»'),
    ('сука', 'брань (сито телефона): «Такое имя не подойдёт малышу»'),
    ('王八蛋', 'брань только в списке сервера: отказ после «Назвать»'),
]


def name_case(u, r, lang, text, expect, submit=False):
    fs = u.fields()
    if not fs:
        r.check('имя %r' % text, False, 'нет поля')
        return None
    u.tap_node(fs[0])
    u.sleep(0.2)
    u.page.keyboard.press('Control+A')
    u.page.keyboard.press('Backspace')
    if text:
        u.page.keyboard.type(text, delay=30)
    u.sleep(0.7)
    if submit:
        n = u.find(tl('name_save', lang), exact=True, role='button')
        if n and not n['disabled']:
            u.tap_node(n)
            u.sleep(3.0)
    ns = u.nodes()
    btn = u.find(tl('name_save', lang), exact=True, role='button', nodes=ns)
    fld = [n for n in ns if n['role'] == 'textbox']
    p = os.path.join(r.dir, 'name_%02d.jpg' % len([s for s in r.journal['steps'] if s['tag'].startswith('name_')]))
    # крупно — само окно
    box = None
    if fld:
        f = fld[0]
        box = (0, max(0, f['y'] - 150), u.viewport[0], min(u.viewport[1] - max(0, f['y'] - 150), 330))
    rec = r.step(u, 'name_case', note='%r — %s' % (text, expect), settle=False, clip=box)
    rec['tag'] = 'name_case'
    rec['button_disabled'] = bool(btn and btn['disabled'])
    rec['field_value'] = fld[0]['value'] if fld else None
    return rec


def run_signup(vp='small', lang='ru', email=None, password='UxTest-0612-pass', final_name='小熊宝宝'):
    email = email or 'uxtest.0612.onboarding.1@example.com'
    r = Run('signup_%s_%s' % (vp, lang))
    u = ux.open(vp, lang=lang)
    try:
        u.wait_for(tl('email', lang), timeout=60)
        u.tap_label(tl('email', lang), exact=True, role='button')
        u.wait_settle(0.8)
        u._fill_email_form(email, password, register=True)
        t0 = time.time()
        res = u._after_submit(timeout=40)
        r.journal['signup_result'] = res
        r.journal['signup_s'] = round(time.time() - t0, 1)
        ux.log_account('email', tester=ux.TESTER, email=email, password=password, user_id=u.user_id(),
                       name=final_name, viewport=vp, lang=lang, result=res)
        r.journal['user_id'] = u.user_id()
        if res != 'ok':
            r.step(u, 'signup_failed', settle=False)
            return r
        # карточка рождения
        u.wait_for(tl('birth_btn', lang), timeout=30)
        u.sleep(1.5)
        rec = r.step(u, 'birth_card')
        r.journal['hero'] = hero_from_labels(rec['labels'])
        r.step(u, 'birth_card_x2', settle=False)
        u.tap_label(tl('birth_btn', lang), exact=True, role='button', settle=1.2)
        u.wait_for(tl('name_title', lang), timeout=15)
        r.step(u, 'name_dialog')
        cases = []
        for text, expect in NAME_CASES:
            rec = name_case(u, r, lang, text, expect, submit=(text == '王八蛋'))
            if rec:
                cases.append({'name': text, 'expect': expect, 'labels': rec['labels'][:12],
                              'button_disabled': rec['button_disabled'], 'field_value': rec['field_value'],
                              'frame': rec['frame']})
        r.journal['name_cases'] = cases
        # итоговое имя — китайское
        rec = name_case(u, r, lang, final_name, 'китайское имя принимается')
        cases.append({'name': final_name, 'labels': rec['labels'][:12], 'button_disabled': rec['button_disabled'],
                      'frame': rec['frame']})
        u.tap_label(tl('name_save', lang), exact=True, role='button', settle=1.5)
        # код друга: неверный код
        try:
            u.wait_for(tl('friend_title', lang), timeout=15)
            r.step(u, 'friend_dialog')
            fs = u.fields()
            if fs:
                u.tap_node(fs[0])
                u.page.keyboard.type('ZZZZ99', delay=30)
                u.sleep(0.6)
                r.step(u, 'friend_code_typed', settle=False)
                n = u.find([re.compile(r'^(Получить|Get|领取) \+')], role='button')
                if n and not n['disabled']:
                    u.tap_node(n)
                    u.sleep(2.5)
                    r.step(u, 'friend_code_bad', settle=False)
            u.tap_label(tl('friend_skip', lang), exact=True, role='button', settle=1.5)
        except ux.UXError as e:
            r.journal['friend_error'] = str(e)[:300]
        # «Сегодня» — забрать подарок
        try:
            u.wait_for(tl('daily_title', lang), exact=True, timeout=15)
            u.sleep(1.0)
            r.step(u, 'daily')
            n = u.find(T['daily_claim'], role='button')
            if n:
                u.tap_node(n)
                for i in range(6):
                    u.sleep(0.5)
                    r.step(u, 'daily_claim_%d' % i, settle=False)
                u.try_tap(T['collect'], exact=True, role='button', timeout=3)
                u.sleep(1.5)
                r.step(u, 'daily_after_claim')
            u.try_tap(tl('close', lang), exact=True, role='button', timeout=3)
            u.sleep(1.5)
        except ux.UXError as e:
            r.journal['daily_error'] = str(e)[:300]
        u.ensure_main()
        u.sleep(2.0)
        rec = r.step(u, 'main', zones=True)
        hdr = header_text(u)
        r.journal['header_main'] = hdr
        r.check('китайское имя в шапке на русском экране', any(final_name in h for h in hdr), '; '.join(hdr),
                rec['frame'])
        r.step(u, 'header_x2', clip=(0, 0, u.viewport[0], 60), settle=False)
        # перезагрузка
        uid = u.user_id()
        u.page.reload(wait_until='load')
        u.page.wait_for_function("() => !!document.querySelector('flt-semantics-placeholder, flt-semantics')",
                                 timeout=120000)
        u.enable_semantics()
        u.wait_any([tl('paw', lang)[0], tl('skip', lang)[0]], timeout=60)
        u.sleep(3)
        rec = r.step(u, 'after_reload')
        r.check('перезагрузка: остался в игре', u.user_id() == uid and u.is_main(), uid, rec['frame'])
        u.ensure_main()
        hdr_reload = header_text(u)
        r.journal['header_reload'] = hdr_reload
        # профиль: что видно до выхода
        u.open_profile()
        p1 = r.step(u, 'profile_before_logout')
        prof_before = p1['labels']
        # выход
        n = u.scroll_to([re.compile(r'^(Выйти|Sign out|退出登录)$')], role='button')
        u.tap_node(n)
        u.sleep(1.0)
        r.step(u, 'signout_dialog')
        btns = [x for x in u.nodes() if x['role'] == 'button' and x['label'] in tl('signout', lang)]
        if btns:
            u.tap_node(max(btns, key=lambda x: x['y']))   # кнопка в окне — ниже ссылки
        t0 = time.time()
        u.wait_for(tl('skip', lang), timeout=40)
        r.journal['signout_s'] = round(time.time() - t0, 1)
        u.sleep(1.0)
        rec = r.step(u, 'after_signout')
        r.check('после выхода — стартовая страница', True, 'за %.1f с' % r.journal['signout_s'], rec['frame'])
        r.journal['uid_after_signout'] = u.user_id()
        # вход той же почтой
        tab_res = u.login_email(email, password, to_main=False)
        r.journal['login_result'] = tab_res
        u.sleep(2.0)
        t0 = time.time()
        seen = []
        while time.time() - t0 < 40:
            s = screen_of(u, u.nodes(), lang)
            if not seen or seen[-1] != s:
                seen.append(s)
                r.step(u, 'relogin_%s' % s, settle=False)
            if s == 'main' and time.time() - t0 > 6:
                break
            if s in ('birth', 'name'):
                break
            if s == 'daily':
                u.try_tap(tl('close', lang), exact=True, role='button')
            u.sleep(0.7)
        r.journal['relogin_screens'] = seen
        u.ensure_main()
        u.sleep(1.5)
        rec = r.step(u, 'after_relogin', zones=True)
        hdr2 = header_text(u)
        r.journal['header_relogin'] = hdr2
        r.check('вход той же почтой — тот же игрок', u.user_id() == uid, '%s → %s' % (uid, u.user_id()), rec['frame'])
        r.check('вход той же почтой — то же имя и монеты в шапке', hdr2 == hdr_reload,
                'до: %s | после: %s' % (hdr_reload, hdr2), rec['frame'])
        u.open_profile()
        p2 = r.step(u, 'profile_after_relogin')
        r.journal['profile_diff'] = {'before_only': [x for x in prof_before if x not in p2['labels']],
                                     'after_only': [x for x in p2['labels'] if x not in prof_before]}
        u.ensure_main()
        # «Кто будет играть?»
        u.open_learning()
        u.sleep(1.0)
        rec = r.step(u, 'learning_gate')
        gate1 = any(any(g in l for g in tl('age_gate', lang)) for l in rec['labels'])
        r.journal['age_gate_first'] = gate1
        n = u.find(re.compile(r'Ребёнок|Child|孩子'), role='button')
        if n:
            u.tap_node(n)
            u.sleep(1.5)
            r.step(u, 'learning_child')
        u.ensure_main()
        u.open_learning()
        u.sleep(1.0)
        rec = r.step(u, 'learning_again')
        r.journal['age_gate_second'] = any(any(g in l for g in tl('age_gate', lang)) for l in rec['labels'])
        u.ensure_main()
    except Exception as e:  # noqa: BLE001
        r.journal['error'] = '%s: %s' % (type(e).__name__, str(e)[:500])
        try:
            r.step(u, 'error', settle=False)
        except Exception:  # noqa: BLE001
            pass
    finally:
        r.journal['console_errors'] = u.errors[:10]
        r.save()
        u.close()
    return r


# ----------------------------------------------------------------- legal
def run_legal(vp='small', lang='ru'):
    """Ссылки «условия использования» и «политику конфиденциальности» на
    стартовой: в дереве доступности их нет (часть строки), жмём по месту —
    сразу после «Продолжая, вы принимаете» и на следующей строке по центру."""
    r = Run('legal_%s_%s' % (vp, lang))
    u = ux.open(vp, lang=lang)
    try:
        u.wait_for(tl('skip', lang), timeout=60)
        u.sleep(1.0)
        lead = u.find(['Продолжая, вы принимаете', 'By continuing', '继续'])
        r.journal['lead_node'] = lead
        r.step(u, 'start_bottom', clip=(0, u.viewport[1] - 90, u.viewport[0], 90), settle=False)
        if lead:
            pts = [('terms', lead['x'] + lead['w'] + 45, lead['y'] + lead['h'] / 2),
                   ('privacy', u.viewport[0] / 2 + 20, lead['y'] + lead['h'] + 9)]
            for tag, x, y in pts:
                u.tap(x, y)
                u.sleep(2.0)
                rec = r.step(u, 'legal_%s' % tag)
                r.check('ссылка %s открывает документ' % tag, not u.find(tl('skip', lang)),
                        '; '.join(rec['labels'][:6]), rec['frame'])
                u.back()
                u.sleep(1.2)
                if not u.find(tl('skip', lang)):
                    u.page.keyboard.press('Escape')
                    u.sleep(1.0)
                rec = r.step(u, 'legal_%s_back' % tag)
                r.check('после документа %s — снова стартовая' % tag, bool(u.find(tl('skip', lang))), '',
                        rec['frame'])
    except Exception as e:  # noqa: BLE001
        r.journal['error'] = '%s: %s' % (type(e).__name__, str(e)[:500])
    finally:
        r.journal['console_errors'] = u.errors[:10]
        r.save()
        u.close()
    return r


# ----------------------------------------------------------------- friend
def run_friend(vp='small', lang='ru', name='Тедди'):
    """Гость: окно «Тебя пригласил друг?» — «Получить» с пустым полем и с
    неверным кодом; «Сегодня» — «Забрать» → конверт → открыть → «Забрать»."""
    r = Run('friend_%s_%s' % (vp, lang))
    u = ux.open(vp, lang=lang)
    try:
        u.wait_for(tl('skip', lang), timeout=60)
        u.tap_label(tl('skip', lang), exact=True, role='button', settle=0)
        # вручную до окна друга
        u.wait_for(tl('birth_btn', lang), exact=True, role='button', timeout=40)
        u.sleep(1.0)
        u.tap_label(tl('birth_btn', lang), exact=True, role='button', settle=1.2)
        u.wait_for(tl('name_title', lang), timeout=15)
        u.page.keyboard.type(name, delay=30)
        u.sleep(0.5)
        u.tap_label(tl('name_save', lang), exact=True, role='button', settle=1.5)
        ux.log_account('guest', tester=ux.TESTER, user_id=u.user_id(), name=name, viewport=vp, lang=lang,
                       note='friend-code + envelope')
        r.journal['user_id'] = u.user_id()
        u.wait_for(tl('friend_title', lang), timeout=20)
        u.sleep(1.0)
        r.step(u, 'friend')
        claim = lambda: u.find([re.compile(r'^(Получить|Get|领取) \+')], role='button')  # noqa: E731
        n = claim()
        r.journal['claim_disabled_when_empty'] = n['disabled'] if n else None
        if n:
            u.tap_node(n)
            u.sleep(2.0)
            rec = r.step(u, 'friend_claim_empty', settle=False)
            r.journal['after_empty_claim'] = rec['labels'][:12]
        fs = u.fields()
        if fs:
            u.tap_node(fs[0])
            u.sleep(0.8)
            u.page.keyboard.type('ZZZZ99', delay=60)
            u.sleep(0.8)
            r.step(u, 'friend_typed', settle=False)
            r.journal['field_value'] = (u.fields() or [{}])[0].get('value')
            n = claim()
            if n:
                u.tap_node(n)
                u.sleep(3.0)
                rec = r.step(u, 'friend_claim_bad', settle=False)
                r.journal['after_bad_claim'] = rec['labels'][:12]
        u.tap_label(tl('friend_skip', lang), exact=True, role='button', settle=1.5)
        u.wait_for(tl('daily_title', lang), exact=True, timeout=20)
        u.sleep(1.0)
        r.step(u, 'daily', zones=True)
        n = u.find(T['daily_claim'], role='button')
        if n:
            u.tap_node(n)
            u.sleep(1.5)
            r.step(u, 'envelope', settle=False)
            W, H = u.viewport
            u.tap(W / 2, H * 0.5)
            for i in range(8):
                u.sleep(0.5)
                r.step(u, 'envelope_open_%d' % i, settle=False)
            u.try_tap(T['collect'], exact=True, role='button', timeout=4)
            u.sleep(1.5)
            r.step(u, 'after_collect', settle=False)
        u.try_tap(tl('close', lang), exact=True, role='button', timeout=3)
        u.sleep(1.5)
        u.ensure_main()
        u.sleep(1.0)
        r.step(u, 'main', zones=True)
        r.journal['header'] = header_text(u)
    except Exception as e:  # noqa: BLE001
        r.journal['error'] = '%s: %s' % (type(e).__name__, str(e)[:500])
        try:
            r.step(u, 'error', settle=False)
        except Exception:  # noqa: BLE001
            pass
    finally:
        r.journal['console_errors'] = u.errors[:10]
        r.save()
        u.close()
    return r


if __name__ == '__main__':
    a = sys.argv[1:] or ['start']
    cmd = a[0]
    vp = a[1] if len(a) > 1 else 'small'
    lang = a[2] if len(a) > 2 else 'ru'
    if cmd == 'start':
        run_start(vp, lang)
    elif cmd == 'signup':
        run_signup(vp, lang, email=a[3] if len(a) > 3 else None)
    elif cmd == 'timeline':
        run_timeline(vp, lang)
    elif cmd == 'legal':
        run_legal(vp, lang)
    elif cmd == 'friend':
        run_friend(vp, lang)
    elif cmd == 'guest':
        nm = a[3] if len(a) > 3 else {'en': 'Teddy', 'zh': '小熊'}.get(lang, 'Тедди')
        run_guest(vp, lang, name=nm, later=('later' in a[4:]))
    else:
        print(__doc__)
