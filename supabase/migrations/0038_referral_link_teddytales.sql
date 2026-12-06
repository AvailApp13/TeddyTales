-- 0038: ссылка приглашения — на GitHub TeddyTales (заказчик 06.12, тест
-- U-32: «сейчас — страница приглашения на GitHub TeddyTales; для Китая —
-- вопрос Ирине про страницу на teddytales.com»).
--
-- ⚠ НЕ ВЫПОЛНЕНО на сервере. Ждёт «да» заказчика и публикации страницы.
-- Сейчас ключ ведёт на https://availapp13.github.io/TeddyTales/invite.html
-- (миграция 0025) — адрес прежнего репозитория, который теперь только
-- резервная копия. Выполнять ПОСЛЕ того, как по новому адресу открывается
-- страница: иначе у всех игроков ссылка в «Поделиться» поведёт на 404.
--
-- Что нужно до запуска:
--   1. GitHub Pages у TeddyTales/TeddyTales: у закрытого репозитория на
--      бесплатном аккаунте Pages не работает (docs/github-move.md) —
--      нужен GitHub Pro или открытый репозиторий для веб-версии.
--   2. Ветка gh-pages с веб-сборкой (base-href /TeddyTales/) — в ней
--      web/invite.html превращается в /TeddyTales/invite.html.
--   3. Проверить, что https://teddytales.github.io/TeddyTales/invite.html
--      открывается, и только потом выполнить запрос ниже.
--
-- Совместимо со сборкой TestFlight: приложение берёт ссылку из ответа
-- сервера как есть (ReferralInfo.link) и дописывает ?ref=КОД.

update public.game_config
set value = value || jsonb_build_object(
  'link', 'https://teddytales.github.io/TeddyTales/invite.html')
where key = 'referral';
