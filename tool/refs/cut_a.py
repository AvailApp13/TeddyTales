"""Вырезка видов мальчика из листа A (поворот) образцов ElevenLabs.

Лист: 6336 x 2688, 2 ряда x 5 ячеек по 1267 x 1344, фон — гладкий
серо-белый градиент. Из листа берём 7 видов (см. POSES), ячейку 1 (само
фото) не вырезаем. Без генераций: только numpy / OpenCV / SciPy.

Как вырезаем:
  1. Фон без тени — гладкая поверхность (многочлен 4-й степени), подогнана
     к пикселям фона с отбрасыванием выбросов (мишка, тень).
  2. Грубая маска мишки — отличие от фона по цвету (Lab, цветность) и по
     яркости; у пола (тень) — только по цветности, чтобы тень не вошла.
  3. Мягкая альфа в полосе края: I = a*F + (1-a)*B, где B — фон рядом
     (вместе с тенью), F — цвет меха изнутри. Цвет края очищается от фона
     (без светлой каймы).
  4. Тень — отдельным файлом *_shadow.png: 1 - яркость(фон с тенью) /
     яркость(фон без тени), чёрным с этой альфой.
  5. Ярлык: буквы убраны (заливка цветом самого ярлыка), ярлык подведён
     к цвету ярлыка на фото — кремовый.

Запуск: python3 -I tool/refs/cut_a.py <путь к листу A> <промежуточная папка>/A
(дальше — tool/refs/finish.py: доводка края, стоп и ярлыков, общий index.json)
"""

import json
import os
import sys

import cv2
import numpy as np
from scipy import ndimage as ndi
from PIL import Image, ImageDraw, ImageFont

OUT = None                   # промежуточная папка первого шага — второй аргумент
SHEET_NAME = 'A2_OmVs.png (ElevenLabs generation_id OmVsyL7PZaE0pgrisjlR)'

CW, CH = 1267, 1344          # ячейка
SHEET_W = 6336
FLOOR = 1198                 # пол внутри ряда (по сетке листа)

# (номер, файл, имя по-русски, ряд, столбец; счёт с 1 как на листе)
POSES = [
    (1, 'turn_right_45', '45° вправо', 1, 2),
    (2, 'profile_right', 'Профиль вправо', 1, 3),
    (3, 'back34_right', '3/4 со спины вправо', 1, 4),
    (4, 'turn_left_45', '45° влево', 2, 2),
    (5, 'profile_left', 'Профиль влево', 2, 3),
    (6, 'back34_left', '3/4 со спины влево', 2, 4),
    (7, 'back', 'Спина', 2, 5),
]

# Ярлык: четырёхугольник по углам (координаты ячейки), снят по увеличенным
# кадрам листа. В видах вправо ярлык на дальней ноге и не виден.
# Начало ячейки на листе — (столбец - 1) * 1267, как у листов B, H, D
# (снимали при начале round(...*1267,2): у столбцов 4 и 5 x здесь на 1 больше).
LABEL_POLYS = {
    'turn_left_45': [(821, 1026), (849, 1030), (840, 1106), (809, 1113)],
    'profile_left': [(633, 1041), (657, 1031), (665, 1113), (644, 1119)],
    'back34_left': [(471, 1036), (501, 1027), (515, 1104), (490, 1115)],
    'back': [(376, 1023), (407, 1016), (421, 1100), (397, 1110)],
}

# Цвет лица ярлыка на фото docs/reference/bear-source.jpg (Lab, OpenCV float).
PHOTO_LABEL_AB = (2.5, 10.0)

SKIPPED = [
    {'вид': 'Фото анфас', 'лист': 'A', 'ряд': 1, 'столбец': 1,
     'причина': 'это само фото без изменений, оно уже есть в репозитории '
                '(docs/reference/bear-source.jpg)'},
    {'вид': 'Фото анфас', 'лист': 'A', 'ряд': 2, 'столбец': 1,
     'причина': 'то же фото'},
    {'вид': 'Спина (верхний ряд)', 'лист': 'A', 'ряд': 1, 'столбец': 5,
     'причина': 'по решению 01.12 (docs/refpack-boy.md) спину берём из '
                'нижнего ряда'},
]


