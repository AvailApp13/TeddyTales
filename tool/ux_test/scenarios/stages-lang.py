"""Область «Стадии 1–5 во всех комнатах и полный проход на английском и
китайском» (stages-lang). Только смотрит и нажимает как игрок — код,
сборку и сервер не меняет.

    UX_TESTER=stages-lang python3 tool/ux_test/scenarios/stages-lang.py stages large
    UX_TESTER=stages-lang python3 tool/ux_test/scenarios/stages-lang.py lang small en
    UX_TESTER=stages-lang python3 tool/ux_test/scenarios/stages-lang.py lang tablet zh

stages — один гость (по умолчанию large 430×932). Герой сервера — какой
         выпал; плиткой «Мальчик/Девочка» проходим обоих. Стадия 1 — та, с
         которой рождается гость; 2…5 — кнопкой «Повзрослеть» в профиле
         (только на телефоне; ответ сервера может откатить — шапка
         записывается на каждом снимке). На каждой стадии четыре комнаты:
         снимок с рамками зон, холст мишки, кнопки комнаты, надпись стадии в
         шапке, набор колец ухода; на кухне — «Готовые блюда» / «Приготовить»,
         в ванной — ответ «В туалет» / «Искупаться» (на стадиях 1–2).
         Плитка стадии ленты НЕ трогается: вид идёт от стадии.
lang   — один гость с языком браузера en или zh: стартовая страница,
         заставки (каждое окно), главный экран, кольца, лапа, магазин и
         категория, обустройство (вкладки), обучение (вход и категория),
         «Мишки», кухня, ванная, спальня, профиль (пролистан), рост,
         дневник, подарок дня, настройки (пролистаны), «Поделиться»; потом
         «Повзрослеть» до стадии 3 — кухня с блюдами и готовкой, ванная.
         Все подписи экрана — в texts.json; автопроверки: кириллица в en/zh,
         латиница в zh, CJK в en, цены и числа с цифрой 4 (правило Китая),
         узлы за краем экрана.

Кадры — <UX_OUT>/stages-lang/<часть>_<экран>[_<язык>]/, итоги — results.json там же.
Каждый запуск создаёт одного гостя (журнал accounts.jsonl).
"""
import json
import os
import re
import sys
import time

os.environ.setdefault('UX_TESTER', 'stages-lang')
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
import ux  # noqa: E402

AREA = 'stages-lang'
RES = {}
DIR = None
U = None

STAGE_TITLES = {
    'ru': ['Новорождённый', 'Ползающий малыш', 'Первые шаги', 'Подрастающий', 'Взрослый'],
    'en': ['Newborn', 'Crawling baby', 'First steps', 'Growing up', 'Grown-up'],
    'zh': None,   # читается из app_zh.arb
}
ROOM_BUTTONS_ALL = [
    'Бутылочка', 'Готовые блюда', 'Приготовить', 'Искупаться', 'Подгузник', 'В туалет',
    'Уложить спать', 'Разбудить']
RINGS = {'ru': ['Игра', 'Еда', 'Гигиена', 'Сон'], 'en': ['Play', 'Food', 'Hygiene', 'Sleep'],
         'zh': ['玩耍', '食物', '卫生', '睡眠']}


def _arb(lang):
    p = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..', 'lib', 'l10n', 'app_%s.arb' % lang)
    try:
        return json.load(open(p, encoding='utf-8'))
    except Exception:  # noqa: BLE001
        return {}


ARB = {k: _arb(k) for k in ('ru', 'en', 'zh')}
for _k in ('en', 'zh', 'ru'):
    if ARB[_k]:
        STAGE_TITLES[_k] = [ARB[_k].get(x) for x in ('stageNewborn', 'stageCrawling', 'stageFirstSteps',
                                                       'stageGrowing', 'stageAdult')]
