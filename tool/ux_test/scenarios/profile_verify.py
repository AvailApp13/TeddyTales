"""Независимая проверка находок области «Профиль…» (пользовательский тест 06.12).

    UX_TESTER=profile-verify python3 tool/ux_test/scenarios/profile_verify.py main small
    UX_TESTER=profile-verify python3 tool/ux_test/scenarios/profile_verify.py girl small

main — новый гость: профиль (просвет, портрет), «Рост», «Дневник», «Сегодня»,
       настройки (версия + запрос version.json, выход гостя), привязка почты,
       правовые тексты, «Поделиться» (неверный код), обучение (неверный ответ),
       кухня новорождённого.
girl — новый гость, плитка «Девочка»: «Бутылочка» на кухне и «Подгузник» /
       «Искупаться» в ванной — частые снимки сразу после нажатия (уведомление
       живёт ~2 с).

Кадры — <UX_OUT>/profile/verify/<шаг>_<экран>/NN_<что>.jpg, журнал — run.json.
"""
import json
import os
import re
import sys
import time

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
os.environ.setdefault('UX_TESTER', 'profile-verify')
import ux  # noqa: E402

AREA = 'profile/verify'


class Run:
    def __init__(self, step, vp):
        self.dir = ux.out(AREA, '%s_%s' % (step, vp))
        os.makedirs(self.dir, exist_ok=True)
        self.n = 0
        self.j = {'step': step, 'viewport': vp, 'started': time.strftime('%H:%M:%S'),
                  'frames': [], 'notes': []}

    def shot(self, u, what, **kw):
        self.n += 1
        p = os.path.join(self.dir, '%02d_%s.jpg' % (self.n, what))
        try:
            u.shot(p, **kw)
        except Exception as e:  # noqa: BLE001
            self.note('снимок %s не вышел: %s' % (what, e))
            return None
        self.j['frames'].append({'file': p, 'what': what,
                                 'labels': [l.replace('\n', ' / ') for l in u.labels()][:60]})
        return p

    def note(self, *a):
        s = ' '.join(str(x) for x in a)
        self.j['notes'].append(s)
        print('…', s, flush=True)

    def save(self, u=None):
        if u is not None:
            try:
                self.j['user_id'] = u.user_id()
            except Exception:  # noqa: BLE001
                pass
            self.j['console_errors'] = u.errors[-20:]
            self.j['console_tail'] = [c for c in u.console if 'version' in c.lower()][-10:]
        with open(os.path.join(self.dir, 'run.json'), 'w', encoding='utf-8') as f:
            json.dump(self.j, f, ensure_ascii=False, indent=1)


def texts(u):
    return [n['label'].replace('\n', ' / ') for n in u.nodes() if n['label']]


def link(u, label):
    n = u.scroll_to([label], role='button')
    u.tap_node(n)
    u.sleep(1.4)
    u.wait_settle(0.8, timeout=10)


def burst(u, r, tag, n=6, gap=0.35):
    """Частые снимки после нажатия — поймать уведомление сверху (~2 с)."""
    seen = []
    for i in range(n):
        p = r.shot(u, '%s_%d' % (tag, i))
        seen.append(texts(u)[:12])
        u.sleep(gap)
    return seen


