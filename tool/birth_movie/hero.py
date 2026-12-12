"""Кусок героя 11–29 с (кадры раскадровки 4–11), мальчик или девочка.

Время h — от начала куска (h = t − 11 с). Смена кадров — по таймингам
субтитров приложения: 11–14 (h 0–3) первый вдох, 14–17 (3–6) открыл глаза,
17–21 (6–10) зовёт, 21–23,5 (10–12,5) успокоился, 23,5–27,5 (12,5–16,5)
месяц несёт домой, к окну, 27,5–29 (16,5–18) уже в колыбели, золото.

python3 hero.py boy|girl [--mp4 путь] [--stills 0,90,...] [--only-stills]
"""
import argparse
import json
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bscene as B  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
SPR = f'{HERE}/layers/sprites'
BIRTH = os.path.dirname(HERE)
N_FR = 540
SKY, MOON, CLOUDS, HOUSE = 60.0, 20.0, 14.0, 16.0
WIN_D = 4.0

CFG = {
    'boy': dict(
        k10='K10_boy_5MoVixWvkEFzV6ZWwgMB.png',
        a5=(1483, 1436), a8=(909, 688), s58=807 / 1963,
        face=(650, 1470), breath=(820, 1720, 380),
        win8=(770, 2000),
        path=[(1240, 430), (1420, 640), (1300, 900), (1080, 1150), (1010, 1380), (800, 1520), (520, 1640)],
        baby=(470, 1660),
    ),
    'girl': dict(
        k10='K10_girl_98RUDm7b2M1E3SoQZPT5.png',
        a5=(1300, 1640), a8=(1143, 691), s58=743 / 1169,
        face=(650, 1490), breath=(860, 1640, 330),
        win8=(780, 2000),
        path=[(1240, 430), (1080, 430), (900, 560), (880, 820), (1050, 1050), (1130, 1330), (800, 1540), (520, 1640)],
        baby=(470, 1660),
    ),
}


def F(h):
    return int(round(h * B.FPS))


def catmull(pts, u):
    """Точка на гладкой кривой через точки pts, u ∈ [0, 1]."""
    n = len(pts) - 1
    x = min(max(u, 0.0), 1.0) * n
    i = min(int(x), n - 1)
    t = x - i
    p0 = pts[max(i - 1, 0)]
    p1, p2 = pts[i], pts[i + 1]
    p3 = pts[min(i + 2, n)]
    def c(a, b, cc, d):
        return 0.5 * ((2 * b) + (-a + cc) * t + (2 * a - 5 * b + 4 * cc - d) * t * t + (-a + 3 * b - 3 * cc + d) * t ** 3)
    return (c(p0[0], p1[0], p2[0], p3[0]), c(p0[1], p1[1], p2[1], p3[1]))


