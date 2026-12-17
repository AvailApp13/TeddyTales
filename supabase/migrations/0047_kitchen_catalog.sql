-- 0047 — кухня в админке (заказчик 17.12, макет docs/admin/mock-4-kitchen.jpg).
--
-- Кухня целиком на сервере: game_config.kitchen — блюда, рецепты (шаги по
-- порядку и обманки), продукты, названия на трёх языках, картинки, любимое
-- у характеров. Первая версия — точь-в-точь встроенная в игру
-- (tool/kitchen_seed.py → supabase/seed/kitchen.json). Игра со сборки 17.12
-- берёт кухню отсюда, без сети — последнюю сохранённую или встроенную.
--
-- Картинки: 'asset:<путь под assets/rooms/kitchen/>' — встроенная, или
-- публичный адрес хранилища 'kitchen' (загрузка — только администратору).
--
-- Сохраняет кухню только admin_kitchen_save: проверяет и заодно
-- переносит цены и сытость в game_config.dishes / recipes, по которым
-- сервер списывает и начисляет (feed_dish, complete_recipe). Старые id
-- (pie, yogurt) там остаются для прежних сборок.
--
-- Без DROP, REVOKE, DELETE.

insert into public.game_config (key, value)
values ('kitchen', '{"version": 1, "dishes": [{"id": "porridge", "emoji": "🥣", "name": {"ru": "Каша", "en": "Porridge", "zh": "麦片粥"}, "price": 5, "food": 20.0, "image": "asset:dishes/porridge.webp", "likes": ["affectionate", "calm"], "hidden": false, "desc": {"ru": "с ягодами и мёдом", "en": "with berries and honey", "zh": "配莓果和蜂蜜"}}, {"id": "soup", "emoji": "🍲", "name": {"ru": "Суп", "en": "Soup", "zh": "汤"}, "price": 8, "food": 28.0, "image": "asset:dishes/soup.webp", "likes": ["calm", "reserved"], "hidden": false, "desc": {"ru": "с морковкой и горошком", "en": "with carrots and peas", "zh": "配胡萝卜和豌豆"}}, {"id": "sandwich", "emoji": "🥪", "name": {"ru": "Сэндвич", "en": "Sandwich", "zh": "三明治"}, "price": 7, "food": 25.0, "image": "asset:dishes/sandwich.webp", "likes": ["independent"], "hidden": false, "desc": {"ru": "с сыром и ветчиной", "en": "with cheese and ham", "zh": "配奶酪和火腿"}}, {"id": "fruit", "emoji": "🍓", "name": {"ru": "Фрукты", "en": "Fruit", "zh": "水果"}, "price": 6, "food": 18.0, "image": "asset:dishes/fruit.webp", "likes": ["affectionate", "reserved"], "hidden": false, "desc": {"ru": "клубника, банан, виноград", "en": "strawberry, banana, grapes", "zh": "草莓、香蕉、葡萄"}}, {"id": "fish", "emoji": "🐟", "name": {"ru": "Рыба", "en": "Fish", "zh": "鱼"}, "price": 11, "food": 32.0, "image": "asset:dishes/fish.webp", "likes": ["curious", "calm"], "hidden": false, "desc": {"ru": "запечённая с лимоном и овощами", "en": "baked with lemon and vegetables", "zh": "柠檬蔬菜烤鱼"}}, {"id": "cookie", "emoji": "🍪", "name": {"ru": "Печенье", "en": "Cookies", "zh": "饼干"}, "price": 5, "food": 12.0, "image": "asset:dishes/cookie.webp", "likes": ["affectionate", "reserved"], "hidden": false, "desc": {"ru": "шоколадное и мишки", "en": "chocolate chip and teddy bears", "zh": "巧克力曲奇和小熊饼干"}}, {"id": "salad", "emoji": "🥗", "name": {"ru": "Салат", "en": "Salad", "zh": "沙拉"}, "price": 9, "food": 22.0, "image": "asset:dishes/salad.webp", "likes": ["curious"], "hidden": false, "desc": {"ru": "огурец, помидоры, кукуруза", "en": "cucumber, tomato, corn", "zh": "黄瓜、番茄、玉米"}}, {"id": "pasta", "emoji": "🍝", "name": {"ru": "Паста", "en": "Pasta", "zh": "意面"}, "price": 12, "food": 35.0, "image": "asset:dishes/pasta.webp", "likes": ["active", "independent"], "hidden": false, "desc": {"ru": "с томатным соусом", "en": "with tomato sauce", "zh": "配番茄酱"}}, {"id": "omelette", "emoji": "🍳", "name": {"ru": "Омлет", "en": "Omelette", "zh": "煎蛋卷"}, "price": 10, "food": 30.0, "image": "asset:dishes/omelette.webp", "likes": ["active", "curious"], "hidden": false, "desc": {"ru": "с зелёным луком", "en": "with green onion", "zh": "配小葱"}}, {"id": "chicken", "emoji": "🍗", "name": {"ru": "Курица", "en": "Chicken", "zh": "鸡肉"}, "price": 15, "food": 40.0, "image": "asset:dishes/chicken.webp", "likes": ["active", "independent"], "hidden": false, "desc": {"ru": "с картофелем и брокколи", "en": "with potatoes and broccoli", "zh": "配土豆和西兰花"}}], "recipes": [{"id": "cookie", "emoji": "🍪", "name": {"ru": "Печенье", "en": "Cookies", "zh": "饼干"}, "difficulty": 1, "reward": 8, "food": 14.0, "image": "asset:dishes/cookie.webp", "steps": ["butter", "sugar", "egg", "flour", "chocolate"], "decoys": ["bread", "cheese", "yogurt"], "hidden": false}, {"id": "sandwich", "emoji": "🥪", "name": {"ru": "Сэндвич", "en": "Sandwich", "zh": "三明治"}, "difficulty": 1, "reward": 9, "food": 26.0, "image": "asset:dishes/sandwich.webp", "steps": ["bread", "cheese", "ham", "lettuce", "tomato"], "decoys": ["flour", "sugar", "mushrooms"], "hidden": false}, {"id": "fruit_salad", "emoji": "🥗", "name": {"ru": "Фруктовый салат", "en": "Fruit salad", "zh": "水果沙拉"}, "difficulty": 2, "reward": 14, "food": 24.0, "image": "asset:dishes/fruit.webp", "steps": ["apple", "banana", "strawberry", "grapes", "blueberries"], "decoys": ["cheese", "bread", "potato"], "hidden": false}, {"id": "meat", "emoji": "🍗", "name": {"ru": "Курица с овощами", "en": "Chicken with vegetables", "zh": "鸡肉配蔬菜"}, "difficulty": 3, "reward": 20, "food": 38.0, "image": "asset:dishes/chicken.webp", "steps": ["chicken", "broccoli", "potato", "sauce"], "decoys": ["flour", "sugar", "banana"], "hidden": false}, {"id": "veggie", "emoji": "🍝", "name": {"ru": "Паста с грибами", "en": "Pasta with mushrooms", "zh": "蘑菇意面"}, "difficulty": 3, "reward": 18, "food": 32.0, "image": "asset:recipes/pasta_mushrooms.webp", "steps": ["pasta", "mushrooms", "sour_cream", "spoon"], "decoys": ["bread", "apple", "sugar"], "hidden": false}], "ingredients": [{"id": "banana", "emoji": "🍌", "name": {"ru": "Банан", "en": "Banana", "zh": "香蕉"}, "image": "asset:ingredients/banana.webp"}, {"id": "broccoli", "emoji": "🥦", "name": {"ru": "Брокколи", "en": "Broccoli", "zh": "西兰花"}, "image": "asset:ingredients/broccoli.webp"}, {"id": "ham", "emoji": "🥓", "name": {"ru": "Ветчина", "en": "Ham", "zh": "火腿"}, "image": "asset:ingredients/ham.webp"}, {"id": "grapes", "emoji": "🍇", "name": {"ru": "Виноград", "en": "Grapes", "zh": "葡萄"}, "image": "asset:ingredients/grapes.webp"}, {"id": "blueberries", "emoji": "🫐", "name": {"ru": "Голубика", "en": "Blueberries", "zh": "蓝莓"}, "image": "asset:ingredients/blueberries.webp"}, {"id": "mushrooms", "emoji": "🍄", "name": {"ru": "Грибы", "en": "Mushrooms", "zh": "蘑菇"}, "image": "asset:ingredients/mushrooms.webp"}, {"id": "yogurt", "emoji": "🥛", "name": {"ru": "Йогурт", "en": "Yogurt", "zh": "酸奶"}, "image": "asset:ingredients/yogurt.webp"}, {"id": "potato", "emoji": "🥔", "name": {"ru": "Картофель", "en": "Potato", "zh": "土豆"}, "image": "asset:ingredients/potato.webp"}, {"id": "strawberry", "emoji": "🍓", "name": {"ru": "Клубника", "en": "Strawberry", "zh": "草莓"}, "image": "asset:ingredients/strawberry.webp"}, {"id": "chicken", "emoji": "🍗", "name": {"ru": "Курица", "en": "Chicken", "zh": "鸡肉"}, "image": "asset:ingredients/chicken.webp"}, {"id": "butter", "emoji": "🧈", "name": {"ru": "Масло", "en": "Butter", "zh": "黄油"}, "image": "asset:ingredients/butter.webp"}, {"id": "flour", "emoji": "🌾", "name": {"ru": "Мука", "en": "Flour", "zh": "面粉"}, "image": "asset:ingredients/flour.webp"}, {"id": "pasta", "emoji": "🍝", "name": {"ru": "Паста", "en": "Pasta", "zh": "意面"}, "image": "asset:ingredients/pasta.webp"}, {"id": "spoon", "emoji": "🥄", "name": {"ru": "Перемешать", "en": "Stir", "zh": "搅拌"}, "image": "asset:ingredients/spoon.webp"}, {"id": "tomato", "emoji": "🍅", "name": {"ru": "Помидор", "en": "Tomato", "zh": "番茄"}, "image": "asset:ingredients/tomato.webp"}, {"id": "lettuce", "emoji": "🥬", "name": {"ru": "Салатный лист", "en": "Lettuce", "zh": "生菜"}, "image": "asset:ingredients/lettuce.webp"}, {"id": "sugar", "emoji": "🍯", "name": {"ru": "Сахар", "en": "Sugar", "zh": "糖"}, "image": "asset:ingredients/sugar.webp"}, {"id": "sour_cream", "emoji": "🥣", "name": {"ru": "Сметана", "en": "Sour cream", "zh": "酸奶油"}, "image": "asset:ingredients/sour_cream.webp"}, {"id": "sauce", "emoji": "🥫", "name": {"ru": "Соус", "en": "Sauce", "zh": "酱汁"}, "image": "asset:ingredients/sauce.webp"}, {"id": "cheese", "emoji": "🧀", "name": {"ru": "Сыр", "en": "Cheese", "zh": "奶酪"}, "image": "asset:ingredients/cheese.webp"}, {"id": "bread", "emoji": "🍞", "name": {"ru": "Хлеб", "en": "Bread", "zh": "面包"}, "image": "asset:ingredients/bread.webp"}, {"id": "chocolate", "emoji": "🍫", "name": {"ru": "Шоколад", "en": "Chocolate", "zh": "巧克力"}, "image": "asset:ingredients/chocolate.webp"}, {"id": "apple", "emoji": "🍎", "name": {"ru": "Яблоко", "en": "Apple", "zh": "苹果"}, "image": "asset:ingredients/apple.webp"}, {"id": "egg", "emoji": "🥚", "name": {"ru": "Яйцо", "en": "Egg", "zh": "鸡蛋"}, "image": "asset:ingredients/egg.webp"}]}'::jsonb)
on conflict (key) do nothing;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('kitchen', 'kitchen', true, 2097152, array['image/webp', 'image/png', 'image/jpeg'])
on conflict (id) do nothing;

