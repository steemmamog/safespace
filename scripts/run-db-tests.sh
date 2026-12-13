#!/usr/bin/env bash
# Rebuilds safespace_dev from scratch, runs every database test listed in
# database/tests/manifest.txt as the role named there, and checks that each test leaves the
# database empty and produces the expected number of errors.
#
#   bash scripts/run-db-tests.sh            compare with the saved baseline
#   bash scripts/run-db-tests.sh --record   save the current error counts as the new baseline
#
# To add or change a test, edit database/tests/manifest.txt: one line per test, the role, then
# the file. This script never needs editing.
# Passwords: set PG_OWNER_PASSWORD, PG_APP_PASSWORD and PG_ORCHESTRATOR_PASSWORD in your shell,
# or the script asks for each one once at the start (typing is hidden).
# LOCAL DEVELOPMENT ONLY: it drops the identity and app schemas.

PSQL="$(command -v psql.exe || command -v psql)"
HOST=localhost
DB=safespace_dev
OUT=database/tests/.out
MANIFEST=database/tests/manifest.txt
BASELINE=database/tests/expected-errors.txt
ASSERT_EMPTY=database/tests/assert_empty.sql

# Hide the long DROP ... CASCADE notices. Errors and warnings still show.
export PGOPTIONS='-c client_min_messages=warning'

RECORD=0
[ "${1:-}" = "--record" ] && RECORD=1

case "$DB" in
  *_dev|*_test) ;;
  *) echo "Refusing to rebuild a database that is not a dev or test database: $DB"; exit 1 ;;
esac

[ -f "$MANIFEST" ] || { echo "Missing $MANIFEST"; exit 1; }
mkdir -p "$OUT"

# ---- passwords, asked once ----
ask() {  # ask VARIABLE_NAME ROLE
  local var=$1 role=$2
  if [ -z "${!var:-}" ]; then
    read -r -s -p "Password for $role: " "$var"
    echo
  fi
  export "$var"
}
ask PG_OWNER_PASSWORD safespace_owner
ask PG_APP_PASSWORD app_rw
ask PG_ORCHESTRATOR_PASSWORD orchestrator_rw

password_for() {
  case "$1" in
    safespace_owner) printf '%s' "$PG_OWNER_PASSWORD" ;;
    app_rw)          printf '%s' "$PG_APP_PASSWORD" ;;
    orchestrator_rw) printf '%s' "$PG_ORCHESTRATOR_PASSWORD" ;;
  esac
}

run_psql() {  # run_psql ROLE [psql arguments...]
  local role=$1
  shift
  PGPASSWORD="$(password_for "$role")" "$PSQL" -h "$HOST" -U "$role" -d "$DB" -X "$@" < /dev/null
}

# ---- check every login before touching the database ----
echo "== checking passwords"
for role in safespace_owner app_rw orchestrator_rw; do
  if ! run_psql "$role" -c "SELECT 1" > "$OUT/connect-$role.txt" 2>&1; then
    echo "Cannot connect as $role:"
    cat "$OUT/connect-$role.txt"
    exit 1
  fi
done

# ---- rebuild ----
echo "== rebuilding $DB"
if ! run_psql safespace_owner -q -c "DROP SCHEMA IF EXISTS identity CASCADE; DROP SCHEMA IF EXISTS app CASCADE; DROP TABLE IF EXISTS public.flyway_schema_history;"; then
  echo "Dropping the old schemas failed"
  exit 1
fi
if ! node scripts/run-flyway.ts migrate > "$OUT/migrate.txt" 2>&1; then
  echo "Migration failed:"
  tail -n 25 "$OUT/migrate.txt"
  exit 1
fi
grep "now at version" "$OUT/migrate.txt"

# ---- tests ----
failed=0
[ $RECORD -eq 1 ] && : > "$BASELINE"

check() {  # check ROLE FILE
  local role=$1 file=$2 name problems="" errors expected
  name=$(basename "$file" .sql)

  run_psql "$role" -f "$file" > "$OUT/$name.txt" 2>&1
  errors=$(grep -c "ERROR:" "$OUT/$name.txt")
  grep -q "syntax error" "$OUT/$name.txt" && problems="$problems syntax-error"
  grep -q "psql: error" "$OUT/$name.txt" && problems="$problems could-not-connect"

  run_psql safespace_owner -f "$ASSERT_EMPTY" > "$OUT/$name.empty.txt" 2>&1
  if grep -q "psql: error" "$OUT/$name.empty.txt"; then
    problems="$problems empty-check-could-not-connect"
  elif ! grep -q "(0 rows)" "$OUT/$name.empty.txt"; then
    problems="$problems database-not-empty(see $OUT/$name.empty.txt)"
  fi

  if [ $RECORD -eq 1 ]; then
    echo "$name $errors" >> "$BASELINE"
  else
    expected=$(grep "^$name " "$BASELINE" | cut -d' ' -f2)
    [ "$errors" = "$expected" ] || problems="$problems errors=$errors,expected=${expected:-none}"
  fi

  if [ -z "$problems" ]; then
    echo "ok    $name ($errors expected errors)"
  else
    echo "FAIL  $name:$problems"
    failed=1
  fi
}

while read -r role file <&3; do
  file=${file%$'\r'}
  case "$role" in ''|'#'*) continue ;; esac
  case "$role" in
    safespace_owner|app_rw|orchestrator_rw) ;;
    *) echo "FAIL  $file: unknown role '$role' in the manifest"; failed=1; continue ;;
  esac
  if [ ! -f "$file" ]; then
    echo "FAIL  $file: listed in the manifest but the file does not exist"
    failed=1
    continue
  fi
  check "$role" "$file"
done 3< "$MANIFEST"

for f in database/tests/v*.sql; do
  grep -qF "$f" "$MANIFEST" || echo "WARNING: $f exists but is not listed in $MANIFEST"
done

echo
if [ $failed -eq 0 ]; then
  echo "ALL DATABASE TESTS PASSED"
else
  echo "SOME TESTS FAILED: the full output of each file is in $OUT"
  exit 1
fi