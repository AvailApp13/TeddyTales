"""Приёмка локальных слоёв лапок (шаг А1, docs/paws/plan.md, Р1/Р8) —
отчёт с картинками.

    PYTHONHASHSEED=0 python3 tool/paws/accept_parts.py <папка отчёта> [boy|girl …]

1. Покой: композит всех слоёв в порядке покоя из новых картинок
   (`assets_src/rive/paws/<bear>/`, 8 бит, как пойдут в сборку) против
   композита прежних (31e1897) — для мальчика в вариантах А и Б, для
   девочки. Числа: наибольшая разница премультиплицированного RGBA, на
   сером #808080, на чёрном и белом, цвета (без альфы) там, где прежняя
   альфа ≥ 0,5, и альфы; сколько точек больше 1/255; где они.
2. Добавленные скрытые зоны крупно (×3): каждый новый слой на пурпурном,
   добавленное обведено.
3. Фаза рубчика у шва бок/кофта — из `parts.json`.
4. Для глаз: жёсткий поворот руки (без ключей формы) на 30/60/100° —
   что открывается под рукой (только проверка, не риг), порядок варианта Б:
   рукав, лапа, манжета поверх лапы.
"""
import json
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import common as C  # noqa: E402

GRAY = np.array([128, 128, 128]) / 255.0


def load_new(bear):
    d = os.path.join(C.OUT_DIR, bear)
    def rd(fn):
        p = os.path.join(d, fn)
        return np.asarray(Image.open(p).convert('RGBA')).astype(np.float64) / 255 if os.path.exists(p) else None
    def mk(fn):
        p = os.path.join(d, fn)
        return np.asarray(Image.open(p).convert('L')).astype(np.float64) / 255 if os.path.exists(p) else None
    new = {'shirt': rd('shirt.png'), 'sleeve_l': rd('sleeve_left.png'), 'sleeve_r': rd('sleeve_right.png'),
           'paw_l': rd('paw_left.png'), 'paw_r': rd('paw_right.png'), 'shirt_flat_l': rd('shirt_flat_l.png'),
           'shirt_flat_r': rd('shirt_flat_r.png'), 'hood_shade_l': rd('hood_shade_l.png'),
           'hood_shade_r': rd('hood_shade_r.png')}
    masks = {k: mk(k + '_mask.png') for k in ('cuff_l', 'cuff_r', 'hood_flap_l', 'hood_flap_r')}
    return {k: v for k, v in new.items() if v is not None}, {k: v for k, v in masks.items() if v is not None}


def scaled(lay, m):
    out = lay.copy()
    out[..., 3] = out[..., 3] * m
    return out


def stacks(bear, old, new, masks):
    """Прежний стек и {вариант: новый стек}, снизу вверх, [(имя, слой)]."""
    o = [(n, old[n]) for n in C.REST_ORDER if n in old]
    head = [(n, old[n]) for n in ('hood_lining', 'hood_back', 'ear_l', 'ear_r', 'face') if n in old]
    feet = [('foot_r', old['foot_r']), ('foot_l', old['foot_l']), ('shorts', old['shorts'])]
    sh = [('shirt', new['shirt'])]
    P = {s: ('paw_' + s, new['paw_' + s]) for s in C.SIDES}
    S = {s: ('sleeve_' + s, new['sleeve_' + s]) for s in C.SIDES}
    # манжета и отворот — треугольники, перенесённые из своей сетки (не копия):
    # в покое рукав без манжеты + манжета = рукав
    cuff = {s: ('cuff_' + s, scaled(new['sleeve_' + s], masks['cuff_' + s])) for s in C.SIDES}
    rest = {s: ('sleeve_' + s, scaled(new['sleeve_' + s], 1 - masks['cuff_' + s])) for s in C.SIDES}
    out = {}
    if bear == 'boy':
        shade = [('hood_shade_r', new['hood_shade_r']), ('hood_shade_l', new['hood_shade_l'])]
        flap = {s: ('hood_flap_' + s, scaled(old['hood'], masks['hood_flap_' + s])) for s in C.SIDES}
        hood_rest = ('hood', scaled(old['hood'], 1 - np.maximum(masks['hood_flap_l'], masks['hood_flap_r'])))
        out['boy_A'] = feet + sh + head + [hood_rest, P['r'], S['r'], P['l'], S['l']] + shade + [flap['r'], flap['l']]
        out['boy_A_flap_copied'] = feet + sh + head + [('hood', old['hood']), P['r'], S['r'], P['l'], S['l']] + \
            shade + [flap['r'], flap['l']]
        out['boy_B'] = feet + sh + [rest['r'], rest['l']] + shade + head + [('hood', old['hood'])] + \
            [P['r'], cuff['r'], P['l'], cuff['l']]
        out['boy_B_cuff_copied'] = feet + sh + [S['r'], S['l']] + shade + head + [('hood', old['hood'])] + \
            [P['r'], cuff['r'], P['l'], cuff['l']]
    else:
        hd = [('ear_l', old['ear_l']), ('ear_r', old['ear_r']), ('face', old['face']), ('bow', old['bow'])]
        out['girl'] = feet + sh + [rest['r'], rest['l']] + hd + [P['r'], cuff['r'], P['l'], cuff['l']]
        out['girl_cuff_copied'] = feet + sh + [S['r'], S['l']] + hd + [P['r'], cuff['r'], P['l'], cuff['l']]
    return o, out


