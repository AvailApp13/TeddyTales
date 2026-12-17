-- 0046 — админка-приложение (заказчик 16.12, docs/admin/README.md).
--
-- Что добавляет:
--   1. Игра присылает о себе: модель телефона, систему, версию приложения
--      (report_client), отметку «в игре» и время в приложении (ping_session),
--      ошибки (log_errors). Страна и город — по адресу сети, примерно:
--      адрес ставится в очередь geo_queue, раз в минуту resolve_geo узнаёт
--      страну и город (DB-IP, бесплатный API) и стирает адрес — храним
--      только страну и город.
--   2. Функции админки (только для staff): список игроков, карточка игрока,
--      сводка для дашборда, ошибки по группам, покупки по товарам.
--
-- Без DROP, REVOKE и DELETE: доступ проверяется внутри функций
-- (CLAUDE.md, «Supabase: опасные команды»), стёртый адрес — пустая строка.

-- 1. Что игра сообщает о себе ---------------------------------------------

alter table public.players
  add column if not exists device_model text,
  add column if not exists os_name text,
  add column if not exists os_version text,
  add column if not exists app_version text,
  add column if not exists app_build text,
  add column if not exists country_code text,
  add column if not exists country_name text,
  add column if not exists city text,
  add column if not exists geo_at timestamptz,
  add column if not exists online_at timestamptz,
  add column if not exists app_seconds bigint not null default 0,
  add column if not exists sessions integer not null default 0;

comment on column public.players.online_at is
  'Последняя отметка «в игре» (ping_session раз в минуту, пока приложение открыто).';
comment on column public.players.city is
  'Город по адресу сети, примерно (с VPN — чужой). Сам адрес не храним.';

-- Часы, когда игрок был в приложении: дни и удержание в любом часовом поясе.
create table if not exists public.player_hours (
  player_id uuid not null references public.players (id) on delete cascade,
  hour timestamptz not null,
  seconds integer not null default 0,
  primary key (player_id, hour)
);
alter table public.player_hours enable row level security;

