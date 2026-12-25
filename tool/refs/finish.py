"""Доводка вырезок образцов мальчика (листы A, B, H, D) — второй шаг.

Первый шаг — tool/refs/cut_a.py, cut_b.py, cut_h.py, cut_d.py: каждый
вырезает позы своего листа в промежуточную папку (<stage>/<лист>/).
Этот скрипт берёт эти вырезки и исходные листы и:

  1. Низ мишки у пола (стопы, попа, коленки, лапки на полу) собирает
     заново по цветности: мех и ткань цветные, пол и тень на нём серые.
     Тень на полу тёплая от отсвета, но её цветность не больше k ×
     темноты (k меряется по тени каждой позы, 0,25–0,45); мех (и бледный
     бок стопы, и затенённый низ) цветнее своей темноты; тёмная линия
     касания — темнее, чем цветная, — тень. У малыша (лист D) под
     животиком и коленками тень тёплая и тёмная — там бережнее: за основу
     вырезка первого шага, добавляется только светлый мех рядом с ней.
     Край — гладкая линия с мягким краем ~1 px: без выемок, ступенек и
     отдельных полосок под стопами.
  2. Край выше пола: снимает примесь фона. Цвет полупрозрачного края —
     цвет меха/ткани изнутри (на тёмной и цветной подложке нет серой и
     белёсой каймы), альфа там, где мишек хорошо отличим от фона, —
     проекция на «мех — фон» (не больше прежней), где почти не отличим
     (голубая кофта на свету) — не дальше 2 px от прежнего края.
  3. Ярлык (листы A, D): форма — по самому ярлыку на листе (скруглённые
     углы, без резких прямоугольников); цвет — кремовый, как лицо ярлыка
     на фото (Lab a/b 5/11), тёмный край ярлыка — коричневая кромка, как
     на фото (Lab a/b 11/22); свет и тени — свои.
  4. Мелкие сквозные дыры внутри силуэта (складка капюшона у ушка)
     закрыты цветом листа; отдельные крошки вне мишка убраны.
  5. Голова листа H (*_head.png) — та же линия воротника, что в первом
     шаге, поверх доведённого целого мишка.
  6. Общий index.json по-русски для каждого листа, лист-контроль
     _sheet.jpg и общий лист _all.jpg.

Без генераций: numpy, OpenCV, Pillow. Листы — сгенерированные файлы,
поэтому Python с -I:

    python3 -I tool/refs/finish.py <stage> <выход> A=<A2_OmVs.png> \\
        B=<B2_D4Ac.png> H=<H1_d3Un.png> D=<D4_hcCV.png> [только=A,B]
"""

import json
import os
import sys

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

CW, CH = 1267, 1344
FLOOR = 1198
FONT = '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'

# Цвет ярлыка на фото docs/reference/bear-source.jpg (ячейка 1 листа — то же
# фото): лицо L≈87, a≈5, b≈10–14; коричневая кромка L≈40, a≈12, b≈22.
LABEL_FACE_AB = (5.0, 11.0)
LABEL_RIM_AB = (11.0, 22.0)

SHEETS = {
    'A': {'title': 'A — поворот', 'gen': 'OmVsyL7PZaE0pgrisjlR', 'pick': '№2 (заказчик 01.12)',
          'script': 'tool/refs/cut_a.py'},
    'B': {'title': 'B — лапки спереди', 'gen': 'D4AckWYipyPVtvSVUwz9', 'pick': '№2 (заказчик 01.12)',
          'script': 'tool/refs/cut_b.py'},
    'H': {'title': 'H — голова', 'gen': 'd3UnkWxK4m6UY8zBrxwE', 'pick': '№1',
          'script': 'tool/refs/cut_h.py'},
    'D': {'title': 'D — малыш: сидит, лежит, ползёт', 'gen': 'hcCVBsHlX0fRizj3Fl60', 'pick': '№4',
          'script': 'tool/refs/cut_d.py'},
}

# Описания поз листа A (в промежуточном index.json их нет). «Вправо» —
# мордочка к правому краю кадра.
A_POSE = {
    1: 'мордочка повёрнута на 45° вправо по кадру; ярлык на дальней (левой) ноге не виден',
    2: 'профиль, смотрит вправо по кадру; видна правая сторона мишки, ярлык не виден',
    3: 'спиной к нам, повёрнут на 3/4 вправо по кадру; ярлык не виден',
    4: 'мордочка повёрнута на 45° влево по кадру; ярлык на ближней (левой) ноге — на правой '
       'по кадру половине шорт, у бокового шва',
    5: 'профиль, смотрит влево по кадру; видна левая сторона, ярлык на ближней (левой) ноге',
    6: 'спиной к нам, повёрнут на 3/4 влево по кадру; ярлык на левой ноге — слева по кадру',
    7: 'спиной к нам; ярлык на левой ноге мишки — слева по кадру',
}
A_LABEL = {
    1: 'не виден: на дальней (левой) ноге — верно',
    2: 'не виден: на дальней (левой) ноге — верно',
    3: 'не виден — верно',
    4: 'на ближней (левой) ноге, на правой по кадру половине шорт — сторона верная, не переносили',
    5: 'на ближней (левой) ноге — верно',
    6: 'слева по кадру (левая нога мишки) — верно',
    7: 'слева по кадру (левая нога мишки) — верно',
}

# Ярлык с ребра, как на фото (тот же вид): кромка сгиба со стороны шорт
LABEL_FOLD = {('D', 1): 'left'}

# Описание ярлыка вместо описания первого шага (замечание проверки)
LABEL_TEXT = {
    ('D', 4): 'на верхней (левой) ноге мишки, посередине бока шорт — место как на фото; торчит '
              'вверх, виден с ребра; букв нет; тёмная чёрточка у основания — кромка сгиба (на '
              'фото с ребра она тоже видна), не буквы — не трогали',
}

# Отдельные правки, о которых были замечания проверки (для index.json)
SPECIAL = {
    ('H', 7): ['закрыт просвет ~9×11 px в складке между капюшоном и ушком (x≈830, y≈495) — '
               'в вырезке и в голове'],
    ('D', 1): ['выемка на наружной стороне правой по кадру стопы (x≈880–905, y≈1125–1190) '
               'закрыта: стопа целиком',
               'ярлык с ребра, как на фото: по левому краю (со стороны шорт) — тонкая '
               'коричневая кромка сгиба по всей длине (на листе там были её обрывки)'],
    ('D', 3): ['под правым по кадру углом шорт убран кусок пола (светлый отсвет, b≈9 против '
               '17–25 у шорт, x≈750–775, y≈1135–1153): край шорт идёт по листу наискось, без зубца'],
    ('D', 7): ['дальняя лапка целиком: низ (x≈365–470, до y≈1110 — над тёмной линией касания) '
               'был срезан первым шагом на 5–18 px и выщерблен слева — восстановлен по листу, '
               'низ скруглён, как на листе',
               'розовая кромка старого цвета по низу ярлыка перекрашена'],
    ('D', 8): ['дальняя лапка целиком: низ (x≈360–465, до y≈1109) был срезан первым шагом на '
               '5–18 px — восстановлен по листу, низ скруглён',
               'под шортами у колена убран кусок светлой лиловой полосы пола (x≈830–870, '
               'y≈1121–1136), который первый шаг принял за мишка'],
}

