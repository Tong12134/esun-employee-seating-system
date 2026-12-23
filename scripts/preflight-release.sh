#!/usr/bin/env bash
# Static preflight. Read-only checks: DOES NOT modify Git or Docker state.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
PASS=0
FAIL=0
WARN=0
pass() { PASS=$((PASS+1)); printf 'PASS %s\n' "$1"; }
fail() { FAIL=$((FAIL+1)); printf 'FAIL %s\n' "$1"; }
warn() { WARN=$((WARN+1)); printf 'WARN %s\n' "$1"; }

printf '\n=== A. Required files ===\n'
required=(
  README.md TEST_CASES.md .gitignore .env.example
  compose.yaml compose.integration.yaml compose.smoke.yaml
  DB/01_schema.sql DB/02_sample_data.sql DB/03_procedures.sql
  backend/pom.xml frontend/package.json frontend/src/App.vue
  frontend/src/components/SeatGrid.vue
  scripts/verify-backend.sh scripts/transaction-rollback.sql
  scripts/run-transaction-it.sh scripts/clean-room-check.sh
  backend/src/test/java/dev/example/seating/integration/SeatingTransactionIT.java
  .github/workflows/ci.yml
)
for f in "${required[@]}"; do
  if [[ -f "$f" ]]; then pass "$f"; else fail "Missing $f"; fi
done

printf '\n=== B. SQL and UI source version ===\n'
if [[ -f DB/03_procedures.sql ]]; then
  if command -v python3 >/dev/null; then
    if python3 - <<'PY'
import re
from pathlib import Path
s = Path('DB/03_procedures.sql').read_text(encoding='utf-8')
expected = {
  'sp_get_employees': 'READS SQL DATA',
  'sp_get_seats': 'READS SQL DATA',
  'sp_assign_seat': 'MODIFIES SQL DATA',
  'sp_clear_seat': 'MODIFIES SQL DATA',
}
problems = []
for name, mode in expected.items():
    # Signature may contain nested parentheses, e.g. CHAR(5).
    # Take only the portion of this procedure preceding its own BEGIN.
    m = re.search(rf'CREATE\s+PROCEDURE\s+{name}\s*\((.*?)\)\s*(.*?)\bBEGIN\b',
                  s, re.IGNORECASE | re.DOTALL)
    if not m or not re.search(rf'\b{mode}\b', m.group(2), re.IGNORECASE):
        problems.append(f'{name} needs {mode}')
for problem in problems:
    print(problem)
raise SystemExit(bool(problems))
PY
    then pass 'DB/03_procedures.sql has 2 READS + 2 MODIFIES declarations'
    else fail 'SQL Procedure declarations differ from expected (see docs/SQL_SYNC.md)'; fi
  else
    warn 'Python3 unavailable; skip SQL declaration checks'
  fi
fi
if [[ -f DB/02_sample_data.sql ]]; then
  if grep -Eiq '^[[:space:]]*SET[[:space:]]+NAMES[[:space:]]+utf8mb4' DB/02_sample_data.sql; then
    pass 'Sample data import declares utf8mb4'
  else
    warn 'Add SET NAMES utf8mb4 to DB/02_sample_data.sql and verify Chinese names in clean DB'
  fi
fi
if [[ -f frontend/src/App.vue ]] && [[ -f frontend/src/components/SeatGrid.vue ]]; then
  if grep -Fq 'onOccupiedSeatClick' frontend/src/App.vue && \
     grep -Fq "pending.value.action === 'ASSIGN'" frontend/src/App.vue && \
     grep -Fq "props.pending.action === 'CLEAR'" frontend/src/components/SeatGrid.vue; then
    pass 'Vue seat handling markers match v6 behavior (static check only)'
  else
    warn 'Vue code markers differ; compare with v6 UI behavior in TEST_CASES.md'
  fi
fi
if [[ -f compose.integration.yaml ]]; then
  if grep -Eq 'skip-log-bin|log-bin-trust-function-creators' compose.integration.yaml; then
    pass 'Integration MySQL is configured to permit test Trigger creation'
  else
    warn 'compose.integration.yaml may need db-it command: ["--skip-log-bin"] (prior MySQL error 1419)'
  fi
fi

printf '\n=== C. Git and confidentiality ===\n'
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  tracked="$(git ls-files)"
  bad="$(printf '%s\n' "$tracked" | grep -E '(^|/)\.env($|\.)|(^|/)node_modules/|(^|/)target/|(^|/)dist/|\.(pdf|pem|key)$' | grep -vE '(^|/)\.env\.example$' || true)"
  if [[ -n "$bad" ]]; then
    fail 'Git tracks confidential/build paths:'
    printf '%s\n' "$bad"
  else
    pass 'No known confidential/build paths tracked'
  fi
  printf '\nGit status (review before committing):\n'
  git status --short
  if git remote get-url origin >/dev/null 2>&1; then
    pass 'Git origin remote exists (check private visibility on GitHub separately)'
    git remote -v
  else
    warn 'Git remote origin has not been configured'
  fi
else
  warn 'Git has not been initialized; configure private repository after reviewing files'
fi

printf '\n=== Summary: PASS %s / WARN %s / FAIL %s ===\n' "$PASS" "$WARN" "$FAIL"
if [[ "$FAIL" -gt 0 ]]; then exit 1; fi
