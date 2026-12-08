"""Проверка ушей мальчика v4 (заказчик 08.12, `boy_ears.py`) на питоновском
рендере рига (`tool/paws/render.py`).

    python3 tool/rive/check_ears.py <проект новой сборки> <проект сборки до замены> [--out папка] [--step 0.1]

Проекты — RML-папки, которые печатает сборка (`face_v2.py`: «проект: …»).

Что проверяется:
- `rest` — поза покоя без ушей у обеих сборок совпадает до 1/255 (всё,
  кроме ушей, прежнее), с ушами отличия — только там, где видно ухо той или
  другой сборки;
- `seam` — стык уха с капюшоном: в каждом клипе, который двигает уши,
  голову или лицо (и в петлях покоя), кадры через `step` с; плюс крайние
  отклонения пружины кончика уха в приложении (±0,3 рад, `_Spring.limit` в
  `rive_bear_trial.dart`) поверх покоя и крайних кадров. В окне вокруг
  каждого уха щель — пиксель с α < 0,5 внутри закрытия силуэта кругом
  4 ед., не дальше 6 ед. и от уха, и от капюшона: между ухом и капюшоном
  не должно просвечивать ничего (рваный край меха снаружи — не стык);
  кадр не прошёл, если щель больше, чем в покое той же сборки, на
  GROW_MAX px (впадины у концов стыка в покое — не щель) и больше, чем
  выросла у прежней сборки в том же кадре.
Падает (код 1), если не прошла любая; отчёт — `report.json`, кадры худших
мест — в папке `--out`.
"""
import json
import math
import os
import sys
import time

import cv2
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(ROOT, 'tool', 'paws'))
import render as R  # noqa: E402

EARS = ['ear_left_img', 'ear_right_img']
# окна вокруг ушей (ед. артборда): ухо, край капюшона и конус рядом
WIN = {'l': (280, 170, 450, 360), 'r': (565, 170, 740, 360)}
SCALE = 2.0
GAP_R = 4.0              # радиус закрытия, ед.
SPRING = 0.3             # предел пружины кончика уха, рад (приложение)
BONES = ('ear_', 'head', 'face', 'hood', 'neck', 'chest')


def _views():
    return {s: R.View.window(*w, SCALE) for s, w in WIN.items()}


HEAD = ['hood_img', 'hood_back_img', 'face_img', 'hood_lining_img']
NEAR = 6.0               # «у стыка»: не дальше 6 ед. и от уха, и от капюшона


def _gaps(rig, st, views):
    """Щели у стыка: внутри закрытия силуэта, α < 0,5, рядом и с ухом, и с
    капюшоном (рваный край меха снаружи уха — не стык)."""
    out = {}
    k = R.disk(NEAR * SCALE)
    for s, v in views.items():
        a = R.render(rig, st=st, view=v, premultiplied=True, vectors=False)[..., 3]
        ear = R.render(rig, st=st, view=v, premultiplied=True, vectors=False,
                       only=[EARS[0] if s == 'l' else EARS[1]])[..., 3] >= 0.5
        head = R.render(rig, st=st, view=v, premultiplied=True, vectors=False, only=HEAD)[..., 3] >= 0.5
        near = (cv2.dilate(ear.astype(np.uint8), k) > 0) & (cv2.dilate(head.astype(np.uint8), k) > 0)
        out[s] = R.holes(a, GAP_R * SCALE, region=near)
    return out


def ear_clips(rig):
    """Клипы, где ключуются кости уха, головы, лица, капюшона."""
    ids = {cid for cid, c in rig.comps.items() if c.name.startswith(tuple('e_' + b for b in BONES))
           or c.name.startswith(BONES)}
    names = []
    for a in rig.anims.values():
        if any(oid in ids for oid, _, _ in a.keys):
            names.append(a.name)
    return sorted(set(names))


def check_rest(new, old):
    a = R.render(old, premultiplied=True, hide=EARS)
    b = R.render(new, premultiplied=True, hide=EARS)
    d0 = np.abs(a - b).max(-1) * 255
    fa = R.render(old, premultiplied=True)
    fb = R.render(new, premultiplied=True)
    ears = (np.abs(fa - a).max(-1) > 0) | (np.abs(fb - b).max(-1) > 0)
    d1 = np.abs(fa - fb).max(-1) * 255
    outside = d1 * ~cv2.dilate(ears.astype(np.uint8), np.ones((3, 3), np.uint8)).astype(bool)
    res = dict(no_ears_max=round(float(d0.max()), 3), no_ears_over_1=int((d0 > 1 + 1e-3).sum()),
               outside_ears_max=round(float(outside.max()), 3), outside_ears_over_1=int((outside > 1 + 1e-3).sum()))
    res['passed'] = res['no_ears_over_1'] == 0 and res['outside_ears_over_1'] == 0
    return res


GROW_MAX = 12            # px окна (ед.² · 4): щель у стыка больше, чем в покое той же сборки