# Низ у пола, который собирается заново (п. 1): верх зоны = нижняя точка
# мишки минус столько px. None — не трогать (лёжа: бок на полу по всей
# длине, по цветности не отделить голубую кофту на свету от пола; там
# замечаний по низу не было).
ZONE_H = {'A': 105, 'B': 105, 'H': 105}
ZONE_H_D = {1: 110, 2: 110, 3: 110, 4: None, 5: 115, 6: 115, 7: 115, 8: 115}
# У малыша низ собирается бережно (см. rebuild_floor, gentle)
GENTLE = {'D'}
# Сигма сглаживания края у пола: у малыша край первого шага рваный (зубцы и
# выемки 5–10 px по шортам и коленкам) — сглаживается сильнее
SMOOTH = {'D': 4.0}
# Явные куски пола (тёплый отсвет шорт), которые первый шаг принял за мишка, —
# многоугольники в координатах ячейки (проверено по листу: цветность там
# как у пола, b ≈ 9 против 17–25 у шорт)
FLOOR_CUT = {
    # под правым по кадру углом шорт: граница цветности шорт/пола идёт
    # наискось (745, 1159) → (772, 1128), первый шаг взял пол до y≈1152
    ('D', 3): [[(746, 1160), (751, 1150), (757, 1144), (763, 1140), (769, 1134), (773, 1130),
                (776, 1131), (776, 1172), (746, 1172)]],
    # под шортами у колена: светлая лиловая полоса пола (L≈70, b≈5–8; у шорт
    # b≈25), первый шаг взял из неё кусок (x≈830–870, y≈1121–1136)
    ('D', 8): [[(815, 1120), (830, 1122), (850, 1122), (870, 1124), (886, 1128), (900, 1133),
                (908, 1135), (908, 1156), (815, 1156)]],
}
# Мех в тени у пола, который первый шаг срезал: низ дальней лапки у малыша,
# ползущего влево (на листе мех — b ≈ 7–10 — идёт до тёмной линии касания
# y≈1112, вырезка кончалась на y≈1090 у правого края лапки). Нижняя граница —
# над линией касания, она остаётся тенью
FLOOR_ADD = {
    ('D', 7): [[(360, 1081), (362, 1091), (366, 1100), (372, 1106), (380, 1109), (400, 1110),
                (420, 1109),
                (440, 1108), (450, 1106), (457, 1103), (463, 1097), (469, 1090), (469, 1078),
                (360, 1078)]],
    ('D', 8): [[(362, 1090), (367, 1103), (374, 1108), (400, 1109), (430, 1108), (449, 1106),
                (455, 1101), (460, 1096), (465, 1089), (465, 1078), (362, 1078)]],
}


# ---------------------------------------------------------------- утилиты

def disk(r):
    return cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * r + 1, 2 * r + 1))


def dilate(m, r):
    return cv2.dilate(m.astype(np.uint8), disk(r)) > 0


def erode(m, r):
    return cv2.erode(m.astype(np.uint8), disk(r)) > 0


def gblur(x, s):
    """Размытие по Гауссу; широкое — на уменьшенной картинке (быстро)."""
    x = x.astype(np.float32)
    if s < 6:
        return cv2.GaussianBlur(x, (0, 0), s, borderType=cv2.BORDER_REFLECT)
    f = int(s // 3)
    h, w = x.shape[:2]
    small = cv2.resize(x, (max(w // f, 1), max(h // f, 1)), interpolation=cv2.INTER_AREA)
    small = cv2.GaussianBlur(small, (0, 0), s / f, borderType=cv2.BORDER_REFLECT)
    return cv2.resize(small, (w, h), interpolation=cv2.INTER_LINEAR)


def normconv(values, weight, sigmas):
    """Продолжить значения из пикселей с весом: размытие v*w / размытие w,
    сначала узко, где не хватило — шире."""
    v = values.astype(np.float32)
    squeeze = v.ndim == 2
    if squeeze:
        v = v[..., None]
    w = weight.astype(np.float32)
    out = np.zeros_like(v)
    got = np.zeros(w.shape, np.float32)
    for s in sigmas:
        num = gblur(v * w[..., None], s)
        if num.ndim == 2:
            num = num[..., None]
        den = gblur(w, s)
        est = num / np.maximum(den, 1e-6)[..., None]
        conf = np.clip(den / 0.05, 0, 1) * (1 - got)
        out += est * conf[..., None]
        got += conf
    rest = np.clip(1 - got, 0, 1)
    if rest.max() > 0:
        mean = (v * w[..., None]).sum((0, 1)) / max(float(w.sum()), 1.0)
        out += mean * rest[..., None]
    return out[..., 0] if squeeze else out


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def to_lab(rgb):
    return cv2.cvtColor(np.clip(rgb, 0, 1).astype(np.float32), cv2.COLOR_RGB2Lab)


def from_lab(lab):
    return np.clip(cv2.cvtColor(lab.astype(np.float32), cv2.COLOR_Lab2RGB), 0, 1)


def largest(mask, conn=8):
    n, lab, st, _ = cv2.connectedComponentsWithStats(mask.astype(np.uint8), connectivity=conn)
    if n <= 1:
        return mask.astype(bool)
    k = 1 + int(np.argmax(st[1:, cv2.CC_STAT_AREA]))
    return lab == k


def signed_dist(mask):
    m = mask.astype(np.uint8)
    din = cv2.distanceTransform(m, cv2.DIST_L2, 5)
    dout = cv2.distanceTransform(1 - m, cv2.DIST_L2, 5)
    return din - dout


def holes_of(mask):
    """Дыры маски: фон, не связанный с краем картинки."""
    inv = (~mask).astype(np.uint8)
    n, lab = cv2.connectedComponents(inv, connectivity=4)
    border = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]])).tolist())
    out = []
    for j in range(1, n):
        if j not in border:
            out.append(lab == j)
    return out


def luma(rgb):
    return rgb[..., 0] * 0.2126 + rgb[..., 1] * 0.7152 + rgb[..., 2] * 0.0722


