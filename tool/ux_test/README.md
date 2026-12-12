# Стенд пользовательского теста TeddyTales

Проходит **настоящее приложение** (готовую веб-сборку, ничего не
пересобирая) путём игрока: стартовая страница → вход гостем или по почте →
заставки → главный экран → комнаты, лапа, магазин, обустройство, профиль,
настройки. Нажимает кнопки по их подписям (дерево доступности Flutter), как
палец игрока; снимает экраны, покадровые раскадровки и рамки зон, которые
нельзя закрывать (лапа, лента эмоций, кольца ухода).

Сервер **настоящий** (Supabase `biqjakknougolmnaqyae`): каждый вход гостем
или регистрация создаёт учётку. Стенд сам записывает их в
`<UX_OUT>/accounts.jsonl`.

Стенд только читает: код, сборку и настройки сервера не меняет.

| Файл | Что это |
|---|---|
| `ux.py` | модуль стенда: открыть приложение, войти, нажимать, листать, снимать, покадровая съёмка, навигация |
| `grid.py` | размерная сетка и рамки «нельзя закрывать» поверх снимка |
| `ttclock.js` | ручные часы страницы для покадровой съёмки (из стенда роста 05.12) |
| `map_screens.py` | обход всех экранов: снимок и места кнопок на каждом шаге — исходник для `screen_map.md` |
| `screen_map.md` | карта экранов и кнопок: как попасть, подписи, координаты на трёх экранах |
| `scenarios/` | сценарии проверок по областям (`harness_smoke.py` — дымовая проверка стенда) |

## Что нужно

* Веб-сборка, раздаваемая по `http://127.0.0.1:8160/TeddyTales/` (другой
  адрес — переменная `UX_URL`). Если сервер не отвечает:
  ```
  cd <папка с копией build/web, где лежит TeddyTales/> && nohup python3 -m http.server 8160 --bind 127.0.0.1 >/dev/null 2>&1 &
  ```
  Копию сборки делать так: `flutter build web --release --base-href /TeddyTales/ --dart-define=RIVE_NATIVE_WASM_HOST=`
  и скопировать `build/web` в `<папка>/TeddyTales/`.
* Python 3 + Playwright и уже установленный Chromium
  (`/opt/pw-browsers/chromium-1243/chrome-linux64/chrome`, другой — `UX_CHROME`).
  `playwright install` не запускать: версия Python-пакета новее браузера,
  поэтому стенд всегда указывает путь к браузеру сам.
* Сеть к Supabase идёт через прокси сессии (`HTTPS_PROXY` подхватывается сам).
* Папка результатов — `UX_OUT` (по умолчанию scratchpad сессии,
  `…/scratchpad/uxtest`). Кто создаёт учётки — `UX_TESTER` (имя области),
  попадает в журнал учёток.

## Быстрый старт

```python
import sys; sys.path.insert(0, '/home/user/TeddyTales/tool/ux_test')
import ux

u = ux.open('small')                        # 375×667, русский, чистый профиль
u.start_guest('Тедди')                      # «Пропустить…» → «Дать имя» → «Назвать» → окна → главный экран
u.shot(ux.out('моя_область', 'main.jpg'), zones=True, grid=True)
u.go_room('kitchen')                        # кольца ухода → «Еда»
u.open_shop()                               # лапа → «Магазин»
u.ensure_main()                             # закрыть всё, вернуться на главный экран
u.close()
```

Экраны: `'small'` 375×667, `'large'` 430×932, `'tablet'` 820×1180 (только
вертикально) или `(w, h)`. Язык: `lang='ru' | 'en' | 'zh'` — это язык
браузера при первом запуске; сменить язык в приложении — `u.set_language('zh')`.

## Справочник `ux.py`

**Открыть и войти**

* `ux.open(viewport='small', lang='ru', dpr=1, fresh=True, manual_clock=False, state=None, offline=False)` →
  объект `UX` на стартовой странице. `fresh=False, state=путь` — открыть с
  сохранённым профилем (`u.save_state(путь)`; в файле токен входа — хранить
  только в папке результатов, не в репозитории). `offline=True` — оборвать
  всю сеть, кроме сборки (проверка «нет связи»).
* `u.start_guest(name='Тедди')` — гость до главного экрана; по пути нажимает
  «Дать имя», вводит имя, «Назвать», закрывает «Тебя пригласил друг?»
  («Пропустить») и «Сегодня» («Закрыть»). `u.pressed` — что было нажато.
