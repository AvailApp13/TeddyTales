"""Область «Профиль, рост, задания, приглашение друга, обучение, настройки,
аккаунт» (пользовательский тест 06.12).

    UX_TESTER=profile python3 tool/ux_test/scenarios/profile.py profile small
    UX_TESTER=profile python3 tool/ux_test/scenarios/profile.py tasks small
    UX_TESTER=profile python3 tool/ux_test/scenarios/profile.py invite small
    UX_TESTER=profile python3 tool/ux_test/scenarios/profile.py learning small
    UX_TESTER=profile python3 tool/ux_test/scenarios/profile.py settings small
    UX_TESTER=profile python3 tool/ux_test/scenarios/profile.py delete small
    UX_TESTER=profile python3 tool/ux_test/scenarios/profile.py screens large   (и tablet)

Шаги (каждый — новый гость, кроме тех, что берут сохранённый профиль
<UX_OUT>/profile/state_<экран>.json из шага profile):
  profile  — гость; что всплывает после входа; профиль целиком (все поля:
             пол, день рождения, возраст, знак зодиака, рост, вес, кабинет,
             характер, история стадий), «Рост и развитие», «Дневник»,
             «Подарок и задания дня», переименование. Сохраняет профиль.
  tasks    — задания дня: какие выпали, забрать подарок дня, попробовать
             каждое: погладить (тап по мишке ×3), искупать, накормить,
             приготовить, пройти урок; после каждого — снова лист «Сегодня».
  invite   — «Поделиться»: карточка, код друга, буфер обмена, свой код в
             поле «Ввести», неверный код.
  learning — «Обучение»: «Кто будет играть?», категории, уровень, неверный и
             верный ответ, награда, перезагрузка — прогресс на месте.
  settings — язык ru → en → zh → ru с перезагрузкой; уведомления и тихие часы
             с перезагрузкой; «Сохранить мишку через почту» у гостя; правовые
             тексты; версия; «Выйти» у гостя — предупреждение (Отмена).
  delete   — НОВЫЙ гость-однодневка: «Удалить аккаунт» → «Удалить навсегда»
             → стартовая страница.
  tz       — гость в чужом часовом поясе (вечер/обед): «Бутылочка», «Уложить
             спать»; засчитались ли задания «вовремя» — SELECT по coin_ledger.
             python3 …/profile.py tz small ru Pacific/Auckland
  screens  — профиль, рост, дневник, «Сегодня», настройки, карточка
             «Поделиться» на другом экране (large / tablet).

Кадры — <UX_OUT>/profile/<шаг>_<экран>/NN_<что>.jpg, журнал — run.json там же.
"""
import json
import os
import re
import sys
import time

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
os.environ.setdefault('UX_TESTER', 'profile')
import ux  # noqa: E402

AREA = 'profile'

T = {
    'growth': ['Рост и развитие', 'Growth & development', '成长与发育'],
    'diary': ['Дневник', 'Diary', '日记'],
    'daily': ['Подарок и задания дня', 'Gift & daily tasks', '礼物与每日任务'],
    'settings_link': [re.compile(r'^(Настройки|Settings|设置)\n')],
    'rename': ['Изменить имя', 'Change the name', '修改名字'],
    'share': ['Поделиться', 'Share', '分享'],
    'close': ['Закрыть', 'Close', '关闭'],
    'back': ['Назад', 'Back', '返回'],
    'signout': ['Выйти', 'Sign out', '退出登录'],
    'cancel': ['Отмена', 'Cancel', '取消'],
    'delete': ['Удалить аккаунт', 'Delete account', '删除账号'],
    'delete_confirm': ['Удалить навсегда', 'Delete forever', '永久删除'],
    'link_email': ['Сохранить мишку через почту', 'Save your bear with e-mail', '用邮箱保存小熊'],
    'terms': ['Условия использования', 'Terms of use', '使用条款'],
    'privacy': ['Политика конфиденциальности', 'Privacy policy', '隐私政策'],
    'version': ['Версия', 'Version', '版本'],
    'quiet': ['Тихие часы', 'Quiet hours', '免打扰'],
    'skip_start': ['Пропустить и посмотреть', 'Skip and explore', '跳过'],
    'claim': [re.compile(r'^(Забрать|Claim|领取)')],
}


