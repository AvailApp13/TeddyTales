"""Ванная в 3D: запись результата сборки в проект (assemble.py --assets).

  assets/rooms/bath3d/*.webp           слои (плоско, одна папка — одна
                                       строка в pubspec.yaml);
  lib/game/bath_layers.dart            места слоёв и числа шторки — тот же
                                       API, что у временного файла;
  assets_src/rooms/bath3d/measure.json паспорт размеров (машинная версия
                                       docs/bath3d.md).
"""

import json
import math
import pathlib
import shutil

import compose
import scene as room

ROOT = pathlib.Path(__file__).resolve().parents[2]
ASSETS = 'assets/rooms/bath3d'
W, H = room.W_PX, room.H_PX
F, (U0, V0), EYE = room.F_PX, room.VP, room.EYE


def frac(rect):
    u0, v0, u1, v1 = rect
    return [u0 / W, v0 / H, (u1 - u0) / W, (v1 - v0) / H]


def dart_rect(rect):
    l, t, w, h = frac(rect)
    return f'Rect.fromLTWH({l:.6f}, {t:.6f}, {w:.6f}, {h:.6f})'


def dart_layer(name, rect, indent='  '):
    return f"{indent}BathLayer(\n{indent}  '{ASSETS}/{name}.webp',\n{indent}  {dart_rect(rect)},\n{indent})"


def write_dart(result, path):
    rects = result['rects']
    cs = result['curtain_spec']
    dw, df = compose.DEFAULT_WALL, compose.DEFAULT_FLOOR

    def lst(xs):
        return '[' + ', '.join(f'{x:.5f}' for x in xs) + ']'

    def ltwh(v):
        return f'Rect.fromLTWH({v[0]:.6f}, {v[1]:.6f}, {v[2]:.6f}, {v[3]:.6f})'

    lines = [
        '// GENERATED — tool/bath3d/assemble.py --assets (3D-ванная, заказчик 03.12).',
        '// Не править руками: числа — из сцены Blender и вырезок предметов;',
        '// паспорт размеров — docs/bath3d.md, assets_src/rooms/bath3d/measure.json.',
        '// dart format off',
        "import 'dart:ui';",
        '',
        "import '../widgets/bath_curtain.dart';",
        '',
        '/// Слой ванной: картинка и её место — доли кадра комнаты 941 × 1672.',
        'class BathLayer {',
        '  const BathLayer(this.asset, this.rect);',
        '  final String asset;',
        '  final Rect rect;',
        '}',
        '',
        '/// Слои ванной снизу вверх (заказчик 03.12: ванная из 3D, как игровая):',
        '/// [bathBase] — вся комната по умолчанию без шторки → (выбранная стена',
        '/// [bathWalls] и/или выбранный пол [bathFloors], затем [bathTrim] — то, что',
        '/// стоит перед стенами и полом) → мишка в ванне → [bathTubFront] (борт с',
        '/// пеной, всегда) → шторка [bathCurtain] → [bathFrontSink] и',
        '/// [bathFrontToilet] (стоят ближе шторки) → коврик [bathRug] → мишка на',
        '/// коврике.',
        f"const String bathBase = '{ASSETS}/base.webp';",
        '',
        '/// Стены и полы на выбор: id → слой. Каждый слой самостоятелен: тени',
        '/// предметов запечены в него самого, стена прозрачна на полу, пол — только',
        '/// пол; в [bathTrim] теней нет. Поэтому выбранное кладётся поверх фона',
        '/// по одному или вместе: только стена — пол остаётся от фона, только пол —',
        '/// стены от фона; [bathTrim] — после них, если выбрано хоть что-то.',
        f"/// Вид по умолчанию — стена `{dw}` и пол `{df}`: [bathBase]",
        '/// собран ровно из них (с [bathTrim] и предметами).',
        '/// ⚠ ждёт согласования: цвета вариантов, кроме нынешних, заказчику ещё не',
        '/// показаны (docs/bath3d.md, «Варианты»).',
        'const Map<String, BathLayer> bathWalls = {',
    ]
    for wid in compose.WALLS:
        lines.append(f"  '{wid}': {dart_layer(wid, rects[wid], '  ').strip()},")
    lines.append('};')
    lines.append('const Map<String, BathLayer> bathFloors = {')
    for fid in compose.FLOORS:
        lines.append(f"  '{fid}': {dart_layer(fid, rects[fid], '  ').strip()},")
    lines.append('};')
    # Тип `BathLayer?` — часть API (временный файл держал здесь null);
    # анализатор с --fatal-infos (flutter analyze, codemagic.yaml) иначе падает.
    lines.append('// ignore: unnecessary_nullable_for_final_variable_declarations')
    lines.append(f"const BathLayer? bathTrim = {dart_layer('trim', rects['trim'], '').strip()};")
    lines.append('')
    lines.append(f"const BathLayer bathTubFront = {dart_layer('tub_front', rects['tub_front'], '').strip()};")
    lines.append(f"const BathLayer bathFrontSink = {dart_layer('sink', rects['sink'], '').strip()};")
    lines.append(f"const BathLayer bathFrontToilet = {dart_layer('toilet', rects['toilet'], '').strip()};")
    lines.append('// ignore: unnecessary_nullable_for_final_variable_declarations')
    lines.append(f"const BathLayer? bathRug = {dart_layer('rug', rects['rug'], '').strip()};")
    lines += [
        '',
        'const BathCurtainSpec bathCurtain = BathCurtainSpec(',
        f"  rodAsset: '{ASSETS}/curtain_rod.webp',",
        f"  leftAsset: '{ASSETS}/curtain_left.webp',",
        f"  rightAsset: '{ASSETS}/curtain_right.webp',",
        f"  rod: {ltwh(cs['rod'])},",
        f"  left: {ltwh(cs['left'])},",
        f"  right: {ltwh(cs['right'])},",
        f"  leftRings: {lst(cs['leftRings'])},",
        f"  rightRings: {lst(cs['rightRings'])},",
        f"  ringWidth: {cs['ringWidth']:.6f},",
        f"  stopLeft: {cs['stopLeft']:.6f},",
        f"  stopRight: {cs['stopRight']:.6f},",
        ');',
        '// dart format on',
    ]
    path.write_text('\n'.join(lines) + '\n')


