"""Проверки правок лица по разбору 11.12 (О1, О2, О4) и по листам для
Ирины 12.12 (А1, Б1, Б2, В).

    python3 tool/rive/test_face_checks.py
"""
import os
import sys
import xml.etree.ElementTree as ET

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import chin  # noqa: E402
import clips_bonus_v2 as cb  # noqa: E402
import face_v2 as fv  # noqa: E402
import mouth  # noqa: E402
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
    # петля настроения — тоже весь набор (п. 2 списка 12.12): чего у неё нет —
    # покой, иначе канал держал бы значение, оставленное клипом
    assert len(built['mood_sleepy'][1]) == 4
    assert built['mood_sleepy'][1][('b1', E.SY)] == [(0, 1.0, None)]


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


# --- Листы для Ирины 12.12 ---------------------------------------------------
def _sample(keys, end, swap):
    """Каналы глаз по ключам выражений, как `face_v2.face`: через кадр (и
    каждый кадр в окне смены, если swap) → прореженные дорожки."""
    rr.BEAD_H = 17
    ks = [(k[0], dict(k[1]), k[2] if len(k) > 2 else rr.EI) for k in keys]
    params = sorted({p for _, ex, _ in ks for p in ex})
    curves = {p: [(f, ex.get(p, 0.0), ez) for f, ex, ez in ks] for p in params}
    frames = sorted(set(range(0, end + 1, 2)) | {f for f, _, _ in ks}
                    | (fv._swap_frames(curves, end) if swap else set()))
    samples = {}
    for fr in frames:
        ex = {p: rr.track_at(curves[p], fr) for p in params}
        for c, v in fv.channels(ex).items():
            samples.setdefault(c, {})[fr] = v
    if swap:
        fv._line_first(curves, params, samples, frames)
    final = {}
    for c in [(f'bead_{s}', fv.Y) for s in fv.SIDES] + [(f'face_arc_{s}', fv.OP) for s in fv.SIDES] + [
            ('face_shut', fv.OP)]:
        if c in samples:
            pts = [(fr, samples[c].get(fr, 0.0)) for fr in frames]
            final[c] = rr._simplify(pts, fv.TOL_OP if c[0].startswith('face_') else rr._TOL.get(c[1], 0.001))
    return curves, params, final


# «Гладим» закрывает глаз в дужку за 6 кадров с плавным началом (`pet_face_keys`)
PET_KEYS = [(0, {}), (6, {'arc': 0.6, 'arch': 4.5}, rr.EO), (18, {'arc': 1.0, 'arch': 4.5}, rr.EO), (38, {'arc': 1.0})]


def test_pet_face_bead_on_the_arc_line():
    # Б2: через кадр на кадре 3 дужка видна наполовину, бусина на 3 px выше
    curves, params, final = _sample(PET_KEYS, 38, swap=False)
    try:
        fv._check_line(curves, params, final, 38, 'старое')
    except SystemExit as e:
        assert '(3' in str(e), str(e)
    else:
        raise AssertionError('две черты «Гладим» не пойманы')
    # каждый кадр в окне смены + дужка только над бусиной на линии — и в
    # полукадрах (120 Гц) бусина на линии
    curves, params, final = _sample(PET_KEYS, 38, swap=True)
    fv._check_line(curves, params, final, 38, 'новое')
    arc = final[('face_arc_l', fv.OP)]
    bead = final[('bead_l', fv.Y)]
    for i in range(0, 2 * 12):
        fr = i / 2
        if fv._lin_at(arc, fr) > 0.05:
            assert abs(fv._lin_at(bead, fr) - fv.ARC_DY) < 0.5, (fr, fv._lin_at(bead, fr))


def test_swap_frames_only_where_the_eye_changes():
    curves = {'arc': [(0, 0.0, rr.EI), (6, 0.6, rr.EO), (18, 1.0, rr.EO), (38, 1.0, None)]}
    fr = fv._swap_frames(curves, 38)
    assert {1, 2, 3, 4, 5} <= fr
    assert not fr & set(range(12, 39))           # глаз закрыт — через кадр, как было
    assert fv._swap_frames({'sq': [(0, 0.0, rr.EI), (10, 1.0, None)]}, 10) == set()


def _anim(ab, name, dur, tracks):
    an = ET.SubElement(ab, 'LinearAnimation', {'name': name, 'duration': str(dur)})
    for (oid, key), keys in tracks.items():
        ko = ET.SubElement(an, 'KeyedObject', {'objectId': oid})
        kp = ET.SubElement(ko, 'KeyedProperty', {'propertyKey': str(key)})
        for f, v in keys:
            ET.SubElement(kp, 'KeyFrameDouble', {'frame': str(f), 'value': str(v), 'interpolationType': 'linear'})
    return an