# ---------------------------------------------------------------- доводка

def background(I, a1):
    """Фон рядом с мишком (вместе с тенью). Берётся только серый фон: там,
    где мишка нет (≥3 px от вырезки первого шага) и цветность как у фона
    вдали, — срезанный первым шагом бледный мех в фон не попадает.
    Возвращает фон, маску «вне мишка» и цветность фона (Lab a, b)."""
    out = (a1 <= 0.004).astype(np.uint8)
    dist = cv2.distanceTransform(out, cv2.DIST_L2, 5)
    lab = to_lab(gblur(I, 1.0))
    farbg = dist > 110
    ref = normconv(lab[..., 1:3], farbg, (60, 150, 400))
    dC = np.hypot(lab[..., 1] - ref[..., 0], lab[..., 2] - ref[..., 1])
    ok = (dist > 3) & (dC < 5.0)
    return normconv(I, ok, (3, 8, 20, 60)), out, ref


def rebuild_floor(I, a1, Cb, ref, out_u8, zone_top, clean=None, gentle=False, smooth=2.2,
                  cut=None, force=None):
    """Низ мишки у пола заново по цветности (п. 1). Возвращает альфу и цвет
    в зоне и вес зоны (0 выше, 1 в зоне, переход 20 px). smooth — сигма
    сглаживания края в зоне; cut — маска явных кусков пола (отсвет), которые
    первый шаг принял за мишка: в зоне убираются; force — маска меха в тени у
    пола, который первый шаг срезал: в зоне добавляется (цвет — с листа)."""
    h, w = a1.shape
    rows = np.arange(h, dtype=np.float32)[:, None] * np.ones((1, w), np.float32)
    # по картинке с правками первого шага (ярлык без букв): иначе тёмные
    # буквы ярлыка у пола сочлись бы тенью
    lab = to_lab(gblur(Cb, 1.0))
    d = np.hypot(lab[..., 1] - ref[..., 0], lab[..., 2] - ref[..., 1])
    # яркость чистого пола (без тени): фон дальше 110 px от мишка
    farbg = cv2.distanceTransform(out_u8, cv2.DIST_L2, 5) > 110
    farbg &= rows >= zone_top - 260
    Lc = normconv(to_lab(I)[..., 0], farbg, (30, 80, 200))
    dark = np.maximum(Lc - lab[..., 0], 0)
    # тень на полу — серый пол, потемневший с тёплым отсветом от меха: её
    # цветность растёт с темнотой (d ≈ k × темнота). k — по самой тени этой
    # позы (фон у пола дальше 6 px от вырезки, 3-я четверть отношения),
    # обычно 0,3–0,45. Мех — цветнее своей темноты (и бледный бок стопы, и
    # затенённый низ), тёмная линия касания — наоборот: мех, где запас > 3,5.
    low = int(np.nonzero((a1 > 0.5).any(1))[0].max())
    dist = cv2.distanceTransform(out_u8, cv2.DIST_L2, 5)
    shadow = (dist > 6) & (rows > low - 60) & (rows < low + 40) & (dark > 8)
    k = float(np.clip(np.percentile(d[shadow] / dark[shadow], 75), 0.25, 0.45)) \
        if shadow.sum() > 200 else 0.3
    excess = d - k * dark
    fur = (excess > 3.5) & (lab[..., 0] > 45.0)
    if clean is not None:
        fur &= ~clean
    inzone = rows >= zone_top
    if gentle:
        # малыш: под животиком и коленками тень на полу тёплая и тёмная (отсвет
        # от шорт) — по цветности её не отделить. Поэтому за основу — вырезка
        # первого шага; добавляется только светлый мех (не темнее пола больше
        # чем на 14) не дальше 25 px от неё и не тоньше 5 px (отсвет шорт на
        # полу — тонкая полоска), убирается только явная тень
        s1 = a1 > 0.5
        add = fur & (dark < 14.0) & dilate(s1, 25) & ~s1
        # вниз — не дальше 6 px под низом вырезки в этом столбце (±7 px):
        # бока стоп и лапок дополняются, отсвет на полу под ними — нет
        has = s1.any(0)
        ybot = np.where(has, h - 1 - np.argmax(s1[::-1], 0), -1).astype(np.float32)
        ybot = cv2.dilate(ybot[None, :], np.ones((1, 15), np.uint8))[0]
        add &= rows <= ybot[None, :] + 6
        add = cv2.morphologyEx(add.astype(np.uint8), cv2.MORPH_OPEN, disk(2)) > 0
        drop = s1 & (excess < 1.0) & (dark > 8.0)
        M = np.where(inzone, (s1 & ~drop) | add, s1)
    else:
        near1 = dilate(a1 > 0.02, 40)
        M = np.where(inzone, fur & near1, a1 > 0.5)
    # шум по краю: убрать отдельные пиксели в зоне
    op = cv2.morphologyEx(M.astype(np.uint8), cv2.MORPH_OPEN, disk(1)) > 0
    M = np.where(inzone, op, M)
    if cut is not None:
        M &= ~(cut & inzone)
    if force is not None:
        M |= force & inzone
    M = largest(M)
    # мелкие дыры в зоне (фактура меха) — закрыть; крупные просветы цвета
    # пола (между ножками) — оставить
    for hk in holes_of(M):
        ys = np.nonzero(hk)[0]
        if ys.max() < zone_top:
            continue
        if hk.sum() < 500:
            M |= hk
    # гладкий край в зоне: размыть маску и снова порог 0,5 — без выемок и
    # ступенек, тонкие полоски под стопами уходят
    Ms = gblur(M.astype(np.float32), smooth) > 0.5
    M = np.where(inzone, Ms, M)
    M = largest(M)
    az = gblur(M.astype(np.float32), 0.8)
    az[az < 0.02] = 0
    az[az > 0.98] = 1
    # цвет: внутри — как было (правки ярлыка) или лист; у края — цвет
    # изнутри, без примеси тени и пола
    inner = erode(M, 2)
    Fz = normconv(Cb, inner, (1.5, 4, 10))
    t = smoothstep(0.6, 1.0, az)[..., None] * inner[..., None]
    Cz = t * Cb + (1 - t) * Fz
    wz = smoothstep(zone_top, zone_top + 20, rows)
    return az, Cz, wz, k


