-- baseline_b.sql (проверка B: baseline_a с поправками под реальный проект Supabase 2025-2026) — «чистый проект Supabase» до первой пользовательской миграции.
--
-- Запускается суперпользователем supabase_admin (initdb -U supabase_admin),
-- миграции потом идут от роли postgres БЕЗ superuser — как в облаке Supabase.
--
-- Раздел A — то, что есть в любом новом проекте Supabase (роли, схемы auth,
-- extensions, vault, расширения pgcrypto / uuid-ossp, права по умолчанию).
-- Раздел B — местные заменители расширений http и pg_cron. В новом проекте
-- их НЕТ: их включает миграция 0030 (`create extension if not exists ...`).
-- Здесь их бинарников нет, поэтому объекты созданы вручную, а имя записано
-- в pg_extension — чтобы `create extension if not exists` в 0030 честно
-- выполнился как «уже есть, пропускаю», а сам файл миграции не правился.

\set ON_ERROR_STOP 1

-- ===========================================================================
-- A. Новый проект Supabase
-- ===========================================================================

-- --- Роли --------------------------------------------------------------------
-- В облаке postgres — не суперпользователь (CREATEROLE, CREATEDB,
-- REPLICATION, BYPASSRLS). Суперпользователь — supabase_admin.
create role postgres with login createrole createdb replication bypassrls;
create role anon nologin noinherit;
create role authenticated nologin noinherit;
create role service_role nologin noinherit bypassrls;
create role authenticator with login noinherit;
create role supabase_auth_admin with login noinherit createrole;
create role supabase_storage_admin with login noinherit createrole;
create role dashboard_user with nologin createrole createdb replication;

grant anon, authenticated, service_role to authenticator;
grant anon, authenticated, service_role to postgres;
-- B: с 2025-04 Supabase отозвал у postgres членство в supabase_auth_admin /
-- supabase_storage_admin (миграция revoke_admin_roles_from_postgres) — не выдаём.
alter role supabase_auth_admin set search_path = auth;  -- как в облаке (GoTrue)
alter role postgres set search_path = "$user", public, extensions;

alter database postgres owner to postgres;
alter database postgres set search_path = "$user", public, extensions;

-- --- Схема public -------------------------------------------------------------
grant usage, create on schema public to postgres;
grant usage on schema public to anon, authenticated, service_role;

-- Права по умолчанию, которые Supabase ставит на public: всё новое, что
-- создаёт postgres, сразу доступно anon / authenticated / service_role
-- (отсекается RLS и явными REVOKE в миграциях).
alter default privileges for role postgres in schema public
  grant all on tables to anon, authenticated, service_role;
alter default privileges for role postgres in schema public
  grant all on functions to anon, authenticated, service_role;
alter default privileges for role postgres in schema public
  grant all on sequences to anon, authenticated, service_role;

-- --- Схема extensions и предустановленные расширения --------------------------
create schema extensions;
grant usage on schema extensions to postgres, anon, authenticated, service_role;
grant all on schema extensions to postgres;
create extension if not exists pgcrypto with schema extensions;
create extension if not exists "uuid-ossp" with schema extensions;
-- pg_stat_statements, pg_graphql, supabase_vault в облаке тоже стоят; из них
-- миграции трогают только vault (раздел ниже). pg_graphql тут нет — миграции
-- на него не ссылаются.

create schema graphql_public;
grant usage on schema graphql_public to postgres, anon, authenticated, service_role;

-- --- Схема auth (GoTrue) ------------------------------------------------------
create schema auth authorization supabase_admin;
grant usage on schema auth to anon, authenticated, service_role;
grant all on schema auth to supabase_auth_admin;
grant usage on schema auth to postgres, dashboard_user;

create table auth.users (
  instance_id uuid,
  id uuid not null primary key,
  aud varchar(255),
  role varchar(255),
  email varchar(255),
  encrypted_password varchar(255),
  email_confirmed_at timestamptz,
  invited_at timestamptz,
  confirmation_token varchar(255),
  confirmation_sent_at timestamptz,
  recovery_token varchar(255),
  recovery_sent_at timestamptz,
  email_change_token_new varchar(255),
  email_change varchar(255),
  email_change_sent_at timestamptz,
  last_sign_in_at timestamptz,
  raw_app_meta_data jsonb,
  raw_user_meta_data jsonb,
  is_super_admin boolean,
  created_at timestamptz,
  updated_at timestamptz,
  phone text unique default null,
  phone_confirmed_at timestamptz,
  phone_change text default '',
  phone_change_token varchar(255) default '',
  phone_change_sent_at timestamptz,
  confirmed_at timestamptz generated always as (least(email_confirmed_at, phone_confirmed_at)) stored,
  email_change_token_current varchar(255) default '',
  email_change_confirm_status smallint default 0,
  banned_until timestamptz,
  reauthentication_token varchar(255) default '',
  reauthentication_sent_at timestamptz,
  is_sso_user boolean not null default false,
  deleted_at timestamptz,
  is_anonymous boolean not null default false
);
create index users_instance_id_idx on auth.users (instance_id);