def test_check_shut_arc_catches_two_lines():
    rr.E_IDS.clear()
    rr.E_IDS.update({'face_shut': 'sh', 'face_arc_l': 'al', 'face_arc_r': 'ar'})
    root = ET.Element('File')
    ab = ET.SubElement(root, 'Artboard')
    # «Потянулась» до правки: черта сна гаснет, дужки проявляются встречно
    _anim(ab, 'idle_bonus_1', 180, {('sh', 18): [(0, 0), (140, 1), (146, 1), (148, 0)],
                                    ('al', 18): [(0, 0), (144, 0), (146, 1)], ('ar', 18): [(0, 0)]})
    try:
        fv.check_shut_arc(root)
    except SystemExit as e:
        assert 'idle_bonus_1' in str(e)
    else:
        raise AssertionError('черта и дужка вместе не пойманы')
    # через щёлочку: черта погасла раньше, чем проявились дужки
    root = ET.Element('File')
    ab = ET.SubElement(root, 'Artboard')
    _anim(ab, 'idle_bonus_1', 180, {('sh', 18): [(0, 0), (140, 1), (142, 1), (145, 0)],
                                    ('al', 18): [(0, 0), (149, 0), (151, 1)], ('ar', 18): [(0, 0)]})
    fv.check_shut_arc(root)


def test_arch_only_over_a_hidden_bead():
    # п. 2 списка 12.12: дужка поднята изгибом только над погасшей бусиной
    rr.BEAD_H = 17
    for i in range(101):
        arc = i / 100
        ch = fv.channels({'arc': arc, 'arch': 9.0})
        bead_h = 1 + ch[('bead_l', fv.SY)]               # высота обёртки, доля покоя
        arch = ch[('arc_l', fv.X)]
        if bead_h > 0.01:
            assert arch <= fv.ARCH_TOL, (arc, bead_h, arch)
    assert fv.channels({'arc': 1.0, 'arch': 9.0})[('arc_l', fv.X)] == 9.0


def test_mark_sensors_follow_the_line_and_the_arc():
    # п. 2 списка 12.12: датчики `ea_<s>` (дужка) и `el_<s>` (черта сна) —
    # сколько видна каждая; по ним приложение оставляет в смеси один вид глаза
    rr.BEAD_H = 17
    ch = fv.channels({})
    assert ch[('ea_l', fv.Y)] == 0.0 and ch[('el_l', fv.Y)] == 0.0
    assert fv.channels({'shut': 1.0})[('el_l', fv.Y)] == 1.0
    assert fv.channels({'arc': 1.0})[('ea_r', fv.Y)] == 1.0
    assert fv.channels({'arc_l': 1.0})[('ea_r', fv.Y)] == 0.0
    ch = fv.channels({'shut': 0.3})
    assert abs(ch[('el_l', fv.Y)] - ch[('face_shut', fv.OP)]) < 1e-9
    assert fv.family('ea_l') == 'eyes' and fv.is_sensor('el_r')


def test_check_arc_flat_catches_a_raised_arc_over_the_bead():
    wraps = dict(rr.WRAP_IDS)
    rr.E_IDS.clear()
    rr.E_REST.clear()
    rr.WRAP_IDS.clear()
    rr.E_IDS.update({'face_arc_l': 'al', 'face_arc_r': 'ar', 'arc_l': 'bl', 'arc_r': 'br'})
    rr.WRAP_IDS.update({'bead_l': 'wl', 'bead_r': 'wr'})
    rr.E_REST.update({'arc_l': dict(x=0.7), 'arc_r': dict(x=1.1)})
    root = ET.Element('File')
    ab = ET.SubElement(root, 'Artboard')
    # конец «Смеха» до правки: дужка видна и поднята на 9 px, бусина уже растёт
    _anim(ab, 'emo_laugh', 60, {('al', 18): [(0, 1), (60, 1)], ('bl', 90): [(0, 9.7), (60, 9.7)],
                                ('wl', 17): [(0, 0), (60, 0.2)]})
    try:
        fv.check_arc_flat(root)
    except SystemExit as e:
        assert 'emo_laugh' in str(e)
    else:
        raise AssertionError('поднятая дужка над бусиной не поймана')
    # дужка выпрямилась раньше, чем бусина проявилась
    root = ET.Element('File')
    ab = ET.SubElement(root, 'Artboard')
    _anim(ab, 'emo_laugh', 60, {('al', 18): [(0, 1), (60, 1)], ('bl', 90): [(0, 9.7), (20, 0.7), (60, 0.7)],
                                ('wl', 17): [(0, 0), (30, 0), (60, 0.2)]})
    try:
        fv.check_arc_flat(root)
    finally:
        rr.WRAP_IDS.clear()
        rr.WRAP_IDS.update(wraps)


