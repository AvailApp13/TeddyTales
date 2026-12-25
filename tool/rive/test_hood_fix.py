"""Проверки правок капюшона, позы дыхания и ворота малыша (замечания
TestFlight 12.12: `hood_fix.py`, `clips_bonus_v2.check_breath_hold`,
`tool/baby_collar.py`).

    python3 tool/rive/test_hood_fix.py
"""
import os
import sys
import xml.etree.ElementTree as ET

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(ROOT, 'tool'))
import hood_fix  # noqa: E402


def test_corner_moves_shoulder_to_chest():
    # у самого угла вся доля бока — на груди, сумма весов та же
    x, y = hood_fix.CORNERS['l']
    w = hood_fix.to_chest({'side_l': 0.9, 'hood_sl': 0.1}, x, y)
    assert 'side_l' not in w and abs(w['chest'] - 0.9) < 1e-9 and abs(sum(w.values()) - 1) < 1e-9
    x, y = hood_fix.CORNERS['r']
    w = hood_fix.to_chest({'side_r': 0.5, 'arm_r1': 0.2, 'head': 0.3}, x, y)
    assert abs(w['chest'] - 0.7) < 1e-9 and abs(w['head'] - 0.3) < 1e-9


def test_corner_leaves_far_points_and_other_side():
    # дальше CORNER_R[1] — без изменений; чужая сторона не трогается
    far = (hood_fix.CORNERS['l'][0], hood_fix.CORNERS['l'][1] - hood_fix.CORNER_R[1] - 1)
    w0 = {'side_l': 0.6, 'head': 0.4}
    assert hood_fix.to_chest(w0, *far) == w0
    x, y = hood_fix.CORNERS['l']
    w = hood_fix.to_chest({'side_r': 0.5, 'head': 0.5}, x, y)
    assert w == {'side_r': 0.5, 'head': 0.5}


def test_corner_share_falls_off_smoothly():
    cx, cy = hood_fix.CORNERS['l']
    r0, r1 = hood_fix.CORNER_R
    g = [hood_fix.corner_share(cx + d, cy)[1] for d in np.linspace(0, r1 + 5, 40)]
    assert g[0] == 1.0 and g[-1] == 0.0
    assert all(a >= b - 1e-12 for a, b in zip(g, g[1:]))           # не растёт с расстоянием


def test_sleeve_top_near_corner_goes_with_chest():
    # верх рукава у края капюшона у угла — SLEEVE_PIN доли плеча на груди;
    # дальше SLEEVE_PIN_R[1] ниже края и у чужого угла — без изменений
    x, y = hood_fix.CORNERS['l']
    w = hood_fix.sleeve_pin({'side_l': 0.8, 'arm_l1': 0.2}, x, y + 10, 'l', 0.0)
    assert abs(w['chest'] - hood_fix.SLEEVE_PIN) < 1e-9 and abs(sum(w.values()) - 1) < 1e-9
    w0 = {'arm_l1': 1.0}
    assert hood_fix.sleeve_pin(w0, x, y + 10, 'l', hood_fix.SLEEVE_PIN_R[1] + 1) == w0
    assert hood_fix.sleeve_pin(w0, x, y + 10, 'r', 0.0) == w0
    k = [hood_fix.sleeve_pin(w0, x, y + 10, 'l', d).get('chest', 0.0) for d in np.linspace(0, 25, 30)]
    assert all(a >= b - 1e-12 for a, b in zip(k, k[1:]))           # к низу — на нет, без скачков


def test_hood_far_reads_the_hook_field():
    old = hood_fix._HOOD_FAR
    try:
        hood_fix._HOOD_FAR = None
        assert hood_fix.hood_far(300, 500) == 1e9                    # до хука — «далеко»
        f = np.zeros((2000, 1333), np.float32)
        u = int(round((300 - hood_fix.TEX_T[0]) / hood_fix.TEX_K))
        v = int(round((500 - hood_fix.TEX_T[1]) / hood_fix.TEX_K))
        f[v, u] = 7.5
        hood_fix._HOOD_FAR = f
        assert hood_fix.hood_far(300, 500) == 7.5
    finally:
        hood_fix._HOOD_FAR = old


