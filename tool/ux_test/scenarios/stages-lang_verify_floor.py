"""Перепроверка stages-lang-04: цены с цифрой 4 в ленте «Пол» / «Стены» (маленький телефон, en).

Сохранённый гость прогона en_small; лента образцов пролистывается пальцем.
Новых учёток не создаёт.
"""
import json
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(__file__), '..'))
import ux  # noqa: E402

OUT = ux.out('stages-lang', 'verify', 'floor_small', 'x')[:-2]
STATE = ux.out('stages-lang', 'verify', 'en_small', 'state.json')
LOG = {}

u = ux.open('small', lang='en', fresh=False, state=STATE)
try:
    u.ensure_main()
    u.sleep(5.0)
    u.try_tap(['Close'], exact=True, role='button')
    u.sleep(1.5)
    u.ensure_main()
    u.open_furnish()
    u.sleep(1.0)
    W, H = u.viewport
    for tab in ('Floor', 'Walls'):
        u.tap_label([tab], exact=True, role='button')
        u.sleep(1.5)
        for k in range(3):
            u.page.mouse.move(W / 2, 600)
            u.page.mouse.wheel(220, 0)
            u.sleep(1.2)
            p = os.path.join(OUT, 'F_%s_%d.jpg' % (tab.lower(), k))
            u.shot(p)
            LOG[p] = [(n['label'].replace('\n', ' / '), round(n['x'])) for n in u.nodes()
                      if n['role'] == 'button' and n['y'] > 540 and 0 <= n['x'] < W]
finally:
    with open(os.path.join(OUT, 'log.json'), 'w', encoding='utf-8') as f:
        json.dump(LOG, f, ensure_ascii=False, indent=1)
    u.close()