def hidden_change(old, st, o):
    """Точки, где менялось только скрытое: у каждого изменившегося слоя
    (кофта, рука, лапа) и новое его содержимое закрыто слоями над ним в новом
    стеке, и прежнее — в прежнем (сквозь них проходит < 2,5 %), — добавленная
    под полупрозрачный край выреза ткань, убранная скрытая лапа."""
    def above(stack):
        t = {}
        acc = np.ones((C.H, C.W))
        for n, lay in reversed(stack):
            t[n] = acc.copy() if n not in t else t[n]
            acc = acc * (1 - lay[..., 3])
        return t
    t_new, t_old = above(st), above(o)
    hid = np.ones((C.H, C.W), bool)
    any_change = np.zeros((C.H, C.W), bool)
    # рука сравнивается целиком (манжета перенесена из неё же), рука и
    # кофта — вместе с тенью кромки над ними (она возвращает снятую тень)
    dark = np.ones((C.H, C.W))
    for n, lay in st:
        if n.startswith('hood_shade_'):
            dark *= 1 - lay[..., 3]
    full = {}
    for n, lay in st:
        if n.startswith('cuff_'):
            sname = 'sleeve_' + n[-1]
            rest = dict(st)[sname]
            full[sname] = C.over(lay, rest)
    for n, lay in st:
        if n not in old or n == 'hood':
            continue
        if n in full:
            lay = full[n]
        if n.startswith(('sleeve_', 'shirt')):
            lay = lay.copy()
            lay[..., :3] *= dark[..., None]
        ol = old[n]
        ch = np.abs(lay[..., :3] * lay[..., 3:4] - ol[..., :3] * ol[..., 3:4]).max(2) > 0.5 / 255
        ch |= np.abs(lay[..., 3] - ol[..., 3]) > 0.5 / 255
        ok = ((lay[..., 3] < 0.002) | (t_new[n] < C.HIDDEN_T)) & ((ol[..., 3] < 0.002) | (t_old[n] < C.HIDDEN_T))
        any_change |= ch
        hid &= ~ch | ok
    return hid & any_change


def metrics(pm0, a0, pm1, a1):
    def over_bg(pm, a, bg):
        return pm + bg * (1 - a[..., None])
    vis = a0 > 0
    res = {}
    d = np.abs(np.concatenate([pm1 - pm0, (a1 - a0)[..., None]], -1)).max(2) * 255
    res['premult_max'] = float(d[vis].max())
    res['premult_px_gt1'] = int((d > 1.0001).sum())
    for name, bg in (('gray', GRAY), ('black', np.zeros(3)), ('white', np.ones(3))):
        dd = np.abs(over_bg(pm1, a1, bg) - over_bg(pm0, a0, bg)).max(2) * 255
        res[name + '_max'] = float(dd.max())
        res[name + '_px_gt1'] = int((dd > 1.0001).sum())
    solid = a0 >= 0.5
    c0 = pm0 / np.maximum(a0, 1e-9)[..., None]
    c1 = pm1 / np.maximum(a1, 1e-9)[..., None]
    dc = np.abs(c1 - c0).max(2) * 255
    res['colour_max_where_alpha_ge_0.5'] = float(dc[solid].max())
    res['colour_px_gt1'] = int((dc[solid] > 1.0001).sum())
    da = (a1 - a0) * 255
    res['alpha_change_min'] = float(da.min())
    res['alpha_change_max'] = float(da.max())
    return res, np.abs(over_bg(pm1, a1, GRAY) - over_bg(pm0, a0, GRAY)).max(2) * 255


