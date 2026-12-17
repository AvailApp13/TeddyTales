# Переезд сервера в новый проект Supabase

Памятка составлена 21.11.2026 и перенесена в репозиторий 29.11, чтобы
подготовку не делать второй раз. Файлы — `docs/supabase-move/`.

## Что случилось

- Проект `bwvwzzquiepghebskaib` (бесплатный тариф) заснул от недели без
  запросов. 17.11 его восстановление сорвалось: статус `RESTORE_FAILED`.
- На бесплатном тарифе резервных копий нет; «Download backup» в панели
  даёт только команды для работающей базы. Данные может вернуть только
  поддержка: заявка **SU-562804** от 21.11, ответа нет (бесплатным
  ответ не гарантирован).
- Новый бесплатный проект на аккаунте заказчика создать нельзя: лимит —
  2 активных бесплатных проекта на аккаунт, он занят.
- Решение заказчика 21.11: **отдельный аккаунт Supabase под TeddyTales**
  (тариф Free). 28.11 отложено: «по Supabase решим чуть позже».

## Что проверено (без обращения к Supabase)

Все миграции `supabase/migrations/0001…0032` поставлены на чистую базу,
устроенную как новый проект Supabase (PostgreSQL 16, роли и схемы из
`docs/supabase-move/baseline_b.sql`), двумя независимыми прогонами:

- ошибок нет, ни по одной транзакции на файл, ни одной общей;
- после установки: 27 таблиц (у всех RLS), 64 функции, 8 триггеров,
  31 политика, 28 ключей `game_config`, 300 заданий обучения;
- регистрация создаёт кабинет и мишку; `open_account`, `pet_snapshot`,
  покупки, кухня, обучение, подарки, приглашения, панель, модерация имён,
  снятие доступа, тихие часы — отвечают правильно.

Повторить проверку: `bash docs/supabase-move/run_b.sh` и
`bash docs/supabase-move/postcheck_b.sh` (нужен PostgreSQL 16 в
`/usr/lib/postgresql/16/bin`, запуск от root).

## Порядок переезда

1. **Заказчик:** новый аккаунт Supabase (другая почта) → организация
   TeddyTales (Free) → проект TeddyTales, регион Southeast Asia
   (Singapore). Пароль базы хранит у себя. Переподключает коннектор
   Supabase в Claude к новому аккаунту.
2. **До любой регистрации пользователей** — применить миграции по
   порядку. В файлах есть `REVOKE`/`DROP`: если коннектор ждёт
   подтверждения, заказчик нажимает «Разрешить» на каждую.
   Пользователь, созданный до миграций, остаётся без кабинета — такого
   удалить и зарегистрировать заново.
3. После 0032 — патчи (безопасно применять всегда):
   - `patch_a_0032_explicit_grants.sql` — права на таблицы, если новый
     проект не открывает их автоматически;
   - `patch_b_function_grants.sql` — то же для функций.
4. ⚠ **Ждёт решения заказчика:** `patch_b_pets_lockdown.sql` — закрывает
   прямую запись приложения в `pets` (можно было мгновенно вырастить
   мишку и бесконечно получать награды за стадии, ставить имя в обход
   фильтра). Работе приложения не мешает.
5. Проверки: расширения `http`, `pg_cron`, `supabase_vault`; задание
   `store-catalog-refresh` стоит на паузе; у `anon`/`authenticated` есть
   права на таблицы; у `postgres` — `TRIGGER` и `DELETE` на `auth.users`.
6. Развернуть функции `supabase/functions/send-push` и
   `verify-purchase`. Проверку JWT на шлюзе выключить: обе функции сами
   проверяют вошедшего.
7. Внести почту администратора в `staff_invites` **до** его регистрации
   в панели.
8. Заменить адрес и публикуемый ключ: `lib/backend/supabase_store.dart`
   (`BackendConfig`, запасные значения `SUPABASE_URL` и
   `SUPABASE_PUBLISHABLE_KEY`) и `admin/index.html` (`SUPABASE_URL`,
   `SUPABASE_KEY`). Затем: сборка в Codemagic, панель на `gh-pages`,
   живое приложение. В `codemagic.yaml` менять нечего.
9. Чтобы бесплатный проект не засыпал — ежедневный запрос к серверу из
   GitHub Actions (заказчик 21.11 не возражал, ждёт его «да»).

## Ход переезда

**29.11, шаг 1 — готово.** Новый аккаунт Supabase — вход через GitHub
TeddyTales («Continue with GitHub»). Организация `TeddyTales` (Free).
Проект `TeddyTales`, ref **`biqjakknougolmnaqyae`**,
`https://biqjakknougolmnaqyae.supabase.co`, регион Southeast Asia
(Singapore) `ap-southeast-1`, Nano. При создании:
- GitHub (optional) — не подключали;
- пароль базы — «Generate a password», хранит заказчик (в чат не
  присылать);
- Region — через «Need a specific region?» (просто «Asia-Pacific» — общая
  зона, город выбирает Supabase);