* `u.register_email(email, password, name)` → `'ok'` или текст ошибки с экрана.
* `u.login_email(email, password)` → `'ok'` или текст ошибки.
* `u.user_id()` — id игрока на сервере; `u.account` — запись в журнале учёток.

**Найти и нажать**

* `u.nodes()` — узлы экрана: `label`, `role` (`button`, `textbox`, `text`,
  `img`, `group`), `x, y, w, h` (CSS px). `u.labels()`, `u.dump(путь)`.
* `u.find(text, exact=False, role=None)` — узел по подписи (подстрока без
  регистра; список вариантов на трёх языках; `re.compile(...)`). Из
  нескольких — самый маленький (кнопка, а не панель).
* `u.tap_label(text, timeout=15, exact=..., role=...)` — дождаться и нажать.
  `u.try_tap(...)` — нажать, если есть. `u.wait_for(text, gone=False)`,
  `u.wait_any([...])`.
* `u.tap(x, y, hold=0)`, `u.tap_node(n)`, `u.swipe(x0, y0, x1, y1, ms=300)`,
  `u.scroll_to(text)` (колесо мыши), `u.fill_field(i, text)` (i-е поле
  сверху), `u.type_text(text)`, `u.tap_bear(ax, ay)` (точка артборда мишки
  1024×1024, по умолчанию животик).
* `u.wait_settle(quiet=1.0, timeout=15)` — экран успокоился: набор подписей
  не меняется `quiet` секунд и нет сетевых запросов. Картинка не замирает
  никогда (мишка дышит), поэтому ждём по дереву доступности.
* `u.back()` — кнопка «Назад» на экране или Escape. **Не вызывать
  `u.page.go_back()`** — стрелка браузера выходит из приложения на пустую страницу.

**Навигация**

* `u.ensure_main()` — закрыть окна и листы («Закрыть», «Готово»,
  «Пропустить», «Позже», «Отмена», «Назад», Escape) до главного экрана.
* `u.open_paw_menu()` — лапа «Главная» → веер «Обставить / Магазин / Обучение / Мишки».
* `u.open_section('furnish'|'shop'|'learning'|'catalog')`, `u.open_shop()`,
  `u.open_furnish()`, `u.open_learning()`, `u.open_catalog()`.
* `u.open_room_menu()` — общий круг «Показать уход» → кольца «Игра / Еда /
  Гигиена / Сон» (через 3 с без касаний сворачиваются).
* `u.go_room('play'|'kitchen'|'bath'|'bedroom')` (или «игровая», «кухня»,
  «ванная», «спальня»).
* `u.open_profile()`, `u.open_settings()`, `u.set_language('ru'|'en'|'zh')`.
* Инструменты (не предмет теста): `u.set_hero_via_tile('boy'|'girl')`,
  `u.set_stage_via_tile('newborn'|'baby'|'steps'|'growing'|'adult'|'child')`
  (с 08.12 плитка стадии — пять стадий мальчика по кругу) — первые две плитки
  ленты эмоций, до перезапуска, на сервер не уходят;
  `u.grow_up_via_profile()` — «Повзрослеть» в «Рост и развитие».

**Снимки, зоны, раскадровки**

* `u.shot(path, clip=None|'bear'|(x,y,w,h), zones=False, grid=False, title=None)` —
  JPEG (качество 80) или PNG по расширению; `zones=True` — рамки лапы, ленты,
  колец и кнопок комнаты; `grid=True` — сетка в точках экрана.
* `u.zones()` — рамки `(имя, x, y, w, h, цвет)`; `u.covered((x, y, w, h))` —
  какие зоны задевает прямоугольник (проверка «ничего поверх лапы и ленты»).
* `u.record(seconds, fps=30, out_dir, clip=None, action=None, pre=0.0)` —
  покадровая съёмка (нужно `ux.open(..., manual_clock=True)`): время
  страницы останавливается, каждый кадр приложения — ровно 1/60 с, снимок
  после каждого `60/fps`-го; `action()` — касание в момент `pre`. Кадры
  `f0000.jpg…` и `meta.json` (время каждого кадра). После съёмки время снова идёт.
  Медленно: ~0,3–1 с настоящего времени на кадр.
