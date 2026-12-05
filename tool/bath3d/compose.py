"""Слои ванной из рендера коробки комнаты (tool/bath3d/scene.py).

Свет стен и пола посчитан с белым альбедо, поэтому любая плитка или краска —
это цвет × свет, без перерендера (как tool/nursery3d/compose.py). Узор
кладётся по точной перспективе: каждый пиксель обратной проекцией
переводится в метры своей грани (задняя, левая, правая стена, откосы окна,
пол), там считается плитка со швом. Рельеф кромок плитки — отношение
рендеров light / light_plain (Blender, те же формулы швов), поэтому шов в
цвете и шов в свете совпадают; у «белой стены без плитки» рельефа нет.

Подгонка под нынешнюю картинку (assets_src/rooms/bath_v2/bath_v2_941.png —
та же bath.jpg без потерь), чтобы вариант ПО УМОЛЧАНИЮ выглядел как сейчас:
  1. баланс белого и экспозиция — по медиане света задней стены;
  2. цвет плитки и пола «как виден» — по медианам картинки на чистых местах
     (где нет вещей, пузырей и теней от вещей — clean_mask);
  3. поле поправки света (одно число на пиксель, плавное) — отношение
     яркости картинки к сборке на чистых местах, сглаженное, под вещами —
     дотянутое с краёв. Им каждый вариант получает тот же рисунок света, что
     на картинке (тёплый луч на правой стене, пятно плафона, тень под окном).
     Потолок (неизменный) подгоняется по каждому каналу.
Поправки сохраняются в fit.npz — сборка вариантов дальше их только читает.

Слои для приложения собирает tool/bath3d/assemble.py (тени, боковые стены
и потолок по картинке, порядок — lib/game/bath_layers.dart); --layers здесь
пишет только черновые слои пустой коробки для проверки.

Запуск:
    python3 tool/bath3d/compose.py --render <рендер scene.py> --out <папка>
        [--fit] [--compare] [--sheet] [--layers <папка>] [--regions]
--fit      — подогнать умолчание под картинку и записать fit.npz;
--compare  — compare.jpg: картинка | сборка | разница (ΔE) и крупные планы;
--sheet    — листы всех вариантов: variants.jpg (пустая коробка) и
             variants_preview.jpg (с грубо вырезанными вещами картинки);
--layers   — слои стен, полов, отделки и сборка по умолчанию (WebP/PNG);
--regions  — таблица отличий по областям (печать и regions.json).
"""

import argparse
import json
import pathlib
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, str(pathlib.Path(__file__).parent))
import scene as room  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[2]
ORIGINAL = ROOT / 'assets_src/rooms/bath_v2/bath_v2_941.png'
W, H = room.W_PX, room.H_PX
LUM = np.array([0.2126, 0.7152, 0.0722])


# --- цвет ----------------------------------------------------------------------

def srgb_to_lin(c):
    c = np.asarray(c, dtype=np.float64) / 255.0
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def lin_to_srgb(lin):
    lin = np.clip(lin, 0, None)
    return np.where(lin <= 0.0031308, lin * 12.92, 1.055 * np.power(lin, 1 / 2.4) - 0.055)


def soft_knee(lin, knee=0.85):
    """Мягкое плечо вместо обрезки: светлое не выгорает пятном."""
    x = np.clip(lin, 0, None).copy()
    over = x > knee
    x[over] = knee + (1 - knee) * np.tanh((x[over] - knee) / (1 - knee))
    return x


def to8(lin):
    return (np.clip(lin_to_srgb(soft_knee(lin)), 0, 1) * 255 + 0.5).astype(np.uint8)


def hexrgb(h):
    return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5))


def lab(srgb8):
    """sRGB 0…255 → CIE Lab (D65)."""
    lin = srgb_to_lin(srgb8)
    m = np.array([[0.4124, 0.3576, 0.1805], [0.2126, 0.7152, 0.0722], [0.0193, 0.1192, 0.9505]])
    xyz = lin @ m.T / np.array([0.95047, 1.0, 1.08883])
    f = np.where(xyz > 0.008856, np.cbrt(xyz), 7.787 * xyz + 16 / 116)
    return np.stack([116 * f[..., 1] - 16, 500 * (f[..., 0] - f[..., 1]),
                     200 * (f[..., 1] - f[..., 2])], axis=-1)


# --- файлы рендера ---------------------------------------------------------------

def load_exr(path):
    import bpy
    img = bpy.data.images.load(str(path), check_existing=False)
    w, h = img.size
    px = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    bpy.data.images.remove(img)
    return px.reshape(h, w, 4)[::-1].copy()


def load_mask(path):
    a = np.asarray(Image.open(path), dtype=np.float32)
    return a[..., 3] / (65535.0 if a.max() > 255 else 255.0)


def down(a, k):
    """Уменьшение в k раз усреднением (k — целое)."""
    if k == 1:
        return a
    h, w = a.shape[0] // k * k, a.shape[1] // k * k
    a = a[:h, :w]
    return a.reshape(h // k, k, w // k, k, *a.shape[2:]).mean(axis=(1, 3))


def up(a, shape):
    import cv2
    return cv2.resize(a.astype(np.float32), (shape[1], shape[0]), interpolation=cv2.INTER_LINEAR)


# --- чистые места картинки ---------------------------------------------------------
# Где на картинке видна сама коробка — стена, пол, потолок, — а не вещи,
# пузыри или тени от вещей (обмер: assets_src/rooms/bath3d/measure.json).
# Прямоугольники (u0, v0, u1, v1) с запасом; круги — пузыри (u, v, r).
FIXTURE_BOXES = {
    'lamp': (380, 10, 592, 140),
    'window': (36, 126, 195, 612),
    'mirror': (0, 535, 110, 870),
    'shelves': (228, 248, 812, 625),       # и тень полок: вниз и вправо (свет из окна слева)
    'tub': (148, 795, 832, 1262),          # и тень под ванной на полу
    'vanity': (0, 828, 272, 1440),         # и тень тумбы на полу
    'toilet': (672, 930, 941, 1425),
    'paper': (808, 960, 916, 1085),
}
BUBBLES = [(317, 720, 19), (253, 773, 28), (345, 813, 22), (231, 846, 13), (693, 750, 28),
           (636, 791, 20), (716, 829, 19), (767, 858, 16), (560, 808, 12), (18, 718, 12),
           (50, 773, 26)]
RUG = [(268, 1276), (685, 1276), (827, 1676), (112, 1676)]


def fixture_mask(margin=0):
    """1 — вещь (или пузырь, или тень от вещи) по картинке, 0 — чистая коробка."""
    import cv2
    m = np.zeros((H, W), np.uint8)
    for u0, v0, u1, v1 in FIXTURE_BOXES.values():
        m[max(v0 - margin, 0):v1 + margin, max(u0 - margin, 0):u1 + margin] = 1
    for u, v, r in BUBBLES:
        cv2.circle(m, (u, v), r + margin, 1, -1)
    rug = np.array(RUG, np.int32)
    cv2.fillPoly(m, [rug], 1)
    if margin:
        k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * margin + 1, 2 * margin + 1))
        m = cv2.dilate(m, k)
    return m.astype(bool)


