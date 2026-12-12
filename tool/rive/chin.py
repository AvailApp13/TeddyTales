"""Проверка сборки «рот не ниже подбородка» (`check_chin`, О4, разбор 11.12).

Зевок «U» уходил на 62 ед. ниже развилки шва, а край меха под подбородком —
в 45–52 ед. от неё: дно рта и язык ложились на кофту (до 4 пт за краем
лица), «D» смеха доходило почти до края. Проверка ставит каждый клип и
каждую петлю настроения кадр за кадром (через 2 кадра, 60 к/с, клип с силой
1 — как в приложении поверх покоя) и меряет по оси развилки шва зазор между
дном раскрытого рта и краем меха лица:

- край меха — точка ткани лица: в позе привязки — нижний край непрозрачной
  части текстуры лица под развилкой; в кадре — та же точка сетки
  (барицентры треугольника, скин рантайма — `tool/paws/render.py`);
- дно рта — самая нижняя точка видимых фигур раскрытого рта: свои рты v2
  (`face_mouth_<вид>`: полость, обвод, губа) и растровые полости прежних
  клипов (вершины сетки над непрозрачной текстурой); рот считается
  раскрытым, когда его датчик `mh_<вид>` ≥ MOUTH_SWAP — как в приложении.

Зазор меньше CHIN_GAP — ошибка сборки (`rebuild_rig.POST`).

    python3 tool/rive/chin.py <проект> [клип …]     # отчёт по клипам
"""
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(ROOT, 'tool', 'paws'))

# не меньше стольких ед. меха под дном рта (≈ 3 пт на экране 430×932 при
# росте «Первые шаги»). План разбора — 18 ед., но столько нет и под
# утверждёнными ртами (мальчик: «Смакует» 10,5, «Восторг» 10,9, «Радость» и
# «Удивление» 11,7) — их не трогаем; зевок и смех, которые были за краем
# лица, теперь не меньше их.
CHIN_GAP = 10.0
MOUTH_SWAP = 0.06
SKIP = ('idle_', 'pose_', 'mop_', 'eye_still_', 'aop_', 'face_demo', 'arm_sweep', 'paw_')


# край меха — где мех лица ещё плотный (альфа текстуры не ниже EDGE_ALPHA):
# ниже по краю ворсинки полупрозрачные, сквозь них видна кофта
EDGE_ALPHA = 200


def _locate(P, tri, q):
    """Треугольник сетки с точкой q и барицентры (или None)."""
    A = P[tri]
    v0, v1, v2 = A[:, 0], A[:, 1], A[:, 2]
    d = (v1[:, 1] - v2[:, 1]) * (v0[:, 0] - v2[:, 0]) + (v2[:, 0] - v1[:, 0]) * (v0[:, 1] - v2[:, 1])
    ok = np.abs(d) > 1e-9
    dd = np.where(ok, d, 1)
    l0 = np.where(ok, ((v1[:, 1] - v2[:, 1]) * (q[0] - v2[:, 0]) + (v2[:, 0] - v1[:, 0]) * (q[1] - v2[:, 1])) / dd, -1)
    l1 = np.where(ok, ((v2[:, 1] - v0[:, 1]) * (q[0] - v2[:, 0]) + (v0[:, 0] - v2[:, 0]) * (q[1] - v2[:, 1])) / dd, -1)
    l2 = 1 - l0 - l1
    inside = np.nonzero((l0 >= -1e-6) & (l1 >= -1e-6) & (l2 >= -1e-6))[0]
    if not len(inside):
        return None
    t = inside[0]
    return t, np.array([l0[t], l1[t], l2[t]])


def _edge_point(rig, st, layer, jx, jy, cover):
    """Материальная точка слоя на оси развилки (jx), ниже развилки: у лица
    (cover=False) — последняя непрозрачная точка (край меха), у слоя поверх
    лица (cover=True) — первая непрозрачная (верх воротника). (треугольник,
    барицентры) или None."""
    cid = rig.find(layer)
    P, UV, tri = st.image_geometry(cid)
    tex = rig.texture(cid)
    best = None
    y = jy + 4.0
    while y < jy + 160:
        hit = _locate(P, tri, np.array([jx, y]))
        a = 0
        if hit is not None:
            t, lam = hit
            uv = (lam[:, None] * UV[tri[t]]).sum(0)
            a = tex[min(tex.shape[0] - 1, max(0, int(uv[1]))), min(tex.shape[1] - 1, max(0, int(uv[0]))), 3]
        if cover and a >= EDGE_ALPHA:
            return hit
        if not cover:
            if a < EDGE_ALPHA:
                break
            best = hit
        y += 0.5
    return best


