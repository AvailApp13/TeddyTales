"""Характер заново — петли `idle_trait_*` и реакции `reaction_trait_*` на лице
v2, у мальчика и у девочки (список по TestFlight 12.12, пункты 3.11 и 3.13).

Заказчик 12.12 по плиткам 25–32: «сидит, нет действия», «непонятно, нет
действий», «все одинаковые, как будто ничего не меняется». Разбор по кадрам
(листы `docs/plan-2026-12-12/work/traits/`): петли характера и реакции
оставались клипами 27.09 — лицо v1 (у петель, кроме «Спокойного» мальчика,
и у всех двенадцати реакций), размах 2–7 ед. артборда (≈ 0,5–2 пт на
телефоне, меньше обычного дыхания покоя). На экране характеры не отличались
ни друг от друга, ни от покоя — та же беда, что у разбивок покоя до 11.12
(`clips_bonus_v2.py`).

Стало — тот же замысел каждого характера (описания 27.09 в `rebuild_rig.py`
и `girl_emotions.py`), но читается с одного взгляда:
- лицо — выражения v2 (`face_v2`), как у всех эмоций; петли — `loop_face`,
  реакции — свой клип с лицом (`clips_bonus_v2.clip`: один хозяин лица);
- видимое движение — головой (наклон до 0,11 рад, поворот в капюшоне до
  12,5 ед.), лицом, ушами, подпрыгиванием (стоя; сидя таз прибит — так в
  приложении); таз вбок и грудь в петлях — не больше прежнего (до 3 ед. и
  0,02 рад): сидя тело спрятано, и голова иначе ехала бы над нарисованной
  кофтой (кухня, малыш);
- у девочки грудь в петлях не наклоняется, плечики — только вместе
  (заказчик 14.10: «волна через плечи»), головой не трясёт; юбочка
  отвечает подскокам;
- у мальчика уши ×BOY_EAR_TRAIT: уши по игрушке пришиты к капюшону коротким
  стыком (`clips_bonus_v2.BOY_EAR*`, `boy_ears.py`).

Правила рига те же: нижнее веко глаз не поднимает (`check_eyes`), рот один
(`check_mouths`, рты-полости растут из шва), длины реакций прежние (кухня
ведёт цепочку еды по «доиграл»).

    PYTHONHASHSEED=0 python3 tool/rive/face_v2.py        # мальчик
    PYTHONHASHSEED=0 python3 tool/rive/face_v2_girl.py   # девочка
"""
import face_v2 as fv
import rebuild_rig as rr
from clips_bonus_v2 import clip, mirror, scaled, shrug

EI, EO, EIN, LIN = rr.EI, rr.EO, rr.EIN, rr.LIN
X, Y, SX, SY, R = rr.Emo.X, rr.Emo.Y, rr.Emo.SX, rr.Emo.SY, rr.Emo.R
MB, MH, MW = rr.mbump, rr.mhold, rr.mwave

# Уши мальчика: доля размаха ушей девочки (стык с капюшоном — как
# `clips_bonus_v2.BOY_EAR_LISTEN`).
BOY_EAR_TRAIT = 0.4


# --- Помощники петель -------------------------------------------------------------
def _late(k, start=0.7):
    """Изгиб дужки ◠ — только в конце закрытия (0 до start, затем до 1):
    дужка выгибается, когда бусина под ней уже погасла (check_arc_flat)."""
    return max(0.0, (k - start) / (1.0 - start))


def _ears(sp, girl, l1=None, l2=None):
    """Уши зеркально (у левого плюс — вниз-наружу, минус — торчком)."""
    k = 1.0 if girl else BOY_EAR_TRAIT
    if l1:
        sp[('ear_l1', R)] = lambda t: k * l1(t)
        sp[('ear_r1', R)] = lambda t: -k * l1(t)
    if l2:
        sp[('ear_l2', R)] = lambda t: k * l2(t)
        sp[('ear_r2', R)] = lambda t: -k * l2(t)


def _ear(sp, girl, side, fn, part=1):
    """Одно ухо: fn(t) — минус торчком (у правого знак зеркальный сам)."""
    k = 1.0 if girl else BOY_EAR_TRAIT
    s = 1.0 if side == 'l' else -1.0
    prev = sp.get((f'ear_{side}{part}', R))
    sp[(f'ear_{side}{part}', R)] = (lambda t: s * k * fn(t)) if prev is None else \
        (lambda t: prev(t) + s * k * fn(t))


def _clav(sp, fn, arms=0.35):
    """Плечи вместе (у девочки иначе — «волна через плечи»); руки висят:
    плечо руки обратно на долю arms."""
    sp[('clav_l', R)] = fn
    sp[('clav_r', R)] = lambda t: -fn(t)
    if arms:
        sp[('arm_l1', R)] = lambda t: -arms * fn(t - 2)
        sp[('arm_r1', R)] = lambda t: arms * fn(t - 2)


def _add(sp, key, fn):
    prev = sp.get(key)
    sp[key] = fn if prev is None else (lambda t: prev(t) + fn(t))


def _bobs(t, step, w, first=0):
    return sum(MB(t, c, w) for c in range(first, rr.MOOD_T, step))


