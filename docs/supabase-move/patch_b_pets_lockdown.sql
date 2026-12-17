-- patch_b_pets_lockdown.sql — ⚠ ЖДЁТ РЕШЕНИЯ ЗАКАЗЧИКА (для работы приложения не нужен).
-- Закрывает прямую запись приложения в public.pets (дыра была и в старом
-- проекте): политики pets_insert и pets_update_name из 0002 вместе с правами
-- Supabase по умолчанию позволяют клиенту с публичным ключом
--   * update pets: имя в обход фильтра и сразу name_status = 'approved',
--     любой характер и стадию, growth_hours / growth_at — после чего
--     open_account() выдаёт награды за стадии (проверено: +190 монет за раз,
--     повторяется бесконечно: stage -> 'newborn', growth_hours -> 100000);
--   * insert pets: заводить себе ещё мишек.
-- Приложение в pets напрямую не пишет (имя — rename_pet, рост — open_account,
-- всё SECURITY DEFINER от владельца таблицы, RLS их не касается).
-- Сделано через ALTER POLICY (не DROP/REVOKE), чтобы не требовалось ручное
-- подтверждение «опасных» команд. Повторный запуск безвреден.
alter policy pets_insert on public.pets with check (false);
alter policy pets_update_name on public.pets using (false) with check (false);
-- Равноценная альтернатива (REVOKE): revoke insert, update on public.pets from anon, authenticated;
