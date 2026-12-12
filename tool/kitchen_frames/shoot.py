"""Раскадровка мишки за кухонным столом — съёмка стенда `main.dart`.

    python3 tool/kitchen_frames/shoot.py <папка> <герой> <вид> [сценарий,…] [--fps 10] [--base-every 3]

<герой> boy|girl, <вид> child|newborn|baby. Стенд — собранный
`tool/kitchen_frames/main.dart` по адресу KF_URL (по умолчанию
http://127.0.0.1:8170/kf/). Сервер приложения не нужен и не трогается.
Готовые сценарии (есть meta.json) пропускаются; упала вкладка (память) —
сценарий снимается заново, до трёх раз.

Время страницы стоит (ручные часы стенда UX, `tool/ux_test/ttclock.js`):
каждый кадр приложения — ровно 1/60 с, снимок — через 60/fps кадров.
Стенд показывает только рамку CROP кадра кухни (параметр `crop`). Каждый
снимок — два слоя, как на телефоне: холст Flutter (кухня и подложенное
тело; читается ~2 с в программном GL, поэтому каждый --base-every-й кадр —
тело меняется только от вдоха и похлопывания) и холст Rive с прозрачностью
(голова), оба — `toDataURL`.
Голова «ребёнка»-мальчика кладётся со светом кухни (`KitchenBear.warm`,
на телефоне он у головы есть, в браузере — нет; кофта мальчика подогнана
под голову в этом свете). У девочки и малыша свет кухни и у тела, и у
головы — в браузере его нет ни у того, ни у другого, поэтому слои — как есть.

В папке: <сценарий>/f0000.jpg… (рамка — голова и тело над столом, px кадра
кухни 941 × 1672 при dpr 2 ≈ px снимка), h0000.png… (маска головы: альфа и
«мех») и meta.json: время кадра, щель между капюшоном и кофтой (px², см.
`gap`), рамка головы. Листы — `sheet.py`.
"""
import base64
import io
import json
import os
import sys
import time

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(ROOT, 'tool', 'ux_test'))
import ux  # noqa: E402

