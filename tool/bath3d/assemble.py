"""Ванная в 3D: сборка слоёв приложения, чисел шторки, паспорта.

Заказчик 03.12: ванную собрать как 3D-игровую — отделка стен (плитка разных
цветов или белая стена без плитки), пол, коврик, шторка сменные, вид и
размеры прежние; паспорт размеров — чтобы будущие варианты (раковины, лампы,
полки, унитазы, ванны, шторки) вставали на то же место без новых замеров.

Что берётся (всё считается заранее, здесь только сборка, ~2 мин):
  --room     рендер коробки (tool/bath3d/scene.py) с подгонкой fit.npz/json
             (tool/bath3d/compose.py --fit);
  --cuts     вырезки предметов (tool/bath3d/cut_fixtures.py) и rects.json;
             перед сборкой они чистятся (tool/bath3d/repair.py);
  --shadow   тени предметов из Blender (tool/bath3d/fixtures.py): shadow.exr;
  --curtain  шторка (tool/bath3d/curtain.py): left/right/rod.exr, curtain.json.

Свет стен и пола (проверка 03.12: тени и откосы окна должны совпасть с
картинкой). Всё — множитель света в линейном цвете, он запекается в каждый
вариант стены и пола, поэтому слои самостоятельны:
  * задняя стена и пол — коробка 3D × M. M у предметов — отношение
    картинки к пустой коробке по умолчанию (контактные тени под ванной и
    тумбой, тень полок, затенённый угол у унитаза — как нарисованы), вдали
    от предметов — тень Blender (fixtures.py, Shadow Catcher). У самого
    предмета (CONTACT_PX) — «полоса касания»: швы сняты с обеих картинок,
    данные до края, на краю фон восстановлен из смеси (paint_light).
    Для новых предметов `--shadow-source 3d` берёт тень только из Blender;
  * боковые стены с проёмом окна и откосами — по картинке: левая стена на
    ней нарисована со своей точкой схода, 3D-откосы с ней не совпадали.
    Свет L = картинка / альбедо плитки по умолчанию (швы картинки — по
    светлым тонким линиям, top-hat), вариант = своё альбедо × L;
  * потолок неизменный — из картинки (у плафона блика коробки больше нет;
    под плафоном потолок дорисован, чтобы встал плафон меньше).
У вариантов, кроме нынешнего, оттенок света — наполовину (как в compose.py:
часть оттенка картинки — отсвет голубой плитки); у гладкой белой стены свет
сглажен — без следа плитки.

Слои (кадр 941 × 1672; приложение кладёт их снизу вверх,
lib/game/bath_layers.dart и lib/widgets/bath_room.dart):
  base.webp            вся комната по умолчанию без шторки;
  wall_<id>.webp       стена на выбор со своими тенями — RGBA: непрозрачна
                       над полом, на полу прозрачна (там остаётся пол фона
                       или выбранный пол);
  floor_<id>.webp      пол на выбор со своими тенями — RGBA, только пол;
  trim.webp            то, что стоит перед стенами и полом: потолок, вид в
                       окне, плафон, окно, зеркало, полки, ванна целиком —
                       кладётся, если выбрана стена или пол (одно или оба);
                       теней в нём нет;
  tub_front.webp       передняя часть ванны с пеной (над мишкой в ванне),
                       место — прежнее (пена колышется по тем же долям);
  curtain_right/left/rod.webp — шторка;
  sink.webp            раковина с тумбой и кончик плети цветка с окна (он
                       ближе шторки; в trim этого кончика нет);
  toilet.webp          унитаз с держателем бумаги;
  rug.webp             коврик.
Любое сочетание «стена × пол» складывается правильно: выбрана только
стена — пол остаётся от фона, только пол — стены от фона, оба — оба.

    python3 tool/bath3d/assemble.py --room <r2> --cuts <cuts> --shadow <sh>
        --curtain <cur> --out <папка проверок> [--assets] [--shadow-source paint|3d]

--assets — записать слои в assets/rooms/bath3d/, сгенерировать
lib/game/bath_layers.dart и assets_src/rooms/bath3d/measure.json.
"""

import argparse
import json
import math
import pathlib
import sys

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import compose  # noqa: E402
import repair  # noqa: E402
import scene as room  # noqa: E402

ROOT = HERE.parents[1]
W, H = room.W_PX, room.H_PX
ASSET_DIR = 'assets/rooms/bath3d'
EXPORT = 1.5                   # передние слои и шторка — в 1,5 раза крупнее кадра
LUM = np.array([0.2126, 0.7152, 0.0722], np.float32)

# Прежнее место переднего борта (BathScene.foam* — доли этой рамки).
TUB_FRONT_RECT = (200, 820, 780, 1166)
# Кончик плети цветка с окна, который висит перед шторкой: из вырезки окна
# он переносится в слой раковины (px кадра), в trim его нет.
VINE_TIP = (138, 556, 182, 612)

# Предметы: что в каком слое. Порядок — снизу вверх.
TRIM_FIXTURES = ['lamp', 'window', 'mirror', 'shelves', 'tub_back']
FRONT_FIXTURES = ['paper', 'toilet', 'sink', 'rug']

# Грани коробки, которые берутся по картинке (откосы — часть левой стены).
SIDE_FACES = ('left', 'reveal_head', 'reveal_far', 'right')
# Зона, где свет задней стены и пола — по картинке: столько px от предметов.
PAINT_ZONE_PX = 120
# Полоса касания у предметов (px кадра): до первого числа свет — по мелкому
# полю без швов, к второму плавно переходит в обычное (paint_light).
CONTACT_PX = (8, 16)
CONTACT_KERNEL = 5            # швы тоньше 5 px снимаются открытием/закрытием
CONTACT_ALPHA = 0.45          # фон из смеси восстанавливается, пока предмета в пикселе меньше
# Швы плитки на картинке: светлые линии тоньше 5 px; сила линии → доля шва.
SEAM_KERNEL = 5
SEAM_T0, SEAM_T1 = 3.0, 21.0

# Тень Blender (--shadow-source 3d и дальний фон в режиме paint): зоны
# подгонки силы (px кадра, с запасом; поверхность) — у каждой свой
# показатель степени, между зонами он меняется плавно.
SHADOW_ZONES = {
    'shelves': ((228, 248, 812, 640), 'walls'),
    'tub_wall': ((148, 780, 832, 1130), 'walls'),
    'tub_floor': ((148, 1100, 832, 1262), 'floor'),
    'sink_wall': ((0, 828, 272, 1300), 'walls'),
    'sink_floor': ((0, 1280, 300, 1460), 'floor'),
    'toilet_wall': ((672, 930, 941, 1250), 'walls'),
    'toilet_floor': ((660, 1200, 941, 1460), 'floor'),
    'window': ((30, 120, 200, 640), 'walls'),
    'mirror': ((0, 520, 110, 880), 'walls'),
    'rug': ((60, 1240, 880, 1672), 'floor'),
}
# Предел тени в зоне: у коврика силуэт толщиной 2 см у самой камеры давал
# тёмную кайму у низа кадра, на картинке её нет.
SHADOW_CAP = {'rug': 0.15}
# Шторка: свет комнаты у шторки сильнее, чем у задней стены (ближе к окну и
# плафону); белая ткань выгорела бы — экспозиция и мягкое плечо свои.
CURTAIN_GAIN = 1.60
CURTAIN_KNEE = 0.78


# --- картинки -----------------------------------------------------------------------

def srgb8_to_float(a):
    return np.asarray(a, dtype=np.float32) / 255.0


def to_lin(s):
    """sRGB 0…1 → линейный."""
    return compose.srgb_to_lin(np.asarray(s, np.float32) * 255).astype(np.float32)


def to_srgb(lin):
    """Линейный → sRGB 0…1 (без плеча: значения уже «как видны»)."""
    return compose.lin_to_srgb(np.clip(lin, 0, 1)).astype(np.float32)