def step_main(vp):
    r = Run('main', vp)
    u = ux.open(vp, lang='ru')
    same_origin = []
    u.page.on('request', lambda q: same_origin.append(q.url) if 'version' in q.url else None)
    u.page.on('response', lambda q: same_origin.append('%s -> %s %s' % (q.url, q.status, q.headers.get('content-type')))
              if 'version' in q.url else None)
    try:
        u.start_guest('Тедди')
        r.j['pressed'] = u.pressed
        r.shot(u, 'main')
        # профиль
        u.open_profile()
        r.shot(u, 'profile_top')
        r.j['profile'] = texts(u)
        u.page.mouse.move(u.viewport[0] / 2, u.viewport[1] * 0.6)
        u.page.mouse.wheel(0, u.viewport[1] * 0.6)
        u.sleep(0.9)
        r.shot(u, 'profile_scrolled')
        r.j['profile_scrolled'] = texts(u)
        # рост
        link(u, 'Рост и развитие')
        r.shot(u, 'growth')
        r.shot(u, 'growth_header', clip=(0, 0, u.viewport[0], 70))
        r.j['growth'] = texts(u)
        u.back()
        u.sleep(1.0)
        # дневник
        link(u, 'Дневник')
        r.shot(u, 'diary')
        r.j['diary'] = texts(u)
        u.back()
        u.sleep(1.0)
        # подарок и задания дня
        link(u, 'Подарок и задания дня')
        u.sleep(1.0)
        r.shot(u, 'daily')
        r.j['daily'] = texts(u)
        u.try_tap(['Закрыть'], exact=True, role='button')
        u.sleep(1.2)
        # настройки
        u.open_settings()
        r.shot(u, 'settings_top')
        r.shot(u, 'settings_header', clip=(0, 0, u.viewport[0], 70))
        r.j['settings'] = texts(u)
        try:
            u.scroll_to(['Версия'])
        except ux.UXError as e:
            r.note('версия: ', e)
        u.sleep(2.0)
        r.shot(u, 'settings_version')
        r.j['settings_version'] = [t for t in texts(u) if 'Версия' in t or re.search(r'\d+\.\d+', t)]
        r.j['version_requests'] = list(same_origin)
        # выход гостя
        n = u.scroll_to([re.compile(r'^Выйти')], role='button')
        r.shot(u, 'settings_signout_row')
        u.tap_node(n)
        u.sleep(1.3)
        r.shot(u, 'signout_warning')
        r.j['signout_warning'] = texts(u)
        r.j['signout_buttons'] = [(n['label'], n['x'], n['y'], n['w'], n['h'])
                                  for n in u.nodes() if n['role'] == 'button']
        u.try_tap(['Отмена'], exact=True, role='button')
        u.sleep(1.2)
        # привязка почты
        try:
            n = u.scroll_to(['Сохранить мишку через почту'])
            u.tap_node(n)
            u.sleep(1.5)
            r.shot(u, 'link_email')
            r.j['link_email'] = texts(u)
            r.j['link_email_nodes'] = [(n['label'][:40], n['role'], n['x'], n['y'], n['w'], n['h'])
                                       for n in u.nodes()][:30]
            u.back()
            u.sleep(1.2)
        except ux.UXError as e:
            r.note('привязка почты:', e)
        if not u.find(u.T_IN_SETTINGS, visible=False):
            u.ensure_main()
            u.open_settings()
        try:
            n = u.scroll_to(['Условия использования'])
            u.tap_node(n)
            u.sleep(1.5)
            r.shot(u, 'legal_terms')
            u.back()
            u.sleep(1.0)
        except ux.UXError as e:
            r.note('правовые:', e)
        u.ensure_main()
        u.sleep(1.0)
        # поделиться
        u.tap_label(['Поделиться'], exact=True, role='button', settle=1.5)
        u.wait_settle(1.0)
        r.shot(u, 'share_card')
        r.j['share'] = texts(u)
        if u.fields():
            u.fill_field(0, 'ZZZZZZ')
            u.try_tap(['Ввести'], exact=True, role='button')
            u.sleep(1.8)
            r.shot(u, 'share_wrong_code')
            r.j['share_wrong'] = texts(u)
        u.ensure_main()
        u.sleep(1.0)
        # обучение: неверный ответ
        u.open_learning()
        u.sleep(1.2)
        child = u.find([re.compile(r'^🎈'), re.compile(r'Ребёнок до')], role='button')
        if child:
            u.tap_node(child)
            u.sleep(1.3)
        cats = [n for n in u.nodes() if n['role'] == 'button' and n['label'] and
                not n['label'].startswith(('Назад', 'Закрыть'))]
        if cats:
            u.tap_node(cats[0])
            u.sleep(1.3)
            lv = u.find([re.compile(r'^(1|Уровень 1)\b')], role='button')
            if lv:
                u.tap_node(lv)
                u.sleep(1.5)
                r.shot(u, 'learn_q1')
                r.j['learn_q1'] = texts(u)
                opts = [n for n in u.nodes() if n['role'] == 'button' and n['label'] and
                        not n['label'].startswith(('Назад', 'Закрыть'))]
                r.j['learn_opts'] = [o['label'] for o in opts]
                wrong_done = right_done = False
                for o in opts:
                    u.tap_node(o)
                    u.sleep(0.25)
                    labs = texts(u)
                    if any('Не угадали' in t for t in labs):
                        if not wrong_done:
                            r.shot(u, 'learn_wrong_0_25s')
                            u.sleep(1.0)
                            r.shot(u, 'learn_wrong_1_25s')
                            r.j['learn_wrong'] = texts(u)
                            wrong_done = True
                        u.sleep(0.8)
                        continue
                    r.shot(u, 'learn_right_0_25s')
                    u.sleep(0.8)
                    r.shot(u, 'learn_right_1_05s')
                    r.j['learn_right'] = texts(u)
                    right_done = True
                    break
                r.note('обучение: неверный', wrong_done, 'верный', right_done)
        # закрыть лист обучения
        for _ in range(6):
            if u.is_main() and not u.find(['Задание', 'Кто будет играть', 'Цвета и формы'], role=None):
                break
            bs = [n for n in u.nodes() if n['role'] == 'button' and not n['label'].strip() and
                  n['x'] < 70 and 60 < n['y'] < u.viewport[1] * 0.5]
            if bs:
                u.tap_node(min(bs, key=lambda n: n['y']))
            else:
                u.page.keyboard.press('Escape')
            u.sleep(1.0)
        u.ensure_main()
        # кухня новорождённого
        u.go_room('kitchen')
        u.sleep(1.5)
        r.shot(u, 'kitchen')
        r.j['kitchen_buttons'] = [n['label'] for n in u.nodes() if n['role'] == 'button' and n['label']]
    finally:
        r.save(u)
        u.close()