def heat(diff, comp, path, box):
    x0, y0, x1, y1 = box
    base = (comp[y0:y1, x0:x1] * 0.5 + 0.25)
    h = np.clip(diff[y0:y1, x0:x1] / 2.0, 0, 1)        # 2/255 → полный красный
    out = base * (1 - h[..., None]) + np.array([1, 0, 0]) * h[..., None]
    out[diff[y0:y1, x0:x1] > 1.0001] = [1, 1, 0]
    Image.fromarray((out * 255).astype(np.uint8)).quantize(96).save(path, optimize=True)


def magenta(lay, box, sc, outline=None, extra=None):
    x0, y0, x1, y1 = box
    c = lay[y0:y1, x0:x1]
    bg = np.array([1.0, 0, 0.6])
    rgb = c[..., :3] * c[..., 3:4] + bg * (1 - c[..., 3:4])
    img = Image.fromarray((rgb * 255 + 0.5).astype(np.uint8)).resize(((x1 - x0) * sc, (y1 - y0) * sc), Image.NEAREST)
    d = ImageDraw.Draw(img)
    for mask, col in ((outline, (255, 255, 0)), (extra, (0, 255, 255))):
        if mask is None:
            continue
        mm = mask[y0:y1, x0:x1]
        e = mm & ~ndimage.binary_erosion(mm)
        for y, x in zip(*np.nonzero(e)):
            d.rectangle([x * sc, y * sc, x * sc + sc - 1, y * sc + sc - 1], fill=col)
    return img


def rotate_layer(lay, A_art, theta_deg, side):
    """Жёсткий поворот слоя вокруг оси A (артборд) на θ — подъём руки."""
    ax, ay = C.to_px(*A_art)
    th = math.radians(theta_deg) * (1 if side == 'l' else -1)
    # подъём левой руки (по экрану) — по часовой на экране (y вниз): угол растёт
    c, s = math.cos(th), math.sin(th)
    # обратное отображение: исходная точка = R(−θ)·(p − A) + A
    a, b = c, s
    d_, e = -s, c
    out = []
    for ch in range(4):
        src = lay[..., ch] * (lay[..., 3] if ch < 3 else 1)
        im = Image.fromarray(src.astype(np.float32), 'F')
        tx = ax - a * ax - b * ay
        ty = ay - d_ * ax - e * ay
        out.append(np.asarray(im.transform((C.W, C.H), Image.AFFINE, (a, b, tx, d_, e, ty),
                                           resample=Image.BILINEAR)))
    pm = np.stack(out, -1)
    al = np.clip(pm[..., 3], 0, 1)
    rgb = pm[..., :3] / np.maximum(al, 1e-6)[..., None]
    return np.dstack([np.clip(rgb, 0, 1), al])


def shoulder_check(old, new, G):
    """Плечо под капюшоном/головой: по столбцам от касательной шапки до
    середины — на сколько ед. над кромкой кофта идёт без разрыва (п. Р1:
    ≥ 70). Столбцы, где под кромкой нет кофты (над плечом фон), — отдельно."""
    cover = 1 - C.transmittance(old, ['hood', 'face', 'hood_back', 'hood_lining', 'bow', 'ear_l', 'ear_r'])
    head = cover > 0.5
    out = {}
    for s in C.SIDES:
        tx, _ = C.to_px(*G['C'][s][0])
        cols = range(int(tx), 667) if s == 'l' else range(667, int(tx) + 1)
        hs, none = [], 0
        for x in cols:
            ys = np.nonzero(head[:1300, x])[0]
            if not len(ys):
                continue
            ye = ys.max()
            col = new['shirt'][:ye + 1, x, 3] > 0.5
            if not col[ye - 2]:
                none += 1
                continue
            y = ye
            while y > 0 and col[y - 1]:
                y -= 1
            hs.append((ye - y) * C.K)
        hs = np.array(hs)
        out[s] = {'columns_with_shirt_at_edge': int(len(hs)), 'ge_70wu': int((hs >= 70).sum()),
                  'median_wu': round(float(np.median(hs)), 1), 'columns_background_above_shoulder': none}
    return out