# --- комната ------------------------------------------------------------------------

class Room:
    """Рендер коробки: свет стен и пола (белые), маски классов и граней."""

    def __init__(self, render_dir):
        d = pathlib.Path(render_dir)
        self.dir = d
        light = load_exr(d / 'light.exr')[..., :3].astype(np.float32)
        plain = load_exr(d / 'light_plain.exr')[..., :3].astype(np.float32)
        self.h, self.w = plain.shape[:2]
        self.k = int(round(self.w / W))           # во сколько раз рендер крупнее кадра
        self.mask = {c: load_mask(d / f'mask_{c}.png') for c in room.CLASSES + room.FACES}
        # Рельеф кромок плитки: отношение яркостей с рельефом и без. Вне
        # полосы кромки — ровно 1 (там два рендера отличаются только шумом).
        r = (light @ LUM) / np.maximum(plain @ LUM, 1e-5)
        self.relief_raw = np.clip(r, 0.5, 1.6).astype(np.float32)
        self.plain_rgb = plain
        yy, xx = np.mgrid[0:self.h, 0:self.w].astype(np.float32)
        self.u = (xx + 0.5) / self.k
        self.v = (yy + 0.5) / self.k
        fm = down(self.mask['walls'], self.k)
        clean = (fm > 0.999) & ~fixture_mask(6)
        backc = clean & (down(self.mask['back'], self.k) > 0.999)
        self.clean_frame = {'walls': clean, 'back': backc}
        # Баланс белого и экспозиция — по медиане света чистой задней стены.
        bk = up(backc.astype(np.float32), (self.h, self.w)) > 0.99
        m = np.median(plain[bk], axis=0)
        self.wb = (m @ LUM) / m
        lw = plain * self.wb / room.NEUTRAL
        self.exposure = 1.0 / np.median(lw[bk] @ LUM)
        self.light = (lw * self.exposure).astype(np.float32)   # свет на белом, обычный = 1
        self.fit = None
        self._cache = {}
        f = d / 'fit.npz'
        if f.exists():
            self.load_fit(f)

    # --- поправки --------------------------------------------------------------
    def load_fit(self, path):
        z = np.load(path)
        self.fit = {k: z[k] for k in z.files}

    def field(self, name):
        """Поле поправки (кадр) → размер рендера."""
        if self.fit is None or name not in self.fit:
            return None
        return up(self.fit[name], (self.h, self.w))

    # --- координаты на гранях (м) ------------------------------------------------
    def face_point(self, face, su=0.0, sv=0.0):
        """Точка (x, y, z, м) плоскости грани под пикселем — обратная проекция."""
        u = self.u + su / self.k
        v = self.v + sv / self.k
        F, (u0, v0) = room.F_PX, room.VP
        axis, val = room.FACE_PLANE[face]
        # луч камеры: (x, y, z) = (u − u0, F, v0 − v)·λ/F + (0, 0, EYE)
        dx, dz = (u - u0) / F, (v0 - v) / F
        if axis == 1:                       # плоскость y = val
            lam = val
        elif axis == 0:                     # x = val
            lam = val / np.where(np.abs(dx) < 1e-6, 1e-6, dx)
        else:                               # z = val
            lam = (val - room.EYE) / np.where(np.abs(dz) < 1e-6, 1e-6, dz)
        lam = np.clip(lam, 0.01, 100.0)
        return dx * lam, lam, room.EYE + dz * lam

    def face_st(self, face, su=0.0, sv=0.0):
        """Узор грани под пикселем: s, t (м) — по scene.FACE_MAP, как в
        scene.tile_material: шов в цвете и в рельефе совпадает."""
        x, y, z = self.face_point(face, su, sv)
        a_s, b_s, a_t, b_t = room.FACE_MAP[face][:4]
        s_ = a_s[0] * x + a_s[1] * y + a_s[2] * z + b_s
        t_ = a_t[0] * x + a_t[1] * y + a_t[2] * z + b_t
        return s_, t_

    def floor_xy(self, su=0.0, sv=0.0):
        u = self.u + su / self.k
        v = self.v + sv / self.k
        dv = np.maximum(v - room.VP[1], 0.5)
        y = room.F_PX * room.EYE / dv
        x = (u - room.VP[0]) * y / room.F_PX
        return x, y

    FACE_TILE = {f: m[4:] for f, m in room.FACE_MAP.items()}

    def edge_dist(self, face, su=0.0, sv=0.0):
        s, t = self.face_st(face, su, sv)
        ss, ts = self.FACE_TILE[face]
        fs = np.mod(s / ss, 1.0)
        ft = np.mod(t / ts, 1.0)
        return np.minimum(np.minimum(fs, 1 - fs) * ss, np.minimum(ft, 1 - ft) * ts)

    def relief(self, gain=1.0):
        """Рельеф кромок плитки (множитель света) — только в полосе у швов."""
        key = ('relief', gain)
        if key not in self._cache:
            self._cache[key] = self._relief(gain)
        return self._cache[key]

    def _relief(self, gain):
        band = np.zeros((self.h, self.w), np.float32)
        lim = room.GROUT / 2 + room.EDGE + 0.0015
        for f in room.FACES:
            near = (self.edge_dist(f) < lim).astype(np.float32)
            band = np.maximum(band, near * self.mask[f])
        import cv2
        band = cv2.GaussianBlur(band, (0, 0), 0.7)
        r = 1 + (self.relief_raw - 1) * band
        return np.power(r, gain).astype(np.float32)

    # --- узоры ----------------------------------------------------------------
    SUB = ((-0.25, -0.25), (0.25, -0.25), (-0.25, 0.25), (0.25, 0.25))

    def grout_cover(self):
        """Доля шва в пикселе стены (кадр рендера), с учётом граней."""
        if 'grout' not in self._cache:
            acc = np.zeros((self.h, self.w), np.float32)
            wsum = np.zeros((self.h, self.w), np.float32)
            for f in room.FACES:
                m = self.mask[f]
                if m.max() < 0.01:
                    continue
                g = 0
                for su, sv in self.SUB:
                    g = g + (self.edge_dist(f, su, sv) < room.GROUT / 2)
                acc += m * (g / len(self.SUB))
                wsum += m
            self._cache['grout'] = np.where(wsum > 0.01, acc / np.maximum(wsum, 1e-3), 0.0)
        return self._cache['grout']

    def wall_albedo(self, spec):
        """Альбедо стены для варианта spec (см. WALLS)."""
        if spec['kind'] == 'plain':
            return np.broadcast_to(srgb_to_lin(hexrgb(spec['color'])).astype(np.float32),
                                   (self.h, self.w, 3))
        tile = srgb_to_lin(hexrgb(spec['color'])).astype(np.float32)
        grout = srgb_to_lin(hexrgb(spec['grout'])).astype(np.float32)
        g = self.grout_cover()[..., None]
        return tile * (1 - g) + grout * g

    def floor_geometry(self, size, phase, grout_w, edge, light_dir):
        """Раскладка пола под пикселем: доля шва, доля «второго» цвета
        (шахматка), рельеф кромок. Кэшируется — от цвета не зависит."""
        key = ('floor', size, phase, grout_w, edge, light_dir)
        if key in self._cache:
            return self._cache[key]
        sx, sy = size
        x0, y0 = phase
        g2 = grout_w / 2
        lx, ly = light_dir
        gsum = np.zeros((self.h, self.w), np.float32)
        c2sum = np.zeros((self.h, self.w), np.float32)
        shade = np.zeros((self.h, self.w), np.float32)

        def ramp(dd):
            t = np.clip((dd - g2) / edge, 0, 1)
            return 6 * t * (1 - t)                     # наклон кромки (производная smoothstep)

        for su, sv in self.SUB:
            x, y = self.floor_xy(su, sv)
            a = (x - x0) / sx
            b = (y - y0) / sy
            i, j = np.floor(a), np.floor(b)
            fa, fb = (a - i) * sx, (b - j) * sy            # м от левой и ближней кромки
            da = np.minimum(fa, sx - fa)
            db = np.minimum(fb, sy - fb)
            gr = np.minimum(da, db) < g2
            gsum += gr
            c2sum += (~gr) & (((i + j) % 2) != 0)
            # левая кромка (fa мала) смотрит влево (−x), правая — вправо (+x);
            # ближняя (fb мала) — к камере (−y), дальняя — вглубь (+y)
            sxl = np.where(fa < sx / 2, -ramp(fa), ramp(sx - fa))
            syl = np.where(fb < sy / 2, -ramp(fb), ramp(sy - fb))
            shade += sxl * lx + syl * ly
        n = len(self.SUB)
        out = (gsum / n, c2sum / n, shade / n)
        self._cache[key] = out
        return out

    def floor_pattern(self, spec):
        """Плитка пола: альбедо и рельеф кромок. Рисуется здесь, а не в
        Blender: под острым углом камеры рельеф пола — тонкие линии, их проще
        и точнее положить кодом. Свет на кромках — из окна и от плафона:
        дальняя кромка ближней плитки и левая кромка правой — светлее,
        напротив — темнее (как на картинке)."""
        g, c2f, shade = self.floor_geometry(
            tuple(spec.get('size', FLOOR_TILE)), tuple(spec.get('phase', FLOOR_PHASE)),
            spec.get('grout_w', 0.005), spec.get('edge', 0.004), FLOOR_EDGE_LIGHT)
        c1 = srgb_to_lin(hexrgb(spec['color'])).astype(np.float32)
        c2 = srgb_to_lin(hexrgb(spec.get('color2', spec['color']))).astype(np.float32)
        gc = srgb_to_lin(hexrgb(spec['grout'])).astype(np.float32)
        g, c2f = g[..., None], c2f[..., None]
        alb = c1 * (1 - g - c2f) + c2 * c2f + gc * g
        return alb, 1 + spec.get('relief', FLOOR_RELIEF) * shade

    # --- слои -------------------------------------------------------------------
    def chroma(self, name, strength):
        """Поле цвета света (3 канала, яркость 1): тёплый луч, холодные углы —
        как на картинке. strength 1 — у варианта по умолчанию (совпадает с
        картинкой), у остальных — CHROMA_VARIANTS: часть оттенка картинки — это
        отсвет самой голубой плитки, его на другие цвета переносить не надо."""
        f = self.field(name)
        if f is None or strength <= 0:
            return None
        return 1 + strength * (f - 1)

    def wall_lin(self, spec, corr=True, gain=None):
        alb = self.wall_albedo(spec)
        light = self.light
        if corr and self.field('wall') is not None:
            light = light * self.field('wall')[..., None]
            ch = self.chroma('wall_rgb', spec.get('chroma', CHROMA_VARIANTS))
            if ch is not None:
                light = light * ch
        if spec['kind'] == 'tile':
            g = RELIEF_GAIN if gain is None else gain
            light = light * self.relief(g)[..., None]
        return alb * light

    def floor_lin(self, spec, corr=True):
        alb, shade = self.floor_pattern(spec)
        light = self.light * self.floor_norm
        if corr and self.field('floor') is not None:
            light = light * self.field('floor')[..., None]
            ch = self.chroma('floor_rgb', spec.get('chroma', CHROMA_VARIANTS))
            if ch is not None:
                light = light * ch
        lin = alb * light * shade[..., None]
        # Свет на светлом полу не выгорает: верх мягко прижат (как в игровой).
        knee, top = 0.80, 0.25
        over = lin > knee
        lin[over] = knee + top * np.tanh((lin[over] - knee) / top)
        return lin

    @property
    def floor_norm(self):
        """Свет пола в долях обычного света пола (как «цвет как виден»)."""
        if not hasattr(self, '_fn'):
            fm = self.mask['floor'] > 0.999
            ff = down(fm.astype(np.float32), self.k) > 0.999
            clean = up((ff & ~fixture_mask(6)).astype(np.float32), (self.h, self.w)) > 0.99
            self._fn = 1.0 / np.median(self.light[clean] @ LUM)
        return self._fn

    def ceiling_lin(self, corr=True):
        lin = self.plain_rgb * self.wb * self.exposure
        if corr and self.fit is not None and 'ceil_rgb' in self.fit:
            lin = lin * up(self.fit['ceil_rgb'], (self.h, self.w))
        return lin

    def view_lin(self):
        # Вид в окне светится сам: экспозиция комнаты его не касается.
        return self.plain_rgb

    def frame(self, lin):
        return down(lin, self.k)

    def compose_default(self, wall=None, floor=None, corr=True):
        """Сборка коробки (кадр 941 × 1672, линейный свет, без вещей)."""
        wall = wall or WALLS[DEFAULT_WALL]
        floor = floor or FLOORS[DEFAULT_FLOOR]
        wl = self.wall_lin(wall, corr)
        fl = self.floor_lin(floor, corr)
        cl = self.ceiling_lin(corr)
        vl = self.view_lin()
        mf, mc, mv = (self.mask[c][..., None] for c in ('floor', 'ceiling', 'view'))
        lin = wl * (1 - mf - mc - mv).clip(0, 1) + fl * mf + cl * mc + vl * mv
        return self.frame(lin)