do $$ begin
  if not exists (select 1 from pg_policy where polname = 'kitchen_staff_insert') then
    create policy kitchen_staff_insert on storage.objects for insert to authenticated
      with check (bucket_id = 'kitchen' and public.is_staff('admin'));
  end if;
  if not exists (select 1 from pg_policy where polname = 'kitchen_staff_update') then
    create policy kitchen_staff_update on storage.objects for update to authenticated
      using (bucket_id = 'kitchen' and public.is_staff('admin'));
  end if;
  if not exists (select 1 from pg_policy where polname = 'kitchen_staff_delete') then
    create policy kitchen_staff_delete on storage.objects for delete to authenticated
      using (bucket_id = 'kitchen' and public.is_staff('admin'));
  end if;
end $$;

create or replace function public.kitchen_check_name(p_where text, p_name jsonb)
returns void
language plpgsql
immutable
as $$
declare
  l text;
begin
  foreach l in array array['ru', 'en', 'zh'] loop
    if coalesce(trim(p_name->>l), '') = '' then
      raise exception '%: нет названия (%)', p_where, upper(l) using errcode = 'TT422';
    end if;
    if char_length(p_name->>l) > 40 then
      raise exception '%: название длиннее 40 знаков (%)', p_where, upper(l) using errcode = 'TT422';
    end if;
  end loop;