def test_band_keeps_alpha_under_the_flap():
    # в треугольниках отворота (рисуется над мордочкой) мех не наращивается
    hood, face = _band_case()
    keep = np.zeros(hood.shape[:2], bool)
    keep[:, 450:600] = True
    new, n = hood_fix.band(hood, face, keep)
    top = 1078
    assert (new[top - hood_fix.BAND_UP:top, 500, 3] == hood[top - hood_fix.BAND_UP:top, 500, 3]).all()
    assert (new[top - hood_fix.BAND_UP:top, 700, 3] == 255).all()


def _band_case():
    """Мордочка (мех) над полосой капюшона: полоса начинается у её низа."""
    h, w = 2000, 1333
    face = np.zeros((h, w, 4), np.uint8)
    hood = np.zeros((h, w, 4), np.uint8)
    face[900:1080, 450:930] = (220, 196, 170, 255)
    hood[1078:1120, 450:930] = (120, 170, 210, 255)
    hood[1078:1084, 450:930, :3] = (110, 115, 120)                 # серый ворс у края
    return hood, face


def test_band_recolors_only_its_zone_and_closes_the_seam():
    hood, face = _band_case()
    new, n = hood_fix.band(hood, face)
    assert n > 300
    assert (new[..., 3] >= hood[..., 3]).all()                     # прозрачность только растёт
    changed = np.abs(new.astype(int) - hood.astype(int)).max(-1) > 0
    zone = hood_fix.band_zone(new[..., 3] / 255.0, face[..., 3] / 255.0)
    assert changed.any() and not (changed & ~zone).any()
    # над верхом полосы — BAND_UP px плотного меха (стык без щёлок)
    u, top = 700, 1078
    assert (new[top - hood_fix.BAND_UP:top, u, 3] == 255).all()
    assert np.abs(new[top - 2, u, :3].astype(int) - (220, 196, 170)).max() < 3
    # серый ворс у края стал мехом, глубже — ткань
    u = 700
    px = new[1079, u, :3].astype(int)
    assert np.abs(px - (220, 196, 170)).sum() < np.abs(px - (110, 115, 120)).sum() / 1.5
    assert np.abs(new[1115, u, :3].astype(int) - (120, 170, 210)).max() < 3


def test_hem_corners_rounds_the_cut_corner_only_there():
    # боковина с прямым низом у угла: угол скругляется, правка — только в зоне
    h, w = 2000, 1333
    hood = np.zeros((h, w, 4), np.uint8)
    yy, xx = np.mgrid[0:h, 0:w]
    for side, cx in (('l', 400), ('r', 969)):
        s = -1 if side == 'l' else 1
        inner = (xx - cx) * s
        shape = (yy <= 1070) & (yy >= 960) & (inner <= (1070 - yy) * 0.7) & (inner >= -150)
        hood[shape, :3] = (150 + (yy[shape] % 7) * 5)[:, None]
        hood[shape, 3] = 255
    new, changed = hood_fix.hem_corners(hood)
    for side, cx in (('l', 400), ('r', 969)):
        vx, vy, ix = hood_fix.hem_vertex(hood[..., 3], side)
        assert abs(vx - cx) <= 2 and vy == 1070, (side, vx, vy)
        assert new[1070, vx, 3] < hood[1070, vx, 3]                    # острый угол скруглён
        zone = hood_fix.hem_zone(hood[..., 3], side)
        assert not (changed & ~(zone | hood_fix.hem_zone(hood[..., 3], 'r' if side == 'l' else 'l'))).any()
    assert (np.abs(new.astype(int) - hood.astype(int)).max(-1) > 0)[~changed].sum() == 0


def _rml(pose_side, idle_side):
    ab = ET.Element('Artboard')
    ET.SubElement(ab, 'Bone', {'id': '1', 'name': 'b_side_l'})
    for name, vals in (('pose_breath_hold', [pose_side]), ('idle_life', idle_side)):
        an = ET.SubElement(ab, 'LinearAnimation', {'name': name})
        ko = ET.SubElement(an, 'KeyedObject', {'objectId': '1'})
        kp = ET.SubElement(ko, 'KeyedProperty', {'propertyKey': '15'})
        for i, v in enumerate(vals):
            ET.SubElement(kp, 'KeyFrameDouble', {'frame': str(i), 'value': str(v)})
    root = ET.Element('Root')
    root.append(ab)
    return root


def test_breath_hold_check_catches_side_out_of_idle():
    import clips_bonus_v2 as cb
    cb.check_breath_hold(_rml(-0.447, [-0.450, -0.444]))               # внутри — ok
    try:
        cb.check_breath_hold(_rml(-0.0008, [-0.450, -0.444]))         # ошибка 12.12
    except SystemExit as e:
        assert 'b_side_l' in str(e)
    else:
        raise AssertionError('поза вне покоя не поймана')


