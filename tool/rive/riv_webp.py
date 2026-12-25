"""Картинки внутри рига мишки — WebP без потерь (12.12, вес сборки).

    python3 tool/rive/riv_webp.py                       # оба рига в assets/rive/
    python3 tool/rive/riv_webp.py <файл.riv> [...]      # свои файлы, на месте
    python3 tool/rive/riv_webp.py --check [<файл.riv> ...]   # только проверить

Заказчик 12.12 (список «лишнее в сборке», `docs/readiness.md`): картинки
рига лежали PNG — 6,5 МБ у мальчика и 3,3 МБ у девочки. WebP без потерь
меньше на 37–40 %, тексели те же до бита.

Повторяемо: риги ещё меняются в других ветках — после любой сборки рига
(`face_v2.py`, `face_v2_girl.py`) запустить ещё раз. Уже переведённые
картинки скрипт не трогает, второй запуск ничего не меняет. Сборка
(`build_bear.main`) зовёт [convert_file] сама после `slim.py`
(`RIV_WEBP=0` — оставить PNG).

Что делается: поток объектов `.riv` идёт как есть, байт в байт; меняется
только содержимое картинок (`FileAssetContents.bytes`) и его длина. Перед
записью — сверка:
- каждая картинка: WebP раскрывается в тот же размер и те же байты RGBA,
  что PNG (Pillow; цвет под полностью прозрачными текселями тоже, `exact`);
- весь остальной поток: те же объекты, те же свойства, те же байты значений;
- заголовок (версия, таблица свойств) — тот же.
Не совпало — файл не пишется, скрипт падает.

Кто раскрывает картинку на телефоне (rive_native 0.1.11, `Factory.rive`,
`RenderContext::decodeImage` → `Bitmap::decode`):
- iOS — ImageIO (`CGImageSourceCreateWithData`, `bitmap_decoder_thirdparty.cpp`),
  тем же путём, что PNG; WebP ImageIO понимает с iOS 14, приложение — с
  iOS 15 (`IPHONEOS_DEPLOYMENT_TARGET = 15.0`);
- Android, Linux (тесты) — libwebp из сборки rive_native (`decode_webp.cpp`,
  `MODE_RGBA`, без умножения на прозрачность — как у PNG): текстура та же
  до бита.
"""
from __future__ import annotations

import hashlib
import io
import os
import struct
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.dirname(HERE))
from riv_paint import find_runtime, load_registry  # noqa: E402

RIGS = [os.path.join(ROOT, 'assets', 'rive', n) for n in ('bear_boy_v3.riv', 'bear_girl_v2.riv')]
PNG = b'\x89PNG\r\n\x1a\n'
# WebP без потерь: Pillow lossless + quality 100 — самое плотное сжатие,
# method 6 — самый плотный перебор, exact — RGB под альфой 0 сохраняется
WEBP = dict(lossless=True, quality=100, method=6, exact=True)

_REG = None


def registry():
    """(ключ свойства → тип поля, ключ типа → имя класса) из rive_native."""
    global _REG
    if _REG is None:
        fields, types = load_registry(find_runtime(None))
        pk = load_registry.property_keys
        contents = pk['FileAssetContentsBase::bytesPropertyKey']
        _REG = fields, types, contents
    return _REG


def _varuint(b, i):
    r = s = 0
    while True:
        c = b[i]
        i += 1
        r |= (c & 0x7F) << s
        s += 7
        if not c & 0x80:
            return r, i


def _put_varuint(n):
    out = bytearray()
    while True:
        c = n & 0x7F
        n >>= 7
        if n:
            out.append(c | 0x80)
        else:
            out.append(c)
            return bytes(out)


