-- Задания дня «Поиграй» и «Искупай мишку» (заказчик 12.12: «Сборка
-- TestFlight стоит, включай задания дня»).
--
-- ✅ ПРИМЕНЕНО 12.12 в 14:35:48 UTC (UPDATE одной строки через execute_sql,
-- `game_config.updated_at` = 2026-12-12 14:35:48 UTC) — вместе со сборкой
-- TestFlight, где есть «Поиграть» (ux/play) и купание малыша стадии 2
-- (ux/stage3, docs/baby-stage.md, «Купание малыша стадии 2»). Файл оставлен,
-- чтобы база, поднятая заново из миграций, пришла к тому же
-- (docs/supabase-move.md); повторный запуск ничего не меняет.
--
-- Что меняется:
--   off  ["play"] → []           — «Поиграй с мишкой» снова выдаётся
--                                   (U-03 закрыт: кнопка «Поиграть» есть);
--   skip.boy.newborn += "play"   — новорождённому мальчику игры нет;
--   skip.boy.crawling ["wash"] → [] — малыш стадии 2 купается своей сценой,
--                                   «Искупай мишку» ему снова выпадает.
-- Девочке на стадиях 1–2 — кнопки «ребёнка» (U-02), ей выдаётся всё; когда
-- встанет её малыш — добавить своё "girl": {...} (ветка ux/girl-baby).
-- Функции и таблицы не трогаются; уже выданные сегодня задания остаются,
-- новый набор — со следующего дня игрока (ensure_tasks, миграция 0039).
--
-- Было (сверено 12.12 перед UPDATE):
--   {"off": ["play"], "skip": {"boy": {"newborn": ["cook", "feed", "wash"],
--    "crawling": ["wash"]}}, "per_day": 3, "weekly_days": 5,
--    "weekly_reward": 50}
-- Стало:
--   {"off": [], "skip": {"boy": {"newborn": ["cook", "feed", "wash", "play"],
--    "crawling": []}}, "per_day": 3, "weekly_days": 5, "weekly_reward": 50}
--
-- ВЕРНУТЬ как было:
--   update public.game_config
--   set value = value || '{"off": ["play"], "skip": {"boy": {"newborn": ["cook", "feed", "wash"], "crawling": ["wash"]}}}'::jsonb
--   where key = 'daily_tasks_meta';
update public.game_config
set value = value || '{"off": [], "skip": {"boy": {"newborn": ["cook", "feed", "wash", "play"], "crawling": []}}}'::jsonb,
    updated_at = now()
where key = 'daily_tasks_meta';