# подписи кнопок комнат на трёх языках — из arb
for _key in ('kitchenBottle', 'feedTabReady', 'feedTabCook', 'bathActionWash', 'bathActionDiaper',
             'bathActionToilet', 'bedroomActionSleep', 'bedroomActionWake', 'bathDiaper', 'bathToilet',
             'bathWash'):
    for _k in ('en', 'zh'):
        v = ARB[_k].get(_key)
        if isinstance(v, str) and v not in ROOM_BUTTONS_ALL:
            ROOM_BUTTONS_ALL.append(v)


def P(name):
    return os.path.join(DIR, name)


def note(key, val):
    RES[key] = val
    print('  %s: %s' % (key, json.dumps(val, ensure_ascii=False)[:260]), flush=True)


def save():
    with open(P('results.json'), 'w', encoding='utf-8') as f:
        json.dump(RES, f, ensure_ascii=False, indent=1)


def safe(name, fn, *a, **kw):
    t0 = time.time()
    try:
        r = fn(*a, **kw)
        RES.setdefault('parts', {})[name] = {'ok': True, 's': round(time.time() - t0)}
        return r
    except Exception as e:  # noqa: BLE001
        RES.setdefault('parts', {})[name] = {'ok': False, 'error': repr(e)[:400], 's': round(time.time() - t0)}
        print('  !! %s: %r' % (name, e), flush=True)
        try:
            U.shot(P('ERR_%s.jpg' % name))
            U.dump(P('ERR_%s.txt' % name))
        except Exception:  # noqa: BLE001
            pass
        try:
            U.ensure_main()
        except Exception:  # noqa: BLE001
            pass
    finally:
        save()


# ------------------------------------------------------------ помощники
def texts(u, visible=True):
    W, H = u.viewport
    out = []
    for n in u.nodes():
        if not n['label']:
            continue
        if visible and (n['x'] + n['w'] <= 0 or n['y'] + n['h'] <= 0 or n['x'] >= W or n['y'] >= H):
            continue
        out.append(n)
    return out


CYR = re.compile(r'[А-Яа-яЁё]')
CJK = re.compile(r'[㐀-鿿]')
LAT = re.compile(r'[A-Za-z]{2,}')
LAT_OK = re.compile(r'^(TeddyTales|Teddy|JOY|SLOW|Apple|Google|WeChat|QQ|Alipay|ID|App|Store|e?-?mail|iPhone|iPad|'
                    r'Android|OK|PDF|VIP|MB|KB|GB|ICP|Huawei|Xiaomi|OPPO|vivo|Rive|TT|UTC|GMT|AM|PM)$', re.I)
STRIP = re.compile(r'^(\d+\n|Мальчик|Девочка|Ребёнок|Новорождённый|Малыш|Подрос)')  # лента эмоций — не предмет


def lang_checks(screen, nodes, lang, W):
    """Автопроверки подписей экрана: чужой алфавит, цифра 4 в числах, выход за край."""
    issues = []
    for n in nodes:
        lab = n['label']
        if STRIP.match(lab) and n['y'] > 300:
            continue
        if lab.startswith('Тедди') or lab.startswith('Teddy') or lab.startswith('泰迪'):
            pass
        one = lab.replace('\n', ' / ')
        if lang in ('en', 'zh') and CYR.search(lab) and 'Тедди' not in lab and 'Тедди' != lab:
            issues.append({'kind': 'cyrillic', 'screen': screen, 'text': one[:120]})
        if lang == 'en' and CJK.search(lab):
            issues.append({'kind': 'cjk_in_en', 'screen': screen, 'text': one[:120]})
        if lang == 'zh':
            words = [w for w in LAT.findall(lab) if not LAT_OK.match(w)]
            if words:
                issues.append({'kind': 'latin_in_zh', 'screen': screen, 'text': one[:120], 'words': words[:6]})
        for num in re.findall(r'(?<![\d.,])\d[\d\s.,]*', lab):
            digits = re.sub(r'\D', '', num)
            if '4' in digits:
                issues.append({'kind': 'digit4', 'screen': screen, 'text': one[:120], 'number': num.strip()})
        if n['role'] in ('text', 'button') and (n['x'] < -2 or n['x'] + n['w'] > W + 2) and n['y'] < 2000:
            issues.append({'kind': 'off_edge', 'screen': screen, 'text': one[:80],
                           'box': [round(n['x']), round(n['y']), round(n['w']), round(n['h'])]})
    return issues