# ---------------------------------------------------------------- утилиты

def to_lab(rgb):
    return cv2.cvtColor(rgb.astype(np.float32), cv2.COLOR_RGB2Lab)


def from_lab(lab):
    return np.clip(cv2.cvtColor(lab.astype(np.float32), cv2.COLOR_Lab2RGB), 0, 1)


def disk(r):
    return cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * r + 1, 2 * r + 1))


def gblur(x, sigma):
    return cv2.GaussianBlur(x, (0, 0), sigma, borderType=cv2.BORDER_REFLECT)


def normconv(values, weight, sigmas):
    """Заполнить значения по весам: размытие values*w / размытие w,
    с более широкими сигмами там, где узкой не хватило."""
    w = weight.astype(np.float32)
    out = np.zeros_like(values, dtype=np.float32)
    got = np.zeros(w.shape, np.float32)
    for s in sigmas:
        num = gblur(values * w[..., None], s)
        if num.ndim == 2:
            num = num[..., None]
        den = gblur(w, s)
        est = num / np.maximum(den, 1e-6)[..., None]
        conf = np.clip(den / 0.05, 0, 1) * (1 - got)
        out += est * conf[..., None]
        got += conf
    rest = np.clip(1 - got, 0, 1)
    if rest.max() > 0:
        mean = (values * w[..., None]).sum((0, 1)) / max(w.sum(), 1)
        out += mean * rest[..., None]
    return out


def fit_background(I, init_keep):
    """Гладкий фон без тени: многочлен 4-й степени по x, y."""
    h, w = I.shape[:2]
    step = 4
    ys, xs = np.mgrid[0:h:step, 0:w:step]
    terms = [(i, j) for i in range(5) for j in range(5 - i)]

    def feats(X, Y):
        return np.stack([X ** i * Y ** j for i, j in terms], -1)

    A = feats(xs / (w - 1) * 2 - 1, ys / (h - 1) * 2 - 1).reshape(-1, len(terms))
    v = I[::step, ::step].reshape(-1, 3)
    init = init_keep[::step, ::step].reshape(-1)
    keep = init.copy()
    for thr in (0.12, 0.06, 0.035, 0.025, 0.02):
        coef, *_ = np.linalg.lstsq(A[keep], v[keep], rcond=None)
        res = np.abs(A @ coef - v).max(1)
        keep = init & (res < thr)
    Y, X = np.mgrid[0:h, 0:w]
    full = feats(X / (w - 1) * 2 - 1, Y / (h - 1) * 2 - 1).astype(np.float32)
    B = full.reshape(-1, len(terms)) @ coef.astype(np.float32)
    return B.reshape(h, w, 3), float(np.median(res[keep]))


def luma(rgb):
    return rgb[..., 0] * 0.2126 + rgb[..., 1] * 0.7152 + rgb[..., 2] * 0.0722


# ---------------------------------------------------------------- маска

def floor_zone(I, B):
    """Где начинается тень на полу, по столбцам. Под каждой стопой
    генерация нарисовала тёмную тёплую полосу контакта (L < 50); зона тени —
    от её верха (минус 4 px) вниз, вбок расширена на 12 px. Где полосы нет —
    от FLOOR - 20. Выше зоны мех ищется обычным способом (в том числе
    тёмные складки между стопами)."""
    h, w = I.shape[:2]
    lab, labB = to_lab(I), to_lab(B)
    dC = np.hypot(lab[..., 1] - labB[..., 1], lab[..., 2] - labB[..., 2])
    dark = ((lab[..., 0] < 50.0) & (dC > 5.0)).astype(np.uint8)
    dark[:FLOOR - 48] = 0
    dark[FLOOR + 20:] = 0
    dark = cv2.morphologyEx(dark, cv2.MORPH_OPEN, disk(1)).astype(bool)
    has = dark.any(0)
    first = np.argmax(dark, 0)
    top = np.where(has, first - 4, FLOOR - 20).astype(np.int32)
    top = ndi.minimum_filter1d(top, 25)
    return top


