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
  ось поперёк руки (`arm_keys.cap_flatten`);
- заплатка меха лапы под манжетой `paw_plug_<s>` (проверка «Ура» 05.12,
  `test_paw_plug`): сразу над лапой, тексели на текселях лапы, в файле
  прозрачность 0, ключуют только `aop_<s>_tail` (0) / `aop_<s>_fill` (1) и
  `pose_body_off`; лапа с заплаткой под манжетой без дырок внутри меха.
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
    # локоть (замечание 02.12): сгиб — только выше elbow.GATE и в пределе
    import elbow
    for name in A.PAW_CLIP_NAMES:
        d, arms_, _ = spec[name]
        worst = 0.0
        for s, ch in arms_.items():
            for f in range(0, d + 1):
                tt = f / A.FPS
                e, th = ch['elbow'](tt), ch['arm1'](tt)
                worst = max(worst, abs(e - elbow.elbow_limit(e, th)))
        check(worst < 1e-9, f'{name}: сгиб локтя только выше {elbow.GATE[0]:.0f}° и в пределе (выход {worst:.1e}°)')
    d, arms_, _ = spec['paw_cheer_both']
    L, Rr = arms_['l'], arms_['r']
    el = [L['elbow'](f / A.FPS) for f in range(d + 1)]
    th = [L['arm1'](f / A.FPS) for f in range(d + 1)]
    hold_t = [f for f in range(d + 1) if A.CH_WAVE_T0 <= f / A.FPS <= A.CH_WAVE_T1]
    check(d == 180, 'Ура: 3 с (180 кадров)')
    check(80 <= max(th) <= 100 and abs(L['arm1'](1.5) - A.CH_HOLD) < 1e-9,
          f'Ура: плечо до {max(th):.1f}° (80–100), держит {A.CH_HOLD:.0f}°')
    check(60 <= max(el) <= 72 and 54 <= min(el[f] for f in hold_t) and max(el[f] for f in hold_t) <= 70,
          f'Ура: локоть до {max(el):.1f}° (60–72), на удержании '
          f'{min(el[f] for f in hold_t):.1f}…{max(el[f] for f in hold_t):.1f}° (два взмаха ±6°)')
    rate = max(abs(b - a) for a, b in zip(el, el[1:]))
    check(abs(el[0]) < 1e-9 and abs(el[d - 2]) < 1e-9 and rate < 7.0,
          f'Ура: локоть из покоя в покой, за кадр не больше 7° (есть {rate:.1f}°)')
    # замечание проверки 03.12: локоть не уходит вниз и не стоит на пределе,
    # рука не проходит подъём «палкой» (θ 16–57° при сгибе < 14°)
    stick = [f for f in range(d + 1) if f / A.FPS < 1.0 and 16 <= th[f] <= 57 and el[f] < 14]
    check(min(el) >= 0 and not stick,
          f'Ура: локоть только «к голове» (наименьший {min(el):.2f}°), на подъёме при θ 16–57° '
          f'сгиб ≥ 14° (кадры «палкой»: {stick})')
    down = [f for f in range(d + 1) if f / A.FPS > A.CH_LOWER[0] and 50 <= th[f] <= 80]
    near = [f for f in range(d + 1) if f / A.FPS > A.CH_LOWER[0] and th[f] <= 24]
    check(all(el[f] >= 20 for f in down) and all(el[f] < 2.5 for f in near),
          f'Ура: на опускании при 50–80° локоть согнут (≥ 20°, есть {min(el[f] for f in down):.1f}°), '
          f'к 24° почти прямой (< 2,5°, есть {max(el[f] for f in near):.2f}°)')
    # скорость кончика лапы (плоская модель: плечо 88 ед., предплечье 100) —
    # без рывков: за кадр меняется не больше чем в 1,5 раза (от 3 ед./кадр)
    def tip(f):
        t = f / A.FPS
        a = math.radians(L['arm1'](t))
        b = a + math.radians(L['elbow'](t))
        return (88 * math.sin(a) + 100 * math.sin(b), 88 * math.cos(a) + 100 * math.cos(b))
    v = [math.dist(tip(f), tip(f + 1)) for f in range(d)]
    jump = max(v[f + 1] / v[f] for f in range(d - 1) if v[f] >= 3)
    check(jump <= 1.5, f'Ура: скорость лапы без рывков (наибольший рост за кадр ×{jump:.2f})')
    lagr = [Rr['arm1'](f / A.FPS) - L['arm1']((f - 2) / A.FPS) for f in range(2, d)]
    t0 = A.CH_WAVE_T0
    wave_l = L['elbow'](t0 + 0.12) - L['elbow'](t0)          # вершина первого взмаха
    wave_r = Rr['elbow'](t0 + 0.12 + 2 / A.FPS) - Rr['elbow'](t0 + 2 / A.FPS)
    check(max(abs(v) for v in lagr) < 1e-9 and wave_l * wave_r < 0,
          'Ура: правая отстаёт на 2 кадра, взмахи в противофазе')
    # плитки 46–49 и развёртка: локоть не гнётся (рука — рукав 230)
    flat = max(abs(spec[n][1][s]['elbow'](f / A.FPS)) for n in ('paw_up_l', 'paw_up_r', 'paw_up_both',
                                                                 'arm_sweep_test')
               for s in spec[n][1] for f in range(spec[n][0] + 1))
    check(flat < 1e-12, 'плитки 46–49 и развёртка: локоть не гнётся (рука — рукав 230)')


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