def step_girl(vp):
    r = Run('girl', vp)
    u = ux.open(vp, lang='ru')
    try:
        u.start_guest('Тедди')
        r.j['pressed'] = u.pressed
        u.set_hero_via_tile('girl')
        r.shot(u, 'main_girl')
        u.go_room('kitchen')
        u.sleep(1.5)
        r.shot(u, 'kitchen_girl')
        r.j['kitchen_buttons'] = [n['label'] for n in u.nodes() if n['role'] == 'button' and n['label']]
        if u.try_tap(['Бутылочка'], exact=True, role='button'):
            r.j['bottle'] = burst(u, r, 'bottle')
        u.ensure_main()
        u.go_room('bath')
        u.sleep(1.5)
        r.shot(u, 'bath_girl')
        r.j['bath_buttons'] = [n['label'] for n in u.nodes() if n['role'] == 'button' and n['label']]
        for b in ('Подгузник', 'Искупаться'):
            if u.try_tap([b], exact=True, role='button'):
                r.j[b] = burst(u, r, 'bath_' + b)
                u.sleep(2.0)
    finally:
        r.save(u)
        u.close()


def step_state(vp):
    """Сохранённый профиль тестировщика (настоящая девочка af2cc20b, новая
    учётка не создаётся): кухня «Бутылочка», фото в «Поделиться», версия."""
    import importlib.util
    spec = importlib.util.spec_from_file_location(
        'profile_scenario', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'profile.py'))
    P = importlib.util.module_from_spec(spec)  # сценарий тестировщика: close_popups
    spec.loader.exec_module(P)
    P.AREA = AREA
    r = Run('state', vp)
    sp = ux.out('profile', 'state_%s.json' % vp)
    u = ux.open(vp, lang='ru', fresh=False, state=sp)
    reqs = []
    u.page.on('request', lambda q: reqs.append(q.url) if 'version' in q.url else None)
    try:
        u.wait_for(u.T_PAW + ['Забрать', 'Пропустить', 'Закрыть'], timeout=60)
        P.close_popups(u, P.Run('verify_tmp', vp), 'load')
        r.shot(u, 'main')
        u.go_room('kitchen')
        u.sleep(1.5)
        r.shot(u, 'kitchen')
        r.j['kitchen_buttons'] = [n['label'] for n in u.nodes() if n['role'] == 'button' and n['label']]
        if u.try_tap(['Бутылочка'], exact=True, role='button'):
            r.j['bottle'] = burst(u, r, 'bottle', n=4)
        u.ensure_main()
        u.tap_label(['Поделиться'], exact=True, role='button', settle=1.5)
        u.wait_settle(1.0)
        r.shot(u, 'share_card')
        r.j['share'] = texts(u)
        u.ensure_main()
        u.open_settings()
        try:
            u.scroll_to(['Версия'])
        except ux.UXError:
            pass
        u.sleep(3.0)
        r.shot(u, 'version')
        r.j['version_texts'] = [t for t in texts(u) if 'Версия' in t or re.search(r'\d+\.\d+', t)]
        r.j['version_requests'] = reqs
        r.j['console_teddy'] = [c for c in u.console if 'TeddyTales' in c or 'верс' in c or 'ersion' in c][-15:]
        u.ensure_main()
    finally:
        r.save(u)
        u.close()


