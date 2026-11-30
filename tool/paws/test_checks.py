"""Самопроверка проверок лапок (мутации; fix_boy 30.11).

    PAWS_REF=<эталон 31e1897> python3 tool/paws/test_checks.py <проект сборки>

Проект копируется, в копии портится то, что проверки обязаны поймать, и
`check_motion` должен это найти, а на целом проекте — нет:
- дыра 18×18 ед. в кофте у бока (345, 640) — в покое её закрывает рукав,
  на подъёме левой руки она открывается (находка проверки А1: прежние
  `holes` / `reserve` смотрели только у оси и у P);
- полупрозрачное пятно (α 0,4) там же — `reserve`.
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


def main():
    project = os.path.abspath(sys.argv[1])
    ref = C.ref_project()
    ok = True
    base = C.check_motion(project, ref, 'B', frames(project))
    print('целый проект:', {k: base[k] for k in ('holes', 'reserve')})
    ok &= not base['holes'] and not base['reserve']
    for alpha, name in ((0.0, 'дыра'), (0.4, 'полупрозрачное пятно')):
        work, dst = mutate(project, alpha)
        try:
            r = C.check_motion(dst, ref, 'B', frames(dst))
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
