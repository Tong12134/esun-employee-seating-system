# 員工座位系統 — v6 驗收測試

> 使用本專案虛構資料測試。座位可能已在先前操作中更動，請以當前 API／DB 結果挑選測試員工與空位。所有會影響座位的 API 手動操作建議先在隔離環境執行。

## A. Vue 操作與畫面

- [ ] 開啟 `http://localhost:8088`：顯示 4 樓、每樓 4 個座位。空位灰色、已佔用紅色且有五碼員編。
- [ ] 選「尚未安排座位」員工：自動顯示**所有樓層**。
- [ ] 選已有座位的員工：自動定位到原樓層／原座位，紅色座位有金色外框。
- [ ] **無待送出草稿時**，即使目前已選某位員工，也能直接點其他紅色座位，切換為該座位的員工。
- [ ] 點灰色空位：變為綠色待指派，尚未呼叫儲存 API；點綠色座位可撤銷該筆預覽。
- [ ] **換位預覽（ASSIGN）**：點回自己紅色原座位可撤銷換位；點其他人的紅色座位不得切換。
- [ ] **待清除（CLEAR）**：點紅色原座位**不得**撤銷；僅下方「取消」可放棄清除，送出前需二次確認。
- [ ] 有未送出草稿時切換員工：出現確認對話框，選擇不放棄時保留原員工及草稿。
- [ ] 跨樓層換位：同時看到**原樓層**與**目標樓層**，原座位紅色／金框，新座位綠色。
- [ ] 待送出區可見完整異動說明；成功後顯示員編、姓名、原座位及新座位（或清除位置）。
- [ ] 座位更新成功後重新整理仍顯示正確資料；不應只停留在 Vue 的暫存狀態。
- [ ] 在桌面瀏覽器 100% 縮放與手機寬度下，選單及座位卡片均可正常使用。

## B. REST API

```bash
curl -i http://localhost:8080/api/employees
curl -i http://localhost:8080/api/seats
curl -i 'http://localhost:8080/api/seats?floor=3'

# 非五碼員編，應 HTTP 400
curl -i -X POST http://localhost:8080/api/seating/changes \
  -H 'Content-Type: application/json' \
  -d '{"action":"ASSIGN","employeeId":"1234","seatSeq":101}'

# SQL Injection 風格字串，應 HTTP 400，不得改變 DB
curl -i -X POST http://localhost:8080/api/seating/changes \
  -H 'Content-Type: application/json' \
  -d '{"action":"ASSIGN","employeeId":"12006\u0027 OR 1=1 --","seatSeq":101}'
```

- [ ] GET `/api/employees`、`/api/seats` HTTP 200。
- [ ] 非五碼員編、HTML／SQL Injection 字串被拒絕（400）。
- [ ] 為不同員工指派已佔用座位：應 HTTP 409；原本指派不可被覆蓋。
- [ ] 選不存在的員工：按目前 API 規格回傳 404，不洩漏資料庫內部錯誤。

## C. 資料庫與交易

```bash
bash scripts/verify-backend.sh
bash scripts/run-transaction-it.sh
```

- [ ] `Employee` 8 筆、`SeatingChart` 16 筆、4 支 Procedure；需區分測試資料是否已被人工修改。
- [ ] `sp_get_employees`、`sp_get_seats` 為 `READS SQL DATA`。
- [ ] `sp_assign_seat`、`sp_clear_seat` 為 `MODIFIES SQL DATA`。
- [ ] `verify-backend.sh` 不含 FAIL（手動 SQL Rollback 兩表回復）。
- [ ] `SeatingTransactionIT` 真實整合測試 **4/4 通過**，成功指派／指派失敗／換位失敗／清除失敗。
- [ ] 保留 `@Transactional` 在寫入 Service 方法，Stored Procedure 不自行 COMMIT。

## D. 新環境重建與 GitHub

```bash
bash scripts/preflight-release.sh
bash scripts/clean-room-check.sh
```

- [ ] SQL 初始化檔在**全新**測試 DB 成功執行，繁體中文姓名正確。
- [ ] 從空白測試環境經 Nginx 請求 `/api/employees`、`/api/seats` 都成功。
- [ ] 全新測試環境後端單元測試通過。
- [ ] Git 不追蹤 `.env`、招募 PDF、真實員工資料、`target`、`dist` 或 `node_modules`。
- [ ] README 操作步驟已親自重現；GitHub Repository 是 Private，且審查人員已獲可存取權限。

## 安全與限制說明

SQL Injection／XSS 的基本輸入測試只能確認部分常見攻擊路徑被阻擋，不等於完整滲透測試。本專案未實作登入與 RBAC，不適合直接對外提供真實員工資料。