# --- Петли характера (12 с) ---------------------------------------------------------
def trait_active(girl):
    """Активный: бодрый, всё время пружинит на носочках (раз в 0,75 с) —
    плечи и уши подпрыгивают вместе, голова высоко, весело оглядывается по
    сторонам; глаза широко, бровки вверх, улыбка; раз за петлю радостно
    подпрыгивает — улыбка во весь рот, глаза-дужки."""
    def mood():
        sp = {}
        bob = lambda t: _bobs(t, 45, 13, 10)
        look = lambda t: (MH(t, 60, 150, 12) - MH(t, 200, 290, 12) + MH(t, 340, 430, 12)
                          - MH(t, 470, 550, 12))
        prep = lambda t: MB(t, 598, 10)
        hop = lambda t: MB(t, 622, 14)
        land = lambda t: MB(t, 646, 10)
        joy = lambda t: MB(t, 628, 46)
        sp[('hips', Y)] = lambda t: -6.0 * bob(t) + 7.0 * prep(t) - 26.0 * hop(t) + 5.0 * land(t)
        # плечи и руки — чуть-чуть: подъём плеча с вдохом прыжка (связка
        # дыхания) рвал кофту у подмышки (щель с фоном, проверка лапок
        # `armpit_gap`); прыжок читается тазом, ушами и улыбкой
        sp[('breath', SY)] = lambda t: 0.012 * bob(t - 2) + 0.03 * hop(t - 2)
        _clav(sp, lambda t: 0.008 * bob(t - 2) + 0.02 * hop(t - 2), arms=0.0)
        sp[('arm_l1', R)] = lambda t: 0.01 * bob(t - 3) + 0.02 * hop(t - 2)
        sp[('arm_r1', R)] = lambda t: -0.01 * bob(t - 3) - 0.02 * hop(t - 2)
        sp[('face', Y)] = lambda t: 9.0 * look(t)
        sp[('face', X)] = lambda t: 3.0 + 4.0 * hop(t)
        sp[('head', R)] = lambda t: 0.06 * look(t - 4)
        sp[('hood2', R)] = lambda t: -0.04 * look(t - 10) + 0.02 * bob(t - 6) + 0.06 * MB(t, 630, 14)
        # уши за пружинкой — едва заметно (заказчик 12.12: «часто двигает
        # ушами, нужно снизить частоту», п. 6): заметное движение ушей — только
        # на прыжке, раз за петлю
        _ears(sp, girl, l1=lambda t: -0.14 + 0.012 * bob(t - 5) - 0.12 * MB(t, 626, 12) + 0.1 * MB(t, 650, 10),
              l2=lambda t: -0.05 + 0.01 * bob(t - 8) + 0.08 * MB(t, 654, 12))
        if girl:
            sp[('skirt_l', R)] = lambda t: 0.03 * bob(t - 6) + 0.09 * MB(t, 632, 14) - 0.04 * MB(t, 652, 10)
            sp[('skirt_r', R)] = lambda t: -0.03 * bob(t - 6) - 0.09 * MB(t, 632, 14) + 0.04 * MB(t, 652, 10)
        ex = {'p_smile': 1.0, 'p_smile_wide': 1.0, 'cheek': 3.5, 'cheek_sy': 0.05, 'muzzle': 0.8, 'corner': 2.5,
              'corner_out': 1.5, 'blush': 0.3, 'wide': 0.07, 'rim': 0.4, 'bup': 2.5, 'arc': 1.0, 'arch': 6.0}
        j = joy
        # улыбка всё время между мягкой и широкой «ω», на прыжке — широкая
        mod = {'p_smile': lambda t: 0.55 * (1.0 - j(t)), 'p_smile_wide': lambda t: 0.45 + 0.55 * j(t),
               'cheek': lambda t: (2.5 + 1.0 * j(t)) / 3.5, 'cheek_sy': lambda t: (0.035 + 0.015 * j(t)) / 0.05,
               'muzzle': lambda t: (0.55 + 0.25 * j(t)) / 0.8, 'corner': lambda t: (1.7 + 0.8 * j(t)) / 2.5,
               'corner_out': lambda t: 0.5 + 0.5 * j(t), 'blush': lambda t: (0.15 + 0.15 * j(t)) / 0.3,
               'wide': lambda t: 1.0 - j(t), 'rim': lambda t: 1.0 - j(t),
               # изгиб дужки — позже закрытия (п. 2 списка 12.12, check_arc_flat):
               # между ключами бусина ещё на 1–2 % видна, когда дужка уже гнулась
               'arc': lambda t: min(1.0, 1.6 * j(t)), 'arch': lambda t: _late(min(1.0, 1.6 * j(t)))}
        return fv.loop_face(sp, ex, mod)
    return mood


