#!/bin/bash
# Доп. проверки B (после postcheck_b.sh): счётчики, покупки, модерация, рефералы,
# закрытие дыры pets (если применён patch_b_pets_lockdown.sql).
D=/var/tmp/pg_b; PORT=5502
q() { local user=$1; shift; timeout 120 su postgres -c "psql -X -h $D -p $PORT -U $user -d postgres -P pager=off -v ON_ERROR_STOP=0" 2>&1; }
api() { local role=$1 sub=$2 claims; if [ "$sub" = "-" ]; then claims="{\"role\":\"$role\"}"; else claims="{\"sub\":\"$sub\",\"role\":\"$role\"}"; fi
  { echo "\\set QUIET 1"; echo "set search_path = public, extensions; set role $role; select set_config('request.jwt.claims', '$claims', false);"; echo "\\set QUIET 0"; cat; } | q authenticator; }
q postgres <<'SQL'
select (select count(*) from pg_tables where schemaname='public') tables,
 (select count(*) from pg_proc where pronamespace='public'::regnamespace) funcs,
 (select count(*) from pg_trigger t join pg_class c on c.oid=t.tgrelid where not t.tgisinternal and c.relnamespace in ('public'::regnamespace,'auth'::regnamespace)) triggers,
 (select count(*) from pg_policies where schemaname='public') policies,
 (select count(*) from pg_type where typnamespace='public'::regnamespace and typtype='e') enums,
 (select count(*) from pg_class where relnamespace='public'::regnamespace and relkind='r' and not relrowsecurity) tables_without_rls,
 (select count(*) from pg_class where relnamespace='public'::regnamespace and relforcerowsecurity) forced_rls;
select c.relname, t.tgname from pg_trigger t join pg_class c on c.oid=t.tgrelid where not t.tgisinternal order by 1,2;
select column_name from information_schema.columns where table_name='notification_texts' order by ordinal_position;
select p.name, p.name_status from pets p where p.player_id='11111111-1111-1111-1111-111111111111';
select player_id, reason, amount from coin_ledger where reason like 'referral%' order by 1;
update game_config set value = jsonb_build_object('products', '{"coins_500": {"coins": 500}, "bed_gold": {"item": "bed_gold"}}'::jsonb) where key = 'store_products';
SQL
api service_role - <<'SQL'
select grant_store_purchase(p_player := '11111111-1111-1111-1111-111111111111', p_platform := 'apple', p_product := 'coins_500', p_transaction := 'tx-1', p_receipt := '{}'::jsonb) as grant1;
select grant_store_purchase(p_player := '11111111-1111-1111-1111-111111111111', p_platform := 'apple', p_product := 'coins_500', p_transaction := 'tx-1', p_receipt := '{}'::jsonb) as grant_repeat;
select grant_store_purchase(p_player := '11111111-1111-1111-1111-111111111111', p_platform := 'google', p_product := 'bed_gold', p_transaction := 'tx-2', p_receipt := '{}'::jsonb) as grant_item;
select refund_store_purchase(p_platform := 'google', p_transaction := 'tx-2');
SQL
api authenticated 11111111-1111-1111-1111-111111111111 <<'SQL'
select (store_products()) as store_products_app;
select platform, product_id, status from purchases order by 1;
-- дыра pets: после patch_b_pets_lockdown обе записи должны дать 0 строк / отказ RLS
update pets set stage = 'newborn', growth_hours = 100000 where player_id = auth.uid();
insert into pets (player_id, name, skin) values (auth.uid(), 'Второй', 'boy');
-- рабочие пути должны остаться
select (rename_pet(p_pet_id := (select id from pets limit 1), p_name := 'Мишутка', p_locale := 'ru')) -> 'pet' ->> 'name' as rename_ok;
select (open_account(p_tz_offset_min := 180)) -> 'pet' ->> 'stage' as open_ok;
SQL