create table if not exists public.geo_queue (
  player_id uuid primary key references public.players (id) on delete cascade,
  ip text not null default '',
  queued_at timestamptz not null default now(),
  done_at timestamptz
);
comment on table public.geo_queue is
  'Адрес сети до выяснения страны и города; после — стирается (ip = '''').';
alter table public.geo_queue enable row level security;

create or replace function public.report_client(p_info jsonb)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_player uuid := auth.uid();
  v_hdr json;
  v_ip text;
  v_geo timestamptz;
begin
  if v_player is null or p_info is null then
    return;
  end if;
  update public.players set
    device_model = left(nullif(trim(p_info->>'model'), ''), 80),
    os_name = left(nullif(trim(p_info->>'os'), ''), 20),
    os_version = left(nullif(trim(p_info->>'os_version'), ''), 40),
    app_version = left(nullif(trim(p_info->>'version'), ''), 20),
    app_build = left(nullif(trim(p_info->>'build'), ''), 30)
  where id = v_player
  returning geo_at into v_geo;
  if not found then
    return;
  end if;

  begin
    v_hdr := nullif(current_setting('request.headers', true), '')::json;
  exception when others then
    v_hdr := null;
  end;
  v_ip := trim(split_part(coalesce(v_hdr->>'cf-connecting-ip',
    v_hdr->>'x-real-ip', v_hdr->>'x-forwarded-for', ''), ',', 1));
  if v_ip <> '' and (v_geo is null or v_geo < now() - interval '7 days') then
    insert into public.geo_queue (player_id, ip, queued_at, done_at)
    values (v_player, left(v_ip, 64), now(), null)
    on conflict (player_id) do update
      set ip = excluded.ip, queued_at = excluded.queued_at, done_at = null;
  end if;
end;
$$;
grant execute on function public.report_client(jsonb) to authenticated;

-- p_seconds — сколько прошло с прошлой отметки (не больше 2 минут за раз),
-- p_new — приложение только что открыли (новый заход).
create or replace function public.ping_session(p_seconds integer default 0,
                                               p_new boolean default false)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_player uuid := auth.uid();
  v_sec integer := greatest(0, least(coalesce(p_seconds, 0), 120));
begin
  if v_player is null then
    return;
  end if;
  update public.players set
    online_at = now(),
    last_seen_at = now(),
    app_seconds = app_seconds + v_sec,
    sessions = sessions + case when p_new then 1 else 0 end
  where id = v_player;
  if not found then
    return;
  end if;
  insert into public.player_hours (player_id, hour, seconds)
  values (v_player, date_trunc('hour', now()), v_sec)
  on conflict (player_id, hour) do update
    set seconds = public.player_hours.seconds + excluded.seconds;
end;
$$;
grant execute on function public.ping_session(integer, boolean) to authenticated;

-- Страна и город: до 20 адресов за раз, раз в минуту (pg_cron).
create or replace function public.resolve_geo()
returns integer
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  r record;
  v_status integer;
  v_body text;
  v_json jsonb;
  n integer := 0;
begin
  -- Только по расписанию (pg_cron): игрокам и гостям — нет, чтобы не тратить лимит API.
  if coalesce(auth.role(), '') in ('anon', 'authenticated') then
    return 0;
  end if;
  perform http_set_curlopt('CURLOPT_TIMEOUT_MS', '4000');
  for r in
    select player_id, ip from public.geo_queue
    where done_at is null and ip <> ''
    order by queued_at
    limit 20
  loop
    begin
      select status, content into v_status, v_body
      from http_get('https://api.db-ip.com/v2/free/' || r.ip);
    exception when others then
      exit;
    end;
    if v_status is distinct from 200 then
      exit;
    end if;
    begin
      v_json := v_body::jsonb;
    exception when others then
      v_json := '{}'::jsonb;
    end;
    if v_json ? 'error' then
      exit; -- лимит API на сегодня — продолжим завтра
    end if;
    update public.players set
      country_code = nullif(upper(left(v_json->>'countryCode', 2)), ''),
      country_name = nullif(v_json->>'countryName', ''),
      city = nullif(trim(regexp_replace(coalesce(v_json->>'city', ''),
                                        '\s*\(.*\)\s*$', '')), ''),
      geo_at = now()
    where id = r.player_id;
    update public.geo_queue set ip = '', done_at = now()
    where player_id = r.player_id;
    n := n + 1;
  end loop;
  return n;
end;
$$;

select cron.schedule('resolve-geo', '* * * * *', 'select public.resolve_geo()')
where not exists (select 1 from cron.job where jobname = 'resolve-geo');

-- 2. Ошибки ----------------------------------------------------------------

create table if not exists public.app_errors (
  id bigint generated always as identity primary key,
  fingerprint text not null,
  kind text not null,
  message text not null,
  detail text,
  screen text,
  source text not null default 'app',
  player_id uuid references public.players (id) on delete set null,
  device_model text,
  os_name text,
  os_version text,
  app_version text,
  app_build text,
  happened_at timestamptz not null default now()
);
create index if not exists app_errors_fp_idx on public.app_errors (fingerprint, happened_at desc);
create index if not exists app_errors_time_idx on public.app_errors (happened_at desc);
alter table public.app_errors enable row level security;

create table if not exists public.error_status (
  fingerprint text primary key,
  status text not null default 'new' check (status in ('new', 'work', 'fixed', 'ignored')),
  fixed_in text,
  updated_at timestamptz not null default now()
);
alter table public.error_status enable row level security;

-- Одна ошибка — одна группа: вид + сообщение без чисел + первая строка места.
create or replace function public.error_fingerprint(p_kind text, p_message text, p_detail text)
returns text
language sql
immutable
as $$
  select md5(coalesce(p_kind, '') || '|' ||
             regexp_replace(left(coalesce(p_message, ''), 300), '[0-9]+', '#', 'g') || '|' ||
             regexp_replace(split_part(coalesce(p_detail, ''), E'\n', 1), '[0-9]+', '#', 'g'));
$$;

-- p_items — массив {kind, message, detail, screen, at}; не больше 20 за раз
-- и 300 в сутки с одного игрока. Без входа — тоже принимаем (сбой на старте),
-- но не больше 2000 таких в час на всех.
create or replace function public.log_errors(p_items jsonb)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_player uuid := auth.uid();
  p public.players%rowtype;
  it jsonb;
  n integer := 0;
  v_kind text;
  v_msg text;
  v_detail text;
begin
  if p_items is null or jsonb_typeof(p_items) <> 'array' then
    return 0;
  end if;
  if v_player is not null then
    select * into p from public.players where id = v_player;
    if (select count(*) from public.app_errors
        where player_id = v_player and happened_at > now() - interval '1 day') >= 300 then
      return 0;
    end if;
  elsif (select count(*) from public.app_errors
         where player_id is null and happened_at > now() - interval '1 hour') >= 2000 then
    return 0;
  end if;
  for it in select * from jsonb_array_elements(p_items) limit 20 loop
    v_kind := left(coalesce(nullif(trim(it->>'kind'), ''), 'app'), 30);
    v_msg := left(coalesce(nullif(trim(it->>'message'), ''), '?'), 1000);
    v_detail := left(it->>'detail', 4000);
    insert into public.app_errors (fingerprint, kind, message, detail, screen,
      player_id, device_model, os_name, os_version, app_version, app_build, happened_at)
    values (public.error_fingerprint(v_kind, v_msg, v_detail), v_kind, v_msg, v_detail,
      left(it->>'screen', 60), v_player,
      coalesce(left(it->>'model', 80), p.device_model),
      coalesce(left(it->>'os', 20), p.os_name),
      coalesce(left(it->>'os_version', 40), p.os_version),
      coalesce(left(it->>'version', 20), p.app_version),
      coalesce(left(it->>'build', 30), p.app_build),
      least(now(), greatest(now() - interval '7 days',
        coalesce((it->>'at')::timestamptz, now()))));
    n := n + 1;
  end loop;
  return n;
exception when others then
  return n;
end;
$$;
grant execute on function public.log_errors(jsonb) to anon, authenticated;

-- 3. Функции админки ---------------------------------------------------------

create or replace function public.admin_guard()
returns void
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not public.is_staff('admin') then
    raise exception 'not_staff' using errcode = '42501';
  end if;
end;
$$;

-- Способ входа: apple / google / email / guest.
create or replace function public.admin_provider(u auth.users)
returns text
language sql
stable
as $$
  select case
    when u.is_anonymous then 'guest'
    when coalesce(u.raw_app_meta_data->>'provider', '') in ('apple', 'google', 'email')
      then u.raw_app_meta_data->>'provider'
    when u.email is not null then 'email'
    else 'guest' end;
$$;

create or replace function public.admin_players(
  p_filter text default 'all',
  p_search text default null,
  p_limit integer default 50,
  p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_q text := nullif(trim(coalesce(p_search, '')), '');
  v_items jsonb;
  v_total integer;
begin
  perform public.admin_guard();

  with base as (
    select pl.id, pl.created_at, pl.last_seen_at, pl.online_at, pl.app_seconds,
           pl.sessions, pl.coins, pl.locale, pl.country_code, pl.country_name, pl.city,
           pl.os_name, pl.device_model, pl.app_version,
           u.email, public.admin_provider(u) as provider,
           pt.name as pet_name, pt.skin::text as skin, pt.stage::text as stage,
           (select count(*) from public.inventory i
             where i.player_id = pl.id and i.source <> 'free') as bought,
           (select count(*) from public.purchases m
             where m.player_id = pl.id and m.status = 'verified') as paid
    from public.players pl
    join auth.users u on u.id = pl.id
    left join lateral (
      select name, skin, stage from public.pets
      where player_id = pl.id order by created_at limit 1) pt on true
  ), filtered as (
    select * from base b
    where (p_filter = 'all'
        or (p_filter = 'new' and b.created_at > now() - interval '24 hours')
        or (p_filter = 'online' and b.online_at > now() - interval '2 minutes')
        or (p_filter = 'boys' and b.skin = 'boy')
        or (p_filter = 'girls' and b.skin = 'girl')
        or (p_filter = 'buyers' and (b.bought > 0 or b.paid > 0))
        or (p_filter = 'registered' and b.provider <> 'guest')
        or (p_filter = 'guests' and b.provider = 'guest'))
      and (v_q is null
        or b.email ilike '%' || v_q || '%'
        or b.pet_name ilike '%' || v_q || '%'
        or b.id::text ilike v_q || '%')
  ), counted as (
    select count(*)::int as n from filtered
  ), page as (
    select f.*, coalesce(f.online_at, f.last_seen_at) as sort_at,
           coalesce(f.online_at > now() - interval '2 minutes', false) as online
    from filtered f
    order by coalesce(f.online_at, f.last_seen_at) desc
    limit greatest(1, least(p_limit, 200)) offset greatest(0, p_offset)
  )
  select (select n from counted),
         coalesce((select jsonb_agg(to_jsonb(x) order by x.sort_at desc) from page x), '[]'::jsonb)
  into v_total, v_items;

  return jsonb_build_object(
    'total', v_total,
    'items', v_items,
    'all', (select count(*) from public.players),
    'new24', (select count(*) from public.players where created_at > now() - interval '24 hours'),
    'online', (select count(*) from public.players where online_at > now() - interval '2 minutes'),
    'buyers', (select count(distinct player_id) from public.inventory where source <> 'free'),
    'boys', (select count(*) from public.pets where skin = 'boy'),
    'girls', (select count(*) from public.pets where skin = 'girl'),
    'server_time', now());
end;
$$;
grant execute on function public.admin_players(text, text, integer, integer) to authenticated;

create or replace function public.admin_player(p_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v jsonb;
  v_pet uuid;
  v_stats jsonb;
begin
  perform public.admin_guard();
  select id into v_pet from public.pets where player_id = p_id order by created_at limit 1;
  if v_pet is not null then
    begin
      select to_jsonb(s) into v_stats from public.current_stats(v_pet) s;
    exception when others then
      v_stats := null;
    end;
  end if;

  select jsonb_build_object(
    'player', to_jsonb(pl) - 'ref_code' - 'gift_last',
    'online', coalesce(pl.online_at > now() - interval '2 minutes', false),
    'email', u.email,
    'email_confirmed', u.email_confirmed_at is not null,
    'provider', public.admin_provider(u),
    'last_sign_in_at', u.last_sign_in_at,
    'pet', (select to_jsonb(pt) from public.pets pt where pt.id = v_pet),
    'stats', v_stats,
    'items', coalesce((select jsonb_agg(jsonb_build_object(
        'item_id', i.item_id, 'source', i.source, 'price', i.price_paid, 'at', i.acquired_at)
        order by i.acquired_at desc)
      from public.inventory i where i.player_id = p_id), '[]'::jsonb),
    'payments', coalesce((select jsonb_agg(jsonb_build_object(
        'product', m.product_id, 'platform', m.platform, 'status', m.status,
        'coins', m.coins_granted, 'item_id', m.item_id, 'at', m.created_at)
        order by m.created_at desc)
      from public.purchases m where m.player_id = p_id), '[]'::jsonb),
    'push', coalesce((select jsonb_agg(jsonb_build_object('platform', t.platform, 'at', t.updated_at))
      from public.push_tokens t where t.player_id = p_id), '[]'::jsonb),
    'invited_by', (select r.inviter from public.referrals r where r.invitee = p_id),
    'invited', (select count(*) from public.referrals r where r.inviter = p_id),
    'tasks_today', (select jsonb_build_object('done', count(*) filter (where done_at is not null),
        'total', count(*)) from public.player_tasks t
        where t.player_id = p_id and t.day = (select max(day) from public.player_tasks where player_id = p_id)),
    'edu_levels', (select coalesce(sum(levels_done), 0) from public.edu_progress e where e.player_id = p_id),
    'days', (select count(distinct (h.hour at time zone 'UTC')::date)
             from public.player_hours h where h.player_id = p_id),
    'errors7', (select count(*) from public.app_errors a
                where a.player_id = p_id and a.happened_at > now() - interval '7 days'))
  into v
  from public.players pl
  join auth.users u on u.id = pl.id
  where pl.id = p_id;

  return v;
end;
$$;
grant execute on function public.admin_player(uuid) to authenticated;

-- Сводка: p_tz — часовой пояс дней («Asia/Shanghai», «Europe/Moscow»).
create or replace function public.admin_overview(p_tz text default 'Asia/Shanghai',
                                                 p_days integer default 30)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_tz text := coalesce(nullif(p_tz, ''), 'Asia/Shanghai');
  v_days integer := greatest(7, least(coalesce(p_days, 30), 120));
  v_today date;
begin
  perform public.admin_guard();
  v_today := (now() at time zone v_tz)::date;

  return jsonb_build_object(
    'players', (select count(*) from public.players),
    'new24', (select count(*) from public.players where created_at > now() - interval '24 hours'),
    'online', (select count(*) from public.players where online_at > now() - interval '2 minutes'),
    'registered', (select count(*) from auth.users u
                   join public.players p on p.id = u.id where not u.is_anonymous),
    -- Вернулись на 2-й день: из тех, кто пришёл 2–31 день назад.
    'd1', (with c as (
             select p.id, (p.created_at at time zone v_tz)::date as d0
             from public.players p
             where (p.created_at at time zone v_tz)::date between v_today - 31 and v_today - 1),
           act as (
             select distinct player_id, (hour at time zone v_tz)::date as d from public.player_hours
             union
             select distinct pt.player_id, (e.happened_at at time zone v_tz)::date
             from public.care_events e join public.pets pt on pt.id = e.pet_id)
           select case when count(*) = 0 then null
                  else round(100.0 * count(*) filter (where exists (
                    select 1 from act a where a.player_id = c.id and a.d = c.d0 + 1)) / count(*))
                  end
           from c),
    'series', (with days as (
                 select generate_series(v_today - (v_days - 1), v_today, interval '1 day')::date as d),
               act as (
                 select distinct player_id, (hour at time zone v_tz)::date as d from public.player_hours
                 where hour > now() - make_interval(days => v_days + 1)
                 union
                 select distinct pt.player_id, (e.happened_at at time zone v_tz)::date
                 from public.care_events e join public.pets pt on pt.id = e.pet_id
                 where e.happened_at > now() - make_interval(days => v_days + 1))
               select jsonb_agg(jsonb_build_object(
                 'day', days.d,
                 'new', (select count(*) from public.players p
                         where (p.created_at at time zone v_tz)::date = days.d),
                 'active', (select count(*) from act where act.d = days.d)) order by days.d)
               from days),
    'skins', (select jsonb_object_agg(skin, n) from (
                select skin::text, count(*) n from public.pets group by 1) s),
    'stages', (select jsonb_object_agg(stage, n) from (
                 select stage::text, count(*) n from public.pets group by 1) s),
    'countries', (select coalesce(jsonb_agg(jsonb_build_object('code', code, 'name', name, 'n', n)
                     order by n desc), '[]'::jsonb) from (
                    select coalesce(country_code, '??') code, max(country_name) name, count(*) n
                    from public.players group by 1 order by 3 desc limit 8) c),
    'providers', (select jsonb_object_agg(pr, n) from (
                    select public.admin_provider(u) pr, count(*) n
                    from auth.users u join public.players p on p.id = u.id group by 1) s),
    'os', (select jsonb_object_agg(coalesce(os_name, '?'), n) from (
             select os_name, count(*) n from public.players group by 1) s),
    'bought7', (select count(*) from public.inventory
                where source <> 'free' and acquired_at > now() - interval '7 days'),
    'paid7', (select count(*) from public.purchases
              where status = 'verified' and created_at > now() - interval '7 days'),
    'top_items', (select coalesce(jsonb_agg(jsonb_build_object('item_id', item_id, 'n', n)
                     order by n desc), '[]'::jsonb) from (
                    select item_id, count(*) n from public.inventory
                    where source <> 'free' group by 1 order by 2 desc limit 5) t),
    'tz', v_tz,
    'server_time', now());
end;
$$;
grant execute on function public.admin_overview(text, integer) to authenticated;

create or replace function public.admin_errors(p_status text default 'all')
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_active integer;
  v_hit integer;
begin
  perform public.admin_guard();
  select count(*) into v_active from public.players where online_at > now() - interval '24 hours';
  select count(distinct player_id) into v_hit from public.app_errors
  where happened_at > now() - interval '24 hours' and player_id is not null;

  return jsonb_build_object(
    'groups', (select coalesce(jsonb_agg(t.g order by t.g->>'last_at' desc), '[]'::jsonb) from (
      select jsonb_build_object(
        'fingerprint', a.fingerprint,
        'kind', max(a.kind),
        'message', (array_agg(a.message order by a.happened_at desc))[1],
        'detail', (array_agg(a.detail order by a.happened_at desc))[1],
        'screen', (array_agg(a.screen order by a.happened_at desc))[1],
        'source', max(a.source),
        'count', count(*),
        'count24', count(*) filter (where a.happened_at > now() - interval '24 hours'),
        'players', count(distinct a.player_id),
        'first_at', min(a.happened_at),
        'last_at', max(a.happened_at),
        'model', (array_agg(a.device_model order by a.happened_at desc))[1],
        'os', (array_agg(a.os_name order by a.happened_at desc))[1],
        'os_version', (array_agg(a.os_version order by a.happened_at desc))[1],
        'version', (array_agg(a.app_version order by a.happened_at desc))[1],
        'build', (array_agg(a.app_build order by a.happened_at desc))[1],
        -- «Исправлено», а ошибка пришла снова — снова новая.
        'status', case
          when s.status is null then 'new'
          when s.status = 'fixed' and max(a.happened_at) > s.updated_at then 'new'
          else s.status end,
        'fixed_in', s.fixed_in) as g
      from public.app_errors a
      left join public.error_status s on s.fingerprint = a.fingerprint
      where a.happened_at > now() - interval '30 days'
      group by a.fingerprint, s.status, s.updated_at, s.fixed_in) t
      where p_status = 'all' or t.g->>'status' = p_status),
    'last24', (select count(*) from public.app_errors where happened_at > now() - interval '24 hours'),
    'players24', v_hit,
    'active24', v_active,
    'clean_pct', case when v_active = 0 then null
                      else greatest(0, round(100.0 * (v_active - v_hit) / v_active)) end,
    'server_time', now());
end;
$$;
grant execute on function public.admin_errors(text) to authenticated;

create or replace function public.admin_error_events(p_fingerprint text)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  perform public.admin_guard();
  return coalesce((select jsonb_agg(to_jsonb(e) order by e.happened_at desc) from (
    select id, kind, message, detail, screen, source, player_id, device_model, os_name,
           os_version, app_version, app_build, happened_at
    from public.app_errors where fingerprint = p_fingerprint
    order by happened_at desc limit 30) e), '[]'::jsonb);
end;
$$;
grant execute on function public.admin_error_events(text) to authenticated;

create or replace function public.admin_error_set(p_fingerprint text, p_status text,
                                                  p_fixed_in text default null)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public.admin_guard();
  if p_status not in ('new', 'work', 'fixed', 'ignored') then
    raise exception 'bad_status';
  end if;
  insert into public.error_status (fingerprint, status, fixed_in, updated_at)
  values (p_fingerprint, p_status, nullif(trim(coalesce(p_fixed_in, '')), ''), now())
  on conflict (fingerprint) do update
    set status = excluded.status, fixed_in = excluded.fixed_in, updated_at = now();
end;
$$;
grant execute on function public.admin_error_set(text, text, text) to authenticated;

-- Сколько раз купили каждую вещь (не бесплатные).
create or replace function public.admin_item_stats()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  perform public.admin_guard();
  return coalesce((select jsonb_object_agg(item_id, n) from (
    select item_id, count(*) n from public.inventory where source <> 'free' group by 1) t),
    '{}'::jsonb);
end;
$$;
grant execute on function public.admin_item_stats() to authenticated;

-- Скрытые вещи и показ по датам (игра читает из game_config).
insert into public.game_config (key, value)
values ('item_overrides', '{}'::jsonb)
on conflict (key) do nothing;