def trait_curious(girl):
    """Любознательный: глаза широко, бровки высоко; голова почти всё время
    сильно набок — то к одному плечу, то к другому («а это что?»), взгляд
    туда же, ухо с той стороны торчком и подрагивает; раз за петлю
    заглядывает вверх с маленьким «о»."""
    def mood():
        sp = {}
        side = lambda t: (MH(t, 20, 160, 20) - MH(t, 210, 330, 20) + MH(t, 470, 560, 20)
                          - MH(t, 600, 690, 18))
        up = lambda t: MB(t, 405, 42)
        tw = lambda t: MB(t, 100, 5) + MB(t, 112, 5) + MB(t, 500, 5) + MB(t, 512, 5)
        sp[('head', R)] = lambda t: 0.10 * side(t)
        sp[('face', Y)] = lambda t: 7.0 * side(t)
        sp[('face', X)] = lambda t: 2.0 + 7.0 * up(t)
        sp[('hips', X)] = lambda t: -2.5 * side(t - 8)
        if not girl:
            sp[('chest', R)] = lambda t: 0.018 * side(t - 6)
        sp[('breath', SY)] = lambda t: 0.025 * up(t)
        _clav(sp, lambda t: 0.015 * up(t))
        sp[('hood2', R)] = lambda t: -0.06 * side(t - 14) - 0.03 * up(t - 8)
        _ear(sp, girl, 'r', lambda t: -0.14 * max(0.0, side(t - 6)) - 0.07 * tw(t) - 0.06 * up(t))
        _ear(sp, girl, 'l', lambda t: -0.14 * max(0.0, -side(t - 6)) - 0.07 * tw(t - 3) - 0.06 * up(t))
        _ear(sp, girl, 'r', lambda t: -0.05 * max(0.0, side(t - 12)), part=2)
        _ear(sp, girl, 'l', lambda t: -0.05 * max(0.0, -side(t - 12)), part=2)
        ex = {'wide': 0.13, 'rim': 0.7, 'brow': 0.85, 'b_surprise': 0.8, 'bup': 3.5, 'h_o': 0.38, 'w_o': 0.85,
              'gx': 2.0, 'gy': -1.6}
        mod = {'wide': lambda t: (0.1 + 0.03 * up(t)) / 0.13, 'h_o': up, 'w_o': lambda t: min(1.0, 3.0 * up(t)),
               'gx': lambda t: -side(t) * (1.0 - up(t)), 'gy': up,
               'bup': lambda t: (2.6 + 0.9 * up(t)) / 3.5}
        return fv.loop_face(sp, ex, mod)
    return mood


def trait_affectionate(girl):
    """Ласковый: голова нежно набок, баюкающее покачивание, плечи чуть
    подняты; тёплый прищур, «лодочка» улыбки, румянец;
    дважды за петлю счастливо вздыхает — глаза закрываются дужками ◠,
    голова глубже набок."""
    def mood():
        sp = {}
        sway = lambda t: MW(t, 2, -0.4)
        sigh = lambda t: MB(t, 200, 62) + MB(t, 560, 62)
        # до 0,105 рад: петля играет и сидя (кухня — голова над нарисованной
        # кофтой); сильнее к правому плечу край капюшона уходил под рукав
        # (проверка отворота лапок — не чаще прежней петли)
        sp[('head', R)] = lambda t: 0.065 + 0.025 * sway(t) + 0.015 * sigh(t)
        sp[('face', Y)] = lambda t: 4.0 + 4.0 * sway(t)
        sp[('face', X)] = lambda t: 1.0 + 3.0 * sigh(t)
        sp[('hips', X)] = lambda t: 3.0 * MW(t, 2)
        if not girl:
            sp[('chest', R)] = lambda t: 0.015 * MW(t, 2, -0.2) - 0.01 * sigh(t)
        sp[('breath', SY)] = lambda t: 0.05 * sigh(t)
        # плечи почти не поднимаются: поднятое плечо с наклоном головы к нему
        # клало рукав поверх края капюшона (проверка отворота, решение 30.11)
        _clav(sp, lambda t: 0.015 + 0.02 * sigh(t))
        sp[('hood2', R)] = lambda t: -0.05 * MW(t, 2, -0.9)
        _ears(sp, girl, l1=lambda t: 0.11 + 0.03 * MW(t, 2, -1.0), l2=lambda t: 0.04)
        ex = {'p_tender': 1.0, 'cheek': 4.0, 'cheek_sy': 0.05, 'muzzle': 0.8, 'corner': 2.0, 'blush': 0.6,
              'sq': 0.38, 'arc': 1.0, 'arch': 4.5}
        shut = lambda t: min(1.0, 1.4 * sigh(t))
        mod = {'sq': lambda t: 1.0 - shut(t), 'arc': shut, 'arch': lambda t: _late(shut(t)),
               'blush': lambda t: (0.38 + 0.22 * sigh(t)) / 0.6}
        return fv.loop_face(sp, ex, mod)
    return mood


def trait_calm(girl):
    """Спокойный: безмятежный — веки тяжёлые, мягкая полуулыбка, дышит
    медленно и глубоко, голова плавно покачивается; дважды за петлю
    неторопливо кивает, раз — медленно моргает. Темп дыхания ×0,85 — в
    приложении."""
    def mood():
        sp = {}
        nod = lambda t: MB(t, 200, 80) + MB(t, 540, 80)
        blink = lambda t: MB(t, 372, 22)
        sp[('face', X)] = lambda t: -2.0 - 7.0 * nod(t)
        sp[('head', R)] = lambda t: 0.04 * MW(t, 1, 0.3) + 0.015 * nod(t)
        sp[('face', Y)] = lambda t: 3.5 * MW(t, 1, 0.8)
        sp[('hips', X)] = lambda t: 1.5 * MW(t, 1)
        sp[('breath', SY)] = lambda t: 0.035 * (0.5 + 0.5 * MW(t, 2, -1.2))
        sp[('hood2', R)] = lambda t: 0.035 * nod(t - 20) - 0.02 * MW(t, 1, 0.1)
        _ears(sp, girl, l1=lambda t: 0.08 + 0.02 * nod(t - 15))
        ex = {'top': 0.4, 'p_smile': 0.55, 'cheek': 1.2, 'cheek_sy': 0.015, 'muzzle': 0.25, 'corner': 0.6,
              'shut': 1.0}
        mod = {'top': lambda t: (0.32 + 0.08 * nod(t)) / 0.4, 'shut': blink}
        return fv.loop_face(sp, ex, mod)
    return mood


