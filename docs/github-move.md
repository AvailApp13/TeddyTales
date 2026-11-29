# Переезд репозитория в организацию TeddyTales (с 29.11)

Заказчик 29.11: репозиторий переносим целиком в отдельную организацию
GitHub **TeddyTales**, закрытым; идём по шагам вместе. Здесь — что и где
заполняли, чтобы повторить без переписки. Названия — только по-английски.

## Шаг 1. Новый репозиторий

github.com → New repository:

| Поле | Значение | Почему |
|---|---|---|
| Owner | `TeddyTales` (организация) | |
| Repository name | `TeddyTales` | веб-версия и панель собраны под адрес `/TeddyTales/` — с тем же именем их не пересобирать |
| Description | `App TeddyTales` | |
| Visibility | Private | |
| Add README | Off | репозиторий должен быть пустым — тогда вся история и ветки переносятся без конфликтов |
| Add .gitignore | No .gitignore | свой `.gitignore` придёт с историей |
| Add license | No license | без лицензии все права у владельца; лицензия (MIT и др.) разрешила бы чужим брать код |

Синяя плашка «TeddyTales/TeddyTales is a special repository…» — не про
нас: это README профиля, работает только у открытых репозиториев с README.

## Шаг 2. Временное имя `TeddyTales-new`

Сессия Claude не может подключить второй репозиторий с тем же именем
(папки называются по имени, старый `availapp13/teddytales` уже подключён).
Новый репозиторий: Settings → Repository name → `TeddyTales-new` → Rename.
После переноса истории имя вернём на `TeddyTales`.

## Шаг 3. Доступ Claude к организации

https://claude.ai/connect-github → установить приложение Claude на
организацию `TeddyTales` → Only select repositories → `TeddyTales-new`.

Страница: «Установить в другом аккаунте ↗» (кнопку «Отключить» не
трогать) → GitHub «Install & Authorize on your personal account
TeddyTales» → Only select repositories → `TeddyTales/TeddyTales-new` →
Install & Authorize. После этого claude.ai подключён к GitHub как
**TeddyTales** (TeddyTales — личный аккаунт GitHub, не организация).

## Шаг 4. Перенос истории (делает Claude) — 29.11, готово

Полная копия старого репозитория (`git clone --mirror`), затем отправка
всех веток в новый. Перенесено 6 веток: `main`, `gh-pages`,
`claude/greeting-5sa20d` (рабочая), `claude/hero-animation-setup-exnpp8`,
`claude/media-cache`, `claude/parts-v6-cache`. Меток (tags) не было.
Коммиты совпадают с оригиналом один в один; основная ветка — `main`, как
в старом. Старый репозиторий не тронут — резервная копия.

## Что ещё привязано к старому адресу (решить по ходу)

- Ссылка «поделиться» в приложении — `https://availapp13.github.io/TeddyTales/`
  (`lib/main.dart:561`, тест `test/share_card_test.dart`) — правка кода,
  только по команде заказчика.
- Веб-версия и панель администратора на GitHub Pages (ветка `gh-pages`):
  у закрытого репозитория на бесплатном личном аккаунте Pages не работает
  (нужен GitHub Pro) — решить, где держать панель.
- Codemagic (сборки для App Store) подключён к `AvailApp13/TeddyTales` —
  переподключить к новому (`docs/release-ios.md`).
- Новые сессии Claude — с репозиторием `TeddyTales/TeddyTales`.
- Секретов в GitHub Actions нет (`build-parts.yml`, `fetch-media.yml` их
  не используют).

## Шаг 5. Вернуть имя — 29.11, готово

Settings → Repository name → `TeddyTales` → Rename. Итог:
**`TeddyTales/TeddyTales`**, закрытый.

- Жёлтые плашки «had recent pushes — Compare & pull request» и синяя
  «is special» — не нажимать, ничего делать не нужно.
- В `main` только PDF с ТЗ — так было и в старом; проект — в ветке
  `claude/greeting-5sa20d`.
- При первой отправке рабочей ветки в новом репозитории сами отработали
  наши сборки (`fetch-media.yml`, `build-parts.yml`) и пересобрали ветки
  `claude/media-cache` и `claude/parts-v6-cache` — так задумано.
- Эта сессия Claude ходит в репозиторий по прежнему имени
  `TeddyTales/TeddyTales-new` (GitHub перенаправляет). Новые сессии —
  сразу с `TeddyTales/TeddyTales`.

## Дальше

Новый Supabase — `docs/supabase-move.md`, «Порядок переезда».