def r4(x):
    return round(float(x), 4)


def fixture_place(c):
    """3D-место предмета по носителю силуэта (м): габарит видимой картинки
    на плоскости носителя и глубина."""
    u0, v0, u1, v1 = c['bbox_frame']
    p = c['plane']
    if p == 'y':
        y = c['y0']
        x0, x1 = (u0 - U0) * y / F, (u1 - U0) * y / F
        zt, zb = EYE - (v0 - V0) * y / F, EYE - (v1 - V0) * y / F
        return {'plane': 'фасад параллелен задней стене, лицом к камере', 'y_front_m': r4(y),
                'y_back_m': r4(y + c['depth']), 'x_m': [r4(x0), r4(x1)], 'z_m': [r4(max(zb, 0)), r4(zt)],
                'size_m': {'width_x': r4(x1 - x0), 'height_z': r4(zt - max(zb, 0)), 'depth_y': r4(c['depth'])}}
    if p in ('xl', 'xr'):
        x = -room.WL + c['off'] if p == 'xl' else room.WR - c['off']
        ya, yb = F * x / (u0 - U0), F * x / (u1 - U0)
        y0, y1 = min(ya, yb), max(ya, yb)
        ym = (y0 + y1) / 2
        zt, zb = EYE - (v0 - V0) * ym / F, EYE - (v1 - V0) * ym / F
        return {'plane': ('левая' if p == 'xl' else 'правая') + ' стена, плоскость в off от стены',
                'x_face_m': r4(x), 'off_from_wall_m': r4(c['off']), 'y_m': [r4(y0), r4(y1)],
                'z_m': [r4(zb), r4(zt)], 'size_m': {'along_wall_y': r4(y1 - y0), 'height_z': r4(zt - zb),
                                                     'out_of_wall_x': r4(c['off'])}}
    if p == 'floor':
        ya, yb = F * (EYE - c['h']) / (v1 - V0), F * (EYE - c['h']) / (v0 - V0)
        xa, xb = (u0 - U0) * ya / F, (u1 - U0) * ya / F
        out = {'plane': 'на полу', 'h_m': r4(c['h']), 'y_m': [r4(ya), r4(yb)],
               'x_near_edge_m': [r4(xa), r4(xb)],
               'size_m': {'depth_y': r4(yb - ya), 'thickness_z': r4(c['h'])}}
        poly = (c.get('footprint') or {}).get('polygon')
        if poly and len(poly) == 4:
            # углы «острого» прямоугольника на полу: дальний край — две точки
            # с меньшим v, ближний — с большим
            pts = sorted(poly, key=lambda q: q[1])
            far, near = sorted(pts[:2]), sorted(pts[2:])

            def on_floor(u, v):
                y = F * EYE / (v - V0)
                return (u - U0) * y / F, y

            (xf0, yf), (xf1, _) = on_floor(*far[0]), on_floor(*far[1])
            (xn0, yn), (xn1, _) = on_floor(*near[0]), on_floor(*near[1])
            out['corners_m'] = {'far': [[r4(xf0), r4(yf)], [r4(xf1), r4(yf)]],
                                'near': [[r4(xn0), r4(yn)], [r4(xn1), r4(yn)]]}
            out['size_m'] = {'width_x': r4(((xf1 - xf0) + (xn1 - xn0)) / 2), 'width_far_x': r4(xf1 - xf0),
                             'width_near_x': r4(xn1 - xn0), 'depth_y': r4(yf - yn), 'thickness_z': r4(c['h']),
                             'note': 'ширина у дальнего и ближнего края разная на 2 см: картинка нарисована '
                                     'не в одной перспективе; ширина — среднее'}
        return out
    return {}