def trait_independent(girl):
    """Самостоятельный: подбородок вверх, на зрителя почти не смотрит —
    голова отвёрнута, взгляд в сторону из-под век, бровки ровно, без улыбки;
    мельком глянул на зрителя — и неторопливо отвернулся в другую сторону;
    раз гордо вскинул голову; ухо дважды дёрнулось."""
    def mood():
        sp = {}
        # в другую сторону — меньше (0,7): к правому плечу голова клала край
        # капюшона под рукав (проверка отворота)
        away = lambda t: -MH(t, 20, 330, 22) + 0.7 * MH(t, 420, 690, 22)
        toss = lambda t: MB(t, 520, 22)
        sp[('face', Y)] = lambda t: 12.5 * away(t)
        sp[('head', R)] = lambda t: 0.06 * away(t - 4) - (0.0 if girl else 0.02) * toss(t)
        sp[('face', X)] = lambda t: 6.0 + 3.0 * toss(t)
        if not girl:
            sp[('chest', R)] = lambda t: 0.015 * away(t - 8)
        sp[('breath', SY)] = lambda t: 0.025
        _clav(sp, lambda t: -0.02 + 0.01 * toss(t - 3), arms=0.2)
        sp[('hood2', R)] = lambda t: -0.05 * away(t - 12) + 0.03 * toss(t - 6)
        _ear(sp, girl, 'r', lambda t: -0.16 * MB(t, 250, 6) - 0.16 * MB(t, 640, 6))
        _ear(sp, girl, 'r', lambda t: -0.09 * MB(t, 254, 7) - 0.09 * MB(t, 644, 7), part=2)
        # веки легче, чем у «Спокойного» (0,2 против 0,32–0,4): не дремлет,
        # а свысока смотрит в сторону
        ex = {'top': 0.2, 'gx': 3.2, 'brow': 0.5, 'b_flat': 1.5, 'bup': -0.8, 'chin': 1.0}
        mod = {'gx': lambda t: -away(t)}
        return fv.loop_face(sp, ex, mod)
    return mood


def trait_reserved(girl):
    """Замкнутый: съёжился — плечи вверх, грудь меньше, голова низко опущена
    и отвёрнута, глаза вниз, бровки домиком, уши прижаты; дважды робко
    поднимает глаза на зрителя — крошечная улыбка, румянец — и снова прячет
    взгляд."""
    def mood():
        sp = {}
        peek = lambda t: MH(t, 230, 300, 22) + MH(t, 560, 600, 18)
        sp[('face', X)] = lambda t: -9.0 + 6.0 * peek(t)
        sp[('face', Y)] = lambda t: -8.0 + 5.5 * peek(t)
        sp[('head', R)] = lambda t: -0.085 + 0.05 * peek(t)
        if not girl:
            sp[('chest', R)] = lambda t: -0.015
        sp[('hips', Y)] = lambda t: 4.0
        sp[('breath', SY)] = lambda t: -0.05
        sp[('breath', SX)] = lambda t: -0.015
        _clav(sp, lambda t: 0.075 - 0.025 * peek(t))
        sp[('hood2', R)] = lambda t: 0.05 - 0.03 * peek(t - 10)
        _ears(sp, girl, l1=lambda t: 0.17 - 0.05 * peek(t), l2=lambda t: 0.07)
        ex = {'gy': 1.8, 'gx': -1.5, 'top': 0.3, 'brow': 0.6, 'b_fear': 1.0, 'bup': 2.0, 'p_smile': 0.45,
              'blush': 0.6}
        mod = {'gy': lambda t: 1.0 - peek(t), 'gx': lambda t: 1.0 - peek(t),
               'top': lambda t: 1.0 - 0.6 * peek(t), 'p_smile': peek,
               'blush': lambda t: (0.22 + 0.38 * peek(t)) / 0.6, 'brow': lambda t: 1.0 - 0.4 * peek(t)}
        return fv.loop_face(sp, ex, mod)
    return mood


TRAITS = {'active': trait_active, 'curious': trait_curious, 'affectionate': trait_affectionate,
          'calm': trait_calm, 'independent': trait_independent, 'reserved': trait_reserved}


# --- Реакции (касание, угощение) -------------------------------------------------------
def _k(girl):
    return 1.0 if girl else BOY_EAR_TRAIT


def ears2(e, girl, l1=None, l2=None):
    k = _k(girl)
    if l1:
        e.track('ear_l1', R, scaled(l1, k))
        e.track('ear_r1', R, mirror(scaled(l1, k)))
    if l2:
        e.track('ear_l2', R, scaled(l2, k))
        e.track('ear_r2', R, mirror(scaled(l2, k)))


