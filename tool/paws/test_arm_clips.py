"""Проверка клипов лапок этапа А2 (`tool/paws/arm_clips.py`).

    python3 tool/paws/test_arm_clips.py [проект RML]

Без проекта — законы и движения: лестница клипами = `arm_keys.ladder`,
таблица `test/fixtures/arm_ladder.json` (её же читает тест приложения)
совпадает с законами сборки, углы и длины клипов. С проектом сборки
мальчика (А1, с клипами или без) — в его копию дописываются клипы и
проверяется записанное:
- клипы на месте, длины (кадры, 60 к/с), однокадровые `aop_*`;
- ключи лестницы: каждый `aop_<s>_<k>` ключует ровно объединение вершин
  `keys_for` по позам своей стороны, только x/y вершин (24/25) у
  `MeshVertex` / `ContourMeshVertex`; переключатели — прозрачность (18)
  картинок; клипы костей — поворот (15) костей рук, ключиц, бока, головы и
  прозрачность (18) `shirt_flat_*`; `rebuild_rig.check_keys` проходит
  (чужой тип ключа рантайм молча пропускает);
- клипы костей начинаются и кончаются покоем, θ в [0°; 110°] (без замаха
  и недолёта, решение 30.11);
- `aop_<s>_rest` — ровно вершины сетки (те же строки x/y): после подъёма
  рукав в покое стоит как в файле;
- прозрачности лестницы (`arm_clips.ladder_opacity`, доводка 01.12):
  тень кромки капюшона над рукой и её копия под рукой, накладка полосы
  у внутреннего края — по одному ключу 18 в каждом `aop_<s>_<k>`;
- `resolve` ничего не делает в утверждённых клипах (каждый 6-й кадр
  каждого клипа поверх `idle_life`), а развёртка `arm_sweep_test` через
  клипы `aop_*` совпадает с синтетикой проверок (`raise_pose_keys`);
- шапка: точки рукава за осью на позах лестницы лежат на прямой через
  ось поперёк руки (`arm_keys.cap_flatten`).
Код выхода 1, если что-то не прошло.
"""
import json
import math
import os
import shutil
import sys
import tempfile
import xml.etree.ElementTree as ET

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(HERE)), 'tool', 'rive'))
import arm_clips as A  # noqa: E402
import arm_keys  # noqa: E402

FAILS = []


def check(cond, what):
    print(('ок   ' if cond else 'НЕТ  ') + what)
    if not cond:
        FAILS.append(what)


# --- без проекта ------------------------------------------------------------------------------
def weights(lad_clips):
    """Доли поз (покой — 'rest') после apply(k, сила) по порядку."""
    w = {}
    for k, t in lad_clips:
        for p in w:
            w[p] *= 1 - t
        w[k] = w.get(k, 0.0) + t
    return w


def test_laws():
    worst = 0.0
    for i in range(-100, 1200):
        th = i / 10
        lad = arm_keys.ladder(th)
        want = {str(p): t for p, t in lad}
        if lad:
            want['rest'] = 1 - sum(t for _, t in lad)
        got = weights(A.ladder_clips(th))
        keys = set(want) | set(got)
        worst = max([worst] + [abs(want.get(k, 0.0) - got.get(k, 0.0)) for k in keys])
        if not lad:
            assert not A.ladder_clips(th), th
    check(worst < 1e-9, f'лестница клипами = arm_keys.ladder (−10…120°, наибольшая разница {worst:.1e})')
    first = A.ladder_clips(arm_keys.DEAD + 1e-6)
    check(first and first[0] == ('rest', 1.0) and first[1][1] < 1e-6,
          'на краю мёртвой зоны лестница — покой (без скачка)')
    check(A.ladder_clips(arm_keys.DEAD - 1e-6) == [], 'ниже мёртвой зоны — ни одного клипа')
    check(A.fill_law(3.4) == 0 and A.fill_law(4.5) == 1 and not A.flap_up(14.99) and A.flap_up(15),
          'угол кофты 3,5–4,5°, отворот — с 15°')
    with open(A.FIXTURE, encoding='utf-8') as fh:
        fx = json.load(fh)
    cur = json.loads(json.dumps(A.fixture(), ensure_ascii=False))
    check(fx == cur, 'таблица test/fixtures/arm_ladder.json совпадает с законами сборки'
          ' (иначе: python3 tool/paws/arm_clips.py --fixture и законы lib/bear/bear_arms.dart)')