LAYER_OF = {'lamp': 'trim.webp (и base.webp)',
            'window': 'trim.webp (и base.webp); кончик плети (u 138…182, v 556…612) — только в sink.webp',
            'mirror': 'trim.webp (и base.webp)', 'shelves': 'trim.webp (и base.webp)',
            'tub_back': 'trim.webp (и base.webp) — ванна целиком, под мишкой',
            'tub_front': 'tub_front.webp — над мишкой в ванне', 'sink': 'sink.webp', 'toilet': 'toilet.webp',
            'paper': 'toilet.webp (под унитазом)', 'rug': 'rug.webp'}
CASTER_OF = {'tub_back': 'tub', 'tub_front': 'tub'}


def write_measure(result, args, path):
    cuts = json.loads((pathlib.Path(args.cuts) / 'rects.json').read_text())
    casters = {c['name']: c for c in json.loads((pathlib.Path(args.shadow) / 'casters.json').read_text())}
    cinfo = result['curtain']
    fixtures = {}
    for name, rc in cuts.items():
        entry = {'layer': LAYER_OF.get(name, ''), 'cut': f'{name}.png (tool/bath3d/cut_fixtures.py)',
                 'frame_rect_px': rc['rect_frame'], 'content_bbox_px': rc.get('content_bbox_frame'),
                 'anchor': rc.get('anchor')}
        for k in ('contact', 'footprint', 'hidden_under'):
            if rc.get(k):
                v = rc[k]
                entry[k] = json.loads(v) if isinstance(v, str) else v
        cn = CASTER_OF.get(name, name)
        if cn in casters:
            c = dict(casters[cn])
            c['bbox_frame'] = rc.get('content_bbox_frame') or rc['rect_frame']
            c['footprint'] = rc.get('footprint') if isinstance(rc.get('footprint'), dict) else None
            entry['place_3d'] = fixture_place(c)
            entry['shadow_caster'] = {k: c[k] for k in ('plane', 'depth', 'slices', 'y0', 'off', 'h') if k in c}
        if name == 'window':
            entry['place_3d'] = {'plane': 'проём в левой стене (x = −WL), рама — в плоскости откоса',
                                 'opening_y_m': [r4(room.WIN_Y0), r4(room.WIN_Y1)],
                                 'opening_z_m': [room.WIN_Z0, room.WIN_Z1], 'reveal_m': room.REVEAL,
                                 'size_m': {'along_wall_y': r4(room.WIN_Y1 - room.WIN_Y0),
                                            'height_z': r4(room.WIN_Z1 - room.WIN_Z0)},
                                 'sill_out_of_wall_m': 0.11,
                                 'note': 'откосы — плитка (часть стены, меняются с вариантом); в слое — рама, '
                                         'стекло с видом, подоконник, цветок'}
        if name == 'lamp':
            bb = rc.get('content_bbox_frame') or rc['rect_frame']
            lx, ly, lz = room.LAMP
            d = (bb[2] - bb[0]) * ly / F                       # ширина картинки на глубине центра
            entry['place_3d'] = {'centre_m': [r4(lx), r4(ly), r4(room.CEIL)],
                                 'bottom_z_m': r4(lz), 'x_m': [r4((bb[0] - U0) * ly / F), r4((bb[2] - U0) * ly / F)],
                                 'size_m': {'diameter_x': r4(d), 'height_from_ceiling_z': r4(room.CEIL - lz)},
                                 'note': 'плафон на потолке: центр крепления (x, y) на потолке z 2,60, низ купола '
                                         'z 2,292 (v 130 на y 2,908); диаметр — ширина картинки u 388,7…583,3 на '
                                         'глубине центра. Свет — lamp и lamp_up в scene.py, тени не даёт'}
        fixtures[name] = entry
    layers = {}
    for k, v in result['rects'].items():
        name = k if k.startswith('curtain_') or k in ('trim',) or k in compose.WALLS or k in compose.FLOORS \
            or k in ('tub_front', 'sink', 'toilet', 'rug') else k
        layers[name] = {'file': f'{ASSETS}/{name}.webp', 'rect_px': v, 'rect_frac': [round(x, 6) for x in frac(v)],
                        'bytes': result['files'].get(f'{name}.webp')}
    layers['base'] = {'file': f'{ASSETS}/base.webp', 'rect_px': [0, 0, W, H], 'rect_frac': [0, 0, 1, 1],
                      'bytes': result['files']['base.webp']}
    m = {
        'schema': 'bath3d-measure/1',
        'measured': '2026-12-03',
        'how': 'Камера и коробка — обмер bath.jpg (tool/bath3d/scene.py); предметы — вырезки исходника '
               '(cut_fixtures.py) в кадре прежней картинки, их 3D-места — по точкам опоры на полу и стенах '
               '(fixtures.py); шторка построена в Blender (curtain.py). Человеческая версия — docs/bath3d.md.',
        'units': {'length': 'm', 'axes': 'x — вправо от оси камеры, y — вглубь от камеры, z — вверх от пола; '
                  'камера в (0, 0, eye_m), смотрит горизонтально на заднюю стену',
                  'frame': 'px кадра 941 × 1672, u вправо, v вниз',
                  'frac': 'доли кадра (u/941, v/1672) — так места слоёв записаны в lib/game/bath_layers.dart'},
        'frame_px': [W, H],
        'camera': {'eye_m': r4(EYE), 'position_m': [0, 0, r4(EYE)], 'rotation_deg': [90, 0, 0],
                   'focal_px': F, 'focal_note': 'F 1450 ± 300: картинка нарисована не в одной перспективе; '
                   'высоты и поперечные размеры от F не зависят, глубины ей пропорциональны',
                   'vanishing_point_px': list(room.VP), 'lens_mm': r4(F * 36 / H), 'sensor_height_mm': 36.0,
                   'sensor_fit': 'VERTICAL', 'shift_x': r4(-(U0 - W / 2) / H), 'shift_y': r4(-(H / 2 - V0) / H),
                   'fov_vertical_deg': round(math.degrees(2 * math.atan(H / 2 / F)), 2),
                   'k_px_per_m_back_wall': r4(room.K),
                   'derived_from_px': {'ceiling_back_v': room.CEIL_V, 'floor_back_v': room.FLOOR_V,
                                       'back_corners_u': [room.CORNER_L, room.CORNER_R]}},
        'formulas': {'project': 'u = 480 + 1450·x / y;  v = 683 − 1450·(z − 1.183) / y',
                     'floor_from_px': 'y = 1715.35 / (v − 683);  x = (u − 480)·y / 1450',
                     'back_wall_from_px': 'x = (u − 480) / 378.27;  z = 1.183 + (683 − v) / 378.27',
                     'left_wall_from_px': 'y = 1158.6 / (480 − u);  z = 1.183 + (683 − v)·y / 1450',
                     'right_wall_from_px': 'y = 1273.1 / (u − 480);  z = 1.183 + (683 − v)·y / 1450'},
        'room': {'ceiling_m': room.CEIL, 'back_wall_y_m': r4(room.D), 'left_wall_x_m': r4(-room.WL),
                 'right_wall_x_m': r4(room.WR), 'back_wall_size_m': [r4(room.WL + room.WR), room.CEIL],
                 'front_wall_y_m': room.FRONT,
                 'window': {'wall': 'левая', 'y_m': [r4(room.WIN_Y0), r4(room.WIN_Y1)],
                            'z_m': [room.WIN_Z0, room.WIN_Z1], 'reveal_m': room.REVEAL},
                 'wall_tile': {'back_width_m': r4(room.TILE_BACK), 'side_width_m': room.TILE_SIDE,
                               'row_m': r4(room.TILE_Z), 'first_seam_below_ceiling_m': room.TILE_Z0,
                               'side_first_seam_m': room.SIDE_S0, 'grout_m': room.GROUT},
                 'floor_tile_m': list(compose.FLOOR_TILE), 'floor_phase_m': [r4(x) for x in compose.FLOOR_PHASE],
                 'lights': {k: v for k, v in room.LIGHTS.items()}},
        'screens': {'phone_crop_px_each_side': {'19.5:9': 85, '20:9': 94},
                    'note': 'зеркало (u 0–95), стакан и кран (u 11–75), бачок и бумага (u 819–941) на телефонах '
                            'почти срезаны — как и на прежней картинке'},
        'bear': {'tub_box_px': [231, 590, 743, 1102], 'hood_top_px': 610,
                 'note': 'коробка мишки в ванне — BathScene.tubLeft/tubTop/tubSide; кадр предметов не менялся'},
        'fixtures': fixtures,
        'curtain': {
            'plane_y_m': cinfo['y_c'], 'rod_z_m': r4(cinfo['z_rod']), 'rod_v_px': cinfo['rod_v'],
            'rod_radius_m': cinfo['r_rod'], 'walls_u_px': [round(x, 1) for x in cinfo['walls_u']],
            'stops_x_m': [r4(x) for x in cinfo['stop_x']], 'stops_u_px': [round(x, 1) for x in cinfo['stop_u']],
            'fabric_top_z_m': r4(cinfo['z_top']), 'hem_z_m': cinfo['z_hem'], 'hem_v_px': round(cinfo['hem_v'], 1),
            'floor_v_at_curtain_px': round(cinfo['floor_v_at_curtain'], 1),
            'rings': cinfo['ring'], 'ring_width_px': round(cinfo['ring_width_px'], 2),
            'left': {k: (r4(v) if isinstance(v, float) else v) for k, v in cinfo['left'].items()},
            'right': {k: (r4(v) if isinstance(v, float) else v) for k, v in cinfo['right'].items()},
            'spec': result['curtain_spec'],
        },
        'layers': layers,
        'stack_bottom_to_top': ['base (вид по умолчанию)',
                                'выбранные: wall_<id> и/или floor_<id> (каждый со своими тенями), затем trim — '
                                'если выбрано хоть что-то', 'мишка в ванне',
                                'tub_front', 'curtain_right → curtain_left → (тень кромки) → curtain_rod',
                                'sink', 'toilet', 'rug', 'мишка на коврике'],
        'variants': {
            'default': {'wall': compose.DEFAULT_WALL, 'floor': compose.DEFAULT_FLOOR},
            'walls': {k: dict(v, name_ru=compose.NAMES_RU.get(k, '')) for k, v in compose.WALLS.items()},
            'floors': {k: {kk: (list(vv) if isinstance(vv, tuple) else vv) for kk, vv in v.items()} |
                       {'name_ru': compose.NAMES_RU.get(k, '')} for k, v in compose.FLOORS.items()},
        },
        'light': {
            'source': result.get('shadow_source'),
            'how': 'Множитель света запечён в каждый вариант стены и пола (слои самостоятельны, в trim теней нет). '
                   'Задняя стена и пол: коробка 3D × M; у предметов (до 120 px) M = картинка / пустая коробка по '
                   'умолчанию (контактные тени как нарисованы); у самого предмета (до 8 px, к 16 px плавно) — полоса '
                   'касания: швы сняты открытием/закрытием 5 px с обеих картинок, данные до края, на краю фон '
                   'восстановлен из смеси (α < 0,45); дальше — тень Blender (fixtures.py). Боковые стены '
                   'с откосами окна — по картинке: L = картинка / альбедо плитки по умолчанию, швы картинки — '
                   'светлые тонкие линии (top-hat 5 px). Потолок — из картинки, под плафоном дорисован. У '
                   'вариантов оттенок света наполовину; у гладкой белой стены свет сглажен (медиана 15 px).',
            'paint_light': result.get('paint_light'),
            'new_fixture': 'для нового предмета: --shadow-source 3d (тень только из Blender); боковые стены '
                           'остаются по картинке — тень нового унитаза или зеркала на них не пересчитывается',
        },
        'shadow_fit_3d': result['shadow_fit'],
        'cut_repair': result.get('repair'),
        'commands': [
            'python3 tool/bath3d/scene.py --out <r2> --scale 2 --samples 32   # коробка, ~55 мин',
            'python3 tool/bath3d/compose.py --render <r2> --out <папка> --fit --compare   # подгонка, ~3 мин',
            'python3 tool/bath3d/cut_fixtures.py --out <cuts>   # вырезки, ~75 с',
            'python3 tool/bath3d/fixtures.py --out <sh> --cuts <cuts> --scale 0.5 --samples 48   # тени, ~5 мин',
            'python3 tool/bath3d/curtain.py --out <cur> --scale 1.5 --samples 64   # шторка, ~10 мин',
            'python3 tool/bath3d/assemble.py --room <r2> --cuts <cuts> --shadow <sh> --curtain <cur> '
            '--out <папка> --assets   # чистка вырезок, слои, dart, паспорт, проверки, ~3 мин',
        ],
    }
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(m, indent=1, ensure_ascii=False) + '\n')


def write_all(layer_dir, result, args):
    dst = ROOT / ASSETS
    dst.mkdir(parents=True, exist_ok=True)
    for f in dst.glob('*.webp'):
        f.unlink()
    for name in result['files']:
        shutil.copy2(layer_dir / name, dst / name)
    write_dart(result, ROOT / 'lib/game/bath_layers.dart')
    write_measure(result, args, ROOT / 'assets_src/rooms/bath3d/measure.json')
    print('записано:', dst, 'lib/game/bath_layers.dart', 'assets_src/rooms/bath3d/measure.json')