def over(dst, src):
    """Наложение RGBA поверх RGBA (не предумноженные, sRGB 0…1) — как
    рисует Flutter."""
    sa = src[..., 3:4]
    da = dst[..., 3:4]
    oa = sa + da * (1 - sa)
    rgb = (src[..., :3] * sa + dst[..., :3] * da * (1 - sa)) / np.maximum(oa, 1e-6)
    return np.concatenate([rgb, oa], axis=-1)


def place(canvas_shape, img, rect_px):
    """RGBA картинка (0…1) на своём месте в пустом холсте кадра; уменьшение —
    по предумноженному цвету (без тёмной каймы)."""
    h, w = canvas_shape
    u0, v0, u1, v1 = rect_px
    tw, th = int(round(u1 - u0)), int(round(v1 - v0))
    prem = img.copy()
    prem[..., :3] *= prem[..., 3:4]
    small = cv2.resize(prem, (tw, th), interpolation=cv2.INTER_AREA)
    out = np.zeros((h, w, 4), np.float32)
    x0, y0 = int(round(u0)), int(round(v0))
    xs0, ys0 = max(0, -x0), max(0, -y0)
    x1, y1 = min(w, x0 + tw), min(h, y0 + th)
    out[y0 + ys0:y1, x0 + xs0:x1] = small[ys0:y1 - y0, xs0:x1 - x0]
    a = out[..., 3:4]
    out[..., :3] = out[..., :3] / np.maximum(a, 1e-6)
    return out


def place_sharp(canvas_shape, img, rect_px):
    """Как place, но цвет внутри предмета уменьшен Ланцошем (PIL, по
    предумноженному цвету): для предметов в слоях кадра (trim, фон) —
    резкость как у нынешней картинки (она — тот же исходник, уменьшенный
    Ланцошем; INTER_AREA на ~30 % мягче, проверка 03.12). Прозрачность и
    цвет у края — как в place (INTER_AREA): у Ланцоша звон, он дал бы
    ореол на другой стене."""
    soft = place(canvas_shape, img, rect_px)
    h, w = canvas_shape
    u0, v0, u1, v1 = rect_px
    tw, th = int(round(u1 - u0)), int(round(v1 - v0))
    prem = img.copy()
    prem[..., :3] *= prem[..., 3:4]
    small = np.stack([np.asarray(Image.fromarray(np.ascontiguousarray(prem[..., i]), 'F')
                                 .resize((tw, th), Image.LANCZOS), np.float32) for i in range(4)], axis=-1)
    sharp = np.zeros((h, w, 4), np.float32)
    x0, y0 = int(round(u0)), int(round(v0))
    xs0, ys0 = max(0, -x0), max(0, -y0)
    x1, y1 = min(w, x0 + tw), min(h, y0 + th)
    sharp[y0 + ys0:y1, x0 + xs0:x1] = small[ys0:y1 - y0, xs0:x1 - x0]
    rgb = np.clip(sharp[..., :3] / np.maximum(sharp[..., 3:4], 1e-3), 0, 1)
    t = np.clip((np.minimum(soft[..., 3], sharp[..., 3]) - 0.9) / 0.1, 0, 1)[..., None]
    out = soft.copy()
    out[..., :3] = soft[..., :3] * (1 - t) + rgb * t
    return out


def load_rgba(path):
    return srgb8_to_float(Image.open(path).convert('RGBA'))


def to_img(a, mode='RGBA'):
    a = np.clip(a, 0, 1)
    if mode == 'RGB':
        a = a[..., :3]
    return Image.fromarray((a * 255 + 0.5).astype(np.uint8), mode)


def crop_alpha(a, pad=2, thresh=1 / 255):
    ys, xs = np.nonzero(a[..., 3] > thresh)
    y0, y1 = max(ys.min() - pad, 0), min(ys.max() + pad + 1, a.shape[0])
    x0, x1 = max(xs.min() - pad, 0), min(xs.max() + pad + 1, a.shape[1])
    return a[y0:y1, x0:x1], (x0, y0, x1, y1)


def save_webp(img, path, lossless=False, quality=90):
    if lossless:
        img.save(path, lossless=True, quality=100, method=6)
    else:
        img.save(path, quality=quality, alpha_quality=100, method=6)
    return path.stat().st_size


def ellipse(r):
    return cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * r + 1, 2 * r + 1))


def dilate(m, r):
    return cv2.dilate(m.astype(np.uint8), ellipse(r)).astype(bool)


def erode(m, r):
    return cv2.erode(m.astype(np.uint8), ellipse(r)).astype(bool)


def paste(dst, img, rect, origin, clip=None, keep_out=False):
    """Вырезка (1,5 × кадра) на холст dst с началом origin (px кадра).
    clip — прямоугольник (px кадра): взять только его (или всё, кроме него,
    если keep_out). Края холста обрезаются (отрицательный сдвиг — тоже)."""
    x = int(round((rect[0] - origin[0]) * EXPORT))
    y = int(round((rect[1] - origin[1]) * EXPORT))
    src = img
    if clip is not None:
        src = img.copy()
        src[..., 3] *= clip_mask(img.shape, rect, clip, keep_out)
    hh, ww = src.shape[:2]
    X0, Y0 = max(x, 0), max(y, 0)
    X1, Y1 = min(x + ww, dst.shape[1]), min(y + hh, dst.shape[0])
    if X1 <= X0 or Y1 <= Y0:
        return
    dst[Y0:Y1, X0:X1] = over(dst[Y0:Y1, X0:X1], src[Y0 - y:Y1 - y, X0 - x:X1 - x])


def clip_mask(shape, rect, clip, keep_out=False):
    """1 внутри прямоугольника clip (px кадра) в слое с рамкой rect (резкий
    край: две части одного слоя складываются без шва)."""
    m = np.zeros(shape[:2], np.float32)
    cu0, cv0, cu1, cv1 = clip
    a0 = int(round((cu0 - rect[0]) * EXPORT))
    b0 = int(round((cv0 - rect[1]) * EXPORT))
    a1 = int(round((cu1 - rect[0]) * EXPORT))
    b1 = int(round((cv1 - rect[1]) * EXPORT))
    m[max(b0, 0):max(b1, 0), max(a0, 0):max(a1, 0)] = 1
    return 1 - m if keep_out else m


# --- вырезки ---------------------------------------------------------------------------

class Cuts:
    def __init__(self, d):
        self.dir = pathlib.Path(d)
        self.rects = json.loads((self.dir / 'rects.json').read_text())
        self._img = {}

    def img(self, name):
        if name not in self._img:
            self._img[name] = load_rgba(self.dir / self.rects[name]['file'])
        return self._img[name]

    def set(self, name, img):
        self._img[name] = img

    def rect(self, name):
        return tuple(self.rects[name]['rect_frame'])

    def frame(self, name):
        """Вырезка на месте в кадре 941 × 1672."""
        return place((H, W), self.img(name), self.rect(name))

    def frame_sharp(self, name):
        """То же, уменьшение Ланцошем (place_sharp) — для слоёв кадра."""
        return place_sharp((H, W), self.img(name), self.rect(name))


# --- остатки прежней стены в trim (проверка 03.12, раунд 3) ---------------------------
# В вырезках остались кусочки нарисованной голубой стены: клин между
# валиками полотенец, карман у листа на верхней полке, полоска у левого
# края стекла окна. trim кладут поверх любой стены, поэтому на розовой,
# белой и других стенах они оставались серо-голубыми пятнами.
# Признак: пиксель trim совпадает со стеной по умолчанию в этом же месте
# (до OLD_WALL_TOL из 255) — это стена, а не предмет. Ищем только в
# рамках OLD_WALL_BOXES (полки, окно), px кадра; картина с мишкой
# (голубая мордочка того же цвета, что плитка) и подоконник (светлый, как
# откос в слое стены) — OLD_WALL_KEEP, не трогаем.
OLD_WALL_BOXES = [(226, 248, 748, 566), (36, 176, 200, 614)]
OLD_WALL_KEEP = [(578, 258, 714, 388), (36, 470, 200, 532)]
OLD_WALL_TOL = 12             # из 255: «совпадает со стеной»
OLD_WALL_SOFT = 6             # из 255: мягкий переход к «предмет»
OLD_WALL_MIN = 6              # px: меньше — случайное совпадение внутри предмета

