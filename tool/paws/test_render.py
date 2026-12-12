"""Проверка питоновского рендера рига (`tool/paws/render.py`).

    PYTHONHASHSEED=0 python3 tool/paws/test_render.py [--boy ПРОЕКТ] [--girl ПРОЕКТ]
        [--out ПАПКА] [--no-cli] [--app ПАПКА_КАДРОВ]

ПРОЕКТ — RML-проект сборки (по умолчанию свежие сборки v3 / girl_v2 во
временной папке, `render.find_project`). Отчёт `report.json` и карты разницы —
в ПАПКЕ (по умолчанию `<tmp>/paws_render_test`). Код выхода 1, если что-то не
прошло.

Что проверяется:
1. `identity` — холст слоёв, поза привязки: внутри покрытия сетки каждая
   картинка рисуется ровно своей текстурой (≤ 1/255), картинки без сетки
   (лапы, стопы, подкладка) — вся текстура; два прогона совпадают.
2. `helpers` — ключи (hold / linear / cubic, петля), ключ вершины (24/25),
   растяжение в покое = 1, θ из `arm_pose`, закрытие и щели на синтетике.
3. `cli_bind` — поза привязки против `rive --screenshot` (`preview.py bind`):
   разница по слоям (пиксель принадлежит верхнему слою с α > 0,5). CLI 1.1.1
   не рисует картинки без сетки (лапы, стопы, бусины) и векторный шов рта —
   они в таблице помечены и не оцениваются.
4. `cli_arm40` — левая рука +40° (ключ `e_arm_l1`) против CLI с временным
   клипом. Чтобы CLI нарисовал лапы и стопы, им подставляется сетка-квадрат,
   а все кости сдвигаются на 1e-5 рад: CLI 1.1.1 пересчитывает цепочки с
   `TransformConstraint`, только если их кости ключованы. Рукав и лапа —
   средняя разница ≤ 2/255; контур рукава — лучший сдвиг (поиск ±1,5 px,
   шаг 0,1) не дальше 0,5 px.
5. `cli_anim` — кадр 100 `idle_life` против CLI (кадр `preview.py` n — это
   n/60 с клипа): разница ≤ 2/255 и меньше, чем у соседних кадров.
6. `app` (если дана папка кадров стенда, например
   `…/paws/impl/ref_31e1897/boy/idle`) — кадр приложения: подбирается фаза
   `idle_life` (×1,2, характер `active`) + `idle_trait_active`, отчёт о разнице
   тела и головы. Только отчёт: приложение добавляет пружины и свою логику.
"""
import argparse
import json
import math
import os
import shutil
import subprocess
import sys
import tempfile
import time
import xml.etree.ElementTree as ET

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
import render as R  # noqa: E402

PREVIEW = os.path.join(ROOT, 'tool', 'rive', 'preview.py')
BG = (29, 29, 29)            # фон снимка CLI
QUAD = 'AAECAAID'            # треугольники 0,1,2 и 0,2,3
NOT_IN_CLI = ('paw_left_img', 'paw_right_img', 'foot_left_img', 'foot_right_img', 'gaze_bead_l_img',
              'gaze_bead_r_img', 'face_seam_nose', 'face_seam_legs')


# --- CLI ------------------------------------------------------------------------
def _stage_project(project, work):
    proj = os.path.join(work, 'bear')
    os.mkdir(proj)
    for n in os.listdir(project):
        if n not in ('build', 'scene.rml'):
            os.symlink(os.path.join(project, n), os.path.join(proj, n))
    return proj


def meshify(proj, ab, root):
    """Картинкам без сетки — несвязанная сетка-квадрат во всю текстуру."""
    files = {a.get('id'): a.get('file') for a in root.iter('ImageAsset')}
    n = 0
    for img in ab.iter('Image'):
        if img.find('Mesh') is not None:
            continue
        w, h = Image.open(os.path.join(proj, files[img.get('assetId')])).size
        ox, oy = float(img.get('originX', 0.5)), float(img.get('originY', 0.5))
        mesh = ET.Element('Mesh', {'triangleIndexBytes': QUAD, 'name': 'Mesh'})
        for x, y, u, v in ((0, 0, 0, 0), (w, 0, 1, 0), (w, h, 1, 1), (0, h, 0, 1)):
            ET.SubElement(mesh, 'ContourMeshVertex', {'x': repr(x - w * ox), 'y': repr(y - h * oy),
                                                      'u': repr(float(u)), 'v': repr(float(v))})
        img.insert(0, mesh)
        n += 1
    return n


