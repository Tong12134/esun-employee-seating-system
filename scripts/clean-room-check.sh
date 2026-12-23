#!/usr/bin/env bash
# Safely tests a NEW isolated MySQL + API + Nginx environment from the current source files.
# Does not stop ordinary db/api/web or use their database volume.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
if [[ ! -f .env ]]; then
  echo 'ERROR: Need a local .env (cp .env.example .env, then choose local test passwords).' >&2
  exit 2
fi
if ! command -v docker >/dev/null; then
  echo 'ERROR: Docker Desktop / Compose is required.' >&2
  exit 2
fi
if ! command -v python3 >/dev/null; then
  echo 'ERROR: Python3 is required to verify JSON and encoding.' >&2
  exit 2
fi
if ! docker info >/dev/null 2>&1; then
  echo 'ERROR: Docker engine is not running.' >&2
  exit 2
fi

# Unique project name, no exposed host ports, database on tmpfs (no persistent DB volume).
PROJECT="esunclean$$"
DC=(docker compose -p "$PROJECT" -f compose.smoke.yaml)
TMP="$(mktemp -d)"
OK=0
cleanup() {
  local status=$?
  if [[ "$status" -ne 0 ]]; then
    printf '\n[ERROR] Clean-room validation failed. Recent isolated API/DB logs:\n' >&2
    "${DC[@]}" logs --tail=70 db api web >&2 || true
  fi
  "${DC[@]}" down --remove-orphans >/dev/null 2>&1 || true
  rm -rf "$TMP"
  if [[ "$status" -eq 0 ]]; then
    printf '\nPASS: isolated clean-room check completed; test containers were removed.\n'
  fi
}
trap cleanup EXIT

db_sql() {
  "${DC[@]}" exec -T db sh -c \
    'exec mysql --default-character-set=utf8mb4 -u"$MYSQL_USER" -p"$MYSQL_PASSWORD" "$MYSQL_DATABASE" --batch --raw --skip-column-names'
}

printf '\n=== 1. Build and start FRESH isolated Docker stack (%s) ===\n' "$PROJECT"
"${DC[@]}" up --build -d

printf '\n=== 2. Wait for nginx -> Spring Boot -> MySQL ===\n'
READY=0
for ((attempt=1; attempt<=45; attempt++)); do
  if "${DC[@]}" exec -T web wget -qO- http://127.0.0.1/api/employees > "$TMP/employees.json" 2>/dev/null && \
     "${DC[@]}" exec -T web wget -qO- http://127.0.0.1/api/seats > "$TMP/seats.json" 2>/dev/null; then
    READY=1
    break
  fi
  sleep 2
done
if [[ "$READY" != 1 ]]; then
  echo 'FAIL: Web/API did not become ready.' >&2
  exit 1
fi
python3 - "$TMP/employees.json" "$TMP/seats.json" <<'PY'
import json, sys
from pathlib import Path
employees = json.loads(Path(sys.argv[1]).read_text())
seats = json.loads(Path(sys.argv[2]).read_text())
assert len(employees) == 8, f'Expected 8 employees, got {len(employees)}'
assert len(seats) == 16, f'Expected 16 seats, got {len(seats)}'
names = {e['employeeId']: e['name'] for e in employees}
assert names.get('12006') == '王小明', f'Unexpected Chinese employee name: {names.get("12006")!r}'
print('PASS: 8 employees, 16 seats; Chinese name 王小明 displays correctly via Nginx API')
PY

printf '\n=== 3. Verify all four procedures and access modes in FRESH DB ===\n'
DB_RESULT="$(db_sql <<'SQL'
SELECT CONCAT('tables=', COUNT(*)) FROM information_schema.TABLES WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME IN ('Employee','SeatingChart','SeatChangeLog');
SELECT CONCAT(ROUTINE_NAME, '=', SQL_DATA_ACCESS)
FROM information_schema.ROUTINES
WHERE ROUTINE_SCHEMA=DATABASE() AND ROUTINE_TYPE='PROCEDURE'
ORDER BY ROUTINE_NAME;
SQL
)"
printf '%s\n' "$DB_RESULT"
for expected in \
  'tables=3' \
  'sp_assign_seat=MODIFIES SQL DATA' \
  'sp_clear_seat=MODIFIES SQL DATA' \
  'sp_get_employees=READS SQL DATA' \
  'sp_get_seats=READS SQL DATA'; do
  if ! printf '%s\n' "$DB_RESULT" | grep -Fqx "$expected"; then
    printf 'FAIL: Missing expected fresh-DB result: %s\n' "$expected" >&2
    exit 1
  fi
done
printf 'PASS: FRESH DB initialized all tables and procedures with expected access modes\n'

printf '\n=== 4. Backend unit tests in isolated Compose ===\n'
"${DC[@]}" build api-test
"${DC[@]}" run --rm --no-deps api-test
printf '\nPASS: Unit tests completed with exit code 0\n'