def decontaminate(I, a1, Cb, Bl):
    """Край выше пола без примеси фона (п. 2)."""
    band = (a1 > 0) & (a1 < 0.99)
    inner = erode(a1 >= 0.99, 1)
    Fin = normconv(Cb, inner, (1.5, 4, 10, 25))
    FB = Fin - Bl
    D = I - Bl
    nFB = np.sqrt((FB * FB).sum(-1))
    rel = smoothstep(0.07, 0.15, nFB)
    a_proj = np.clip((D * FB).sum(-1) / np.maximum(nFB * nFB, 1e-6), 0, 1)
    sd = signed_dist(a1 > 0.5)
    a_tight = np.clip((sd + 2.0) / 3.0, 0, 1)
    a_dec = rel * np.minimum(a1, a_proj + 0.02) + (1 - rel) * np.minimum(a1, a_tight)
    a = np.where(band, a_dec, a1).astype(np.float32)
    Fs = Bl + D / np.maximum(a, 0.05)[..., None]
    Fs = Fin + np.clip(Fs - Fin, -0.12, 0.12)
    t = (rel * smoothstep(0.4, 0.9, a))[..., None]
    C = np.where(band[..., None], t * Fs + (1 - t) * Fin, Cb)
    # полупрозрачное внутри силуэта (дальше 3 px от края) — не край, а
    # просвет-ошибка первого шага (складка капюшона у ушка): непрозрачно,
    # цвет листа
    pocket = band & (sd > 3)
    a = np.where(pocket, 1.0, a).astype(np.float32)
    C = np.where(pocket[..., None], I, C)
    return a, C, int(pocket.sum())


def fix_label(I, a1, C1, a, C, Bl, bbox, fold=None):
    """Ярлык (п. 3): форма — по листу, цвет — кремовый с коричневой кромкой."""
    h, w = a.shape
    x0, y0, x1, y1 = bbox
    roi = np.zeros((h, w), bool)
    roi[max(0, y0 - 8):min(h, y1 + 8), max(0, x0 - 8):min(w, x1 + 8)] = True
    labI = to_lab(I)
    labC = to_lab(C)
    # лицо ярлыка — то, что правил первый шаг (буквы, цвет), в рамке ярлыка
    diff = np.sqrt(((C1 - I) ** 2).sum(-1))
    core = roi & (a1 >= 0.99) & (diff > 0.03)
    core = largest(cv2.morphologyEx(core.astype(np.uint8), cv2.MORPH_CLOSE, disk(2)) > 0)
    # не жёлтые шорты и не мех: ярлык на листе розовато-бежевый (b < 22)
    near = dilate(core, 4) & roi
    likeI = (labI[..., 2] < 22.0) & (labI[..., 0] > 45.0)
    # цвет ярлыка на листе (без букв) — для формы ярлыка над фоном
    Lc = labI[..., 0][core]
    face = core & (labI[..., 0] > np.median(Lc) - 4.0)
    F_lab = np.median(I[face], 0)
    FB = F_lab[None, None, :] - Bl
    D = I - Bl
    nFB = (FB * FB).sum(-1)
    a_lab = np.clip((D * FB).sum(-1) / np.maximum(nFB, 1e-6), 0, 1)
    # тело рядом с ярлыком (шорты) — маска первого шага без окрестности
    # ярлыка, расширенная обратно; где тела нет — ярлык над фоном
    body = dilate((a1 > 0.5) & ~dilate(core, 5), 7) & ~core
    # над фоном — только у края вырезки (≤ 6 px от фона первого шага);
    # ярлык, целиком лежащий на шортах, по форме не трогаем
    free = roi & ~body & dilate(a1 < 0.02, 6)
    # силуэт ярлыка над фоном — по листу: проекция > 0,5, гладкий край, без
    # дыр (светлые места ярлыка не просвечивают); внутри — 1, по краю —
    # проекция (мягкий край ~1 px), дальше 2 px от силуэта — 0
    S = (a_lab > 0.5) & free & (likeI | core)
    S = gblur(S.astype(np.float32), 1.2) > 0.5
    for hk in holes_of(S | body):
        S |= hk & free
    S = largest(S | (core & ~free)) & free
    a_edge = np.clip(a_lab, 0, 1) * dilate(S, 2)
    a_in = np.where(erode(S, 1), 1.0, a_edge)
    # убавляем только углы лица первого шага, торчащие за ярлык на листе;
    # добавляем только ярлык на листе за пределами лица первого шага
    nD = np.sqrt((D * D).sum(-1))
    cut = free & core & ~S & (a_lab < 0.35) & (nD < 0.06)
    add = free & ~core & dilate(S, 1) & (nD > 0.08)
    a_new = np.where(cut, np.minimum(a, a_edge), np.where(add, np.maximum(a, a_in), a))
    over_bg = free & (a_new > 0)
    # всё ярлычное: силуэт, лицо из первого шага и ярлычного цвета у края
    lab_set = S | core | (near & likeI & (a_new > 0.3))
    # цвет: свет и тени свои, цветность — кремовая, тёмный край — коричневый
    medL = float(np.median(labC[..., 0][core]))
    medA = float(np.median(labC[..., 1][core]))
    medB = float(np.median(labC[..., 2][core]))
    Lk = labC[..., 0]
    # кромка: тёмный край ярлыка (в 2,5 px от его границы) — коричневый
    edge_zone = lab_set & ~erode(lab_set, 2)
    rim = smoothstep(1.5, 9.0, medL - Lk) * edge_zone
    tA = LABEL_FACE_AB[0] + 0.3 * (labC[..., 1] - medA)
    tB = LABEL_FACE_AB[1] + 0.3 * (labC[..., 2] - medB)
    tA = tA * (1 - rim) + LABEL_RIM_AB[0] * rim
    tB = tB * (1 - rim) + LABEL_RIM_AB[1] * rim
    wgt = gblur(lab_set.astype(np.float32), 0.7) * (lab_set | dilate(lab_set, 1))
    new = labC.copy()
    new[..., 1] = labC[..., 1] * (1 - wgt) + tA * wgt
    new[..., 2] = labC[..., 2] * (1 - wgt) + tB * wgt
    fold_px = 0
    if fold == 'left':
        # ярлык с ребра, как на фото: со стороны шорт — тонкая коричневая
        # кромка сгиба (на фото L≈40, a≈12, b≈22) по всей длине ярлыка
        ys = np.nonzero(core.any(1))[0]
        y0c, y1c = int(ys.min()), int(ys.max())
        xl = np.array([np.nonzero(core[y])[0].min() for y in range(y0c, y1c + 1)], np.float32)
        # левый край лица ярлыка по строкам — без скачков (медиана, потом
        # сглаживание): линия ровная, как на фото
        pad = np.pad(xl, 6, mode='edge')
        xl = np.array([np.median(pad[i:i + 13]) for i in range(len(xl))], np.float32)
        xl = cv2.GaussianBlur(xl[:, None], (1, 0), sigmaX=0.1, sigmaY=3.0)[:, 0]
        xx = np.arange(w, dtype=np.float32)
        for y in range(y0c + 1, y1c):
            c = float(xl[y - y0c]) + 1.0
            taper = min(1.0, (y - y0c) / 5.0, (y1c - y) / 5.0)
            wl = 0.8 * taper * np.exp(-0.5 * ((xx - c) / 0.9) ** 2)
            wl[: max(int(c) - 2, 0)] = 0
            for ch, tv in ((0, 42.0), (1, LABEL_RIM_AB[0]), (2, LABEL_RIM_AB[1])):
                new[y, :, ch] = new[y, :, ch] * (1 - wl) + tv * wl
            fold_px += int((wl > 0.3).sum())
    C2 = from_lab(new)
    # край ярлыка над фоном: цвет ярлыка изнутри (без фона)
    inner = erode(lab_set, 2) | (core & (a_new >= 0.99))
    Fl = normconv(C2, inner, (1.5, 4, 10))
    edge = over_bg & (a_new < 0.99)
    C2 = np.where(edge[..., None], Fl, C2)
    rim_px = int(((rim > 0.5) & lab_set).sum())
    info = {'кромка_px': rim_px, 'цвет_листа_Lab_ab': [round(medA, 1), round(medB, 1)]}
    if fold:
        info['кромка_сгиба_px'] = fold_px
    return a_new.astype(np.float32), C2, info


