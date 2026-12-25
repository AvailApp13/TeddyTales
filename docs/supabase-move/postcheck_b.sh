#!/bin/bash
# Проверка B после миграций: роли подключаются так же, как в облаке:
#  - GoTrue: логин supabase_auth_admin (search_path = auth из настроек роли);
#  - PostgREST: логин authenticator -> SET ROLE anon/authenticated/service_role
#    + request.jwt.claims + search_path = public, extensions;
#  - cron / SQL-редактор: postgres.
set -u
NP=$(cd "$(dirname "$0")" && pwd)
D=/var/tmp/pg_b; PORT=5502
cp $NP/http_stub_data_a.sql $D/sql/; chmod a+r $D/sql/*
q() { local user=$1; shift; timeout 120 su postgres -c "psql -X -h $D -p $PORT -U $user -d postgres -P pager=off -v ON_ERROR_STOP=0" 2>&1; }
api() { # api <role> <sub|-> ; SQL на stdin
  local role=$1 sub=$2 claims
  if [ "$sub" = "-" ]; then claims="{\"role\":\"$role\"}"; else claims="{\"sub\":\"$sub\",\"role\":\"$role\"}"; fi
  { echo "\\set QUIET 1"; echo "set search_path = public, extensions; set role $role; select set_config('request.jwt.claims', '$claims', false);"; echo "\\set QUIET 0"; cat; } | q authenticator
}
U1=11111111-1111-1111-1111-111111111111; U2=22222222-2222-2222-2222-222222222222
U3=33333333-3333-3333-3333-333333333333; U5=55555555-5555-5555-5555-555555555555

echo '### 0. stub data'; q supabase_admin < $D/sql/http_stub_data_a.sql | tail -1

echo '### 1. GoTrue: регистрация (логин supabase_auth_admin, search_path = auth)'
q supabase_auth_admin <<SQL
show search_path;
-- аноним (signInAnonymously, data: tz_offset_min)
insert into users (instance_id, id, aud, role, email, is_anonymous, created_at, updated_at, raw_user_meta_data, raw_app_meta_data)
values ('00000000-0000-0000-0000-000000000000', '$U1', 'authenticated', 'authenticated', null, true, now(), now(), '{"tz_offset_min": 180}', '{"provider":"anonymous","providers":["anonymous"]}');
-- почта (signUp, подтверждение включено: email_confirmed_at = null)
insert into users (instance_id, id, aud, role, email, is_anonymous, created_at, updated_at, raw_user_meta_data, raw_app_meta_data)
values ('00000000-0000-0000-0000-000000000000', '$U2', 'authenticated', 'authenticated', 'friend@example.com', false, now(), now(), '{"tz_offset_min": 0}', '{"provider":"email","providers":["email"]}');
insert into identities (provider_id, user_id, identity_data, provider, created_at, updated_at)
values ('$U2', '$U2', '{"sub":"$U2","email":"friend@example.com"}', 'email', now(), now());
-- Apple (signInWithIdToken): метаданных tz нет
insert into users (instance_id, id, aud, role, email, email_confirmed_at, is_anonymous, created_at, updated_at, raw_user_meta_data, raw_app_meta_data)
values ('00000000-0000-0000-0000-000000000000', '$U5', 'authenticated', 'authenticated', 'x@privaterelay.appleid.com', now(), false, now(), now(), '{"iss":"https://appleid.apple.com","sub":"001","email":"x@privaterelay.appleid.com"}', '{"provider":"apple","providers":["apple"]}');
insert into identities (provider_id, user_id, identity_data, provider, created_at, updated_at)
values ('001', '$U5', '{"sub":"001"}', 'apple', now(), now());
-- подтверждение почты (verifyOTP) и превращение гостя в почту (updateUser) — UPDATE
update users set email_confirmed_at = now() where id = '$U2';
update users set email = 'guest@example.com', is_anonymous = false where id = '$U1';
update users set is_anonymous = true, email = null where id = '$U1';
SQL

echo '### 2. Что создалось (postgres)'
q postgres <<SQL
select pl.id, pl.coins, pl.tz_offset_min, p.name, p.zodiac, p.stage, p.trait, p.birth_height_cm is not null as h, p.birth_weight_g is not null as w,
  (select count(*) from pet_stats s where s.pet_id = p.id) stats, (select count(*) from pet_outfit o where o.pet_id = p.id) outfit,
  (select count(*) from inventory i where i.player_id = pl.id) inv,
  (select string_agg(item_id, ',' order by item_id) from room_layout r where r.player_id = pl.id) placed,
  (select string_agg(reason||'='||amount, ',') from coin_ledger l where l.player_id = pl.id) ledger
from players pl join pets p on p.player_id = pl.id order by pl.id;
select count(*) as game_config_keys from game_config;
select k as missing_key from unnest(array['decay','item_prices','dishes','recipes','test_wallet_floor','food_rules','store_catalog','zodiac_inclinations',
  'care_gain','care_rewards','edu','stage_durations','starting_items','starting_coins','growth_speed','needs_by_stage','night','rhythm','away',
  'hygiene_events','daily_gift','daily_tasks_target','daily_tasks_reward','daily_tasks_meta','stage_rewards','care_cap','referral','store_products']) k
 where not exists (select 1 from game_config g where g.key = k);
select key, value from game_config where key in ('test_wallet_floor','food_rules') order by 1;
select (select count(*) from phrases) phrases, (select count(*) from notification_texts) notif, (select count(*) from edu_tasks) edu,
       (select count(*) from name_blocklist) stopwords, (select count(*) from zodiac_signs) zodiac;
select jobname, active, username from cron.job;
SQL

echo '### 3. Игрок 1 через PostgREST (authenticator -> authenticated), вызовы ровно как в supabase_store.dart'
api authenticated $U1 <<'SQL'
select current_user, session_user, auth.uid();
select (open_account(p_tz_offset_min := 180)) ?& array['server_time','account','pet','zodiac','growth','daily','stats','inventory','placed','edu'] as open_account_keys,
       (open_account(p_tz_offset_min := 180)) -> 'account' ->> 'coins' as coins;
select id as pet from pets \gset
select (pet_snapshot(:'pet')) -> 'pet' ->> 'id' = :'pet' as pet_snapshot_ok;
select (record_care(p_pet_id := :'pet', p_action := 'pet')) -> 'stats' ->> 'love' as love;
select (buy_item(p_pet_id := :'pet', p_item_id := 'wall_forest')) -> 'account' ->> 'coins' as coins_after_buy;
select (feed_dish(p_pet_id := :'pet', p_dish_id := 'fish')) -> 'stats' ->> 'food' as food;
select (complete_recipe(p_pet_id := :'pet', p_recipe_id := 'cookie')) -> 'account' ->> 'coins' as coins_after_recipe;
select (claim_daily_gift(p_pet_id := :'pet')) -> 'daily' -> 'gift' ->> 'last' as gift;
select restore_gift_streak(p_pet_id := :'pet');  -- ожидаемый отказ (нечего восстанавливать)
select (my_referral()) ->> 'code' is not null as my_referral_ok;
select (complete_level(p_pet_id := :'pet', p_category := 'colors', p_level := 1::smallint)) -> 'edu' as edu;
select (rename_pet(p_pet_id := :'pet', p_name := 'Тедди', p_locale := 'ru')) -> 'pet' ->> 'name' as renamed;
select register_push_token(p_token := 'tok_aaaaaaaaaaaaaaaaaaaa', p_platform := 'ios', p_locale := 'ru', p_kinds := '{event,shop}');
select set_push_quiet(p_token := 'tok_aaaaaaaaaaaaaaaaaaaa', p_utc_offset := 180, p_quiet := true);
select store_products() as store_products;
select jsonb_array_length(store_catalog() -> 'products') as store_catalog_products;
-- таблицы, как в приложении
select count(*) as game_config_rows from game_config;
select count(*) phrases from phrases; select count(*) notification_texts from notification_texts; select count(*) edu_tasks from edu_tasks;
-- PostgREST upsert room_layout: ON CONFLICT по PK, SET всех колонок из тела
insert into room_layout (item_id, player_id, slot) values ('wall_forest', auth.uid(), null)
  on conflict (player_id, item_id) do update set item_id = excluded.item_id, player_id = excluded.player_id, slot = excluded.slot;
select item_id from inventory order by 1 limit 3;
select i.item_id as some_item from inventory i where i.item_id not like 'wall%' and i.item_id not like 'floor%' limit 1 \gset
insert into room_layout (item_id, player_id, slot) values (:'some_item', auth.uid(), 'nursery.floor_left')
  on conflict (player_id, item_id) do update set item_id = excluded.item_id, player_id = excluded.player_id, slot = excluded.slot;
insert into room_layout (item_id, player_id, slot) values (:'some_item', auth.uid(), 'nursery.floor_right')
  on conflict (player_id, item_id) do update set item_id = excluded.item_id, player_id = excluded.player_id, slot = excluded.slot;
select item_id, slot from room_layout where player_id = auth.uid() and slot is not null;
delete from room_layout where player_id = auth.uid() and item_id = :'some_item';
insert into room_layout (item_id, player_id) values ('dollhouse_not_owned', auth.uid());  -- ожидаемый отказ RLS
update players set locale = 'en', quiet_hours = false where id = auth.uid();
update players set coins = 999999 where id = auth.uid();  -- ожидаемый отказ
select wallet_change(auth.uid(), 1000, 'hack');            -- ожидаемый отказ
delete from players where id = auth.uid();                 -- 0 строк (нет политики)
SQL

echo '### 4. Дыра pets (прямая запись в обход функций)'
api authenticated $U1 <<'SQL'
select coins as coins_before from players \gset
update pets set name = 'Badword', name_status = 'approved', trait = 'brave', stage = 'adult' where player_id = auth.uid() returning name, name_status, stage, trait;
update pets set stage = 'newborn', growth_hours = 100000, growth_at = now() - interval '1000 hours' where player_id = auth.uid() returning stage, growth_hours;
select (open_account(p_tz_offset_min := 180)) -> 'pet' ->> 'stage' as stage_after_hack;
select coins as coins_after, coins - :coins_before as delta from players;
select reason, amount from coin_ledger order by id desc limit 6;
insert into pets (player_id, name) values (auth.uid(), 'Второй') returning id;
select count(*) as my_pets from pets;
SQL

echo '### 5. Игрок 2: код друга, удаление'
CODE=$(echo "select ref_code from players where id = '$U1'" | su postgres -c "psql -X -A -t -h $D -p $PORT -U postgres -d postgres")
api authenticated $U2 <<SQL
select (open_account(p_tz_offset_min := 0)) -> 'account' ->> 'providers' as providers;
select (redeem_referral(p_code := '$CODE')) -> 'account' ->> 'coins' as coins_after_redeem;
select redeem_referral(p_code := '$CODE');  -- ожидаемый отказ
select delete_my_account();
SQL
echo "select (select count(*) from auth.users where id = '$U2') auth_left, (select count(*) from players where id = '$U2') player_left, (select count(*) from auth.identities where user_id = '$U2') ident_left" | q postgres

echo '### 5b. Apple-пользователь'
api authenticated $U5 <<'SQL'
select (open_account(p_tz_offset_min := 60)) -> 'account' ->> 'providers' as providers, (open_account(p_tz_offset_min := 60)) -> 'pet' ->> 'zodiac' as zodiac;
SQL

echo '### 6. Аноним (до входа)'
api anon - <<'SQL'
select count(*) zodiac_anon from zodiac_signs;
select count(*) game_config_anon from game_config;
select jsonb_typeof(store_catalog()) as store_catalog_anon;
select open_account(p_tz_offset_min := 0);  -- ожидаемый отказ
SQL

echo '### 7. Панель'
echo "insert into staff_invites (email, role) values ('admin@example.com','admin'), ('orders@example.com','orders')" | q postgres
q supabase_auth_admin <<SQL
insert into users (instance_id, id, aud, role, email, email_confirmed_at, created_at, updated_at, raw_user_meta_data)
values ('00000000-0000-0000-0000-000000000000', '$U3', 'authenticated', 'authenticated', 'Admin@Example.com', now(), now(), now(), '{}'),
       ('00000000-0000-0000-0000-000000000000', '44444444-4444-4444-4444-444444444444', 'authenticated', 'authenticated', 'orders@example.com', now(), now(), now(), '{}');
SQL
echo "select s.user_id, s.role, exists (select 1 from players p where p.id = s.user_id) has_player from staff s order by 1" | q postgres
api authenticated $U3 <<'SQL'
select role from staff;
select (admin_dashboard()) is not null as dashboard_ok, is_staff(p_role := 'admin') as is_admin;
select count(*) cfg from game_config;
update game_config set value = '{"refuse_at": 95}' where key = 'food_rules';
select key, new_value, changed_by is not null as by from config_history order by id desc limit 1;
update game_config set value = '{"refuse_at": 0}' where key = 'food_rules';
select count(*) from push_log;
update edu_tasks set ru = 'Найди красный!', updated_at = now() where category = 'colors' and level = 1 and idx = 1;
update phrases set ru = ru, updated_at = now() where id = (select min(id) from phrases);
update notification_texts set ru = ru, updated_at = now() where kind = (select min(kind) from notification_texts);
select id, name, status from name_moderation order by id desc limit 5;
update name_moderation set status = 'approved', reviewed_at = now() where status = 'pending';
insert into name_blocklist (pattern, locale) values ('плохо', 'ru') returning id;
delete from name_blocklist where pattern = 'плохо';
insert into staff_invites (email, role) values ('new@example.com', 'orders') on conflict (email) do update set email = excluded.email, role = excluded.role;
select email, role from staff_invites order by 1;
delete from staff_invites where email = 'orders@example.com';
select count(*) from config_history;
SQL
echo "select user_id, role from staff order by 1" | q postgres

echo '### 8. Edge Functions (service_role через PostgREST); секрет кладёт postgres (SQL-редактор)'
echo "select vault.create_secret('dummy-p8', 'apns_key_p8', '') is not null as secret_created" | q postgres
api authenticated $U3 <<'SQL'
select is_staff(p_role := 'admin') as send_push_gate;
SQL
api service_role - <<'SQL'
select count(*) as tokens from push_tokens where kinds @> '{event}';
select token, quiet, utc_offset_min from push_tokens;
select apns_config() ? 'apns_key_p8' as apns_config_ok;
delete from push_tokens where token in ('nope');
insert into push_log (kind, title_ru, sent, failed, note, created_by) values ('event', 'Проверка', 1, 0, null, '33333333-3333-3333-3333-333333333333');
select grant_store_purchase(p_player := '11111111-1111-1111-1111-111111111111', p_platform := 'apple', p_product := 'coins_500', p_transaction := 'tx-1', p_receipt := '{}'::jsonb);
SQL

echo '### 9. Витрина'
printf '%s\n' "select refresh_store_catalog() as synced;" "select jsonb_array_length(store_catalog()->'products') visible;" | q postgres
api authenticated $U1 <<'SQL'
select refresh_store_catalog();  -- ожидаемый отказ
SQL