end;
$$;

create or replace function public.admin_kitchen_save(p_kitchen jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  it jsonb;
  ids text[];
  ingr text[] := '{}';
  v_id text;
  v_where text;
  v_steps text[];
  v_decoys text[];
  v_dishes jsonb;
  v_recipes jsonb;
  v_price integer;
  traits constant text[] := array['active','curious','affectionate','calm','independent','reserved'];
begin
  perform public.admin_guard();
  if p_kitchen is null or jsonb_typeof(p_kitchen->'dishes') <> 'array'
     or jsonb_typeof(p_kitchen->'recipes') <> 'array'
     or jsonb_typeof(p_kitchen->'ingredients') <> 'array' then
    raise exception 'Кухня: нужны списки блюд, рецептов и продуктов' using errcode = 'TT422';
  end if;

  -- Продукты
  ids := '{}';
  for it in select * from jsonb_array_elements(p_kitchen->'ingredients') loop
    v_id := it->>'id';
    v_where := 'Продукт «' || coalesce(it#>>'{name,ru}', v_id, '?') || '»';
    if v_id is null or v_id !~ '^[a-z][a-z0-9_]{1,31}$' then
      raise exception '%: код только латиницей, 2–32 знака', v_where using errcode = 'TT422';
    end if;
    if v_id = any(ids) then raise exception '%: такой код уже есть', v_where using errcode = 'TT422'; end if;
    ids := ids || v_id;
    perform public.kitchen_check_name(v_where, it->'name');
    if coalesce(it->>'image', '') = '' then raise exception '%: нет картинки', v_where using errcode = 'TT422'; end if;
  end loop;
  ingr := ids;

  -- Блюда
  ids := '{}';
  for it in select * from jsonb_array_elements(p_kitchen->'dishes') loop
    v_id := it->>'id';
    v_where := 'Блюдо «' || coalesce(it#>>'{name,ru}', v_id, '?') || '»';
    if v_id is null or v_id !~ '^[a-z][a-z0-9_]{1,31}$' then
      raise exception '%: код только латиницей, 2–32 знака', v_where using errcode = 'TT422';
    end if;
    if v_id = any(ids) then raise exception '%: такой код уже есть', v_where using errcode = 'TT422'; end if;
    ids := ids || v_id;
    perform public.kitchen_check_name(v_where, it->'name');
    if coalesce(it->>'image', '') = '' then raise exception '%: нет картинки', v_where using errcode = 'TT422'; end if;
    v_price := (it->>'price')::integer;
    if v_price is null or v_price < 1 or v_price > 999 then
      raise exception '%: цена от 1 до 999', v_where using errcode = 'TT422';
    end if;
    if v_price::text like '%4%' then
      raise exception '%: цена без цифры 4 (Китай)', v_where using errcode = 'TT422';
    end if;
    if coalesce((it->>'food')::numeric, 0) <= 0 or (it->>'food')::numeric > 100 then
      raise exception '%: сытость от 1 до 100', v_where using errcode = 'TT422';
    end if;
    if exists (select 1 from jsonb_array_elements_text(coalesce(it->'likes', '[]')) t
               where t <> all(traits)) then
      raise exception '%: неизвестный характер', v_where using errcode = 'TT422';
    end if;
  end loop;
  if not exists (select 1 from jsonb_array_elements(p_kitchen->'dishes') d
                 where not coalesce((d->>'hidden')::boolean, false)) then
    raise exception 'На кухне должно остаться хотя бы одно блюдо' using errcode = 'TT422';
  end if;

  -- Рецепты
  ids := '{}';
  for it in select * from jsonb_array_elements(p_kitchen->'recipes') loop
    v_id := it->>'id';
    v_where := 'Рецепт «' || coalesce(it#>>'{name,ru}', v_id, '?') || '»';
    if v_id is null or v_id !~ '^[a-z][a-z0-9_]{1,31}$' then
      raise exception '%: код только латиницей, 2–32 знака', v_where using errcode = 'TT422';
    end if;
    if v_id = any(ids) then raise exception '%: такой код уже есть', v_where using errcode = 'TT422'; end if;
    ids := ids || v_id;
    perform public.kitchen_check_name(v_where, it->'name');
    if coalesce(it->>'image', '') = '' then raise exception '%: нет картинки', v_where using errcode = 'TT422'; end if;
    if coalesce((it->>'difficulty')::integer, 0) not between 1 and 3 then
      raise exception '%: сложность 1–3', v_where using errcode = 'TT422';
    end if;
    if coalesce((it->>'reward')::integer, -1) not between 0 and 999 then
      raise exception '%: награда от 0 до 999', v_where using errcode = 'TT422';
    end if;
    if coalesce((it->>'food')::numeric, 0) <= 0 or (it->>'food')::numeric > 100 then
      raise exception '%: сытость от 1 до 100', v_where using errcode = 'TT422';
    end if;
    select array_agg(x) into v_steps from jsonb_array_elements_text(coalesce(it->'steps', '[]')) x;
    select array_agg(x) into v_decoys from jsonb_array_elements_text(coalesce(it->'decoys', '[]')) x;
    v_steps := coalesce(v_steps, '{}'); v_decoys := coalesce(v_decoys, '{}');
    if cardinality(v_steps) not between 2 and 8 then
      raise exception '%: шагов от 2 до 8', v_where using errcode = 'TT422';
    end if;
    if cardinality(v_decoys) > 6 then
      raise exception '%: обманок не больше 6', v_where using errcode = 'TT422';
    end if;
    if not (v_steps || v_decoys) <@ ingr then
      raise exception '%: в составе продукт, которого нет в списке продуктов', v_where using errcode = 'TT422';
    end if;
    if (select count(distinct x) from unnest(v_steps) x) <> cardinality(v_steps) then
      raise exception '%: один продукт дважды в шагах', v_where using errcode = 'TT422';
    end if;
    if v_steps && v_decoys then
      raise exception '%: продукт и в шагах, и в обманках', v_where using errcode = 'TT422';
    end if;
  end loop;

  -- Цены и сытость — туда, где их берёт сервер.
  v_dishes := coalesce(public.cfg('dishes'), '{}'::jsonb);
  for it in select * from jsonb_array_elements(p_kitchen->'dishes') loop
    v_dishes := v_dishes || jsonb_build_object(it->>'id',
      jsonb_build_object('price', (it->>'price')::integer, 'food', (it->>'food')::numeric));
  end loop;
  v_recipes := coalesce(public.cfg('recipes'), '{}'::jsonb);
  for it in select * from jsonb_array_elements(p_kitchen->'recipes') loop
    v_recipes := v_recipes || jsonb_build_object(it->>'id',
      jsonb_build_object('reward', (it->>'reward')::integer, 'food', (it->>'food')::numeric));
  end loop;

  update public.game_config set value = v_dishes where key = 'dishes';
  update public.game_config set value = v_recipes where key = 'recipes';
  insert into public.game_config (key, value)
  values ('kitchen', p_kitchen || jsonb_build_object('version', coalesce((p_kitchen->>'version')::int, 1)))
  on conflict (key) do update set value = excluded.value;

  return (select value from public.game_config where key = 'kitchen');
end;
$$;
grant execute on function public.admin_kitchen_save(jsonb) to authenticated;