def cli_shot(project, out_png, clip='bind', frame=0, alone=True, keys=None, mesh_all=False):
    """Снимок `rive --screenshot` через `preview.py`. keys — [(id, ключ, значение)]
    для временного однокадрового клипа `test_pose`."""
    project = os.path.abspath(project)
    work = tempfile.mkdtemp(prefix='cli_', dir=os.path.dirname(os.path.abspath(out_png)))
    try:
        proj = project
        if keys is not None or mesh_all:
            proj = _stage_project(project, work)
            tree = ET.parse(os.path.join(project, 'scene.rml'))
            root = tree.getroot()
            ab = root.find('Artboard')
            if mesh_all:
                meshify(proj, ab, root)
            if keys is not None:
                an = ET.SubElement(ab, 'LinearAnimation', {'duration': '60', 'loopValue': '0',
                                                           'name': 'test_pose'})
                for oid, pk, val in keys:
                    ko = ET.SubElement(an, 'KeyedObject', {'objectId': oid})
                    kp = ET.SubElement(ko, 'KeyedProperty', {'propertyKey': str(pk)})
                    ET.SubElement(kp, 'KeyFrameDouble', {'value': repr(float(val)), 'frame': '0',
                                                         'interpolationType': 'hold'})
                clip, frame = 'test_pose', 0
            tree.write(os.path.join(proj, 'scene.rml'), encoding='unicode')
        shots = os.path.join(work, 'shots')
        cmd = [sys.executable, PREVIEW, proj, clip, str(frame), shots] + (['--alone'] if alone else [])
        subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        shutil.copy(os.path.join(shots, f'{clip}_{frame}.png'), out_png)
    finally:
        shutil.rmtree(work, ignore_errors=True)
    return np.asarray(Image.open(out_png).convert('RGB')).astype(np.float32) / 255


# --- сравнение --------------------------------------------------------------------
def per_layer(rig, st, ref, skip=()):
    """Разница кадра рендера (артборд 1024, фон CLI) с `ref` по слоям."""
    img = R.render(rig, st=st, view='artboard', bg=BG)[..., :3]
    owner = np.full(img.shape[:2], -1, np.int32)
    names = []
    for cid in reversed(R.load(rig).draw_order):      # сверху вниз
        if st.opacity(cid) <= 0:
            continue
        a = R.render(rig, only=[cid], premultiplied=True, st=st, view='artboard')[..., 3]
        m = (owner < 0) & (a > 0.5)
        if m.any():
            owner[m] = len(names)
            names.append(rig.comps[cid].name)
    d = np.abs(img - ref) * 255
    rows = []
    for i, n in enumerate(names):
        m = owner == i
        dd = d[m]
        rows.append(dict(layer=n, px=int(m.sum()), mean=round(float(dd.mean()), 3),
                         p95=round(float(np.percentile(dd.max(-1), 95)), 2), in_cli=n not in skip))
    return img, d, rows


def best_shift(a, b, mask, rng=1.5, step=0.1):
    """Сдвиг a (dx, dy, px), при котором a ближе всего к b в маске."""
    from scipy import ndimage
    ys, xs = np.nonzero(mask)
    y0, y1, x0, x1 = ys.min() - 3, ys.max() + 4, xs.min() - 3, xs.max() + 4
    A, B, M = a[y0:y1, x0:x1], b[y0:y1, x0:x1], mask[y0:y1, x0:x1]
    e0 = float(np.abs(A - B)[M].mean() * 255)
    best = (e0, 0.0, 0.0)
    for dy in np.arange(-rng, rng + 1e-9, step):
        for dx in np.arange(-rng, rng + 1e-9, step):
            S = np.stack([ndimage.shift(A[..., k], (dy, dx), order=1, mode='nearest') for k in range(3)], -1)
            e = float(np.abs(S - B)[M].mean() * 255)
            if e < best[0] - 1e-6:
                best = (e, float(dx), float(dy))
    return e0, best


def save_diff(path, d, k=4):
    Image.fromarray(np.clip(d.max(-1) * k, 0, 255).astype(np.uint8)).save(path)


# --- проверки ------------------------------------------------------------------------
class Checks:
    def __init__(self, out):
        self.out = out
        self.items = []

    def add(self, name, ok, detail, **data):
        self.items.append(dict(name=name, passed=bool(ok), detail=detail, **data))
        print(f'[{"ок" if ok else "НЕТ"}] {name}: {detail}', flush=True)