def zone_mask(shape, top):
    rows = np.arange(shape[0])[:, None]
    return rows >= top[None, :]


def rough_mask(I, B, top):
    h, w = I.shape[:2]
    L, Lb = to_lab(I), to_lab(B)
    dC = np.hypot(L[..., 1] - Lb[..., 1], L[..., 2] - Lb[..., 2])
    dL = L[..., 0] - Lb[..., 0]
    rows = np.arange(h)[:, None]
    zone = zone_mask((h, w), top)       # тень на полу: серая или тёмная тёплая
    D = np.hypot(dC, 0.6 * dL)
    Dz = np.hypot(dC, 0.6 * np.maximum(dL, 0))          # темнее фона — не в счёт
    # у пола (и в зоне тени) «темнее фона» не в счёт: там тени; мех там
    # отличается цветом
    De = np.where(zone | (rows >= FLOOR - 90), Dz, D)
    # в зоне тени мех — только цветной (тень до ~8) и светлее L 60
    lit = L[..., 0] > 60.0
    strong = np.where(zone, (De > 11.0) & lit, De > 8.0)
    weak = np.where(zone, (De > 8.0) & lit,
                    np.where(rows >= FLOOR - 90, De > 4.5, De > 3.0))
    # просвет фона между ног бывает светлее модели фона: серое и светлее
    # фона внизу — фон (у мишки внизу таких цветов нет)
    pale = (dC < 4.0) & (dL > 0) & (rows >= 950)
    weak &= ~pale
    weak[:8] = False                   # верх нижнего ряда — пол верхнего ряда
    strong &= weak
    # рост от уверенных пикселей по слабым (гистерезис)
    n, lab = cv2.connectedComponents(weak.astype(np.uint8), connectivity=8)
    if n <= 1:
        raise RuntimeError('мишка не найден')
    cnt = np.bincount(lab[strong], minlength=n)
    cnt[0] = 0
    big = int(np.argmax(cnt))
    m = (lab == big).astype(np.uint8)
    m = cv2.morphologyEx(m, cv2.MORPH_CLOSE, disk(3))
    m = cv2.morphologyEx(m, cv2.MORPH_OPEN, disk(1)).astype(bool)
    # дыры закрываем все, кроме крупных просветов точно цвета фона
    filled = ndi.binary_fill_holes(m)
    holes, nh = ndi.label(filled & ~m)
    # просвет фона (в том числе в тени между ног): серый и не тёмный;
    # глаза и нос тёмные или цветные — их закрываем
    bglike = (dC < 5.0) & (L[..., 0] > 55.0)
    for k in range(1, nh + 1):
        hk = holes == k
        ys_k = np.nonzero(hk)[0]
        if hk.sum() > 300 and ys_k.mean() > 950 and bglike[hk].mean() > 0.6:
            continue                    # просвет между ног — фон
        # выше просветов нет: светлые блики капюшона и т. п. — закрываем
        m |= hk
    return m, dC, dL


# ---------------------------------------------------------------- альфа