* `ux.contact_sheet(frames_or_dir, out, cols=4, cell_w=300, labels=None, title=None)` —
  лист кадров (раскадровка).
* `ux.overlay_zones(src, out, zones, dpr, origin, grid=True)` — рамки и сетка
  на готовом снимке.
* `ux.out('область', 'файл.jpg')` — путь в папке результатов (папки создаются).
* `ux.log_account(kind, **поля)` — дописать учётку в журнал, если создавали в обход стенда.

## Как перезапустить весь тест позже

1. Поднять сервер сборки (см. «Что нужно»), проверить
   `curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1:8160/TeddyTales/` → 200.
2. Дымовая проверка стенда (≈3 мин на экран):
   `python3 tool/ux_test/scenarios/harness_smoke.py` — гость на трёх
   экранах, мишка нарисован, покадровая съёмка тапа. Итог —
   `<UX_OUT>/harness/smoke.json`, кадры `smoke_*.jpg`.
3. Карта экранов заново (если менялся интерфейс):
   `python3 tool/ux_test/map_screens.py small large tablet` (≈6–10 мин на
   экран), черновик таблицы — `python3 tool/ux_test/map_screens.py --md /tmp/черновик.md`;
   сверить и обновить `screen_map.md`.
4. Сценарии областей: `UX_TESTER=<область> python3 tool/ux_test/scenarios/<область>.py`.
   Каждый сценарий пишет кадры в `<UX_OUT>/<область>/` и находки в свой журнал.

## Сценарии областей 06.12

Итог теста — `docs/ux-test-2026-12-06.md` (пункты U-01…U-61, ключевые кадры
`docs/ux-test/`). Запуск — из корня репозитория; каждый запуск создаёт
новых гостей (журнал `<UX_OUT>/accounts.jsonl`), кроме отмеченных «без
новых учёток». Сервер — только чтение. `_verify` — независимая проверка
находок той же области.

| Область | Файл | Как запустить |
|---|---|---|
| Дымовая проверка стенда | `harness_smoke.py` | `python3 tool/ux_test/scenarios/harness_smoke.py [small\|large\|tablet]` |
| Первые 10 минут | `onboarding.py` | `UX_TESTER=onboarding python3 tool/ux_test/scenarios/onboarding.py <шаг> <экран> <язык> [почта\|имя] [later]`; шаги `start`, `legal`, `timeline`, `signup` (новая почта), `guest`, `friend`. Весь прогон 06.12 — в шапке файла |
| — проверка | `onboarding_verify.py` | `UX_TESTER=onboarding-verify python3 tool/ux_test/scenarios/onboarding_verify.py later small zh` (также `named small ru`, `named tablet ru`, `zhwin small`, `offline small` — без связи, учётку не создаёт) |
| Главный экран и навигация | `navigation.py` | `UX_TESTER=navigation python3 tool/ux_test/scenarios/navigation.py large` (раскадровки, ≈10 мин), `... small tablet`; части `--parts header,rings,touch,paw,sections,topbuttons,rooms,toast,bubble,stroke,circle,child,relaunch,lang,low`; длинное имя `--name 'Ваня-Медвежонок'`. Часть `low` переводит часы на 12 ч и рвёт сеть — всегда последней |
| — проверка | `navigation_verify.py` | `UX_TESTER=navigation-verify python3 tool/ux_test/scenarios/navigation_verify.py large` (также `phones`, `toast2`) |
| Игровая: обустройство, магазин, вещи | `playroom.py` | `UX_TESTER=playroom python3 tool/ux_test/scenarios/playroom.py <фазы>`; фазы `newroom shop shopclose liftcheck buyall matrix matrix2 showcase hit tapnear stages reload lift`; экран — `PLAYROOM_VP`, сохранённый профиль — `PLAYROOM_STATE` |
| — расчёт 56 пар «место × вещь» | `playroom_geometry.py` | `python3 tool/ux_test/scenarios/playroom_geometry.py > <UX_OUT>/playroom/analytic/pairs.json` (без браузера и учёток) |
| — проверка | `playroom_verify.py` | `UX_TESTER=playroom-verify python3 tool/ux_test/scenarios/playroom_verify.py buy reload tapnear buymore small boy window zh` |
| Кухня, ванная, спальня | `rooms.py` | `UX_TESTER=rooms python3 tool/ux_test/scenarios/rooms.py small` (всё, ≈15–20 мин); части `--parts rooms,bottle,diaper,wash,sleep,cradle,dishes,cook,girl,girlbtn,lang` |
| — проверка | `rooms_verify.py` | `UX_TESTER=rooms-verify python3 tool/ux_test/scenarios/rooms_verify.py small` (части `--parts girl,newborn,baby,child_bath,cook,dishes,alarm`) |
| Профиль, рост, задания, приглашение, обучение, настройки, аккаунт | `profile.py` | `UX_TESTER=profile python3 tool/ux_test/scenarios/profile.py <шаг> <экран> [язык] [часовой пояс]`; шаги `profile tasks invite learning settings delete screens tz` (`delete` удаляет созданного им же гостя) |
| — проверка | `profile_verify.py` | `UX_TESTER=profile-verify python3 tool/ux_test/scenarios/profile_verify.py <шаг> small`; шаги `main girl state age link` (`link` привязывает тестовую почту) |
| Стадии 1–5, английский и китайский | `stages-lang.py` | `UX_TESTER=stages-lang python3 tool/ux_test/scenarios/stages-lang.py stages large`, `... lang small en`, `... lang tablet zh` |
| — проверка | `stages-lang_verify.py` | `UX_TESTER=stages-lang-verify python3 tool/ux_test/scenarios/stages-lang_verify.py en small` (также `zhfirst tablet`, `stages large`) |
| — подсказка на кухне (en) | `stages-lang_verify_hint.py` | `python3 tool/ux_test/scenarios/stages-lang_verify_hint.py` — сохранённый гость прогона `en small`, без новых учёток |
| — цены с цифрой 4 | `stages-lang_verify_floor.py` | `python3 tool/ux_test/scenarios/stages-lang_verify_floor.py` — сохранённый гость прогона `en small`, без новых учёток |