def test_check_mark_sensors_catches_a_sensor_without_its_line():
    rr.E_IDS.clear()
    rr.E_IDS.update({'face_shut': 'sh', 'face_arc_l': 'al', 'face_arc_r': 'ar', 'ea_l': 'xl', 'ea_r': 'xr',
                     'el_l': 'yl', 'el_r': 'yr'})
    root = ET.Element('File')
    ab = ET.SubElement(root, 'Artboard')
    # «Гладим» до правки: Б2 погасила дужку в кадре 3, а датчик остался
    _anim(ab, 'pet_out', 10, {('al', 18): [(0, 1), (3, 0), (4, 0)], ('xl', 91): [(0, 1), (3, 0.16), (4, 0)]})
    try:
        fv.check_mark_sensors(root)
    except SystemExit as e:
        assert 'pet_out' in str(e)
    else:
        raise AssertionError('датчик без черты не пойман')
    root = ET.Element('File')
    ab = ET.SubElement(root, 'Artboard')
    _anim(ab, 'pet_out', 10, {('al', 18): [(0, 1), (3, 0)], ('xl', 91): [(0, 1), (3, 0)],
                              ('sh', 18): [(0, 0), (5, 1)], ('yl', 91): [(0, 0), (5, 1)], ('yr', 91): [(0, 0), (5, 1)]})
    fv.check_mark_sensors(root)


def test_idle_loops_twice_with_alternating_ear_twitch():
    # п. 6 списка 12.12: одно вздрагивание уха за 12 с, уши по очереди
    assert rr.IDLE_LOOP == 2 * rr.DUR
    sides = [s for s, _ in rr.EAR_TWITCH]
    assert sides == ['l', 'r']
    frames = sorted(f for _, f in rr.EAR_TWITCH)
    assert frames[1] - frames[0] == rr.DUR
    ab = ET.Element('Artboard')
    an = _anim(ab, 'idle_life', rr.DUR, {('b', 15): [(0, 0.0), (360, 1.0), (rr.DUR, 0.0)],
                                         ('e', 15): [(0, 0.0), (rr.DUR + 120, 0.5), (rr.IDLE_LOOP, 0.0)]})
    rr.loop_twice(ab)
    assert an.get('duration') == str(rr.IDLE_LOOP)
    kps = {ko.get('objectId'): ko.find('KeyedProperty') for ko in an.findall('KeyedObject')}
    b = [(int(k.get('frame')), float(k.get('value'))) for k in kps['b']]
    assert b == [(0, 0.0), (360, 1.0), (rr.DUR, 0.0), (rr.DUR + 360, 1.0), (rr.IDLE_LOOP, 0.0)]
    e = [(int(k.get('frame')), float(k.get('value'))) for k in kps['e']]
    assert e == [(0, 0.0), (rr.DUR + 120, 0.5), (rr.IDLE_LOOP, 0.0)]          # уши — уже на всю петлю


def _hump_loop(tol):
    """Датчик зевка «Любознательной»: горб 0,4 на 6,4 с, отсчёты через 6
    кадров, прорежен с допуском tol; картинка — по точному горбу."""
    frames = list(range(0, 721, 6))
    h = [(f, 0.4 * rr.mbump(f % 720, 385, 45)) for f in frames]
    return rr._simplify(h, tol), [(f, min(1.0, v / rr.MOUTH_SWAP)) for f, v in h]


def test_sensors_keep_their_shape():
    # В: с допуском костей (0,05) спад горба стирался — датчик тянулся к
    # нулю до конца петли (рот «включён» ещё 5 с); датчик — с SENSOR_TOL
    for tol, ok in ((rr._TOL[rr._Y], False), (fv.SENSOR_TOL, True)):
        sens, _ = _hump_loop(tol)
        assert (fv._lin_at(sens, 450) < 0.02) is ok, (tol, fv._lin_at(sens, 450))
    assert fv.is_sensor('mh_yawn') and fv.is_sensor('es_l') and not fv.is_sensor('face_shut')


def test_check_mouth_sensors_catches_a_mouth_without_picture():
    rr.E_IDS.clear()
    rr.E_IDS.update({'mouth_rest_img': 'rest', 'mh_yawn': 'hy', 'mouth_yawn_img': 'iy'})
    kinds = list(mouth.KINDS)
    mouth.KINDS[:] = ['yawn']
    try:
        for tol, ok in ((rr._TOL[rr._Y], False), (fv.SENSOR_TOL, True)):
            sens, img = _hump_loop(tol)
            root = ET.Element('File')
            ab = ET.SubElement(root, 'Artboard')
            _anim(ab, 'idle_trait_curious', 720, {('hy', 91): sens, ('iy', 18): rr._simplify(img, fv.TOL_OP)})
            try:
                fv.check_mouth_sensors(root)
            except SystemExit as e:
                assert not ok and 'idle_trait_curious' in str(e), str(e)
            else:
                assert ok, 'датчик без картинки не пойман'
    finally:
        mouth.KINDS[:] = kinds


def test_bonus_clips_do_not_key_the_idle_blink():
    # А1: клип с лицом ключует набор лица петель, но не узлы моргания покоя
    cb._FACE_SET.clear()
    cb._FACE_SET.update({('b1', rr.Emo.Y): 20.0})
    try:
        dur, ch = cb.own_face(100, {})
        assert set(ch) == {('b1', rr.Emo.Y)}
        assert not hasattr(cb, '_blink_rest')
    finally:
        cb._FACE_SET.clear()


if __name__ == '__main__':
    for name, fn in list(globals().items()):
        if name.startswith('test_'):
            fn()
            print('ok', name)
