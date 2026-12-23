#!/usr/bin/env bash
# Run from the project root (next to compose.yaml). Works on macOS bash 3.2+.
# Validates REST reads, invalid input, stored procedures, SQL rollback, and Git hygiene.
# Changes to Employee and SeatChangeLog are contained in one transaction and ROLLED BACK.
set -euo pipefail

if [[ ! -f compose.yaml ]]; then
  echo 'ERROR: 請先 cd 到含 compose.yaml 的專案根目錄再執行。' >&2
  exit 2
fi
if ! command -v docker >/dev/null || ! command -v curl >/dev/null; then
  echo 'ERROR: 需要 Docker Desktop 與 curl。' >&2
  exit 2
fi
SQL_FILE="${1:-scripts/transaction-rollback.sql}"
if [[ ! -r "$SQL_FILE" ]]; then
  echo "ERROR: 找不到 $SQL_FILE；請先把更新包中的 scripts/ 複製到專案。" >&2
  exit 2
fi
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
PASS=0
FAIL=0
pass() { PASS=$((PASS+1)); printf 'PASS %s\n' "$1"; }
fail() { FAIL=$((FAIL+1)); printf 'FAIL %s\n' "$1"; }

# The DB credentials are read inside the db container, NOT echoed on the host.
db_sql() {
  docker compose exec -T db sh -c \
    'exec mysql --default-character-set=utf8mb4 -u"$MYSQL_USER" -p"$MYSQL_PASSWORD" "$MYSQL_DATABASE" --batch --raw --skip-column-names'
}

printf '\n=== 1. DB tables & procedures ===\n'
if tables="$(db_sql <<'SQL'
SELECT CONCAT('employees=', COUNT(*)) FROM Employee;
SELECT CONCAT('seats=', COUNT(*)) FROM SeatingChart;
SELECT CONCAT('procedures=', COUNT(*)) FROM information_schema.ROUTINES
WHERE ROUTINE_SCHEMA=DATABASE() AND ROUTINE_NAME IN
('sp_get_employees','sp_get_seats','sp_assign_seat','sp_clear_seat');
SQL
)"; then
  printf '%s\n' "$tables"
  if printf '%s\n' "$tables" | grep -q '^procedures=4$'; then pass '4 支 Stored Procedure 均存在'; else fail 'Stored Procedure 不齊全'; fi
else
  fail '無法讀取資料表或 Procedure'
fi

if procs="$(db_sql <<'SQL'
SELECT CONCAT(ROUTINE_NAME, '=', SQL_DATA_ACCESS)
FROM information_schema.ROUTINES
WHERE ROUTINE_SCHEMA=DATABASE() AND ROUTINE_TYPE='PROCEDURE'
ORDER BY ROUTINE_NAME;
SQL
)"; then
  printf '%s\n' "$procs"
  if printf '%s\n' "$procs" | grep -q '^sp_get_employees=READS SQL DATA$' && \
     printf '%s\n' "$procs" | grep -q '^sp_get_seats=READS SQL DATA$'; then
    pass '查詢程序正確宣告 READS SQL DATA'
  else
    fail '查詢程序尚未全部宣告 READS SQL DATA（見 README 修正方式）'
  fi
fi

printf '\n=== 2. HTTP REST API ===\n'
check_http() {
  local expected="$1" name="$2"
  shift 2
  local code
  if code="$(curl -sS -o "$TMP/http_body" -w '%{http_code}' "$@")"; then
    if [[ "$code" == "$expected" ]]; then
      pass "${name}（HTTP ${code}）"
    else
      fail "${name}（預期 ${expected}，實際 ${code}；回應：$(cat "$TMP/http_body")）"
    fi
  else
    fail "${name}（curl 連線失敗）"
  fi
}
check_http 200 '員工清單' http://localhost:8080/api/employees
check_http 200 '座位清單' http://localhost:8080/api/seats
check_http 400 '長度錯誤的員編被拒絕' -X POST http://localhost:8080/api/seating/changes \
  -H 'Content-Type: application/json' -d '{"action":"ASSIGN","employeeId":"1234","seatSeq":101}'
check_http 400 '疑似 SQL Injection 的員編被拒絕' -X POST http://localhost:8080/api/seating/changes \
  -H 'Content-Type: application/json' -d '{"action":"ASSIGN","employeeId":"12006\u0027 OR 1=1 --","seatSeq":101}'
check_http 400 'HTML 注入字串不能作為員編' -X POST http://localhost:8080/api/seating/changes \
  -H 'Content-Type: application/json' -d '{"action":"CLEAR","employeeId":"<script>"}'

printf '\n=== 3. Rollback: Employee + SeatChangeLog ===\n'
# The SQL file issues ROLLBACK; even if the call fails unexpectedly, connection close rolls back.
if rollback_output="$(db_sql < "$SQL_FILE")"; then
  printf '%s\n' "$rollback_output"
  for tag in CHECK_TEMP_EMPLOYEE CHECK_TEMP_LOG CHECK_ROLLBACK_EMPLOYEE CHECK_ROLLBACK_LOG; do
    if printf '%s\n' "$rollback_output" | grep -q "^${tag}=PASS$"; then
      pass "$tag"
    else
      fail "$tag"
    fi
  done
else
  fail 'Rollback 測試 SQL 執行失敗（請檢查是否至少有一位員工及一個空位）'
fi

printf '\n=== 4. Git 交件檢查 ===\n'
if command -v git >/dev/null && git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  if git ls-files | grep -E '(^|/)\.env$|(^|/)node_modules/|(^|/)target/|(^|/)dist/|\.pdf$' > "$TMP/badpaths"; then
    fail 'Git 已追蹤不應上傳的檔案：'
    cat "$TMP/badpaths"
  else
    pass '未追蹤 .env / node_modules / target / dist / PDF'
  fi
  printf '\n目前未提交變更：\n'
  git status --short
  printf '\nGit remote（請確認私有 Repository 與授權）：\n'
  git remote -v
else
  echo '尚未初始化 Git Repository，無法檢查推送狀態。'
fi

printf '\n=== 結果：PASS %s / FAIL %s ===\n' "$PASS" "$FAIL"
printf '%s\n' '注意：SQL 回滾測試證明資料庫交易可回復；不等同於模擬 Spring Service 中途拋例外的完整整合測試。'
if [[ "$FAIL" -gt 0 ]]; then exit 1; fi
