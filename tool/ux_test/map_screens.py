"""Обход экранов приложения: снимок и подписи с местами кнопок на каждом шаге.

    python3 map_screens.py small            # 375×667
    python3 map_screens.py large tablet     # несколько экранов подряд
    python3 map_screens.py small --lang en

Создаёт одного гостя на сервере (журнал accounts.jsonl). Результат:
<UX_OUT>/harness/map/<экран>/NN_шаг.jpg и map.json — из них собирается
screen_map.md (python3 map_screens.py --md). Шаги, которые не удались,
помечаются ошибкой, обход идёт дальше.
"""
from __future__ import annotations

import json
import os
import sys
import time
import traceback

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ux  # noqa: E402

MAP_DIR = os.path.join(ux.OUT_ROOT, 'harness', 'map')


class Walker:
    def __init__(self, vp, lang='ru'):
        self.vp = vp
        self.lang = lang
        self.dir = os.path.join(MAP_DIR, vp if lang == 'ru' else '%s_%s' % (vp, lang))
        os.makedirs(self.dir, exist_ok=True)
        self.steps = []
        self.u = None

    def snap(self, name, how):
        u = self.u
        i = len(self.steps)
        shot = os.path.join(self.dir, '%02d_%s.jpg' % (i, name))
        nodes = u.nodes()
        u.shot(shot)
        self.steps.append({'i': i, 'name': name, 'how': how, 'shot': shot,
                           'nodes': [{k: (round(v) if isinstance(v, float) else v) for k, v in n.items()
                                      if k in ('label', 'role', 'x', 'y', 'w', 'h')}
                                     for n in nodes if n['label'] or n['role'] in ('button', 'textbox')]})
        print('[%s] %02d %s' % (self.vp, i, name), flush=True)

    def step(self, name, how, fn):
        try:
            fn()
            self.u.wait_settle(0.6, timeout=6)
            self.snap(name, how)
            return True
        except Exception as e:  # noqa: BLE001
            self.steps.append({'i': len(self.steps), 'name': name, 'how': how,
                               'error': '%s: %s' % (type(e).__name__, str(e)[:300])})
            print('[%s] ОШИБКА %s: %s' % (self.vp, name, str(e)[:200]), flush=True)
            self.u.check_alive()   # приложение потеряно — дальше обходить нечего
            try:
                self.u.shot(os.path.join(self.dir, 'err_%s.jpg' % name))
                self.u.ensure_main(timeout=12)
            except Exception:  # noqa: BLE001
                pass
            return False

    def run(self):
        u = self.u = ux.open(self.vp, lang=self.lang)
        t0 = time.time()
        try:
            self._walk()
        finally:
            self.meta = {'viewport': self.vp, 'size': list(u.viewport), 'lang': self.lang,
                         'seconds': round(time.time() - t0), 'user_id': u.user_id(),
                         'errors_console': u.errors[:10], 'failed_requests': u.failed[:10]}
            with open(os.path.join(self.dir, 'map.json'), 'w', encoding='utf-8') as f:
                json.dump({'meta': self.meta, 'steps': self.steps}, f, ensure_ascii=False, indent=1)
            u.close()

    def _walk(self):
        u = self.u
        T = u  # подписи
        self.snap('start', 'запуск приложения, чистый профиль')
        # --- вход гостем, по экранам
        self.step('birth', '«Пропустить и посмотреть приложение»', lambda: (u.tap_label(T.T_SKIP),
                  u.wait_for(['Дать имя', 'Give a name', '起名字'], timeout=40)))
        self.step('name_dialog', '«Дать имя»', lambda: (u.tap_label(['Дать имя', 'Give a name', '起名字'], exact=True),
                  u.wait_for(['Назвать', 'Name', '起名'], exact=True, timeout=10)))
        self.step('name_typed', 'ввести имя «Тедди»', lambda: u.fill_field(0, 'Тедди'))

        def after_name():
            u.tap_label(['Назвать', 'Name', '起名'], exact=True)
            u.wait_any([['Тебя пригласил друг', 'Did a friend invite', '好友邀请'], T.T_PAW], timeout=20)
        self.step('invite_popup', '«Назвать» → окно «Тебя пригласил друг?»', after_name)
        u.sleep(1.0)
        self.step('daily_popup', '«Пропустить» → окно «Сегодня»', lambda: (
            u.try_tap(['Пропустить', 'Skip', '跳过'], exact=True, timeout=5),
            u.wait_any([['Сегодня', 'Today', '今天'], T.T_PAW], timeout=15)))
        self.step('main', '«Закрыть» → главный экран (игровая)', lambda: (u.ensure_main(), u.sleep(1.0)))
        u.account = ux.log_account('guest', tester='harness/map_screens', user_id=u.user_id(), name='Тедди',
                                   viewport=self.vp, lang=self.lang)
        self.step('rings', 'нажать общий круг «Показать уход»', lambda: u.open_room_menu())
        self.step('rings_folded', 'подождать 4 с без касаний — ряд свернулся', lambda: u.sleep(4))
        self.step('paw_menu', 'нажать лапу «Главная»', lambda: u.open_paw_menu())
        self.step('paw_closed', 'нажать лапу ещё раз (крестик)', lambda: u.tap_label(T.T_PAW, exact=True, role='button'))
        # --- комнаты
        self.step('kitchen', 'кольца → «Еда»', lambda: u.go_room('kitchen'))
        self.step('kitchen_ready', 'кухня → «Готовые блюда»', lambda: u.tap_label(
            ['Готовые блюда', 'Ready meals', '现成美食', 'Бутылочка', 'Bottle'], settle=1.0))
        self.step('kitchen_back', 'закрыть лист блюд', lambda: u.ensure_main())
        self.step('kitchen_cook', 'кухня → «Приготовить»', lambda: u.tap_label(
            ['Приготовить', 'Cook', '动手做'], settle=1.0))
        self.step('kitchen_back2', 'закрыть', lambda: u.ensure_main())
        self.step('bath', 'кольца → «Гигиена»', lambda: u.go_room('bath'))
        self.step('bedroom', 'кольца → «Сон»', lambda: u.go_room('bedroom'))
        self.step('play', 'кольца → «Игра»', lambda: u.go_room('play'))
        # --- разделы лапы
        self.step('furnish', 'лапа → «Обставить»', lambda: u.open_furnish())
        for tab in (['Стены', 'Walls', '墙面'], ['Пол', 'Floor', '地板'], ['Интерьер', 'Interior', '家居']):
            self.step('furnish_' + tab[1].lower(), 'вкладка «%s»' % tab[0], lambda tab=tab: u.tap_label(tab, exact=True))
        self.step('furnish_closed', 'закрыть обустройство', lambda: u.ensure_main())
        self.step('shop', 'лапа → «Магазин»', lambda: u.open_shop())
        self.step('shop_category', 'магазин → первая категория', lambda: self._first_category())
        self.step('shop_closed', 'закрыть магазин', lambda: u.ensure_main())
        self.step('learning', 'лапа → «Обучение»', lambda: u.open_learning())
        self.step('learning_category', 'обучение → первая категория', lambda: self._first_category())
        self.step('learning_closed', 'назад', lambda: u.ensure_main())
        self.step('catalog', 'лапа → «Мишки»', lambda: u.open_catalog())
        self.step('catalog_closed', 'назад', lambda: u.ensure_main())
        # --- профиль
        self.step('profile', '«Профиль» (справа вверху)', lambda: u.open_profile())
        self.step('profile_scrolled', 'профиль, пролистать вниз', lambda: u.scroll_to(T.T_SETTINGS, exact=True))
        self.step('profile_daily', 'профиль → «Подарок и задания дня»', lambda: u.tap_label(
            ['Подарок и задания дня', 'Daily gift and tasks', '每日礼物和任务']))
        self.step('profile_daily_closed', 'закрыть', lambda: (u.try_tap(T.T_CLOSE, exact=True, timeout=3), u.sleep(0.5)))
        self.step('growth', 'профиль → «Рост и развитие»', lambda: u.tap_label(
            [__import__('re').compile(r'^(Рост и развитие|Growth & development|成长与发育)')], settle=1.0))
        self.step('growth_back', '«Назад»', lambda: (u.tap_label(T.T_BACK, exact=True), u.sleep(0.6)))
        self.step('diary', 'профиль → «Дневник»', lambda: u.tap_label(
            [__import__('re').compile(r'^(Дневник|Diary|日记)')], settle=1.0))
        self.step('diary_back', '«Назад»', lambda: (u.tap_label(T.T_BACK, exact=True), u.sleep(0.6)))
        self.step('settings', 'профиль → «Настройки»', lambda: u.open_settings())
        self.step('settings_scrolled', 'настройки, пролистать вниз', lambda: u.scroll_to(
            ['Выйти', 'Sign out', '退出登录'], exact=True))
        self.step('signout_dialog', '«Выйти» → вопрос', lambda: u.tap_label(['Выйти', 'Sign out', '退出登录'], exact=True))
        self.step('signout_cancel', 'отмена', lambda: (u.try_tap(['Отмена', 'Cancel', '取消', 'Остаться'], exact=True, timeout=3)
                                                     or u.page.keyboard.press('Escape'), u.sleep(0.6)))
        self.step('settings_back', '«Назад» ×2 → главный экран', lambda: u.ensure_main())
        self.step('rename', 'профиль → «Изменить имя»', lambda: (u.open_profile(), u.tap_label(
            ['Изменить имя', 'Change the name', '修改名字'], settle=0.8)))
        self.step('rename_closed', 'закрыть без изменений', lambda: u.ensure_main())
        self.step('share', '«Поделиться» (справа вверху)', lambda: u.tap_label(['Поделиться', 'Share', '分享'], exact=True, settle=1.2))
        self.step('share_closed', 'закрыть', lambda: u.ensure_main())
        self.step('empty_slot', 'игровая: нажать свободное место вещи (кнопка без подписи)', lambda: self._tap_slot())
        self.step('empty_slot_closed', 'закрыть', lambda: u.ensure_main())

    def _first_category(self):
        """Первая плитка в списке разделов (магазин: «Мебель», обучение: первая игра)."""
        u = self.u
        W, H = u.viewport
        cands = [n for n in u.nodes() if n['role'] == 'button' and n['label'] and n['w'] > 80
                 and 80 < n['y'] < H - 100 and '\n' in n['label']
                 and not any(k in n['label'] for k in ('Закрыть', 'Close', '关闭', 'Главная', 'показать', 'Улыбка'))]
        if not cands:
            raise ux.UXError('нет категорий: %s' % u.labels()[:15])
        n = sorted(cands, key=lambda n: (round(n['y'] / 20), n['x']))[0]
        u.say('категория «%s»' % n['label'].replace('\n', ' ')[:40])
        u.tap_node(n)
        u.sleep(1.0)

    def _tap_slot(self):
        u = self.u
        W, H = u.viewport
        c = u.bear_canvas() or {'x': 0, 'y': 0, 'w': 0, 'h': 0}
        cands = [n for n in u.nodes() if n['role'] == 'button' and not n['label'] and 40 <= n['w'] < W * 0.8
                 and n['y'] > 60]
        # не мишка (тап по мишке — реакция характера)
        cands = [n for n in cands if not (abs(n['x'] - c['x']) < 30 and abs(n['w'] - c['w']) < 40)]
        if not cands:
            raise ux.UXError('нет свободных мест без подписи')
        n = sorted(cands, key=lambda n: (n['y'], n['x']))[0]
        u.say('место вещи %s' % ([round(n[k]) for k in ('x', 'y', 'w', 'h')],))
        u.tap_node(n)
        u.sleep(1.2)