SHOTS = []


def snap(u, name, zones=False, title=None):
    """Снимок + подписи экрана + автопроверки (для прохода языка)."""
    path = P('%02d_%s.jpg' % (len(SHOTS), name))
    u.shot(path, zones=zones, title=title)
    ns = texts(u)
    rec = {'name': name, 'shot': path, 'labels': [n['label'].replace('\n', ' / ') for n in ns]}
    SHOTS.append(rec)
    lang = getattr(u, 'lang', 'ru')
    iss = lang_checks(name, ns, lang, u.viewport[0])
    if iss:
        RES.setdefault('issues', []).extend(iss)
    with open(P('texts.json'), 'w', encoding='utf-8') as f:
        json.dump(SHOTS, f, ensure_ascii=False, indent=1)
    return path


def new_labels(u, before, wait=2.5):
    """Подписи, появившиеся после действия (уведомления сверху, реплики)."""
    end = time.time() + wait
    seen = []
    while time.time() < end:
        for l in u.labels():
            if l not in before and l not in seen:
                seen.append(l)
        u.sleep(0.25)
    return [s.replace('\n', ' / ') for s in seen]


def stage_text(u):
    titles = [t for v in STAGE_TITLES.values() if v for t in v if t]
    for n in u.nodes():
        lab = n['label'].strip()
        if n['y'] < 120 and lab in titles:
            return lab
    return None


def header_text(u):
    return [n['label'].replace('\n', ' / ') for n in u.nodes() if n['label'] and n['y'] < 70]


def room_buttons(u):
    out = []
    for n in u.nodes():
        if n['role'] != 'button' or n['y'] < u.viewport[1] * 0.75:
            continue
        lab = n['label'].split('\n')[0]
        if any(lab.startswith(b) for b in ROOM_BUTTONS_ALL):
            out.append({'label': n['label'].replace('\n', ' / '),
                        'box': [round(n['x']), round(n['y']), round(n['w']), round(n['h'])]})
    return out


def rings_set(u):
    """Открыть кольца ухода и записать, какие есть (через 3 с свернутся сами)."""
    try:
        u.open_room_menu()
    except Exception:  # noqa: BLE001
        return None
    u.sleep(0.5)
    labs = [n['label'].replace('\n', ' / ') for n in u.nodes() if n['label'] and n['y'] < 160 and
            any(n['label'].startswith(r) for v in RINGS.values() for r in v)]
    return labs


def wait_rings_folded(u, timeout=6):
    end = time.time() + timeout
    while time.time() < end:
        if not u.find(u.T_RINGS_HIDE):
            return True
        u.sleep(0.4)
    return False


def hero_tile(u):
    t = u._strip_tile(('Мальчик', 'Девочка'))
    return None if t is None else ('girl' if t['label'].startswith('Девочка') else 'boy')


def to_play(u):
    u.ensure_main()
    for _ in range(4):
        if u._strip_tile(('Мальчик', 'Девочка')):
            return
        u.go_room('play')
        u.sleep(1.2)
    raise ux.UXError('не попал в игровую: %s' % u.labels()[:20])


def bear_box(u):
    c = u.bear_canvas()
    return None if not c else [round(c['x']), round(c['y']), round(c['w']), round(c['h'])]


