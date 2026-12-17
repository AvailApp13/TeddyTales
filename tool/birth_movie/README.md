# Ролик рождения «Луна-колыбель» — сборка в Blender (12.12)

Заказчик 12.12: «Стартовые ролики ты соберёшь сам в Blender». Видео в
ElevenLabs не генерировалось: 9 стартовых кадров (ElevenLabs, Gemini 3 Pro
Image, схема `teddy-birth-keyframes` `rRUeQnC7mbZiWDPyBccG`) нарезаны на
слои и оживлены 2,5D-сценой. Раскадровка и решения заказчика —
`docs/birth-scene.md`.

- Стартовые кадры — `assets_src/birth/frames/*.webp` (без потерь; имя =
  кадр раскадровки + герой + id генерации). Окно спальни —
  `window_test3fix_jR8rhVabjMkzn0GUF0lO.webp` (утверждённая правка пробы 3).
- Готовые ролики — `assets/video/birth_slow.mp4` (мальчик),
  `birth_joy.mp4` (девочка): 29 с, 720×1280, H.264, без звука, последние
  кадры — золото `#F6C96F` под карточку «Родился малыш!».

Скрипты — снимок рабочей сборки (запускались из папки сборки вне
репозитория): `cut_k1.py`, `cut_hero.py`, `eyes.py` — нарезка слоёв
(закрытые глазки кадра 4 дорисованы `eyes.py`, заказчик: «подходят»);
`bscene.py`, `common.py`, `hero.py` — сцены (Blender как модуль `bpy`
4.5.14); `fastrender.py` — отрисовка сцены на процессоре (Cycles без
видеокарты слишком медленный); `assemble.sh`, `verify.py` — склейка и
проверка (длина, золото в конце, скорость вспышек ≥ 0,5 с).

Пересборка: рабочая папка `BIRTH_DIR` (по умолчанию `/tmp/birth_movie`),
в `hero.py` пути к окну и кадрам — поправить на `assets_src/birth/frames`;
затем `common.py --mp4 out/ll/common.mp4 --crf -1`,
`hero.py boy|girl --mp4 out/ll/<boy|girl>.mp4 --crf -1`, `./assemble.sh 20`
(≈ 10 минут на всё).