def fill_small_holes(a, C, I, max_area, y_max):
    """Сквозные дыры внутри силуэта (п. 4) — закрыть цветом листа: выше пола
    до max_area px, у пола — только точки до 30 px (просветы между ножками
    у пола остаются)."""
    M = a > 0.5
    filled = []
    for hk in holes_of(M):
        ys, xs = np.nonzero(hk)
        n = int(hk.sum())
        if n > max_area or (ys.max() >= y_max and n > 30):
            continue
        reg = dilate(hk, 2) & (a < 0.999)
        a = np.where(reg, 1.0, a).astype(np.float32)
        C = np.where(reg[..., None], I, C)
        if n > 4:
            filled.append({'x': int(xs.mean()), 'y': int(ys.mean()), 'px': n})
    return a, C, filled


def poly_mask(polys):
    """Маска из многоугольников в координатах ячейки (None — нет)."""
    if not polys:
        return None
    cm = Image.new('L', (CW, CH), 0)
    for poly in polys:
        ImageDraw.Draw(cm).polygon([tuple(pt) for pt in poly], fill=255)
    return np.asarray(cm) > 0


def drop_specks(a):
    keep = dilate(largest(a > 0.02), 1)
    return np.where(keep, a, 0.0).astype(np.float32)


def edge_stats(a, C, I, Bl):
    """Проверка края: доля полупрозрачных пикселей цвета фона (как у
    проверяющего: |цвет − фон рядом| < 15 из 255) и светлой каймы."""
    edge = (a >= 0.15) & (a <= 0.85)
    if edge.sum() == 0:
        return 0.0, 0.0
    d = np.sqrt(((C - Bl) ** 2).sum(-1)) * 255
    bgc = float((d[edge] < 15).mean())
    inner = a > 0.99
    F = normconv(C, inner, (3, 8, 20))
    light = float(((luma(C) - luma(F))[edge] > 0.06).mean())
    return round(bgc, 4), round(light, 4)


def refine(I, a1, C1, zone_top, label_bbox=None, clean=None, hole_ymax=None, gentle=False,
           fold=None, smooth=2.2, cut=None, force=None):
    Bl, out_u8, ref = background(I, a1)
    Cb = np.where((a1 >= 0.99)[..., None], C1, I)
    a, C, n_pocket = decontaminate(I, a1, Cb, Bl)
    info = {}
    if n_pocket:
        info['просветы_внутри_px'] = n_pocket
    if zone_top is not None:
        az, Cz, wz, k = rebuild_floor(I, a1, Cb, ref, out_u8, zone_top, clean, gentle,
                                      smooth, cut, force)
        info['k_тени'] = round(k, 3)
        # переход 20 px над зоной: смесь с учётом альфы (иначе там, где низ
        # добавил мех, которого не было в первом шаге, полупрозрачный край
        # брал бы цвет листа — фон)
        a_new = (1 - wz) * a + wz * az
        num = ((1 - wz) * a)[..., None] * C + (wz * az)[..., None] * Cz
        C = np.where((a_new > 1e-4)[..., None], num / np.maximum(a_new, 1e-4)[..., None], Cz)
        a = a_new
        if force is not None:
            # добавленный вручную мех — непрозрачный и в переходе над зоной
            f = dilate(force, 2) & (az > a)
            a = np.where(f, az, a).astype(np.float32)
            C = np.where(f[..., None], Cz, C)
    if label_bbox is not None:
        a, C, linfo = fix_label(I, a1, C1, a, C, Bl, label_bbox, fold)
        info['ярлык'] = linfo
    a, C, holes = fill_small_holes(a, C, I, 400, (zone_top or FLOOR) - 30 if hole_ymax is None
                                   else hole_ymax)
    a = drop_specks(a)
    a[a < 0.02] = 0
    a[a > 0.985] = 1
    return a.astype(np.float32), np.clip(C, 0, 1).astype(np.float32), Bl, info, holes


# ---------------------------------------------------------------- файлы

def load_rgba(path):
    x = np.asarray(Image.open(path).convert('RGBA')).astype(np.float32) / 255.0
    return x[..., 3], x[..., :3]


def save_rgba(path, a, C, one_piece=True):
    """Сохранить RGBA. Альфа — как в файле (8 бит); one_piece — только
    один кусок (крошки, отделённые прозрачным, убираются). Возвращает альфу
    файла (0–1) — по ней bbox и низ."""
    a8 = np.round(np.clip(a, 0, 1) * 255).astype(np.uint8)
    if one_piece:
        a8 = np.where(largest(a8 > 0), a8, 0).astype(np.uint8)
    c8 = np.round(np.clip(C, 0, 1) * 255).astype(np.uint8)
    c8[a8 == 0] = 0
    Image.fromarray(np.dstack([c8, a8]), 'RGBA').save(path, optimize=True)
    return a8.astype(np.float32) / 255.0


def bbox_of(a, thr=0.02):
    ys, xs = np.nonzero(a > thr)
    return [int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1]


# ---------------------------------------------------------------- промежуточные index.json