def test_motion():
    spec = A.paw_specs()
    for name in A.PAW_CLIP_NAMES:
        dur, arms, head = spec[name]
        ths = []
        for s, ch in arms.items():
            vals = [ch['arm1'](f / A.FPS) for f in range(0, dur + 1)]
            ths += vals
            # подъём 107° за 0,5 с — в среднем 3,6°/кадр, на пике не больше 9°
            jump = max(abs(b - a) for a, b in zip(vals, vals[1:]))
            check(abs(vals[0]) < 1e-9 and abs(vals[dur - 2]) < 0.5 and jump < 9.0,
                  f'{name}/{s}: начало и конец — покой, за кадр не больше 9° (наибольший шаг {jump:.2f}°)')
            # кисть: взмахи ±12° и отставание (не больше LAG_CAP); к последнему
            # ключу (покой, `dur − 2`) — меньше 2°, без рывка
            hand = [ch['hand'](f / A.FPS) for f in range(0, dur - 1)]
            check(max(abs(v) for v in hand) <= A.HAND_WAVE + A.LAG_CAP + 1e-9 and abs(hand[-1]) < 2.0,
                  f'{name}/{s}: кисть в пределах ±{A.HAND_WAVE + A.LAG_CAP:.0f}° и к концу почти в покое '
                  f'({min(hand):.1f} … {max(hand):.1f}, в конце {hand[-1]:.2f})')
        check(min(ths) >= 0 and max(ths) <= 110 + 1e-9,
              f'{name}: θ в [0°; 110°] (есть {min(ths):.2f} … {max(ths):.2f})')
    dur, arms, _ = spec['paw_up_l']
    check(dur == 168 and spec['arm_sweep_test'][0] == 360, 'длины: лапка 2,8 с (168 кадров), развёртка 6 с (360)')
    peak = max(arms['l']['arm1'](f / A.FPS) for f in range(dur))
    hold = arms['l']['arm1'](1.5)
    check(abs(peak - 104) < 0.05 and abs(hold - 100) < 1e-9, f'лапка: вершина 104°, держит 100° (есть {peak:.2f}, {hold})')
    both = spec['paw_up_both'][1]
    lag = [both['r']['arm1'](f / A.FPS) - both['l']['arm1']((f - 2) / A.FPS) for f in range(2, dur)]
    check(max(abs(v) for v in lag) < 1e-9, 'обе лапки: правая отстаёт на 2 кадра')


# --- с проектом -------------------------------------------------------------------------------
def copy_project(project):
    work = tempfile.mkdtemp(prefix='arm_clips_test_')
    dst = os.path.join(work, 'bear')
    os.makedirs(dst)
    for f in os.listdir(project):
        src = os.path.join(project, f)
        if f == 'scene.rml':
            shutil.copy(src, os.path.join(dst, f))
        else:
            os.symlink(src, os.path.join(dst, f))
    return work, dst


ALLOWED_BONES = ('e_arm_', 'e_hand_', 'e_clav_', 'e_side_', 'e_head')


