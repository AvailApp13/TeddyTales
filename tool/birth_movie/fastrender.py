"""Быстрая отрисовка сцены Blender (плоскости-слои) на процессоре.

Cycles здесь без видеокарты — ~1 с на сэмпл даже для одной плоскости,
Workbench/EEVEE без GPU не запускаются. Поэтому сцена (камера, плоскости,
ключи, родители) — настоящая сцена Blender, а кадр считается так: для
каждой видимой плоскости углы проецируются камерой Blender
(world_to_camera_view), картинка натягивается перспективным преобразованием
(OpenCV), слои складываются в линейном свете от дальних к ближним — так же,
как это сделали бы материалы сцены в Cycles (прозрачный + свечение).

Кадры сразу уходят в ffmpeg (H.264), на диск картинки не пишутся.
"""
import math
import subprocess

import bpy
import cv2
import numpy as np
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Vector

W, H = 720, 1280


def to_lin(c):
    c = np.clip(c, 0, 1)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4).astype(np.float32)


def to_srgb(c):
    c = np.clip(c, 0, 1)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(c, 1 / 2.4) - 0.055)


class Tex:
    """Картинка в линейном свете (RGBA, умноженный на альфу) с уровнями уменьшения."""
    cache = {}

    def __init__(self, path):
        im = cv2.imread(path, cv2.IMREAD_UNCHANGED)
        if im.ndim == 2:
            im = cv2.cvtColor(im, cv2.COLOR_GRAY2BGR)
        if im.shape[2] == 3:
            a = np.ones(im.shape[:2], np.float32)
            rgb = im[:, :, ::-1].astype(np.float32) / 255
        else:
            a = im[:, :, 3].astype(np.float32) / 255
            rgb = im[:, :, [2, 1, 0]].astype(np.float32) / 255
        lin = to_lin(rgb)
        self.levels = [np.dstack([lin * a[..., None], a]).astype(np.float32)]
        self.h, self.w = a.shape

    @classmethod
    def get(cls, path):
        if path not in cls.cache:
            cls.cache[path] = Tex(path)
        return cls.cache[path]

    def level(self, k):
        """k — во сколько раз картинка уменьшается на экране (>1)."""
        L = 0
        while k >= 2.6 and L < 6:
            k /= 2
            L += 1
        while len(self.levels) <= L:
            self.levels.append(cv2.pyrDown(self.levels[-1]))
        return self.levels[L], 2 ** L


def plane_corners(ob):
    w, h = ob['wh']
    mw = ob.matrix_world
    loc = [(-w / 2, h / 2), (w / 2, h / 2), (w / 2, -h / 2), (-w / 2, -h / 2)]  # TL TR BR BL
    return [mw @ Vector((x, y, 0.0)) for x, y in loc]


def project(sc, cam, pts):
    out = []
    for p in pts:
        v = world_to_camera_view(sc, cam, p)
        out.append((v.x * W, (1 - v.y) * H, v.z))
    return out


def warp(tex, scr, extra_tf=None):
    """Натянуть картинку на четырёхугольник экрана. Возвращает (ROI, массив) или None."""
    xs = [p[0] for p in scr]
    ys = [p[1] for p in scr]
    x0, x1 = max(0, int(math.floor(min(xs))) - 1), min(W, int(math.ceil(max(xs))) + 1)
    y0, y1 = max(0, int(math.floor(min(ys))) - 1), min(H, int(math.ceil(max(ys))) + 1)
    if x1 <= x0 or y1 <= y0:
        return None
    # уменьшение
    sw = math.hypot(scr[1][0] - scr[0][0], scr[1][1] - scr[0][1])
    sh = math.hypot(scr[3][0] - scr[0][0], scr[3][1] - scr[0][1])
    k = max(1e-6, min(tex.w / max(sw, 1e-3), tex.h / max(sh, 1e-3)))
    src, f = tex.level(k)
    hh, ww = src.shape[:2]
    s_pts = np.float32([[0, 0], [ww, 0], [ww, hh], [0, hh]])
    d_pts = np.float32([[p[0] - x0, p[1] - y0] for p in scr])
    M = cv2.getPerspectiveTransform(s_pts, d_pts)
    out = cv2.warpPerspective(src, M, (x1 - x0, y1 - y0), flags=cv2.INTER_LINEAR,
                              borderMode=cv2.BORDER_CONSTANT, borderValue=(0, 0, 0, 0))
    return (x0, y0, x1, y1), out


def visible(ob):
    return ob.type == 'MESH' and not ob.hide_render and 'kind' in ob