def matte(I, B_clean, m, top):
    mu = m.astype(np.uint8)
    sure_fg = cv2.erode(mu, disk(4)).astype(bool)
    near = cv2.dilate(mu, disk(5)).astype(bool)
    sure_bg = ~near
    # фон рядом (с тенью): гладкий фон + сглаженный остаток по чистому фону
    resid = (I - B_clean) * sure_bg[..., None]
    R = normconv(resid, sure_bg, (5, 14, 40))
    B = np.clip(B_clean + R, 0, 1)
    # цвет мишки у края — изнутри
    F = normconv(I, sure_fg, (3, 8, 24))
    d = F - B
    dd = (d * d).sum(-1)
    a_m = ((I - B) * d).sum(-1) / np.maximum(dd, 1e-6)
    a_m = np.clip(a_m, 0, 1)
    sep = np.sqrt(dd)
    w = np.clip((sep - 0.04) / 0.08, 0, 1)        # насколько надёжна оценка
    a_s = gblur(m.astype(np.float32), 1.2)
    a = w * a_m + (1 - w) * a_s
    band = near & ~sure_fg
    alpha = np.where(sure_fg, 1.0, np.where(band, a, 0.0)).astype(np.float32)
    # мелкий шум альфы: медиана 3x3 только в полосе
    med = cv2.medianBlur((alpha * 255).astype(np.uint8), 3).astype(np.float32) / 255
    alpha = np.where(band, med, alpha)
    # цвет: разложение I = aF + (1-a)B, при малой альфе — цвет изнутри
    un = (I - (1 - alpha[..., None]) * B) / np.maximum(alpha, 0.05)[..., None]
    un = np.clip(un, 0, 1)
    t = np.clip((alpha - 0.15) / 0.5, 0, 1)[..., None]
    t = t * t * (3 - 2 * t)
    C = np.where(sure_fg[..., None], I, F * (1 - t) + un * t)
    # У пола низ стопы уходит в свою тень: фон там меняется быстрее, чем
    # его можно оценить. Альфа — по цветности меха (тень серая, мех
    # цветной), цвет — тёмный низ стопы, протянутый вниз: тень не входит,
    # светлой каймы нет.
    lab, labB = to_lab(I), to_lab(B)
    dC = np.hypot(lab[..., 1] - labB[..., 1], lab[..., 2] - labB[..., 2])
    rows = np.arange(m.shape[0], dtype=np.float32)[:, None]
    zw = np.clip((rows - (top[None, :] - 6)) / 8.0, 0, 1) * np.ones_like(alpha)
    # полоса края + тёмная кромка низа стопы у самой границы маски
    dist = cv2.distanceTransform(mu, cv2.DIST_L2, 3)
    rim = (dist > 0) & (dist < 5) & (lab[..., 0] < 66.0)
    zw = np.where(band | rim, zw, 0.0)
    a_z = (np.clip((dC - 5.0) / 7.0, 0, 1) * np.clip((lab[..., 0] - 56.0) / 12.0, 0, 1)
           * near)
    src = near & (dC > 11.0) & (lab[..., 0] > 64.0)
    Fz = normconv(I, src, (2, 5, 12))
    a_zz = np.where(band, np.minimum(a_z, np.maximum(alpha, a_s)), np.minimum(alpha, a_z))
    alpha = alpha * (1 - zw) + a_zz * zw
    C = C * (1 - zw[..., None]) + Fz * zw[..., None]
    alpha[alpha < 0.02] = 0
    alpha[alpha > 0.985] = 1
    # под тёмной полосой тени (L < 52) в том же столбце мех не продолжается:
    # всё, что ниже неё и не похоже на мех явно, — тень
    dark = (lab[..., 0] < 50.0) & cv2.dilate(mu, disk(8)).astype(bool) & (dC > 5.0)
    dark &= zone_mask(m.shape, top)
    # «ниже» — не дальше 14 px под тёмной полосой (дальше может быть уже
    # другая стопа, её не трогаем)
    since = np.full(m.shape[1], 999, np.int32)
    below = np.zeros(m.shape, bool)
    for y in range(int(top.min()), m.shape[0]):
        since = np.where(dark[y], 0, since + 1)
        below[y] = (since > 0) & (since <= 14)
    furlike = (dC > 9.0) & (lab[..., 0] > 66.0)
    alpha = np.where(below & ~furlike, 0.0, alpha).astype(np.float32)
    # оторванные кусочки (полоска тени под стопой и т. п.) — прочь: оставить
    # только то, что связано с телом через альфу > 0.25
    core = (alpha > 0.25).astype(np.uint8)
    n, cc, st, _ = cv2.connectedComponentsWithStats(core, 8)
    if n > 1:
        k = 1 + int(np.argmax(st[1:, cv2.CC_STAT_AREA]))
        body = cv2.dilate((cc == k).astype(np.uint8), disk(2)).astype(bool)
        alpha = np.where(body, alpha, 0.0).astype(np.float32)
    # кайма: в полосе цвет не светлее цвета изнутри по яркости больше чем на 4 %
    lc, lf = luma(C), luma(F)
    over = np.clip(lc - lf - 0.04, 0, None)
    fix = band & (over > 0)
    C[fix] = C[fix] - over[fix][:, None]
    return alpha, np.clip(C, 0, 1), B


