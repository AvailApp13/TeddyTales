"""Сердце «Любви» у малыша — список по TestFlight 12.12, п. 13.

    PYTHONHASHSEED=0 python3 tool/rive/face_v2.py        # сборка мальчика — ставится сама
    PYTHONHASHSEED=0 python3 tool/rive/face_v2_girl.py   # девочки — так же (`face_v2.install`)

Заказчик 13.12: «Нажимаю на „Любовь“ — сердце, что было ранее, у неё не
светится, и у мальчика оно пропало». Оба героя на его счетах —
новорождённые: в игровой сидит малыш стадий 1–2 (`NurseryBaby`), у
девочки — с 12.12 («Вариант №1»), до того она и на стадии 1 стояла
«ребёнком» с сердцем на груди. У малыша от рига только голова
(`headOnly`): тело рига гасит поза `pose_body_off`, под головой —
картинка тела малыша. Сердце, его ореол и розовый отсвет на подбородке
(`face_v2.parts`) с 26.10 гаснут вместе с телом (`rr.BODY_IMAGES`: на кухне
и в кровати тело закрыто столом и одеялом) — у малыша в «Любви» их не было
никогда. Ночные правки 12→13.12 к сердцу отношения не имеют: его слои,
сетки, веса, картинки, место в порядке отрисовки и ключи `emo_love` у
рига до ночи (f17aab1) и после — те же.

Что здесь:
- **`pose_body_off_heart`** (поздняя правка `rr.LATE`) — та же поза, что
  `pose_body_off`, но сердце, ореол и отсвет она не трогает: их ставит
  `emo_love`. Её ставит приложение, где тело малыша — картинка на виду
  (`NurseryBaby`: игровая, коврик в ванной; `RiveBearTrial.heartOnBody`).
  Кухня, кровать, колыбель — по-прежнему `pose_body_off`.
- **Проверка сборки** (`rr.CHECKS`, `check`): в «Любви» сердце и ореол
  загораются во всю силу и гаснут к концу; прозрачность сердца не ключует
  больше никто (петли, выбор вида глаза, рты, лапки — их ставит приложение
  поверх клипа), их родителей — тоже; сердце над кофтой; `pose_body_off`
  гасит сердце, `pose_body_off_heart` — то же тело без сердца. Не так —
  сборка падает.
"""
import copy

HEART = ('face_heart_img', 'face_heart_glow_img', 'face_heart_bounce_img')
# «Любовь» и позы тела — единственные, кто ставит прозрачность сердца
HEART_KEYED_BY = ('emo_love', 'pose_body_off')
POSE = 'pose_body_off'
POSE_HEART = 'pose_body_off_heart'
OPACITY = '18'
# сердце и ореол в «Любви» — во всю силу (ключ 1,0 в выражениях `love`,
# `love_beam`, `clips_v2.py`)
LOVE_TOP = 0.99


def _anims(ab):
    return {a.get('name'): a for a in ab.iter('LinearAnimation')}


def _ids(root):
    return {e.get('name'): e.get('id') for e in root.iter() if e.get('name') and e.get('id')}


def body_heart_pose(ctx):
    """`pose_body_off_heart`: копия `pose_body_off` без сердца — сразу за ней."""
    ab = ctx['ab']
    anims = _anims(ab)
    if POSE_HEART in anims:
        ab.remove(anims[POSE_HEART])
    off = anims[POSE]
    heart = {i for n, i in _ids(ctx['root']).items() if n in HEART}
    pose = copy.deepcopy(off)
    pose.set('name', POSE_HEART)
    pose.attrib.pop('id', None)
    for ko in list(pose.findall('KeyedObject')):
        if ko.get('objectId') in heart:
            pose.remove(ko)
    ab.insert(list(ab).index(off) + 1, pose)


def install(rr):
    """Поза тела без сердца — поздней правкой, проверка — к проверкам сцены."""
    rr.LATE.append(body_heart_pose)
    rr.CHECKS.append(check)