class Run:
    """Журнал шага: кадры по порядку, проверки, всплывшее."""

    def __init__(self, step, vp):
        self.step, self.vp = step, vp
        self.dir = ux.out(AREA, '%s_%s' % (step, vp))
        os.makedirs(self.dir, exist_ok=True)
        self.n = 0
        self.j = {'step': step, 'viewport': vp, 'started': time.strftime('%Y-%m-%d %H:%M:%S'),
                  'frames': [], 'checks': [], 'notes': []}

    def shot(self, u, what, **kw):
        self.n += 1
        p = os.path.join(self.dir, '%02d_%s.jpg' % (self.n, what))
        u.shot(p, **kw)
        self.j['frames'].append({'file': p, 'what': what, 'labels': [l.replace('\n', ' / ') for l in u.labels()][:80]})
        return p

    def check(self, name, ok, detail=''):
        self.j['checks'].append({'check': name, 'ok': bool(ok), 'detail': detail})
        print(('OK   ' if ok else 'FAIL ') + name + (' — ' + str(detail) if detail else ''), flush=True)

    def note(self, *a):
        s = ' '.join(str(x) for x in a)
        self.j['notes'].append(s)
        print('…', s, flush=True)

    def save(self, u=None):
        if u is not None:
            self.j['user_id'] = u.user_id()
            self.j['console_errors'] = u.errors[-20:]
            self.j['log'] = u.log[-80:]
        with open(os.path.join(self.dir, 'run.json'), 'w', encoding='utf-8') as f:
            json.dump(self.j, f, ensure_ascii=False, indent=1)


def state_path(vp):
    return ux.out(AREA, 'state_%s.json' % vp)


def page_shots(u, r, what, max_pages=6):
    """Снимать экран, листая колесом вниз, пока подписи меняются."""
    W, H = u.viewport
    prev = None
    for i in range(max_pages):
        r.shot(u, '%s_p%d' % (what, i))
        sig = tuple((n['label'], round(n['y'])) for n in u.nodes())
        if sig == prev:
            break
        prev = sig
        u.page.mouse.move(W / 2, H * 0.6)
        u.page.mouse.wheel(0, H * 0.7)
        u.sleep(0.8)
    # обратно наверх
    for _ in range(max_pages):
        u.page.mouse.wheel(0, -H)
        u.sleep(0.2)
    u.sleep(0.6)


def all_texts(u):
    return [n['label'].replace('\n', ' / ') for n in u.nodes() if n['label']]


def coins(u):
    """Монеты в шапке главного экрана (первая подпись из одних цифр)."""
    for n in u.nodes():
        if re.fullmatch(r'\d{1,6}', n['label'].strip()) and n['y'] < 80:
            return int(n['label'].strip())
    return None


def reload(u, wait=('Главная', 'Home', '首页')):
    u.page.reload(wait_until='load')
    u.page.wait_for_function("() => !!document.querySelector('flt-semantics-placeholder, flt-semantics')",
                             timeout=120000)
    u.enable_semantics()
    try:
        u.wait_for(list(wait), timeout=60)
    except ux.UXError:
        pass
    u.wait_settle(1.0, timeout=20)


def close_popups(u, r, tag, calm_s=4.0, timeout=40):
    """После загрузки: снять всё, что всплыло поверх (окна приходят с
    задержкой), и записать что. Главный экран должен простоять calm_s без окон."""
    seen = []
    end = time.time() + timeout
    calm_since = None
    while time.time() < end:
        ns = u.nodes()
        popup = (not u.is_main(ns)) or u._dialog_open(ns) or u.find(T['claim'], nodes=ns) \
            or u.find(['Тебя пригласил друг?', 'invited you', '朋友', 'Сегодня', 'Today', '今天'], exact=True, nodes=ns)
        if not popup:
            calm_since = calm_since or time.time()
            if time.time() - calm_since >= calm_s:
                break
            u.sleep(0.4)
            continue
        calm_since = None
        seen.append([n['label'].replace('\n', ' / ') for n in ns if n['label']][:12])
        r.shot(u, '%s_popup' % tag)
        for g in (['Пропустить', 'Skip', '跳过'], T['close'], ['Позже', 'Later', '稍后'], ['Не сейчас', 'Not now', '暂不']):
            b = u.find(g, exact=True, role='button', nodes=ns)
            if b:
                u.tap_node(b)
                break
        else:
            u.page.keyboard.press('Escape')
        u.sleep(1.3)
    r.note('%s: всплыло %d окон: %s' % (tag, len(seen), seen))
    return seen