# Стекло зеркала (там же): в нём отражалась нынешняя голубая плитка со
# швами, и на любой другой стене зеркало оставалось голубым. Теперь стекло
# полупрозрачное: сквозь него видна стена выбранного варианта (она и есть
# «отражение» плитки), поверх — серый блик стекла силой GLASS_SHEEN.
# Блик подобран так, чтобы вид по умолчанию почти не изменился (в среднем
# на ~4 уровня из 255): H = серое((O − (1 − a)·стена) / a).
GLASS_SHEEN = 0.25
GLASS_BLUR = 0.6              # px кадра: швы прежнего отражения в блике — мягче


def _boxes(boxes):
    m = np.zeros((H, W), bool)
    for x0, y0, x1, y1 in boxes:
        m[y0:y1, x0:x1] = True
    return m


def clear_old_wall(trim, wall):
    """Куски прежней стены в trim — прозрачные (мягко, по близости цвета)."""
    d = np.abs(trim[..., :3] - wall[..., :3]).max(axis=-1) * 255
    zone = _boxes(OLD_WALL_BOXES) & ~_boxes(OLD_WALL_KEEP) & (wall[..., 3] > 0.95)
    core = zone & (d < OLD_WALL_TOL) & (trim[..., 3] > 0.05)
    n, lab, st, _ = cv2.connectedComponentsWithStats(core.astype(np.uint8), connectivity=8)
    keep = np.zeros_like(core)
    for k in range(1, n):
        if st[k, cv2.CC_STAT_AREA] >= OLD_WALL_MIN:
            keep |= lab == k
    near = dilate(keep, 1) & zone
    t = np.clip((OLD_WALL_TOL + OLD_WALL_SOFT - d) / OLD_WALL_SOFT, 0, 1) * near
    out = trim.copy()
    out[..., 3] = trim[..., 3] * (1 - t)
    return out, int((t > 0.5).sum())


def mirror_glass(trim, wall, cuts):
    """Стекло зеркала — блик GLASS_SHEEN поверх стены варианта (см. выше)."""
    m = np.asarray(Image.open(cuts.dir / 'mirror_glass_mask.png').convert('L'), np.float32) / 255
    u0, v0, u1, v1 = cuts.rect('mirror')
    tw, th = int(round(u1 - u0)), int(round(v1 - v0))
    M = np.zeros((H, W), np.float32)
    M[int(v0):int(v0) + th, int(u0):int(u0) + tw] = cv2.resize(m, (tw, th), interpolation=cv2.INTER_AREA)
    t = (M * (trim[..., 3] > 0.5))[..., None]
    a = GLASS_SHEEN
    O, Wd = trim[..., :3], wall[..., :3]
    L = ((O - (1 - a) * Wd) / a) @ np.array([0.299, 0.587, 0.114], np.float32)
    L = np.clip(cv2.GaussianBlur(L.astype(np.float32), (0, 0), GLASS_BLUR), 0, 1)
    Hs = np.repeat(L[..., None], 3, axis=2)
    alpha = trim[..., 3:4]
    prem = O * alpha * (1 - t) + Hs * a * t
    na = alpha * (1 - t) + a * t
    out = trim.copy()
    out[..., :3] = np.where(na > 1e-4, prem / np.maximum(na, 1e-4), O)
    out[..., 3:4] = na
    return out, int((t[..., 0] > 0.5).sum())


def bubble_mask(margin=4):
    m = np.zeros((H, W), np.uint8)
    for u, v, rr in compose.BUBBLES:
        cv2.circle(m, (u, v), rr + margin, 1, -1)
    return m.astype(bool)


# --- потолок ---------------------------------------------------------------------------

def painted_ceiling(r, cuts, orig8):
    """Потолок неизменный — из картинки (sRGB 0…1). Под плафоном и у края
    стен дорисован по окружению (Telea): блика коробки над плафоном нет, а
    плафон меньше встанет без следа прежнего."""
    cm = compose.down(r.mask['ceiling'], r.k)
    core = erode(cm > 0.99, 3)
    lamp = dilate(cuts.frame('lamp')[..., 3] > 0.02, 4)
    known = core & ~lamp
    zone = dilate(cm > 0.002, 4)
    hole = zone & ~known
    y1 = int(np.nonzero(zone.any(axis=1))[0].max()) + 1
    u8 = (np.clip(orig8[:y1], 0, 1) * 255 + 0.5).astype(np.uint8)
    out = cv2.inpaint(u8, hole[:y1].astype(np.uint8), 6, cv2.INPAINT_TELEA)
    res = orig8.copy()
    sub = res[:y1]
    sub[hole[:y1]] = out[hole[:y1]].astype(np.float32) / 255
    return res


# --- боковые стены по картинке -------------------------------------------------------------