# --- варианты (цвет «как виден» в обычном свете комнаты) ------------------------------
# Пол: плитка 0,2307 м поперёк × 0,2874 м вглубь — так ряды и продольные швы
# ложатся на швы картинки при F = 1450 (на картинке плитка нарисована
# квадратной в своей перспективе); фаза — по швам картинки.
FLOOR_TILE = (0.2307, 0.2874)       # МНК: 0,2307 (4 шва) × 0,2874 (7 рядов, ±1 px)
FLOOR_PHASE = (0.104, room.D - 0.1283)
FLOOR_EDGE_LIGHT = (-0.55, 0.85)    # свет на кромках плитки пола: слева и из глубины
FLOOR_RELIEF = 0.16
RELIEF_GAIN = 1.8      # рельеф Blender слабее нарисованного: тёмная кромка как на картинке
CHROMA_VARIANTS = 0.5

DEFAULT_WALL = 'wall_tile_blue'
DEFAULT_FLOOR = 'floor_tile_sand'

# id стены → вид. tile — плитка с рельефом, plain — гладкая краска.
WALLS = {
    'wall_tile_blue': dict(kind='tile', color='#94B4CE', grout='#B8C9D9', chroma=1.0),  # нынешняя
    'wall_tile_mint': dict(kind='tile', color='#9FCBBB', grout='#B9D6C9'),
    'wall_tile_rose': dict(kind='tile', color='#E4ADA3', grout='#E9C3BA'),
    'wall_tile_lavender': dict(kind='tile', color='#B9AFD6', grout='#CCC5DC'),
    'wall_tile_cream': dict(kind='tile', color='#EAD9BF', grout='#EEE2CF'),
    'wall_tile_cornflower': dict(kind='tile', color='#7E9FCF', grout='#A3B8D6'),
    'wall_tile_white': dict(kind='tile', color='#EEEDE8', grout='#CFCFC9'),
    'wall_plain_white': dict(kind='plain', color='#F0ECE6'),
}