def build(hero):
    c = CFG[hero]
    D = f'{HERE}/layers/{hero}'
    m5 = json.load(open(f'{D}/k5_meta.json'))
    m8 = json.load(open(f'{D}/k8_meta.json'))
    sc, cam = B.reset((0, N_FR - 1), 8)
    star_png = B.star_sprite(f'{SPR}/star.png')
    dot_png = B.star_sprite(f'{SPR}/dot.png', spikes=False)
    glow_png = B.glow_sprite(f'{SPR}/glow.png')
    gold_png = B.gold_image(f'{SPR}/gold.png')

    # ================= кадры 4–7: малыш в месяце (кадр 5/6) =================
    sky5 = B.sky_plane('k5_sky', f'{D}/k5_sky.png', f'{D}/k5_stars.png', SKY, 0, -600)
    bx0, by0, bx1, by1 = m5['moon_bbox_fg']
    grp5 = B.empty('k5_group', *c['a5'], MOON)
    piv5 = B.empty('k5_pivot', (bx0 + bx1) / 2, by0 - 0.35 * (by1 - by0), MOON, parent=grp5)
    moon5 = B.glow_plane('k5_moon', f'{D}/k5_moon.png', f'{D}/k5_glow.png', MOON, *m5['moon_off'], parent=piv5)
    closed = B.layer('k5_closed', f'{D}/k5_moon_closed.png', MOON - 0.01, 'alpha', *m5['moon_off'], parent=piv5)
    call6 = B.layer('k6_moon', f'{D}/k5_moon_K6.png', MOON - 0.02, 'alpha', *m5['moon_off'], parent=piv5)
    clouds5 = B.layer('k5_clouds', f'{D}/k5_clouds.png', CLOUDS, 'alpha', *m5['clouds_off'])
    for o in (moon5, closed, call6):
        o['breath'] = 0.0
        o['breath_c'] = [c['breath'][0] - m5['moon_off'][0], c['breath'][1] - m5['moon_off'][1], c['breath'][2]]

    # ================= кадр 8: месяц над домом =================
    sky8 = B.sky_plane('k8_sky', f'{D}/k8_sky.png', f'{D}/k8_stars.png', SKY - 0.1, 0, -600)
    bx0, by0, bx1, by1 = m8['moon_bbox_fg']
    grp8 = B.empty('k8_group', *c['a8'], MOON - 0.05)
    piv8 = B.empty('k8_pivot', (bx0 + bx1) / 2, by0 - 0.35 * (by1 - by0), MOON - 0.05, parent=grp8)
    moon8 = B.glow_plane('k8_moon', f'{D}/k8_moon.png', f'{D}/k8_glow.png', MOON - 0.05, *m8['moon_off'], parent=piv8)
    house = B.layer('k8_house', f'{D}/k8_house.png', HOUSE, 'alpha', *m8['house_off'])

    # ================= кадры 9–10: окно с улицы =================
    import bpy
    rig = bpy.data.objects.new('win_rig', None)
    sc.collection.objects.link(rig)
    rig.parent = cam
    rig.matrix_parent_inverse.identity()
    rig.location = (0, 0, -WIN_D)
    win9 = rig_child('win_empty', f'{BIRTH}/tests/test3fix_jR8rhVabjMkzn0GUF0lO.png', 'alpha', 0, 0, rig, 0.0)
    win10 = rig_child('win_baby', f'{BIRTH}/frames/{c["k10"]}', 'alpha', 0, 0, rig, 0.01)
    # месяц у стекла: тот же месяц кадра 8, меньше
    mrig = bpy.data.objects.new('glass_moon_rig', None)
    sc.collection.objects.link(mrig)
    mrig.parent = rig
    mrig.matrix_parent_inverse.identity()
    mrig.location = (*local_xy(*c['path'][0]), 0.05)
    gm = B.glow_plane('glass_moon', f'{D}/k8_moon.png', f'{D}/k8_glow.png', WIN_D,
                      m8['moon_off'][0], m8['moon_off'][1])
    gm.parent = mrig
    gm.matrix_parent_inverse.identity()
    gw_, gh_ = gm['wh']
    sw = B.px_scale(WIN_D)
    acx, acy = (bx0 + bx1) / 2, (by0 + by1) / 2
    tcx = m8['moon_off'][0] + gw_ / sw / 2
    tcy = m8['moon_off'][1] + gh_ / sw / 2
    gm.location = ((tcx - acx) * sw, (acy - tcy) * sw, 0)
    gm['order'] = 1

    # ================= свет поверх =================
    warm = B.layer('warm', glow_png, 1.0, 'add', size=(B.KW * 2.2, B.KW * 2.2), color=(1.0, 0.62, 0.26, 0))
    gold = B.layer('gold', gold_png, 1.0, 'alpha', size=(B.KW * 1.04, B.KW * 1.04 * 1280 / 720), color=(1, 1, 1, 0))
    flash = B.layer('flash_gold', gold_png, 1.0, 'alpha', size=(B.KW * 1.04, B.KW * 1.04 * 1280 / 720),
                    color=(1, 1, 1, 0))
    for o in (warm, gold, flash):
        o.location = (0, 0, -1.0)
        B.set_parent(o, cam)
        o.matrix_parent_inverse.identity()
        o.location = (0, 0, -1.0)
    gold.location = (0, 0, -0.99)
    flash.location = (0, 0, -0.995)

    # ---------- камера ----------
    fx, fy, _ = B.px_to_world(*c['face'], MOON)
    wx, wy, _ = B.px_to_world(*c['win8'], HOUSE)

    def cam_loc(f):
        h = f / B.FPS
        Z0 = -1.6                    # чуть ближе: край месяца за кадром при качании
        x = y = 0.0
        if h < 6:
            z = Z0 - 0.5 * B.ease_io(h / 6)
        elif h < 10:
            k = B.ease_io((h - 6) / 2.5)
            x, y, z = fx * 0.22 * k, fy * 0.22 * k, Z0 - 0.5 - 2.0 * k
        elif h < 12.4:
            k = 1 - B.ease_io((h - 10) / 2.4)
            x, y, z = fx * 0.22 * k, fy * 0.22 * k, Z0 - 2.5 * k
        elif h < 14.4:
            z = Z0
        else:
            k = B.ease_io((h - 14.4) / 1.0) ** 1.4
            x, y, z = wx * 0.5 * k, wy * 0.5 * k, Z0 + (-8.0 - Z0) * k
        return (x, y, z)
    B.bake(cam, 'location', cam_loc, 0, N_FR - 1, step=1)

    # ---------- качание месяцев ----------
    T = 4.4
    for piv, amp in ((piv5, 1.6), (piv8, 1.6)):
        B.bake(piv, 'rotation_euler',
               lambda f, amp=amp: (0, 0, math.radians(amp) * math.sin(2 * math.pi * (f / B.FPS + 11) / T)),
               0, N_FR - 1, step=2)

    # ---------- мерцание ----------
    for sky in (sky5, sky8):
        for g in range(3):
            fq = (0.33, 0.52, 0.71)[g]
            ph = (0.7, 2.6, 4.4)[g]
            for f in range(0, N_FR, 3):
                t = f / B.FPS + 11
                B.prop(sky, f'tw{g}', f, max(0.25, 1.0 + 0.42 * math.sin(2 * math.pi * fq * t + ph)
                                             + 0.15 * math.sin(2 * math.pi * fq * 2.7 * t + ph * 1.7)))
        B.set_interp(sky, 'LINEAR')

    # ---------- первый вдох и дыхание ----------
    def breath(h):
        b = 0.0
        if 1.2 <= h < 2.9:          # первый большой вдох
            u = (h - 1.2) / 1.7
            b = math.sin(math.pi * min(1, u / 0.42) / 2) if u < 0.42 else 0.5 + 0.5 * math.cos(math.pi * (u - 0.42) / 0.58)
            b *= 1.0
        if h >= 2.6:                # спокойное дыхание
            b += 0.32 * (0.5 - 0.5 * math.cos(2 * math.pi * (h - 2.6) / 2.9))
        return b
    for o in (moon5, closed, call6):
        for f in range(0, F(13.6)):
            B.prop(o, 'breath', f, breath(f / B.FPS))
        B.set_interp(o, 'LINEAR')

    # ---------- глазки, зов, успокоился ----------
    def closed_a(h):
        if h < 3.1:
            return 1.0
        if h < 3.45:
            return 1 - B.ease((h - 3.1) / 0.35)
        for b0 in (4.9, 11.2):      # моргание
            if b0 <= h < b0 + 0.28:
                u = (h - b0) / 0.28
                return 1 - abs(2 * u - 1)
        return 0.0

    def call_a(h):
        if h < 6.0:
            return 0.0
        if h < 6.6:
            return B.ease((h - 6.0) / 0.6)
        if h < 10.0:
            return 1.0
        if h < 10.6:
            return 1 - B.ease((h - 10.0) / 0.6)
        return 0.0
    for f in range(0, N_FR):
        h = f / B.FPS
        B.alpha(closed, f, closed_a(h) * (1 - B.ease((h - 13.0) / 0.6)))
        B.alpha(call6, f, call_a(h))
    for o in (closed, call6):
        B.set_interp(o, 'LINEAR')
        B.vis(o, [(0, F(13.7))])

    # ---------- кадр 7 → 8: месяц летит к дому ----------
    s = c['s58']
    a5w = B.px_to_world(*c['a5'], MOON)
    a8w = B.px_to_world(*c['a8'], MOON)
    H0, H1 = 12.5, 13.9

    def k_fly(h):
        return B.ease_io((h - H0) / (H1 - H0))
    for f in range(F(H0) - 2, F(H1) + 3):
        h = f / B.FPS
        k = k_fly(h)
        sk = 1 + (s - 1) * k
        grp5.location = tuple(a5w[j] + (a8w[j] - a5w[j]) * k for j in range(2)) + (a5w[2],)
        grp5.scale = (sk, sk, 1)
        grp5.keyframe_insert('location', frame=f)
        grp5.keyframe_insert('scale', frame=f)
        sk8 = (1 / s) * (1 - k) + 1 * k
        grp8.location = tuple(a5w[j] + (a8w[j] - a5w[j]) * k for j in range(2)) + (a8w[2] + 0.0,)
        grp8.scale = (sk8, sk8, 1)
        grp8.keyframe_insert('location', frame=f)
        grp8.keyframe_insert('scale', frame=f)
    # месяц у дома чуть опускается к окну
    for f in range(F(H1) + 3, F(15.5)):
        h = f / B.FPS
        d = B.ease_io((h - H1) / 1.4) * 0.9
        grp8.location = (a8w[0], a8w[1] - d, a8w[2])
        grp8.keyframe_insert('location', frame=f)
    B.set_interp(grp5, 'LINEAR')
    B.set_interp(grp8, 'LINEAR')

    X0, X1 = 12.6, 13.25            # смена месяца 5 → 8 в полёте
    for f in range(0, N_FR, 1):
        h = f / B.FPS
        a5 = 1 - B.ease((h - X0) / (X1 - X0)) if h >= X0 else 1.0
        B.alpha(moon5, f, a5)
        B.prop(moon5, 'glow', f, a5)
        a8 = B.ease((h - X0) / (X1 - X0)) if h >= X0 else 0.0
        B.alpha(moon8, f, a8)
        B.prop(moon8, 'glow', f, a8)
        # небо и облака
        B.alpha(sky8, f, B.ease((h - 12.6) / 0.9) if h >= 12.6 else 0.0)
        B.alpha(clouds5, f, 1 - B.ease((h - 12.5) / 0.8) if h >= 12.5 else 1.0)
    for o in (moon5, moon8, sky8, clouds5):
        B.set_interp(o, 'LINEAR')
    B.vis(moon5, [(0, F(X1) + 2)])
    B.vis(closed, [(0, F(X1) + 2)])
    B.vis(sky5, [(0, F(13.6))])
    B.vis(clouds5, [(0, F(13.4))])
    B.vis(moon8, [(F(X0) - 2, F(15.6))])
    B.vis(sky8, [(F(12.6) - 1, F(15.6))])
    # облака уходят вниз
    cl0 = tuple(clouds5.location)
    for f in range(F(12.4), F(13.5)):
        h = f / B.FPS
        clouds5.location = (cl0[0], cl0[1] - 6.0 * B.ease((h - 12.5) / 1.0), cl0[2])
        clouds5.keyframe_insert('location', frame=f)
    # дом поднимается снизу
    h0 = tuple(house.location)
    hh = 0.72 * HOUSE * 16 / 9
    for f in range(F(12.5), F(14.3)):
        h = f / B.FPS
        k = 1 - (1 - B.ease((h - 12.6) / 1.6)) ** 2 if h >= 12.6 else 0.0
        house.location = (h0[0], h0[1] - hh * 0.75 * (1 - k), h0[2])
        house.keyframe_insert('location', frame=f)
    B.set_interp(house, 'LINEAR')
    B.set_interp(clouds5, 'LINEAR')
    B.vis(house, [(F(12.5), F(15.6))])

    # ---------- окно: вспышка тёплого света, под ней смена кадра ----------
    # (заказчик: вместо наплыва — вспышка, без двойного контура)
    FL0, SW, FL1 = 14.2, 15.1, 15.2    # нарастание 0,9 с, смена кадра на пике, затухание с FL1
    W0 = SW
    for f in range(0, N_FR):
        h = f / B.FPS
        B.alpha(win9, f, 1.0 if f >= F(SW) else 0.0)
        B.alpha(win10, f, B.ease((h - 16.3) / 0.7) if h >= 16.3 else 0.0)
    B.set_interp(win9, 'LINEAR')
    B.set_interp(win10, 'LINEAR')
    B.vis(win9, [(F(SW), N_FR - 1)])
    for f in range(F(FL0) - 1, F(FL1 + 0.8) + 2):
        h = f / B.FPS
        if h < FL0:
            a = 0.0
        elif f < F(SW) - 1:
            a = B.ease((h - FL0) / (SW - FL0))
        elif f <= F(SW) + 2:
            a = 1.0
        else:
            a = 1 - B.ease((h - (SW + 3 / B.FPS)) / 0.7)
        B.alpha(flash, f, a)
    B.set_interp(flash, 'LINEAR')
    B.vis(flash, [(F(FL0) - 1, F(SW + 3 / B.FPS + 0.7) + 1)])
    B.vis(win10, [(F(16.3) - 1, N_FR - 1)])
    # медленный наезд на стекло, к колыбели
    rest = (0.0, 0.0, -WIN_D)
    bxw, byw = local_xy(*c['baby'])
    for f in range(F(W0) - 2, N_FR):
        h = f / B.FPS
        sk = 1.0 + 0.10 * B.ease_io((h - W0) / (18.0 - W0))
        rig.scale = (sk, sk, 1)
        # центр наезда смещён к малышу на треть
        rig.location = (rest[0] - bxw * (sk - 1) * 0.35, rest[1] - byw * (sk - 1) * 0.35, rest[2])
        rig.keyframe_insert('scale', frame=f)
        rig.keyframe_insert('location', frame=f)
    B.set_interp(rig, 'LINEAR')
    # месяц у стекла
    gm_scale = 0.40
    p0 = c['path'][0]
    for f in range(0, N_FR):
        h = f / B.FPS
        a = 0.0
        if h >= 15.25:
            a = B.ease((h - 15.25) / 0.5)
        if h >= 16.1:
            a *= 1 - B.ease((h - 16.1) / 0.8)
        B.alpha(gm, f, a)
        B.prop(gm, 'glow', f, a * (1 + 0.6 * B.ease((h - 15.8) / 0.6)))
        u = B.ease_io((h - 15.1) / 1.3)
        px = p0[0] + 140 * (1 - u)
        py = p0[1] - 160 * (1 - u) + 10 * math.sin(2 * math.pi * h / 2.2)
        x, y = local_xy(px, py)
        mrig.location = (x, y, 0.05)
        mrig.scale = (gm_scale, gm_scale, 1)
        mrig.rotation_euler = (0, 0, math.radians(3) * math.sin(2 * math.pi * h / 3.1))
        mrig.keyframe_insert('location', index=0, frame=f)
        mrig.keyframe_insert('location', index=1, frame=f)
        mrig.keyframe_insert('scale', frame=f)
        mrig.keyframe_insert('rotation_euler', index=2, frame=f)
    B.set_interp(gm, 'LINEAR')
    B.set_interp(mrig, 'LINEAR')
    B.vis(gm, [(F(15.25) - 1, F(17.1))])

    # искры: из месяца через стекло в колыбель
    rnd = random.Random(11 if hero == 'boy' else 12)
    NP = 46
    for i in range(NP):
        t0 = 15.75 + 1.2 * i / NP + rnd.uniform(-0.05, 0.05)
        dur = rnd.uniform(0.85, 1.15)
        size = rnd.uniform(40, 85)
        png = star_png if i % 3 == 0 else dot_png
        col = rnd.choice([(1.0, 0.86, 0.55), (1.0, 0.78, 0.45), (1.0, 0.92, 0.7)])
        ob = rig_child(f'spark{i}', png, 'add', 0, 0, rig, 0.1, size=(size, size), color=(*col, 0.0))
        wob = rnd.uniform(-25, 25)
        ph = rnd.uniform(0, 6.28)
        for f in range(F(t0) - 1, F(t0 + dur) + 2):
            h = f / B.FPS
            u = (h - t0) / dur
            if u < 0 or u > 1:
                a = 0.0
                uu = min(max(u, 0), 1)
            else:
                uu = u
                a = min(1.0, u / 0.15) * (1.0 if u < 0.8 else (1 - u) / 0.2) * 1.4
            px, py = catmull(c['path'], B.ease(uu) * 0.95 + 0.05 * uu)
            px += wob * math.sin(math.pi * uu) * math.cos(ph + 6 * uu)
            py += wob * 0.5 * math.sin(math.pi * uu) * math.sin(ph + 5 * uu)
            x, y = local_xy(px, py)
            ob.location = (x, y, 0.1)
            ob.keyframe_insert('location', frame=f)
            B.alpha(ob, f, a)
        B.set_interp(ob, 'LINEAR')
        B.vis(ob, [(F(t0) - 1, F(t0 + dur) + 1)])

    # ---------- вспышка в начале (золото тает), золото в конце ----------
    for f in range(0, N_FR):
        h = f / B.FPS
        a = 0.0
        if h < 1.0:
            a = 1 - B.ease(h / 1.0)
        if h >= 17.15:
            a = B.ease((h - 17.15) / 0.68)
        if f >= N_FR - 3:
            a = 1.0
        B.alpha(gold, f, a)
        w = 0.0
        if FL0 <= h < SW + 0.9:      # тёплый свет вспышки у окна
            w = 0.7 * (B.ease((h - FL0) / (SW - FL0)) if h < SW else 1 - B.ease((h - SW) / 0.9))
        if h < 1.7:
            w = 0.9 * (1 - B.ease(h / 1.7))
        if h >= 16.9:
            w = 0.9 * B.ease((h - 16.9) / 0.9)
        B.alpha(warm, f, w)
    B.set_interp(gold, 'LINEAR')
    B.set_interp(warm, 'LINEAR')
    B.vis(gold, [(0, F(1.0) + 1), (F(17.15) - 1, N_FR - 1)])
    B.vis(warm, [(0, F(1.7) + 1), (F(FL0) - 1, F(SW + 0.9) + 1), (F(16.9) - 1, N_FR - 1)])
    return sc


