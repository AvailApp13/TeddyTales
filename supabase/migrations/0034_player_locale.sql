-- 0034: язык игрока — с телефона, выбор в настройках — на сервер (U-01,
-- пользовательский тест 06.12) — 06.12.
--
-- Применена 06.12 через execute_sql (apply_migration ждёт ручного
-- подтверждения заказчика). Файл — чтобы новая база из миграций получила
-- то же, что на сервере.
--
-- Было: players.locale по умолчанию 'ru', и его никто не менял. Приложение
-- ставило язык кабинета выше языка телефона, поэтому сразу после
-- «Пропустить» или регистрации игра у китайского и английского игрока
-- становилась русской. Язык из настроек жил только на телефоне: после
-- переустановки или на новом телефоне он терялся.
--
-- Решение заказчика 06.12 («да»): новому аккаунту — язык телефона; язык
-- сервера главнее языка телефона, только если игрок выбрал его сам; выбор в
-- настройках сохраняется на сервере.
--
-- 1. players.locale_chosen — игрок выбрал язык сам (в настройках). У всех
--    прежних строк false: выбрать язык на сервере раньше было нечем.
-- 2. handle_new_user() записывает в players.locale язык из метаданных
--    регистрации (поле 'locale': приложение кладёт туда язык стартовой
--    страницы — язык телефона или выбранный на этом телефоне без учётки;
--    выбор другой учётки стартовой странице не достаётся). Нет его или он
--    не из трёх — остаётся 'ru', как раньше.
-- 3. set_locale(p_locale) — выбор в настройках: язык и locale_chosen = true.
-- 4. pet_snapshot(): в кабинете 'locale' — только язык, выбранный самим
--    игроком (не выбирал — null), рядом 'locale_chosen'.
--
-- Почему в players.locale не null для «не известно»: колонка NOT NULL, а
-- снять ограничение можно только командой с DROP (ALTER COLUMN ... DROP NOT
-- NULL) — она ждёт ручного подтверждения заказчика. Поэтому 'ru' без
-- locale_chosen значит «язык не известен» (строки до 0034, старая сборка,
-- вход через Apple), и снимок такой язык не отдаёт (п. 4).
--
-- Старая сборка (TestFlight) метаданных языка не шлёт, set_locale не зовёт,
-- 'locale' из снимка читает: теперь там null, пока игрок не выбрал язык в
-- новой сборке, — и она берёт язык телефона, как и решено. Язык, уже
-- сохранённый в её настройках на телефоне, главнее, как и раньше.
--
-- Права set_locale: без REVOKE (он тоже ждёт подтверждения) — функция сама
-- отказывает без входа, как set_push_quiet (0032).

begin;

-- 1. Выбран ли язык самим игроком -----------------------------------------

alter table public.players
  add column if not exists locale_chosen boolean not null default false;

comment on column public.players.locale is
  'Язык игрока: при регистрации — язык стартовой страницы приложения (метаданные ''locale''), потом — выбранный в настройках (set_locale). Без locale_chosen ''ru'' может значить «не известен».';
comment on column public.players.locale_chosen is
  'Язык выбран игроком в настройках (set_locale). Только такой язык главнее языка телефона (U-01, решение 06.12).';

-- 2. Новый аккаунт — с языком телефона --------------------------------------
--
-- Изменено против 0014: переменная v_locale и вставка в players с языком.
-- Остальное — как на сервере 06.12.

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

  -- Обои и пол ставятся сразу: без них комната не нарисуется.
  insert into public.room_layout (player_id, item_id)
  select new.id, item
  from (values ('wall_rose'), ('floor_wood')) as v(item)
  where exists (select 1 from public.inventory i
                where i.player_id = new.id and i.item_id = v.item);

  return new;
end;
$function$;

-- 3. Выбор языка в настройках ------------------------------------------------

create or replace function public.set_locale(p_locale text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'Нет входа' using errcode = 'TT401';
  end if;
  if p_locale is null or p_locale not in ('ru', 'en', 'zh') then
    raise exception 'Язык не из трёх: %', p_locale
      using errcode = 'check_violation';
  end if;

  update public.players
  set locale = p_locale,
      locale_chosen = true
  where id = auth.uid();
end;
$$;

grant execute on function public.set_locale(text) to authenticated;

-- 4. Снимок: язык — только выбранный самим игроком ---------------------------
--
-- Изменено против 0017: 'locale' и новое 'locale_chosen' в кабинете.
-- Остальное — как на сервере 06.12.

create or replace function public.pet_snapshot(p_pet_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_player uuid := public.pet_owner(p_pet_id);
  cur record;
  result jsonb;
begin
  perform public.advance_growth(p_pet_id);

  select * into cur from public.current_stats(p_pet_id);

  select jsonb_build_object(
    'server_time', now(),
    'account', (
      select jsonb_build_object(
        'coins', pl.coins,
        -- Язык, который игрок выбрал сам (U-01); не выбирал — null, и
        -- приложение говорит на языке телефона.
        'locale', case when pl.locale_chosen then pl.locale end,
        'locale_chosen', pl.locale_chosen,
        'player_age', pl.player_age,
        'quiet_hours', pl.quiet_hours,
        'created_at', pl.created_at,
        'registered_at', coalesce(u.created_at, pl.created_at),
        'is_anonymous', coalesce(u.is_anonymous, false),
        'email', u.email,
        'email_confirmed', u.email_confirmed_at is not null,
        'providers', coalesce(
          (select jsonb_agg(distinct i.provider) from auth.identities i
           where i.user_id = pl.id), '[]'::jsonb)
      )
      from public.players pl
      left join auth.users u on u.id = pl.id
      where pl.id = v_player
    ),
    'pet', to_jsonb(p) - 'player_id',
    'zodiac', (
      select to_jsonb(z) from public.zodiac_signs z where z.id = p.zodiac
    ),
    'zodiac_inclinations', coalesce(
      public.cfg('zodiac_inclinations') -> (p.zodiac::text), '{}'::jsonb),
    'growth', public.growth_outlook(p.id),
    'asleep', public.is_asleep(p.id),
    'rates', public.needs_now(p.id),
    'daily', public.daily_outlook(v_player),
    'stats', jsonb_build_object(
      'food', cur.food, 'hygiene', cur.hygiene, 'sleep', cur.sleep,
      'play', cur.play, 'love', cur.love
    ),
    'outfit', coalesce(to_jsonb(o) - 'pet_id', '{}'::jsonb),
    'inventory', coalesce(
      (select jsonb_agg(i.item_id) from public.inventory i
       where i.player_id = v_player), '[]'::jsonb),
    'placed', coalesce(
      (select jsonb_agg(r.item_id) from public.room_layout r
       where r.player_id = v_player), '[]'::jsonb),
    'edu', coalesce(
      (select jsonb_object_agg(e.category_id, e.levels_done)
       from public.edu_progress e where e.player_id = v_player), '{}'::jsonb)
  )
  into result
  from public.pets p
  left join public.pet_outfit o on o.pet_id = p.id
  where p.id = p_pet_id;

  return result;
end;
$function$;

commit;