def seam_map(orig8):
    """Доля шва плитки на картинке: светлые тонкие линии (top-hat яркости)."""
    ys = (orig8 @ LUM) * 255
    opened = cv2.morphologyEx(ys.astype(np.float32), cv2.MORPH_OPEN, ellipse(SEAM_KERNEL // 2))
    return np.clip((ys - opened - SEAM_T0) / (SEAM_T1 - SEAM_T0), 0, 1).astype(np.float32)


class SidePaint:
    """Боковые стены (левая с откосами окна, правая) по картинке: свет L и
    доля шва g; вариант = альбедо варианта (плитка/шов по g) × L."""

    def __init__(self, r, orig8, cover):
        self.r = r
        side = sum(compose.down(r.mask[f], r.k) for f in SIDE_FACES)
        self.side = np.clip(side, 0, 1).astype(np.float32)
        data = erode(self.side > 0.99, 1) & ~dilate(cover > 0.01, 1)
        self.data = data
        self.wd = np.clip(cv2.GaussianBlur(data.astype(np.float32), (0, 0), 1.2) * 1.5 - 0.25, 0, 1) * data
        g_p = seam_map(orig8)
        g_3d = compose.down(r.grout_cover(), r.k).astype(np.float32)
        # под предметами (окно, зеркало, держатель) швов нет: 3D-швы идут с
        # другим наклоном и белыми точками проступали сквозь мягкий край рамы
        g_3d *= ~dilate(cover > 0.01, 2)
        self.g = (self.wd * g_p + (1 - self.wd) * g_3d).astype(np.float32)
        d = compose.WALLS[compose.DEFAULT_WALL]
        tile = to_lin(np.array(compose.hexrgb(d['color'])) / 255)
        grout = to_lin(np.array(compose.hexrgb(d['grout'])) / 255)
        alb = tile * (1 - self.g[..., None]) + grout * self.g[..., None]
        raw = to_lin(orig8) / np.maximum(alb, 1e-4)
        fill = np.stack([compose.gauss_fill(np.clip(raw[..., i], 0.02, 4), data, (3, 10, 30, 90))
                         for i in range(3)], axis=-1)
        self.L = (self.wd[..., None] * raw + (1 - self.wd[..., None]) * fill).astype(np.float32)
        # гладкая стена: без швов и кромок плитки картинки
        Lp = np.stack([ndimage.median_filter(self.L[..., i], size=15) for i in range(3)], axis=-1)
        self.L_plain = cv2.GaussianBlur(Lp, (0, 0), 3.5).astype(np.float32)

    def lin(self, spec, strength):
        """Боковые стены варианта spec, линейный цвет «как виден» (кадр)."""
        if spec['kind'] == 'plain':
            alb = to_lin(np.array(compose.hexrgb(spec['color'])) / 255)[None, None, :]
            L = self.L_plain
        else:
            tile = to_lin(np.array(compose.hexrgb(spec['color'])) / 255)
            grout = to_lin(np.array(compose.hexrgb(spec['grout'])) / 255)
            alb = tile * (1 - self.g[..., None]) + grout * self.g[..., None]
            L = self.L
        return alb * chroma(L, strength)


def chroma(M, strength):
    """Оттенок множителя света: strength 1 — как есть, 0,5 — наполовину."""
    if strength >= 0.999:
        return M
    y = np.maximum(M @ LUM, 1e-5)[..., None]
    return y * (1 + strength * (M / y - 1))


# --- тени Blender ---------------------------------------------------------------------------

def load_exr(path):
    import bpy
    img = bpy.data.images.load(str(path), check_existing=False)
    w, h = img.size
    px = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    bpy.data.images.remove(img)
    return px.reshape(h, w, 4)[::-1].copy()


def shadow_3d(r, shadow_dir, cover, shell8, orig8, out):
    """Тень Blender: доля света (0…1, кадр) → множитель света M3d (0…1),
    сила подогнана под картинку по зонам (показатель степени). Сетка швов
    (рельеф плитки в проходе Shadow Catcher) снята медианой 9 px."""
    s = load_exr(pathlib.Path(shadow_dir) / 'shadow.exr')
    s = np.clip(s[..., :3].mean(axis=2), 0, 1.2).astype(np.float32)
    s = cv2.resize(s, (W, H), interpolation=cv2.INTER_LINEAR)
    s = ndimage.median_filter(s, size=9)
    s = cv2.GaussianBlur(s, (0, 0), 1.5)
    cls = {c: compose.down(r.mask[c], r.k) for c in ('walls', 'floor', 'ceiling')}
    fix = compose.fixture_mask(20)
    # общий спад снять: плавное поле по чистым местам каждой поверхности
    G = np.zeros((H, W), np.float32)
    wsum = np.zeros((H, W), np.float32)
    for c, m in cls.items():
        clean = (m > 0.99) & ~fix
        g = compose.gauss_fill(s, clean.astype(np.float32), (40, 120, 320))
        G += m * g
        wsum += m
    G = G / np.maximum(wsum, 1e-4)
    sn = np.clip(s / np.maximum(G, 1e-3), 0, 1)
    surf = np.clip(cls['walls'] + cls['floor'], 0, 1)
    vis = erode((cover < 0.02) & (surf > 0.99), 1)
    yo = cv2.GaussianBlur(orig8 @ LUM, (0, 0), 2.0)
    ys = cv2.GaussianBlur(shell8 @ LUM, (0, 0), 2.0)
    target = np.clip(yo / np.maximum(ys, 1e-3), 0.2, 1.3)
    gmap_num = np.zeros((H, W), np.float32)
    gmap_den = np.zeros((H, W), np.float32)
    report = {}
    for name, ((u0, v0, u1, v1), surf_name) in SHADOW_ZONES.items():
        zone = np.zeros((H, W), bool)
        zone[v0:v1, u0:u1] = True
        zone &= cls[surf_name] > 0.5
        m = zone & vis & (sn < 0.985) & (sn > 0.05)
        if m.sum() < 200:
            g = 1.0
        else:
            ls, lt = np.log(sn[m]), np.log(np.minimum(target[m], 1.0))
            g = float(np.clip((ls * lt).sum() / (ls * ls).sum(), 0.1, 5.0))
        report[name] = {'g': round(g, 3), 'px': int(m.sum())}
        wz = cv2.GaussianBlur(zone.astype(np.float32), (0, 0), 25)
        gmap_num += wz * g
        gmap_den += wz
    gmap = np.where(gmap_den > 1e-3, gmap_num / np.maximum(gmap_den, 1e-6), 1.0)
    w = np.clip(gmap_den / 0.5, 0, 1)
    gmap = gmap * w + 1.0 * (1 - w)
    sa = 1 - sn ** gmap
    for name, cap in SHADOW_CAP.items():
        (u0, v0, u1, v1), surf_name = SHADOW_ZONES[name]
        zone = np.zeros((H, W), np.float32)
        zone[v0:v1, u0:u1] = 1
        zone = cv2.GaussianBlur(zone * (cls[surf_name] > 0.5), (0, 0), 6)
        sa = np.minimum(sa, cap + (1 - zone) * (1 - cap))
    sa = np.where(sa < 0.012, 0, sa)
    sa = np.clip(sa, 0, 0.85).astype(np.float32)
    report['общий спад (среднее s на чистых местах)'] = round(float(s[(surf > 0.99) & ~fix].mean()), 3)
    Image.fromarray((np.clip(sa * 3, 0, 1) * 255).astype(np.uint8)).save(out / 'shadow3d_x3.png')
    return 1 - sa, report


# --- свет у предметов по картинке ------------------------------------------------------------

def paint_light(r, orig8, disp_lin, cover, fx=None):
    """Множитель света задней стены и пола у предметов: картинка / пустая
    коробка по умолчанию (оба — линейные «как видны»), по видимым местам,
    без швов (они у картинки и коробки сдвинуты на 1–2 px) и нарисованных
    пузырей; под предметами — дотянут с краёв. Возвращает M (кадр, RGB),
    зону z (0…1) и отчёт."""
    back = compose.down(r.mask['back'], r.k)
    floor = compose.down(r.mask['floor'], r.k)
    near_w = dilate(compose.down(r.grout_cover(), r.k) > 0.01, 2)
    fs = compose.FLOORS[compose.DEFAULT_FLOOR]
    gf, _, _ = r.floor_geometry(tuple(fs.get('size', compose.FLOOR_TILE)),
                                tuple(fs.get('phase', compose.FLOOR_PHASE)),
                                fs.get('grout_w', 0.005), fs.get('edge', 0.004), compose.FLOOR_EDGE_LIGHT)
    near_f = dilate(compose.down(gf, r.k) > 0.01, 2)
    vis = ~dilate(cover > 0.01, 2)
    bub = bubble_mask(5)
    data_b = erode(back > 0.99, 2) & vis & ~near_w & ~bub
    data_f = erode(floor > 0.99, 2) & vis & ~near_f
    ratio = np.clip(to_lin(orig8) / np.maximum(disp_lin, 1e-4), 0.02, 3.0)
    Mb = np.stack([compose.gauss_fill(ratio[..., i], data_b, (5, 14, 40, 120)) for i in range(3)], axis=-1)
    Mf = np.stack([compose.gauss_fill(ratio[..., i], data_f, (3, 8, 24, 72)) for i in range(3)], axis=-1)
    wsum = np.maximum(back + floor, 1e-4)[..., None]
    M = np.where((back + floor)[..., None] > 1e-3, (Mb * back[..., None] + Mf * floor[..., None]) / wsum, 1.0)
    # Полоса касания (проверка 03.12, вторая): у самого предмета на картинке
    # узкая тёмная тень — под доской полки 6–8 px, складка у ножек ванны,
    # щель ножка–унитаз. Выше её съедали запас 2 px от предмета и швов и
    # размытие от 3–5 px. Здесь швы сняты с обеих картинок (светлые тонкие
    # линии — открытие, у коробки ещё тёмные кромки — закрытие; тени у
    # предметов открытие не светлит), данные — до 1 px от предмета, мелкий
    # масштаб 1 px; поле берётся в полосе CONTACT_PX от предметов. На краю
    # предмета и в просветах между листьями фон картинки восстановлен из
    # смеси: картинка = α·предмет + (1 − α)·фон (α и цвет предмета — из
    # вырезок, fx), до α < CONTACT_ALPHA, с весом (1 − α / CONTACT_ALPHA):
    # иначе узкие тёмные просветы оставались без данных и давали точки.
    el = ellipse(CONTACT_KERNEL // 2)

    def morph(a, op):
        return np.stack([cv2.morphologyEx(a[..., i].astype(np.float32), op, el) for i in range(3)], axis=-1)

    if fx is None:
        fx = np.dstack([np.zeros((H, W, 3), np.float32), cover])
    a = np.minimum(fx[..., 3:4], CONTACT_ALPHA)
    bg = np.clip((orig8 - fx[..., :3] * a) / (1 - a), 0, 1)
    bg = np.where(fx[..., 3:4] < CONTACT_ALPHA, bg, orig8)
    disp_c = morph(morph(disp_lin, cv2.MORPH_CLOSE), cv2.MORPH_OPEN)
    ratio_c = np.clip(morph(to_lin(bg), cv2.MORPH_OPEN) / np.maximum(disp_c, 1e-4), 0.02, 3.0)
    w_c = np.clip(1 - cover / CONTACT_ALPHA, 0, 1)
    data_cb = (erode(back > 0.99, 1) & ~bub) * w_c
    data_cf = erode(floor > 0.99, 1) * w_c
    Mcb = np.stack([compose.gauss_fill(ratio_c[..., i], data_cb, (1.0, 2.5, 6, 16)) for i in range(3)], axis=-1)
    Mcf = np.stack([compose.gauss_fill(ratio_c[..., i], data_cf, (1.0, 2.5, 6, 16)) for i in range(3)], axis=-1)
    Mc = np.where((back + floor)[..., None] > 1e-3, (Mcb * back[..., None] + Mcf * floor[..., None]) / wsum, 1.0)
    dist = ndimage.distance_transform_edt(~(cover > 0.02))
    wc = np.clip((CONTACT_PX[1] - dist) / (CONTACT_PX[1] - CONTACT_PX[0]), 0, 1)[..., None].astype(np.float32)
    M = Mc * wc + M * (1 - wc)
    M = np.clip(M, 0.03, 1.5).astype(np.float32)
    zone = dilate(cover > 0.02, PAINT_ZONE_PX)
    z = cv2.GaussianBlur(zone.astype(np.float32), (0, 0), 20)
    rep = {'px данных: задняя стена': int(data_b.sum()), 'px данных: пол': int(data_f.sum()),
           'px данных полосы касания': int(((data_cb + data_cf) > 0).sum()),
           'зона, доля кадра': round(float(z.mean()), 3)}
    return M, z.astype(np.float32), rep


# --- шторка -------------------------------------------------------------------------------

def curtain_layer(r, path, scale):
    """EXR половинки/штанги (весь кадр в масштабе scale, предумноженный
    свет) → RGBA sRGB в масштабе EXPORT, обрезка по содержимому и рамка в px
    кадра."""
    e = load_exr(path)
    a = np.clip(e[..., 3], 0, 1)
    rgb = e[..., :3] / np.maximum(a, 1e-4)[..., None]
    lin = rgb * r.wb * r.exposure * CURTAIN_GAIN
    col = compose.lin_to_srgb(compose.soft_knee(lin, CURTAIN_KNEE)).astype(np.float32)
    rgba = np.dstack([np.clip(col, 0, 1), a]).astype(np.float32)
    if abs(scale - EXPORT) > 1e-6:
        prem = rgba.copy()
        prem[..., :3] *= prem[..., 3:4]
        prem = cv2.resize(prem, (int(round(W * EXPORT)), int(round(H * EXPORT))), interpolation=cv2.INTER_AREA)
        prem[..., :3] /= np.maximum(prem[..., 3:4], 1e-6)
        rgba = prem
    img, (x0, y0, x1, y1) = crop_alpha(rgba, pad=1, thresh=2 / 255)
    rect = (x0 / EXPORT, y0 / EXPORT, x1 / EXPORT, y1 / EXPORT)
    return img, rect


def curtain_spec(info, rects, ring_w_px):
    """Числа BathCurtainSpec (доли кадра) из геометрии шторки."""
    def frac(rect):
        u0, v0, u1, v1 = rect
        return [u0 / W, v0 / H, (u1 - u0) / W, (v1 - v0) / H]

    spec = {'rod': frac(rects['rod']), 'left': frac(rects['left']), 'right': frac(rects['right'])}
    for side in ('left', 'right'):
        u0, _, u1, _ = rects[side]
        spec[side + 'Rings'] = [(u - u0) / (u1 - u0) for u in info[side]['rings_u']]
    spec['ringWidth'] = ring_w_px / W
    spec['stopLeft'] = info['stop_u'][0] / W
    spec['stopRight'] = info['stop_u'][1] / W
    return spec


# Расчёт колец и сетки — как в lib/widgets/bath_curtain.dart (для предпросмотра).
BUNCH_GAP = 1.12


def _smin(a, b, k):
    m = min(a, b)
    return m - k * math.log(math.exp((m - a) / k) + math.exp((m - b) / k))


def rings_at(spec, p, left):
    rings = spec['leftRings'] if left else spec['rightRings']
    l, _, w_, _ = spec['left'] if left else spec['right']
    n = len(rings)
    w = spec['ringWidth'] * W * BUNCH_GAP
    closed = [(l + u * w_) * W for u in rings]
    if left:
        stop = spec['stopLeft'] * W + spec['ringWidth'] * W / 2
        opn = [stop + i * w for i in range(n)]
        lead = closed[-1] + (opn[-1] - closed[-1]) * p
        return [max(opn[i], _smin(closed[i], lead - (n - 1 - i) * w, 2.5)) for i in range(n - 1)] + [lead]
    stop = spec['stopRight'] * W - spec['ringWidth'] * W / 2
    opn = [stop - (n - 1 - i) * w for i in range(n)]
    lead = closed[0] + (opn[0] - closed[0]) * p
    return [lead] + [min(opn[i], -_smin(-closed[i], -(lead + i * w), 2.5)) for i in range(1, n)]


def x_at(u, rect, rings_u, rings_x, half_u):
    w = rect[2] * W
    n = len(rings_u)
    us, xs = [], []
    for i in range(n):
        us += [rings_u[i] - half_u, rings_u[i] + half_u]
        xs += [rings_x[i] - half_u * w, rings_x[i] + half_u * w]
    if u <= us[0]:
        k = np.clip((xs[2] - xs[1]) / ((us[2] - us[1]) * w), 0.05, 1.0)
        return xs[0] - (us[0] - u) * w * k
    if u >= us[-1]:
        k = np.clip((xs[-2] - xs[-3]) / ((us[-2] - us[-3]) * w), 0.05, 1.0)
        return xs[-1] + (u - us[-1]) * w * k
    for j in range(len(us) - 1):
        if u <= us[j + 1]:
            t = (u - us[j]) / max(us[j + 1] - us[j], 1e-9)
            return xs[j] + (xs[j + 1] - xs[j]) * t
    return xs[-1]


def panel_at(img, spec, p, left):
    """Половинка при открытии p — как рисует приложение (без отставания низа
    и докачивания): столбцы картинки переносятся по местам колец, ткань
    между кольцами сжимается, складка темнее в ложбине."""
    rect = spec['left'] if left else spec['right']
    ru = spec['leftRings'] if left else spec['rightRings']
    half = spec['ringWidth'] / rect[2] / 2
    rx = rings_at(spec, p, left)
    h, w = img.shape[:2]
    us = np.linspace(0, 1, w)
    xs = np.array([x_at(u, rect, ru, rx, half) for u in us])
    comp = np.clip(np.gradient(xs) / (rect[2] * W / w), 0.05, 1.0)
    phase = np.zeros(w)
    for i in range(len(ru) - 1):
        lo, hi = ru[i] + half, ru[i + 1] - half
        m = (us >= lo) & (us <= hi)
        phase[m] = (us[m] - lo) / max(hi - lo, 1e-9)
    fold = 1 - comp
    valley = 0.5 - 0.5 * np.cos(2 * np.pi * phase)
    shade = np.clip(1 - fold * (0.07 + 0.20 * valley), 0.55, 1.0)
    # в кадр (px кадра × EXPORT): для каждого столбца кадра — столбец картинки
    x0, x1 = xs.min(), xs.max()
    cols = np.arange(int(math.floor(x0 * EXPORT)), int(math.ceil(x1 * EXPORT)))
    src = np.interp(cols / EXPORT, xs, np.arange(w))
    out = np.zeros((h, len(cols), 4), np.float32)
    si = np.clip(np.round(src).astype(int), 0, w - 1)
    out[:] = img[:, si]
    out[..., :3] *= np.interp(src, np.arange(w), shade)[None, :, None]
    return out, (cols[0] / EXPORT, rect[1] * H, (cols[-1] + 1) / EXPORT, (rect[1] + rect[3]) * H)


# --- сборка ---------------------------------------------------------------------------------

def label(img, text, size=24):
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


def sheet(images, path, scale=0.5, gap=10):
    ims = [i.convert('RGB') for i in images]
    w = int(ims[0].width * scale)
    h = int(ims[0].height * scale)
    out = Image.new('RGB', (len(ims) * (w + gap) - gap, h), 'white')
    for k, im in enumerate(ims):
        out.paste(im.resize((w, h), Image.LANCZOS), (k * (w + gap), 0))
    out.save(path, quality=88)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--room', required=True)
    ap.add_argument('--cuts', required=True)
    ap.add_argument('--shadow', required=True)
    ap.add_argument('--curtain', required=True)
    ap.add_argument('--curtain-scale', type=float, default=1.5)
    ap.add_argument('--shadow-source', choices=('paint', '3d'), default='paint',
                    help='paint — свет у предметов по картинке (вид по умолчанию); 3d — только тень Blender '
                         '(для новых предметов)')
    ap.add_argument('--out', required=True)
    ap.add_argument('--assets', action='store_true')
    args = ap.parse_args()
    out = pathlib.Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    lay = out / 'layers'
    lay.mkdir(exist_ok=True)

    r = compose.Room(args.room)
    fitj = pathlib.Path(args.room) / 'fit.json'
    compose.apply_fit_colors(json.loads(fitj.read_text()) if fitj.exists() else None)
    cuts = Cuts(args.cuts)
    orig8 = srgb8_to_float(Image.open(compose.ORIGINAL).convert('RGB'))

    print('чистка вырезок…')
    rrep = repair.repair_all(cuts)
    print(json.dumps(rrep, ensure_ascii=False))
    fx = np.zeros((H, W, 4), np.float32)          # все предметы поверх пустого (для света у края)
    for n in cuts.rects:
        fx = over(fx, cuts.frame(n))
    cover = fx[..., 3].copy()

    # --- коробка: маски ----------------------------------------------------------------
    print('стены и полы…')
    wall_cov = compose.down(r.mask['walls'], r.k)
    side_cov = sum(compose.down(r.mask[f], r.k) for f in SIDE_FACES)
    side_w = np.where(wall_cov > 0.002, np.clip(side_cov / np.maximum(wall_cov, 1e-4), 0, 1), 0)[..., None]
    back = compose.down(r.mask['back'], r.k)
    fa = compose.down(r.mask['floor'], r.k)
    above = np.clip(compose.down(r.mask['ceiling'] + r.mask['view'], r.k), 0, 1)
    falpha = np.clip(fa / np.maximum(1 - above, 1e-3), 0, 1)
    falpha[fa < 0.002] = 0
    walpha = np.clip(1 - fa, 0, 1)
    walpha[fa > 0.998] = 0
    nearw = dilate(wall_cov > 0.002, 4)

    def wall3d(spec):
        """Стена из коробки, линейный цвет «как виден» (после плеча)."""
        return to_lin(compose.to8(r.frame(r.wall_lin(spec))) / 255.0)

    def floor3d(spec):
        prem = r.frame(r.floor_lin(spec) * r.mask['floor'][..., None])
        return to_lin(compose.to8(prem / np.maximum(fa, 1e-4)[..., None]) / 255.0)

    dw, df = compose.DEFAULT_WALL, compose.DEFAULT_FLOOR
    side = SidePaint(r, orig8, cover)
    W0, F0 = wall3d(compose.WALLS[dw]), floor3d(compose.FLOORS[df])
    S0 = side.lin(compose.WALLS[dw], 1.0)
    walls0 = W0 * (1 - side_w) + S0 * side_w

    # --- потолок и вид в окне ------------------------------------------------------------
    ceil8 = painted_ceiling(r, cuts, orig8)
    mc = compose.down(r.mask['ceiling'], r.k)[..., None]
    mv = compose.down(r.mask['view'], r.k)[..., None]
    view_lin = to_lin(compose.to8(r.frame(r.view_lin() * r.mask['view'][..., None]) / np.maximum(mv, 1e-4))
                      / 255.0)
    cov = np.clip(mc + mv, 0, 1)
    shell_trim = np.dstack([to_srgb((to_lin(ceil8) * mc + view_lin * mv) / np.maximum(mc + mv, 1e-4)),
                            cov[..., 0]]).astype(np.float32)
    opaque = lambda rgb: np.dstack([rgb, np.ones(rgb.shape[:2], np.float32)])  # noqa: E731

    # --- свет у предметов ------------------------------------------------------------------
    print('свет у предметов…')
    disp0 = np.where((back > 0.5)[..., None], W0, np.where((fa > 0.5)[..., None], F0, 1.0)).astype(np.float32)
    M_paint, zone, prep = paint_light(r, orig8, disp0, cover, fx)
    shell0 = over(over(opaque(to_srgb(walls0)), np.dstack([to_srgb(F0), falpha])), shell_trim)
    sh3 = pathlib.Path(args.shadow) / 'shadow.exr'
    if sh3.exists():
        m3d, srep = shadow_3d(r, args.shadow, cover, shell0[..., :3], orig8, out)
    else:
        m3d, srep = np.ones((H, W), np.float32), {'нет': str(sh3)}
    M3 = np.repeat(m3d[..., None], 3, axis=2)
    if args.shadow_source == 'paint':
        M = M3 * (1 - zone[..., None]) + M_paint * zone[..., None]
    else:
        M = M3
    M = M.astype(np.float32)
    M_smooth = np.stack([cv2.GaussianBlur(M[..., i], (0, 0), 8) for i in range(3)], axis=-1)
    print(json.dumps(prep, ensure_ascii=False))

    def wall_rgba(wid):
        spec = compose.WALLS[wid]
        st = spec.get('chroma', compose.CHROMA_VARIANTS)
        Mv = chroma(M_smooth if spec['kind'] == 'plain' else M, st)
        lin = (W0 if wid == dw else wall3d(spec)) * Mv * (1 - side_w) + side.lin(spec, st) * side_w
        if wid != dw:
            lin = compose.soft_knee(lin, 0.85)        # светлые варианты не выгорают пятном
        rgb = to_srgb(lin)
        rgb[~nearw] = np.median(rgb[wall_cov > 0.99], axis=0)
        return np.dstack([rgb, walpha]).astype(np.float32)

    def floor_rgba(fid):
        spec = compose.FLOORS[fid]
        Mv = chroma(M, spec.get('chroma', compose.CHROMA_VARIANTS))
        lin = (F0 if fid == df else floor3d(spec)) * Mv
        if fid != df:
            lin = compose.soft_knee(lin, 0.85)
        return np.dstack([to_srgb(lin), falpha]).astype(np.float32)

    walls = {wid: wall_rgba(wid) for wid in compose.WALLS}
    floors = {fid: floor_rgba(fid) for fid in compose.FLOORS}

    # --- отделка и передние слои ------------------------------------------------------------
    print('предметы…')
    trim = shell_trim.copy()
    for n in TRIM_FIXTURES:
        if n == 'window':
            img = cuts.img('window').copy()
            img[..., 3] *= clip_mask(img.shape, cuts.rect('window'), VINE_TIP, keep_out=True)
            trim = over(trim, place_sharp((H, W), img, cuts.rect('window')))
        else:
            trim = over(trim, cuts.frame_sharp(n))
    trim, k_old = clear_old_wall(trim, walls[dw])
    trim, k_glass = mirror_glass(trim, walls[dw], cuts)
    print('остатки прежней стены в trim, px:', k_old, '| стекло зеркала, px:', k_glass)
    fronts = {}
    # раковина + кончик плети цветка (EXPORT)
    s_rect, w_rect = cuts.rect('sink'), cuts.rect('window')
    u0, v0 = min(s_rect[0], VINE_TIP[0]), min(s_rect[1], VINE_TIP[1])
    u1, v1 = max(s_rect[2], VINE_TIP[2]), max(s_rect[3], VINE_TIP[3])
    big = np.zeros((int(round((v1 - v0) * EXPORT)), int(round((u1 - u0) * EXPORT)), 4), np.float32)
    paste(big, cuts.img('window'), w_rect, (u0, v0), clip=VINE_TIP)
    paste(big, cuts.img('sink'), s_rect, (u0, v0))
    vine_px = int((big[:int((s_rect[1] - v0) * EXPORT), :, 3] > 10 / 255).sum())
    print('кончик плети в слое раковины, px:', vine_px)
    fronts['sink'] = (big, (u0, v0, u1, v1))
    t_img, t_rect = cuts.img('toilet'), cuts.rect('toilet')
    tb = np.zeros_like(t_img)
    paste(tb, cuts.img('paper'), cuts.rect('paper'), t_rect[:2])
    paste(tb, t_img, t_rect, t_rect[:2])
    fronts['toilet'] = (tb, t_rect)
    fronts['rug'] = (cuts.img('rug'), cuts.rect('rug'))
    tf_img, tf_rect = cuts.img('tub_front'), cuts.rect('tub_front')
    x = int(round((TUB_FRONT_RECT[0] - tf_rect[0]) * EXPORT))
    y = int(round((TUB_FRONT_RECT[1] - tf_rect[1]) * EXPORT))
    tw = int(round((TUB_FRONT_RECT[2] - TUB_FRONT_RECT[0]) * EXPORT))
    th = int(round((TUB_FRONT_RECT[3] - TUB_FRONT_RECT[1]) * EXPORT))
    fronts['tub_front'] = (tf_img[y:y + th, x:x + tw], TUB_FRONT_RECT)

    def front_frame(name):
        img, rect = fronts[name]
        return place_sharp((H, W), img, rect)

    base = over(over(opaque(walls[dw][..., :3]), floors[df]), trim)
    for n in ('toilet', 'sink', 'rug'):
        base = over(base, front_frame(n))

    # --- шторка ---------------------------------------------------------------------------------
    print('шторка…')
    cinfo = json.loads((pathlib.Path(args.curtain) / 'curtain.json').read_text())
    curtain = {}
    for part in ('left', 'right', 'rod'):
        curtain[part] = curtain_layer(r, pathlib.Path(args.curtain) / f'{part}.exr', args.curtain_scale)
    rects = {k: v[1] for k, v in curtain.items()}
    cspec = curtain_spec(cinfo, rects, cinfo['ring_width_px'])
    print(json.dumps(cspec, indent=1))

    def curtain_frame(p=0.0):
        """Шторка при открытии p, кадр (RGBA)."""
        acc = np.zeros((H, W, 4), np.float32)
        for side_ in ('right', 'left'):
            img, rect = curtain[side_]
            if p == 0:
                acc = over(acc, place((H, W), img, rect))
            else:
                im2, rect2 = panel_at(img, cspec, p, side_ == 'left')
                acc = over(acc, place((H, W), im2, rect2))
        img, rect = curtain['rod']
        return over(acc, place((H, W), img, rect))

    # --- слои --------------------------------------------------------------------------------------
    print('слои…')
    files = {}
    base_img = to_img(base, 'RGB')
    files['base.webp'] = save_webp(base_img, lay / 'base.webp', quality=92)   # 90 съедал ~7 % мелких деталей
    layer_rects = {}
    for wid, rgba in walls.items():
        img, (x0, y0, x1, y1) = crop_alpha(rgba, pad=0, thresh=0.5 / 255)
        files[f'{wid}.webp'] = save_webp(to_img(img), lay / f'{wid}.webp', quality=88)
        layer_rects[wid] = (x0, y0, x1, y1)
    for fid, rgba in floors.items():
        img, (x0, y0, x1, y1) = crop_alpha(rgba, pad=0, thresh=0.5 / 255)
        files[f'{fid}.webp'] = save_webp(to_img(img), lay / f'{fid}.webp', quality=88)
        layer_rects[fid] = (x0, y0, x1, y1)
    timg, (x0, y0, x1, y1) = crop_alpha(trim, pad=0)
    files['trim.webp'] = save_webp(to_img(timg), lay / 'trim.webp', quality=92)
    layer_rects['trim'] = (x0, y0, x1, y1)
    for n in ('tub_front', 'sink', 'toilet', 'rug'):
        img, rect = fronts[n]
        files[f'{n}.webp'] = save_webp(to_img(img), lay / f'{n}.webp', quality=92)
        layer_rects[n] = rect
    for part in ('left', 'right', 'rod'):
        img, rect = curtain[part]
        files[f'curtain_{part}.webp'] = save_webp(to_img(img), lay / f'curtain_{part}.webp', quality=92)
        layer_rects['curtain_' + part] = rect
    total = sum(files.values())
    for k, v in files.items():
        print(f'  {k:28s} {v // 1024:5d} КБ')
    print(f'  всего {len(files)} файлов, {total // 1024} КБ')

    # --- проверки: всё — из записанных файлов WebP, как кладёт приложение ------------------------
    print('проверки…')
    app = AppStack(lay, layer_rects, cspec)
    checks = run_checks(app, orig8, r, out, cover)
    result = {'files': files, 'rects': {k: [round(float(x), 2) for x in v] for k, v in layer_rects.items()},
              'curtain_spec': cspec, 'shadow_fit': srep, 'paint_light': prep, 'repair': rrep,
              'shadow_source': args.shadow_source, 'vine_tip_px': vine_px, 'checks': checks,
              'curtain': cinfo}
    (out / 'assemble.json').write_text(json.dumps(result, indent=1, ensure_ascii=False))
    if args.assets:
        import write_out
        write_out.write_all(lay, result, args)


# --- стопка как в приложении (из файлов) --------------------------------------------------------

class AppStack:
    """Слои из записанных WebP на своих местах (как BoxFit.fill в
    BathRoom.layer) и порядок lib/widgets/bath_room.dart: фон → выбранные
    стена, пол → trim (если выбрано хоть что-то) → мишка → борт → шторка →
    раковина, унитаз, коврик."""

    def __init__(self, lay, rects, cspec):
        self.lay, self.rects, self.cspec = pathlib.Path(lay), rects, cspec
        self._c = {}

    def frame(self, name):
        if name not in self._c:
            img = load_rgba(self.lay / f'{name}.webp')
            if name == 'base':
                self._c[name] = np.dstack([img[..., :3], np.ones((H, W), np.float32)])
            else:
                self._c[name] = place((H, W), img, self.rects[name])
        return self._c[name]

    def curtain(self, p):
        acc = np.zeros((H, W, 4), np.float32)
        for side_ in ('right', 'left'):
            name = 'curtain_' + side_
            if p == 0:
                acc = over(acc, self.frame(name))
            else:
                img = load_rgba(self.lay / f'{name}.webp')
                im2, rect2 = panel_at(img, self.cspec, p, side_ == 'left')
                acc = over(acc, place((H, W), im2, rect2))
        return over(acc, self.frame('curtain_rod'))

    def surfaces(self, wall=None, floor=None):
        img = self.frame('base').copy()
        if wall:
            img = over(img, self.frame(wall))
        if floor:
            img = over(img, self.frame(floor))
        if wall or floor:
            img = over(img, self.frame('trim'))
        return img

    def stack(self, wall=None, floor=None, p=None, bear=False):
        img = self.surfaces(wall, floor)
        if bear:
            b = np.zeros((H, W, 4), np.float32)
            b[590:1102, 231:743] = (1.0, 0.0, 1.0, 0.85)
            img = over(img, b)
        img = over(img, self.frame('tub_front'))
        if p is not None:
            img = over(img, self.curtain(p))
        for n in ('sink', 'toilet', 'rug'):
            img = over(img, self.frame(n))
        return img


def region_mean(img, box):
    u0, v0, u1, v1 = box
    return [round(float(x) * 255, 1) for x in img[v0:v1, u0:u1, :3].reshape(-1, 3).mean(axis=0)]


# Места, которые проверка 03.12 сравнивала с картинкой (px кадра).
CHECK_REGIONS = {
    'под ванной (300–650 × 1162–1205)': (300, 1162, 650, 1205),
    'пол между ванной и ковриком (300–650 × 1215–1270)': (300, 1215, 650, 1270),
    'под тумбой (40–140 × 1360–1385)': (40, 1360, 140, 1385),
    'угол у унитаза (780–900 × 980–1110)': (780, 980, 900, 1110),
    'потолок над плафоном (330–640 × 0–40)': (330, 0, 640, 40),
    'откосы окна (100–200 × 130–460)': (100, 130, 200, 460),
    'правая ножка (636–652 × 1160–1200)': (636, 1160, 652, 1200),
}


def run_checks(app, orig8, r, out, cover):
    """Сверки и листы проверок: стопка из файлов против картинки, каждый
    вариант по одному и вместе, белая стена без следа плитки."""
    rep = {}
    base = app.frame('base')
    stack_def = app.stack()                                 # без шторки, как фон купания
    d = np.abs(stack_def[..., :3] - orig8).mean(axis=2) * 255
    bub = bubble_mask(6)
    rep['картинка ↔ стопка по умолчанию: средняя, медиана, без пузырей'] = [
        round(float(d.mean()), 2), round(float(np.median(d)), 2), round(float(d[~bub].mean()), 2)]
    rep['места'] = {k: {'картинка': region_mean(orig8, b),
                        'сборка': region_mean(stack_def, b),
                        'средняя |разница|': round(float(np.abs(stack_def[b[1]:b[3], b[0]:b[2], :3]
                                                            - orig8[b[1]:b[3], b[0]:b[2]]).mean() * 255), 1)}
                    for k, b in CHECK_REGIONS.items()}
    # каждый вариант по одному: стена по умолчанию / пол по умолчанию / оба — против стопки с фоном
    dw, df = compose.DEFAULT_WALL, compose.DEFAULT_FLOOR
    ref = app.stack()
    one = {}
    for name, kw in (('только стена по умолчанию', {'wall': dw}), ('только пол по умолчанию', {'floor': df}),
                     ('стена и пол по умолчанию', {'wall': dw, 'floor': df})):
        img = app.stack(**kw)
        dd = np.abs(img[..., :3] - ref[..., :3]).mean(axis=2) * 255
        one[name] = {'средняя': round(float(dd.mean()), 2), '99 %': round(float(np.percentile(dd, 99)), 1),
                     '99,9 %': round(float(np.percentile(dd, 99.9)), 1),
                     'пол (v > 1200)': round(float(dd[1200:].mean()), 2),
                     'стены (v < 1100)': round(float(dd[:1100].mean()), 2)}
    rep['слои по одному против фона (вся стопка без шторки)'] = one
    # белая стена без плитки: в trim нет ничего на открытых стенах, рябь
    # (мелкое: яркость минус размытие 6 px) стопки — как у самого слоя стены
    walls_m = compose.down(r.mask['walls'], r.k) > 0.99
    open_w = walls_m & ~dilate(cover > 0.004, 3)
    open_w[:150] = False
    trim_a = app.frame('trim')[..., 3]

    def ripple(a):
        y = a[..., :3] @ LUM * 255
        return float((y - cv2.GaussianBlur(y.astype(np.float32), (0, 0), 6))[open_w].std())

    plain_st = app.stack(wall='wall_plain_white')
    plain_ly = app.frame('wall_plain_white')
    rep['белая стена без плитки'] = {
        'trim на открытых стенах: макс. прозрачность (из 255)': round(float(trim_a[open_w].max() * 255), 2),
        'стопка минус слой стены на открытых стенах: макс., уровни': round(
            float(np.abs(plain_st[..., :3] - plain_ly[..., :3]).mean(axis=2)[open_w].max() * 255), 2),
        'рябь слоя: гладкая белая': round(ripple(plain_ly), 2),
        'рябь слоя: белая плитка (для сравнения)': round(ripple(app.frame('wall_tile_white')), 2)}
    print(json.dumps(rep, ensure_ascii=False, indent=1))

    # --- листы -----------------------------------------------------------------------------
    orig_img = Image.fromarray((orig8 * 255 + 0.5).astype(np.uint8))
    I = lambda a: to_img(a, 'RGB')  # noqa: E731
    sheet([label(orig_img, 'нынешняя картинка'), label(I(base), '3D: base (без шторки)'),
           label(I(stack_def), 'стопка из файлов по умолчанию, без шторки')], out / 'base_compare.jpg')
    closed = I(app.stack(p=0.0))
    closed.save(out / 'curtain_closed.jpg', quality=90)
    half = I(app.stack(p=0.5))
    half.save(out / 'curtain_halfopen.jpg', quality=90)
    sheet([label(closed, 'шторка закрыта'), label(half, 'открыта наполовину'), label(I(app.stack(p=1.0)), 'открыта')],
          out / 'curtain_states.jpg')
    sheet([label(closed, 'стопка: base → борт → шторка → раковина, унитаз, коврик'),
           label(I(app.stack(bear=True, p=0.0)), 'пурпурный — мишка в ванне'),
           label(I(app.stack(bear=True, p=1.0)), 'мишка в ванне, шторка открыта')], out / 'stack_preview.jpg')
    sheet([label(I(app.stack(wall='wall_plain_white')), 'белая стена без плитки'),
           label(I(app.stack(wall='wall_tile_mint')), 'мятная плитка (пол — фона)'),
           label(I(app.stack(floor='floor_tile_checker')), 'шахматный пол (стена — фона)'),
           label(I(app.stack(wall='wall_tile_white', floor='floor_tile_white', p=0.0)), 'белая плитка, белый пол')],
          out / 'variants_preview.jpg')
    sheet([label(I(app.stack(wall=w)), w) for w in compose.WALLS], out / 'walls_all.jpg', scale=0.3)
    sheet([label(I(app.stack(floor=f)), f) for f in compose.FLOORS], out / 'floors_all.jpg', scale=0.3)
    # крупные планы мест проверки: картинка | сборка | белая стена
    crops = [('под ванной', (240, 1120, 720, 1290)), ('под тумбой', (0, 1250, 260, 1420)),
             ('угол у унитаза', (700, 930, 941, 1180)), ('плафон', (330, 0, 640, 150)),
             ('окно', (20, 100, 230, 640)), ('ножка справа', (610, 1140, 720, 1225))]
    plain_img = I(app.stack(wall='wall_plain_white', floor='floor_tile_white'))
    rose_img = I(app.stack(wall='wall_tile_rose', floor='floor_tile_grey'))
    base_img = I(stack_def)
    rows = []
    for name, (u0, v0, u1, v1) in crops:
        zh = 260
        zw = int(zh * (u1 - u0) / (v1 - v0))
        row = Image.new('RGB', (4 * zw + 30, zh + 30), 'white')
        for k, (im, t) in enumerate(((orig_img, 'картинка'), (base_img, 'сборка'), (plain_img, 'белая стена'),
                                     (rose_img, 'розовая, серый пол'))):
            row.paste(label(im.crop((u0, v0, u1, v1)).resize((zw, zh), Image.LANCZOS), f'{name}: {t}', 14),
                      (k * (zw + 10), 0))
        rows.append(row)
    wmax = max(rw.width for rw in rows)
    sh = Image.new('RGB', (wmax, sum(rw.height for rw in rows)), 'white')
    yy = 0
    for rw in rows:
        sh.paste(rw, (0, yy))
        yy += rw.height
    sh.save(out / 'crops_check.jpg', quality=88)
    # слои по одному на пурпурном
    mag = np.dstack([np.ones((H, W)), np.zeros((H, W)), np.ones((H, W)), np.ones((H, W))]).astype(np.float32)
    sheet([label(I(over(mag, app.frame(n))), n) for n in ('trim', 'tub_front', 'sink', 'toilet', 'rug')],
          out / 'layers_magenta.jpg', scale=0.35)
    return rep


if __name__ == '__main__':
    main()