def check_identity(C, bear, rig):
    st = R.State(rig)
    v = R.View.canvas(rig)
    worst, rows = 0.0, []
    for cid in reversed(rig.draw_order):
        c = rig.comps[cid]
        if c.tag != 'Image' or st.opacity(cid) <= 0:
            continue
        tex = rig.texture(cid).astype(np.float32) / 255
        if tex.shape[:2] != (v.h, v.w):
            continue                                  # бусины: своя маленькая текстура
        pm = np.concatenate([tex[..., :3] * tex[..., 3:4], tex[..., 3:4]], -1)
        img = R.render(rig, only=[cid], premultiplied=True, st=st)
        if rig.meshes.get(cid) is None:
            inside = np.ones((v.h, v.w), bool)
        else:
            inside = R.coverage(rig, cid, st=st) >= 0
        d = (np.abs(img - pm) * 255).max(-1)[inside]
        worst = max(worst, float(d.max()))
        rows.append(dict(layer=c.name, max=round(float(d.max()), 4), mesh=rig.meshes.get(cid) is not None))
    a = R.render(rig)
    b = R.render(rig)
    same = bool(np.array_equal(a, b))
    C.add(f'{bear}: identity', worst <= 1.0 and same,
          f'поза привязки на холсте = текстуры слоёв, наибольшая разница {worst:.3f}/255 '
          f'({len(rows)} слоёв); повтор кадра {"совпал" if same else "НЕ совпал"}', rows=rows)


def check_helpers(C, rig):
    ok, notes = True, []
    # ключи
    F = [(0.0, 1.0, 1, None), (1.0, 3.0, 2, (0.42, 0.0, 0.58, 1.0)), (2.0, 5.0, 0, None), (3.0, 9.0, 1, None)]
    vals = [R.key_value(F, t) for t in (-1, 0, 0.5, 1.0, 1.5, 2.0, 2.5, 3.0, 4.0)]
    want = [1, 1, 2, 3, 4, 5, 5, 9, 9]
    if not np.allclose(vals, want, atol=1e-9):
        ok = False
        notes.append(f'ключи {vals} ≠ {want}')
    e = R.cubic_ease(0.42, 0.0, 0.58, 1.0, 0.25)
    if abs(e - 0.129161) > 1e-4:                      # CSS ease-in-out в 0,25
        ok = False
        notes.append(f'cubic(0.25)={e:.6f}')
    an = rig.anims['idle_life']
    if abs(R.anim_time(an, time=an.duration / an.fps + 0.5) - 0.5) > 1e-9:
        ok = False
        notes.append('петля')
    # ключ вершины 24/25: временный клип на вершину рукава
    cid = rig.find('sleeve_left_img')
    m = rig.meshes[cid]
    i = len(m.vids) // 2
    vid = m.vids[i]
    fake = R.Anim()
    fake.name, fake.fps, fake.duration, fake.loop, fake.speed, fake.work = '_vkey', 60.0, 60.0, 0, 1.0, None
    fake.keys = [(vid, 24, [(0.0, float(m.xy[i, 0]) + 10.0, 0, None)])]
    rig.anims['_vkey'] = fake
    try:
        p0 = R.vertices(rig, 'sleeve_left_img')
        p1 = R.vertices(rig, 'sleeve_left_img', animation='_vkey')
    finally:
        del rig.anims['_vkey']
    moved = np.flatnonzero(np.abs(p1 - p0).max(1) > 1e-9)
    sk = m.skin
    want_dx = 10.0 * math.hypot(sk[0], sk[1])        # 10 единиц картинки в покое → мир через Skin
    if list(moved) != [i] or abs(np.hypot(*(p1[i] - p0[i])) - want_dx) > 1e-6:
        ok = False
        notes.append(f'ключ вершины: сдвинуты {moved[:5]}')
    # растяжение в покое
    s1, s2, _, _ = R.stretch(rig, 'shirt_img')
    dev = float(np.nanmax(np.abs(np.r_[s1, s2] - 1)))
    if dev > 1e-5:
        ok = False
        notes.append(f'растяжение в покое {dev:.2e}')
    # θ
    for side in 'lr':
        th = R.theta(rig, side, pose=R.arm_pose(side, 37.0))
        if abs(th - 37.0) > 1e-9:
            ok = False
            notes.append(f'θ_{side}={th}')
    # закрытие и щели: кольцо с прорезью 6 px
    yy, xx = np.mgrid[0:120, 0:120]
    r = np.hypot(xx - 60, yy - 60)
    ring = ((r > 20) & (r < 45)).astype(np.float32)
    ring[55:61, 60:120] = 0
    h = R.holes(ring, 10)
    if not (h[55:61, 84:102].all() and not h[r < 18].any() and not h[r > 47].any()):
        ok = False
        notes.append('щели')
    C.add('helpers', ok, 'ключи, cubic, петля, ключ вершины, растяжение, θ, щели' + (': ' + '; '.join(notes)
                                                                                    if notes else ' — верно'))