def _opacity_keys(anim, oid):
    out = []
    for ko in anim.findall('KeyedObject'):
        if ko.get('objectId') != oid:
            continue
        for kp in ko.findall('KeyedProperty'):
            if kp.get('propertyKey') == OPACITY:
                out += [(int(float(k.get('frame', 0))), float(k.get('value', 0)))
                        for k in kp if k.tag.startswith('KeyFrame')]
    return sorted(out)


def check(root):
    """Сердце «Любви» на месте (п. 13 списка по TestFlight 12.12)."""
    ab = next(root.iter('Artboard'))
    anims = _anims(ab)
    ids = _ids(root)
    by_id = {e.get('id'): e for e in root.iter() if e.get('id')}
    parent = {c: p for p in root.iter() for c in p}
    bad = []
    for name in HEART:
        if name not in ids:
            bad.append(f'нет слоя {name}')
    if bad:
        raise SystemExit('сердце «Любви»: ' + '; '.join(bad))
    love = anims.get('emo_love')
    if love is None:
        raise SystemExit('сердце «Любви»: нет клипа emo_love')
    off = anims.get(POSE)
    for name in HEART:
        el = by_id[ids[name]]
        keys = _opacity_keys(love, ids[name])
        if float(el.get('opacity', 1)) != 0:
            bad.append(f'{name}: в покое видно (прозрачность {el.get("opacity")})')
        if not keys:
            bad.append(f'{name}: emo_love не ключует прозрачность')
            continue
        top = max(v for _, v in keys)
        if top < LOVE_TOP:
            bad.append(f'{name}: в «Любви» не загорается (наибольшая прозрачность {top:.2f})')
        if keys[0][1] > 0.01 or keys[-1][1] > 0.01:
            bad.append(f'{name}: «Любовь» начинается или кончается с сердцем ({keys[0][1]:.2f} … {keys[-1][1]:.2f})')
        # прозрачность сердца и его родителей — больше ничья: петли, выбор
        # вида глаза, рты, лапки ложатся поверх клипа и погасили бы его
        chain = [ids[name]]
        p = parent.get(el)
        while p is not None and p.tag != 'Artboard':
            if p.get('id'):
                chain.append(p.get('id'))
            p = parent.get(p)
        for an, anim in anims.items():
            for oid in chain:
                if not _opacity_keys(anim, oid):
                    continue
                own = oid == ids[name]
                if own and an in HEART_KEYED_BY + (POSE_HEART,):
                    continue
                who = name if own else f'родитель {by_id[oid].get("name") or oid}'
                bad.append(f'{an} ключует прозрачность: {who}')
        if off is None or [v for _, v in _opacity_keys(off, ids[name])] != [0.0]:
            bad.append(f'{name}: {POSE} не гасит (кухня, кровать)')
    # сердце и ореол — над кофтой (раньше в списке родителя — выше на экране)
    shirt = next((by_id[i] for n, i in ids.items() if n == 'shirt_img'), None)
    for name in ('face_heart_img', 'face_heart_glow_img'):
        el = by_id[ids[name]]
        holder = parent.get(el)
        if shirt is None or parent.get(shirt) is not holder:
            bad.append(f'{name}: не рядом с кофтой (shirt_img)')
        elif list(holder).index(el) > list(holder).index(shirt):
            bad.append(f'{name}: под кофтой')
    pose = anims.get(POSE_HEART)
    if pose is None:
        bad.append(f'нет позы {POSE_HEART}: у малыша (тело — картинка) сердце гаснет вместе с телом')
    elif off is not None:
        heart = {ids[n] for n in HEART}
        want = {ko.get('objectId') for ko in off.findall('KeyedObject')} - heart
        got = {ko.get('objectId') for ko in pose.findall('KeyedObject')}
        if got != want:
            bad.append(f'{POSE_HEART}: не то же тело, что {POSE}, без сердца '
                       f'(лишние {sorted(got - want)[:3]}, нет {sorted(want - got)[:3]})')
    if bad:
        raise SystemExit('сердце «Любви» (п. 13 списка по TestFlight 12.12): ' + '; '.join(bad))
    print('сердце «Любви»: ok')