def test_breath_hold_is_a_late_hook():
    import clips_bonus_v2 as cb
    import rebuild_rig as rr
    late, hooks, checks = list(rr.LATE), list(rr.HOOKS), list(rr.CHECKS)
    try:
        cb.register()
        assert cb.breath_hold_hook in rr.LATE and cb.breath_hold_hook not in rr.HOOKS
        assert cb.check_breath_hold in rr.CHECKS
    finally:
        rr.LATE[:], rr.HOOKS[:], rr.CHECKS[:] = late, hooks, checks


def test_baby_collar_mask_and_blend():
    import baby_collar as bc
    shape = (649, 880)
    for hero in ('boy', 'girl'):
        m = bc.mask(hero, shape)
        ay = bc.SIT_BOX[1] + (np.arange(shape[0]) + 0.5) / bc.UP
        ax = bc.SIT_BOX[0] + (np.arange(shape[1]) + 0.5) / bc.UP
        cx = int(np.argmin(np.abs(ax - bc.CENTRE_X)))
        assert m[ay < bc.COLLAR_Y[hero][0], cx].min() == 1.0           # ворот — риг
        assert m[ay > bc.COLLAR_Y[hero][1], :].max() == 0.0             # ниже — малыш
        assert m[:, np.abs(ax - bc.CENTRE_X) > bc.COLLAR_X[1]].max() == 0.0   # рукава — малыш
    base = np.zeros(shape + (4,), np.uint8)
    base[200:] = (10, 20, 30, 255)
    rig = np.zeros(shape + (4,), np.uint8)
    rig[100:] = (200, 100, 50, 255)
    out = bc.blend(base, rig, bc.mask('boy', shape))
    assert (out[600] == base[600]).all()                               # низ — пиксели малыша
    top = int((bc.COLLAR_Y['boy'][0] - bc.SIT_BOX[1]) * bc.UP) - 5
    assert (out[top, 440] == rig[top, 440]).all()                      # ворот — пиксели рига


def test_baby_collar_trim_keeps_body_and_cuts_side_wall():
    # тело малыша (основа) не трогается; ткань рига под головой выше видимой
    # кофты сбоку — долой; тонкая черта в плечевой полосе — долой
    import baby_collar as bc
    from PIL import Image
    for hero in ('boy', 'girl'):
        base_p, rig_p, _ = bc.paths(hero)
        base = np.asarray(Image.open(base_p).convert('RGBA'))
        rig = np.asarray(Image.open(rig_p).convert('RGBA'))
        out = bc.blend(base, rig, bc.mask(hero, base.shape[:2]))
        out = bc.shoulder_line(base, rig, out, hero)
        pre = bc.under_head(bc.close_cracks(out, hero), hero)
        fin = bc.trim_hidden(pre, base, hero)
        changed = np.abs(fin.astype(int) - pre.astype(int)).max(-1) > 0
        added = pre[..., 3].astype(int) > base[..., 3].astype(int) + 2
        assert changed.any() and not (changed & ~added).any(), hero
        assert (fin[changed] == base[changed]).all(), hero
        # сбоку от головы у верха картинки (бок «шеи», плавники) ткани рига нет
        ax = bc.SIT_BOX[0] + (np.arange(fin.shape[1]) + 0.5) / bc.UP
        side = np.abs(ax - bc.CENTRE_X) > 180
        kept = (fin[..., 3] > 127) & added & side[None, :]
        assert not kept[:90].any(), hero                                     # выше плеч — фон


def test_baby_collar_assets_are_up_to_date():
    # картинки малыша в приложении = основа + кофта рига (`apply` запущен)
    import baby_collar as bc
    from PIL import Image
    for hero in ('boy', 'girl'):
        base_p, collar_p, out_p = bc.paths(hero)
        base = np.asarray(Image.open(base_p).convert('RGBA'))
        rig = np.asarray(Image.open(collar_p).convert('RGBA'))
        want = bc.compose(base, rig, hero)
        have = np.asarray(Image.open(out_p).convert('RGBA'))
        assert (want == have).all(), hero


if __name__ == '__main__':
    for name, fn in list(globals().items()):
        if name.startswith('test_'):
            fn()
            print('ok', name)