def open_profile_link(u, key):
    n = u.scroll_to(T[key] if key != 'settings_link' else T['settings_link'], role='button')
    u.tap_node(n)
    u.sleep(1.2)
    u.wait_settle(0.8, timeout=10)


# ---------------------------------------------------------------------- шаги
def step_profile(vp, lang='ru'):
    r = Run('profile', vp)
    u = ux.open(vp, lang=lang)
    try:
        r.shot(u, 'start')
        u.start_guest('Тедди')
        r.j['onboard_pressed'] = u.pressed
        r.note('по пути к главному экрану нажато:', u.pressed)
        r.check('после входа всплывают «Тебя пригласил друг?» и «Сегодня» (решение 3, известно)',
                True, u.pressed)
        r.shot(u, 'main')
        r.j['coins_main'] = coins(u)
        u.open_profile()
        page_shots(u, r, 'profile')
        r.j['profile_texts'] = all_texts(u)
        # прокрутка до конца — все подписи, в том числе за краем
        txt = [n['label'].replace('\n', ' / ') for n in u.nodes() if n['label']]
        r.j['profile_all_nodes'] = txt
        # рост
        open_profile_link(u, 'growth')
        page_shots(u, r, 'growth')
        r.j['growth_texts'] = all_texts(u)
        u.back()
        u.sleep(0.8)
        open_profile_link(u, 'diary')
        page_shots(u, r, 'diary', max_pages=3)
        r.j['diary_texts'] = all_texts(u)
        u.back()
        u.sleep(0.8)
        open_profile_link(u, 'daily')
        u.sleep(1.5)
        r.shot(u, 'daily')
        r.j['daily_texts'] = all_texts(u)
        u.try_tap(T['close'], exact=True, role='button')
        u.sleep(1.0)
        # переименование: пусто, длинное, нормальное
        n = u.find(T['rename'], visible=False)
        if n and n['y'] < 0:
            for _ in range(8):
                u.page.mouse.wheel(0, -600)
                u.sleep(0.2)
        u.tap_label(T['rename'], role='button')
        u.sleep(1.0)
        r.shot(u, 'rename_dialog')
        u.fill_field(0, '')
        u.sleep(0.4)
        r.shot(u, 'rename_empty')
        u.try_tap(['Сохранить', 'Save', '保存'], exact=True, role='button')
        u.sleep(1.2)
        r.shot(u, 'rename_empty_save')
        u.fill_field(0, 'Мишутка')
        u.try_tap(['Сохранить', 'Save', '保存'], exact=True, role='button')
        u.sleep(2.0)
        r.shot(u, 'rename_saved')
        r.j['after_rename'] = all_texts(u)
        r.check('новое имя видно в профиле', any('Мишутка' in t for t in all_texts(u)))
        u.ensure_main()
        u.sleep(0.8)
        r.shot(u, 'main_after_rename')
        r.check('новое имя видно в шапке главного экрана', any('Мишутка' in t for t in all_texts(u)))
        u.save_state(state_path(vp))
        r.save(u)
    finally:
        r.save(u)
        u.close()


def step_tasks(vp, lang='ru'):
    r = Run('tasks', vp)
    u = ux.open(vp, lang=lang)
    try:
        u.start_guest('Тедди')
        r.j['user'] = u.user_id()
        c0 = coins(u)

        def daily(tag):
            u.ensure_main()
            u.open_profile()
            open_profile_link(u, 'daily')
            u.sleep(1.5)
            p = r.shot(u, 'daily_' + tag)
            t = all_texts(u)
            r.j.setdefault('daily', {})[tag] = t
            return t

        t = daily('start')
        claim = u.find(T['claim'])
        if claim:
            u.tap_node(claim)
            u.sleep(2.0)
            r.shot(u, 'daily_claimed')
        u.ensure_main()
        u.sleep(1.0)
        r.j['coins'] = {'start': c0, 'after_claim': coins(u)}
        r.shot(u, 'main_after_claim')
        # погладить: три тапа по мишке в игровой
        for i in range(3):
            u.tap_bear()
            u.sleep(2.5)
        r.shot(u, 'after_pet3')
        r.j['coins']['after_pet3'] = coins(u)
        daily('after_pet')
        # искупать: ванная
        u.ensure_main()
        u.go_room('bath')
        u.sleep(1.0)
        r.shot(u, 'bath')
        r.j['bath_buttons'] = [n['label'] for n in u.nodes() if n['role'] == 'button']
        for b in (['Искупаться', 'Bath', '洗澡'], ['Подгузник', 'Diaper', '尿布']):
            if u.try_tap(b, exact=True, role='button'):
                u.sleep(12)
                r.shot(u, 'bath_after_' + b[0])
        daily('after_wash')
        # кухня: что есть у этой стадии
        u.ensure_main()
        u.go_room('kitchen')
        u.sleep(1.0)
        r.shot(u, 'kitchen')
        r.j['kitchen_buttons'] = [n['label'] for n in u.nodes() if n['role'] == 'button']
        if u.try_tap(['Бутылочка', 'Bottle', '奶瓶'], exact=True, role='button'):
            u.sleep(8)
            r.shot(u, 'kitchen_bottle')
        daily('after_bottle')
        # урок: детская категория, уровень 1 — до конца (верные ответы ищем перебором)
        u.ensure_main()
        u.go_room('play')
        r.j['learn'] = play_level(u, r, 'tasks')
        close_learning(u)
        daily('after_learn')
        u.ensure_main()
        r.j['coins']['end'] = coins(u)
        r.shot(u, 'main_end')
    finally:
        r.save(u)
        u.close()