- Data access: Enable Data API — вкл.; Grant API access to new tables
  automatically — **вкл.** (как в старом проекте); Enable RLS on new
  tables automatically — **выкл.** (RLS включают сами миграции: все 27
  таблиц проверены 29.11);
- Advanced configuration — по умолчанию.

**29.11, проверка старого проекта** (`bwvwzzquiepghebskaib`, коннектор
ещё на старом аккаунте): статус `RESTORE_FAILED`, база не отвечает
(«Database is possibly not accessible»). Отвечает только список функций:
`verify-purchase` — тот же код, что в репозитории (26.09); `send-push` —
версия 06.10, в репозитории новее (тихие часы 17.11); `apns-check` —
выключенная заглушка (разовая проверка ключа APNs 06.10), не нужна.
Данные вытянуть нельзя — только если поддержка (SU-562804) поднимет базу.
В панели старого аккаунта — баннер о неоплаченных счетах другой
организации (не TeddyTales); не трогаем.

**29.11, шаг 1б — готово.** Коннектор Supabase в Claude переподключён к
новому аккаунту — делать в **Safari** (там вход в новый Supabase; в Chrome
— старый): claude.ai → Настройки → Плагины → Supabase → в блоке
«Коннекторы» «···» у «Подключено» (не верхние «···» у «Добавлено» —
те удаляют плагин) → Отключить → Подключить → Organization `TeddyTales`
(слитно; старая — «Teddy Tales» с пробелом) → Authorize Claude.
Коннектор видит только новый проект `biqjakknougolmnaqyae`
(`ACTIVE_HEALTHY`, PostgreSQL 17).

**29.11, шаги 2–5 — готово.** Разрешения коннектора на время переезда:
claude.ai → Плагины → Supabase → вкладка «Разрешения» → группа
«Инструменты записи/удаления» — «Всегда разрешать» (⚠ после переезда
вернуть «Спрашивать»). Заказчик 29.11: патч `patch_b_pets_lockdown` —
**ставить** («давай, супер»).

Как ставили (без перепечатки 285 КБ SQL): временная схема `_stage` и
функция `public._stage_put(nonce, name, body)` с одноразовым ключом →
файлы переданы с компьютера через PostgREST байт в байт (md5 каждого
сверен) → `apply_migration` с обёрткой
`do $w$ … select body into strict b from _stage.src where name = … and md5 = …; execute b; $w$`
→ затем в `supabase_migrations.schema_migrations` текст обёртки заменён
настоящим (md5 совпадают) → `_stage` и `_stage_put` удалены.

В истории 35 миграций: `0001…0032` + `0033_explicit_table_grants`
(patch_a), `0034_function_grants` (patch_b_function_grants),
`0035_pets_lockdown` (patch_b_pets_lockdown).

Сверка с эталоном (`run_b.sh` с теми же тремя патчами, PostgreSQL 16) —
`supabase-move/fingerprint.sql`: совпали таблицы (27, у всех RLS),
колонки (185), функции (64), политики (31), триггеры (8), права на
таблицы (527) и функции, задание cron (`store-catalog-refresh`,
выключено), начальные данные (449 строк по 7 таблицам; у заданий
обучения отпечаток совпал при сортировке `collate "C"` — база проекта в
`en_US.UTF-8`). У `postgres` на `auth.users` есть TRIGGER и DELETE (плюс
стандартный TRUNCATE Supabase). Расширения `http`, `pg_cron`,
`supabase_vault` — есть. Пользователей — 0.

Советник безопасности (29.11) — ничего нового: 4 таблицы с RLS без
политик (`player_tasks`, `push_tokens`, `referrals`, `store_catalog` —
доступ только через функции сервера); SECURITY DEFINER для `authenticated`
— это API приложения; `refresh_store_catalog()` «доступна anon» — внутри
отказ при `session_user = 'authenticator'`.

**29.11, шаг 6 — готово.** Функции `send-push` (версия из репозитория,
с тихими часами) и `verify-purchase` развёрнуты через коннектор,
`verify_jwt = false` (обе проверяют вошедшего сами). Проверка без входа:
`send-push` OPTIONS → 200 «ok», POST → 403 `forbidden`; `verify-purchase`
GET → 405, POST → 401 `auth`. Заглушку `apns-check` не переносили.

**29.11, шаг 8 (код) — готово.** Новый адрес и публикуемый ключ
(`sb_publishable_UVdA…`) — в `lib/backend/supabase_store.dart` и
`admin/index.html`. Осталось: сборка в Codemagic, панель (где держать —
см. `docs/github-move.md`), живое приложение — после настроек входа.

