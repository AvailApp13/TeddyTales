"""Проверки ушей мальчика v4 (`boy_ears.py`, заказчик 08.12).

    python3 tool/rive/test_boy_ears.py
"""
import copy
import math
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import boy_ears  # noqa: E402
import rebuild_rig as rr  # noqa: E402

K, T = rr.TEX_K, rr.TEX_T


def _alpha(fn):
    return np.asarray(Image.open(os.path.join(boy_ears.SRC, fn)).convert('RGBA'))[..., 3]


def _px(p):
    return int(round((p[1] - T[1]) / K)), int(round((p[0] - T[0]) / K))


def test_sheets():
    # листы — кадр слоёв 1333 × 2000, как у всех слоёв тела
    for fn in boy_ears.FILES.values():
        a = _alpha(fn)
        assert a.shape == (2000, 1333)
        assert (a > 127).sum() > 20000


def test_left_is_mirror_of_right():
    # левое ухо — зеркало правого (+6 %): площади близки
    l, r = (_alpha(f) > 127 for f in (boy_ears.FILES['ear_left_img'], boy_ears.FILES['ear_right_img']))
    assert 1.0 < l.sum() / r.sum() < 1.25


def test_install_changes_only_ears():
    chain, contacts, seams = copy.deepcopy(rr.CHAIN), list(rr.EAR_HOOD_CONTACTS), copy.deepcopy(rr.SEAMS)
    pin_r = rr.EAR_PIN_R
    assert pin_r == (4, 62)                         # прежний радиус (девочка) — по умолчанию
    try:
        boy_ears.install(rr)
        for old, new in zip(chain, rr.CHAIN):
            if old[0] in boy_ears.CHAIN:
                assert new[2:] == boy_ears.CHAIN[old[0]]
                assert new[1] == old[1]                 # родитель прежний
            else:
                assert new == old
        assert rr.EAR_HOOD_CONTACTS == boy_ears.EAR_HOOD_CONTACTS
        assert rr.EAR_PIN_R == (4.0, 30.0)
        changed = [i for i, (a, b) in enumerate(zip(seams, rr.SEAMS)) if a != b]
        assert len(changed) == 2 and all(rr.SEAMS[i][2][0].startswith('ear_') for i in changed)
    finally:
        rr.CHAIN[:], rr.EAR_HOOD_CONTACTS[:], rr.SEAMS[:] = chain, contacts, seams
        rr.EAR_PIN_R = pin_r


def test_chain_shorter_and_lower():
    # цепочка уха на 8–14 % короче прежней, кончик ниже, основание то же
    old = {'l': [(420, 322), (388, 290), (362, 261), (340, 238)], 'r': [(605, 322), (637, 290), (665, 260), (688, 236)]}
    for s in 'lr':
        pts = [boy_ears.CHAIN[f'ear_{s}1'][0]] + [boy_ears.CHAIN[f'ear_{s}{i}'][1] for i in (1, 2, 3)]
        assert pts[0] == old[s][0]
        ln = sum(math.dist(pts[i], pts[i + 1]) for i in range(3))
        ln0 = sum(math.dist(old[s][i], old[s][i + 1]) for i in range(3))
        assert 0.86 < ln / ln0 < 0.92
        assert pts[3][1] > old[s][3][1]


def test_tip_and_contacts_on_ear():
    # кончик цепочки и стыки с капюшоном лежат на рисунке уха
    for s, fn in (('l', 'bear_ear_left.png'), ('r', 'bear_ear_right.png')):
        a = _alpha(fn)
        y, x = _px(boy_ears.CHAIN[f'ear_{s}3'][1])
        assert a[y, x] > 200
    for (x_, y_), fn in zip(boy_ears.EAR_HOOD_CONTACTS, ('bear_ear_left.png', 'bear_ear_right.png')):
        y, x = _px((x_, y_))
        assert _alpha(fn)[y - 6:y + 7, x - 6:x + 7].max() > 127


if __name__ == '__main__':
    for name, fn in list(globals().items()):
        if name.startswith('test_'):
            fn()
            print('ok', name)