def play_level(u, r, tag, max_q=12):
    """Обучение → «Ребёнок до 12» → первая категория → уровень 1 → ответить
    сначала неверно (перебор вариантов), потом верно. Вернуть журнал."""
    log = {'steps': []}
    u.open_learning()
    u.sleep(1.0)
    r.shot(u, tag + '_learn_gate')
    log['gate'] = all_texts(u)
    child = u.find([re.compile(r'^🎈'), re.compile(r'Ребёнок до|Child under|儿童')], role='button')
    if child:
        u.tap_node(child)
        u.sleep(1.2)
    r.shot(u, tag + '_learn_categories')
    log['categories'] = all_texts(u)
    cats = [n for n in u.nodes() if n['role'] == 'button' and n['label'] and
            not n['label'].startswith(('Назад', 'Back', '返回', 'Закрыть', 'Close'))]
    if not cats:
        return log
    u.tap_node(cats[0])
    u.sleep(1.2)
    r.shot(u, tag + '_learn_levels')
    log['levels'] = all_texts(u)
    lv = u.find([re.compile(r'^(1|Уровень 1|Level 1)\b')], role='button')
    if lv is None:
        btns = [n for n in u.nodes() if n['role'] == 'button' and not n['label'].startswith(('Назад', 'Back'))]
        lv = btns[0] if btns else None
    if lv is None:
        return log
    u.tap_node(lv)
    u.sleep(1.2)
    r.shot(u, tag + '_learn_q1')
    for q in range(max_q):
        ns = u.nodes()
        texts = [n['label'] for n in ns if n['label']]
        prog = [t for t in texts if re.search(r'Задание \d+ из \d+|Task \d+ of|\d+ / \d+', t)]
        opts = [n for n in ns if n['role'] == 'button' and n['label'] and
                not n['label'].startswith(('Назад', 'Back', '返回', 'Закрыть', 'Close'))]
        if not opts:
            log['steps'].append({'q': q, 'end': texts[:20]})
            break
        before = tuple(texts)
        answered = None
        for k, o in enumerate(opts):
            u.tap_node(o)
            u.sleep(1.6)
            after = [n['label'] for n in u.nodes() if n['label']]
            wrong = any('Не угадали' in a or 'Try again' in a or '再试' in a for a in after)
            if q == 0 and k == 0:
                r.shot(u, tag + '_learn_first_answer')
            if wrong:
                if not log.get('wrong_shot'):
                    log['wrong_shot'] = r.shot(u, tag + '_learn_wrong')
                continue
            answered = (k, o['label'], after[:15])
            break
        log['steps'].append({'q': q, 'progress': prog, 'answered': answered})
        u.sleep(1.0)
        if q in (0, 4):
            r.shot(u, tag + '_learn_after_q%d' % (q + 1))
        labs = u.labels()
        if any(re.search(r'Уровень пройден|Level complete|通关', t) for t in labs) or \
                (any('★' in t for t in labs) and not any(re.search(r'Задание \d+ из|Task \d+ of', t) for t in labs)):
            log['done_shot'] = r.shot(u, tag + '_learn_level_done')
            break
    r.shot(u, tag + '_learn_end')
    log['end'] = all_texts(u)
    return log