def onboard_with_shots(u, name, prefix='onb'):
    """Стартовая → «Пропустить…» → каждое окно заставки снимаем перед нажатием."""
    u.wait_for(u.T_SKIP, timeout=60)
    u.wait_settle(1.0, timeout=10)
    snap(u, prefix + '_start')
    u.tap_label(u.T_SKIP)
    end = time.time() + 120
    named = False
    pressed = []
    last_sig = None
    calm = 0
    hero = None
    extra = ['起名字', '起名', '保存']   # китайские подписи, которых нет в ux.ONBOARD_BUTTONS
    while time.time() < end:
        ns = u.nodes()
        # лапа видна и под карточкой рождения — главный экран, только если
        # кнопок заставки нет
        has_btn = any(u.find(b, exact=True, role='button', nodes=ns) for b in u.ONBOARD_BUTTONS + extra)
        if not has_btn and u.is_main(ns) and not u._dialog_open(ns):
            calm += 1
            if calm >= 3:
                break
            u.sleep(0.4)
            continue
        calm = 0
        labs = [n['label'] for n in ns if n['label']]
        for l in labs:
            low = l.lower()
            if hero is None and any(k in low for k in ('девочка', 'girl', '女孩', '女宝')):
                hero = 'girl'
            elif hero is None and any(k in low for k in ('мальчик', 'boy', '男孩', '男宝')):
                hero = 'boy'
        btn = None
        stuck = len(pressed) >= 3 and len(set(pressed[-3:])) == 1
        order = (['Позже', 'Later', '稍后', 'Пропустить', 'Skip', '跳过', 'Закрыть', 'Close', '关闭'] if stuck else []) \
            + extra + u.ONBOARD_BUTTONS
        for b in order:
            btn = u.find(b, exact=True, role='button', nodes=ns)
            if btn and not (stuck and btn['label'] == pressed[-1]):
                break
            btn = None
        if btn is None:
            u.sleep(0.6)
            continue
        sig = tuple(sorted(set(labs)))
        if sig != last_sig:
            u.wait_settle(0.8, timeout=6)
            snap(u, '%s_%s' % (prefix, re.sub(r'\W+', '_', btn['label'].split('\n')[0])[:20] or 'btn'))
            last_sig = sig
        fs = [n for n in ns if n['role'] == 'textbox']
        if fs and name and not named:
            u.tap_node(fs[0])
            u.sleep(0.4)
            u.page.keyboard.type(name, delay=25)
            u.sleep(0.5)
            named = True
            snap(u, prefix + '_name_typed')
            continue
        u.tap_node(btn)
        pressed.append(btn['label'])
        u.sleep(1.3)
    u.pressed = pressed
    u.account = ux.log_account('guest', tester=os.environ.get('UX_TESTER'), user_id=u.user_id(), name=name,
                               viewport=u.vp_name, lang=u.lang)
    note('account', {'user': u.user_id(), 'pressed': pressed, 'server_hero': hero})
    return hero


# ------------------------------------------------------------ стадии
def visit_room(u, room, tag, hero):
    u.go_room(room)
    folded = wait_rings_folded(u)
    u.sleep(1.0)   # смена вида малыша — затухание 0,3 с
    base = '%s_%s' % (tag, room)
    st = stage_text(u)
    u.shot(P(base + '.jpg'), zones=True, title='%s · %s · шапка: %s' % (tag, room, st))
    u.dump(P(base + '.txt'))
    info = {'stage_header': st, 'header': header_text(u), 'buttons': room_buttons(u), 'bear': bear_box(u),
            'rings_folded': folded}
    if room == 'play':
        info['hero_tile'] = hero_tile(u)
    note('room_%s' % base, info)
    return info


def tap_room_button(u, label_variants, tag, wait=3.0):
    n = u.find(label_variants, role='button')
    if not n:
        return None
    before = set(u.labels())
    u.tap_node(n)
    got = new_labels(u, before, wait=wait)
    path = P('%s.jpg' % tag)
    u.shot(path)
    return {'pressed': n['label'].replace('\n', ' / '), 'appeared': got, 'shot': path}


