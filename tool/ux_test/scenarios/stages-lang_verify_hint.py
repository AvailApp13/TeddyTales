"""Перепроверка stages-lang-07: подсказка мишки на кухне по-английски (маленький телефон).

Открывает сохранённого гостя прогона en_small, стадия «ребёнок» плиткой, кухня →
«Ready meals», перебирает блюда (тап по тарелкам слева и справа) и снимает
каждую подсказку. Новых учёток не создаёт.
"""
import json
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(__file__), '..'))
import ux  # noqa: E402

OUT = ux.out('stages-lang', 'verify', 'hint_small', 'x')[:-2]
STATE = ux.out('stages-lang', 'verify', 'en_small', 'state.json')
LOG = {'hints': []}


def hint(u):
    return [l.replace('\n', ' ') for l in u.labels() if len(l) > 30 and ('—' in l or '!' in l)]


u = ux.open('small', lang='en', fresh=False, state=STATE)
try:
    u.ensure_main()
    u.sleep(5.0)
    u.try_tap(['Close'], exact=True, role='button')
    u.sleep(1.5)
    u.ensure_main()
    u.go_room('play')
    u.sleep(2.0)
    u.shot(os.path.join(OUT, 'H_start.jpg'))
    u.set_hero_via_tile('boy')
    u.set_stage_via_tile('child')
    for i in range(1, 9):
        for _ in range(4):
            u.go_room('kitchen')
            u.sleep(1.5)
            if u.find(['Ready meals'], exact=True, role='button'):
                break
            u.sleep(3.5)
        u.tap_label(['Ready meals'], exact=True, role='button')
        u.sleep(2.5)
        h = hint(u)
        p = os.path.join(OUT, 'H%02d.jpg' % i)
        u.shot(p)
        LOG['hints'].append({'file': p, 'labels': h})
        with open(os.path.join(OUT, 'log.json'), 'w', encoding='utf-8') as f:
            json.dump(LOG, f, ensure_ascii=False, indent=1)
        if any('pasta' in l for l in h):
            break
        u.sleep(3.5)
        u.go_room('play')
        u.sleep(1.0)
finally:
    with open(os.path.join(OUT, 'log.json'), 'w', encoding='utf-8') as f:
        json.dump(LOG, f, ensure_ascii=False, indent=1)
    u.close()