def close_learning(u, tries=6):
    """Закрыть лист обучения: стрелка «назад» слева вверху листа — кнопка без
    подписи (стенд по подписи её не найдёт)."""
    for _ in range(tries):
        if u.is_main() and not u.find(['Задание', 'Кто будет играть', 'Цвета и формы', 'Игры'], role=None):
            break
        bs = [n for n in u.nodes() if n['role'] == 'button' and not n['label'].strip() and
              n['x'] < 70 and 60 < n['y'] < u.viewport[1] * 0.5]
        if bs:
            u.tap_node(min(bs, key=lambda n: n['y']))
        else:
            u.page.keyboard.press('Escape')
        u.sleep(1.0)
    u.ensure_main()


def step_invite(vp, lang='ru'):
    r = Run('invite', vp)
    u = ux.open(vp, lang=lang)
    try:
        u.ctx.grant_permissions(['clipboard-read', 'clipboard-write'], origin=u._origin.rstrip('/'))
        u.start_guest('Тедди')
        r.j['pressed'] = u.pressed
        r.shot(u, 'main')
        u.tap_label(T['share'], exact=True, role='button', settle=1.5)
        u.wait_settle(1.0)
        r.shot(u, 'share_card')
        r.j['share_texts'] = all_texts(u)
        # код скопирован?
        try:
            clip = u.page.evaluate('() => navigator.clipboard.readText()')
        except Exception as e:  # noqa: BLE001
            clip = 'ошибка: %s' % e
        r.j['clipboard_on_open'] = clip
        r.note('буфер обмена при открытии карточки:', clip)
        cc = u.find(['Код скопирован', 'Code copied', '已复制'])
        if cc:
            u.tap_node(cc)
            u.sleep(1.0)
            r.shot(u, 'code_tapped')
            try:
                r.j['clipboard_after_tap'] = u.page.evaluate('() => navigator.clipboard.readText()')
            except Exception as e:  # noqa: BLE001
                r.j['clipboard_after_tap'] = str(e)
        # свой код в поле «Ввести»
        own = re.findall(r'\b[A-Z0-9]{5,8}\b', ' '.join(r.j['share_texts']))
        r.j['codes_seen'] = own
        if u.fields():
            u.fill_field(0, own[0] if own else 'ABCDEF')
            u.try_tap(['Ввести', 'Enter', '输入'], exact=True, role='button')
            u.sleep(2.0)
            r.shot(u, 'own_code')
            r.j['own_code_texts'] = all_texts(u)
            u.fill_field(0, 'ZZZZZZ')
            u.try_tap(['Ввести', 'Enter', '输入'], exact=True, role='button')
            u.sleep(2.0)
            r.shot(u, 'wrong_code')
            r.j['wrong_code_texts'] = all_texts(u)
            u.fill_field(0, '')
            u.try_tap(['Ввести', 'Enter', '输入'], exact=True, role='button')
            u.sleep(1.5)
            r.shot(u, 'empty_code')
        # «Поделиться» внутри карточки
        b = [n for n in u.nodes() if n['role'] == 'button' and n['label'].split('\n')[0] in T['share']]
        if b:
            bb = max(b, key=lambda n: n['y'])
            u.tap_node(bb)
            u.sleep(2.0)
            r.shot(u, 'share_pressed')
            r.j['after_share_press'] = all_texts(u)
        u.ensure_main()
        r.shot(u, 'main_after')
        # иконка кнопки «Поделиться» в шапке: крупно, несколько раз
        n = u.find(T['share'], exact=True, role='button')
        if n:
            for i in range(4):
                r.shot(u, 'share_icon_%d' % i, clip=(n['x'] - 4, n['y'] - 4, n['w'] + 8, n['h'] + 8))
                u.sleep(2.0)
    finally:
        r.save(u)
        u.close()