def render_frame(sc, cam, hooks=None):
    """Кадр в линейном свете, (H, W, 3)."""
    img = np.zeros((H, W, 3), np.float32)
    obs = [o for o in sc.objects if visible(o)]
    cam_inv = cam.matrix_world.inverted()
    items = []
    for o in obs:
        if o['kind'] != 'sky' and o.color[3] <= 0.001 and o['kind'] != 'glowlayer':
            continue
        depth = -(cam_inv @ o.matrix_world.translation).z
        if depth <= 0.05:
            continue
        items.append((depth, o.get('order', 0), o))
    items.sort(key=lambda t: (-t[0], t[1]))
    for depth, _, o in items:
        kind = o['kind']
        scr = project(sc, cam, plane_corners(o))
        if min(p[2] for p in scr) <= 0.01:
            continue
        tex = Tex.get(o['tex'])
        tf = hooks.get(o.name) if hooks else None
        if tf is not None:
            tex = tf(tex, o)
        r = warp(tex, scr)
        if r is None:
            continue
        (x0, y0, x1, y1), px = r
        dst = img[y0:y1, x0:x1]
        col = np.array(o.color[:3], np.float32)
        a_obj = float(o.color[3])
        if kind == 'alpha' or kind == 'solid':
            if kind == 'solid':
                a = px[..., 3:4] * a_obj
                c = col[None, None, :] * a
            else:
                a = px[..., 3:4] * a_obj
                c = px[..., :3] * col * a_obj
            dst *= (1 - a)
            dst += c
        elif kind == 'add':
            dst += px[..., :3] * col * a_obj
        elif kind == 'sky':
            st = Tex.get(o['tex2'])
            r2 = warp(st, scr)
            tw = np.array([o.get('tw0', 1.0), o.get('tw1', 1.0), o.get('tw2', 1.0)], np.float32)
            sky = px[..., :3]
            if r2 is not None:
                (sx0, sy0, sx1, sy1), sp = r2
                stars = (sp[..., :3] * tw).sum(-1, keepdims=True) * np.array([1.0, 0.95, 0.9], np.float32)
                sky = sky.copy()
                if (sx0, sy0, sx1, sy1) == (x0, y0, x1, y1):
                    sky += stars
            a = px[..., 3:4] * a_obj
            dst *= (1 - a)
            dst += sky * a
        elif kind == 'glowlayer':
            g = Tex.get(o['tex2'])
            r2 = warp(g, scr)
            gs = float(o.get('glow', 1.0))
            if r2 is not None and r2[0] == (x0, y0, x1, y1):
                dst += r2[1][..., :3] * gs
            a = px[..., 3:4] * a_obj
            dst *= (1 - a)
            dst += px[..., :3] * a_obj
        img[y0:y1, x0:x1] = dst
    return img


class Encoder:
    def __init__(self, path, crf=20, fps=30):
        self.p = subprocess.Popen(
            ['ffmpeg', '-y', '-loglevel', 'error', '-f', 'rawvideo', '-pix_fmt', 'rgb24',
             '-s', f'{W}x{H}', '-r', str(fps), '-i', '-',
             *(['-c:v', 'libx264rgb', '-preset', 'ultrafast', '-qp', '0', '-pix_fmt', 'rgb24']
               if crf < 0 else
               ['-c:v', 'libx264', '-preset', 'slow', '-crf', str(crf), '-pix_fmt', 'yuv420p',
                '-tune', 'animation', '-movflags', '+faststart']), '-an', path],
            stdin=subprocess.PIPE)

    def write(self, lin, dither=True):
        s = to_srgb(lin)
        # лёгкий шум против полос на градиентах неба (на сплошном золоте — без него)
        if dither:
            s = s + (np.random.default_rng().random(s.shape, dtype=np.float32) - 0.5) / 255.0
        self.p.stdin.write((np.clip(s, 0, 1) * 255 + 0.5).astype(np.uint8).tobytes())

    def close(self):
        self.p.stdin.close()
        self.p.wait()


def save_jpg(path, lin):
    s = (np.clip(to_srgb(lin), 0, 1) * 255 + 0.5).astype(np.uint8)
    cv2.imwrite(path, s[:, :, ::-1], [cv2.IMWRITE_JPEG_QUALITY, 92])


def run(sc, cam, frames, out_mp4=None, stills=None, still_dir=None, crf=20, hooks=None):
    enc = Encoder(out_mp4, crf) if out_mp4 else None
    stills = set(stills or [])
    for f in frames:
        sc.frame_set(f)
        lin = render_frame(sc, cam, hooks)
        g = sc.objects.get('gold')
        solid = g is not None and not g.hide_render and g.color[3] >= 0.999
        if enc:
            enc.write(lin, dither=not solid)
        if f in stills and still_dir:
            save_jpg(f'{still_dir}/f{f:04d}.jpg', lin)
    if enc:
        enc.close()