FLOORS = {
    'floor_tile_sand': dict(color='#DFC1A6', grout='#C9A587', chroma=1.0),     # нынешний
    'floor_tile_cream': dict(color='#EEE3D3', grout='#D3C6B4'),
    'floor_tile_white': dict(color='#F0EEEA', grout='#CFCBC4'),
    'floor_tile_checker': dict(color='#F1E8DA', color2='#A9C3DB', grout='#D8CFC2'),
    'floor_tile_peach': dict(color='#E8BFA4', grout='#D2A587'),
    'floor_tile_grey': dict(color='#D9D5CF', grout='#BDB8B1',
                            size=(0.44, 0.44 * FLOOR_TILE[1] / FLOOR_TILE[0]),
                            phase=(0.104 - 0.2307 / 2, room.D - 0.1283)),
}

NAMES_RU = {
    'wall_tile_blue': 'Голубая плитка (сейчас)', 'wall_tile_mint': 'Мятная плитка',
    'wall_tile_rose': 'Розовая плитка', 'wall_tile_lavender': 'Лавандовая плитка',
    'wall_tile_cream': 'Кремовая плитка', 'wall_tile_cornflower': 'Васильковая плитка',
    'wall_tile_white': 'Белая плитка', 'wall_plain_white': 'Белая стена без плитки',
    'floor_tile_sand': 'Песочный пол (сейчас)', 'floor_tile_cream': 'Кремовый пол',
    'floor_tile_white': 'Белый пол', 'floor_tile_checker': 'Шахматка',
    'floor_tile_peach': 'Персиковый пол', 'floor_tile_grey': 'Серая крупная плитка',
}


# --- подгонка под картинку ------------------------------------------------------------

def original_lin():
    return srgb_to_lin(np.asarray(Image.open(ORIGINAL).convert('RGB'), dtype=np.float64)).astype(np.float32)


FIT_MARGIN = 20     # запас вокруг вещей при подгонке: их тени дадут слои вещей
REPORT_MARGIN = 6