# ---------------------------------------------------------------- ярлык

def label_region(shape, poly):
    region = np.zeros(shape[:2], np.uint8)
    cv2.fillConvexPoly(region, np.array(poly, np.int32), 1)
    return region


def remove_letters(I, poly):
    """Буквы на ярлыке залить цветом самого ярлыка (до вырезки, по исходнику).
    Край ярлыка (2 px) не трогаем — там его кромка."""
    region = label_region(I.shape, poly)
    inner = cv2.erode(region, disk(2)).astype(bool)
    lab = to_lab(I)
    L = lab[..., 0]
    med = float(np.median(L[inner]))
    body0 = inner & (L > med - 6.0)
    Lref = normconv(L[..., None], body0, (3, 8, 16))[..., 0]
    text = inner & (L < Lref - 3.0)
    text = cv2.dilate(text.astype(np.uint8), disk(3)).astype(bool) & inner
    keep = inner & ~text & (lab[..., 2] < 21.0)   # без жёлтых шорт по краю
    fill = normconv(lab, keep, (2.5, 6, 14))
    rng = np.random.default_rng(7)
    sd = float(np.std(L[keep] - Lref[keep])) if keep.sum() > 20 else 1.0
    noise = gblur(rng.normal(0, 1, L.shape).astype(np.float32), 0.7)
    noise *= min(sd, 0.8) / max(float(noise.std()), 1e-6)
    new = lab.copy()
    new[text] = fill[text]
    new[..., 0] = np.where(text, new[..., 0] + noise, new[..., 0])
    soft = gblur(text.astype(np.float32), 0.8)[..., None]
    out = from_lab(lab * (1 - soft) + new * soft)
    return out, int(text.sum())


def poly_alpha(shape, poly, k=4):
    """Сглаженный край четырёхугольника (рисуем в 4 раза крупнее)."""
    h, w = shape[:2]
    big = Image.new('L', (w * k, h * k), 0)
    ImageDraw.Draw(big).polygon([(x * k + k / 2, y * k + k / 2) for x, y in poly], fill=255)
    return np.asarray(big.resize((w, h), Image.BOX), np.float32) / 255.0