def step_learning(vp, lang='ru'):
    r = Run('learning', vp)
    sp = state_path(vp)
    u = ux.open(vp, lang=lang, fresh=not os.path.exists(sp), state=sp if os.path.exists(sp) else None)
    try:
        if u.has(T['skip_start']):
            u.start_guest('Тедди')
        else:
            u.wait_for(u.T_PAW + ['Забрать', 'Пропустить'], timeout=60)
            close_popups(u, r, 'load')
        c0 = coins(u)
        log = play_level(u, r, 'run1')
        r.j['run1'] = log
        close_learning(u)
        c1 = coins(u)
        r.j['run1'] = log
        r.j['coins'] = {'before': c0, 'after_level': c1}
        # прогресс после перезагрузки
        reload(u)
        close_popups(u, r, 'reload')
        u.open_learning()
        u.sleep(1.0)
        r.shot(u, 'after_reload_gate')
        r.j['after_reload_gate'] = all_texts(u)
        child = u.find([re.compile(r'^🎈')], role='button')
        if child:
            u.tap_node(child)
            u.sleep(1.2)
        r.shot(u, 'after_reload_categories')
        r.j['after_reload_categories'] = all_texts(u)
        cats = [n for n in u.nodes() if n['role'] == 'button' and n['label'] and
                not n['label'].startswith(('Назад', 'Back', '返回'))]
        if cats:
            u.tap_node(cats[0])
            u.sleep(1.2)
            r.shot(u, 'after_reload_levels')
            r.j['after_reload_levels'] = all_texts(u)
        # повтор пройденного уровня — монеты не даются
        log2 = play_level(u, r, 'run2')
        r.j['run2'] = log2
        close_learning(u)
        r.j['coins']['after_repeat'] = coins(u)
        # «Взрослый»: список игр
        u.open_learning()
        u.sleep(1.0)
        ad = u.find([re.compile(r'^🧸')], role='button')
        if ad is None:
            u.back()
            u.sleep(0.8)
            ad = u.find([re.compile(r'^🧸')], role='button')
        if ad:
            u.tap_node(ad)
            u.sleep(1.2)
            r.shot(u, 'adult_games')
            r.j['adult_games'] = all_texts(u)
            g = u.find([re.compile(r'Пазлы|Puzzle')], role='button')
            if g:
                u.tap_node(g)
                u.sleep(1.5)
                r.shot(u, 'adult_puzzle')
                r.j['adult_puzzle'] = all_texts(u)
        u.ensure_main()
    finally:
        r.save(u)
        u.close()


def switches(u):
    """Переключатели настроек: [(подпись строки, вкл/выкл, y)]."""
    ns = u.nodes()
    sw = [n for n in ns if n['role'] == 'switch']
    out = []
    for s in sw:
        row = [n for n in ns if n['role'] in ('group', 'text') and n['label'] and
               abs((n['y'] + n['h'] / 2) - (s['y'] + s['h'] / 2)) < 18 and n['x'] < s['x']]
        lab = row[0]['label'].replace('\n', ' / ') if row else '?'
        out.append((lab, s.get('checked'), round(s['y'])))
    return out


def switch_states(u):
    return u.page.evaluate("""() => [...document.querySelectorAll('flt-semantics[role=switch], [role=switch]')]
        .map(e => { const r = e.getBoundingClientRect(); return {checked: e.getAttribute('aria-checked'), y: Math.round(r.y), x: Math.round(r.x)}; })""")