def skirt(e, girl, pts):
    if girl:
        e.track('skirt_l', R, pts)
        e.track('skirt_r', R, mirror(pts))


# Активный
def active_touch_keys(girl):
    return [(0, 'calm'), (8, 'calm'), (22, ('joy', {'blush': 0.4}), EO), (56, ('joy', {'blush': 0.4})),
            (74, ('smile', {'blush': 0.2}), EI), (94, 'calm', EI)]


def active_touch_body(girl):
    def body(e):
        e.track('hips', Y, [(4, 0.0), (12, 6.0, EO), (24, -18.0, EO), (36, 2.5, EI), (44, 0.0), (54, -8.0, EO),
                            (64, 1.0, EI), (74, 0.0)])
        e.track('breath', SY, [(12, -0.015), (24, 0.03, EO), (38, -0.01), (56, 0.015), (74, 0.0)])
        shrug(e, [(10, 0.0), (24, 0.02, EO), (38, 0.0), (56, 0.01), (70, 0.0)], arms=0.0)
        e.track('arm_l1', R, [(12, 0.0), (24, 0.02, EO), (40, 0.0), (56, 0.012), (70, 0.0)])
        e.track('arm_r1', R, [(12, 0.0), (24, -0.02, EO), (40, 0.0), (56, -0.012), (70, 0.0)])
        e.track('face', X, [(12, -2.0), (26, 5.0, EO), (70, 3.0), (90, 0.0)])
        e.track('head', R, [(20, 0.0), (34, 0.05, EO), (60, 0.04), (86, 0.0)] if girl else
                [(20, 0.0), (34, 0.04, EO), (52, -0.03, EIN), (70, 0.0)])
        ears2(e, girl, l1=[(10, 0.0), (26, -0.16, EO), (40, 0.08), (56, -0.1), (66, 0.04), (80, 0.0)])
        e.track('hood2', R, [(24, -0.07), (38, 0.06), (56, -0.04), (66, 0.03), (80, 0.0)])
        skirt(e, girl, [(14, 0.0), (26, 0.08, EO), (40, -0.04), (58, 0.04), (72, 0.0)])
    return body


def active_treat_keys(girl):
    D = ('delight_2', {'blush': 0.35})
    return [(0, 'calm'), (6, 'calm'), (20, 'delight_1', EO), (44, D, EO), (120, D), (140, 'smile_wide', EI),
            (164, 'smile'), (178, 'calm', EI)]


def active_treat_body(girl):
    def body(e):
        hops = []
        for c, h in [(22, 18.0), (48, 12.0), (72, 7.0)]:
            hops += [(c - 8, 4.0, EI), (c, -h, EO), (c + 10, 1.5, EI)]
        e.track('hips', Y, [(4, 0.0)] + hops + [(96, 0.0)])
        e.track('breath', SY, [(14, -0.01), (22, 0.025), (48, 0.02), (72, 0.01), (96, 0.0)])
        shrug(e, [(10, 0.0), (22, 0.02, EO), (34, 0.0), (48, 0.015, EO), (60, 0.0), (72, 0.01, EO), (90, 0.0)],
              arms=0.0)
        pat = [(14, 0.0), (22, 0.022), (32, 0.0), (48, 0.02), (58, 0.0), (72, 0.015), (84, 0.0), (110, 0.01),
               (122, 0.0)]
        e.track('arm_l1', R, pat)
        e.track('arm_r1', R, mirror(pat))
        e.track('face', X, [(10, 0.0), (22, 5.0, EO), (140, 3.0), (168, 0.0)])
        e.track('head', R, [(80, 0.0), (100, 0.05, EO), (124, -0.04, EIN), (146, 0.03), (168, 0.0)] if not girl else
                [(80, 0.0), (104, 0.06, EO), (150, 0.05), (174, 0.0)])
        ears2(e, girl, l1=[(8, 0.0), (22, -0.15, EO), (32, 0.06), (48, -0.12), (58, 0.05), (72, -0.08), (82, 0.0),
                           (140, -0.06), (166, 0.0)])
        e.track('hood2', R, [(22, -0.06), (32, 0.05), (48, -0.04), (58, 0.04), (72, -0.03), (86, 0.0)])
        skirt(e, girl, [(14, 0.0), (24, 0.08, EO), (34, -0.03), (50, 0.06, EO), (60, -0.02), (74, 0.04, EO),
                        (86, 0.0)])
    return body


# Любознательный
def curious_touch_keys(girl):
    Q = ('surprise_small', {'h_o': 0.35, 'wide': 0.1, 'rim': 0.7, 'blush': 0.0, 'gx': -2.0})
    return [(0, 'calm'), (6, 'calm'), (22, {'wide': 0.1, 'rim': 0.6, 'brow': 0.8, 'b_surprise': 0.8, 'bup': 3.0,
                                            'gx': -2.0}, EO),
            (36, Q, EO), (70, Q), (86, {'wide': 0.06, 'bup': 1.5, 'gx': -1.0}, EI), (104, 'calm', EI)]


