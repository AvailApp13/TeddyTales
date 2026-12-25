"""Дымовая проверка стенда: гость до главного экрана на трёх экранах, мишка
нарисован, покадровая съёмка тапа по мишке, лист кадров, рамки зон.

    python3 tool/ux_test/scenarios/harness_smoke.py              # все три экрана
    python3 tool/ux_test/scenarios/harness_smoke.py small        # один

Кадры — в <UX_OUT>/harness/smoke_<экран>_*.jpg, итог — smoke.json.
Создаёт по одному гостю на экран (журнал accounts.jsonl).
"""
import json
import os
import sys
import time

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
import ux  # noqa: E402

D = ux.out('harness')


def smoke(vp, record=False):
    res = {'viewport': vp}
    t0 = time.time()
    u = ux.open(vp, manual_clock=record)
    try:
        res['boot_s'] = round(u.boot_seconds, 1)
        u.shot(os.path.join(D, 'smoke_%s_0_start.jpg' % vp))
        u.start_guest('Тедди')
        res['guest_s'] = round(time.time() - t0, 1)
        res['user_id'] = u.user_id()
        res['popups_pressed'] = getattr(u, 'pressed', [])
        u.sleep(2.0)
        c = u.bear_canvas()
        res['bear_canvas_css'] = [round(c[k]) for k in ('x', 'y', 'w', 'h')] if c else None
        res['bear_drawn'] = u.bear_ok()
        res['zones'] = [(z[0], round(z[1]), round(z[2]), round(z[3]), round(z[4])) for z in u.zones()]
        u.shot(os.path.join(D, 'smoke_%s_1_main.jpg' % vp))
        u.shot(os.path.join(D, 'smoke_%s_2_main_zones.jpg' % vp), zones=True, grid=True)
        if record:
            # 1 с до тапа и 2 с после, 10 к/с, ручные часы
            out_dir = os.path.join(D, 'smoke_%s_record_tap' % vp)
            meta = u.record(2.0, fps=10, out_dir=out_dir, clip='full', pre=0.5,
                            action=lambda: u.tap_bear(512, 640))
            res['record_frames'] = len(meta['frames'])
            res['record_real_s'] = meta['real_seconds']
            res['record_sheet'] = ux.contact_sheet(out_dir, os.path.join(D, 'smoke_%s_3_tap_sheet.jpg' % vp),
                                                   cols=5, cell_w=200, title='Тап по мишку, 10 к/с, %s' % vp)
        u.open_paw_menu()
        u.shot(os.path.join(D, 'smoke_%s_4_paw.jpg' % vp), zones=True)
        u.ensure_main()
        u.go_room('kitchen')
        u.shot(os.path.join(D, 'smoke_%s_5_kitchen.jpg' % vp))
        u.go_room('play')
        res['ok'] = True
    except Exception as e:  # noqa: BLE001
        res['ok'] = False
        res['error'] = '%s: %s' % (type(e).__name__, str(e)[:400])
        try:
            u.shot(os.path.join(D, 'smoke_%s_error.jpg' % vp))
        except Exception:  # noqa: BLE001
            pass
    finally:
        res['seconds'] = round(time.time() - t0, 1)
        res['console_errors'] = u.errors[:5]
        res['failed_requests'] = [f for f in u.failed if 'google' not in f][:5]
        res['log'] = u.log[-30:]
        u.close()
    return res


if __name__ == '__main__':
    vps = sys.argv[1:] or ['small', 'large', 'tablet']
    allres = []
    for vp in vps:
        r = smoke(vp, record=(vp == 'small'))
        print(json.dumps({k: v for k, v in r.items() if k != 'log'}, ensure_ascii=False), flush=True)
        allres.append(r)
    p = os.path.join(D, 'smoke.json')
    old = json.load(open(p, encoding='utf-8')) if os.path.exists(p) else []
    json.dump(old + allres, open(p, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