def _mouths(rig):
    """[(вид, [id фигур]), …] — свои рты v2 и растровые полости."""
    out = []
    for name, ids in rig.by_name.items():
        if not name.startswith('mh_'):
            continue
        kind = name[3:]
        grp = rig.by_name.get(f'face_mouth_{kind}')
        if grp:
            shapes = [c for c in _descendants(rig, grp[0]) if rig.comps[c].tag == 'Shape'
                      and not rig.comps[c].name.endswith(('tongue', 'tongue_light'))]
            out.append((kind, ids[0], 'vec', shapes))
        elif f'mouth_{kind}_img' in rig.by_name:
            out.append((kind, ids[0], 'img', rig.by_name[f'mouth_{kind}_img']))
    return out


def _descendants(rig, cid):
    out, todo = [], [cid]
    while todo:
        c = todo.pop()
        for ch in rig.comps[c].children:
            out.append(ch)
            todo.append(ch)
    return out


def _bottom(rig, st, how, ids):
    y = -1e9
    for cid in ids:
        if how == 'vec':
            for P, _ in st.path_polys(cid):
                if len(P):
                    y = max(y, float(P[:, 1].max()))
        else:
            P, UV, _ = st.image_geometry(cid)
            tex = rig.texture(cid)
            u = np.clip(UV[:, 0].astype(int), 0, tex.shape[1] - 1)
            v = np.clip(UV[:, 1].astype(int), 0, tex.shape[0] - 1)
            on = tex[v, u, 3] > 128
            if on.any():
                y = max(y, float(P[on, 1].max()))
    return y


def measure(project, names=None, step=2):
    """{клип: [(кадр, зазор, край y, дно y, вид рта)]} — только кадры с
    раскрытым ртом."""
    import render
    rig = render.load(project)
    bind = render.State(rig, [], None)
    seam = rig.find('b_seam_c') if 'b_seam_c' in rig.by_name else None
    w = bind.W(seam)
    jx, jy = w[4], w[5]
    edges = []
    for layer, cover in [('face_img', False)]:
        hit = _edge_point(rig, bind, layer, jx, jy, cover)
        if hit is not None:
            cid = rig.find(layer)
            edges.append((cid, rig.meshes[cid].tri[hit[0]], hit[1]))
    if not edges:
        raise SystemExit('check_chin: край меха под ртом не найден')
    mouths = _mouths(rig)
    out = {}
    for name, an in rig.anims.items():
        if names and name not in names:
            continue
        if not names and name.startswith(SKIP):
            continue
        rows = []
        for fr in range(0, int(round(an.duration)) + 1, step):
            st = render.State(rig, [(name, fr / an.fps, 1.0)], None)
            open_ = [(k, how, ids) for k, sig, how, ids in mouths if st.get(sig, 'y') >= MOUTH_SWAP]
            if not open_:
                continue
            edge = min(float((lam[:, None] * st.image_geometry(cid)[0][tri]).sum(0)[1]) for cid, tri, lam in edges)
            low, kind = -1e9, None
            for k, how, ids in open_:
                b = _bottom(rig, st, how, ids)
                if b > low:
                    low, kind = b, k
            rows.append((fr, edge - low, edge, low, kind))
        out[name] = rows
    return out


def check(project):
    """Ошибка сборки, если где-то под ртом меньше CHIN_GAP меха."""
    res = measure(project)
    bad = []
    for name, rows in sorted(res.items()):
        if rows:
            fr, gap, _, _, kind = min(rows, key=lambda r: r[1])
            if gap < CHIN_GAP:
                bad.append(f'{name} кадр {fr}: {gap:.1f} ({kind})')
    worst = min((min(r[1] for r in rows), n) for n, rows in res.items() if rows) if any(res.values()) else None
    print('check_chin: клипов с раскрытым ртом', sum(1 for r in res.values() if r),
          '— наименьший зазор', f'{worst[0]:.1f} ({worst[1]})' if worst else '—')
    if bad:
        msg = f'рот ниже подбородка (меньше {CHIN_GAP:g} ед. меха): ' + '; '.join(bad)
        if os.environ.get('CHIN_CHECKS', '1') == '0':          # проба: только отчёт
            print('check_chin (без остановки):', msg)
            return
        raise SystemExit(msg)


if __name__ == '__main__':
    proj = sys.argv[1]
    names = sys.argv[2:] or None
    res = measure(proj, names)
    for n, rows in sorted(res.items()):
        if rows:
            fr, gap, edge, low, kind = min(rows, key=lambda r: r[1])
            print(f'{n:32s} кадр {fr:4d}  зазор {gap:6.1f}  край {edge:6.1f}  дно {low:6.1f}  рот {kind}')