Кадры каждой области — `<UX_OUT>/<область>/` (проверки — подпапка
`verify/`), там же листы раскадровок и журналы прогонов (`run.json`,
`results_*.json`, `journal.jsonl`).

## Тонкости

* Загрузка приложения — 2–3 с, путь гостя до главного экрана — 15–25 с,
  обход одного экрана целиком — 6–10 мин. Несколько браузеров сразу
  замедляют все (рендер программный).
* Обычный текст тоже попадает в узлы (роль `text`), но не весь: таблица
  карточки рождения и подписи комнат могут быть без подписи — тогда только
  координаты (см. `screen_map.md`).
* Места вещей в игровой — кнопки **без подписи**; тап по мишке — реакция
  характера (не путать с местом вещи).
* Роли узлов: переключатели настроек — `switch` без подписи (подпись — у
  строки `group` слева); карточки вещей в магазине — `group`
  («Полка-домик / 150»), не `button` — нажимать по подписи без `role`.
* Плитки ленты эмоций за правым краем тоже есть в дереве (x больше ширины
  экрана) — `find` их отбрасывает (`visible=True`); для пролистанных экранов
  (профиль, настройки) передавайте `visible=False`, чтобы найти узел за краем.
* У вкладки «Регистрация» и кнопки отправки по-китайски одна подпись «注册» —
  стенд различает их по высоте (вкладка выше).
* Окна закрываются с анимацией, их кнопки ещё ~1 с остаются в дереве;
  нажатие по «старой» кнопке попадает в следующее окно в той же точке.
  `_onboard` после каждого нажатия ждёт 1,2 с.
* Обход `map_screens.py` в двух браузерах сразу — ~4–5 мин на экран, в трёх —
  заметно дольше; покадровая съёмка — ~0,5 с настоящего времени на кадр
  (2,5 с при 10 к/с — 13 с).
* После входа на сервер сразу всплывают «Тебя пригласил друг?» и
  «Сегодня» (известно, решение 06.12) — `start_guest` их закрывает.
  `u.pressed` показывает, что всплыло.
* При повторном открытии с сохранённым профилем «Сегодня» всплывает снова,
  пока награда дня не забрана.
* Китайские шрифты Flutter подкачивает с `fonts.gstatic.com` при первом
  показе — первые кадры на китайском могут быть с квадратами, ждите `wait_settle`.
* Запросы к `android.clients.google.com` отклоняются прокси — это сам
  Chromium, к приложению отношения не имеет.