def curious_touch_body(girl):
    def body(e):
        e.track('head', R, [(6, 0.0), (24, 0.11, EO), (76, 0.10), (100, 0.0, EI)])
        e.track('face', Y, [(6, 0.0), (24, 7.0, EO), (76, 6.0), (100, 0.0, EI)])
        e.track('face', X, [(6, 0.0), (24, 3.0, EO), (76, 3.0), (100, 0.0)])
        if not girl:
            e.track('chest', R, [(10, 0.0), (28, 0.03, EO), (76, 0.025), (102, 0.0)])
        e.track('hips', X, [(10, 0.0), (28, -2.5), (76, -2.5), (102, 0.0)])
        e.track('ear_r1', R, scaled([(12, 0.0), (22, 0.18, EO), (76, 0.15), (98, 0.0)], _k(girl)))
        e.track('ear_l1', R, scaled([(22, 0.0), (34, -0.16, EO), (76, -0.13), (100, 0.0)], _k(girl)))
        e.track('hood2', R, [(26, -0.06), (50, -0.04), (80, -0.05), (102, 0.0)])
    return body


def curious_treat_keys(girl):
    O = ('surprise_small', {'h_o': 0.4, 'wide': 0.12, 'rim': 0.7, 'blush': 0.0})
    down = {'gy': 2.0, 'brow': 0.6, 'b_surprise': 0.6, 'bup': 2.0, 'wide': 0.05}
    return [(0, 'calm'), (6, 'calm'), (30, down, EO), (72, down), (96, O, EO), (140, O), (162, {'wide': 0.05}, EI),
            (196, 'calm', EI)]


def curious_treat_body(girl):
    def body(e):
        e.track('face', X, [(6, 0.0), (30, -8.0, EO), (72, -8.0), (96, 4.0, EO), (140, 4.0), (184, 0.0)])
        e.track('face', Y, [(6, 0.0), (40, 5.0, EO), (72, 5.0), (100, 0.0)])
        e.track('head', R, [(6, 0.0), (40, 0.1, EO), (72, 0.1), (104, 0.0)])
        e.track('breath', SY, [(80, 0.0), (98, 0.03, EO), (140, 0.02), (170, 0.0)])
        ears2(e, girl, l1=[(14, 0.0), (36, -0.12, EO), (96, -0.16, EO), (160, -0.1), (192, 0.0)],
              l2=[(40, -0.05), (160, -0.04), (192, 0.0)])
        e.track('hood2', R, [(40, -0.05), (80, 0.0), (100, 0.04), (140, 0.03), (184, 0.0)])
    return body


# Ласковый
def affectionate_touch_keys(girl):
    T = ('tender', {'blush': 0.55})
    return [(0, 'calm'), (8, 'calm'), (32, T, EO), (100, T), (118, ('smile', {'blush': 0.25}), EI),
            (130, 'calm', EI)]


def affectionate_touch_body(girl):
    def body(e):
        e.track('head', R, [(8, 0.0), (34, 0.105, EO), (70, 0.09), (96, 0.105), (124, 0.0, EI)])
        e.track('face', Y, [(8, 0.0), (34, 6.0, EO), (70, 5.0), (96, 6.0), (124, 0.0, EI)])
        e.track('face', X, [(8, 0.0), (34, 2.0), (60, 4.0), (96, 2.0), (124, 0.0)])
        if not girl:
            e.track('chest', R, [(10, 0.0), (36, 0.025, EO), (96, 0.025), (124, 0.0)])
        e.track('hips', X, [(10, 0.0), (36, 2.5), (96, 2.5), (124, 0.0)])
        e.track('breath', SY, [(20, 0.0), (56, 0.05, EO), (96, 0.015), (124, 0.0)])
        shrug(e, [(10, 0.0), (40, 0.03, EO), (96, 0.025), (124, 0.0, EI)])
        ears2(e, girl, l1=[(10, 0.0), (36, 0.12, EO), (100, 0.1), (126, 0.0)])
        e.track('hood2', R, [(40, -0.06), (100, -0.05), (126, 0.0)])
    return body


def affectionate_treat_keys(girl):
    # на касание — сразу дужки (блаженство); на угощение — сначала два
    # благодарных кивка с широкой улыбкой и открытыми глазами, потом дужки
    W = ('smile_wide', {'blush': 0.45, 'wide': 0.03})
    T = ('tender', {'blush': 0.5})
    return [(0, 'calm'), (6, 'calm'), (30, W, EO), (140, W), (160, T, EO), (186, T),
            (212, 'calm', EI)]


def affectionate_treat_body(girl):
    def body(e):
        e.track('head', R, [(6, 0.0), (60, 0.085, EO), (160, 0.085), (206, 0.0, EI)])
        e.track('face', Y, [(6, 0.0), (60, 5.0, EO), (160, 5.0), (206, 0.0, EI)])
        e.track('face', X, [(54, 0.0), (68, -6.0, EO), (84, 0.0, EI), (114, 0.0), (128, -6.0, EO), (144, 0.0, EI)])
        e.track('breath', SY, [(30, 0.0), (70, 0.06), (130, 0.02), (200, 0.0)])
        shrug(e, [(10, 0.0), (50, 0.025, EO), (160, 0.02), (206, 0.0, EI)])
        ears2(e, girl, l1=[(8, 0.0), (60, 0.12, EO), (160, 0.1), (204, 0.0)])
        e.track('hood2', R, [(66, -0.05), (160, -0.05), (206, 0.0)])
    return body