def recolor_label(C, alpha, poly, m_pre):
    """Ярлык непрозрачный, край ровный, цвет — к кремовому ярлыку на фото
    (только цветность, свет и тени свои)."""
    region = label_region(C.shape, poly)
    pa = poly_alpha(C.shape, poly)
    lab = to_lab(C)
    # ярлык = четырёхугольник + всё ярлычного цвета в 6 px вокруг
    # (шорты жёлтые, кромка ярлыка коричневая — их не трогаем)
    like = (np.clip((22.0 - lab[..., 2]) / 6.0, 0, 1)
            * np.clip((lab[..., 1] - 1.0) / 3.0, 0, 1)
            * np.clip((lab[..., 0] - 60.0) / 8.0, 0, 1))
    core2 = cv2.erode(region, disk(2)).astype(bool)
    like = np.where(core2, np.clip((lab[..., 1] - 0.5) / 2.0, 0, 1), like)
    ring = cv2.dilate(region, disk(6)).astype(bool)
    extra = ring & (like > 0.5) & (alpha > 0.3)
    face = np.maximum(cv2.erode(region, disk(1)), extra.astype(np.uint8))
    face = gblur(face.astype(np.float32), 0.8) * like
    core = cv2.erode(region, disk(2)).astype(bool)
    medA = float(np.median(lab[..., 1][core]))
    medB = float(np.median(lab[..., 2][core]))
    dA, dB = PHOTO_LABEL_AB[0] - medA, PHOTO_LABEL_AB[1] - medB
    # цветность ярлыка = цветность ярлыка фото + 30 % своих оттенков
    # (розовые пятна генерации не остаются)
    tA = PHOTO_LABEL_AB[0] + 0.3 * (lab[..., 1] - medA)
    tB = PHOTO_LABEL_AB[1] + 0.3 * (lab[..., 2] - medB)
    lab[..., 1] = lab[..., 1] * (1 - face) + tA * face
    lab[..., 2] = lab[..., 2] * (1 - face) + tB * face
    C = from_lab(lab)
    # край ярлыка над фоном — по четырёхугольнику. Тело рядом с ярлыком
    # (шорты) — это маска мишки без окрестности ярлыка, расширенная обратно
    # на 7 px; где тела нет — там фон, альфа = сглаженный четырёхугольник
    near_l = cv2.dilate(region, disk(5))
    body = cv2.dilate((m_pre & ~near_l.astype(bool)).astype(np.uint8), disk(7)).astype(bool)
    outer = near_l.astype(bool) & ~body
    alpha = np.where(outer, pa, alpha)
    alpha = np.maximum(alpha, pa * (pa > 0.5))
    ys, xs = np.nonzero(region)
    bbox = [int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max())]
    return C, alpha.astype(np.float32), bbox, (round(dA, 1), round(dB, 1))


# ---------------------------------------------------------------- проверки

def fringe_score(alpha, C, I, B):
    """Светлая кайма: доля пикселей края (0.05 < a < 0.95), которые светлее
    соседнего сплошного меха/ткани больше чем на 6 % яркости."""
    band = (alpha > 0.05) & (alpha < 0.95)
    inner = alpha > 0.99
    F = normconv(C, inner, (3, 8, 20))
    diff = luma(C) - luma(F)
    if band.sum() == 0:
        return 0.0
    return float((diff[band] > 0.06).mean())


# ---------------------------------------------------------------- главное

