"""Раскадровка капюшона, горловины и кофты — замечания TestFlight 12.12
(`docs/plan-2026-12-12.md`, пункты 3.1, 3.3, 3.4, 3.6, 3.7, 3.9, 3.10,
3.12 и 4). Листы — для себя: «было» и «стало» одного и того же кадра рядом.

Кадр собирается как в приложении (`lib/bear/rive_bear_trial.dart`,
`_TrialPainter.advance`), питоновским рендером рига (`tool/paws/render.py`):

- стоя («ребёнок»): покой `idle_life` → поза `pose_breath_hold` (0,8 × сила
  клипа у «Потянулся», «Прислушался», «Вздохнул») → петля настроения
  (`mood_normal`; у плитки характера — его петля) → клип с силой края
  (`clipEdgeWeight`: разбивки 0,3 / 0,4 с, эмоции 0,35 с);
- сидя (малыш стадии 2 в игровой, `NurseryBaby`): покой `idle_calm` в темпе
  малыша (4,5 с на вдох), петля, клип; таз прибит (`hips.y` — покой), руки
  подобраны (`_seatApply`), тело рига спрятано (`pose_body_off`), под
  головой — вырезка тела малыша (`BabyBody.sitBox`, растяжка от вдоха
  рига — `BabyBody.sitBody`).

Докачки пружинами приложения (кончики ушей и капюшона) здесь нет.

    python3 tool/rive/hood_sheet.py sheet <проект> <boy|girl> <папка> [случай …] [--body <тело малыша>]
    python3 tool/rive/hood_sheet.py pair <проект было> <проект стало> <boy|girl> <папка> [случай …]
    python3 tool/rive/hood_sheet.py chin <проект было> <проект стало> <boy|girl> <папка>   # подбородок, 32 плитки

`--body` — картинка тела малыша вместо картинки приложения (лист «было» —
основа ворота `assets_src/rive/<герой>/baby/baby_sit_base.webp`); в парах
«было» берёт основу сама, «стало» — картинку приложения.

<проект> — RML-проект сборки (`face_v2.py` / `face_v2_girl.py` печатают путь).
Случаи — ключи `CASES` (по умолчанию все для героя).
"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(ROOT, 'tool', 'paws'))
import render  # noqa: E402

FONT = '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'
BG = (226, 205, 196)                 # стена игровой

# Тело малыша под головой (lib/widgets/baby_body.dart)
SIT_BOX = (180, 430, 980, 1020)
SIT_FLOOR, SIT_NECK, NECK_RISE = 938.0, 565.0, 2.5
BREATH_MID, BREATH_HALF = 1.0325, 0.0325
BABY_BODY = {'boy': 'assets/rooms/nursery/baby_sit.webp', 'girl': 'assets/rooms/nursery/baby_sit_girl.webp'}

# Подобранные руки сидящего (`_TrialPainter._seatApply`)
SEAT_TURN, SEAT_UPPER, SEAT_SHORTEN = 0.06, 0.6, 0.56

# Темп покоя: «ребёнок» в игровой — `idle_life` ×1; малыш стадии 2 —
# `idle_calm` (6 с на вдох при ×1) на 4,5 с
CALM_SPEED_BABY = 6.0 / 4.5

# Окна кадра (артборд 1024): стоя — от макушки капюшона до лап; сидя — с
# телом малыша до колен
WIN = {'stand': (200, 90, 840, 820), 'sit': (200, 90, 860, 820)}

# Места, обведённые заказчиком (артборд): щёки у края капюшона, горловина,
# рукава и низ кофты у лап
SPOTS = {
    'boy': {'cheek_l': (355, 525, 45), 'cheek_r': (680, 525, 45), 'collar': (517, 552, 70),
            'paw_l': (300, 715, 60), 'paw_r': (735, 715, 60)},
    # у девочки капюшона нет: щёки — край мордочки у кофточки
    'girl': {'cheek_l': (385, 520, 45), 'cheek_r': (650, 520, 45), 'collar': (517, 545, 70),
             'paw_l': (265, 690, 55), 'paw_r': (760, 695, 55)},
}

# Крупные планы «воротник слева / посередине / справа» и лапы (артборд)
ZOOMS = {
    'boy': {'воротник слева': (290, 440, 450, 610), 'посередине': (420, 470, 615, 620),
            'воротник справа': (585, 440, 745, 610), 'лапа слева': (215, 600, 395, 800),
            'лапа справа': (640, 600, 820, 800)},
    'girl': {'воротник слева': (330, 450, 480, 610), 'посередине': (430, 470, 610, 610),
             'воротник справа': (560, 450, 710, 610), 'лапа слева': (195, 590, 375, 790),
             'лапа справа': (660, 590, 840, 790)},
}


def ease_in_out(x):
    """Curves.easeInOut (cubic 0.42, 0, 0.58, 1)."""
    return render.cubic_ease(0.42, 0.0, 0.58, 1.0, x)


def edge_weight(t, dur, blend_in, blend_out):
    rise = 1.0 if blend_in <= 0 else t / blend_in
    fall = 1.0 if blend_out <= 0 else (dur - t) / blend_out
    return ease_in_out(min(1.0, max(0.0, min(rise, fall))))


# Случаи: ключ → (плитка, клип или None, петля, сидя?, тихое дыхание?,
# края (вход, выход), места, герои)
CASES = {
    's03_sit': ('3 «Удивление», сидя', 'emo_surprised', 'mood_normal', True, False, (0.35, 0.35),
                ('collar', 'cheek_l', 'cheek_r'), ('boy', 'girl')),
    's03_stand': ('3 «Удивление», стоя', 'emo_surprised', 'mood_normal', False, False, (0.35, 0.35),
                  ('collar', 'cheek_l', 'cheek_r'), ('boy', 'girl')),
    's19_sit': ('19 «Потянулся», сидя', 'idle_bonus_1', 'mood_normal', True, True, (0.3, 0.4),
                ('cheek_l', 'cheek_r', 'collar'), ('boy', 'girl')),
    's19_stand': ('19 «Потянулся», стоя', 'idle_bonus_1', 'mood_normal', False, True, (0.3, 0.4),
                  ('paw_l', 'paw_r', 'cheek_l', 'cheek_r'), ('boy', 'girl')),
    's20_stand': ('20 «Ушко о плечо», стоя', 'idle_bonus_2', 'mood_normal', False, False, (0.3, 0.4),
                  ('cheek_l', 'cheek_r', 'collar'), ('boy', 'girl')),
    's21_stand': ('21 «Прислушался», стоя', 'idle_bonus_3', 'mood_normal', False, True, (0.3, 0.4),
                  ('paw_l', 'paw_r', 'cheek_l', 'cheek_r'), ('boy', 'girl')),
    's21_sit': ('21 «Прислушался», сидя', 'idle_bonus_3', 'mood_normal', True, True, (0.3, 0.4),
                ('cheek_l', 'cheek_r', 'collar'), ('boy', 'girl')),
    's24_sit': ('24 «Вздохнул», сидя', 'idle_bonus_6', 'mood_normal', True, True, (0.3, 0.4),
                ('cheek_l', 'cheek_r', 'collar'), ('boy', 'girl')),
    's24_stand': ('24 «Вздохнул», стоя', 'idle_bonus_6', 'mood_normal', False, True, (0.3, 0.4),
                  ('cheek_l', 'cheek_r', 'paw_l', 'paw_r'), ('boy', 'girl')),
    # 27 «Ласковый»: у малыша характер в покое не виден (`BabyIdle`) — сидя
    # это покой малыша; стоя — петля характера
    's27_sit': ('27 «Ласковый», сидя (покой малыша)', None, 'mood_normal', True, False, (0, 0),
                ('cheek_l', 'collar', 'cheek_r'), ('boy', 'girl')),
    's27_stand': ('27 «Ласковый», стоя', None, 'idle_trait_affectionate', False, False, (0, 0),
                  ('cheek_l', 'collar', 'cheek_r'), ('boy', 'girl')),
    # низ боковины капюшона у угла (поток кухни: «срезанный уголок» у плеча,
    # когда голова приподнимается или поворачивается) — у мальчика
    's05_stand': ('5 «Жуёт», стоя', 'emo_chew', 'mood_normal', False, False, (0.35, 0.35),
                  ('cheek_l', 'cheek_r'), ('boy',)),
    's05_sit': ('5 «Жуёт», сидя', 'emo_chew', 'mood_normal', True, False, (0.35, 0.35),
                ('cheek_l', 'cheek_r'), ('boy',)),
    's06_stand': ('6 «Облизнулся», стоя', 'emo_lick', 'mood_normal', False, False, (0.35, 0.35),
                  ('cheek_l', 'cheek_r'), ('boy',)),
    's06_sit': ('6 «Облизнулся», сидя', 'emo_lick', 'mood_normal', True, False, (0.35, 0.35),
                ('cheek_l', 'cheek_r'), ('boy',)),
    's07_stand': ('7 «Зевок», стоя', 'emo_yawn', 'mood_normal', False, False, (0.35, 0.35),
                  ('cheek_l', 'cheek_r'), ('boy',)),
    's07_sit': ('7 «Зевок», сидя', 'emo_yawn', 'mood_normal', True, False, (0.35, 0.35),
                ('cheek_l', 'cheek_r'), ('boy',)),
    'idle_stand': ('покой, стоя', None, 'mood_normal', False, False, (0, 0),
                   ('collar', 'cheek_l', 'cheek_r'), ('boy', 'girl')),
}

LOOP_SPAN = 6.0          # петли без клипа — 6 с


def case_times(rig, key, step):
    tile, clip, loop, sit, quiet, edges, spots, heroes = CASES[key]
    if clip:
        a = rig.anims[clip]
        dur = a.duration / a.fps
    else:
        dur = LOOP_SPAN
    n = int(round(dur / step))
    return [round(i * step, 4) for i in range(n + 1)], dur


def frame_state(rig, key, t, t0=2.0):
    """State кадра t (с от начала клипа) — как в приложении."""
    tile, clip, loop, sit, quiet, edges, spots, heroes = CASES[key]
    anims = []
    if sit:
        anims.append(('idle_calm', (t0 + t) * CALM_SPEED_BABY, 1.0))
    else:
        anims.append(('idle_life', t0 + t, 1.0))
    w = 0.0
    if clip:
        a = rig.anims[clip]
        dur = a.duration / a.fps
        w = edge_weight(t, dur, *edges)
    if quiet and w > 0.001:
        anims.append(('pose_breath_hold', 0.0, 0.8 * w))
    anims.append((loop, t0 + t, 1.0))
    if clip and w > 0:
        anims.append((clip, min(t, rig.anims[clip].duration / rig.anims[clip].fps - 1e-4), w))
    st = render.State(rig, anims)
    if sit:
        hips = rig.find('e_hips')
        st.set(hips, 'y', rig.comps[hips].a.get('y', 0.0))
        for side, sg in (('l', -1), ('r', 1)):
            for n in (f'e_arm_{side}1', f'e_side_{side}'):
                cid = rig.find(n)
                st.set(cid, 'rotation', st.get(cid, 'rotation') + sg * SEAT_TURN)
                st.set(cid, 'scaleX', st.get(cid, 'scaleX') * SEAT_UPPER)
            cid = rig.find(f'e_arm_{side}2')
            st.set(cid, 'scaleX', st.get(cid, 'scaleX') * SEAT_SHORTEN)
        st._apply(('pose_body_off', 0.0, 1.0))
    return st, w


def breath_value(rig, st):
    b = st.get(rig.find('b_breath'), 'scaleY')
    e = st.get(rig.find('e_breath'), 'scaleY')
    return (b - BREATH_MID) / BREATH_HALF + (e - 1) / BREATH_HALF


_BODY = {}


def baby_body(hero):
    img = _BODY.get(hero)
    if img is None:
        img = _BODY[hero] = Image.open(os.path.join(ROOT, BABY_BODY[hero])).convert('RGBA')
    return img


def set_body(hero, path=None):
    """Тело малыша для следующих кадров: path — картинка, None — приложения."""
    _BODY.pop(hero, None)
    if path:
        _BODY[hero] = Image.open(path).convert('RGBA')


def base_body(hero):
    """Тело малыша до ворота рига (основа `tool/baby_collar.py`), если есть."""
    p = os.path.join(ROOT, f'assets_src/rive/{hero}/baby/baby_sit_base.webp')
    return p if os.path.exists(p) else None


def compose_body(hero, breath, win, scale):
    """Вырезка тела малыша в окне кадра (RGBA PIL), с растяжкой от вдоха."""
    x0, y0, x1, y1 = win
    W, H = round((x1 - x0) * scale), round((y1 - y0) * scale)
    out = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    b = max(-1.6, min(1.6, breath))
    k = NECK_RISE * b / (SIT_FLOOR - SIT_NECK)
    bx0, by0, bx1, by1 = SIT_BOX
    cx = (bx0 + bx1) / 2
    sx, sy = 1 + 0.25 * k, 1 + k
    nx0 = cx + (bx0 - cx) * sx
    nx1 = cx + (bx1 - cx) * sx
    ny0 = SIT_FLOOR + (by0 - SIT_FLOOR) * sy
    ny1 = SIT_FLOOR + (by1 - SIT_FLOOR) * sy
    body = baby_body(hero)
    pw, ph = round((nx1 - nx0) * scale), round((ny1 - ny0) * scale)
    body = body.resize((pw, ph), Image.LANCZOS)
    return _paste(out, body, round((nx0 - x0) * scale), round((ny0 - y0) * scale))


def _paste(dst, src, x, y):
    tmp = Image.new('RGBA', dst.size, (0, 0, 0, 0))
    tmp.paste(src, (x, y), src)
    dst.alpha_composite(tmp)
    return dst


def frame(rig, hero, key, t, scale=1.0, win=None, ss=2):
    """Кадр (PIL RGB) окна win (по умолчанию — окно случая) и сила клипа."""
    tile, clip, loop, sit, quiet, edges, spots, heroes = CASES[key]
    win = win or WIN['sit' if sit else 'stand']
    st, w = frame_state(rig, key, t)
    view = render.View.window(*win, scale)
    img = render.render(rig, st=st, view=view, ss=ss)
    rgba = Image.fromarray((np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8), 'RGBA')
    canvas = Image.new('RGBA', rgba.size, BG + (255,))
    if sit:
        canvas.alpha_composite(compose_body(hero, breath_value(rig, st), win, scale))
    canvas.alpha_composite(rgba)
    return canvas.convert('RGB'), w


def font(size):
    return ImageFont.truetype(FONT, size)


def mark(img, win, scale, spots, hero, color=(220, 30, 30)):
    d = ImageDraw.Draw(img)
    x0, y0 = win[0], win[1]
    for s in spots:
        cx, cy, r = SPOTS[hero][s]
        X, Y, R = (cx - x0) * scale, (cy - y0) * scale, r * scale
        d.ellipse((X - R, Y - R, X + R, Y + R), outline=color, width=max(2, round(3 * scale)))
    return img


def sheet(project, hero, out, keys=None, step=0.1, scale=0.42, cols=8):
    rig = render.load(project)
    os.makedirs(out, exist_ok=True)
    for key in keys or [k for k, c in CASES.items() if hero in c[7]]:
        tile, clip, loop, sit, quiet, edges, spots, heroes = CASES[key]
        times, dur = case_times(rig, key, step if clip else 0.2)
        thumbs = []
        for t in times:
            img, w = frame(rig, hero, key, t, scale)
            mark(img, WIN['sit' if sit else 'stand'], scale, spots, hero)
            d = ImageDraw.Draw(img)
            d.text((6, 4), f'{t:.2f} с', fill=(20, 20, 20), font=font(15))
            if clip:
                d.text((6, 22), f'сила {w:.2f}', fill=(60, 60, 60), font=font(12))
            thumbs.append(img)
        tw, th = thumbs[0].size
        rows = math.ceil(len(thumbs) / cols)
        page = Image.new('RGB', (cols * tw + (cols + 1) * 4, rows * th + (rows + 1) * 4 + 40), (250, 248, 245))
        ImageDraw.Draw(page).text((8, 8), f'{tile} — {hero}  ({os.path.basename(out)})', fill=(0, 0, 0), font=font(22))
        for i, im in enumerate(thumbs):
            page.paste(im, (4 + (i % cols) * (tw + 4), 44 + (i // cols) * (th + 4)))
        path = os.path.join(out, f'{key}_{hero}.jpg')
        page.save(path, quality=80)
        print(path, len(thumbs), 'кадров')


def key_times(rig, key, n=4):
    """Крайние кадры: где кадр дальше всего от покоя в окне (по разнице)."""
    tile, clip, loop, sit, quiet, edges, spots, heroes = CASES[key]
    times, dur = case_times(rig, key, 0.1)
    st0, _ = frame_state(rig, key, 0.0)
    scores = []
    for t in times:
        st, w = frame_state(rig, key, t)
        # смещение костей головы и груди относительно начала — мера «крайности»
        sc = 0.0
        for bone in ('b_head', 'b_chest', 'b_face', 'b_clav_l', 'b_clav_r', 'b_hand_l', 'b_hand_r', 'b_hood_sl', 'b_hood_sr'):
            try:
                a = render.bone_world(rig, bone, st=st)[2]
                b = render.bone_world(rig, bone, st=st0)[2]
            except KeyError:
                continue
            sc += math.hypot(a[0] - b[0], a[1] - b[1])
        scores.append((sc, t))
    best = []
    for sc, t in sorted(scores, reverse=True):
        if all(abs(t - b) >= 0.35 for b in best):
            best.append(t)
        if len(best) >= n:
            break
    return sorted(best)


def pair(before, after, hero, out, keys=None, scale=2.2):
    """Пары «было | стало» одного кадра: крупные планы обведённых мест."""
    rb, ra = render.load(before), render.load(after)
    os.makedirs(out, exist_ok=True)
    for key in keys or [k for k, c in CASES.items() if hero in c[7]]:
        tile, clip, loop, sit, quiet, edges, spots, heroes = CASES[key]
        times = key_times(ra, key)
        zooms = [z for z in ZOOMS[hero] if (z.startswith('лапа') and any(s.startswith('paw') for s in spots))
                 or (not z.startswith('лапа'))]
        cells = []
        for t in times:
            row = []
            for zname in zooms:
                win = ZOOMS[hero][zname]
                set_body(hero, base_body(hero))
                a, _ = frame(rb, hero, key, t, scale, win=win)
                set_body(hero)
                b, _ = frame(ra, hero, key, t, scale, win=win)
                row.append((zname, a, b))
            cells.append((t, row))
        zw, zh = cells[0][1][0][1].size
        cw = 2 * zw + 6
        W = 110 + len(zooms) * (cw + 14)
        H = 60 + len(cells) * (zh + 34)
        page = Image.new('RGB', (W, H), (250, 248, 245))
        d = ImageDraw.Draw(page)
        d.text((8, 8), f'{tile} — {hero}: было | стало (тот же кадр)', fill=(0, 0, 0), font=font(24))
        for r, (t, row) in enumerate(cells):
            y = 60 + r * (zh + 34)
            d.text((8, y + zh // 2), f'{t:.2f} с', fill=(0, 0, 0), font=font(20))
            for c, (zname, a, b) in enumerate(row):
                x = 110 + c * (cw + 14)
                d.text((x, y - 2), zname, fill=(80, 80, 80), font=font(15))
                page.paste(a, (x, y + 18))
                page.paste(b, (x + zw + 6, y + 18))
                d.text((x + 4, y + 20), 'было', fill=(200, 0, 0), font=font(14))
                d.text((x + zw + 10, y + 20), 'стало', fill=(0, 130, 0), font=font(14))
        path = os.path.join(out, f'pair_{key}_{hero}.jpg')
        page.save(path, quality=90)
        print(path, times)


# Все 32 плитки ленты (номера с 11.12, `emotionStripNumber`): клип или петля.
# 11 «Гладим» — скрипт приложения, вместо него лицо «гладят» (`pet_face`);
# 31, 32 — реакции характера (обычный характер — активный)
TILES = [(1, 'emo_smile'), (2, 'emo_laugh'), (3, 'emo_surprised'), (4, 'emo_sad'), (5, 'emo_chew'),
         (6, 'emo_lick'), (7, 'emo_yawn'), (8, 'emo_sleepy'), (9, 'emo_upset'), (10, 'emo_love'),
         (11, 'pet_face'), (12, 'act_pet_b'), (13, 'mood_happy'), (14, 'mood_sad'), (15, 'mood_hungry'),
         (16, 'mood_sleepy'), (17, 'mood_dirty'), (18, 'mood_normal'), (19, 'idle_bonus_1'), (20, 'idle_bonus_2'),
         (21, 'idle_bonus_3'), (22, 'idle_bonus_4'), (23, 'idle_bonus_5'), (24, 'idle_bonus_6'),
         (25, 'idle_trait_active'), (26, 'idle_trait_curious'), (27, 'idle_trait_affectionate'),
         (28, 'idle_trait_calm'), (29, 'idle_trait_independent'), (30, 'idle_trait_reserved'),
         (31, 'reaction_trait_active_touch'), (32, 'reaction_trait_active_treat')]
CHIN_WIN = {'boy': (395, 470, 640, 600), 'girl': (395, 470, 640, 600)}


def tile_case(rig, clip, sit):
    """Случай для плитки: клип поверх обычной петли или петля сама."""
    loop = clip.startswith(('mood_', 'idle_trait_'))
    key = f'tile_{clip}_{int(sit)}'
    CASES[key] = (clip, None if loop else clip, clip if loop else 'mood_normal', sit, False,
                  (0.35, 0.35), ('collar',), ('boy', 'girl'))
    return key


def chin(before, after, hero, out, sit, n=6):
    """Подбородок во всех 32 плитках: кадр, где он дальше всего от покоя
    (из n кадров клипа), было | стало."""
    rb, ra = render.load(before), render.load(after)
    win = CHIN_WIN[hero]
    cells = []
    for num, clip in TILES:
        if clip not in ra.anims:
            continue
        key = tile_case(ra, clip, sit)
        times, dur = case_times(ra, key, 0.1)
        pick = [times[int(i)] for i in np.linspace(1, len(times) - 2, n)]
        set_body(hero)
        ref, _ = frame(ra, hero, key, 0.0, 1.0, win=win, ss=1)
        ref = np.asarray(ref, np.float64)
        best = max(pick, key=lambda t: np.abs(np.asarray(frame(ra, hero, key, t, 1.0, win=win, ss=1)[0],
                                                          np.float64) - ref).mean())
        set_body(hero, base_body(hero))
        a, _ = frame(rb, hero, key, best, 1.6, win=win)
        set_body(hero)
        b, _ = frame(ra, hero, key, best, 1.6, win=win)
        cells.append((num, best, a, b))
    zw, zh = cells[0][2].size
    cw, cols = 2 * zw + 4, 4
    rows = math.ceil(len(cells) / cols)
    page = Image.new('RGB', (cols * (cw + 12) + 12, rows * (zh + 30) + 50), (250, 248, 245))
    d = ImageDraw.Draw(page)
    d.text((10, 10), f'Подбородок, 32 плитки — {hero}, {"сидя" if sit else "стоя"}: было | стало',
           fill=(0, 0, 0), font=font(24))
    for i, (num, t, a, b) in enumerate(cells):
        x, y = 12 + (i % cols) * (cw + 12), 50 + (i // cols) * (zh + 30)
        d.text((x, y), f'{num}  ({t:.1f} с)', fill=(60, 60, 60), font=font(16))
        page.paste(a, (x, y + 20))
        page.paste(b, (x + zw + 4, y + 20))
    path = os.path.join(out, f'chin_{hero}_{"sit" if sit else "stand"}.jpg')
    page.save(path, quality=90)
    print(path, len(cells), 'плиток')


def main(argv):
    if '--body' in argv:
        i = argv.index('--body')
        set_body(argv[2], argv[i + 1])
        argv = argv[:i] + argv[i + 2:]
    if argv[0] == 'sheet':
        project, hero, out = argv[1:4]
        sheet(project, hero, out, argv[4:] or None)
    elif argv[0] == 'pair':
        before, after, hero, out = argv[1:5]
        pair(before, after, hero, out, argv[5:] or None)
    elif argv[0] == 'chin':
        before, after, hero, out = argv[1:5]
        for sit in (False, True):
            chin(before, after, hero, out, sit)
    else:
        raise SystemExit(__doc__)


if __name__ == '__main__':
    main(sys.argv[1:])