# Спокойный
def calm_touch_keys(girl):
    S = ('smile', {'top': 0.3})
    return [(0, 'calm'), (8, 'calm'), (18, {'shut': 1.0}, EIN), (34, {'shut': 1.0}), (54, S, EO), (88, S),
            (104, 'calm', EI)]


def calm_touch_body(girl):
    def body(e):
        e.track('face', X, [(36, 0.0), (60, -7.0, EI), (86, 0.0, EI)])
        e.track('head', R, [(30, 0.0), (60, 0.04, EI), (100, 0.0, EI)])
        e.track('face', Y, [(30, 0.0), (60, 2.5, EI), (100, 0.0, EI)])
        e.track('breath', SY, [(10, 0.0), (40, 0.04, EI), (80, 0.0, EI)])
        ears2(e, girl, l1=[(30, 0.0), (64, 0.07), (102, 0.0)])
        e.track('hood2', R, [(44, 0.0), (68, 0.03), (94, 0.0)])
    return body


def calm_treat_keys(girl):
    S = ('savor', {'cheek': 1.5})
    return [(0, 'calm'), (8, 'calm'), (40, ('smile', {'top': 0.3}), EI), (70, S, EIN), (140, S),
            (170, ('smile', {'top': 0.3}), EO), (196, ('smile', {'top': 0.25})), (212, 'calm', EI)]


def calm_treat_body(girl):
    def body(e):
        e.track('face', X, [(12, 0.0), (84, -9.0, EI), (120, -9.0), (190, 0.0, EI)])
        e.track('head', R, [(12, 0.0), (84, 0.025, EI), (120, 0.025), (190, 0.0)])
        e.track('breath', SY, [(20, 0.0), (70, 0.05, EI), (130, 0.0, EI)])
        ears2(e, girl, l1=[(18, 0.0), (84, 0.08), (130, 0.08), (196, 0.0)])
        e.track('hood2', R, [(30, 0.0), (96, 0.05), (130, 0.05), (198, 0.0)])
    return body


# Самостоятельный
def independent_touch_keys(girl):
    L = {'gx': 2.5, 'top': 0.12, 'brow': 0.5, 'b_flat': 1.5}
    A = {'gx': -3.2, 'top': 0.2, 'brow': 0.5, 'b_flat': 1.5, 'bup': -0.8}
    return [(0, 'calm'), (4, 'calm'), (12, L, EO), (36, L), (50, A, EO), (72, A), (82, 'calm', EI)]


def independent_touch_body(girl):
    def body(e):
        e.track('face', Y, [(4, 0.0), (12, 6.0, EO), (36, 6.0), (50, -12.0, EO), (70, -12.0), (82, 0.0, EI)])
        e.track('head', R, [(4, 0.0), (14, 0.035, EO), (36, 0.035), (50, -0.07, EO), (70, -0.07), (82, 0.0, EI)])
        e.track('face', X, [(14, 0.0), (20, -5.0, EO), (28, 1.0), (50, 6.0, EO), (70, 6.0), (82, 0.0)])
        ears2(e, girl)
        k = _k(girl)
        e.track('ear_r1', R, scaled([(48, 0.0), (52, 0.16), (58, 0.0)], k))
        e.track('hood2', R, [(16, -0.03), (40, -0.03), (54, 0.05), (72, 0.04), (84, 0.0)])
    return body


def independent_treat_keys(girl):
    # на касание — без улыбки; на угощение — «доволен, но виду не подаёт»:
    # сдержанная улыбка, взгляд в сторону, подбородок вверх
    A = {'gx': -3.2, 'top': 0.25, 'brow': 0.4, 'b_flat': 1.2, 'p_smile': 0.45, 'cheek': 1.0}
    return [(0, 'calm'), (6, 'calm'), (18, {'top': 0.15, 'brow': 0.4, 'b_flat': 1.2}, EO), (52, {'top': 0.15}),
            (66, A, EO), (110, A), (132, 'calm', EI)]


def independent_treat_body(girl):
    def body(e):
        e.track('face', X, [(6, 0.0), (18, -6.0, EO), (32, 0.0, EI), (60, 6.0, EO), (110, 6.0), (132, 0.0, EI)])
        e.track('face', Y, [(50, 0.0), (66, -12.0, EO), (110, -12.0), (132, 0.0, EI)])
        e.track('head', R, [(52, 0.0), (68, -0.07, EO), (110, -0.07), (132, 0.0, EI)])
        e.track('breath', SY, [(50, 0.0), (66, 0.03), (110, 0.03), (132, 0.0)])
        ears2(e, girl, l1=[(54, 0.0), (58, -0.14), (66, 0.05), (74, 0.0)])
        e.track('hood2', R, [(56, 0.0), (70, 0.05), (110, 0.04), (134, 0.0)])
    return body