def _header_end(b):
    """Конец заголовка: «RIVE», версия, номер файла, таблица свойств."""
    assert b[:4] == b'RIVE', 'не файл Rive'
    i = 4
    for _ in range(3):
        _, i = _varuint(b, i)
    keys = 0
    while True:
        k, i = _varuint(b, i)
        if k == 0:
            break
        keys += 1
    return i + 4 * ((keys + 3) // 4)     # типы полей — по 2 бита, 4 на uint32


def walk(b):
    """Объекты потока: (ключ типа, [(ключ свойства, начало значения,
    конец значения, начало блоба или None)])."""
    fields, _, _ = registry()
    i = _header_end(b)
    while i < len(b):
        tk, i = _varuint(b, i)
        props = []
        while True:
            pk, i = _varuint(b, i)
            if pk == 0:
                break
            f = fields.get(pk)
            start = i
            blob = None
            if f in ('Uint', 'Bool', 'Id'):
                _, i = _varuint(b, i)
            elif f in ('String', 'Bytes'):
                n, i = _varuint(b, i)
                blob = i
                i += n
            elif f in ('Double', 'Color'):
                i += 4
            else:
                raise SystemExit(f'неизвестное свойство {pk} (тип {tk}) — rive_native не той версии?')
            props.append((pk, start, i, blob))
        yield tk, props


def to_webp(png: bytes) -> bytes:
    """PNG → WebP без потерь с проверкой: те же размер и байты RGBA."""
    src = Image.open(io.BytesIO(png))
    src.load()
    mode = 'RGBA' if src.mode not in ('RGB', 'RGBA') or 'transparency' in src.info else src.mode
    img = src.convert(mode) if src.mode != mode else src
    buf = io.BytesIO()
    img.save(buf, 'WEBP', **WEBP)
    out = buf.getvalue()
    back = Image.open(io.BytesIO(out))
    if back.size != src.size or back.convert('RGBA').tobytes() != src.convert('RGBA').tobytes():
        raise SystemExit('картинка рига: WebP раскрылся не теми текселями — файл не пишу')
    return out


def convert_bytes(data: bytes, log=print) -> tuple[bytes, dict]:
    """Новый поток и сводка. Картинки, которые уже WebP, — как есть."""
    _, types, contents = registry()
    head = _header_end(data)
    out = bytearray(data[:head])
    stats = dict(png=0, webp_before=0, png_bytes=0, webp_bytes=0)
    pos = head
    for tk, props in walk(data):
        for pk, start, end, blob in props:
            if pk != contents or types.get(tk) != 'FileAssetContents':
                continue
            raw = data[blob:end]
            if raw[:8] != PNG:
                stats['webp_before'] += raw[:4] == b'RIFF' and raw[8:12] == b'WEBP'
                continue
            webp = to_webp(raw)
            # всё до длины блоба — как есть, дальше — новая длина и WebP
            out += data[pos:start]
            out += _put_varuint(len(webp))
            out += webp
            pos = end
            stats['png'] += 1
            stats['png_bytes'] += len(raw)
            stats['webp_bytes'] += len(webp)
    out += data[pos:]
    return bytes(out), stats


def verify(old: bytes, new: bytes):
    """Те же объекты и свойства с теми же байтами; картинки — те же тексели."""
    _, types, contents = registry()
    ho, hn = _header_end(old), _header_end(new)
    assert old[:ho] == new[:hn], 'заголовок изменился'
    a, b = list(walk(old)), list(walk(new))
    assert len(a) == len(b), f'объектов было {len(a)}, стало {len(b)}'
    for (ta, pa), (tb, pb) in zip(a, b):
        assert ta == tb and [p[0] for p in pa] == [p[0] for p in pb], 'объект изменился'
        for (k, sa, ea, ba), (_, sb, eb, bb) in zip(pa, pb):
            if k == contents and types.get(ta) == 'FileAssetContents':
                ia = Image.open(io.BytesIO(old[ba:ea]))
                ib = Image.open(io.BytesIO(new[bb:eb]))
                assert ia.size == ib.size, 'размер картинки изменился'
                assert ia.convert('RGBA').tobytes() == ib.convert('RGBA').tobytes(), 'тексели изменились'
            else:
                assert old[sa:ea] == new[sb:eb], f'свойство {k} изменилось'


def convert_file(path, out=None, log=print) -> dict:
    """Перевести картинки файла [path] (в [out] или на месте)."""
    data = open(path, 'rb').read()
    new, stats = convert_bytes(data, log)
    name = os.path.basename(path)
    if not stats['png']:
        log(f'{name}: PNG нет (WebP {stats["webp_before"]}) — без изменений, '
            f'md5 {hashlib.md5(data).hexdigest()}')
        if out and os.path.abspath(out) != os.path.abspath(path):
            with open(out, 'wb') as fh:
                fh.write(data)
        return stats
    verify(data, new)
    target = out or path
    tmp = target + '.tmp'
    with open(tmp, 'wb') as fh:
        fh.write(new)
    os.replace(tmp, target)
    log(f'{name}: картинок {stats["png"]}, PNG {stats["png_bytes"]} → WebP {stats["webp_bytes"]} Б; '
        f'файл {len(data)} → {len(new)} Б (−{(len(data) - len(new)) / 1e6:.2f} МБ), '
        f'md5 {hashlib.md5(new).hexdigest()}')
    return stats


def check(paths) -> int:
    """Сколько картинок PNG осталось в файлах (0 — всё переведено)."""
    _, types, contents = registry()
    left = 0
    for path in paths:
        data = open(path, 'rb').read()
        n = webp = 0
        for tk, props in walk(data):
            for pk, _, end, blob in props:
                if pk == contents and types.get(tk) == 'FileAssetContents':
                    n += data[blob:blob + 8] == PNG
                    webp += data[blob:blob + 4] == b'RIFF'
        print(f'{os.path.basename(path)}: PNG {n}, WebP {webp}')
        left += n
    return left


def main(argv):
    only_check = '--check' in argv
    paths = [a for a in argv if not a.startswith('--')] or RIGS
    if only_check:
        left = check(paths)
        if left:
            print('остались PNG — запустите python3 tool/rive/riv_webp.py')
        return 1 if left else 0
    for path in paths:
        convert_file(path)
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
