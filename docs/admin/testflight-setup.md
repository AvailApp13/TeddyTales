# TeddyTales Admin — завести в App Store Connect и собрать (один раз)

Админка — отдельное приложение, только в TestFlight, на проверку Apple не
подаётся (внутренним тестировщикам проверка не нужна). Код — ветка
`admin-panel`, папка `admin_app/`, сценарий Codemagic «Admin → TestFlight».
Названия — по-английски (CLAUDE.md, 29.11).

## 1. Идентификатор (developer.apple.com, 2 минуты)

Certificates, IDs & Profiles → Identifiers → «+» → App IDs → App →
- Description: `TeddyTales Admin`
- Bundle ID: Explicit, `com.teddytales.admin`
- галочки не нужны → Continue → Register.

## 2. Приложение (App Store Connect, 3 минуты)

Apps → «+» → New App:
- Platforms: iOS
- Name: `TeddyTales Admin` (если имя занято — `TeddyTales Admin Panel`; его
  видят только тестировщики)
- Primary Language: Russian
- Bundle ID: `com.teddytales.admin`
- SKU: `teddytales-admin`
- User Access: Full Access → Create.

Дальше в новом приложении:
- App Information → **Apple ID** (число) — скопировать;
- TestFlight → Internal Testing → «+» → группа `Internal testers` → добавить
  себя (и кого нужно из команды).

## 3. Codemagic (1 минута)

Teams → Global variables and secrets → группа `appstore` → добавить
`ADMIN_APP_STORE_APP_ID` = Apple ID из шага 2 (не секретная).

## 4. Сборка

Start new build → ветка **`admin-panel`** → сценарий **«Admin → TestFlight»**
→ Start. Через 10–20 минут после сборки — TestFlight на iPhone →
TeddyTales Admin → «Установить».

## 5. Вход

Почта, на которую был выдан доступ к прежней панели (`ru…@gmail.com`, роль
«администратор»), и новый пароль → «Создать доступ», потом «Войти». Сервер
сам выдаст роль. Других людей добавляете в админке: «Ещё» → «Доступы».

## Игра

Устройство, «в игре», время в приложении, ошибки, страна и город начнут
приходить после следующей сборки игры (основная ветка
`claude/greeting-5sa20d`, сценарий «iOS → TestFlight», как всегда). До неё в
админке у игроков вместо этих полей — «—».

⚠ Перед выпуском игры в App Store: в анкете конфиденциальности App Store
Connect (App Privacy) отметить «Диагностика» (сбои), «Примерное
местоположение» (страна и город по сети) и «Взаимодействие с продуктом»
(время в приложении) — без привязки к личности и без отслеживания; то же — в
политике конфиденциальности (для Китая — PIPL). Адрес сети уходит в DB-IP
(api.db-ip.com) для страны и города и у нас не хранится.
