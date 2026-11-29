-- patch_a_0032_explicit_grants.sql — НУЖЕН ТОЛЬКО, если в новом проекте
-- выключено «автоматически открывать новые таблицы для Data API» (нет
-- ALTER DEFAULT PRIVILEGES ... TO anon, authenticated, service_role на схеме
-- public). Миграции 0001–0032 сами таблицам прав не выдают — они полагаются
-- на эти права по умолчанию и только отзывают лишнее. Без них приложение,
-- панель и Edge Functions получают «permission denied for table ...».
--
-- Запускать после 0032. При включённых правах по умолчанию ничего не
-- меняет (GRANT идемпотентен). Пишущие права — только там, где есть
-- политика RLS и запись делает приложение или панель.

-- Приложение: чтение своего (RLS режет до своих строк) и настроек.
grant select on
  public.game_config, public.phrases, public.notification_texts, public.edu_tasks,
  public.zodiac_signs, public.players, public.pets, public.pet_stats,
  public.pet_outfit, public.inventory, public.room_layout, public.edu_progress,
  public.care_events, public.coin_ledger, public.notification_prefs,
  public.purchases, public.auth_links
  to authenticated;
grant select on public.zodiac_signs to anon;

-- Приложение пишет напрямую только расстановку (SupabaseStore: upsert/delete
-- room_layout) и настройки уведомлений; кабинет — только три поля (как в 0010).
grant insert, update, delete on public.room_layout to authenticated;
grant insert, update, delete on public.notification_prefs to authenticated;
grant update (locale, player_age, quiet_hours) on public.players to authenticated;

-- Панель (authenticated + is_staff, всё режут политики RLS из 0006/0007/0028/0032).
grant select on public.staff, public.config_history, public.push_log to authenticated;
grant select, insert, update, delete on
  public.staff_invites, public.name_moderation, public.name_blocklist
  to authenticated;
grant insert, update, delete on public.game_config to authenticated;
grant update on public.phrases, public.notification_texts to authenticated;
grant update on public.edu_tasks to authenticated;

-- Edge Functions под service_role (send-push: push_tokens, push_log;
-- verify-purchase ходит через grant_store_purchase).
grant all on all tables in schema public to service_role;
grant usage, select on all sequences in schema public to service_role;