def check_seam(new, old, out, step=0.1):
    """Стык по кадрам: щель у стыка против покоя той же сборки (в покое у
    правого уха есть естественная впадина между конусом капюшона и верхом
    уха — это не щель). Не прошёл кадр, где щель выросла больше GROW_MAX px
    и больше, чем у прежней сборки в том же кадре."""
    views = _views()
    clips = ear_clips(new)
    rest_n = _gaps(new, R.State(new, [('idle_life', 0.0, 1.0)]), views)
    rest_o = _gaps(old, R.State(old, [('idle_life', 0.0, 1.0)]), views)
    base_n = {s: int(m.sum()) for s, m in rest_n.items()}
    base_o = {s: int(m.sum()) for s, m in rest_o.items()}
    recs, fails = [], []
    worst = {}
    n = 0

    def frame(label, st_new, st_old):
        nonlocal n
        n += 1
        g = _gaps(new, st_new, views)
        go = None
        for s, m in g.items():
            grow = int(m.sum()) - base_n[s]
            if grow <= 0:
                continue
            if go is None:
                go = _gaps(old, st_old, views)
            rec = (label, s, grow, int(go[s].sum()) - base_o[s])
            recs.append(rec)
            # не хуже прежнего: впадины у концов стыка (капюшон и ухо
            # расходятся углом наружу) росли и у прежней сборки
            if grow > max(GROW_MAX, rec[3]):
                fails.append(rec)
            if grow > worst.get(s, (0,))[0]:
                worst[s] = (grow, label, st_new, m)

    for name in ['idle_life'] + [c for c in clips if c != 'idle_life']:
        a = new.anims[name]
        dur = a.duration / a.fps
        t = 0.0
        while t <= dur + 1e-6:
            # эмоции и петли играют поверх покоя, как в приложении
            spec = [(name, t, 1.0)] if name.startswith('idle_') else [('idle_life', t, 1.0), (name, t, 1.0)]
            if name in old.anims:
                frame(f'{name}@{t:.2f}', R.State(new, spec), R.State(old, spec))
            t += step
    # пружина кончика уха (приложение): ±0,3 рад поверх покоя
    for d in (-SPRING, SPRING):
        pose = {'e_ear_l3': {'drot': d}, 'e_ear_r3': {'drot': d}}
        frame(f'spring{d:+.1f}', R.State(new, [('idle_life', 0.0, 1.0)], pose),
              R.State(old, [('idle_life', 0.0, 1.0)], pose))
    for s, (grow, label, st, m) in worst.items():
        img = R.render(new, st=st, view=views[s], bg='#ff00ff')
        im = (np.clip(img[..., :3], 0, 1) * 255).astype(np.uint8)[..., ::-1].copy()
        im[m] = (0, 255, 0)
        im = cv2.resize(im, None, fx=2, fy=2, interpolation=cv2.INTER_NEAREST)
        cv2.imwrite(os.path.join(out, f'worst_{s}_{label.replace("/", "_")}.png'), im)
    res = dict(frames=n, clips=len(clips) + 1, rest_gap_px=base_n, rest_gap_px_old=base_o,
               frames_with_growth=len(recs), fails=len(fails), grow_max_px=GROW_MAX,
               worst=sorted(recs, key=lambda r: -r[2])[:20])
    res['passed'] = not fails
    return res


def run(new, old, out, step):
    t0 = time.time()
    os.makedirs(out, exist_ok=True)
    rn, ro = R.load(new), R.load(old)
    rep = dict(new=new, old=old)
    rep['rest'] = check_rest(rn, ro)
    print('уши: покой', json.dumps(rep['rest'], ensure_ascii=False), flush=True)
    rep['seam'] = check_seam(rn, ro, out, step)
    print('уши: стык', json.dumps({k: v for k, v in rep['seam'].items() if k != 'worst'}, ensure_ascii=False), flush=True)
    rep['seconds'] = round(time.time() - t0, 1)
    rep['failed'] = [k for k in ('rest', 'seam') if not rep[k]['passed']]
    with open(os.path.join(out, 'report.json'), 'w', encoding='utf-8') as fh:
        json.dump(rep, fh, ensure_ascii=False, indent=1, default=str)
    print('уши:', 'не прошли: ' + ', '.join(rep['failed']) if rep['failed'] else 'все прошли', '—',
          os.path.join(out, 'report.json'))
    return rep


if __name__ == '__main__':
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    out = os.path.join(os.path.dirname(args[0]), 'ears_checks')
    step = 0.1
    if '--out' in sys.argv:
        out = sys.argv[sys.argv.index('--out') + 1]
        args = [a for a in args if a != out]
    if '--step' in sys.argv:
        s_ = sys.argv[sys.argv.index('--step') + 1]
        step = float(s_)
        args = [a for a in args if a != s_]
    r = run(args[0], args[1], out, step)
    sys.exit(1 if r['failed'] else 0)
