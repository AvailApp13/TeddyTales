"""Проверка готового ролика: последний кадр — золото #F6C96F, нет звука,
вспышки нарастают не быстрее 0,5 с (яркость кадра от 10 % до 90 % подъёма).

python3 verify.py <mp4>
"""
import json
import subprocess
import sys

import numpy as np

mp4 = sys.argv[1]
info = json.loads(subprocess.run(['ffprobe', '-v', 'error', '-show_streams', '-show_format', '-of', 'json', mp4],
                                 capture_output=True, text=True).stdout)
kinds = [s['codec_type'] for s in info['streams']]
print('потоки:', kinds, '| размер МБ:', round(int(info['format']['size']) / 1e6, 2),
      '| длительность:', info['format']['duration'])
raw = subprocess.run(['ffmpeg', '-v', 'error', '-i', mp4, '-vf', 'scale=90:160', '-f', 'rawvideo',
                      '-pix_fmt', 'rgb24', '-'], capture_output=True).stdout
v = np.frombuffer(raw, np.uint8).reshape(-1, 160, 90, 3).astype(np.float32)
print('кадров:', len(v))
full = subprocess.run(['ffmpeg', '-v', 'error', '-i', mp4, '-vf', f'select=gte(n\\,{len(v) - 1})', '-vsync', '0',
                       '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-'], capture_output=True).stdout
last = np.frombuffer(full, np.uint8).reshape(-1, 1280, 720, 3)[-1].astype(np.float32)
solid = 0
raw2 = subprocess.run(['ffmpeg', '-v', 'error', '-i', mp4, '-vf', f'select=gte(n\\,{len(v) - 15})', '-vsync', '0',
                       '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-'], capture_output=True).stdout
tail = np.frombuffer(raw2, np.uint8).reshape(-1, 1280, 720, 3)
last = tail[-1].astype(np.float64)
for fr in tail[::-1]:
    if fr.reshape(-1, 3).std(0).max() < 0.5:
        solid += 1
    else:
        break
print('сплошных кадров в конце:', solid)
print('последний кадр (после декодирования): среднее', last.reshape(-1, 3).mean(0).round(1), 'разброс', last.reshape(-1, 3).std(0).round(2),
      '(нужно 246, 201, 111)')
Y = (v[..., 0] * 0.299 + v[..., 1] * 0.587 + v[..., 2] * 0.114).mean((1, 2))
# самый быстрый рост яркости за 0,5 с (15 кадров) и за 1 кадр
d15 = Y[15:] - Y[:-15]
d1 = Y[1:] - Y[:-1]
i = int(np.argmax(d15))
print('рост яркости за 0,5 с: макс', round(float(d15.max()), 1), 'на', round(i / 30, 2), '–', round((i + 15) / 30, 2), 'с')
print('рост за 1 кадр: макс', round(float(d1.max()), 2), 'на', round(int(np.argmax(d1)) / 30, 2), 'с')
for t0, t1 in ((8.5, 11.0), (24.9, 26.15), (27.5, 29.0)):
    seg = Y[int(t0 * 30):int(t1 * 30)]
    lo, hi = seg.min(), seg.max()
    a = np.argmax(seg >= lo + 0.1 * (hi - lo))
    b = np.argmax(seg >= lo + 0.9 * (hi - lo))
    print(f'вспышка {t0}–{t1} с: яркость {lo:.0f} → {hi:.0f}, от 10 % до 90 % за {(b - a) / 30:.2f} с')