create table auth.identities (
  provider_id text not null,
  user_id uuid not null references auth.users (id) on delete cascade,
  identity_data jsonb not null,
  provider text not null,
  last_sign_in_at timestamptz,
  created_at timestamptz,
  updated_at timestamptz,
  email text generated always as (lower(identity_data ->> 'email')) stored,
  id uuid not null default gen_random_uuid() primary key,
  unique (provider_id, provider)
);

alter table auth.users owner to supabase_auth_admin;
alter table auth.identities owner to supabase_auth_admin;

-- postgres (SQL-редактор, миграции) читает и пишет auth.*, вешает триггеры и
-- внешние ключи на auth.users, но не владеет таблицами и не меняет их схему.
grant select, insert, update, delete, references, trigger
  on all tables in schema auth to postgres, dashboard_user;

-- Функции auth — настоящие определения Supabase: читают claims JWT, которые
-- PostgREST кладёт в request.jwt.claims (или старый request.jwt.claim.*).
create or replace function auth.uid() returns uuid
language sql stable as $$
  select coalesce(
    nullif(current_setting('request.jwt.claim.sub', true), ''),
    (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub')
  )::uuid
$$;

create or replace function auth.role() returns text
language sql stable as $$
  select coalesce(
    nullif(current_setting('request.jwt.claim.role', true), ''),
    (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'role')
  )::text
$$;

create or replace function auth.email() returns text
language sql stable as $$
  select coalesce(
    nullif(current_setting('request.jwt.claim.email', true), ''),
    (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'email')
  )::text
$$;

create or replace function auth.jwt() returns jsonb
language sql stable as $$
  select coalesce(
    nullif(current_setting('request.jwt.claim', true), ''),
    nullif(current_setting('request.jwt.claims', true), '')
  )::jsonb
$$;

alter function auth.uid() owner to supabase_auth_admin;
alter function auth.role() owner to supabase_auth_admin;
alter function auth.email() owner to supabase_auth_admin;
alter function auth.jwt() owner to supabase_auth_admin;
grant execute on all functions in schema auth to postgres, anon, authenticated, service_role, dashboard_user;

-- --- Схема storage (миграции её не трогают — для полноты) ----------------------
create schema storage authorization supabase_admin;
grant usage on schema storage to postgres, anon, authenticated, service_role;
create table storage.buckets (
  id text primary key, name text not null unique, owner uuid,
  public boolean default false, created_at timestamptz default now(),
  updated_at timestamptz default now()
);
create table storage.objects (
  id uuid primary key default gen_random_uuid(),
  bucket_id text references storage.buckets (id), name text, owner uuid,
  metadata jsonb, created_at timestamptz default now(),
  updated_at timestamptz default now()
);
alter table storage.buckets owner to supabase_storage_admin;
alter table storage.objects owner to supabase_storage_admin;
grant all on all tables in schema storage to postgres, service_role;

-- --- Vault (supabase_vault, в новом проекте включён) ----------------------------
-- Настоящий vault шифрует secret ключом pgsodium; здесь — открытым текстом,
-- форма та же: vault.secrets, vault.decrypted_secrets, vault.create_secret().
create schema vault authorization supabase_admin;
create table vault.secrets (
  id uuid primary key default gen_random_uuid(),
  name text unique,
  description text not null default '',
  secret text not null,
  key_id uuid,
  nonce bytea,
  created_at timestamptz not null default current_timestamp,
  updated_at timestamptz not null default current_timestamp
);
create view vault.decrypted_secrets as
  select s.id, s.name, s.description, s.secret,
         s.secret as decrypted_secret,
         s.key_id, s.nonce, s.created_at, s.updated_at
  from vault.secrets s;

create or replace function vault.create_secret(
  new_secret text, new_name text default null,
  new_description text default '', new_key_id uuid default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare rec record;
begin
  insert into vault.secrets (secret, name, description)
  values (new_secret, new_name, new_description)
  returning * into rec;
  return rec.id;
end $$;

create or replace function vault.update_secret(
  secret_id uuid, new_secret text default null, new_name text default null,
  new_description text default null, new_key_id uuid default null)
returns void language plpgsql security definer set search_path = '' as $$
begin
  update vault.secrets set
    secret = coalesce(new_secret, secret),
    name = coalesce(new_name, name),
    description = coalesce(new_description, description),
    updated_at = now()
  where id = secret_id;
end $$;

-- B: в облаке vault открыт только postgres (after-create supabase_vault), service_role — нет.
grant usage on schema vault to postgres;
grant select, delete on vault.secrets to postgres;
grant select on vault.decrypted_secrets to postgres;
grant execute on function vault.create_secret(text, text, text, uuid) to postgres;
grant execute on function vault.update_secret(uuid, text, text, text, uuid) to postgres;
revoke execute on function vault.create_secret(text, text, text, uuid) from public;
revoke execute on function vault.update_secret(uuid, text, text, text, uuid) from public;

-- ===========================================================================
-- B. Местные заменители http и pg_cron (НЕ часть нового проекта: 0030 их
--    включает; в Supabase оба расширения есть в списке разрешённых)
-- ===========================================================================

-- --- http (pgsql-http) в схеме extensions --------------------------------------
create type extensions.http_header as (field varchar, value varchar);
create type extensions.http_response as (
  status integer, content_type varchar,
  headers extensions.http_header[], content varchar);

-- Заготовленные ответы для проверки refresh_store_catalog без сети.
create table extensions._http_stub (url text primary key, status integer not null, content text);

create or replace function extensions.http_set_curlopt(curlopt varchar, value varchar)
returns boolean language sql as $$ select true $$;

create or replace function extensions.http_get(uri varchar)
returns extensions.http_response language plpgsql as $$
declare r record;
begin
  select * into r from extensions._http_stub s where s.url = uri;
  if not found then
    return row(599, 'text/plain', null, 'http stub: no canned response for ' || uri)::extensions.http_response;
  end if;
  return row(r.status, 'application/json', null, r.content)::extensions.http_response;
end $$;

grant execute on function extensions.http_get(varchar), extensions.http_set_curlopt(varchar, varchar)
  to postgres, service_role;
grant select on extensions._http_stub to public;

-- --- pg_cron в схеме cron ------------------------------------------------------
create schema cron authorization supabase_admin;
create sequence cron.jobid_seq;
create table cron.job (
  jobid bigint primary key default nextval('cron.jobid_seq'),
  schedule text not null,
  command text not null,
  nodename text not null default 'localhost',
  nodeport integer not null default 5432,
  database text not null default current_database(),
  username text not null default current_user,
  active boolean not null default true,
  jobname text,
  unique (jobname, username)
);
create table cron.job_run_details (
  jobid bigint, runid bigserial primary key, job_pid integer, database text,
  username text, command text, status text, return_message text,
  start_time timestamptz, end_time timestamptz);

alter table cron.job enable row level security;
create policy cron_job_policy on cron.job using (username = current_user);

-- B: настоящий pg_cron — C-функции без SECURITY DEFINER: владелец задания =
-- current_user вызывающего. Здесь — обёртка-инвокер передаёт current_user
-- во внутреннюю definer-функцию (иначе внутри definer current_user = владелец).
create or replace function cron._schedule_as(p_user text, job_name text, schedule text, command text)
returns bigint language plpgsql security definer set search_path = '' as $$
declare v_id bigint;
begin
  if array_length(regexp_split_to_array(btrim(schedule), '\s+'), 1) <> 5
     and schedule !~ '^[0-9]+ seconds$' then
    raise exception 'invalid schedule: %', schedule;
  end if;
  insert into cron.job (schedule, command, jobname, username)
  values (schedule, command, job_name, p_user)
  on conflict (jobname, username) do update
    set schedule = excluded.schedule, command = excluded.command
  returning jobid into v_id;
  return v_id;
end $$;
create or replace function cron.schedule(job_name text, schedule text, command text)
returns bigint language sql as $$ select cron._schedule_as(current_user::text, job_name, schedule, command) $$;

create or replace function cron._alter_job_as(p_user text,
  job_id bigint, schedule text, command text, database text, username text, active boolean)
returns void language plpgsql security definer set search_path = '' as $$
begin
  update cron.job j set
    schedule = coalesce(_alter_job_as.schedule, j.schedule),
    command = coalesce(_alter_job_as.command, j.command),
    database = coalesce(_alter_job_as.database, j.database),
    username = coalesce(_alter_job_as.username, j.username),
    active = coalesce(_alter_job_as.active, j.active)
  where j.jobid = job_id and j.username = p_user;
  if not found then
    raise exception 'Job % does not exist or you don''t own it', job_id;
  end if;
end $$;
create or replace function cron.alter_job(
  job_id bigint, schedule text default null, command text default null,
  database text default null, username text default null, active boolean default null)
returns void language sql as $$
  select cron._alter_job_as(current_user::text, job_id, schedule, command, database, username, active) $$;

create or replace function cron.unschedule(job_name text)
returns boolean language plpgsql security definer set search_path = '' as $$
begin
  delete from cron.job where jobname = job_name and username = session_user;
  return found;
end $$;

-- Как в инструкции Supabase после `create extension pg_cron`:
grant usage on schema cron to postgres;
grant all privileges on all tables in schema cron to postgres;
grant usage on all sequences in schema cron to postgres;
grant execute on all functions in schema cron to postgres;
-- B: как grant_pg_cron_access() в облаке: на cron.job у postgres только SELECT.
revoke all on table cron.job from postgres;
grant select on table cron.job to postgres;

-- Имена в pg_extension: `create extension if not exists http / pg_cron` в 0030
-- увидит «уже установлено» и пропустит (так же, как пропустил бы в облаке
-- повторный запуск). Объекты выше расширению не принадлежат — это заменитель.
insert into pg_extension (oid, extname, extowner, extnamespace, extrelocatable, extversion)
values (990001, 'http', 'supabase_admin'::regrole, 'extensions'::regnamespace, false, '1.6-stub'),
       (990002, 'pg_cron', 'supabase_admin'::regrole, 'pg_catalog'::regnamespace, false, '1.6-stub');