def main():
    out_dir = sys.argv[1] if len(sys.argv) > 1 else os.path.join(C.OUT_DIR, 'report')
    os.makedirs(out_dir, exist_ok=True)
    geo = json.load(open(C.GEOMETRY, encoding='utf-8'))
    report = {}
    for bear in (sys.argv[2:] or ['boy', 'girl']):
        G = geo[bear]
        old = C.load_sources(bear)
        new, masks = load_new(bear)
        info = json.load(open(os.path.join(C.OUT_DIR, bear, 'parts.json'), encoding='utf-8'))
        o, variants = stacks(bear, old, new, masks)
        pm0, a0 = C.composite([lay for _, lay in o])
        comp0 = pm0 + GRAY * (1 - a0[..., None])
        Image.fromarray((np.clip(comp0, 0, 1) * 255 + 0.5).astype(np.uint8)).crop((150, 650, 1200, 1830)).save(
            os.path.join(out_dir, f'{bear}_rest_31e1897.jpg'), quality=90)
        rep = {}
        for vname, st in variants.items():
            pm1, a1 = C.composite([lay for _, lay in st])
            res, diff = metrics(pm0, a0, pm1, a1)
            hc = hidden_change(old, st, o)
            big = diff > 1.0001
            res['gt1_in_hidden_change'] = int((big & hc).sum())
            res['gt1_elsewhere'] = int((big & ~hc).sum())
            res['max_elsewhere_gray'] = float(diff[~hc].max())
            res['max_in_hidden_change_gray'] = float(diff[hc].max()) if hc.any() else 0.0
            c0 = pm0 / np.maximum(a0, 1e-9)[..., None]
            c1 = pm1 / np.maximum(a1, 1e-9)[..., None]
            dc = np.abs(c1 - c0).max(2) * 255
            res['colour_max_elsewhere_alpha_ge_0.5'] = float(dc[(a0 >= 0.5) & ~hc].max())
            ys, xs = np.nonzero(big & ~hc)
            if len(xs):
                res['gt1_elsewhere_bbox_art'] = [round(float(C.K * xs.min() + C.TX), 1), round(float(C.K * ys.min() + C.TY), 1),
                                                 round(float(C.K * xs.max() + C.TX), 1), round(float(C.K * ys.max() + C.TY), 1)]
            rep[vname] = res
            if not vname.endswith('_copied'):
                heat(diff, comp0, os.path.join(out_dir, f'{bear}_{vname}_diff.png'), (150, 820, 1200, 1830))
        # где новые слои закрыты одним слоем 252 (мальчик): t = 0,012
        report[bear] = {'rest_identity': rep, 'shoulder_under_head': shoulder_check(old, new, G)}

        # 2. скрытые зоны крупно
        crops = {}
        for s in C.SIDES:
            A = G['axis'][s]
            cx, cy = C.to_px(*A)
            sh_box = (int(cx - 90), int(cy - 110), int(cx + 90), int(cy + 180))
            o_sh, n_sh = old['shirt'], new['shirt']
            dd = np.abs(n_sh[..., :3] * n_sh[..., 3:4] - o_sh[..., :3] * o_sh[..., 3:4]).max(2)
            dd = np.maximum(dd, np.abs(n_sh[..., 3] - o_sh[..., 3]))
            changed = ndimage.gaussian_filter(dd, 3) > 4 / 255
            changed = ndimage.binary_fill_holes(ndimage.binary_opening(changed, iterations=2))
            img = magenta(n_sh, sh_box, 3, outline=changed)
            fn = f'{bear}_shirt_{s}_x3.png'
            img.save(os.path.join(out_dir, fn))
            crops[fn] = ('кофта: жёлтый контур — новое и заменённое (полоса реглана из рукава, плечо под '
                         'капюшоном/головой, бок до C_s, зона под шапкой; у девочки — вместо дорисовки «по рукаву»)')
            sl = new['sleeve_' + s]
            img = magenta(sl, sh_box, 3, outline=(old['sleeve_' + s][..., 3] > 0.5) & ~(sl[..., 3] > 0.5))
            fn = f'{bear}_sleeve_{s}_x3.png'
            img.save(os.path.join(out_dir, fn))
            crops[fn] = 'рука: жёлтый — что ушло из рукава в кофту (полоса реглана)'
            pw = new['paw_' + s]
            ys, xs = np.nonzero(pw[..., 3] > 0.02)
            pb = (xs.min() - 10, ys.min() - 10, xs.max() + 10, ys.max() + 10)
            fur = (pw[..., 3] > 0.5) & (old['sleeve_' + s][..., 3] > 0.5)
            img = magenta(pw, pb, 3, outline=fur)
            fn = f'{bear}_paw_{s}_x3.png'
            img.save(os.path.join(out_dir, fn))
            crops[fn] = 'лапа: жёлтый — ровный мех под манжетой'
            img = magenta(old['paw_' + s], pb, 3)
            img.save(os.path.join(out_dir, f'{bear}_paw_{s}_old_x3.png'))
            if 'hood_shade_' + s in new:
                a = new['hood_shade_' + s][..., 3]
                box = (int(cx - 60), int(cy - 60), int(cx + 60), int(cy + 30))
                x0, y0, x1, y1 = box
                v = np.clip(a[y0:y1, x0:x1] / max(a.max(), 1e-6), 0, 1)
                Image.fromarray((v * 255).astype(np.uint8)).resize(((x1 - x0) * 3, (y1 - y0) * 3), Image.NEAREST).save(
                    os.path.join(out_dir, f'{bear}_hood_shade_{s}_x3.png'))
                crops[f'{bear}_hood_shade_{s}_x3.png'] = f'тень кромки a(x), белое = {a.max():.3f}'
        # 4. жёсткий поворот руки: что открывается (вариант Б / девочка)
        for th in (30, 60, 100):
            st = [old['foot_r'], old['foot_l'], old['shorts'], new['shirt']]
            arms = []
            for s in ('r', 'l'):
                A = G['axis'][s]
                cuff = scaled(new['sleeve_' + s], masks['cuff_' + s])
                rest = scaled(new['sleeve_' + s], 1 - masks['cuff_' + s])
                # порядок варианта Б / девочки: рукав, лапа, манжета поверх лапы
                arms += [rotate_layer(rest, A, th, s), rotate_layer(new['paw_' + s], A, th, s),
                         rotate_layer(cuff, A, th, s)]
            if bear == 'boy':
                st += arms + [old[n] for n in ('hood_lining', 'hood_back', 'ear_l', 'ear_r', 'face', 'hood')]
            else:
                st += arms + [old['ear_l'], old['ear_r'], old['face'], old['bow']]
            pm, a = C.composite(st)
            for bgname, bg in (('red', np.array([0.85, 0.1, 0.1])),):
                comp = pm + bg * (1 - a[..., None])
                im = Image.fromarray((np.clip(comp, 0, 1) * 255 + 0.5).astype(np.uint8)).crop((150, 650, 1200, 1500))
                im.convert('RGB').save(os.path.join(out_dir, f'{bear}_rigid_{th:03d}_{bgname}.jpg'), quality=88)
        report[bear]['crops'] = crops
        report[bear]['rib_phase'] = info['shirt']['rib_phase']
        report[bear]['parts'] = {k: v for k, v in info.items() if k not in ('shirt',)}
        report[bear]['parts']['shirt'] = {k: v for k, v in info['shirt'].items() if not k.startswith(('shift_', 'rib_'))}
    with open(os.path.join(out_dir, 'acceptance.json'), 'w', encoding='utf-8') as f:
        json.dump(report, f, ensure_ascii=False, indent=1)
    for bear in report:
        for v, r in report[bear]['rest_identity'].items():
            print(bear, v, r)
        ph = report[bear]['rib_phase']
        if ph:
            rib = [p for p in ph if p['ribs']]
            sh = np.array([p['shift_periods'] for p in rib])
            print(bear, 'фаза рубчика (отрезки шва, где у старой ткани есть рубчик):',
                  int((np.abs(sh) <= 0.25).sum()), 'из', len(sh), '≤ 0,25 периода; max |сдвиг|',
                  round(float(np.abs(sh).max()), 3) if len(sh) else None, '; отрезков без рубчика (ворс):', len(ph) - len(rib))
    print('→', out_dir)


if __name__ == '__main__':
    main()