def ensure_stage(u, target, lang='ru'):
    """Довести стадию в шапке до target (1…5) кнопкой «Повзрослеть». Вниз не умеет."""
    titles = STAGE_TITLES[lang]
    log = []
    for _ in range(6):
        u.ensure_main()
        st = stage_text(u)
        cur = titles.index(st) + 1 if st in titles else None
        if cur is None:
            to_play(u)
            st = stage_text(u)
            cur = titles.index(st) + 1 if st in titles else None
        log.append(st)
        if cur == target:
            return {'ok': True, 'path': log}
        if cur is not None and cur > target:
            return {'ok': False, 'path': log, 'why': 'стадия выше нужной'}
        before = set(u.labels())
        u.grow_up_via_profile()
        toast = new_labels(u, before, wait=2.0)
        log.append({'toast': toast})
        u.shot(P('grow_to_%d_%d.jpg' % (target, len(log))))
        u.ensure_main()
        u.sleep(1.5)
    return {'ok': False, 'path': log}


def stages_hero(u, hero):
    to_play(u)
    u.set_hero_via_tile(hero)
    u.sleep(1.5)
    for st in range(1, 6):
        r = ensure_stage(u, st)
        note('ensure_%s_%d' % (hero, st), r)
        tag = '%s_s%d' % (hero, st)
        for room in ('play', 'kitchen', 'bath', 'bedroom'):
            info = visit_room(u, room, tag, hero)
            if room == 'play':
                info['rings'] = rings_set(u)
                wait_rings_folded(u)
                try:
                    u.shot(P(tag + '_play_bear.jpg'), clip='bear')
                except Exception:  # noqa: BLE001
                    pass
                note('room_%s_play' % tag, info)
            if room == 'kitchen':
                ex = {}
                for key, var in (('ready', ['Готовые блюда']), ('cook', ['Приготовить'])):
                    r1 = tap_room_button(u, var, '%s_kitchen_%s' % (tag, key), wait=2.5)
                    if r1:
                        ex[key] = r1
                        u.sleep(0.5)
                        u.try_tap(var, role='button')   # убрать со стола
                        u.sleep(1.0)
                note('kitchen_extra_%s' % tag, ex)
            if room == 'bath':
                ex = {}
                r1 = tap_room_button(u, ['В туалет'], '%s_bath_toilet' % tag, wait=2.5)
                if r1:
                    ex['toilet'] = r1
                if st <= 2:   # на 3+ «Искупаться» уходит на сервер и откатит стадию
                    r2 = tap_room_button(u, ['Искупаться'], '%s_bath_wash' % tag, wait=2.5)
                    if r2:
                        ex['wash'] = r2
                note('bath_extra_%s' % tag, ex)
                u.sleep(2.0)
        save()
    # стадия после прохода — ещё 5?
    note('stage_after_%s' % hero, stage_text(u))


def part_stages(vp='large'):
    global U, DIR
    DIR = ux.out(AREA, 'stages_%s' % vp)
    U = ux.open(vp)
    st_path = P('state.json')
    try:
        hero = onboard_with_shots(U, 'Тедди', prefix='s_onb')
        U.save_state(st_path)
        to_play(U)
        U.shot(P('00_main.jpg'), zones=True)
        note('server_hero_tile', hero_tile(U))
        first = hero_tile(U) or 'boy'
        safe('stages_' + first, stages_hero, U, first)
    finally:
        save()
        U.close()
    # второй герой — заново с сохранённым профилем (стадия снова 1 с сервера)
    other = 'girl' if first == 'boy' else 'boy'
    U = ux.open(vp, fresh=False, state=st_path)
    try:
        U.wait_for(U.T_PAW + ['Закрыть', 'Close', '关闭'], timeout=60)
        U.ensure_main()
        safe('stages_' + other, stages_hero, U, other)
    finally:
        save()
        U.close()


