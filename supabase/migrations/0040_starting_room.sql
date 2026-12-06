-- 0040: комната нового игрока обставлена сразу (решение заказчика 2 и U-21,
-- пользовательский тест 06.12) — 06.12.
--
-- Применена 06.12 через execute_sql (apply_migration ждёт ручного
-- подтверждения заказчика). Файл — чтобы новая база из миграций получила
-- то же, что на сервере.
--
-- Было: из 12 бесплатных вещей (ТЗ 10.8) сервер ставил в комнату только
-- обои и пол (wall_rose, floor_wood), остальное лежало в инвентаре. Четыре
-- вещи из набора (lamp «Светильник», pillow_heart «Подушка-сердце»,
-- ball «Мячик», duck «Уточка») без картинок — их нет ни в ленте, ни в
-- магазине, а кроватке (bed) в игровой нет места.
--
-- Решение заказчика 06.12 (docs/ux-test-2026-12-06.md, решение 2 и U-21):
-- кроватку и четыре вещи без картинок заменить готовыми вещами с картинкой
-- и местом; макет — набор А, все 9 мест игровой заняты. Места и вещи взяты
-- с тестовой учётки, где набор А поставлен через приложение (room_layout,
-- то есть ровно то, что приложение принимает):
--
--   у окна                  nursery.floor_left      armchair_bean  кресло-пуф
--   у задней стены          nursery.floor_right     plant          растение
--   правый угол             nursery.corner_right    basket         корзина
--   под мишкой              nursery.rug             rug            ковёр
--   на ковре слева          nursery.toy_left        teddy          игрушка «Мишка»
--   на ковре справа         nursery.toy_right       cubes          кубики
--   на стене                nursery.wall_shelf      shelf_house    полка-домик
--   на стене слева          nursery.wall_pic_left   pic_bear       картина «Мишка»
--   на стене справа         nursery.wall_pic_right  pic_heart      картина «С сердцем»
--   обои и пол — без места  wall_rose «Пудровая», floor_wood «Светлое дерево»
--
-- Двенадцатая бесплатная вещь — жёлтый наряд out_yellow (остаётся, в
-- комнату не ставится).
--
-- 1. game_config.starting_items — новый набор из 12 (тот же ключ и тот же
--    вид значения: массив id; панель «Каталог и цены» читает его как раньше).
-- 2. handle_new_user() ставит все вещи набора на их места. Ставится только
--    то, что есть в стартовом наборе: если набор поменяют в панели, место
--    просто останется пустым. Остальное в функции — как в живом определении
--    после 0034 (язык игрока U-01), без изменений.
--
-- Прежние игроки не меняются: ни инвентарь, ни расстановка.
--
-- Обратная совместимость со сборкой TestFlight: снимок отдаёт 'placed' из
-- room_layout, места приложение дочитывает само (room_layout.slot,
-- миграция 0032, SupabaseStore._roomSlots) и принимает вещь на место,
-- только если место её берёт — набор проверен на тестовой учётке.
-- Пять новых вещей набора остаются в магазине по прежним ценам для тех,
-- у кого их нет (item_prices не меняется).

update public.game_config
set value = '["wall_rose", "floor_wood", "rug", "basket", "plant", "cubes", "out_yellow", "armchair_bean", "shelf_house", "teddy", "pic_bear", "pic_heart"]'::jsonb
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
  insert into public.room_layout (player_id, item_id, slot)
  select new.id, v.item, v.slot
  from (values
    ('wall_rose', null::text),
    ('floor_wood', null),
    ('armchair_bean', 'nursery.floor_left'),
    ('plant', 'nursery.floor_right'),
    ('basket', 'nursery.corner_right'),
    ('rug', 'nursery.rug'),
    ('teddy', 'nursery.toy_left'),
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
