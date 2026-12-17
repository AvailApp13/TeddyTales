"""Выгрузка ключей рига для покадрового прогона художника мишка в тестах.

    python3 tool/rive/rig_keys.py               # оба героя: assets/rive → test/fixtures
    python3 tool/rive/rig_keys.py --check       # выгрузки соответствуют ригам? (выход 1, если нет)

Список по TestFlight 12.12, п. 2 («вторая черта под закрытым глазом в
случайный момент») и п. 6 (уши). Нативный рантайм Rive в тестах не грузится
(здесь нет `librive_native_plugin.so`, на Mac-машине Codemagic он роняет
процесс), а «случайный момент» — смеси, которые собирает приложение (покой,
петли, клип, «Гладим», сон, малыш, гашение моргания). Поэтому тест
`test/eye_mix_test.dart` гоняет настоящий художник мишка
(`_TrialPainter`) на подставном артборде (`test/support/rig_sim.dart`), а
ключи берёт отсюда: объекты глаз, датчики, уши и цепочка костей до головы
(с предками), все их дорожки во всех анимациях — прямо из собранного
`.riv` (тот же разбор, что у `slim.py`).

Сборка (`face_v2.py`, `face_v2_girl.py`) пишет выгрузку сама после рига; в
выгрузке — размер и FNV-1a файла рига: тест падает, если риг пересобран без
неё (тогда — эта команда).
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
import slim  # noqa: E402

HEROES = {
    'boy': ('assets/rive/bear_boy_v3.riv', 'test/fixtures/rig_keys_boy.json'),
    'girl': ('assets/rive/bear_girl_v2.riv', 'test/fixtures/rig_keys_girl.json'),
}
TRANSFORM = ('Node', 'Shape', 'Image', 'RootBone', 'Bone')
# что нужно художнику и проверке глаз и ушей (с предками)
WANT_PREFIX = ('es_', 'ea_', 'el_', 'eb_', 'mh_', 'face_lidcap_', 'e_bead_', 'face_beadfade_', 'gaze_bead_', 'face_blink_line_', 'shut_line_',
               'face_lash_', 'face_arc_', 'e_arc_', 'b_arc_', 'e_shut_', 'e_lc_', 'e_ear_', 'b_ear_', 'e_cheek_',
               'e_bow_')
WANT_NAMES = {'fx_eyes_closed', 'e_head', 'b_head', 'e_hips', 'b_breath', 'e_breath', 'b_mouth', 'e_hood3',
              # сердце «Любви» и его отсвет (п. 13: `test/love_heart_test.dart`)
              'face_heart_img', 'face_heart_glow_img', 'face_heart_bounce_img',
              }
VALID = {
    'Node': {13, 14, 15, 16, 17, 18}, 'Shape': {13, 14, 15, 16, 17, 18}, 'Image': {13, 14, 15, 16, 17, 18},
    'RootBone': {90, 91, 15, 16, 17, 18, 89}, 'Bone': {15, 16, 17, 18, 89},
}
ATTR = {13: 'x', 14: 'y', 90: 'x', 91: 'y', 15: 'rotation', 16: 'scaleX', 17: 'scaleY', 18: 'opacity', 89: 'length'}


def fnv1a(data):
    """FNV-1a 64 — тот же счёт в тесте (`rig_sim.dart`)."""
    h = 0xcbf29ce484222325
    for b in data:
        h ^= b
        h = (h * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF
    return f'{h:016x}'


def _str(v):
    return v.decode('utf-8') if isinstance(v, (bytes, bytearray)) else (v or '')


def export(riv_path):
    data = open(riv_path, 'rb').read()
    fields, types = slim.registry()
    rig = slim.Rig(data, fields)
    lay = slim.Layout(rig, types)
    pk = slim.load_registry.property_keys
    k_loop = pk['LinearAnimationBase::loopValuePropertyKey']
    k_speed = pk['LinearAnimationBase::speedPropertyKey']
    objs = rig.objects
    comp = {}                                   # локальный номер → (тип, имя, родитель, свойства)
    artboard_name = ''
    for i in range(lay.A, lay.L):
        t, p = objs[i]
        n = types.get(t)
        loc = lay.local(i)
        if n == 'Artboard':
            artboard_name = _str(slim.get(p, slim.NAME, ''))
        if n not in TRANSFORM:
            continue
        comp[loc] = (n, _str(slim.get(p, slim.NAME, '')), slim.get(p, slim.PARENT, 0), p)
    want = set()
    for loc, (n, name, parent, _) in comp.items():
        if name.startswith(WANT_PREFIX) or name in WANT_NAMES:
            j = loc
            while j in comp:
                want.add(j)
                j = comp[j][2]
    order = sorted(want)
    index = {loc: i for i, loc in enumerate(order)}
    out_objs = []
    for loc in order:
        n, name, parent, p = comp[loc]
        o = dict(tag=n, name=name, parent=index.get(parent, -1))
        for key in VALID[n]:
            v = slim.get(p, key)
            if v is not None:
                o[ATTR[key]] = float(v)
        out_objs.append(o)
    tracks, fps, durs = slim._tracks(rig, types, lay)
    loops, speeds = {}, {}
    for i in range(lay.L, len(objs)):
        t, p = objs[i]
        if types.get(t) == 'LinearAnimation':
            name = slim.get(p, slim.ANIM_NAME)
            loops[name] = int(slim.get(p, k_loop, 0) or 0)
            speeds[name] = float(slim.get(p, k_speed, 1.0) or 1.0)
    anims = {_str(name): dict(d=int(durs[name]), fps=int(fps[name]), loop=loops[name], speed=speeds[name], props=[])
             for name in durs}
    for (anim, obj, prop), keys in tracks.items():
        if obj not in index or prop not in VALID[comp[obj][0]] or not keys:
            continue
        keys = sorted(keys, key=lambda k: k[0])
        anims[_str(anim)]['props'].append([
            index[obj], prop, [k[0] for k in keys], [round(float(k[1]), 7) for k in keys],
            [int(k[2]) for k in keys],
            [[round(float(c), 6) for c in k[3]] if (k[2] == 2 and k[3] is not None) else None for k in keys],
        ])
    return dict(artboard=artboard_name, riv=os.path.basename(riv_path), riv_size=len(data), riv_fnv=fnv1a(data),
                objects=out_objs, animations=anims)


def write(hero, riv=None, out=None):
    riv = riv or os.path.join(ROOT, HEROES[hero][0])
    out = out or os.path.join(ROOT, HEROES[hero][1])
    os.makedirs(os.path.dirname(out), exist_ok=True)
    d = export(riv)
    with open(out, 'w') as f:
        json.dump(d, f, ensure_ascii=False, separators=(',', ':'))
        f.write('\n')
    print(f'выгрузка ключей рига: {out} ({os.path.getsize(out)} Б, объектов {len(d["objects"])})')


def check(hero):
    riv, out = (os.path.join(ROOT, p) for p in HEROES[hero])
    data = open(riv, 'rb').read()
    if not os.path.exists(out):
        return False
    d = json.load(open(out))
    return d.get('riv_size') == len(data) and d.get('riv_fnv') == fnv1a(data)


def main(argv):
    if '--check' in argv:
        bad = [h for h in HEROES if not check(h)]
        if bad:
            print('выгрузка ключей не от этого рига:', ', '.join(bad), '— python3 tool/rive/rig_keys.py')
            return 1
        print('выгрузки ключей рига: ok')
        return 0
    for hero in [a for a in argv if a in HEROES] or HEROES:
        write(hero)
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
