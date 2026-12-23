# Employee Seating Management System

員工座位安排系統：協助人資依樓層檢視座位、安排／更換／清除員工座位，透過前端預覽與明確提交避免誤操作。

> 此專案為實作／展示用途，使用虛構員工資料。沒有登入、角色權限等正式內部系統所需機制。

## 功能摘要

- 依樓層顯示座位：灰色為空位、紅色為已佔用（含五碼員編）、綠色為待指派；選定員工的原座位以金色外框標示。
- 透過員工下拉選單，或直接點選紅色座位，選取目前要管理的員工。
- 未安排座位的員工預設顯示所有樓層；已有座位的員工自動定位原座位。
- 選取空位後僅在前端暫存變更，按「確認送出變更」才會寫入資料庫。換位期間可點回原座位取消換位預覽。
- 清除座位為獨立操作，須送出並二次確認；待清除時需按「取消」才能放棄草稿。
- 跨樓層換位時可同時顯示原樓層與目標樓層，確認送出後顯示具體成功訊息。

## 技術架構

```mermaid
flowchart TD
  U[使用者瀏覽器] --> W[Nginx / Vue 3]
  W -->|HTTP /api| C[Spring Boot / Tomcat]
  C --> S[SeatingService - Transaction]
  S --> R[SeatingRepository - SimpleJdbcCall]
  R --> P[MySQL 8.4 Stored Procedures]
  P --> E[(Employee)]
  P --> T[(SeatingChart)]
  P --> L[(SeatChangeLog)]
```

| 層次 | 技術與責任 |
| --- | --- |
| Web Server / 前端 | Nginx、Vue 3、Vite：顯示座位並管理未提交的預覽狀態 |
| Application Server | Java 21、Spring Boot、內嵌 Tomcat：API、輸入驗證、業務邏輯、交易控制 |
| 資料庫 | MySQL 8.4：約束、Stored Procedures、測試資料、異動日誌 |
| 建置與測試 | Docker Compose、Maven、JUnit、Mockito、獨立 MySQL 交易整合測試 |

後端以 Controller → Service → Repository 分層，`common/` 和 `dto/` 負責錯誤處理與資料傳輸。`Employee.FLOOR_SEAT_SEQ` 為可空外鍵並設有唯一性限制，確保一個座位不會同時指派給兩位員工。座位異動與 `SeatChangeLog` 的寫入由 `@Transactional` 一起提交或回滾。

## 執行需求

- Docker Desktop（含 Docker Compose v2）
- Git（供版本控制）
- Python 3（執行乾淨環境驗收與部分靜態檢查）
- **不需要**在主機另外安裝 MySQL、Maven 或 Spring Boot。需要獨立修改程式時，建議使用 VS Code。

## 從 GitHub Clone 後啟動

### 1. 下載專案

```bash
git clone https://github.com/Tong12134/esun-employee-seating-system.git
cd esun-employee-seating-system
```

### 2. 設定環境變數

複製環境變數範例檔案：

```bash
cp .env.example .env
```

開啟 `.env`，設定**自己的本機測試密碼**：

```env
MYSQL_ROOT_PASSWORD=your_root_password
MYSQL_PASSWORD=your_database_password
```

### 3. 啟動系統

請先安裝並啟動 Docker Desktop。
於專案根目錄執行：

```bash
docker compose up --build -d
docker compose ps
```
確認 db、api、web 三個服務均已正常啟動。

### 4. 開啟系統

- 前端：<http://localhost:8088>
- 後端員工 API：<http://localhost:8080/api/employees>
- 後端座位 API：<http://localhost:8080/api/seats>
- 本機 MySQL 連接埠：`127.0.0.1:3307`，資料庫 `seating_db`

**首次建立資料庫時**，MySQL 依檔名順序執行 `DB/01_schema.sql`、`DB/02_sample_data.sql`、`DB/03_procedures.sql`。測試資料包含 8 位虛構員工、4 個樓層共 16 個座位。

> MySQL 初始化腳本只會在**空白資料目錄第一次啟動**時執行。更改 SQL 檔案不會自動更新已存在的資料庫。

如需驗證完整初始化流程，請使用專案提供的獨立乾淨環境驗收腳本：
```bash
bash scripts/clean-room-check.sh
```

不要為此直接刪除開發中的 MySQL Volume。

### 5. 關閉系統

```bash
docker compose down
```