def stage_poses(X, st):
    """Позы из промежуточного index.json листа в общем виде."""
    out = []
    if X == 'A':
        for e in st['виды']:
            n = e['номер']
            out.append({'номер': n, 'имя': e['имя'], 'поза': A_POSE[n], 'стем': e['файл'][:-4],
                        'ряд': e['исходник']['ряд'], 'столбец': e['исходник']['столбец'],
                        'ярлык': A_LABEL[n],
                        'ярлык_bbox': (e.get('ярлык') or {}).get('ярлык_bbox'),
                        'правки_1': [f for f in e['поправлено'] if not f.startswith('ничего')
                                     and not f.startswith('ярлык НЕ')],
                        'замечания': [], 'букв_px': (e.get('ярлык') or {}).get('букв_пикселей_залито')})
    elif X == 'B':
        for i, e in enumerate(st['poses'], 1):
            p = {'номер': i, 'имя': e['name'], 'поза': e['pose'], 'стем': e['file'][:-4],
                 'ряд': e['cell']['row'], 'столбец': e['cell']['col'],
                 'ярлык': 'с ребра, справа в кадре (левая нога мишки), как на фото; букв нет — не правили',
                 'ярлык_bbox': None, 'правки_1': [], 'замечания': list(e.get('notes') or [])}
            if 'prop_file' in e:
                p['предмет'] = {'файл': e['prop_file'], 'bbox': e['prop_bbox'],
                                'что': e['prop']}
            out.append(p)
    elif X == 'H':
        for e in st['позы']:
            p = {'номер': e['номер'], 'имя': e['имя'], 'поза': e['поза'], 'стем': e['файл'][:-4],
                 'ряд': e['исходник']['ряд'], 'столбец': e['исходник']['столбец'],
                 'ярлык': e['ярлык'], 'ярлык_bbox': None,
                 'правки_1': [f for f in e['поправлено'] if f.startswith('убрана')],
                 'замечания': list(e.get('замечания') or []), 'голова': dict(e['голова']),
                 'проверка_1': e.get('проверка', {})}
            out.append(p)
    elif X == 'D':
        for i, e in enumerate(st['poses'], 1):
            lf = e.get('label_fix')
            p = {'номер': i, 'имя': e['name'], 'поза': e['pose'], 'стем': e['file'][:-4],
                 'ряд': e['cell']['row'], 'столбец': e['cell']['col'],
                 'ярлык': e['label'], 'ярлык_bbox': lf['bbox'] if lf else None,
                 'правки_1': [f for f in e['fixed'] if f.startswith('буквы')],
                 'замечания': list(e.get('notes') or []), 'подошвы': e.get('soles'),
                 'букв_px': lf['letters_px'] if lf else None}
            out.append(p)
    return out


# ---------------------------------------------------------------- листы-контроли

def tile(path, box, scale, bgc, floor=True):
    im = Image.open(path).convert('RGBA').crop(box)
    bg = Image.new('RGBA', im.size, bgc + (255,))
    if floor and box[1] <= FLOOR < box[3]:
        ImageDraw.Draw(bg).line([(0, FLOOR - box[1]), (im.width, FLOOR - box[1])],
                                fill=(78, 78, 90, 255), width=2)
    bg.alpha_composite(im)
    return bg.convert('RGB').resize((int(im.width * scale), int(im.height * scale)), Image.LANCZOS)