def clean_masks(r, margin=FIT_MARGIN):
    """Чистые места картинки по классам (кадр): маска класса без краёв и без
    вещей с их тенями (margin — запас вокруг вещей, px)."""
    import cv2
    fix = fixture_mask(margin)
    out = {}
    for c in room.CLASSES + room.FACES:
        m = down(r.mask[c], r.k) > 0.999
        m = cv2.erode(m.astype(np.uint8), np.ones((5, 5), np.uint8)).astype(bool)
        out[c] = m & ~fix
    return out


def blur(a, sigma):
    """Гаусс; крупные — на уменьшенной копии (быстро, поле плавное)."""
    import cv2
    a = a.astype(np.float32)
    if sigma < 12:
        return cv2.GaussianBlur(a, (0, 0), sigma)
    f = int(sigma // 6)
    h, w = a.shape[:2]
    small = cv2.resize(a, (max(1, w // f), max(1, h // f)), interpolation=cv2.INTER_AREA)
    small = cv2.GaussianBlur(small, (0, 0), sigma / f)
    return cv2.resize(small, (w, h), interpolation=cv2.INTER_LINEAR)


def gauss_fill(ratio, weight, sigmas):
    """Плавное поле по точкам с весом: нормированная свёртка Гаусса от крупной
    к мелкой; где мелкой не хватает точек (под вещами), остаётся крупная."""
    ratio = ratio.astype(np.float32)
    weight = weight.astype(np.float32)
    out = None
    for s in sorted(sigmas, reverse=True):
        num = blur(ratio * weight, s)
        den = blur(weight, s)
        est = num / np.maximum(den, 1e-6)
        if out is None:
            out = np.where(den > 1e-4, est, 1.0)
        else:
            conf = np.clip(den / 0.35, 0, 1)
            out = conf * est + (1 - conf) * out
    return out.astype(np.float32)


def chroma_field(orig, comp, mask, ref, sigmas):
    """Оттенок света картинки относительно сборки: по каналам, яркость 1,
    медиана по опорной зоне — 1."""
    yo = orig @ LUM
    yc = np.maximum(comp @ LUM, 1e-5)
    ch = []
    for i in range(3):
        rr = (orig[..., i] / np.maximum(comp[..., i], 1e-5)) / np.maximum(yo / yc, 1e-5)
        ch.append(gauss_fill(np.clip(rr, 0.5, 2.0), mask, sigmas))
    ch = np.stack(ch, axis=-1)
    ch = ch / np.median(ch[ref], axis=0)
    return (ch / np.maximum(ch @ LUM, 1e-5)[..., None]).astype(np.float32)


def lin_hex(lin):
    s = np.clip(lin_to_srgb(np.asarray(lin)), 0, 1) * 255 + 0.5
    return '#%02X%02X%02X' % tuple(int(x) for x in s)


def fit_default(r, out):
    """Подогнать вариант по умолчанию под картинку: цвета «как виден» и поля
    поправки света. Пишет fit.npz (поля в четверть кадра) и fit.json."""
    orig = original_lin()
    import cv2
    cm = clean_masks(r)
    # Поля — только по середине плиток: швы картинки и сборки расходятся на
    # 1–2 px, иначе сетка швов отпечаталась бы в поле.
    near_w = cv2.dilate((down(r.grout_cover(), r.k) > 0.01).astype(np.uint8), np.ones((7, 7), np.uint8)) > 0
    g, _, _ = r.floor_geometry(tuple(FLOORS[DEFAULT_FLOOR].get('size', FLOOR_TILE)),
                               tuple(FLOORS[DEFAULT_FLOOR].get('phase', FLOOR_PHASE)),
                               0.005, 0.004, FLOOR_EDGE_LIGHT)
    near_f = cv2.dilate((down(g, r.k) > 0.01).astype(np.uint8), np.ones((7, 7), np.uint8)) > 0
    r.fit = {}
    wall = dict(WALLS[DEFAULT_WALL])
    floor = dict(FLOORS[DEFAULT_FLOOR])
    walls_all = cm['walls'] & ~near_w
    back = cm['back'] & ~near_w

    def med(img, m):
        # средний цвет (по нему и отчёт по областям)
        return img[m].mean(axis=0)

    # Стены: цвет плитки и шва (шов держит своё отношение к плитке) и поле.
    tile = srgb_to_lin(hexrgb(wall['color']))
    grout = srgb_to_lin(hexrgb(wall['grout']))
    field = np.ones((H, W), np.float32)
    for it in range(4):
        r.fit['wall'] = field
        comp = r.frame(r.wall_lin(dict(wall, color=lin_hex(tile), grout=lin_hex(grout))))
        k = med(orig, back) / med(comp, back)
        tile, grout = tile * k, grout * k
        comp = comp * k
        ratio = (orig @ LUM) / np.maximum(comp @ LUM, 1e-5)
        field = field * gauss_fill(np.clip(ratio, 0.3, 3), walls_all, (30, 90, 250, 500))
        field = field / np.median(field[back])
    r.fit['wall'] = field
    r.fit.pop('wall_rgb', None)
    comp = r.frame(r.wall_lin(dict(wall, color=lin_hex(tile), grout=lin_hex(grout))))
    k = med(orig, back) / med(comp, back)
    tile, grout = tile * k, grout * k
    r.fit['wall_rgb'] = chroma_field(orig, comp * k, walls_all, back, (30, 90, 250, 500))
    wall_hex = (lin_hex(tile), lin_hex(grout))

    # Пол.
    ftile = srgb_to_lin(hexrgb(floor['color']))
    fgrout = srgb_to_lin(hexrgb(floor['grout']))
    fm = cm['floor'] & ~near_f
    ffield = np.ones((H, W), np.float32)
    for it in range(4):
        r.fit['floor'] = ffield
        comp = r.frame(r.floor_lin(dict(floor, color=lin_hex(ftile), grout=lin_hex(fgrout))))
        k = med(orig, fm) / med(comp, fm)
        ftile, fgrout = ftile * k, fgrout * k
        comp = comp * k
        ratio = (orig @ LUM) / np.maximum(comp @ LUM, 1e-5)
        ffield = ffield * gauss_fill(np.clip(ratio, 0.3, 3), fm, (30, 90, 250, 500))
        ffield = ffield / np.median(ffield[fm])
    r.fit['floor'] = ffield
    r.fit.pop('floor_rgb', None)
    comp = r.frame(r.floor_lin(dict(floor, color=lin_hex(ftile), grout=lin_hex(fgrout))))
    k = med(orig, fm) / med(comp, fm)
    ftile, fgrout = ftile * k, fgrout * k
    r.fit['floor_rgb'] = chroma_field(orig, comp * k, fm, fm, (30, 90, 250, 500))
    floor_hex = (lin_hex(ftile), lin_hex(fgrout))

    # Потолок — неизменный: по каждому каналу.
    cmask = cm['ceiling']
    ceil = r.frame(r.ceiling_lin(corr=False))
    crgb = np.stack([gauss_fill(np.clip(orig[..., i] / np.maximum(ceil[..., i], 1e-5), 0.2, 5),
                                cmask, (10, 30, 100, 300)) for i in range(3)], axis=-1)
    r.fit['ceil_rgb'] = crgb

    # четверть кадра: поля плавные, этого хватает
    import cv2
    q = {k: cv2.resize(v, ((W + 3) // 4, (H + 3) // 4), interpolation=cv2.INTER_AREA)
         for k, v in r.fit.items()}
    np.savez_compressed(out / 'fit.npz', **q)
    info = {'wall_tile': wall_hex[0], 'wall_grout': wall_hex[1],
            'floor_tile': floor_hex[0], 'floor_grout': floor_hex[1],
            'wb': [float(x) for x in r.wb], 'exposure': float(r.exposure),
            'floor_norm': float(r.floor_norm)}
    (out / 'fit.json').write_text(json.dumps(info, indent=1, ensure_ascii=False))
    print('подгонка:', info)
    r.load_fit(out / 'fit.npz')
    return info


def apply_fit_colors(info):
    """Цвета умолчания — из подгонки (если она есть)."""
    if not info:
        return
    WALLS[DEFAULT_WALL].update(color=info['wall_tile'], grout=info['wall_grout'])
    FLOORS[DEFAULT_FLOOR].update(color=info['floor_tile'], grout=info['floor_grout'])


# --- отчёт по областям ---------------------------------------------------------------

REGIONS = {
    'задняя стена, верхний ряд': ('back', (180, 150, 810, 250)),
    'задняя стена, слева': ('back', (180, 560, 330, 800)),
    'задняя стена, середина': ('back', (330, 560, 640, 800)),
    'задняя стена, справа': ('back', (640, 560, 812, 800)),
    'правая стена, верх': ('right', (812, 0, 941, 400)),
    'правая стена, середина': ('right', (812, 400, 941, 750)),
    'правая стена, низ (луч из окна)': ('right', (812, 750, 941, 960)),
    'левая стена': ('left', (0, 0, 178, 1000)),
    'потолок': ('ceiling', (0, 0, 941, 150)),
    'пол слева': ('floor', (0, 1250, 300, 1672)),
    'пол справа': ('floor', (650, 1250, 941, 1672)),
}


def region_report(r, comp_lin, raw_lin=None, path=None):
    """Средний цвет картинки и сборки в чистых местах областей, ΔE (Lab).
    raw_lin — сборка без поля поправки (чистый 3D-свет), для сравнения."""
    import cv2
    orig8 = np.asarray(Image.open(ORIGINAL).convert('RGB'), dtype=np.float64)
    comp8 = lin_to_srgb(soft_knee(comp_lin)) * 255
    cm = clean_masks(r)
    rows = []
    # поштучный ΔE — после лёгкого размытия (швы в 1–2 px не считаются)
    ob = cv2.GaussianBlur(orig8.astype(np.float32), (0, 0), 2.0)
    cb = cv2.GaussianBlur(comp8.astype(np.float32), (0, 0), 2.0)
    dpx = np.linalg.norm(lab(ob) - lab(cb), axis=-1)
    raw8 = lin_to_srgb(soft_knee(raw_lin)) * 255 if raw_lin is not None else None
    cm6 = clean_masks(r, REPORT_MARGIN)
    for name, (cls, (u0, v0, u1, v1)) in REGIONS.items():
        m = np.zeros((H, W), bool)
        m[v0:v1, u0:u1] = True
        m &= cm[cls]
        if m.sum() < 50:
            continue
        o, c = orig8[m].mean(axis=0), comp8[m].mean(axis=0)
        de = float(np.linalg.norm(lab(o) - lab(c)))
        row = {'область': name, 'пикселей': int(m.sum()),
               'картинка': [round(x) for x in o], 'сборка': [round(x) for x in c],
               'ΔE средних': round(de, 2), 'ΔE поштучно (медиана)': round(float(np.median(dpx[m])), 2),
               'ΔE поштучно (90 %)': round(float(np.percentile(dpx[m], 90)), 2)}
        if raw8 is not None:
            rr = raw8[m].mean(axis=0)
            row['без поправки'] = [round(x) for x in rr]
            row['ΔE без поправки'] = round(float(np.linalg.norm(lab(o) - lab(rr))), 2)
        rows.append(row)
    for cls, m in [(c_, cm[c_]) for c_ in ('walls', 'floor', 'ceiling')] + \
            [(c_ + ' (и у самых вещей)', cm6[c_]) for c_ in ('walls', 'floor')]:
        rows.append({'область': f'ВСЕ чистые: {cls}', 'пикселей': int(m.sum()),
                     'ΔE поштучно (медиана)': round(float(np.median(dpx[m])), 2),
                     'ΔE поштучно (90 %)': round(float(np.percentile(dpx[m], 90)), 2)})
    print(f'{"область":34s} {"картинка":>15s} {"сборка":>15s} {"ΔE":>6s} {"ΔEпикс":>7s} '
          f'{"без попр.":>15s} {"ΔE":>6s}')
    for row in rows:
        print(f'{row["область"]:34s} {str(row.get("картинка", "")):>15s} {str(row.get("сборка", "")):>15s} '
              f'{row.get("ΔE средних", ""):>6} {row["ΔE поштучно (медиана)"]:>7} '
              f'{str(row.get("без поправки", "")):>15s} {row.get("ΔE без поправки", ""):>6}')
    if path:
        pathlib.Path(path).write_text(json.dumps(rows, ensure_ascii=False, indent=1))
    return rows, dpx


# --- картинки для проверки -------------------------------------------------------------

_MATTE = {}
_MATTE_CEIL = {}


def fixture_matte(default8, thresh=10.0):
    """Грубая маска вещей нынешней картинки — только для предпросмотра:
    внутри областей вещей там, где картинка заметно отличается от коробки и
    при этом не похожа по оттенку ни на стену, ни на пол (тени от вещей на
    стене и полу остаются коробкой — настоящие тени дадут слои вещей)."""
    import cv2
    if 'm' in _MATTE:
        return _MATTE['m']
    orig8 = np.asarray(Image.open(ORIGINAL).convert('RGB'), dtype=np.float32)
    lo = lab(cv2.GaussianBlur(orig8, (0, 0), 1.0))
    ld = lab(cv2.GaussianBlur(default8.astype(np.float32), (0, 0), 1.0))
    d = np.linalg.norm(lo - ld, axis=-1)
    # тень на стене или полу: тот же оттенок, что у коробки, и не светлее её
    rug = np.zeros((H, W), np.uint8)
    cv2.fillPoly(rug, [np.array(RUG, np.int32)], 1)
    shadow = ((np.linalg.norm(lo[..., 1:] - ld[..., 1:], axis=-1) < 9.0)
              & (lo[..., 0] <= ld[..., 0] + 3) & (_MATTE_CEIL['m'] < 0.5) & (rug == 0))
    m = ((d > thresh) & fixture_mask(0) & ~shadow).astype(np.uint8)
    m |= cv2.erode(rug, np.ones((9, 9), np.uint8))      # коврик — весь
    m = cv2.morphologyEx(m, cv2.MORPH_CLOSE, np.ones((5, 5), np.uint8))
    m = cv2.morphologyEx(m, cv2.MORPH_OPEN, np.ones((3, 3), np.uint8))
    m = cv2.dilate(m, np.ones((3, 3), np.uint8)).astype(np.float32)
    _MATTE['m'] = cv2.GaussianBlur(m, (0, 0), 1.0)[..., None]
    _MATTE['o'] = orig8
    return _MATTE['m']


def preview_with_fixtures(c8, default8=None):
    """Предпросмотр: поверх сборки — вещи из нынешней картинки (грубая
    маска). Только для глаза: настоящие вещи — отдельные слои."""
    m = fixture_matte(c8 if default8 is None else default8)
    return (_MATTE['o'] * m + c8.astype(np.float32) * (1 - m)).astype(np.uint8)


def heatmap(dpx, clean, vmax=12.0):
    t = np.clip(dpx / vmax, 0, 1)
    rgb = np.stack([np.clip(2 * t, 0, 1), np.clip(2 - 2 * t, 0, 1) * np.clip(2 * t, 0, 1) + (1 - t) * 0.2,
                    np.clip(1 - 2 * t, 0, 1)], axis=-1)
    rgb = (rgb * 255).astype(np.uint8)
    rgb[~clean] = (60, 60, 60)
    return rgb


def label(img, text, size=26):
    from PIL import ImageDraw, ImageFont
    im = img.copy()
    dr = ImageDraw.Draw(im)
    try:
        font = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', size)
    except OSError:
        font = ImageFont.load_default()
    x0, y0, x1, y1 = dr.textbbox((10, 8), text, font=font)
    dr.rectangle((x0 - 6, y0 - 4, x1 + 6, y1 + 4), fill=(255, 255, 255))
    dr.text((10, 8), text, fill=(20, 20, 20), font=font)
    return im


def compare_sheet(r, comp_lin, dpx, path):
    _MATTE_CEIL['m'] = down(r.mask['ceiling'], r.k)
    orig = Image.open(ORIGINAL).convert('RGB')
    comp8 = to8(comp_lin)
    cm = clean_masks(r)
    clean = cm['walls'] | cm['floor'] | cm['ceiling']
    panels = [label(orig, 'нынешняя картинка'),
              label(Image.fromarray(comp8), '3D: коробка по умолчанию'),
              label(Image.fromarray(preview_with_fixtures(comp8)), '3D + вещи картинки (грубо, без теней)'),
              label(Image.fromarray(heatmap(dpx, clean)), 'разница ΔE: 0 синий … 12 красный')]
    w, h = W // 2, H // 2
    top = Image.new('RGB', (4 * w + 30, h), 'white')
    for i, p in enumerate(panels):
        top.paste(p.resize((w, h), Image.LANCZOS), (i * (w + 10), 0))
    # крупные планы: шов задней стены, правая стена, пол, левый угол
    crops = [('шов задней стены', (470, 600, 590, 700)), ('правая стена, луч', (812, 760, 941, 900)),
             ('пол справа', (760, 1440, 941, 1580)), ('потолок и угол', (100, 60, 300, 230)),
             ('левая стена у окна', (100, 160, 200, 300))]
    zh = 300
    row = Image.new('RGB', (top.width, 2 * zh + 50), 'white')
    x = 0
    for name, (u0, v0, u1, v1) in crops:
        zw = int(zh * (u1 - u0) / (v1 - v0))
        a = orig.crop((u0, v0, u1, v1)).resize((zw, zh), Image.LANCZOS)
        b = Image.fromarray(comp8).crop((u0, v0, u1, v1)).resize((zw, zh), Image.LANCZOS)
        row.paste(label(a, name, 16), (x, 0))
        row.paste(b, (x, zh + 10))
        x += zw + 12
        if x > row.width:
            break
    sheet = Image.new('RGB', (top.width, top.height + row.height + 10), 'white')
    sheet.paste(top, (0, 0))
    sheet.paste(row, (0, top.height + 10))
    sheet.save(path, quality=90)


def variants_sheet(r, path, with_fixtures=True):
    """Лист вариантов: 8 стен (с полом по умолчанию) и 5 полов (со стеной по
    умолчанию). with_fixtures — поверх грубо вырезанные вещи нынешней
    картинки, только для глаза (теней вещей там нет — их дадут слои вещей)."""
    _MATTE_CEIL['m'] = down(r.mask['ceiling'], r.k)
    shots = []
    for wid in WALLS:
        comp = r.compose_default(WALLS[wid], FLOORS[DEFAULT_FLOOR])
        shots.append((NAMES_RU[wid], comp))
    for fid in FLOORS:
        if fid == DEFAULT_FLOOR:
            continue
        comp = r.compose_default(WALLS[DEFAULT_WALL], FLOORS[fid])
        shots.append((NAMES_RU[fid], comp))
    cols, w = 7, 300
    h = int(w * H / W)
    rows = (len(shots) + cols - 1) // cols
    sheet = Image.new('RGB', (cols * (w + 8), rows * (h + 8)), 'white')
    for k, (name, lin) in enumerate(shots):
        c8 = to8(lin)
        if with_fixtures:
            c8 = preview_with_fixtures(c8, to8(shots[0][1]))
        im = label(Image.fromarray(c8).resize((w, h), Image.LANCZOS), name, 15)
        sheet.paste(im, ((k % cols) * (w + 8), (k // cols) * (h + 8)))
    sheet.save(path, quality=88)


# --- слои для приложения -----------------------------------------------------------------

def write_layers(r, out):
    """Слои коробки: стены walls/<id>.webp (непрозрачные, весь кадр), полы
    floors/<id>.webp (RGBA), отделка коробки shell_trim.webp (потолок и вид в
    окне, RGBA), сборка по умолчанию default_shell.jpg, образцы swatches/."""
    import cv2
    out = pathlib.Path(out)
    for d in ('walls', 'floors', 'swatches'):
        (out / d).mkdir(parents=True, exist_ok=True)
    nearw = cv2.dilate((down(r.mask['walls'], r.k) > 0.002).astype(np.uint8), np.ones((9, 9), np.uint8)) > 0
    sizes = {}
    for wid, spec in WALLS.items():
        lin = r.frame(r.wall_lin(spec))
        rgb = to8(lin)
        rgb[~nearw] = np.median(rgb[down(r.mask['walls'], r.k) > 0.99], axis=0).astype(np.uint8)
        p = out / 'walls' / f'{wid}.webp'
        Image.fromarray(rgb, 'RGB').save(p, quality=88, method=6)
        sizes[str(p.relative_to(out))] = p.stat().st_size
    fa = down(r.mask['floor'], r.k)
    above = np.clip(down(r.mask['ceiling'] + r.mask['view'], r.k), 0, 1)
    alpha = np.clip(fa / np.maximum(1 - above, 1e-3), 0, 1)
    alpha[fa < 0.002] = 0
    for fid, spec in FLOORS.items():
        prem = r.frame(r.floor_lin(spec) * r.mask['floor'][..., None])
        lin = prem / np.maximum(fa, 1e-4)[..., None]
        rgba = np.dstack([to8(lin), (alpha * 255 + 0.5).astype(np.uint8)])
        p = out / 'floors' / f'{fid}.webp'
        Image.fromarray(rgba, 'RGBA').save(p, quality=88, method=6)
        sizes[str(p.relative_to(out))] = p.stat().st_size
    # отделка коробки: потолок и вид в окне
    mc, mv = r.mask['ceiling'][..., None], r.mask['view'][..., None]
    prem = r.frame(r.ceiling_lin() * mc + r.view_lin() * mv)
    cov = r.frame(mc + mv)[..., 0]
    lin = prem / np.maximum(cov, 1e-4)[..., None]
    rgba = np.dstack([to8(lin), (np.clip(cov, 0, 1) * 255 + 0.5).astype(np.uint8)])
    p = out / 'shell_trim.webp'
    Image.fromarray(rgba, 'RGBA').save(p, quality=90, method=6)
    sizes['shell_trim.webp'] = p.stat().st_size
    default = to8(r.compose_default())
    Image.fromarray(default).save(out / 'default_shell.jpg', quality=92, optimize=True)
    # образцы для магазина: кусок стены над ванной и кусок пола справа
    for wid, spec in WALLS.items():
        c = to8(r.compose_default(spec, FLOORS[DEFAULT_FLOOR]))
        Image.fromarray(c).crop((560, 560, 800, 800)).resize((160, 160), Image.LANCZOS).save(
            out / 'swatches' / f'{wid}.webp', quality=88)
    for fid, spec in FLOORS.items():
        c = to8(r.compose_default(WALLS[DEFAULT_WALL], spec))
        Image.fromarray(c).crop((700, 1430, 941, 1671)).resize((160, 160), Image.LANCZOS).save(
            out / 'swatches' / f'{fid}.webp', quality=88)
    for k, v in sizes.items():
        print(f'  {k:40s} {v // 1024:5d} КБ')
    return sizes


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--render', required=True)
    ap.add_argument('--out', required=True)
    ap.add_argument('--fit', action='store_true')
    ap.add_argument('--compare', action='store_true')
    ap.add_argument('--sheet', action='store_true')
    ap.add_argument('--regions', action='store_true')
    ap.add_argument('--layers')
    ap.add_argument('--relief-gain', type=float, help='сила рельефа кромок (по умолчанию RELIEF_GAIN)')
    args = ap.parse_args()
    if args.relief_gain is not None:
        global RELIEF_GAIN
        RELIEF_GAIN = args.relief_gain
    out = pathlib.Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    r = Room(args.render)
    print(f'рендер {r.w}×{r.h} (×{r.k}), баланс белого {np.round(r.wb, 3)}, экспозиция {r.exposure:.3f}')
    info = None
    if args.fit:
        info = fit_default(r, pathlib.Path(args.render))
    elif (pathlib.Path(args.render) / 'fit.json').exists():
        info = json.loads((pathlib.Path(args.render) / 'fit.json').read_text())
    apply_fit_colors(info)
    if args.compare or args.regions:
        comp = r.compose_default()
        raw = r.compose_default(corr=False)
        rows, dpx = region_report(r, comp, raw, out / 'regions.json')
        if args.compare:
            compare_sheet(r, comp, dpx, out / 'compare.jpg')
    if args.sheet:
        variants_sheet(r, out / 'variants.jpg', with_fixtures=False)
        variants_sheet(r, out / 'variants_preview.jpg', with_fixtures=True)
    if args.layers:
        write_layers(r, args.layers)


if __name__ == '__main__':
    main()