def step_settings(vp, lang='ru'):
    r = Run('settings', vp)
    sp = state_path(vp)
    u = ux.open(vp, lang=lang, fresh=not os.path.exists(sp), state=sp if os.path.exists(sp) else None)
    try:
        if u.has(T['skip_start']):
            u.start_guest('Тедди')
        else:
            u.wait_for(u.T_PAW + ['Забрать', 'Пропустить'], timeout=60)
            close_popups(u, r, 'load')
        u.open_settings()
        page_shots(u, r, 'settings')
        r.j['settings_texts'] = [n['label'].replace('\n', ' / ') for n in u.nodes() if n['label']]
        r.j['switches_before'] = switch_states(u)
        # уведомления: выключить «Хочет играть», включить/выключить «Тихие часы»
        sw = sorted(switch_states(u), key=lambda s: s['y'])
        r.note('переключатели до:', sw)
        W, H = u.viewport
        targets = sw[1:2] + [s for s in sw if s['y'] > sw[0]['y']][7:8]   # «Хочет играть», «Тихие часы»
        for s in targets:
            u.tap(s['x'] + 20, s['y'] + 12)
            u.sleep(1.2)
        r.shot(u, 'switches_toggled')
        r.j['switches_after_toggle'] = switch_states(u)
        r.j['popup_after_toggle'] = all_texts(u)[:30]
        u.ensure_main()
        reload(u)
        close_popups(u, r, 'reload1')
        u.open_settings()
        r.shot(u, 'settings_after_reload')
        r.j['switches_after_reload'] = switch_states(u)
        # язык: en → перезагрузка → zh → перезагрузка → ru
        for code, word in (('en', 'Settings'), ('zh', '设置'), ('ru', 'Настройки')):
            n = u.scroll_to(u.LANG_NAMES[code], exact=True)
            u.tap_node(n)
            u.sleep(2.0)
            u.wait_settle(1.0)
            r.shot(u, 'lang_%s_settings' % code)
            u.ensure_main()
            u.sleep(1.0)
            r.shot(u, 'lang_%s_main' % code)
            reload(u, wait=('Главная', 'Home', '首页'))
            close_popups(u, r, 'reload_' + code)
            u.wait_settle(1.5)
            r.shot(u, 'lang_%s_after_reload' % code)
            r.j['lang_%s_after_reload' % code] = all_texts(u)[:30]
            u.open_profile()
            u.sleep(1.0)
            page_shots(u, r, 'lang_%s_profile' % code, max_pages=4)
            r.j['lang_%s_profile' % code] = [n['label'].replace('\n', ' / ') for n in u.nodes() if n['label']]
            u.open_settings()
        # «Сохранить мишку через почту»
        n = u.scroll_to(T['link_email'])
        r.shot(u, 'link_email_row')
        u.tap_node(n)
        u.sleep(1.5)
        r.shot(u, 'link_email_open')
        r.j['link_email_texts'] = all_texts(u)
        if u.fields():
            u.fill_field(0, 'not-an-email')
            if len(u.fields()) > 1:
                u.fill_field(1, '123')
            u.sleep(0.5)
            r.shot(u, 'link_email_filled_bad')
            sub = [n for n in u.nodes() if n['role'] == 'button' and
                   re.search(r'Сохранить|Привязать|Save|Link|保存', n['label'])]
            if sub:
                u.tap_node(max(sub, key=lambda n: n['y']))
                u.sleep(2.0)
                r.shot(u, 'link_email_bad_submit')
                r.j['link_email_bad_submit'] = all_texts(u)
        u.back()
        u.sleep(1.0)
        if not u.find(u.T_IN_SETTINGS, visible=False):
            u.ensure_main()
            u.open_settings()
        # правовые тексты
        for key in ('terms', 'privacy'):
            n = u.scroll_to(T[key])
            u.tap_node(n)
            u.sleep(1.5)
            page_shots(u, r, 'legal_' + key, max_pages=3)
            r.j['legal_' + key] = all_texts(u)[:40]
            u.back()
            u.sleep(1.0)
        # версия
        try:
            n = u.scroll_to(T['version'])
        except ux.UXError:
            n = None
        r.shot(u, 'version')
        r.j['version_texts'] = [t for t in all_texts(u) if re.search(r'Версия|Version|版本|\d+\.\d+', t)]
        # выход гостя — предупреждение, Отмена
        n = u.scroll_to([re.compile(r'^(Выйти|Sign out|退出登录)')], role='button')
        u.tap_node(n)
        u.sleep(1.2)
        r.shot(u, 'signout_guest_warning')
        r.j['signout_warning'] = all_texts(u)
        u.try_tap(T['cancel'], exact=True, role='button')
        u.sleep(1.0)
        # удалить — только показать окно и «Оставить»
        n = u.scroll_to(T['delete'])
        u.tap_node(n)
        u.sleep(1.2)
        r.shot(u, 'delete_dialog')
        r.j['delete_dialog'] = all_texts(u)
        u.try_tap(['Оставить', 'Keep', '保留'], exact=True, role='button')
        u.sleep(1.0)
        r.shot(u, 'delete_kept')
    finally:
        r.save(u)
        u.close()


def step_delete(vp, lang='ru'):
    r = Run('delete', vp)
    u = ux.open(vp, lang=lang)
    try:
        u.start_guest('Удаляшка')
        uid = u.user_id()
        r.j['deleted_user'] = uid
        ux.log_account('guest-deleted', tester=os.environ.get('UX_TESTER'), user_id=uid,
                       note='удалён в тесте «Удалить аккаунт»')
        u.open_settings()
        n = u.scroll_to(T['delete'])
        u.tap_node(n)
        u.sleep(1.2)
        r.shot(u, 'delete_dialog')
        u.tap_label(T['delete_confirm'], exact=True, role='button', settle=0.5)
        t0 = time.time()
        frames = []
        while time.time() - t0 < 25:
            frames.append(r.shot(u, 'after_confirm_%04.1f' % (time.time() - t0)))
            if u.has(T['skip_start']):
                break
            u.sleep(1.0)
        r.j['seconds_to_start'] = round(time.time() - t0, 1)
        r.check('после удаления — стартовая страница', u.has(T['skip_start']), r.j['seconds_to_start'])
        r.j['local_user_after'] = u.user_id()
        reload(u, wait=T['skip_start'])
        r.shot(u, 'after_reload')
        r.check('после перезагрузки — снова стартовая', u.has(T['skip_start']))
    finally:
        r.save(u)
        u.close()