def make_sheet(X, out_dir, poses):
    font = ImageFont.truetype(FONT, 22)
    box = (130, 100, 1137, 1240)
    sc = 0.36
    tiles = []
    for p in poses:
        tiles.append((tile(os.path.join(out_dir, p['файл']), box, sc, (30, 30, 34)),
                      f"{p['номер']:02d}  {p['имя']}", p['файл']))
    # проверка края: на зелёном и белом — две первые позы
    for p in poses[:2]:
        for bgc, nm in (((0, 255, 0), 'на зелёном'), ((255, 255, 255), 'на белом')):
            tiles.append((tile(os.path.join(out_dir, p['файл']), box, sc, bgc),
                          f"{p['номер']:02d}  {nm}", 'проверка края'))
    cols = 4
    tw, th = tiles[0][0].size
    pad, cap, top = 12, 58, 52
    rows = (len(tiles) + cols - 1) // cols
    W = cols * tw + (cols + 1) * pad
    H = top + rows * (th + cap + pad)
    sheet = Image.new('RGB', (W, H), (18, 18, 20))
    d = ImageDraw.Draw(sheet)
    d.text((pad, 14), f"Лист {SHEETS[X]['title']}: вырезки мальчика (общий масштаб ячейки, "
           f"линия — пол y = {FLOOR})", font=font, fill=(235, 235, 235))
    for i, (t, a, b) in enumerate(tiles):
        x = pad + (i % cols) * (tw + pad)
        y = top + (i // cols) * (th + cap + pad)
        sheet.paste(t, (x, y))
        d.text((x + 4, y + th + 6), a, font=fit_font(d, a, tw - 8, 22), fill=(240, 240, 240))
        d.text((x + 4, y + th + 34), b, font=fit_font(d, b, tw - 8, 16), fill=(150, 150, 160))
    sheet.save(os.path.join(out_dir, '_sheet.jpg'), quality=88)


def fit_font(d, text, width, size):
    """Шрифт не крупнее size, в котором подпись влезает в ширину плитки."""
    while size > 9:
        f = ImageFont.truetype(FONT, size)
        if d.textlength(text, font=f) <= width:
            return f
        size -= 1
    return ImageFont.truetype(FONT, size)


def make_all(out_root, all_poses):
    font = ImageFont.truetype(FONT, 20)
    big = ImageFont.truetype(FONT, 26)
    box = (130, 100, 1137, 1240)
    sc = 0.27
    cols = 8
    tw, th = int((box[2] - box[0]) * sc), int((box[3] - box[1]) * sc)
    pad, cap, top, gap = 10, 52, 60, 44
    order = [X for X in 'ABHD' if X in all_poses]
    rows_per = {X: (len(all_poses[X]) + cols - 1) // cols for X in order}
    W = cols * tw + (cols + 1) * pad
    H = top + sum(gap + r * (th + cap + pad) for r in rows_per.values()) + pad
    sheet = Image.new('RGB', (W, H), (18, 18, 20))
    d = ImageDraw.Draw(sheet)
    d.text((pad, 14), 'Образцы мальчика: все вырезки листов A, B, H, D на тёмной подложке '
           f'(общий масштаб ячейки 1267×1344, линия — пол y = {FLOOR})', font=big, fill=(235, 235, 235))
    y = top
    for X in order:
        d.text((pad, y + 8), f"Лист {SHEETS[X]['title']}", font=font, fill=(255, 214, 140))
        y += gap
        for i, p in enumerate(all_poses[X]):
            x = pad + (i % cols) * (tw + pad)
            yy = y + (i // cols) * (th + cap + pad)
            sheet.paste(tile(os.path.join(out_root, X, p['файл']), box, sc, (30, 30, 34)), (x, yy))
            d.text((x + 3, yy + th + 5), f"{X}{p['номер']:02d} {p['имя']}",
                   font=fit_font(d, f"{X}{p['номер']:02d} {p['имя']}", tw - 6, 15), fill=(240, 240, 240))
            d.text((x + 3, yy + th + 27), p['файл'], font=fit_font(d, p['файл'], tw - 6, 15),
                   fill=(140, 140, 150))
        y += rows_per[X] * (th + cap + pad)
    sheet.save(os.path.join(out_root, '_all.jpg'), quality=86)


# ---------------------------------------------------------------- главное

def process_sheet(X, sheet_path, stage_dir, out_dir):
    st = json.load(open(os.path.join(stage_dir, 'index.json'), encoding='utf-8'))
    sheet = np.asarray(Image.open(sheet_path).convert('RGB')).astype(np.float32) / 255.0
    if sheet.shape[:2] != (2 * CH, 6336):
        raise SystemExit(f'лист {X} не тот: {sheet_path}')
    os.makedirs(out_dir, exist_ok=True)
    clean_h = {}
    if X == 'H':
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
        import cut_h  # noqa: E402  (свой скрипт рядом: многоугольники ручной чистки)
        for k, poly in cut_h.CLEAN.items():
            clean_h[k] = cut_h.clean_mask(poly, (CH, CW)) > 0.5
    poses = stage_poses(X, st)
    result = []
    for p in poses:
        r, c = p['ряд'], p['столбец']
        x0, y0 = (c - 1) * CW, (r - 1) * CH
        I = sheet[y0:y0 + CH, x0:x0 + CW]
        stem = p['стем']
        a1, C1 = load_rgba(os.path.join(stage_dir, stem + '.png'))
        low = int(np.nonzero((a1 > 0.5).any(1))[0].max())
        zh = ZONE_H_D.get(p['номер']) if X == 'D' else ZONE_H[X]
        zone_top = None if zh is None else low - zh
        cut = poly_mask(FLOOR_CUT.get((X, p['номер'])))
        force = poly_mask(FLOOR_ADD.get((X, p['номер'])))
        a, C, Bl, info, holes = refine(I, a1, C1, zone_top, p.get('ярлык_bbox'),
                                        clean_h.get(stem), gentle=X in GENTLE,
                                        fold=LABEL_FOLD.get((X, p['номер'])),
                                        smooth=SMOOTH.get(X, 2.2), cut=cut, force=force)
        a = save_rgba(os.path.join(out_dir, stem + '.png'), a, C)
        # тень — как в первом шаге, без едва заметного «тумана» (< 1,5 %)
        sh = np.asarray(Image.open(os.path.join(stage_dir, stem + '_shadow.png')).convert('RGBA')).copy()
        sh[..., 3][sh[..., 3] < 4] = 0
        sh[..., :3] = 0
        Image.fromarray(sh, 'RGBA').save(os.path.join(out_dir, stem + '_shadow.png'), optimize=True)
        e = {'номер': p['номер'], 'имя': p['имя'], 'поза': p['поза'], 'файл': stem + '.png',
             'тень': stem + '_shadow.png'}
        if X == 'H':
            ah1, _ = load_rgba(os.path.join(stage_dir, stem + '_head.png'))
            ok = a1 > 0.05
            ratio = np.where(ok, np.clip(ah1 / np.maximum(a1, 1e-3), 0, 1), 0)
            M = normconv(ratio, ok, (1.5, 4, 10))
            M = np.where(ok, ratio, M)
            ha = a * M
            core = largest(ha > 0.5)
            ha = np.where(dilate(core, 2), ha, 0)
            ha[ha < 0.01] = 0
            ha = save_rgba(os.path.join(out_dir, stem + '_head.png'), ha, C)
            g = p['голова']
            g['bbox'] = bbox_of(ha)
            e['голова'] = g
        if 'предмет' in p:
            src = os.path.join(stage_dir, p['предмет']['файл'])
            Image.open(src).save(os.path.join(out_dir, p['предмет']['файл']), optimize=True)
            e['предмет'] = p['предмет']
        bgc, light = edge_stats(a, C, I, Bl)
        bgc1, _ = edge_stats(a1, C1, I, Bl)
        e['исходник'] = {'лист': X, 'файл': os.path.basename(sheet_path), 'ряд': r, 'столбец': c,
                         'x0_на_листе': x0, 'y0_на_листе': y0}
        e['bbox'] = bbox_of(a)
        e['y_пола'] = FLOOR
        e['низ_y'] = int(np.nonzero((a > 0.5).any(1))[0].max())
        e['ярлык'] = LABEL_TEXT.get((X, p['номер']), p['ярлык'])
        fixes = ['фон вырезан: мех по краю с мягкой альфой, примесь фона в цвете края снята '
                 '(цвет края — цвет меха/ткани изнутри)',
                 'контактная тень у пола в мишку не входит — отдельно в *_shadow.png (чёрный с альфой)']
        if zone_top is not None and X in GENTLE:
            fixes.append(f'низ у пола (от y={zone_top}) доведён: за основу — вырезка первого шага, '
                         'добавлен бледный мех рядом с ней, убрана явная тень; край сглажен '
                         '(сигма 4 px) — без выемок, зубцов и полосок тени')
        elif zone_top is not None:
            fixes.append(f'низ у пола (от y={zone_top}) собран заново по цветности меха: бледный '
                         'край стоп на месте, край гладкий, без выемок, ступенек и полосок тени')
        fixes += p['правки_1']
        linfo = info.get('ярлык')
        if linfo:
            fixes.append('ярлык: форма — по самому ярлыку на листе (скруглённые углы), цвет — '
                         'кремовый, как лицо ярлыка на фото (Lab a/b 5/11), тёмный край — '
                         'коричневая кромка (Lab a/b 11/22); свет и тени свои')
        if info.get('просветы_внутри_px', 0) >= 20:
            fixes.append(f"полупрозрачное внутри силуэта (дальше 3 px от края, "
                         f"{info['просветы_внутри_px']} px: внутренняя часть слишком широкого мягкого "
                         'края) — непрозрачное, не просвечивает')
        fixes += SPECIAL.get((X, p['номер']), [])
        for hinfo in holes:
            where = 'складка у капюшона' if hinfo['y'] < 800 else 'фактура меха у пола'
            fixes.append(f"закрыта сквозная дыра {hinfo['px']} px у x={hinfo['x']}, y={hinfo['y']} "
                         f'({where}) — цветом листа')
        e['поправлено'] = fixes
        if p.get('подошвы'):
            e['подошвы'] = p['подошвы']
        e['замечания'] = p['замечания']
        e['проверка'] = {'кайма_фона_доля_края': bgc, 'кайма_фона_до_доводки': bgc1,
                         'светлая_кайма_доля_края': light}
        if 'k_тени' in info:
            e['проверка']['k_тени_у_пола'] = info['k_тени']
        if p.get('проверка_1'):
            e['проверка'].update(p['проверка_1'])
        if linfo:
            e['ярлык_правка'] = dict(linfo, bbox=p['ярлык_bbox'], букв_px=p.get('букв_px'))
        result.append(e)
        print(X, stem, 'bbox', e['bbox'], 'низ', e['низ_y'], 'фон-кайма', bgc1, '→', bgc,
              'светлая', light, 'дыры', holes, info, flush=True)
    return st, result


def write_index(X, st, poses, sheet_path, out_dir):
    s = SHEETS[X]
    skipped = []
    for k in ('пропущены', 'пропущено', 'skipped'):
        for it in st.get(k, []):
            if 'ячейка' in it:
                skipped.append({'ряд': it['ячейка']['ряд'], 'столбец': it['ячейка']['столбец'],
                                'причина': it['причина']})
            elif 'cell' in it:
                skipped.append({'ряд': it['cell']['row'], 'столбец': it['cell']['col'],
                                'причина': it['reason']})
            else:
                skipped.append({'ряд': it['ряд'], 'столбец': it['столбец'],
                                'что': it.get('вид'), 'причина': it['причина']})
    limits = {
        'A': ['в 04 и 07 ярлык в тени — кремовый, но темнее, как свет на листе',
              'бок капюшона на свету (05, 06) почти цвета фона — край там жёстче и зубчат на '
              '2–4 px (как в первом шаге), цвет края по замеру близок к фону (это цвет самой '
              'ткани, не кайма)'],
        'B': ['голубая кофта на свету почти цвета фона — там край чуть мягче, чем у меха',
              'на манжете поднятого рукава в 02 и 04 — белая ворсинка, нарисованная моделью; '
              'не правили — нужно решение заказчика'],
        'H': ['в 04 «вниз» модель не нарисовала ротик — не дорисовывали, нужно решение заказчика',
              'в 06 и 08 наклон вниз слабый: нос на 5–10 px ниже, чем на фото',
              'под головой у целого мишка нет рисунка кофты (там была голова) — для рига '
              'закрывать отдельно',
              'линия воротника размечена вручную (точность ~3–5 px); она идёт вплотную под '
              'мехом подбородка, поэтому в *_head.png 01 по центру низа осталась тёмная тень под '
              'подбородком (внутренность капюшона), в 03 — полоска верха планки кофты в 3–5 px: '
              'поднять линию — значит срезать мех подбородка',
              'голубая кофта и бок капюшона на свету почти цвета фона — там край чуть мягче, чем у '
              'меха, а цвет края по замеру близок к фону (это цвет самой ткани, не кайма)'],
        'D': ['01: голова на 3–5 % крупнее фото (между глазами 132 px против 126), сидящий мишка '
              'того же роста, что стоящий, — так нарисовала модель; при сведении в риг учесть',
              '01: тёмная щель под шортами между ножками — тень у пола, в вырезку не входит',
              'подошвы — тот же мех, как нарисовала модель; ждут фото Ирины',
              '04 (лёжа) низ не пересобирали: бок на полу по всей длине, замечаний по низу не было',
              '07, 08: спина кофты на свету почти цвета фона — по замеру 9–14 % края «цвета фона», '
              'это цвет самой ткани: на тёмной и зелёной подложке каймы нет'],
    }[X]
    index = {
        'лист': s['title'],
        'исходник': {'файл': os.path.basename(sheet_path), 'generation_id': s['gen'],
                     'выбран': s['pick'], 'модель': 'ElevenLabs, Gemini 3 Pro Image, 21:9, 4K',
                     'размер_px': [6336, 2688],
                     'сетка': '2 ряда × 5 ячеек по 1267 × 1344; ячейка 1 каждого ряда — само фото'},
        'ячейка_px': [CW, CH],
        'начало_ячейки': 'x0 = (столбец − 1) × 1267, y0 = (ряд − 1) × 1344 (на листе)',
        'про_координаты': 'холст каждой позы — ячейка листа 1:1 (1267 × 1344): пол и масштаб '
                          'общие для всех поз и всех листов и совпадают с фото (рост мишки '
                          '1052 px на фото 1334 × 2000)',
        'y_пола': FLOOR,
        'bbox_формат': '[x_min, y_min, x_max, y_max) в координатах ячейки: x_max и y_max не '
                       'включены (как срез Python и crop в Pillow), альфа > 0,02',
        'низ_y': 'самая нижняя строка, где альфа > 0,5',
        'про_тень': '*_shadow.png — контактная тень у пола отдельно: чёрный с альфой, в мишку '
                    'не входит; класть под мишка в тех же координатах',
        'про_край': 'мех по краю — мягкая альфа, цвет края без примеси фона: проверено на '
                    'тёмной, ярко-зелёной и белой подложке (лист-контроль _sheet.jpg)',
        'скрипты': [s['script'] + ' — вырезка (первый шаг)',
                    'tool/refs/finish.py — доводка края, низа у пола, ярлыка; этот index.json'],
        'позы': poses,
        'ограничения': limits,
        'пропущены': skipped,
    }
    with open(os.path.join(out_dir, 'index.json'), 'w', encoding='utf-8') as f:
        json.dump(index, f, ensure_ascii=False, indent=2)


def main():
    stage, out_root = sys.argv[1], sys.argv[2]
    sheets, only = {}, None
    for arg in sys.argv[3:]:
        k, v = arg.split('=', 1)
        if k == 'только':
            only = v.split(',')
        else:
            sheets[k] = v
    all_poses = {}
    for X in 'ABHD':
        if X not in sheets:
            continue
        out_dir = os.path.join(out_root, X)
        if only and X not in only:
            idx = json.load(open(os.path.join(out_dir, 'index.json'), encoding='utf-8'))
            all_poses[X] = idx['позы']
            continue
        st, poses = process_sheet(X, sheets[X], os.path.join(stage, X), out_dir)
        write_index(X, st, poses, sheets[X], out_dir)
        collar = os.path.join(stage, X, '_collar.jpg')
        if os.path.exists(collar):      # лист H: линии воротника поверх листа
            Image.open(collar).save(os.path.join(out_dir, '_collar.jpg'), quality=88)
        make_sheet(X, out_dir, poses)
        all_poses[X] = poses
    make_all(out_root, all_poses)


if __name__ == '__main__':
    main()