def test_project(project):
    import render as R
    import checks as C
    import rebuild_rig as rr
    work, dst = copy_project(project)
    try:
        A.add_clips(dst)
        A.add_clips(dst)                       # второй раз — те же клипы, без дублей
        root = ET.parse(os.path.join(dst, 'scene.rml')).getroot()
        ab = root.find('Artboard')
        by_id = {e.get('id'): e for e in ab.iter() if e.get('id')}
        tag = {i: e.tag for i, e in by_id.items()}
        name_of = {i: e.get('name') for i, e in by_id.items()}
        anims, dup = {}, []
        for an in ab.findall('LinearAnimation'):
            if an.get('name') in anims:
                dup.append(an.get('name'))
            anims[an.get('name')] = an
        check(not dup, f'клипы не повторяются после второго дописывания ({dup[:3]})')
        aop = [f'aop_{s}_{k}' for s in A.SIDES for k in ('rest',) + tuple(str(p) for p in arm_keys.POSES)]
        switches = [f'aop_{s}_{k}' for s in A.SIDES for k in ('flap', 'low', 'tail', 'fill')]
        check(all(n in anims for n in aop + switches + list(A.PAW_CLIP_NAMES)),
              'клипы на месте: лестница, переключатели, paw_up_l/r/both, arm_sweep_test')
        check(all(anims[n].get('duration') == '1' for n in aop + switches), 'aop_* — однокадровые')
        check(anims['paw_up_l'].get('duration') == '168' and anims['arm_sweep_test'].get('duration') == '360',
              'длины клипов костей в файле: 168 и 360 кадров')
        rig, lk = A.ladder_keys(project)
        layers, keys = C.synthetic_keys(R.load(project))
        ok_union, ok_types, ok_vals, ok_op = True, True, True, True
        id_of = {nm: i for i, nm in name_of.items() if nm}
        for s in A.SIDES:
            want = set()
            for L in layers[s]:
                m = rig.meshes[rig.find(L)]
                for p in arm_keys.POSES:
                    want |= {m.vids[i] for i in keys.get((L, p), {})}
            # прозрачности лестницы (доводка 01.12): {id картинки: (покой, позы)}
            lop = {}
            for grp in A.ladder_opacity(s):
                if all(L in id_of for L in grp):
                    lop.update({id_of[L]: v for L, v in grp.items()})
            for k in ('rest',) + tuple(str(p) for p in arm_keys.POSES):
                an = anims[f'aop_{s}_{k}']
                verts = [ko for ko in an.findall('KeyedObject') if tag.get(ko.get('objectId')) != 'Image']
                ops = {ko.get('objectId'): ko for ko in an.findall('KeyedObject') if tag.get(ko.get('objectId')) == 'Image'}
                got = {ko.get('objectId') for ko in verts}
                ok_union &= got == want
                ok_op &= set(ops) == set(lop)
                for oid, ko in ops.items():
                    kps = ko.findall('KeyedProperty')
                    v_want = lop[oid][0] if k == 'rest' else lop[oid][1]
                    ok_op &= [kp.get('propertyKey') for kp in kps] == ['18'] and len(kps[0]) == 1 and \
                        kps[0][0].get('frame') == '0' and abs(float(kps[0][0].get('value')) - v_want) < 1e-9
                for ko in verts:
                    props = sorted(kp.get('propertyKey') for kp in ko.findall('KeyedProperty'))
                    ok_types &= tag.get(ko.get('objectId')) in ('MeshVertex', 'ContourMeshVertex') and props == ['24', '25']
                    ok_vals &= all(len(kp) == 1 and kp[0].get('frame') == '0' for kp in ko.findall('KeyedProperty'))
        check(ok_union, 'каждый aop_<s>_<k> ключует объединение вершин keys_for своей стороны')
        check(ok_op, 'прозрачности лестницы: тень кромки 1/0, копия под рукой 0/1, накладка полосы 0/1 '
                     '(покой / позы), один ключ в кадре 0')
        exact, n_rest = True, 0
        for s in A.SIDES:
            for ko in anims[f'aop_{s}_rest'].findall('KeyedObject'):
                if tag.get(ko.get('objectId')) == 'Image':
                    continue
                v = by_id[ko.get('objectId')]
                for kp in ko.findall('KeyedProperty'):
                    want = v.get('x' if kp.get('propertyKey') == '24' else 'y', '0')
                    exact &= kp[0].get('value') == want
                    n_rest += 1
        check(exact, f'aop_<s>_rest — ровно вершины сетки, те же строки x/y ({n_rest} ключей)')
        check(ok_types, 'лестница: только x/y (24/25) вершин сетки')
        check(ok_vals, 'лестница: один ключ в кадре 0')
        ok = True
        for n in switches:
            for ko in anims[n].findall('KeyedObject'):
                ok &= tag.get(ko.get('objectId')) == 'Image' and [kp.get('propertyKey') for kp in ko] == ['18']
        check(ok, 'переключатели: прозрачность (18) картинок')
        ok = True
        bad = []
        for n in A.PAW_CLIP_NAMES:
            for ko in anims[n].findall('KeyedObject'):
                nm = name_of.get(ko.get('objectId'), '')
                for kp in ko.findall('KeyedProperty'):
                    pk = kp.get('propertyKey')
                    good = (nm.startswith(ALLOWED_BONES) and pk == '15' and tag[ko.get('objectId')] in ('RootBone', 'Bone')) \
                        or (nm.startswith('shirt_flat_') and pk == '18')
                    if not good:
                        bad.append((n, nm, pk))
                    fr = [(int(k.get('frame')), float(k.get('value'))) for k in kp]
                    rest = 0.0 if pk == '18' else float(by_id[ko.get('objectId')].get('rotation', '0'))
                    ok &= fr[0][0] == 0 and abs(fr[0][1] - rest) < 1e-6 and abs(fr[-1][1] - rest) < 1e-6
        check(not bad, f'клипы костей: только поворот костей рук, ключиц, бока, головы и shirt_flat ({bad[:3]})')
        check(ok, 'клипы костей начинаются и кончаются покоем')
        try:
            rr.check_keys(root)
            check(True, 'rebuild_rig.check_keys: типы ключей сдвига')
        except SystemExit as e:
            check(False, f'rebuild_rig.check_keys: {e}')
        rig = R.load(dst)
        for s in A.SIDES:
            lo, hi = C.clip_theta(rig, s, only=list(A.PAW_CLIP_NAMES))
            check(lo[0] >= -1e-3 and hi[0] <= 110 + 1e-6, f'θ клипов костей ({s}): {lo[0]:.4f} … {hi[0]:.2f}')
        # утверждённые клипы: resolve ничего не добавляет
        changed = []
        n_frames = 0
        for name, an in rig.anims.items():
            if name.startswith(C.PAW_CLIPS) or name.startswith(('mop_', 'pose_')):
                continue
            for fr in range(0, int(an.duration) + 1, 6):
                base = [('idle_life', fr / 60.0), (name, fr / an.fps)]
                anims2, pose = A.resolve(rig, base)
                n_frames += 1
                if anims2 != base or pose:
                    changed.append((name, fr))
                    break
        check(not changed, f'утверждённые клипы: resolve ничего не делает ({n_frames} кадров; {changed[:3]})')
        # заливка щели у шапки (доводка 01.12, замечание проверки): свой слой,
        # в файле прозрачность 0, из утверждённых клипов его ключует только
        # `pose_body_off` (кухня: 0) — в покое и в утверждённых клипах её нет
        # (в `shirt_flat_<s>` она просвечивала при прозрачности 0,01–0,05)
        crack = [n for n in rig.by_name if n.startswith('shirt_crack_')]
        keyed = sorted({an.get('name') for an in anims.values() for ko in an.findall('KeyedObject')
                        if name_of.get(ko.get('objectId'), '').startswith('shirt_crack_')})
        check(crack and all(R.State(rig).opacity(rig.find(n)) == 0 for n in crack) and
              all(k.startswith('aop_') or k == 'pose_body_off' for k in keyed),
              f'заливка щели: слои {crack}, в файле прозрачность 0, ключуют только {keyed}')
        # развёртка через aop_* = синтетика проверок
        import numpy as np
        C.init_side(rig)
        worst = 0.0
        an = rig.anims['arm_sweep_test']
        for fr in range(0, 361, 10):
            base = [('arm_sweep_test', fr / an.fps)]
            st0 = R.State(rig, base)
            th = R.theta(rig, 'l', st0)
            a2, pose = A.resolve(rig, base)
            st = R.State(rig, a2, pose)
            ref = R.State(rig, [], C.raise_pose_keys(rig, 'lr', th))
            for L in ('sleeve_left_img', 'sleeve_right_img', 'shirt_img', 'sleeve_flat_l_img', 'sleeve_flat_r_img'):
                if L not in rig.by_name:
                    continue
                worst = max(worst, float(np.abs(np.asarray(R.vertices(rig, L, st))
                                                - np.asarray(R.vertices(rig, L, ref))).max()))
            for n in ('hood_flap_l_img', 'hood_low_r_img', 'shirt_fill_l_img', 'sleeve_tail_r_img', 'shirt_flat_l_img',
                      'hood_shade_l_img', 'hood_shade_low_r_img', 'sleeve_flat_l_img', 'sleeve_flat_r_img',
                      'shirt_crack_l_img', 'shirt_crack_r_img'):
                if n in rig.by_name:
                    worst = max(worst, abs(st.opacity(rig.find(n)) - ref.opacity(rig.find(n))))
        check(worst < 1e-3, f'развёртка через aop_* = синтетика проверок (наибольшая разница {worst:.1e} ед.)')
        # шапка (доводка 01.12): полудиск за осью на позах — на прямой через ось поперёк руки
        g = C.GEOM['boy']
        worst = 0.0
        for s in A.SIDES:
            L = f'sleeve_{C.NAME[s]}_img'
            for th in arm_keys.POSES:
                tgt, st, info = arm_keys.targets(rig, L, s, C.raise_pose(s, th, rig=rig))
                W0 = R.bone_world(rig, f'b_arm_{s}1', R.State(rig))[0]
                W1 = R.bone_world(rig, f'b_arm_{s}1', st)[0]
                T = R.mmul(W1, R.minv(W0))
                A1 = R.mapply(T, np.array([g['axis'][s]], float))[0]
                u1 = np.array([T[0] * g['arm_dir'][s][0] + T[2] * g['arm_dir'][s][1],
                               T[1] * g['arm_dir'][s][0] + T[3] * g['arm_dir'][s][1]])
                back = info['cap']
                worst = max(worst, float(np.abs((tgt[back] - A1) @ u1).max()) if len(back) else 0.0)
        check(worst < 1e-3, f'шапка: точки за осью на позах лестницы — на прямой через ось ({worst:.1e} ед.)')
        check(arm_keys.ladder_vertices(rig, keys, 'sleeve_left_img', arm_keys.DEAD - 1e-3) == {},
              'ниже мёртвой зоны ключей формы нет (покой и утверждённые клипы прежние)')
    finally:
        shutil.rmtree(work, ignore_errors=True)


def main():
    test_laws()
    test_motion()
    if len(sys.argv) > 1:
        test_project(os.path.abspath(sys.argv[1]))
    print('итог:', 'всё прошло' if not FAILS else f'не прошло {len(FAILS)}')
    if FAILS:
        raise SystemExit(1)


if __name__ == '__main__':
    main()
