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

## Дальше

Шаги дописываются по ходу.
