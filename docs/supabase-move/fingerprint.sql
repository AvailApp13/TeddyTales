-- Отпечаток базы (29.11): структура, права, начальные данные — для сверки
-- нового проекта с эталоном из run_b.sh. Запуск: \i fingerprint.sql;
-- select * from pg_temp.fp();  детально по таблицам: pg_temp.fp('data').
-- Внимание: порядок строк зависит от языковой настройки базы (C / en_US) —
-- при расхождении «data» сравнивать с order by ... collate "C".
create or replace function pg_temp.fp(detail text default null) returns table(cat text, n bigint, h text) language plpgsql as $f$
declare r record; q text; parts text[] := '{}'; tn bigint := 0; cnt bigint; hh text;
begin
  -- структура
  return query
  select 'tables', count(*), md5(string_agg(c.relname||':'||c.relrowsecurity||':'||c.relforcerowsecurity, ',' order by c.relname))
    from pg_class c join pg_namespace s on s.oid=c.relnamespace where s.nspname='public' and c.relkind in ('r','p','v','m');
  return query
  select 'columns', count(*), md5(string_agg(table_name||'.'||column_name||':'||data_type||':'||is_nullable||':'||coalesce(column_default,''), ',' order by table_name, column_name))
    from information_schema.columns where table_schema='public';
  return query
  select 'functions', count(*), md5(string_agg(p.proname||'('||pg_get_function_identity_arguments(p.oid)||')'||p.prosecdef||':'||coalesce(array_to_string(p.proconfig,';'),'')||':'||md5(p.prosrc), ',' order by p.proname, pg_get_function_identity_arguments(p.oid)))
    from pg_proc p join pg_namespace s on s.oid=p.pronamespace where s.nspname='public' and p.proname <> '_stage_put';
  return query
  select 'policies', count(*), md5(string_agg(tablename||'.'||policyname||':'||cmd||':'||array_to_string(roles,';')||':'||coalesce(qual,'')||':'||coalesce(with_check,''), ',' order by tablename, policyname))
    from pg_policies where schemaname='public';
  return query
  select 'triggers', count(*), md5(string_agg(pg_get_triggerdef(t.oid), ',' order by pg_get_triggerdef(t.oid)))
    from pg_trigger t join pg_class c on c.oid=t.tgrelid join pg_namespace s on s.oid=c.relnamespace
   where not t.tgisinternal and (s.nspname='public' or (s.nspname='auth' and c.relname='users'));
  return query
  select 'table_grants', count(*), md5(string_agg(table_name||':'||grantee||':'||privilege_type, ',' order by table_name, grantee, privilege_type))
    from information_schema.role_table_grants where table_schema='public' and grantee in ('anon','authenticated','service_role');
  return query
  select 'function_grants', count(*), md5(string_agg(p.proname||'('||pg_get_function_identity_arguments(p.oid)||'):'||coalesce(array_to_string(p.proacl,';'),'DEFAULT'), ',' order by p.proname, pg_get_function_identity_arguments(p.oid)))
    from pg_proc p join pg_namespace s on s.oid=p.pronamespace where s.nspname='public' and p.proname <> '_stage_put';
  return query
  select 'cron', count(*), md5(string_agg(jobname||':'||schedule||':'||command||':'||active, ',' order by jobname)) from cron.job;
  return query
  select 'auth_users_grants', count(*), md5(string_agg(grantee||':'||privilege_type, ',' order by grantee, privilege_type))
    from information_schema.role_table_grants where table_schema='auth' and table_name='users' and grantee='postgres';
  -- данные: все таблицы public, без меток времени и случайных uuid
  for r in select c.relname from pg_class c join pg_namespace s on s.oid=c.relnamespace where s.nspname='public' and c.relkind='r' order by c.relname loop
    select string_agg(quote_literal(column_name), ',') into q from information_schema.columns
     where table_schema='public' and table_name=r.relname
       and (data_type like 'timestamp%' or data_type='date' or (data_type='uuid' and column_default like '%gen_random_uuid%'));
    execute format('select count(*), md5(coalesce(string_agg(x, %L order by x), %L)) from (select (to_jsonb(t) - %s)::text x from public.%I t) z',
                   E'\n', '', coalesce('array['||q||']::text[]', 'array[]::text[]'), r.relname) into cnt, hh;
    if detail = 'data' then return query select 'data:'||r.relname, cnt, hh; end if;
    parts := parts || (r.relname||'='||cnt||':'||hh); tn := tn + cnt;
  end loop;
  return query select 'data', tn, md5(array_to_string(parts, ','));
end $f$;