# ------------------------------------------------------------ языки
def part_lang(vp, lang):
    global U, DIR
    DIR = ux.out(AREA, 'lang_%s_%s' % (vp, lang))
    U = ux.open(vp, lang=lang)
    u = U
    try:
        name = 'Teddy' if lang == 'en' else '泰迪'
        hero = onboard_with_shots(u, name, prefix='onb')
        RES['hero'] = hero
        u.wait_settle(1.0, timeout=10)
        snap(u, 'main_first', zones=True)
        # Находка 06.12: после входа приложение переходит на русский (язык
        # учётки на сервере по умолчанию 'ru' важнее языка телефона).
        onb_labels = [l for s in SHOTS if s['name'].startswith('onb_') and s['name'] != 'onb_start'
                      for l in s['labels']]
        ru_after = sum(1 for l in onb_labels if CYR.search(l))
        note('russian_after_signin', {'cyrillic_labels_in_onboarding': ru_after,
                                      'sample': [l for l in onb_labels if CYR.search(l)][:8]})
        if ru_after:
            # как поступил бы игрок: сменить язык в настройках
            u.lang = 'ru'
            u.set_language(lang)
            u.lang = lang
            snap(u, 'main_after_lang_switch', zones=True)
            # заставки на нужном языке: выйти и войти гостем ещё раз
            # (язык теперь сохранён на телефоне и важнее языка учётки)
            u.open_profile()
            n = u.scroll_to([ARB[lang]['settingsSignOut']], role='button', exact=True)
            u.tap_node(n)
            u.sleep(1.2)
            snap(u, 'signout_dialog')
            btns = [b for b in u.nodes() if b['role'] == 'button' and
                    b['label'].split('\n')[0] == ARB[lang]['settingsSignOut']]
            if btns:
                u.tap_node(max(btns, key=lambda b: b['y']))   # кнопка в окне — ниже ссылки профиля
            u.sleep(2.0)
            SHOTS_PREFIX = 'onb2'
            hero = onboard_with_shots(u, name, prefix=SHOTS_PREFIX)
            RES['hero2'] = hero
            onb2 = [l for s in SHOTS if s['name'].startswith('onb2_') for l in s['labels']]
            note('russian_after_second_signin', sum(1 for l in onb2 if CYR.search(l)))
        u.wait_settle(1.0, timeout=10)
        snap(u, 'main', zones=True)
        safe('main_screens', lang_main, u, lang)
        safe('grow_to_3', lang_grow, u, lang)
    finally:
        save()
        u.close()