# кости веера локтя `e_fan_<s>k` (`elbow.py`, замечание 02.12) — k/6 сгиба `e_arm_<s>3`
ALLOWED_BONES = ('e_arm_', 'e_fan_', 'e_hand_', 'e_clav_', 'e_side_', 'e_head')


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
        switches = [f'aop_{s}_{k}' for s in A.SIDES for k in ('flap', 'low', 'tail', 'fill', 'eoff')]
        cuts = [f'aop_{s}_cut' for s in A.SIDES]
        check(all(n in anims for n in aop + switches + cuts + list(A.PAW_CLIP_NAMES)),
              'клипы на месте: лестница, переключатели, срез у локтя, paw_up_l/r/both, arm_sweep_test, Ура')
        check(all(anims[n].get('duration') == '1' for n in aop + switches + cuts), 'aop_* — однокадровые')
        check(anims['paw_up_l'].get('duration') == '168' and anims['arm_sweep_test'].get('duration') == '360',
              'длины клипов костей в файле: 168 и 360 кадров')
        rig, lk = A.ladder_keys(project)
        layers, keys = C.synthetic_keys(R.load(project))
        ok_union, ok_types, ok_vals, ok_op, ok_cut = True, True, True, True, True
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
                verts = [ko for ko in an.findall('KeyedObject')
                         if tag.get(ko.get('objectId')) not in ('Image', 'StraightVertex')]
                # край среза рукава у локтя (`elbow.py`) — на месте покоя в
                # каждом клипе лестницы (те же строки x/y, что в файле)
                cutk = [ko for ko in an.findall('KeyedObject') if tag.get(ko.get('objectId')) == 'StraightVertex']
                ok_cut &= len(cutk) == 2 and all(
                    kp[0].get('value') == by_id[ko.get('objectId')].get('x' if kp.get('propertyKey') == '24' else 'y')
                    for ko in cutk for kp in ko.findall('KeyedProperty'))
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
        check(ok_cut, 'каждый aop_<s>_<k> ставит край среза рукава на место покоя (2 вершины пути)')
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
        for n in cuts:
            kos = anims[n].findall('KeyedObject')
            ok &= len(kos) == 2 and all(tag.get(ko.get('objectId')) == 'StraightVertex' and
                                        sorted(kp.get('propertyKey') for kp in ko) == ['24', '25'] for ko in kos)
        check(ok, 'срез у локтя: x/y (24/25) двух вершин пути')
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
            for L in ('elbow_cut_l_path', 'elbow_cut_r_path'):          # срез у локтя — на месте покоя
                if L in rig.by_name:
                    cid = rig.find(L)
                    worst = max(worst, float(np.abs(st._local_xy(cid, rig.paths[cid])
                                                    - ref._local_xy(cid, rig.paths[cid])).max()))
            for n in ('hood_flap_l_img', 'hood_low_r_img', 'shirt_fill_l_img', 'sleeve_tail_r_img', 'shirt_flat_l_img',
                      'hood_shade_l_img', 'hood_shade_low_r_img', 'sleeve_flat_l_img', 'sleeve_flat_r_img',
                      'shirt_crack_l_img', 'shirt_crack_r_img', 'elbow_l_img', 'elbow_r_img',
                      'elbow_flat_l_img', 'elbow_flat_r_img', 'paw_plug_l_img', 'paw_plug_r_img'):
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
        test_paw_plug(dst, rig, anims, name_of)
    finally:
        shutil.rmtree(work, ignore_errors=True)


