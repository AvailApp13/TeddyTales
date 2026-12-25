# Google Play: «Безопасность данных» и раздел «Контент приложения»

> Черновик 05.12.2026. Ответы — по тому, что делает **Android-сборка**
> сейчас (dee59ac). Заполняется в Play Console → Policy → App content.
> Названия пунктов — как в английском интерфейсе Play Console. Отличия от
> iPhone: на Android нет входа через Apple (`appleSignInReady` — только
> iOS) и пока нет push с сервера (FCM не подключён).
>
> **Обновлено 21.12**: с 16.12 приложение присылает для админки модель
> телефона, систему, версию, время в игре и ошибки, сервер по IP узнаёт
> страну и город (миграция 0046) — добавлены Approximate location, Crash
> logs, Diagnostics; политика — так же.

## 1. Data collection and security

| Вопрос | Ответ |
|---|---|
| Does your app collect or share any of the required user data types? | **Yes** |
| Is all of the user data collected by your app encrypted in transit? | **Yes** (HTTPS к Supabase) |
| Which of the following methods of account creation does your app support? | **Username and password** (e-mail и пароль). Плюс вход без регистрации — анонимный аккаунт |
| Delete account URL (обязательно) | `[URL УДАЛЕНИЯ АККАУНТА]` — открытая страница: как удалить в приложении и как без него (письмом на [E-MAIL]), что удаляется и что остаётся (README, вопрос 2) |
| Do you provide a way for users to request that some or all of their data is deleted, without requiring them to delete their account? | **No** (имя мишки меняется, остальное — только удалением аккаунта) |

## 2. Data types

| Категория → тип | Collected | Shared | Ephemeral | Required / Optional | Purposes |
|---|---|---|---|---|---|
| Personal info → **Email address** | Yes | No | No | **Optional** (можно играть гостем) | App functionality, Account management |
| Personal info → **User IDs** | Yes | No | No | Required (аккаунт создаётся сам) | App functionality, Account management |
| App activity → **App interactions** | Yes | No | No | Required | App functionality, Analytics |
| App activity → **Other user-generated content** | Yes (имя мишки) | No | No | Optional (можно «Позже») | App functionality |
| Location → **Approximate location** | Yes (с 16.12) | No | No | Required | App functionality, Analytics |
| App info and performance → **Crash logs** | Yes (с 16.12) | No | No | Required | App functionality |
| App info and performance → **Diagnostics** | Yes (с 16.12) | No | No | Required | App functionality |
| Financial info → **Purchase history** | **Когда включим покупки за деньги** | No | No | Optional | App functionality |

Что за этим стоит:

- **App interactions** — журнал действий ухода со временем (из него
  складываются характер и рост), задания дня, обучение; общие числа в
  панели (игроки, активные за сутки); отметка «в игре» раз в минуту и
  время в приложении. Analytics — из-за общих чисел.
- **Approximate location** — страна и город по IP, примерно (сервис
  DB-IP); IP после ответа стирается, храним страну и город.
- **Crash logs** — сбои Dart и Flutter: текст, стек, экран.
- **Diagnostics** — модель телефона, система и версия, версия приложения;
  неудачные запросы к серверу, риг не загрузился.
- **Purchase history** — товар, транзакция и ответ Google при проверке.
  Сейчас список товаров на сервере пуст: если в первом выпуске покупок
  нет — не отмечаем.

Не собираем (отвечаем **No**):

- **Precise location** — нет: GPS не запрашиваем. Часовой пояс (смещение
  от UTC) — не местоположение.
- **Device or other IDs** — нет: рекламного ID нет, Firebase не подключён.
  ⚠ Подключим push через FCM — пересмотреть (токен FCM).
- **App info and performance → Other app performance data** — нет.
- **Personal info:** Name, Address, Phone, Race, Political/Religious
  beliefs, Sexual orientation, Other info — нет. **Age** — нет:
  возрастная группа («Взрослый / Ребёнок до 12») на сервер не уходит.
- **Financial info:** платёжные данные, кредитная история — нет (оплату
  проводит Google Play).
- **Photos and videos** — нет: своё фото для «Картины с сердцем» (с 16.12)
  остаётся только на телефоне.
- **Health and fitness, Messages, Audio, Files and docs,
  Calendar, Contacts, Web browsing, App activity → Installed apps / In-app
  search history** — нет.

**Shared — нигде.** Supabase (сервер) и DB-IP (страна и город по IP)
работают по нашему поручению — по определению Google это не «передача». Оплату проводит сама Google Play.

## 3. Security practices

| Вопрос | Ответ |
|---|---|
| Data is encrypted in transit | Yes |
| You can request that data be deleted | Yes — в приложении (Профиль → Настройки → Аккаунт → «Удалить аккаунт») и по ссылке удаления |
| Committed to follow the Play Families Policy | Только если аудитория включает детей до 13 — `age-rating.md`, раздел 3 |
| Independent security review | No |

## 4. Остальные пункты «App content»

| Пункт | Ответ |
|---|---|
| Privacy policy | `[URL ПОЛИТИКИ]` |
| Ads — Does your app contain ads? | **No** |
| App access | **All functionality is available without special access** — «Пропустить и посмотреть приложение» (гость). Подтверждение почты кодом по решению 24.09 выключено — перед подачей проверить в Supabase (Authentication → Email → Confirm email) |
| Content rating | анкета IARC — `age-rating.md` |
| Target audience and content | `age-rating.md`, раздел 3 (решение Ирины) |
| News app | No |
| Government app | No |
| Financial features | My app doesn't provide any financial features |
| Health apps | My app does not have any health features |
| Data safety | этот файл |

## 5. Разрешения Android-сборки (для сверки с ответами)

Из `android/app/src/main/AndroidManifest.xml` и плагинов:

- `INTERNET` — сервер;
- `POST_NOTIFICATIONS`, `VIBRATE`, `RECEIVE_BOOT_COMPLETED` — напоминания
  и запасной будильник-уведомление (неточное время,
  `inexactAllowWhileIdle`, поэтому декларация «точных будильников» не
  нужна);
- `SET_ALARM` — будильник «Давай проснёмся вместе» в приложении «Часы»;
- `com.android.vending.BILLING` — приходит с библиотекой покупок Google
  Play.

Нет: геолокации, камеры, микрофона, контактов, файлов, рекламного ID.
Фото для «Картины с сердцем» (с 16.12) — через системные окна камеры и
галереи (`image_picker`), отдельного разрешения не нужно.

## 6. Когда пересмотреть

- подключили FCM (push на Android) → Device or other IDs;
- включили покупки → Purchase history;
- стали хранить возрастную группу → Personal info → Age (если это будет
  возраст, а не только выбор набора игр — уточнить);
- аудитория «для всей семьи» → Families Policy.

Источник правил: https://support.google.com/googleplay/android-developer/answer/10787469