def lang_main(u, lang):
    u.open_room_menu()
    u.sleep(0.4)
    snap(u, 'rings')
    wait_rings_folded(u)
    # тап по мишке — реплика
    before = set(u.labels())
    try:
        u.tap_bear()
        got = new_labels(u, before, wait=2.0)
        note('bear_tap_appeared', got)
        snap(u, 'bear_tap')
    except Exception as e:  # noqa: BLE001
        note('bear_tap_err', repr(e))
    u.ensure_main()
    # лапа
    u.open_paw_menu()
    u.sleep(0.5)
    snap(u, 'paw_menu', zones=True)
    u.ensure_main()
    # магазин и категория
    u.open_shop()
    snap(u, 'shop')
    # карточки категорий («Мебель / 14 вещей»), не вся панель магазина
    cats = [n for n in u.nodes() if n['role'] in ('button', 'group') and n['label'] and
            re.search(r'\d', n['label']) and n['y'] > u.viewport[1] * 0.5 and
            n['w'] < u.viewport[0] * 0.5 and n['label'].count('\n') == 1]
    if cats:
        u.tap_node(sorted(cats, key=lambda n: n['x'])[0])
        u.sleep(1.2)
        u.wait_settle(0.8, timeout=8)
        snap(u, 'shop_cat1')
        # растянуть магазин вверх, чтобы видеть больше карточек
        u.swipe(u.viewport[0] / 2, u.viewport[1] * 0.42, u.viewport[0] / 2, u.viewport[1] * 0.1, ms=400)
        u.sleep(1.0)
        snap(u, 'shop_cat1_tall')
        # вкладки категорий: вторая и третья
        for i, key in ((1, 'shop_cat2'), (2, 'shop_cat3')):
            tabs = [n for n in u.nodes() if n['role'] == 'button' and n['label'] and '\n' not in n['label']
                    and n['y'] < u.viewport[1] * 0.5 and n['y'] > 60]
            tabs = sorted(tabs, key=lambda n: (round(n['y'] / 10), n['x']))
            if len(tabs) > i + 2:
                u.tap_node(tabs[i + 1])
                u.sleep(1.2)
                snap(u, key)
        # карточка вещи — «Рассмотреть»
        n = u.find(['Рассмотреть', 'View', 'Take a look', '查看', '看看'], role='button')
        if n:
            u.tap_node(n)
            u.sleep(1.5)
            snap(u, 'shop_item')
            u.back()
            u.sleep(0.8)
    u.ensure_main()
    # обустройство
    u.open_furnish()
    u.sleep(0.8)
    snap(u, 'furnish', zones=True)
    for key in ('Стены', 'Пол'):
        k_en = {'Стены': 'Walls', 'Пол': 'Floor'}[key]
        k_zh = {'Стены': ARB['zh'].get('furnishTabWalls', '墙'), 'Пол': ARB['zh'].get('furnishTabFloor', '地板')}[key]
        if u.try_tap([k_en, k_zh, key], exact=True, role='button'):
            u.sleep(1.0)
            snap(u, 'furnish_' + k_en.lower())
    u.ensure_main()
    # обучение
    u.open_learning()
    u.sleep(1.0)
    snap(u, 'learning')
    btns = [n for n in u.nodes() if n['role'] == 'button' and n['label'] and n['y'] > 150]
    if btns:
        u.tap_node(sorted(btns, key=lambda n: n['y'])[0])
        u.sleep(1.2)
        snap(u, 'learning_cat')
        btns = [n for n in u.nodes() if n['role'] == 'button' and n['label'] and n['y'] > 120]
        if btns:
            u.tap_node(sorted(btns, key=lambda n: n['y'])[0])
            u.sleep(2.0)
            snap(u, 'learning_game')
    for _ in range(4):
        if u.is_main():
            break
        u.back()
        u.sleep(0.6)
    u.ensure_main()
    # «Мишки»
    u.open_catalog()
    u.sleep(0.8)
    snap(u, 'catalog')
    u.ensure_main()
    # комнаты
    for room in ('kitchen', 'bath', 'bedroom', 'play'):
        u.go_room(room)
        wait_rings_folded(u)
        u.sleep(0.8)
        snap(u, 'room_' + room, zones=True)
    # «Поделиться»
    if u.try_tap(['Поделиться', 'Share', '分享'], exact=True, role='button'):
        u.sleep(1.5)
        snap(u, 'share')
        u.ensure_main()
    # профиль и пролистанный
    u.open_profile()
    snap(u, 'profile')
    for i in range(1, 5):
        u.page.mouse.move(u.viewport[0] / 2, u.viewport[1] * 0.6)
        u.page.mouse.wheel(0, u.viewport[1] * 0.5)
        u.sleep(0.8)
        snap(u, 'profile_p%d' % i)
    # рост, дневник, подарок дня
    for key, var in (('growth', ['Рост и развитие', 'Growth', '成长']), ('diary', ['Дневник', 'Diary', '日记']),
                     ('daily', ['Подарок и задания', 'Gift', 'gift', '礼物', '每日'])):
        try:
            n = u.scroll_to(var, max_swipes=6)
        except Exception:  # noqa: BLE001
            try:
                u.page.mouse.wheel(0, -3000)
                u.sleep(0.6)
                n = u.scroll_to(var, max_swipes=6)
            except Exception:  # noqa: BLE001
                note('no_link_' + key, u.labels()[:30])
                continue
        u.tap_node(n)
        u.sleep(1.5)
        u.wait_settle(0.8, timeout=6)
        snap(u, key)
        if key == 'growth':
            u.page.mouse.move(u.viewport[0] / 2, u.viewport[1] * 0.6)
            u.page.mouse.wheel(0, u.viewport[1] * 0.6)
            u.sleep(0.8)
            snap(u, 'growth_p2')
        # назад в профиль
        if u.find(u.T_CLOSE, exact=True, role='button'):
            u.tap_label(u.T_CLOSE, exact=True, role='button')
        else:
            u.back()
        u.sleep(1.0)
        if u.is_main():
            u.open_profile()
    # настройки
    u.ensure_main()
    u.open_settings()
    snap(u, 'settings')
    for i in range(1, 5):
        u.page.mouse.move(u.viewport[0] / 2, u.viewport[1] * 0.6)
        u.page.mouse.wheel(0, u.viewport[1] * 0.5)
        u.sleep(0.8)
        snap(u, 'settings_p%d' % i)
    u.ensure_main()
    # выход: только окно подтверждения (не выходим)
    u.open_profile()
    try:
        n = u.scroll_to(['Выйти', 'Sign out', 'Log out', '退出'], max_swipes=8)
        u.tap_node(n)
        u.sleep(1.0)
        snap(u, 'signout_dialog')
        u.try_tap(['Отмена', 'Cancel', '取消'], exact=True, role='button')
    except Exception as e:  # noqa: BLE001
        note('signout_err', repr(e)[:200])
    u.ensure_main()