注意： 若執行 docker compose down -v，將一併移除 Compose 管理的資料 Volume，請確認不需要保留資料後再使用。

### 6. 查看服務狀態與日誌

如需確認容器運行狀態：

```bash
docker compose ps
```

如需查看各服務日誌：

```bash
docker compose logs --tail=150 db api web
```


## API

| Method | Endpoint | 說明 |
| --- | --- | --- |
| GET | `/api/employees` | 員工清單（五碼員編／姓名／目前座位） |
| GET | `/api/seats` | 所有樓層座位 |
| GET | `/api/seats?floor=2` | 指定樓層座位 |
| POST | `/api/seating/changes` | 安排、換位、清除 |

座位安排／換位請求：

```json
{"action":"ASSIGN","employeeId":"18234","seatSeq":102}
```

清除請求：

```json
{"action":"CLEAR","employeeId":"18234"}
```

成功回傳 HTTP `204 No Content`；無效輸入回傳 `400`，不存在的員工／座位依對應錯誤回傳 `404`，座位衝突回傳 `409`。讀取查詢、資料更新均透過 Stored Procedure。


## 測試與驗收

請先確認 Docker Desktop 已啟動，並已建立 `.env`。以下指令均於專案根目錄執行。

| 測試項目 | 執行指令 | 驗證內容 |
|---|---|---|
| 後端單元測試 | `docker compose run --rm --no-deps api-test` | Service 業務邏輯 |
| 資料庫與 API 驗證 | `bash scripts/verify-backend.sh` | DB、Stored Procedures、GET API、輸入驗證及 SQL Rollback |
| Transaction 整合測試 | `bash scripts/run-transaction-it.sh` | 4 項真實 MySQL 交易與回滾測試 |
| 乾淨環境重建 | `bash scripts/clean-room-check.sh` | 全新 DB 初始化、Web/API 建置、GET API 及單元測試 |
| 提交前檢查 | `bash scripts/preflight-release.sh` | 必要檔案、SQL 宣告及基本版控安全檢查 |

執行 `verify-backend.sh` 前，須先啟動一般開發環境：

```bash
docker compose up --build -d
```

其餘測試可獨立執行。API 驗證需使用 `curl`，乾淨環境測試需安裝 Python 3。

Transaction 整合測試使用獨立 MySQL，透過測試用 Trigger 模擬日誌寫入失敗，確認座位異動與日誌寫入能一併回滾。

乾淨環境測試使用獨立 Docker Compose 專案與暫存資料庫，不影響一般開發資料。前端操作、座位異動及 API 異常情境另依 [TEST_CASES.md](TEST_CASES.md) 手動驗收。


**測試紀錄（開發環境，2026-12-23）：** 
- 後端功能驗收：11 項通過，0 項失敗。
- Spring Boot Transaction 整合測試：4 項通過，0 項失敗，`BUILD SUCCESS`。
- 整合測試涵蓋正常座位指派，以及指派、換位、清除失敗時的 Transaction Rollback。
上述結果為本機測試環境的執行紀錄；全新環境仍可透過提供的驗收腳本重新驗證。


## 專案結構

```text
DB/                         01_schema.sql、02_sample_data.sql、03_procedures.sql
backend/                    Spring Boot 原始碼、pom.xml、單元與整合測試
frontend/                   Vue 3 元件、API 客戶端、樣式、Vite 設定
nginx/                      靜態檔與 /api 反向代理
scripts/                    驗收、整合測試與提交前檢查
compose.yaml                一般開發環境
compose.integration.yaml    獨立交易整合測試環境
compose.smoke.yaml          全新環境可重建驗收
.env.example                不含真實密碼的設定範例
TEST_CASES.md               前端操作與 REST API 驗收案例
docs/                       設計說明、SQL 同步、GitHub 指南與交件清單
.github/workflows/ci.yml    CI 編譯與單元測試
```


## 使用限制與安全性

- 後端使用 JDBC 參數化呼叫與資料驗證，避免由員編組合 SQL；前端使用 Vue 文字插值顯示姓名，避免不可信 HTML 直接執行。
- 目前未包含登入與 HR 權限管理、完整稽核與正式營運所需的安全措施，因此僅適合本機展示與實作練習。
- 本專案使用虛構測試資料，僅供技術實作評估。原始招募文件、真實員工資料、資料庫密碼及機密資訊不納入版本控制