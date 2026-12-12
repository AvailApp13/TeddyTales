"""Лист кадров из MP4: python3 sheet.py <mp4> <out.jpg> <кадр,кадр,...> [ширина]"""
import subprocess
import sys

import cv2
import numpy as np

mp4, out, frames = sys.argv[1], sys.argv[2], [int(x) for x in sys.argv[3].split(',')]
w = int(sys.argv[4]) if len(sys.argv) > 4 else 180
h = w * 16 // 9
raw = subprocess.run(['ffmpeg', '-v', 'error', '-i', mp4, '-f', 'rawvideo', '-pix_fmt', 'bgr24', '-'],
                     capture_output=True).stdout
n = len(raw) // (720 * 1280 * 3)
vid = np.frombuffer(raw, np.uint8)[:n * 720 * 1280 * 3].reshape(n, 1280, 720, 3)
ims = []
for f in frames:
    im = cv2.resize(vid[min(f, n - 1)], (w, h), interpolation=cv2.INTER_AREA)
    cv2.putText(im, str(f), (4, 16), cv2.FONT_HERSHEY_SIMPLEX, 0.5, (0, 255, 255), 1)
    ims.append(im)
per = 9
while len(ims) % per:
    ims.append(np.zeros_like(ims[0]))
cv2.imwrite(out, np.vstack([np.hstack(ims[i:i + per]) for i in range(0, len(ims), per)]))
print('frames', n)