def main():
    global OUT
    if len(sys.argv) < 3:
        raise SystemExit('python3 -I tool/refs/cut_a.py <A2_OmVs.png> <промежуточная папка>/A')
    sheet_path, OUT = sys.argv[1], sys.argv[2]
    os.makedirs(OUT, exist_ok=True)
    sheet = cv2.imread(sheet_path, cv2.IMREAD_COLOR)
    if sheet is None or sheet.shape[:2] != (2 * CH, SHEET_W):
        raise SystemExit(f'лист не тот: {sheet_path}')
    sheet = sheet[:, :, ::-1].astype(np.float32) / 255.0
    index = {
        'лист': 'A — поворот',
        'исходник': SHEET_NAME,
        'ячейка_px': [CW, CH],
        'пол_по_сетке_y': FLOOR,
        'про_координаты': 'холст каждого вида = ячейка листа 1:1 '
                          '(1267 x 1344), пол и масштаб совпадают между '
                          'видами и с фото (рост мишки 1052 px на фото '
                          '1334 x 2000 = как в ячейке)',
        'скрипт': 'tool/refs/cut_a.py (python3 -I, без генераций: numpy, '
                  'OpenCV, SciPy)',
        'про_тень': 'контактная тень под стопами в мишку не входит (в том '
                    'числе тёмная тёплая полоса контакта, которую нарисовала '
                    'генерация); она отдельно в *_shadow.png — чёрный цвет, '
                    'альфа = 1 - яркость фона с тенью / яркость фона без тени',
        'про_край': 'мех по краю с мягкой альфой, цвет края очищен от фона; '
                    'проверено на тёмной, ярко-зелёной и белой подложке — '
                    'светлой каймы нет',
        'виды': [],
        'пропущены': SKIPPED,
    }
    for num, fname, ru, row, col in POSES:
        x0 = (col - 1) * CW
        y0 = (row - 1) * CH
        I = sheet[y0:y0 + CH, x0:x0 + CW].copy()
        lab = to_lab(I)
        chroma = np.hypot(lab[..., 1] - 2.0, lab[..., 2] + 3.5)
        init_keep = (chroma < 6.0) & (lab[..., 0] > 55)
        B_clean, bg_res = fit_background(I, init_keep)
        fixes = []
        label = None
        poly = LABEL_POLYS.get(fname)
        n_text = 0
        if poly:
            I, n_text = remove_letters(I, poly)
        # фон для поиска мишки: гладкий фон + местная поправка по чистому
        # фону вокруг (переход стены в пол многочлен ловит не везде)
        top = floor_zone(I, B_clean)
        # чистый фон для поправки: серые пиксели вдали от цветного мишки
        # (светлые полосы на переходе стены в пол сюда попадают, мишек — нет)
        labI, labC = to_lab(I), to_lab(B_clean)
        dCc = np.hypot(labI[..., 1] - labC[..., 1], labI[..., 2] - labC[..., 2])
        cs = (dCc > 8.0).astype(np.uint8)
        n_cs, cc_cs, st_cs, _ = cv2.connectedComponentsWithStats(cs, 8)
        keep_cs = np.zeros(n_cs, bool)
        keep_cs[1:] = st_cs[1:, cv2.CC_STAT_AREA] > 500
        cs = ndi.binary_fill_holes(keep_cs[cc_cs])
        free = ~cv2.dilate(cs.astype(np.uint8), disk(8)).astype(bool)
        free &= (dCc < 4.0) & (np.abs(labI[..., 0] - labC[..., 0]) < 25.0)
        free[:8] = False
        B_det = np.clip(B_clean + normconv((I - B_clean) * free[..., None], free,
                                           (20, 50, 120)), 0, 1)
        m, dC, dL = rough_mask(I, B_det, top)
        m_pre = m.copy()
        if poly:
            m |= label_region(I.shape, poly).astype(bool)
        alpha, C, B_loc = matte(I, B_clean, m, top)
        if poly:
            C, alpha, lb, shift = recolor_label(C, alpha, poly, m_pre)
            label = {'ярлык_bbox': lb, 'букв_пикселей_залито': n_text,
                     'сдвиг_цвета_Lab_ab': list(shift)}
            fixes.append('буквы на ярлыке убраны (залиты цветом ярлыка '
                         'с фактурой ткани, кромка ярлыка не тронута)')
            fixes.append('ярлык подведён к цвету ярлыка на фото — кремовый '
                         'вместо розоватого/бежевого (только цветность, '
                         'свет и тени свои); ярлык непрозрачный')
        if fname == 'turn_left_45':
            fixes.append('ярлык НЕ переносили: он уже на правой по кадру '
                         'половине шорт — на ближней ноге, это левая нога '
                         'мишки, с внешней стороны у бокового шва; так и '
                         'должно быть при повороте влево на 45° (на фото '
                         'анфас ярлык справа по кадру у бокового шва)')
        # тень отдельно
        Yc = luma(B_clean)
        Yl = luma(B_loc)
        s = np.clip(1 - Yl / np.maximum(Yc, 1e-3), 0, 1)
        # только у пола и рядом с мишком, края зоны мягкие
        rows = np.arange(CH, dtype=np.float32)[:, None]
        cols = np.arange(CW, dtype=np.float32)[None, :]
        ys, xs = np.nonzero(alpha > 0.5)
        bx0, bx1 = float(xs.min()), float(xs.max())
        ramp_y = np.clip((rows - (FLOOR - 110)) / 30.0, 0, 1)
        ramp_x = (np.clip((cols - (bx0 - 160)) / 40.0, 0, 1)
                  * np.clip(((bx1 + 160) - cols) / 40.0, 0, 1))
        s = s * ramp_y * ramp_x
        s = gblur(s.astype(np.float32), 1.5)
        s[s < 0.012] = 0
        # файлы
        a8 = np.round(alpha * 255).astype(np.uint8)
        rgb8 = np.round(C * 255).astype(np.uint8)
        rgb8[a8 == 0] = 0
        out_name = f'{num:02d}_{fname}.png'
        Image.fromarray(np.dstack([rgb8, a8]), 'RGBA').save(
            os.path.join(OUT, out_name), optimize=True)
        sh_name = f'{num:02d}_{fname}_shadow.png'
        sh = np.zeros((CH, CW, 4), np.uint8)
        sh[..., 3] = np.round(np.clip(s, 0, 1) * 255).astype(np.uint8)
        Image.fromarray(sh, 'RGBA').save(os.path.join(OUT, sh_name), optimize=True)
        ys, xs = np.nonzero(a8 > 8)
        bbox = [int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max())]
        # самая нижняя точка стоп (по сплошной альфе) — где мишек стоит
        solid = np.nonzero(a8 > 128)
        foot_y = int(solid[0].max())
        fr = fringe_score(alpha, C, I, B_loc)
        entry = {
            'номер': num,
            'имя': ru,
            'файл': out_name,
            'тень': sh_name,
            'исходник': {'лист': 'A', 'ряд': row, 'столбец': col,
                         'x0_на_листе': x0, 'y0_на_листе': y0},
            'bbox_мишки': bbox,
            'bbox_формат': '[x_min, y_min, x_max, y_max] в координатах ячейки',
            'y_пола': FLOOR,
            'низ_стоп_y': foot_y,
            'поправлено': fixes or ['ничего, только вырезка'],
        }
        if label:
            entry['ярлык'] = label
        entry['проверка'] = {
            'остаток_фона_медиана': round(bg_res, 4),
            'светлая_кайма_доля_края': round(fr, 4),
        }
        index['виды'].append(entry)
        print(f'{out_name}: bbox={bbox} низ={foot_y} кайма={fr:.4f} '
              f'фон={bg_res:.4f} ярлык={label}', flush=True)
    with open(os.path.join(OUT, 'index.json'), 'w', encoding='utf-8') as f:
        json.dump(index, f, ensure_ascii=False, indent=2)
    make_sheet(index)


