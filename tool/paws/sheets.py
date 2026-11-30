"""Листы развёртки и крупные планы рук (`docs/paws/plan.md`, разд. 8, п. 1–2)
на питоновском рендере — синтетический подъём, как в проверках сборки
(мальчик, вариант А).

    python3 tool/paws/sheets.py <проект RML> <папка> [--thetas 0,8,15]

- `sweep_<l|r|lr>_<red|magenta>.png` — θ = 0, 8, 15, 22, 30, 42, 55, 67, 80, 90,
  100, 105, 110°, каждая сторона и обе сразу, фон красный и пурпурный;
- `crops/<сторона>_<θ>_<место>.png` — ×3 крупно, слева красный фон, справа
  пурпурный: воротник слева / посередине / справа, подмышка и бок, шапка
  плеча и кромка капюшона, манжета. Окна шапки и манжеты едут с рукой (ось и
  манжета в кадре), подмышки — у угла P.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import checks as C  # noqa: E402
import render as R  # noqa: E402

BG = {'red': '#ff0000', 'magenta': '#ff00ff'}
SHEET_WIN = (150, 140, 880, 1000)          # ед. артборда
# крупные планы (окно ед. артборда); центр плеча и подмышки — от оси / угла P
CROP = 3.0


def crop_windows(g, s, rig=None, st=None):
    """Окна крупных планов стороны s; с rig/st — ось и манжета там, где они в
    кадре (кость `b_arm_<s>1`)."""
    ax, ay = g['axis'][s]
    px, py = g['P'][s]
    cx, cy = (np.mean([p[0] for p in g['cuff'][s]['edge']]), np.mean([p[1] for p in g['cuff'][s]['edge']]))
    if rig is not None:
        T = R.mmul(R.bone_world(rig, f'b_arm_{s}1', st)[0], R.minv(R.bone_world(rig, f'b_arm_{s}1', R.State(rig))[0]))
        (ax, ay), (cx, cy) = R.mapply(T, np.array([[ax, ay], [cx, cy]]))
    return {f'shoulder_{s}': (ax - 45, ay - 55, ax + 45, ay + 25),
            f'armpit_{s}': (px - 40, py - 50, px + 40, py + 40),
            f'cuff_{s}': (cx - 45, cy - 45, cx + 45, cy + 45)}


COLLAR = {'collar_l': (330, 480, 420, 580), 'collar_m': (467, 500, 567, 590), 'collar_r': (610, 480, 700, 580)}


def label(img, text):
    im = Image.fromarray(img)
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, 8 * len(text) + 8, 16], fill=(0, 0, 0))
    d.text((4, 2), text, fill=(255, 255, 255))
    return np.asarray(im)


def to8(img):
    return (np.clip(img[..., :3], 0, 1) * 255 + 0.5).astype(np.uint8)


def sheets(project, out, thetas=C.SHEET_THETAS, crops=True, sides=('l', 'r', 'lr'), scale=0.5, places=None):
    rig = R.load(project)
    g = C.GEOM['boy']
    os.makedirs(out, exist_ok=True)
    if crops:
        os.makedirs(os.path.join(out, 'crops'), exist_ok=True)
    for s in sides:
        rows = {bg: [] for bg in BG}
        for th in thetas:
            pose = C.raise_pose_keys(rig, s, th)
            st = C.frame_state(rig, dict(pose=pose))
            pm = R.render(rig, st=st, view=R.View.window(*SHEET_WIN, scale), premultiplied=True, ss=2)
            for bg, col in BG.items():
                c = np.array(R._bg(col))
                rows[bg].append(label(to8(pm[..., :3] + c * (1 - pm[..., 3:4])), f'{s} {th}'))
            if crops:
                wins = dict(COLLAR)
                for side in ('l', 'r'):
                    wins.update(crop_windows(g, side, rig, st))
                for name, w in wins.items():
                    side = name[-1]
                    if s != 'lr' and side in 'lr' and side != s and not name.startswith('collar'):
                        continue
                    if places and not any(name.startswith(p) for p in places):
                        continue
                    pmc = R.render(rig, st=st, view=R.View.window(*w, CROP), premultiplied=True, ss=2)
                    pair = []
                    for bg in ('red', 'magenta'):
                        c = np.array(R._bg(BG[bg]))
                        pair.append(label(to8(pmc[..., :3] + c * (1 - pmc[..., 3:4])), f'{s} {th} {name} {bg}'))
                    Image.fromarray(np.hstack(pair)).save(os.path.join(out, 'crops', f'{s}_{th:03d}_{name}.png'))
        for bg, imgs in rows.items():
            n = len(imgs)
            cols = 7
            h, w = imgs[0].shape[:2]
            sheet = np.zeros((h * ((n + cols - 1) // cols), w * cols, 3), np.uint8)
            for i, im in enumerate(imgs):
                sheet[(i // cols) * h:(i // cols + 1) * h, (i % cols) * w:(i % cols + 1) * w] = im
            Image.fromarray(sheet).save(os.path.join(out, f'sweep_{s}_{bg}.png'))


if __name__ == '__main__':
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    th = C.SHEET_THETAS
    if '--thetas' in sys.argv:
        th = [int(v) for v in sys.argv[sys.argv.index('--thetas') + 1].split(',')]
        args = [a for a in args if not a[0].isdigit()]
    places = sys.argv[sys.argv.index('--places') + 1].split(',') if '--places' in sys.argv else None
    if places:
        args = [a for a in args if a != ','.join(places)]
    sheets(args[0], args[1], th, crops='--nocrops' not in sys.argv, places=places)
