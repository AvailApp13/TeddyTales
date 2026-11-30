"""Самопроверка проверок лапок (мутации; fix_boy 30.11).

    PAWS_REF=<эталон 31e1897> python3 tool/paws/test_checks.py <проект сборки>

Проект копируется, в копии портится то, что проверки обязаны поймать, и
`check_motion` должен это найти, а на целом проекте — нет:
- дыра 18×18 ед. в кофте у бока (345, 640) — в покое её закрывает рукав,
  на подъёме левой руки она открывается (находка проверки А1: прежние
  `holes` / `reserve` смотрели только у оси и у P);
- полупрозрачное пятно (α 0,4) там же — `reserve`;
- рука без ластовицы подмышки (метаданные `paws_underarm.json` убраны:
  прежняя «жёсткая рука», узкий корень — замечание заказчика 30.11) —
  `check_width` на позах лестницы; целый проект её проходит;
- ключ утверждённого клипа (`emo_upset`, `e_arm_l1`, +0,05 рад) —
  `check_angles` (сравнение от покоя кости, решение 30.11); целый проходит.
"""
import os
import shutil
import sys
import tempfile
import xml.etree.ElementTree as ET

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import checks as C  # noqa: E402

FRAMES = (15, 30)


def frames(project):
    return [(f'raise_l_{th:03d}', dict(pose=C.raise_pose_keys(project, 'l', th)), True) for th in FRAMES]


def mutate(project, alpha):
    work = tempfile.mkdtemp(prefix='paws_mut_')
    dst = os.path.join(work, 'bear')
    shutil.copytree(project, dst, symlinks=True)
    root = ET.parse(os.path.join(dst, 'scene.rml')).getroot()
    img = next(e for e in root.iter('Image') if e.get('name') == 'shirt_img')
    asset = next(a for a in root.iter('ImageAsset') if a.get('id') == img.get('assetId'))
    fn = os.path.join(dst, asset.get('file'))
    if os.path.islink(fn):
        os.unlink(fn)
        shutil.copy(os.path.join(project, asset.get('file')), fn)
    t = np.asarray(Image.open(fn).convert('RGBA')).copy()
    cx, cy = (345 - 85.9289) / 0.6298, (640 + 149.3001) / 0.6298
    h = 9 / 0.6298
    t[int(cy - h):int(cy + h), int(cx - h):int(cx + h), 3] = int(round(alpha * 255))
    Image.fromarray(t, 'RGBA').save(fn)
    return work, dst


def linked_copy(project, skip=(), edit=None):
    """Копия проекта ссылками на файлы, кроме skip (их нет) и scene.rml,
    если edit (функция корня XML → правка)."""
    work = tempfile.mkdtemp(prefix='paws_mut_')
    dst = os.path.join(work, 'bear')
    os.makedirs(dst)
    for n in os.listdir(project):
        if n in skip or (edit and n == 'scene.rml'):
            continue
        os.symlink(os.path.join(project, n), os.path.join(dst, n))
    if edit:
        tree = ET.parse(os.path.join(project, 'scene.rml'))
        edit(tree.getroot())
        tree.write(os.path.join(dst, 'scene.rml'), encoding='utf-8')
    return work, dst


def nudge_approved(root):
    ids = {e.get('id'): e.get('name') for e in root.iter() if e.get('name')}
    for an in root.iter('LinearAnimation'):
        if an.get('name') != 'emo_upset':
            continue
        for ko in an.findall('KeyedObject'):
            if ids.get(ko.get('objectId')) != 'e_arm_l1':
                continue
            for kp in ko.findall('KeyedProperty'):
                if kp.get('propertyKey') == '15':
                    kf = next(k for k in kp if k.tag == 'KeyFrameDouble')
                    kf.set('value', repr(float(kf.get('value', 0)) + 0.05))
                    return
    raise SystemExit('в emo_upset нет поворота e_arm_l1')


def main():
    project = os.path.abspath(sys.argv[1])
    ref = C.ref_project()
    ok = True
    import arm_keys
    w = C.check_width(project, thetas=arm_keys.POSES, sides=('l', 'r'))
    print('ширина, целый проект:', 'прошёл' if w['passed'] else f'НЕ ПРОШЁЛ {w["fails"]}')
    ok &= w['passed']
    work, dst = linked_copy(project, skip=('paws_underarm.json',))
    try:
        w = C.check_width(dst, thetas=arm_keys.POSES, sides=('l', 'r'))
    finally:
        shutil.rmtree(work, ignore_errors=True)
    print('ширина, рука без ластовицы:', f'поймано ({len(w["fails"])} кадров)' if not w['passed'] else 'НЕ ПОЙМАНО')
    ok &= not w['passed']
    a = C.check_angles(project, ref)
    print('углы, целый проект:', 'прошёл' if a['passed'] else f'НЕ ПРОШЁЛ {a["approved_changed_clips"]}')
    ok &= a['passed']
    work, dst = linked_copy(project, edit=nudge_approved)
    try:
        a = C.check_angles(dst, ref)
    finally:
        shutil.rmtree(work, ignore_errors=True)
    print('углы, ключ emo_upset +0,05:', 'поймано' if 'emo_upset' in a['approved_changed_clips'] else 'НЕ ПОЙМАНО')
    ok &= 'emo_upset' in a['approved_changed_clips']
    base = C.check_motion(project, ref, frames(project))
    print('целый проект:', {k: base[k] for k in ('holes', 'reserve')})
    ok &= not base['holes'] and not base['reserve']
    for alpha, name in ((0.0, 'дыра'), (0.4, 'полупрозрачное пятно')):
        work, dst = mutate(project, alpha)
        try:
            r = C.check_motion(dst, ref, frames(dst))
        finally:
            shutil.rmtree(work, ignore_errors=True)
        caught = bool(r['holes'] or r['reserve'])
        print(f'{name}: holes {r["holes"]}, reserve {r["reserve"]} — {"поймано" if caught else "НЕ ПОЙМАНО"}')
        ok &= caught
    print('самопроверка:', 'прошла' if ok else 'НЕ ПРОШЛА')
    if not ok:
        raise SystemExit(1)


if __name__ == '__main__':
    main()