def test_paw_plug(project, rig, anims, name_of):
    """Заплатка меха лапы под манжетой (проверка «Ура» 05.12,
    `paws_rig.paw_plug_install`): на подъёме лапа поворачивается
    относительно манжеты, и дырка в мехе у угла манжеты мигала у щеки тёмной
    точкой (подкладка капюшона). Картинка лапы прежняя (покой байт в байт);
    дырки закрывает свой слой: сразу над лапой в том же узле кисти, тексели
    ровно на текселях лапы (тот же поворот и масштаб, сдвиг — целые
    пиксели), в файле прозрачность 0, ключуют только `aop_<s>_tail` (0),
    `aop_<s>_fill` (1) и `pose_body_off` (0). Лапа с заплаткой в центрах
    текселей заливки — как задумано (`paws_rig.paw_plug_want`: дырки внутри
    меха сплошные, выемки у мягкого края лапы уходят в этот край) с точностью
    16/255 по прозрачности; дырок внутри меха (прозрачность ниже серого
    замыкания кругом 3 px больше чем на 0,25, рукав в покое закрывает хотя бы
    20 %, задуманная прозрачность ≥ 0,75) нет — без заплатки их 34 и 58 px
    вместе с выемками у края."""
    import cv2
    import numpy as np
    from PIL import Image
    import paws_rig
    import render as R
    root = ET.parse(os.path.join(project, 'scene.rml')).getroot()
    par = {c: p for p in root.iter() for c in p}
    files = {a.get('id'): a.get('file') for a in root.iter('ImageAsset')}
    img = {e.get('name'): e for e in root.iter('Image')}
    st = R.State(rig)
    k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7))

    def tex(e):
        return np.asarray(Image.open(os.path.join(project, files[e.get('assetId')])).convert('RGBA'), np.float64) / 255
    for s, nm in (('l', 'left'), ('r', 'right')):
        plug, paw = img.get(f'paw_plug_{s}_img'), img[f'paw_{nm}_img']
        if plug is None:
            check(False, f'заплатка меха {s}: слой paw_plug_{s}_img есть')
            continue
        sib = list(par[paw])
        above = sib.index(plug) == sib.index(paw) - 1 and par[plug] is par[paw]
        keyed = {}
        for an in anims.values():
            for ko in an.findall('KeyedObject'):
                if name_of.get(ko.get('objectId')) == plug.get('name'):
                    keyed[an.get('name')] = [float(kf.get('value')) for kp in ko for kf in kp]
        want = {f'aop_{s}_tail': [0.0], f'aop_{s}_fill': [1.0], 'pose_body_off': [0.0]}
        check(above and st.opacity(rig.find(plug.get('name'))) == 0 and keyed == want,
              f'заплатка меха {s}: сразу над лапой, в файле прозрачность 0, ключуют {sorted(keyed)}')
        P, Q = tex(paw), tex(plug)
        H, W = P.shape[:2]
        h, w = Q.shape[:2]
        Mp, Mq = st.W(rig.find(paw.get('name'))), st.W(rig.find(plug.get('name')))
        rel = R.mmul(R.minv(Mp), Mq)                          # заплатка в пикселях картинки лапы
        x0, y0 = rel[4] + W / 2 - w / 2, rel[5] + H / 2 - h / 2
        on_grid = np.abs(np.asarray(rel[:4]) - (1, 0, 0, 1)).max() < 1e-6 and \
            abs(x0 - round(x0)) < 1e-3 and abs(y0 - round(y0)) < 1e-3
        check(on_grid, f'заплатка меха {s}: тексели на текселях лапы (сдвиг {x0:.4f}, {y0:.4f} px)')
        x0, y0 = int(round(x0)), int(round(y0))
        a = P[..., 3].copy()
        qa = Q[..., 3]
        a[y0:y0 + h, x0:x0 + w] = qa + (1 - qa) * a[y0:y0 + h, x0:x0 + w]
        sl = tex(img[f'sleeve_{nm}_img'])[..., 3]
        want, fill, _ = paws_rig.paw_plug_want(P, sl, sl > 0)
        short = float((want[..., 3] - a)[fill].max()) * 255 if fill.any() else 0.0
        gap0 = (cv2.morphologyEx(P[..., 3].astype(np.float32), cv2.MORPH_CLOSE, k) - P[..., 3] > 0.25) & (sl >= 0.2)
        gap = (cv2.morphologyEx(a.astype(np.float32), cv2.MORPH_CLOSE, k) - a > 0.25) & (sl >= 0.2) & \
            (want[..., 3] >= 0.75)
        check(int(gap0.sum()) > 0 and int(gap.sum()) == 0 and short <= 16,
              f'заплатка меха {s}: под манжетой дырок внутри меха {int(gap.sum())} (без заплатки {int(gap0.sum())} '
              f'вместе с выемками у края), заливка прозрачнее задуманной не больше чем на {short:.1f}/255 (≤ 16)')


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
