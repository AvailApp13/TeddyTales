"""Проверки облегчения файла мишки (`slim.py`).

    python3 tool/rive/test_slim.py
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import slim  # noqa: E402


def test_crop_only_axes_divisible_by_align():
    # холст 1333 × 2000: ширина нечётная — не режется, высота — по сетке 16
    assert slim.crop_box((368, 1433, 1013, 1704), 1333, 2000) == (0, 1408, 1333, 1728)
    # обе оси делятся на 16 — режутся обе, поле не меньше PAD
    x0, y0, x1, y1 = slim.crop_box((100, 40, 200, 90), 512, 256)
    assert (x0, y0, x1, y1) == (80, 16, 224, 112)
    assert 100 - x0 >= slim.PAD and x1 - 200 >= slim.PAD
    assert all(v % slim.ALIGN == 0 for v in (x0, y0, x1, y1))
    # пустая картинка и края холста
    assert slim.crop_box(None, 64, 64) == (0, 0, 64, 64)
    assert slim.crop_box((0, 0, 64, 64), 64, 64) == (0, 0, 64, 64)


def _keys(values, frames=None, it=2, curve=(0.42, 0.0, 0.58, 1.0)):
    frames = frames or list(range(0, 6 * len(values), 6))
    return [(f, slim.f32(v), it, curve) for f, v in zip(frames, values)]


def test_flat_run_keeps_edges_and_values():
    old = _keys([0.0, 1.0, 1.0, 1.0, 1.0, 2.0, 2.0])
    keep = [0, 1, 4, 5]                      # серия 1.0: крайние; хвост 2.0: первый
    new = [old[i] for i in keep]
    slim._prove(old, new)
    t = np.arange(0, 0.8, 1 / 600, dtype=np.float32)
    a, b = slim._eval(old, 60, t), slim._eval(new, 60, t)
    assert (a.view(np.uint32) == b.view(np.uint32)).all()


def _fails(fn):
    try:
        fn()
    except AssertionError:
        return True
    return False


def test_proof_rejects_non_flat_removal():
    old = _keys([0.0, 1.0, 1.5, 1.0])
    assert _fails(lambda: slim._prove(old, [old[0], old[1], old[3]]))


def test_proof_rejects_negative_zero():
    old = _keys([1.0, -0.0, -0.0, -0.0, 1.0])
    assert _fails(lambda: slim._prove(old, [old[0], old[1], old[3], old[4]]))


if __name__ == '__main__':
    tests = [v for k, v in sorted(globals().items()) if k.startswith('test_')]
    for t in tests:
        t()
        print('ok', t.__name__)
    print('все проверки slim прошли:', len(tests))