VP_ORDER = ['small', 'large', 'tablet']


def build_md(path=None):
    """Таблицы шагов по всем снятым экранам: кнопка → середина (x, y) в CSS px
    на каждом экране. Возвращает Markdown (и пишет в path)."""
    data = {}
    for vp in os.listdir(MAP_DIR):
        p = os.path.join(MAP_DIR, vp, 'map.json')
        if os.path.exists(p):
            data[vp] = json.load(open(p, encoding='utf-8'))
    vps = [v for v in VP_ORDER if v in data] + sorted(v for v in data if v not in VP_ORDER)
    order, steps = [], {}
    for vp in vps:
        for st in data[vp]['steps']:
            if st['name'] not in steps:
                steps[st['name']] = {'how': st['how']}
                order.append(st['name'])
            steps[st['name']][vp] = st
    head = '| Кнопка / поле | ' + ' | '.join('%s %s' % (v, 'x'.join(map(str, data[v]['meta']['size'])))
                                             for v in vps) + ' |'
    sep = '|---|' + '---|' * len(vps)
    out = []
    for name in order:
        r = steps[name]
        out.append('#### `%s` — %s\n' % (name, r['how']))
        shots = ', '.join('%s: `%s`' % (v, os.path.basename(r[v]['shot'])) for v in vps if v in r and 'shot' in r[v])
        errs = ['%s: %s' % (v, r[v]['error'][:140]) for v in vps if v in r and 'error' in r[v]]
        if shots:
            out.append('Снимки: ' + shots + '\n')
        for e in errs:
            out.append('⚠ ' + e + '\n')
        labels, seen = [], set()
        for v in vps:
            for n in (r.get(v) or {}).get('nodes', []):
                if n['role'] not in ('button', 'textbox'):
                    continue
                key = (n['label'] or '(поле ввода)' if n['role'] == 'textbox' else n['label']).replace('\n', ' / ')
                if not key or key in seen:
                    continue
                seen.add(key)
                labels.append(key)
        if not labels:
            out.append('')
            continue
        out.append(head)
        out.append(sep)
        for key in labels[:40]:
            cells = []
            for v in vps:
                hit = None
                for n in (r.get(v) or {}).get('nodes', []):
                    k2 = (n['label'] or '(поле ввода)' if n['role'] == 'textbox' else n['label']).replace('\n', ' / ')
                    if k2 == key and n['role'] in ('button', 'textbox'):
                        hit = n
                        break
                cells.append('%d, %d' % (hit['x'] + hit['w'] // 2, hit['y'] + hit['h'] // 2) if hit else '—')
            out.append('| %s | %s |' % (key[:60].replace('|', '/'), ' | '.join(cells)))
        out.append('')
    txt = '\n'.join(out)
    if path:
        open(path, 'w', encoding='utf-8').write(txt)
    return txt


if __name__ == '__main__':
    args = sys.argv[1:]
    if args and args[0] == '--md':
        print(build_md(args[1] if len(args) > 1 else None))
        sys.exit(0)
    lang = 'ru'
    if '--lang' in args:
        i = args.index('--lang')
        lang = args[i + 1]
        del args[i:i + 2]
    for vp in args or ['small']:
        w = Walker(vp, lang)
        try:
            w.run()
        except Exception:  # noqa: BLE001
            traceback.print_exc()
        print(json.dumps(getattr(w, 'meta', {}), ensure_ascii=False))