# Замкнутый
def reserved_touch_keys(girl):
    shy = {'shut': 1.0, 'brow': 0.7, 'b_fear': 1.0, 'bup': 2.5}
    S = {'p_smile': 0.5, 'gy': 1.8, 'top': 0.25, 'blush': 0.6, 'brow': 0.5, 'b_fear': 0.9, 'bup': 1.5}
    return [(0, 'calm'), (3, 'calm'), (9, shy, EO), (26, shy), (40, {'gy': 1.5, 'top': 0.2, 'brow': 0.6,
                                                                     'b_fear': 1.0, 'bup': 2.0}, EO),
            (62, S, EO), (104, S), (124, 'calm', EI)]


def reserved_touch_body(girl):
    def body(e):
        e.track('hips', Y, [(3, 0.0), (10, 5.0, EO), (40, 4.0), (110, 2.0), (126, 0.0)])
        e.track('breath', SY, [(3, 0.0), (10, -0.05, EO), (40, -0.035), (110, -0.015), (126, 0.0)])
        shrug(e, [(3, 0.0), (10, 0.05, EO), (40, 0.04), (110, 0.02), (126, 0.0, EI)])
        e.track('face', X, [(3, 0.0), (10, -5.0, EO), (40, -4.0), (62, -8.0), (104, -8.0), (126, 0.0, EI)])
        e.track('face', Y, [(10, -2.0), (62, -6.0), (104, -6.0), (126, 0.0, EI)])
        e.track('head', R, [(10, -0.04), (62, -0.08), (104, -0.08), (126, 0.0, EI)])
        ears2(e, girl, l1=[(3, 0.0), (10, 0.16, EO), (104, 0.13), (126, 0.0)], l2=[(10, 0.06), (104, 0.05), (126, 0.0)])
        e.track('hood2', R, [(14, 0.05), (104, 0.04), (128, 0.0)])
    return body


def reserved_treat_keys(girl):
    # «спасибо» шёпотом: взгляд вниз на угощение → робкий кивок → робкая
    # улыбка с глазами-дужками и румянцем (на касание — зажмурился и
    # съёжился, без улыбки дужками) → снова спрятал взгляд
    D = {'gy': 1.8, 'gx': -1.5, 'top': 0.25, 'brow': 0.6, 'b_fear': 1.0, 'bup': 2.0, 'blush': 0.3}
    S = {'p_smile': 0.85, 'cheek': 2.0, 'arc': 1.0, 'arch': 4.0, 'blush': 0.8, 'brow': 0.4, 'b_fear': 0.6,
         'bup': 1.0}
    return [(0, 'calm'), (6, 'calm'), (36, D, EO), (70, D), (92, S, EO), (126, S), (148, D, EI), (186, 'calm', EI)]


def reserved_treat_body(girl):
    def body(e):
        e.track('face', X, [(6, 0.0), (36, -7.0, EO), (56, -7.0), (66, -11.0, EI), (78, -6.0, EO), (92, -3.0, EO),
                            (126, -3.0), (148, -7.0, EI), (184, 0.0, EI)])
        e.track('face', Y, [(6, 0.0), (36, -8.0, EO), (78, -7.0), (92, -3.0, EO), (126, -3.0), (148, -8.0, EI),
                            (184, 0.0, EI)])
        e.track('head', R, [(6, 0.0), (36, -0.08, EO), (78, -0.07), (92, -0.04, EO), (126, -0.04),
                            (148, -0.08, EI), (184, 0.0, EI)])
        shrug(e, [(6, 0.0), (48, 0.035, EO), (138, 0.03), (180, 0.0, EI)])
        e.track('breath', SY, [(6, 0.0), (48, -0.03), (138, -0.03), (180, 0.0)])
        ears2(e, girl, l1=[(10, 0.0), (48, 0.14), (138, 0.12), (180, 0.0)])
        e.track('hood2', R, [(20, 0.0), (56, 0.04), (140, 0.04), (184, 0.0)])
    return body


REACTIONS = {
    # имя: (длина, кадры — прежние, тело, лицо)
    'active_touch': (96, active_touch_body, active_touch_keys),
    'active_treat': (180, active_treat_body, active_treat_keys),
    'curious_touch': (108, curious_touch_body, curious_touch_keys),
    'curious_treat': (204, curious_treat_body, curious_treat_keys),
    'affectionate_touch': (132, affectionate_touch_body, affectionate_touch_keys),
    'affectionate_treat': (216, affectionate_treat_body, affectionate_treat_keys),
    'calm_touch': (108, calm_touch_body, calm_touch_keys),
    'calm_treat': (216, calm_treat_body, calm_treat_keys),
    'independent_touch': (84, independent_touch_body, independent_touch_keys),
    'independent_treat': (144, independent_treat_body, independent_treat_keys),
    'reserved_touch': (132, reserved_touch_body, reserved_touch_keys),
    'reserved_treat': (192, reserved_treat_body, reserved_treat_keys),
}


def register(girl=False):
    """Петли и реакции характера v2 — поверх прежних имён (вызывать после
    `clips_v2.register` и `clips_bonus_v2.register`: «Восторг» и «Сомнение»
    уже взяли прежние тела реакций, их это не трогает)."""
    for name, fn in TRAITS.items():
        rr.MOODS[f'idle_trait_{name}'] = fn(girl)
    for name, (dur, body, keys) in REACTIONS.items():
        rr.EMOTION_ANIMS[f'reaction_trait_{name}'] = clip(dur, body(girl), keys(girl))