def step_age(vp):
    """Сохранённый профиль девочки af2cc20b: возраст в шапке и в профиле
    против длительностей в «Рост и развитие»."""
    import importlib.util
    spec = importlib.util.spec_from_file_location(
        'profile_scenario', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'profile.py'))
    P = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(P)
    P.AREA = AREA
    r = Run('age', vp)
    sp = ux.out('profile', 'state_%s.json' % vp)
    u = ux.open(vp, lang='ru', fresh=False, state=sp)
    try:
        u.wait_for(u.T_PAW + ['Забрать', 'Пропустить', 'Закрыть'], timeout=60)
        P.close_popups(u, P.Run('verify_tmp', vp), 'load')
        r.j['time_utc'] = time.strftime('%Y-%m-%d %H:%M:%S', time.gmtime())
        r.shot(u, 'main', title='UTC ' + r.j['time_utc'])
        u.open_profile()
        r.shot(u, 'profile')
        r.j['profile'] = texts(u)
        link(u, 'Рост и развитие')
        r.shot(u, 'growth')
        r.j['growth'] = texts(u)
        u.ensure_main()
    finally:
        r.save(u)
        u.close()


def step_link(vp):
    """Новый гость «Связка» → настройки → «Сохранить мишку через почту» →
    почта и пароль → что показано → «Выйти» → вход по почте → тот же мишка?"""
    r = Run('link', vp)
    u = ux.open(vp, lang='ru')
    email = 'uxtest.0612.profile.v1@example.com'
    pw = 'UxTest-0612-pass'
    try:
        u.start_guest('Связка')
        uid0 = u.user_id()
        r.j['guest_user'] = uid0
        r.shot(u, 'main_guest')
        u.open_settings()
        n = u.scroll_to(['Сохранить мишку через почту'])
        u.tap_node(n)
        u.sleep(1.5)
        u.fill_field(0, email)
        u.fill_field(1, pw)
        u.sleep(0.4)
        r.shot(u, 'link_filled')
        sub = [n for n in u.nodes() if n['role'] == 'button' and n['label'].startswith('Сохранить мишку')]
        u.tap_node(max(sub, key=lambda n: n['y']))
        ux.log_account('guest-linked-email', tester=os.environ.get('UX_TESTER'), user_id=uid0,
                       email=email, password=pw, name='Связка', viewport=vp,
                       note='гость привязал почту в «Сохранить мишку через почту»')
        for i in range(5):
            u.sleep(1.0)
            r.shot(u, 'link_after_%d' % i)
        r.j['after_link'] = texts(u)
        u.wait_settle(1.0, timeout=10)
        # что теперь в настройках и профиле
        if not u.find(u.T_IN_SETTINGS, visible=False):
            u.back()
            u.sleep(1.0)
        r.shot(u, 'settings_after_link')
        r.j['settings_after_link'] = texts(u)
        u.ensure_main()
        u.open_profile()
        r.shot(u, 'profile_after_link')
        r.j['profile_after_link'] = texts(u)
        # выход
        u.open_settings()
        n = u.scroll_to([re.compile(r'^Выйти')], role='button')
        u.tap_node(n)
        u.sleep(1.3)
        r.shot(u, 'signout_dialog_linked')
        r.j['signout_dialog_linked'] = texts(u)
        b = [n for n in u.nodes() if n['role'] == 'button' and n['label'].startswith('Выйти') and n['y'] > 150]
        if b:
            u.tap_node(max(b, key=lambda n: n['y']))
        u.sleep(3.0)
        r.shot(u, 'after_signout')
        r.j['after_signout'] = texts(u)
        res = u.login_email(email, pw, name='Связка')
        r.j['login'] = res
        u.sleep(1.5)
        r.shot(u, 'after_login')
        r.j['after_login'] = texts(u)
        r.j['user_after_login'] = u.user_id()
        r.note('гость', uid0, '→ после входа', r.j['user_after_login'], 'вход:', res)
        u.open_profile()
        r.shot(u, 'profile_after_login')
        r.j['profile_after_login'] = texts(u)
        u.ensure_main()
    finally:
        r.save(u)
        u.close()


if __name__ == '__main__':
    step = sys.argv[1] if len(sys.argv) > 1 else 'main'
    vp = sys.argv[2] if len(sys.argv) > 2 else 'small'
    {'main': step_main, 'girl': step_girl, 'state': step_state, 'age': step_age,
     'link': step_link}[step](vp)