def local_xy(px, py):
    sw = B.px_scale(WIN_D)
    return ((px - B.KW / 2) * sw, (B.KH / 2 - py) * sw)


def rig_child(name, path, kind, ox, oy, parent, dz, size=None, color=(1, 1, 1, 1)):
    import bpy
    img = B.image(path)
    w, h = size or tuple(img.size)
    sw = B.px_scale(WIN_D)
    me = B.plane_mesh(name, w * sw, h * sw)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    ob.data.materials.append(B.material(name, img, kind))
    ob['kind'] = kind
    ob['tex'] = path
    ob['wh'] = [w * sw, h * sw]
    ob.color = color
    ob.parent = parent
    ob.matrix_parent_inverse.identity()
    lx, ly = local_xy(ox + w / 2, oy + h / 2)
    ob.location = (lx, ly, dz)
    return ob


def bpy_update():
    import bpy
    bpy.context.view_layer.update()


# ---------- дыхание одеяльца: радиальное «надувание» картинки ----------
def breath_hook(tex, ob):
    import numpy as np
    import cv2
    b = float(ob.get('breath', 0.0))
    if abs(b) < 1e-3:
        return tex
    cx, cy, R = ob['breath_c']
    base = tex.levels[0]
    x0, y0 = int(max(0, cx - R)), int(max(0, cy - R))
    x1, y1 = int(min(tex.w, cx + R)), int(min(tex.h, cy + R))
    yy, xx = np.mgrid[y0:y1, x0:x1].astype(np.float32)
    dx, dy = xx - cx, yy - cy
    r = np.sqrt(dx * dx + dy * dy) / R
    w = np.clip(1 - r * r, 0, 1) ** 2
    amp = 0.035 * b
    # точка берётся ближе к центру — картинка «раздувается»
    mx = xx - dx * amp * w
    my = yy - dy * amp * w - 6.0 * b * w    # и чуть приподнимается
    roi = cv2.remap(base, mx, my, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)

    class T:
        pass
    t = T()
    t.w, t.h = tex.w, tex.h
    arr = base.copy()
    arr[y0:y1, x0:x1] = roi

    def level(k, arr=arr):
        return arr, 1
    t.level = level
    return t


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('hero')
    ap.add_argument('--mp4', default='')
    ap.add_argument('--stills', default='')
    ap.add_argument('--only-stills', action='store_true')
    ap.add_argument('--blend', default='')
    ap.add_argument('--crf', type=int, default=20)
    a = ap.parse_args()
    import bpy
    import fastrender as FR
    sc = build(a.hero)
    still_dir = f'{HERE}/test_{a.hero}'
    os.makedirs(still_dir, exist_ok=True)
    stills = [int(x) for x in a.stills.split(',')] if a.stills else []
    hooks = {n: breath_hook for n in ('k5_moon', 'k5_closed', 'k6_moon')}
    frames = stills if a.only_stills else range(N_FR)
    FR.run(sc, sc.camera, frames, out_mp4=None if a.only_stills else a.mp4,
           stills=stills, still_dir=still_dir, hooks=hooks, crf=a.crf)
    if a.blend:
        bpy.ops.wm.save_as_mainfile(filepath=a.blend)