def lang_grow(u, lang):
    """Стадия 3 — кухня с блюдами и готовкой, ванная «ребёнка», уведомления роста."""
    titles = STAGE_TITLES[lang]
    toasts = []
    for i in range(2):
        before = set(u.labels())
        u.grow_up_via_profile()
        got = new_labels(u, before, wait=2.0)
        toasts.append(got)
        snap(u, 'grow_%d' % (i + 2))
        u.ensure_main()
        u.sleep(2.5)
        got2 = new_labels(u, set(u.labels()), wait=1.5)
        if got2:
            toasts.append(got2)
            snap(u, 'grow_%d_main' % (i + 2))
    note('grow_toasts', toasts)
    note('stage_header_after_grow', stage_text(u))
    u.go_room('kitchen')
    wait_rings_folded(u)
    u.sleep(0.8)
    snap(u, 'kitchen_s3', zones=True)
    for key, akey in (('ready', 'feedTabReady'), ('cook', 'feedTabCook')):
        lab = ARB[lang].get(akey)
        if lab and u.try_tap([lab], role='button'):
            u.sleep(1.8)
            snap(u, 'kitchen_s3_' + key)
            if key == 'cook':
                # первый рецепт — открыть
                rec = [n for n in u.nodes() if n['role'] in ('button', 'group') and n['label'] and
                       n['y'] < u.viewport[1] * 0.8 and n['label'] not in (lab,)]
                note('cook_nodes', [n['label'].replace('\n', ' / ') for n in rec][:20])
            u.try_tap([lab], role='button')
            u.sleep(1.0)
    u.go_room('bath')
    wait_rings_folded(u)
    u.sleep(0.8)
    snap(u, 'bath_s3', zones=True)
    tl = ARB[lang].get('bathActionToilet') or ARB[lang].get('bathToilet')
    btns = room_buttons(u)
    note('bath_s3_buttons', btns)
    for b in btns:
        if b['label'].startswith(('Wash', 'Bath', 'Take', '洗')) or (tl and b['label'].startswith(tl)):
            pass
    # «туалет» — вторая кнопка
    if len(btns) >= 2:
        before = set(u.labels())
        x, y, w, h = btns[1]['box']
        u.tap(x + w / 2, y + h / 2)
        got = new_labels(u, before, wait=2.0)
        note('bath_s3_second_btn', got)
        snap(u, 'bath_s3_toilet')
    u.go_room('bedroom')
    wait_rings_folded(u)
    u.sleep(0.8)
    snap(u, 'bedroom_s3', zones=True)
    u.go_room('play')
    wait_rings_folded(u)
    u.sleep(0.8)
    snap(u, 'play_s3', zones=True)


def main(argv):
    if not argv or argv[0] not in ('stages', 'lang'):
        print(__doc__)
        return
    if argv[0] == 'stages':
        part_stages(argv[1] if len(argv) > 1 else 'large')
    else:
        part_lang(argv[1] if len(argv) > 1 else 'small', argv[2] if len(argv) > 2 else 'en')


if __name__ == '__main__':
    main(sys.argv[1:])