def check_cli_bind(C, bear, rig, out):
    ref = cli_shot(rig.project, os.path.join(out, f'{bear}_cli_bind.png'))
    img, d, rows = per_layer(rig, R.State(rig), ref, skip=NOT_IN_CLI)
    save_diff(os.path.join(out, f'{bear}_cli_bind_diff_x4.png'), d)
    R.save_png(os.path.join(out, f'{bear}_mine_bind.png'), np.concatenate([img, np.ones_like(img[..., :1])], -1))
    drawn = [r for r in rows if r['in_cli']]
    worst = max(r['mean'] for r in drawn)
    tot = sum(r['mean'] * r['px'] for r in drawn) / sum(r['px'] for r in drawn)
    C.add(f'{bear}: cli_bind', worst <= 3.0,
          f'слои с сеткой против rive --screenshot: средняя {tot:.2f}/255, худший слой {worst:.2f}; '
          f'CLI не рисует: {", ".join(r["layer"] for r in rows if not r["in_cli"])}', rows=rows)


def check_cli_arm40(C, bear, rig, out):
    from scipy import ndimage
    e_arm = rig.find('e_arm_l1')
    keys, pose = [], {}
    for cid, c in rig.comps.items():
        if c.tag in ('Bone', 'RootBone'):
            d = 1e-5 + (math.radians(40) if cid == e_arm else 0.0)
            keys.append((cid, 15, c.a.get('rotation', 0.0) + d))
            pose[cid] = {'drot': d}
    ref = cli_shot(rig.project, os.path.join(out, f'{bear}_cli_arm40.png'), keys=keys, mesh_all=True)
    st = R.State(rig, pose=pose)
    skip = ('gaze_bead_l_img', 'gaze_bead_r_img', 'face_seam_nose', 'face_seam_legs')
    img, d, rows = per_layer(rig, st, ref, skip=skip)
    save_diff(os.path.join(out, f'{bear}_cli_arm40_diff_x4.png'), d)
    R.save_png(os.path.join(out, f'{bear}_mine_arm40.png'), np.concatenate([img, np.ones_like(img[..., :1])], -1))
    arm = R.render(rig, st=st, view='artboard', only=['sleeve_left_img', 'paw_left_img'], premultiplied=True)[..., 3]
    region = ndimage.binary_dilation(arm > 0.02, iterations=2)
    mean_arm = float(d[region].mean())
    sl = R.render(rig, st=st, view='artboard', only=['sleeve_left_img'], premultiplied=True)[..., 3]
    band = ndimage.binary_dilation((sl > 0.05) & (sl < 0.95), iterations=2)
    e0, (eb, dx, dy) = best_shift(img, ref, band)
    shift = math.hypot(dx, dy)
    ok = mean_arm <= 2.0 and shift <= 0.5 and e0 - eb < 0.3
    C.add(f'{bear}: cli_arm40', ok,
          f'рука +40°: рукав и лапа — средняя {mean_arm:.2f}/255 ({int(region.sum())} px); контур рукава — '
          f'лучший сдвиг ({dx:+.1f}, {dy:+.1f}) px, разница {e0:.2f} → {eb:.2f}', rows=rows,
          arm_mean=mean_arm, contour_shift=[dx, dy])


