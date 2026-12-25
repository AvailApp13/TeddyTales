-- patch_b_function_grants.sql — дополнение к patch_a_0032_explicit_grants.sql.
-- НУЖЕН ТОЛЬКО, если в новом проекте у новых функций отнят EXECUTE для PUBLIC
-- (жёсткий вариант «не открывать Data API по умолчанию»). Миграции явно выдают
-- EXECUTE почти всем функциям, которые зовут приложение, панель и Edge
-- Functions, — кроме store_catalog() (0030): её приложение зовёт напрямую
-- (lib/catalog/store_catalog.dart), когда витрина «Мишки» включена.
-- Остальные строки — для полноты, они повторяют явные GRANT из миграций и
-- ничего не меняют. Права НЕ расширяются: выдаётся ровно то, что эти роли
-- имеют в обычном проекте Supabase. Запускать после 0032 (и patch_a).

-- Приложение (lib/backend/supabase_store.dart, lib/catalog/store_catalog.dart)
grant execute on function public.store_catalog() to anon, authenticated;
grant execute on function public.open_account(integer) to authenticated;
grant execute on function public.pet_snapshot(uuid) to authenticated;
grant execute on function public.record_care(uuid, public.care_action) to authenticated;
grant execute on function public.buy_item(uuid, text) to authenticated;
grant execute on function public.feed_dish(uuid, text) to authenticated;
grant execute on function public.complete_recipe(uuid, text) to authenticated;
grant execute on function public.claim_daily_gift(uuid) to authenticated;
grant execute on function public.restore_gift_streak(uuid) to authenticated;
grant execute on function public.my_referral() to authenticated;
grant execute on function public.redeem_referral(text) to authenticated;
grant execute on function public.complete_level(uuid, text, smallint) to authenticated;
grant execute on function public.rename_pet(uuid, text, text) to authenticated;
grant execute on function public.register_push_token(text, text, text, text[]) to authenticated;
grant execute on function public.set_push_quiet(text, integer, boolean) to authenticated;
grant execute on function public.store_products() to authenticated;
grant execute on function public.delete_my_account() to authenticated;
grant execute on function public.zodiac_for(date) to anon, authenticated;

-- Панель (admin/index.html) и проверка доступа в send-push; is_staff нужна и
-- политикам RLS (они выполняются от роли authenticated).
grant execute on function public.admin_dashboard() to authenticated;
grant execute on function public.is_staff(public.staff_role) to authenticated;

-- Edge Functions (service_role)
grant execute on function public.apns_config() to service_role;
grant execute on function public.grant_store_purchase(uuid, public.purchase_platform, text, text, jsonb) to service_role;
grant execute on function public.refund_store_purchase(public.purchase_platform, text) to service_role;