**29.11, настройки входа — готово** (заказчик в панели, Safari):
Authentication → Sign In / Providers → User Signups: Allow new users to
sign up — вкл.; Allow manual linking — **вкл.** (был выкл.); Allow
anonymous sign-ins — вкл.; Confirm email — выкл.; Save changes.
Auth Providers → Apple: Enable — вкл., Client IDs `com.teddytales.app`,
Secret Key — пусто, Allow users without an email — выкл.; Save.
Attack Protection: CAPTCHA — выкл. (так и было); Prevent use of leaked
passwords — выкл. (на бесплатном тарифе недоступно). Проверено по
`/auth/v1/settings`: гости, почта без подтверждения, Apple — вкл.,
Google — выкл. Предупреждения панели («анонимы получают роль
authenticated», «включите CAPTCHA») — ожидаемые, не трогаем.

**29.11, шаг 7 — готово.** Почта заказчика внесена в `staff_invites`
с ролью `admin` (роли: `admin`, `orders`) — доступ появится при его
регистрации в панели.

**29.11, проверка в браузере** (сборка с новым адресом, Playwright,
393×852): стартовая страница → «Пропустить и посмотреть приложение» →
`POST /auth/v1/signup` 200, `rpc/open_account` 200, `room_layout`,
`game_config`, `phrases`, `notification_texts`, `edu_tasks` — 200;
карточка «Родился малыш!» с данными сервера. Проверочный гость удалён
(`delete from auth.users` — каскадом ушли игрок и мишка). Живое
приложение — версия 224 (в артефакте запросы к серверу браузер не
пропускает — там приложение работает «без сети», как и раньше).

**29.11, шаг 9 — готово** (заказчик: «да»). Ежедневный запрос к базе,
чтобы бесплатный проект не уснул: `.github/workflows/keep-alive.yml` в
ветке **`main`** (задания по расписанию GitHub запускает только из ветки
по умолчанию; в рабочей ветке его нет). Каждый день в 03:17 UTC —
`GET /rest/v1/game_config?select=key&limit=1` с публикуемым ключом, три
попытки; не 200 — задание падает с ошибкой (видно в Actions). Есть
ручной запуск (Run workflow). У закрытого репозитория расписание GitHub
не отключает.

⚠ На 29.11 GitHub задание не подхватил: в списке Actions его нет, ручной
запуск через API — 404, отправка в `main` с правкой файла тоже не
запустила (после смены входа Claude в GitHub на AvailApp13 отправки не
запускают задания; запуски 06:02 были от отправки под TeddyTales).
Нужно один раз на сайте: github.com/TeddyTales/TeddyTales → Actions →
«Supabase keep-alive» → Run workflow; если его нет в списке — открыть
`.github/workflows/keep-alive.yml` в `main`, «карандаш», Commit changes
(от имени TeddyTales) — запуск пойдёт сам.

Ждёт: ключ APNs в Vault — после доступа администратора к новому
аккаунту App Store (ключ выпускает команда, которой принадлежит
`com.teddytales.app`); где держать панель администратора (старая на
`availapp13.github.io/TeddyTales/admin/` смотрит на старый сервер);
сборка в Codemagic — после App Store.

## Что заказчик настраивает в панели Supabase сам

- **Authentication → Providers:** регистрация включена; Email включён,
  Confirm email **выключен** (решение 24.09); Allow anonymous sign-ins и
  Allow manual linking **включены**; Apple включён, Client IDs —
  `com.teddytales.app`, Secret Key пустой; Google не включать.
- **Attack Protection:** CAPTCHA выключена (приложение её не передаёт).
- **Vault:** три секрета для push — `apns_key_p8` (весь текст файла
  `AuthKey_….p8`), `apns_key_id`, `apns_team_id`. Файл `.p8` Apple
  отдаёт один раз; если его нет — создать новый ключ в Apple Developer
  (см. `docs/push-notifications.md`).
- **Edge Functions → Secrets** (для покупок, пока не обязательно):
  `APPSTORE_ISSUER_ID`, `APPSTORE_KEY_ID`, `APPSTORE_PRIVATE_KEY`,
  `APPSTORE_BUNDLE_ID`, `GOOGLE_SERVICE_ACCOUNT`, `GOOGLE_PACKAGE_NAME`
  (`docs/store-purchases.md`).

Секреты в чат и в репозиторий не попадают: заказчик вводит их в панели.

## Что пропадёт, если поддержка не вернёт старый проект

Тестовые аккаунты и мишки; правки, сделанные через панель (цены,
тексты, стоп-слова, склонности знаков); сотрудники панели; секреты
Vault. Значения из миграций вернутся сами, включая заглушки испытаний
(`test_wallet_floor` = 5000, `food_rules.refuse_at` = 0).

С 12.12 на сервере значения как в игре, не из миграций (план показа,
п. 7): `test_wallet_floor` = 0, `stage_durations.growing` = 228
(`food_rules.refuse_at` = 0 — как в миграциях: 95 включать только вместе с
видимым отказом «Я сыт!»). Задания дня («Поиграй», купание малыша) — в
миграции 0042, вернутся сами. На базе, поднятой заново, — повторить:

```sql
update public.game_config set value = '0'::jsonb where key = 'test_wallet_floor';
update public.game_config set value = jsonb_set(value, '{growing}', '228'::jsonb) where key = 'stage_durations';
```
