"""Общий кусок ролика 0–11 с (кадры раскадровки 1–3): ночь, месяц-колыбелька
качается, звёзды мерцают; звёздочки слетаются хороводом; одна падает в
месяц — вспышка тёплым золотом.

python3 common.py --out <папка> [--frames 0,150,300] [--samples 8]
"""
import argparse
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bscene as B  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
L1 = f'{HERE}/layers/k1'
SPR = f'{HERE}/layers/sprites'
os.makedirs(SPR, exist_ok=True)

N_FR = 330            # 11 с × 30
SKY, STARS, MOON, CLOUDS = 60.0, 45.0, 20.0, 12.0
Y0 = 11.5             # камера в начале выше на столько (м)
MOON_C = (765, 1590)  # центр диска месяца, px кадра 1
BOWL = (830, 1690)    # куда падает звезда (ложбинка месяца)
PIVOT = (765, 520)    # шарнир качания месяца (над ним)
LANT = (1050, 1268)   # кольцо фонарика
GOLD_T0, GOLD_T1 = 10.2, 10.95
WARM_T0, WARM_T1 = 9.3, 10.6


def t2f(t):
    return int(round(t * B.FPS))


def build(samples):
    sc, cam = B.reset((0, N_FR - 1), samples)
    star_png = B.star_sprite(f'{SPR}/star.png')
    dot_png = B.star_sprite(f'{SPR}/dot.png', spikes=False)
    glow_png = B.glow_sprite(f'{SPR}/glow.png')
    gold_png = B.gold_image(f'{SPR}/gold.png')

    # ---- слои кадра 1 ----
    import json
    meta = json.load(open(f'{L1}/meta.json'))
    sky = B.sky_plane('sky', f'{L1}/sky.png', f'{L1}/stars.png', SKY, 0, -900)
    piv = B.empty('moon_pivot', *PIVOT, MOON)
    glow = B.glow_plane('moon', f'{L1}/moon.png', f'{L1}/glow.png', MOON, *meta['moon_off'], parent=piv)
    lpiv = B.empty('lant_pivot', *LANT, MOON - 0.01, parent=piv)
    B.layer('lantern', f'{L1}/lantern.png', MOON - 0.01, 'alpha', *meta['lantern_off'], parent=lpiv)
    B.layer('clouds', f'{L1}/clouds.png', CLOUDS, 'alpha', *meta['clouds_off'])

    # ---- камера: опускается сверху к месяцу, в конце лёгкий наезд ----
    def cam_loc(f):
        t = f / B.FPS
        y = Y0 * (1 - B.ease_io(t / 4.2))
        z = -3.2 * B.ease(max(0.0, (t - 8.0) / 3.0)) ** 1.4
        # наезд чуть к ложбинке
        bx, by, _ = B.px_to_world(*BOWL, MOON)
        k = B.ease(max(0.0, (t - 8.0) / 3.0))
        return (bx * 0.12 * k, y + by * 0.12 * k, z)
    B.bake(cam, 'location', cam_loc, 0, N_FR - 1, step=2)

    # ---- качание месяца и фонарика ----
    T = 4.2
    B.bake(piv, 'rotation_euler',
           lambda f: (0, 0, math.radians(2.2) * math.sin(2 * math.pi * (f / B.FPS) / T)),
           0, N_FR - 1, step=2)
    B.bake(lpiv, 'rotation_euler',
           lambda f: (0, 0, -math.radians(3.2) * math.sin(2 * math.pi * ((f / B.FPS) - 0.45) / T)),
           0, N_FR - 1, step=2)

    # ---- мерцание звёзд ----
    for g in range(3):
        fq = (0.33, 0.52, 0.71)[g]
        ph = (0.0, 2.1, 4.0)[g]
        def tw(f, fq=fq, ph=ph):
            t = f / B.FPS
            return 1.0 + 0.42 * math.sin(2 * math.pi * fq * t + ph) + 0.15 * math.sin(2 * math.pi * fq * 2.7 * t + ph * 1.7)
        for f in range(0, N_FR, 3):
            B.prop(sky, f'tw{g}', f, max(0.25, tw(f)))
    B.set_interp(sky, 'LINEAR')

    # ---- хоровод звёздочек ----
    rnd = random.Random(7)
    cx, cy, cz = B.px_to_world(*MOON_C, MOON)
    s20 = B.px_scale(MOON)
    RX = 640 * s20
    RY = 150 * s20
    RZ = 4.5
    OMEGA = 2 * math.pi * 0.22   # оборотов в секунду
    N = 18
    warm = [(1.0, 0.86, 0.58), (1.0, 0.93, 0.75), (1.0, 0.80, 0.50)]
    flyers = []
    for i in range(N):
        th0 = 2 * math.pi * i / N
        t_in = 3.9 + 2.0 * rnd.random()
        side = rnd.choice(['top', 'left', 'right', 'top'])
        if side == 'top':
            spx, spy = rnd.uniform(-100, KW_ := 1636), rnd.uniform(-1100, -600)
        elif side == 'left':
            spx, spy = -350, rnd.uniform(-600, 1400)
        else:
            spx, spy = 1900, rnd.uniform(-600, 1400)
        sd = rnd.uniform(26, 40)
        start = B.px_to_world(spx, spy, sd)
        size_px = rnd.uniform(120, 175)
        col = warm[i % 3]
        flyers.append(dict(th0=th0, t_in=t_in, start=start, size=size_px, col=col,
                           bulge=rnd.uniform(-3, 3), tw=rnd.uniform(0, 6.28)))

    def orbit(th, shrink=1.0):
        return (cx + RX * shrink * math.cos(th), cy + RY * shrink * math.sin(th), cz - RZ * shrink * math.sin(th))

    FALL0, FALL1 = 8.0, 9.05      # падение звезды №0
    IN0, IN1 = 9.0, 9.7           # остальные уходят в месяц
    bwx, bwy, _ = B.px_to_world(*BOWL, MOON)
    bowl = (bwx, bwy, -(MOON - 0.4))

    def flyer_pos(fl, t, i):
        th = fl['th0'] + OMEGA * t
        if t < fl['t_in']:
            return None
        u = min(1.0, (t - fl['t_in']) / 1.7)
        k = B.ease(u)
        o = orbit(th)
        s = fl['start']
        p = [s[j] * (1 - k) + o[j] * k for j in range(3)]
        p[0] += fl['bulge'] * math.sin(math.pi * u)
        if i == 0 and t >= FALL0:
            # взлёт дугой и падение в ложбинку
            v = min(1.0, (t - FALL0) / (FALL1 - FALL0))
            o0 = orbit(fl['th0'] + OMEGA * FALL0)
            top = (cx + 2.0, cy + 9.0, cz + 1.0)
            a = [(1 - v) ** 2 * o0[j] + 2 * (1 - v) * v * top[j] + v * v * bowl[j] for j in range(3)]
            return a
        if i > 0 and t >= IN0:
            v = B.ease(min(1.0, (t - IN0) / (IN1 - IN0)))
            o2 = orbit(th, 1 - v)
            return [o2[0] * (1 - v) + bowl[0] * v, o2[1] * (1 - v) + bowl[1] * v, o2[2] * (1 - v) + bowl[2] * v]
        return p

    def flyer_alpha(fl, t, i):
        if t < fl['t_in']:
            return 0.0
        a = min(1.0, (t - fl['t_in']) / 0.5)
        a *= 1.25 + 0.35 * math.sin(2 * math.pi * 1.3 * t + fl['tw'])
        if i == 0 and t >= FALL0:
            a = (1.25 + 0.75 * B.ease((t - FALL0) / 0.6)) if t < FALL1 else max(0.0, 2.0 - (t - FALL1) / 0.3 * 2.0)
        elif i > 0 and t >= IN0:
            a *= max(0.0, 1 - (t - IN0) / (IN1 - IN0))
        return a

    def make_star(name, size_px, col, png=star_png):
        ob = B.layer(name, png, MOON, 'add', size=(size_px, size_px), color=(*col, 0.0))
        ob.location = (0, 0, -MOON)
        return ob

    STEP = 2
    for i, fl in enumerate(flyers):
        ob = make_star(f'flyer{i}', fl['size'] * (1.35 if i == 0 else 1.0), fl['col'])
        for f in range(0, N_FR, STEP):
            t = f / B.FPS
            p = flyer_pos(fl, t, i)
            if p is None:
                p = fl['start']
            ob.location = p
            ob.keyframe_insert('location', frame=f)
            ob.rotation_euler = (0, 0, 0.6 * math.sin(t * 1.7 + fl['tw']) + (t - FALL0) * 3 if (i == 0 and t > FALL0) else 0.6 * math.sin(t * 1.7 + fl['tw']))
            ob.keyframe_insert('rotation_euler', index=2, frame=f)
            B.alpha(ob, f, flyer_alpha(fl, t, i))
        B.set_interp(ob, 'LINEAR')
        f_on = t2f(fl['t_in']) - 2
        f_off = t2f(FALL1 + 0.3) if i == 0 else t2f(IN1) + 2
        B.vis(ob, [(max(0, f_on), min(N_FR - 1, f_off))])

    # хвост падающей звезды
    fl0 = flyers[0]
    for k in range(1, 9):
        ob = make_star(f'trail{k}', fl0['size'] * (1.0 - k * 0.08), (1.0, 0.82, 0.5), png=dot_png)
        for f in range(t2f(FALL0) - 4, t2f(FALL1) + 12, 1):
            t = f / B.FPS - k * 0.035
            p = flyer_pos(fl0, max(t, 0), 0) or fl0['start']
            ob.location = p
            ob.keyframe_insert('location', frame=f)
            a = 0.0
            if FALL0 <= t <= FALL1:
                a = 1.3 * (1 - k / 9.5)
            B.alpha(ob, f, a)
        B.set_interp(ob, 'LINEAR')
        B.vis(ob, [(t2f(FALL0) - 2, t2f(FALL1) + 4)])

    # ---- вспышка ----
    fx = B.layer('flash', glow_png, MOON - 0.5, 'add', size=(300, 300), color=(1.0, 0.60, 0.24, 0.0))
    fx.location = bowl
    for f in range(t2f(8.9), N_FR, 2):
        t = f / B.FPS
        u = max(0.0, (t - FALL1) / (11.0 - FALL1))
        sc_ = 1 + 16 * B.ease(u) ** 0.9
        fx.scale = (sc_, sc_, 1)
        fx.keyframe_insert('scale', frame=f)
        a = 0.0 if t < FALL1 else 1.5 * B.ease((t - FALL1) / 1.0)
        B.alpha(fx, f, a)
    B.set_interp(fx, 'LINEAR')
    B.vis(fx, [(t2f(FALL1) - 2, N_FR - 1)])
    # ореол месяца разгорается
    for f in range(0, N_FR, 3):
        t = f / B.FPS
        B.prop(glow, 'glow', f, 1.0 + 1.2 * B.ease((t - FALL1) / 1.2) if t > FALL1 else 1.0)
    B.set_interp(glow, 'LINEAR')

    # ---- тёплый свет заливает кадр (складывается), потом золото ----
    gw = B.layer('warm', glow_png, 1.0, 'add', size=(B.KW * 2.2, B.KW * 2.2), color=(1.0, 0.58, 0.22, 0))
    B.set_parent(gw, cam)
    gw.location = (0, -0.05, -1.0)
    gw.matrix_parent_inverse.identity()
    for f in range(0, N_FR, 2):
        t = f / B.FPS
        B.alpha(gw, f, 0.9 * B.ease((t - WARM_T0) / (WARM_T1 - WARM_T0)) ** 1.6 if t > WARM_T0 else 0.0)
    B.set_interp(gw, 'LINEAR')
    B.vis(gw, [(t2f(WARM_T0), N_FR - 1)])

    # ---- золото на весь экран (прикреплено к камере) ----
    g = B.layer('gold', gold_png, 1.0, 'alpha', size=(B.KW * 1.04, B.KW * 1.04 * 1280 / 720), color=(1, 1, 1, 0))
    g.location = (0, 0, -1.0)
    B.set_parent(g, cam)
    g.location = (0, 0, -1.0)
    g.matrix_parent_inverse.identity()
    for f in range(0, N_FR, 1):
        t = f / B.FPS
        B.alpha(g, f, B.ease((t - GOLD_T0) / (GOLD_T1 - GOLD_T0)) ** 1.3 if t > GOLD_T0 else 0.0)
    B.set_interp(g, 'LINEAR')
    B.vis(g, [(t2f(GOLD_T0), N_FR - 1)])
    return sc


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('--mp4', default='')
    ap.add_argument('--stills', default='')
    ap.add_argument('--still-dir', default=f'{HERE}/test_common')
    ap.add_argument('--blend', default='')
    ap.add_argument('--crf', type=int, default=20)
    ap.add_argument('--only-stills', action='store_true')
    a = ap.parse_args()
    import bpy
    import fastrender as FR
    sc = build(8)
    stills = [int(x) for x in a.stills.split(',')] if a.stills else []
    os.makedirs(a.still_dir, exist_ok=True)
    frames = stills if a.only_stills else range(N_FR)
    FR.run(sc, sc.camera, frames, out_mp4=None if a.only_stills else a.mp4,
           stills=stills, still_dir=a.still_dir, crf=a.crf)
    if a.blend:
        bpy.ops.wm.save_as_mainfile(filepath=a.blend)