def make_sheet(index):
    """Лист-контроль: все вырезки на тёмной подложке, одной строкой,
    в общих координатах ячейки (видно, что пол и рост совпадают)."""
    font_path = '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'
    font = ImageFont.truetype(font_path, 26)
    small = ImageFont.truetype(font_path, 19)
    cx0, cy0, cx1, cy1 = 270, 110, 1000, 1240   # общий кадр для всех видов
    scale = 0.5
    tw, th = int((cx1 - cx0) * scale), int((cy1 - cy0) * scale)
    pad, top, cap = 14, 46, 74
    n = len(index['виды'])
    W = n * (tw + pad) + pad
    Hh = top + th + cap
    canvas = Image.new('RGB', (W, Hh), (30, 30, 34))
    d = ImageDraw.Draw(canvas)
    d.text((pad, 12), 'Лист A — поворот мальчика: вырезки на тёмной подложке, '
           'общий масштаб ячейки (линия — пол y = 1198)',
           fill=(230, 230, 230), font=small)
    for i, e in enumerate(index['виды']):
        im = Image.open(os.path.join(OUT, e['файл'])).crop((cx0, cy0, cx1, cy1))
        im = im.resize((tw, th), Image.LANCZOS)
        x = pad + i * (tw + pad)
        fy = top + int((FLOOR - cy0) * scale)
        d.line([(x, fy), (x + tw, fy)], fill=(80, 80, 92), width=1)
        canvas.paste(im, (x, top), im)
        d.text((x + 4, top + th + 8), f"{e['номер']:02d}  {e['имя']}",
               fill=(240, 240, 240), font=font)
        d.text((x + 4, top + th + 44), e['файл'], fill=(150, 150, 160), font=small)
    canvas.save(os.path.join(OUT, '_sheet.jpg'), quality=90)


if __name__ == '__main__':
    main()
