"""Проверки правок лица по разбору 11.12 (О1, О2, О4).

    python3 tool/rive/test_face_checks.py
"""
import os
import sys
import xml.etree.ElementTree as ET

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import chin  # noqa: E402
import face_v2 as fv  # noqa: E402
import rebuild_rig as rr  # noqa: E402


def _eye_rig():
    """Маленький набор: две кости глаз, одна — тела, слой с прозрачностью."""
    rr.E_IDS.clear()
    rr.E_REST.clear()
    rr.E_IDS.update({'bead_l': 'b1', 'shut_lm': 'b2', 'face_shut': 'f1', 'hips': 'h1', 'es_l': 's1'})
    rr.E_REST.update({'bead_l': dict(x=10.0, y=20.0), 'shut_lm': dict(rotation=-1.5), 'hips': dict(x=0.0, y=0.0),
                      'es_l': dict(x=0.0, y=0.0)})
    rr.EYE_FAMILY = lambda n: fv.family(n) == 'eyes'
    ab = ET.Element('Artboard')
    for i in ('b1', 'b2', 'h1', 's1'):
        ET.SubElement(ab, 'Bone', {'id': i})
    ET.SubElement(ab, 'Node', {'id': 'f1', 'opacity': '0'})
    return ab


def test_own_eyes_fills_the_whole_eye_set():
    ab = _eye_rig()
    E = rr.Emo
    built = {
        'mood_sleepy': (720, {('b1', E.Y): [(0, 25.0, None)], ('f1', E.OP): [(0, 0.5, None)],
                              ('b2', E.X): [(0, 3.0, None)]}),
        'emo_laugh': (100, {('b1', E.SY): [(0, 0.5, None)]}),
        'emo_step': (100, {('h1', E.Y): [(0, 2.0, None)]}),      # без лица — глаза не трогает
    }
    rr.own_eyes(ab, built, {'mood_sleepy'})
    laugh = built['emo_laugh'][1]
    # весь набор глаз (что ключует петля) — значениями покоя
    assert laugh[('b1', E.Y)] == [(0, 20.0, None)]
    assert laugh[('f1', E.OP)] == [(0, 0.0, None)]
    assert laugh[('b2', E.X)] == [(0, 0.0, None)]
    assert ('b1', E.SY) in laugh
    assert set(built['emo_step'][1]) == {('h1', E.Y)}
    assert len(built['mood_sleepy'][1]) == 3


def test_check_eye_family_catches_a_partial_clip():
    ab = _eye_rig()
    root = ET.Element('File')
    root.append(ab)
    for name, keys in (('emo_a', (('b1', '14'), ('f1', '18'))), ('emo_b', (('b1', '14'),))):
        an = ET.SubElement(ab, 'LinearAnimation', {'name': name, 'duration': '10'})
        for oid, key in keys:
            ko = ET.SubElement(an, 'KeyedObject', {'objectId': oid})
            ET.SubElement(ko, 'KeyedProperty', {'propertyKey': key})
    try:
        rr.check_eye_family(root, {'emo_a', 'emo_b'})
    except SystemExit as e:
        assert 'emo_b' in str(e) and 'emo_a' not in str(e)
    else:
        raise AssertionError('неполный набор глаз не пойман')
    rr.check_eye_family(root, {'emo_a'})


def _states(key, n=101):
    return [fv.eye_state({key: i / (n - 1)}, 'l') for i in range(n)]


def test_eye_never_empty_and_never_a_thread():
    rr.BEAD_H = 17
    for key in ('shut', 'arc_l'):
        for flat, top, bead, shut_op, arc_op, closed in _states(key):
            other = shut_op if key == 'shut' else arc_op
            # пустого кадра нет: бусина и черта / дужка на одном месте
            # вместе закрывают глаз (их общая непрозрачность)
            assert 1 - (1 - bead) * (1 - other) > 0.98, (key, bead, other)
            # полупрозрачной бусины вне черты нет: бусина гаснет только под
            # уже непрозрачной чертой / дужкой (листы для Ирины 11.12)
            assert bead > 0.999 or other > 0.999, (key, bead, other)
            # видимая бусина не тоньше толщины черты; тоньше — только под ней
            assert flat <= 1 - fv.SQ_MIN_H + 1e-9 or other > 0.999, (key, flat, other)
            assert flat <= 1 - fv.SQ_END + 1e-9
            assert 0.0 <= closed <= 1.0
    # пока проявляется черта, бусина уже на своём месте и сплющена
    flat, *_ = fv.eye_state({'shut': fv.EYE_SWAP[0]}, 'l')
    assert abs(flat - (1 - fv.SQ_MIN_H)) < 1e-9


def test_bead_never_fades_by_opacity():
    # листы 11.12: прозрачность бусины смешивалась приложением на выходе из
    # эмоции в покой — серая бусина во весь рост; глаз закрывается только
    # сплющиванием под чертой
    rr.BEAD_H = 17
    for key in ('shut', 'arc_l', 'arc_r'):
        for i in range(101):
            ch = fv.channels({key: i / 100})
            for s in 'lr':
                assert ch.get((f'face_beadfade_{s}', fv.OP), 0.0) == 0.0, (key, i, s)
    # закрытый глаз — бусина сплющена до нуля под чертой
    flat, *_ = fv.eye_state({'shut': 1.0}, 'l')
    assert abs(flat - (1 - fv.SQ_END)) < 1e-9


def test_sleep_line_sits_where_the_sleepy_slit_is():
    rr.BEAD_H = 17
    ex = {'top': 0.6, 'shut': 1.0}
    ch = fv.channels(ex)
    bead_y = ch[('bead_l', fv.Y)]
    line_y = fv.SHUT_DY + fv.shut_drop(ex, 'l')
    assert abs(bead_y - line_y) < 1e-9
    # кости черты опущены туда же (X — вверх)
    assert abs(ch[('shut_lm', fv.X)] + fv.shut_drop(ex, 'l')) < 1e-9
    # без тяжёлого века черта на прежнем месте
    assert fv.shut_drop({'shut': 1.0}, 'l') == 0.0


def test_chin_locate_barycentric():
    P = np.array([[0.0, 0.0], [10.0, 0.0], [0.0, 10.0], [10.0, 10.0]])
    tri = np.array([[0, 1, 2], [1, 3, 2]])
    t, lam = chin._locate(P, tri, np.array([2.0, 3.0]))
    assert t == 0 and np.allclose((lam[:, None] * P[tri[t]]).sum(0), [2.0, 3.0])
    t, lam = chin._locate(P, tri, np.array([8.0, 9.0]))
    assert t == 1 and np.allclose((lam[:, None] * P[tri[t]]).sum(0), [8.0, 9.0])
    assert chin._locate(P, tri, np.array([20.0, 3.0])) is None


if __name__ == '__main__':
    for name, fn in list(globals().items()):
        if name.startswith('test_'):
            fn()
            print('ok', name)