def check_cli_anim(C, bear, rig, out, clip='idle_life', frame=100):
    ref = cli_shot(rig.project, os.path.join(out, f'{bear}_cli_{clip}_{frame}.png'), clip=clip, frame=frame)
    from scipy import ndimage
    errs = {}
    for off in (-1, 0, 1):
        st = R.state(rig, animation=clip, frame=frame + off)
        img = R.render(rig, st=st, view='artboard', bg=BG)[..., :3]
        excl = R.render(rig, st=st, view='artboard', premultiplied=True,
                        only=[n for n in NOT_IN_CLI if n in rig.by_name])[..., 3]
        vis = R.render(rig, st=st, view='artboard', premultiplied=True, hide=NOT_IN_CLI)[..., 3]
        m = (excl < 0.01) & ndimage.binary_dilation(vis > 0.01, iterations=2)
        errs[off] = float((np.abs(img - ref) * 255)[m].mean())
    ok = errs[0] <= 2.0 and errs[0] < min(errs[-1], errs[1])
    C.add(f'{bear}: cli_anim', ok,
          f'{clip} кадр {frame}: разница {errs[0]:.2f}/255 (кадры {frame - 1} / {frame + 1}: '
          f'{errs[-1]:.2f} / {errs[1]:.2f})', errs=errs)


def check_app(C, bear, rig, frames, out):
    """Кадр приложения: подбор фазы покоя и отчёт (без порога)."""
    meta = json.load(open(os.path.join(frames, 'meta.json')))
    k = meta['artboard_to_frame_px']
    W, H = meta['frame_px']
    view = R.View((k['k'], 0, 0, k['k'], k['ox'], k['oy']), W, H)
    app = np.asarray(Image.open(os.path.join(frames, meta['frames'][0]['file'])).convert('RGB')).astype(np.float32) / 255
    body = ['shirt_img', 'shorts_img']
    best = None
    for f in range(0, 720, 6):
        st = R.state(rig, animation=[('idle_life', f / 60), ('idle_trait_active', f / 60 / 1.2)])
        img = R.render(rig, st=st, view=view, only=body, premultiplied=True)
        full = R.render(rig, st=st, view=view, hide=body, premultiplied=True)[..., 3]
        m = (img[..., 3] > 0.999) & (full < 0.001)
        e = float(np.abs(img[..., :3] - app)[m].mean() * 255)
        if best is None or e < best[0]:
            best = (e, f)
    e, f = best
    st = R.state(rig, animation=[('idle_life', f / 60), ('idle_trait_active', f / 60 / 1.2)])
    img = R.render(rig, st=st, view=view, premultiplied=True)
    over = img[..., :3] + app * (1 - img[..., 3:4])
    Image.fromarray(np.clip(np.concatenate([over, app], 1) * 255, 0, 255).astype(np.uint8)).save(
        os.path.join(out, f'{bear}_app_vs_mine.png'))
    C.add(f'{bear}: app', True, f'кадр приложения: тело (кофта, шорты, без перекрытий) — разница {e:.2f}/255 '
          f'при idle_life кадр {f}; голова и лапы — с пружинами и логикой приложения, только показ',
          body_err=e, frame=f)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--boy', default=None)
    ap.add_argument('--girl', default=None)
    ap.add_argument('--out', default=os.path.join(tempfile.gettempdir(), 'paws_render_test'))
    ap.add_argument('--no-cli', action='store_true')
    ap.add_argument('--app', default=None, help='папка кадров стенда (мальчик, покой)')
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)
    C = Checks(a.out)
    t0 = time.time()
    for bear, path in (('boy', a.boy or R.find_project('boy')), ('girl', a.girl or R.find_project('girl'))):
        rig = R.load(path)
        print(f'— {bear}: {rig.project}', flush=True)
        check_identity(C, bear, rig)
        if bear == 'boy':
            check_helpers(C, rig)
        if not a.no_cli:
            check_cli_bind(C, bear, rig, a.out)
            check_cli_arm40(C, bear, rig, a.out)
            if bear == 'boy':
                check_cli_anim(C, bear, rig, a.out)
        if a.app and bear == 'boy':
            check_app(C, bear, rig, a.app, a.out)
    with open(os.path.join(a.out, 'report.json'), 'w', encoding='utf-8') as fh:
        json.dump(dict(checks=C.items, seconds=round(time.time() - t0, 1)), fh, ensure_ascii=False, indent=1)
    bad = [c['name'] for c in C.items if not c['passed']]
    print(f'итог: {len(C.items) - len(bad)} из {len(C.items)} прошли за {time.time() - t0:.0f} с; отчёт '
          f'{os.path.join(a.out, "report.json")}' + (f'; НЕ прошли: {", ".join(bad)}' if bad else ''))
    sys.exit(1 if bad else 0)


if __name__ == '__main__':
    main()
