-- 0041: в комнате нового игрока слева на полу — зайчик вместо игрушки-мишки
-- (решение заказчика 07.12, сетка размеров игровой, вариант А) — 07.12.
--
-- Применена 07.12 через execute_sql (apply_migration ждёт ручного
-- подтверждения заказчика). Файл — чтобы новая база из миграций получила
-- то же, что на сервере.
--
-- Почему: в наборе А мотив «мишка» повторялся пять раз (кресло-пуф,
-- картина, полка-домик, корзина и игрушка-мишка у ног — плюс сам мишка).
-- Заказчик 07.12 после макетов: вместо игрушки-мишки — зайчик (bunny,
-- «Зайчик», из тех же шести игрушек мест toy_left / toy_right).
--
-- 1. game_config.starting_items — тот же набор из 12 (КП 10.8), teddy →
--    bunny на том же месте в массиве.
-- 2. handle_new_user() — определение взято с сервера (pg_get_functiondef;
--    md5 тела cdd3f0354b5193b7c0776bf84e84a195 — то же, что в 0040, с
--    языком игрока из 0034), изменена одна строка расстановки:
--    ('bunny', 'nursery.toy_left') вместо ('teddy', 'nursery.toy_left').
--
-- Прежние игроки не меняются: ни инвентарь, ни расстановка. Игрушка-мишка
-- остаётся в магазине по прежней цене.
--
-- Совместимость со сборкой TestFlight: снимок отдаёт 'placed' из
-- room_layout, приложение ставит вещь на место, только если место её
-- берёт; зайчик (род «Мягкие игрушки», 0,35 м) место toy_left принимает и
-- в прежних сборках, слой toy_left/bunny в них тоже есть.

update public.game_config
set value = '["wall_rose", "floor_wood", "rug", "basket", "plant", "cubes", "out_yellow", "armchair_bean", "shelf_house", "bunny", "pic_bear", "pic_heart"]'::jsonb
where key = 'starting_items';

create or replace function public.handle_new_user()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_pet uuid;
  v_skin public.bear_skin;
  v_coins integer;
  v_born timestamptz := now();
  v_zodiac public.bear_zodiac;
  v_size record;
  v_trait public.bear_trait;
  -- Язык стартовой страницы из метаданных регистрации (U-01). Нет его
  -- (старая сборка, Apple) — 'ru', как раньше; приложение такой язык не
  -- слушает, пока игрок не выберет его сам (locale_chosen).
  v_locale text := case
    when new.raw_user_meta_data ->> 'locale' in ('ru', 'en', 'zh')
      then new.raw_user_meta_data ->> 'locale'
  end;
begin
  -- Сотрудник панели по приглашению — не игрок: ему не нужен ни кабинет,
  -- ни мишка. Роль выдаёт соседний триггер on_auth_user_staff.
  if new.email is not null and exists (
    select 1 from public.staff_invites where lower(email) = lower(new.email)
  ) then
    return new;
  end if;

  v_coins := coalesce((public.cfg('starting_coins'))::text::integer, 0);
  insert into public.players (id, coins, locale)
  values (new.id, 0, coalesce(v_locale, 'ru'));

  -- Мишка рождается в день регистрации, знак — по дате у человека.
  v_zodiac := public.zodiac_for(
    public.local_date(v_born, coalesce(new.raw_user_meta_data, '{}'::jsonb)));

  -- Пол, рост и вес определяет сервер (КП 2.2, 2.4).
  v_skin := case when random() < 0.5 then 'boy' else 'girl' end;
  select * into v_size from public.birth_size();
  -- Стартовый характер — самая сильная склонность знака (КП 7.2).
  v_trait := coalesce(public.starting_trait(v_zodiac), 'active');
  insert into public.pets
    (player_id, name, skin, birth_at, zodiac, birth_height_cm, birth_weight_g,
     trait)
  values
    (new.id, 'Мой малыш', v_skin, v_born, v_zodiac,
     v_size.height_cm, v_size.weight_g, v_trait)
  returning id into v_pet;

  insert into public.pet_stats (pet_id) values (v_pet);
  insert into public.pet_outfit (pet_id) values (v_pet);

  if v_coins > 0 then
    perform public.wallet_change(new.id, v_coins, 'welcome');
  end if;

  -- Двенадцать бесплатных предметов на старте (КП 10.8).
  insert into public.inventory (player_id, item_id, source, price_paid)
  select new.id, item, 'free', 0
  from jsonb_array_elements_text(
    coalesce(public.cfg('starting_items'), '[]'::jsonb)) as item;

  -- Комната обставлена сразу (решение заказчика 06.12, U-21, набор А): обои
  -- и пол — без места, остальное — на все 9 мест игровой (id мест — из
  -- roomSlots приложения). Ставится только то, что есть в стартовом наборе.
  -- 07.12 (заказчик, сетка размеров, вариант А): слева на полу — зайчик
  -- вместо игрушки-мишки (мотив «мишка» в комнате был пять раз).
  insert into public.room_layout (player_id, item_id, slot)
  select new.id, v.item, v.slot
  from (values
    ('wall_rose', null::text),
    ('floor_wood', null),
    ('armchair_bean', 'nursery.floor_left'),
    ('plant', 'nursery.floor_right'),
    ('basket', 'nursery.corner_right'),
    ('rug', 'nursery.rug'),
    ('bunny', 'nursery.toy_left'),
    ('cubes', 'nursery.toy_right'),
    ('shelf_house', 'nursery.wall_shelf'),
    ('pic_bear', 'nursery.wall_pic_left'),
    ('pic_heart', 'nursery.wall_pic_right')
  ) as v(item, slot)
  where exists (select 1 from public.inventory i
                where i.player_id = new.id and i.item_id = v.item);

  return new;
end;
$function$;
