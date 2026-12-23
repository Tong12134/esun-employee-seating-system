#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
COMPOSE=(docker compose -p seating-tx-it -f compose.integration.yaml)

cleanup() {
  # 僅移除獨立的 seating-tx-it 測試專案；不接觸目前運行的 db/api/web。
  "${COMPOSE[@]}" down --remove-orphans --volumes >/dev/null || true
}
trap cleanup EXIT

printf '\n=== Spring Boot + MySQL Transaction Integration Tests ===\n'
printf '使用隔離的 MySQL 容器，不會對原本的開發資料庫執行 UPDATE。\n\n'
"${COMPOSE[@]}" up --build --abort-on-container-exit --exit-code-from integration-test