def step_screens(vp, lang='ru'):
    r = Run('screens', vp)
    u = ux.open(vp, lang=lang)
    try:
        u.start_guest('Тедди')
        r.shot(u, 'main', zones=True)
        u.open_profile()
        page_shots(u, r, 'profile')
        open_profile_link(u, 'growth')
        page_shots(u, r, 'growth', max_pages=3)
        u.back()
        u.sleep(0.8)
        open_profile_link(u, 'daily')
        u.sleep(1.5)
        r.shot(u, 'daily')
        u.try_tap(T['close'], exact=True, role='button')
        u.sleep(1.0)
        u.open_settings()
        page_shots(u, r, 'settings')
        n = u.scroll_to([re.compile(r'^(Выйти|Sign out|退出登录)')], role='button')
        u.tap_node(n)
        u.sleep(1.2)
        r.shot(u, 'signout_warning')
        u.try_tap(T['cancel'], exact=True, role='button')
        u.ensure_main()
        u.tap_label(T['share'], exact=True, role='button', settle=1.5)
        r.shot(u, 'share_card')
        u.ensure_main()
        u.open_learning()
        r.shot(u, 'learning_gate')
        u.ensure_main()
    finally:
        r.save(u)
        u.close()


def step_tz(vp, lang='ru', tz='Pacific/Auckland'):
    """Задания «вовремя»: гость в часовом поясе, где сейчас вечер (20–23) или
    обед, — «Уложить спать» в спальне и «Бутылочка» на кухне. Начислено ли
    «вовремя» — смотреть потом SELECT по coin_ledger (reason like 'rhythm:%')."""
    r = Run('tz_' + tz.replace('/', '_'), vp)
    # стенд всегда открывает с Europe/Moscow — подменяем пояс при создании контекста
    from playwright.sync_api._generated import Browser
    orig = Browser.new_context

    def new_context(self, *a, **kw):
        kw['timezone_id'] = tz
        return orig(self, *a, **kw)
    Browser.new_context = new_context
    u = ux.open(vp, lang=lang)
    Browser.new_context = orig
    try:
        r.j['local_time'] = u.page.evaluate('() => new Date().toString()')
        u.start_guest('Тедди')
        r.j['user'] = u.user_id()
        u.ensure_main()
        u.open_profile()
        open_profile_link(u, 'daily')
        u.sleep(1.5)
        r.shot(u, 'daily_start')
        r.j['daily_start'] = all_texts(u)
        u.ensure_main()
        u.go_room('kitchen')
        r.shot(u, 'kitchen')
        if u.try_tap(['Бутылочка', 'Bottle', '奶瓶'], exact=True, role='button'):
            u.sleep(8)
            r.shot(u, 'kitchen_bottle')
        u.ensure_main()
        u.go_room('bedroom')
        r.shot(u, 'bedroom')
        if u.try_tap(['Уложить спать', 'Put to bed', '哄睡'], exact=True, role='button'):
            u.sleep(6)
            r.shot(u, 'bedroom_asleep')
        u.ensure_main()
        u.open_profile()
        open_profile_link(u, 'daily')
        u.sleep(1.5)
        r.shot(u, 'daily_end')
        r.j['daily_end'] = all_texts(u)
    finally:
        r.save(u)
        u.close()


STEPS = {'profile': step_profile, 'tasks': step_tasks, 'invite': step_invite, 'learning': step_learning,
         'settings': step_settings, 'delete': step_delete, 'screens': step_screens, 'tz': step_tz}

if __name__ == '__main__':
    step = sys.argv[1] if len(sys.argv) > 1 else 'profile'
    vp = sys.argv[2] if len(sys.argv) > 2 else 'small'
    lang = sys.argv[3] if len(sys.argv) > 3 else 'ru'
    if step == 'tz' and len(sys.argv) > 4:
        step_tz(vp, lang, sys.argv[4])
    else:
        STEPS[step](vp, lang)
