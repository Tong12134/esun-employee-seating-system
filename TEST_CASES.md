# 員工座位安排系統 — 功能驗收測試

> 本文件使用虛構員工資料進行驗收。測試前請確認 Docker Desktop 已啟動，並透過 `docker compose up --build -d` 啟動一般測試環境。
>
> 部分測試會實際修改 Employee 與 SeatChangeLog，建議使用從 GitHub 全新 Clone 的可拋棄測試環境，避免影響需要保留的開發資料。
>
> 以下 REST API 測試以初始資料為前提。若資料已被修改，請先透過 GET API 確認員工及座位狀態，再選擇適合的測試資料。
>
> `clean-room-check.sh` 使用不發布主機連接埠的隔離容器，無法直接使用本文件的 `localhost:8080` 指令進行手動操作測試。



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

先啟動測試環境：

```bash
docker compose up --build -d
```

### 讀取與輸入驗證

```bash
# GET API：預期 200
curl -i http://localhost:8080/api/employees
curl -i http://localhost:8080/api/seats
curl -i 'http://localhost:8080/api/seats?floor=3'

# 非法員編：預期 400
curl -i -X POST http://localhost:8080/api/seating/changes \
  -H 'Content-Type: application/json' \
  -d '{"action":"ASSIGN","employeeId":"1234","seatSeq":101}'

# SQL Injection 風格字串：預期 400
curl -i -X POST http://localhost:8080/api/seating/changes \
  -H 'Content-Type: application/json' \
  -d '{"action":"ASSIGN","employeeId":"12006\u0027 OR 1=1 --","seatSeq":101}'

# HTML 類型非法輸入：預期 400
curl -i -X POST http://localhost:8080/api/seating/changes \
  -H 'Content-Type: application/json' \
  -d '{"action":"CLEAR","employeeId":"<script>"}'
```

### 座位異動測試

以下使用全新初始化的虛構資料：員工 `18234`、`19001` 尚未安排座位，`101`、`201` 為空位。

**注意：POST 會修改資料庫，請於可拋棄的測試環境依序執行。**

```bash
API=http://localhost:8080/api/seating/changes

# 1. 指派座位：204
curl -i -X POST "$API" -H 'Content-Type: application/json' \
  -d '{"action":"ASSIGN","employeeId":"18234","seatSeq":101}'

# 2. 跨樓層換位：204
curl -i -X POST "$API" -H 'Content-Type: application/json' \
  -d '{"action":"ASSIGN","employeeId":"18234","seatSeq":201}'

# 3. 座位衝突：409
curl -i -X POST "$API" -H 'Content-Type: application/json' \
  -d '{"action":"ASSIGN","employeeId":"19001","seatSeq":201}'

# 4. 不存在的員工：404
curl -i -X POST "$API" -H 'Content-Type: application/json' \
  -d '{"action":"ASSIGN","employeeId":"99999","seatSeq":101}'

# 5. 清除座位：204
curl -i -X POST "$API" -H 'Content-Type: application/json' \
  -d '{"action":"CLEAR","employeeId":"18234"}'
```

| 測試情境 | 預期 HTTP | 驗證重點 |
|---|---|---|
| GET 員工／座位 | 200 | 初始 8 位員工、16 個座位 |
| 非法輸入 | 400 | 請求遭拒絕，資料不變 |
| 指派座位 | 204 | 18234 取得座位 101 |
| 跨樓層換位 | 204 | 101 釋出，201 被占用 |
| 座位衝突 | 409 | 不得覆蓋原座位 |
| 不存在員工 | 404 | 資料不變 |
| 清除座位 | 204 | 18234 恢復未安排 |

最後確認資料：

```bash
curl -sS http://localhost:8080/api/employees | python3 -m json.tool
curl -sS http://localhost:8080/api/seats | python3 -m json.tool
```

確認員工 `18234`、`19001` 均未安排座位，`101`、`201` 均為空位。座位會恢復，但異動日誌仍保留測試紀錄。

以上為功能與基本輸入驗證，不代表完整安全滲透測試。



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
- [ ] Git 不追蹤 `.env`、真實員工資料、`target`、`dist` 或 `node_modules`。
- [ ] 已依 README 從 GitHub Clone 專案，確認可以重新建置與啟動。

## 安全與限制說明

SQL Injection／XSS 的基本輸入測試只能確認部分常見攻擊路徑被阻擋，不等於完整滲透測試。本專案未實作登入與 RBAC，不適合直接對外提供真實員工資料。
