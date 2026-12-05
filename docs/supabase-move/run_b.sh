#!/bin/bash
# Проверка B: свежий кластер PG16 на порту 5502 (/var/tmp/pg_b) -> baseline ->
# миграции 0001…0032 по одной транзакции от роли postgres -> патчи из PATCHES.
# Переменные: BASELINE (по умолчанию baseline_b.sql), PATCHES (список файлов,
# применяются после 0032), STOP (1 — остановиться на первой ошибке).
set -u
NP=$(cd "$(dirname "$0")" && pwd)
MIG=$NP/../../supabase/migrations
D=/var/tmp/pg_b
BIN=/usr/lib/postgresql/16/bin
PORT=5502
STOP=${STOP:-1}
su postgres -c "$BIN/pg_ctl -D $D/data stop -m fast" >/dev/null 2>&1
rm -rf $D; mkdir -p $D/sql
cp $MIG/*.sql $D/sql/
cp ${BASELINE:-$NP/baseline_b.sql} $D/sql/baseline.sql
for p in ${PATCHES:-}; do cp $p $D/sql/; done
chown -R postgres $D; chmod -R a+rX $D
su postgres -c "$BIN/initdb -D $D/data -U supabase_admin -E UTF8 --locale=C.UTF-8 >/dev/null 2>&1 && \
  $BIN/pg_ctl -D $D/data -o '-p $PORT -k $D -c listen_addresses=' -l $D/log -w start >/dev/null" || exit 1
PSQL_ADMIN="psql -X -q -h $D -p $PORT -U supabase_admin -d postgres -v ON_ERROR_STOP=1"
PSQL_PG="psql -X -q -h $D -p $PORT -U postgres -d postgres -v ON_ERROR_STOP=1 --single-transaction"
echo "== baseline $(basename ${BASELINE:-baseline_b.sql})"
su postgres -c "$PSQL_ADMIN -f $D/sql/baseline.sql" 2>&1 | grep -v '^$' | sed 's/^/   /'
fail=0
for f in $(ls $D/sql/ | grep -E '^[0-9]{4}_.*\.sql$' | sort); do
  out=$(su postgres -c "$PSQL_PG -f $D/sql/$f" 2>&1); rc=$?
  w=$(echo "$out" | grep -E 'WARNING|ERROR' )
  if [ $rc -ne 0 ]; then echo "!! FAILED $f (rc=$rc)"; echo "$out" | grep -vE '^(NOTICE|DETAIL|HINT):|^$' | sed 's/^/   /'; fail=1; [ "$STOP" = "1" ] && break
  else echo "ok $f ${w:+  <<< $w}"; fi
done
for p in ${PATCHES:-}; do
  b=$(basename $p)
  out=$(su postgres -c "$PSQL_PG -f $D/sql/$b" 2>&1); rc=$?
  echo "== patch $b rc=$rc"; echo "$out" | grep -vE '^$' | sed 's/^/   /' | head -20
  [ $rc -ne 0 ] && fail=1
done
echo "== done fail=$fail"