URL = os.environ.get('KF_URL', 'http://127.0.0.1:8170/kf/')
DPR = 2
CROP = (120, 560, 820, 1070)        # x0, y0, x1, y1 — px кадра кухни
VIEW = ((CROP[2] - CROP[0]) // DPR, (CROP[3] - CROP[1]) // DPR)   # окно стенда, CSS px
WARM = np.array([0.98, 0.955, 0.935])
JS_HEAD = ("() => { const c = document.querySelector('canvas[id^=_rr_]'); "
           "return c ? c.toDataURL('image/png') : null; }")
# Слои над холстом Rive (бутылочка с лапками малыша) Flutter рисует в
# отдельные холсты поверх него — их читать каждый кадр и класть сверху.
JS_OVER = """() => {
  const out = [];
  let seen = 0;
  const walk = (root) => { for (const el of root.querySelectorAll('*')) {
    if (el.tagName === 'CANVAS' && !el.id && el.width > 0) {
      if (seen++ > 0) { const r = el.getBoundingClientRect();
        out.push({x: r.x, y: r.y, url: el.toDataURL('image/png')}); } }
    if (el.shadowRoot) walk(el.shadowRoot); } };
  walk(document);
  return out;
}"""

# холст Flutter (кухня и подложенное тело) — в тени flt-glass-pane
JS_PAGE = """() => {
  let c = null;
  const walk = (root) => { for (const el of root.querySelectorAll('*')) {
    if (!c && el.tagName === 'CANVAS' && !el.id) c = el; if (el.shadowRoot) walk(el.shadowRoot); } };
  walk(document);
  return c ? c.toDataURL('image/png') : null;
}"""

EMO = ['love', 'laugh', 'surprised', 'sad', 'chew', 'lick', 'yawn', 'sleepy', 'upset',
       'tenderness', 'pet', 'tickle']
BONUS = ['bonusStretch', 'bonusEar', 'bonusListen', 'bonusStep', 'bonusShake', 'bonusSigh']
MOODS = ['moodHappy', 'moodSad', 'moodHungry', 'moodSleepy', 'moodDirty']
TRAITS = ['active', 'curious', 'affectionate', 'calm', 'independent', 'reserved']


def scenarios(look):
    """Сценарий → (действия [(с, js)], длина, с)."""
    s = {'idle': ([], 6.0)}
    s['eatA'] = ([(0.2, "ttMeal('happy', false)")], 9.0)
    s['eatB'] = ([(0.2, "ttMeal('happy', true)")], 12.0)
    s['eatLove'] = ([(0.2, "ttMeal('love', false)")], 9.0)
    s['eatSurprise'] = ([(0.2, "ttMeal('surprise', false)")], 11.0)
    s['full23'] = ([(0.2, 'ttRefuse()')], 2.4)
    for e in EMO + BONUS:
        s[e] = ([(0.2, f"ttShow('{e}')")], 4.2)
    for t in TRAITS:
        s['tap_' + t] = ([(0.0, f"ttTrait('{t}')"), (0.6, 'ttTap()')], 4.0)
        s['treat_' + t] = ([(0.0, f"ttTrait('{t}')"), (0.6, "ttShow('treat')")], 4.0)
    for m in MOODS:
        s[m] = ([(0.0, f"ttShow('{m}')")], 7.0)
    if look == 'newborn':
        s['bottle'] = ([(0.2, 'ttBottle()')], 9.0)
    return s


def rgba(url):
    return Image.open(io.BytesIO(base64.b64decode(url.split(',')[1]))).convert('RGBA')


def gap(head_a, body):
    """Щель между головой и телом, px² кадра: точки в полосе низа капюшона,
    которые закрыты «закрытием» объединения головы и тела, но ни головой, ни
    телом не закрыты (видна кухня там, где должна быть ткань)."""
    union = (head_a > 0.5) | body
    closed = ndimage.binary_closing(union, structure=np.ones((3, 3)), iterations=6)
    hole = closed & ~union
    return int(hole.sum())          # при dpr 2 px снимка ≈ px кадра


def main():
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    fps = 10
    if '--fps' in sys.argv:
        fps = int(sys.argv[sys.argv.index('--fps') + 1])
        args.remove(str(fps))
    # холст Flutter (кухня и тело) читается медленно (~2 с в программном GL);
    # тело меняется только от вдоха и похлопывания — читать его каждый N-й кадр
    every = 3
    if '--base-every' in sys.argv:
        every = int(sys.argv[sys.argv.index('--base-every') + 1])
        args.remove(str(every))
    out, hero, look = args[:3]
    wanted = args[3].split(',') if len(args) > 3 else None
    warm = hero == 'boy' and look == 'child'
    sc = scenarios(look)
    names = [n for n in sc if wanted is None or n in wanted]
    x0, y0 = CROP[:2]
    crop = f'&crop={x0},{y0}'

    # фон без мишка — чтобы знать, где лежит тело
    u = ux.UX(viewport=VIEW, dpr=DPR, manual_clock=False, url=f'{URL}?bare=1{crop}')
    u.open()
    time.sleep(2)
    bg = np.asarray(rgba(u.page.evaluate(JS_PAGE)).convert('RGB')).astype(np.int16)
    u.close()

    for name in names:
        d = os.path.join(out, name)
        if os.path.exists(os.path.join(d, 'meta.json')):
            print(f'{name}: уже снят', flush=True)
            continue
        for attempt in range(3):
            try:
                shoot_one(name, sc[name], d, hero, look, fps, every, crop, bg, warm)
                break
            except Exception as e:  # вкладка упала (память) — заново
                print(f'{name}: попытка {attempt + 1} не удалась: {str(e)[:120]}', flush=True)
                time.sleep(5)


def shoot_one(name, scenario, d, hero, look, fps, every, crop, bg, warm):
    acts, length = scenario
    os.makedirs(d, exist_ok=True)
    x0, y0 = CROP[:2]
    u = ux.UX(viewport=VIEW, dpr=DPR, manual_clock=True, seed=20261212,
              url=f'{URL}?hero={hero}&look={look}{crop}')
    try:
        u.open()
        _shoot(u, name, acts, length, d, hero, look, fps, every, bg, warm, x0, y0)
    finally:
        u.close()


def _shoot(u, name, acts, length, d, hero, look, fps, every, bg, warm, x0, y0):
    t0 = time.time()
    while time.time() - t0 < 60 and not u.bear_canvas():
        time.sleep(0.4)
    time.sleep(2.5)
    u.freeze()
    u.step(30)
    c = u.bear_canvas()          # холст головы, CSS px
    hx, hy = round(c['x'] * DPR), round(c['y'] * DPR)   # в окне стенда, px
    # риг не загрузился (память, диск) — холст пуст: снять заново, а не
    # записать кадры без головы
    if not np.asarray(rgba(u.page.evaluate(JS_HEAD)))[..., 3].any():
        raise RuntimeError('голова не нарисована — риг не загрузился')
    meta = {'hero': hero, 'look': look, 'scenario': name, 'fps': fps, 'base_every': every,
            'frames': []}
    sub = 60 // fps
    n = int(round(length * fps))
    pending = sorted(acts)
    for i in range(n + 1):
        t = i / fps
        while pending and pending[0][0] <= t + 1e-9:
            u.page.evaluate('() => ' + pending.pop(0)[1])
        if i:
            u.step(sub)
        if i % every == 0:
            base = rgba(u.page.evaluate(JS_PAGE))
            # кухня не прочиталась (холст чёрный — память, диск): заново
            if np.asarray(base.convert('L')).mean() < 20:
                raise RuntimeError('холст кухни пуст')
        head = rgba(u.page.evaluate(JS_HEAD))
        harr = np.asarray(head).astype(np.float64)
        if warm:
            harr[..., :3] *= WARM
        head = Image.fromarray(harr.clip(0, 255).astype(np.uint8), 'RGBA')
        comp = base.copy()
        comp.alpha_composite(head, (hx, hy))
        for over in u.page.evaluate(JS_OVER):
            comp.alpha_composite(rgba(over['url']), (round(over['x'] * DPR), round(over['y'] * DPR)))
        barr = np.asarray(base.convert('RGB')).astype(np.int16)
        body = np.abs(barr - bg).sum(2) > 30
        ha = Image.new('L', base.size)
        ha.paste(Image.fromarray(harr[..., 3].astype(np.uint8), 'L'), (hx, hy))
        g = gap(np.asarray(ha) / 255, body)
        ys, xs = np.nonzero(harr[..., 3] > 128)
        comp.convert('RGB').save(os.path.join(d, 'f%04d.jpg' % i), quality=93)
        # маска головы для замеров: альфа и «мех» (тёплое — мордочка, уши)
        hm = harr[..., 3]
        fur = (hm > 128) & (harr[..., 0] > harr[..., 2] + 15)
        Image.fromarray(np.dstack([hm, fur * 255]).astype(np.uint8), 'LA').save(
            os.path.join(d, 'h%04d.png' % i))
        meta['frames'].append({'i': i, 't': round(t, 3), 'gap': g,
                               'head': [int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max())]
                               if len(xs) else None, 'head_at': [hx + x0, hy + y0]})
    meta['errors'] = u.errors[:5]
    with open(os.path.join(d, 'meta.json'), 'w', encoding='utf-8') as f:
        json.dump(meta, f, ensure_ascii=False, indent=0)
    gmax = max(fr['gap'] for fr in meta['frames'])
    print(f'{name}: {n + 1} кадров, щель до {gmax:.0f} px²', flush=True)




if __name__ == '__main__':
    main()
