# 設計思路與技術解釋（中文）

## 0. 如何閱讀與使用

這是一份可自行改寫、驗證的**學習參考範例**。不要只背程式碼，至少可以親自回答：「為什麼採用這個資料模型？資料錯亂如何避免？Stored Procedure 與 Transaction 各管什麼？前端綠色代表什麼？」

## 1. 把需求拆成資料、流程、限制三類

**資料**：座位一定屬於某一樓層，座位可能沒有員工；員工可能沒有座位，最多一個座位。

**流程**：開頁讀取資料 → 選擇員工 → 點空位 → 顯示待選（不改 DB）→ 點送出 → 呼叫 API → Stored Procedure 更新資料庫 → 重新讀取最新狀態。點已佔用座位則產生 CLEAR 草稿。

**限制**：必須 Vue、Spring Boot、RESTful API、Maven、Stored Procedure、資料庫 DDL/DML、Transaction、防 SQL Injection/XSS，三層架構。

這樣分法的好處是先確保每個需求都有明確的實現位置，而不是先畫畫面再補邏輯。

## 2. 為什麼是三張資料表？

```
SeatingChart (座位主檔)
  FLOOR_SEAT_SEQ PK
  FLOOR_NO + SEAT_NO UNIQUE

Employee (員工主檔)
  EMP_ID PK
  FLOOR_SEAT_SEQ NULLABLE FK -> SeatingChart
  FLOOR_SEAT_SEQ UNIQUE

SeatChangeLog (座位異動紀錄)
  ID PK
  EMP_ID FK -> Employee
  OLD_SEAT_SEQ / NEW_SEAT_SEQ
  ACTION_TYPE / CHANGED_AT
```

題目已有 Employee.FLOOR_SEAT_SEQ 這個欄位，所以延用它，而不是額外再建 Assignment 關聯表，避免兩份「目前座位」資料不一致。

- `Employee.FLOOR_SEAT_SEQ` 可為 `NULL`，表示未安排座位。
- `UNIQUE (FLOOR_SEAT_SEQ)`：一個座位最多一位員工。MySQL 的 UNIQUE 欄位允許多個 `NULL`，所以多個員工可以「無座位」。
- `FOREIGN KEY`：不能把員工分配到不存在的座位。
- `UNIQUE(FLOOR_NO, SEAT_NO)`：同一樓層不能有兩個一樣的座號。
- `SeatChangeLog`：呈現完整異動歷程，且明確產生同時更動兩個資料表的 Transaction 情境。

另一種設計是 `SeatAssignment` 表，但與題目指定欄位重疊；兩天時間以簡潔一致為優先。

## 3. Stored Procedure 負責什麼？

4 支程序：`sp_get_employees()`、`sp_get_seats(floor)`、`sp_assign_seat(empId, seatSeq)`、`sp_clear_seat(empId)`。

- 讀取也用 SP，確保資料存取完全符合指定方法。
- 寫入 SP 在資料庫執行員工存在檢查、座位存在檢查、上鎖、資料更動和日誌寫入。
- 特別使用 `SELECT ... FOR UPDATE`：平行指派同一座位時，先對座位列上鎖，另一個交易必須等待再檢查。
- `UNIQUE` 仍是最後一道防線；不要只相信「if 空位」的程式判斷，因為兩個請求可能同時看見空位。

MySQL `SIGNAL SQLSTATE '45000'` 可主動拋出業務錯誤，例如 `SEAT_OCCUPIED`。Spring GlobalExceptionHandler 將已知業務錯誤轉成 HTTP 409；不把資料庫內部 SQL 與錯誤堆疊回傳前端。

### 為什麼不在 Stored Procedure 自行 COMMIT？

`@Transactional` 開始 Spring 的 JDBC 交易，呼叫 SP 時必須使用同一個 DataSource/Connection，故 SP 內 UPDATE 和 INSERT 都受同一交易保護。

若把 `COMMIT` 放在 SP 內，Java 層可能無法完整控制回滾。例如 Employee 已更新、SeatChangeLog 插入失敗，資料就會不一致。這份設計把交易邊界放在 Service，Stored Procedure 不發出 `COMMIT` / `ROLLBACK`。

## 4. 為什麼 Controller / Service / Repository 分層？

- `SeatingController`：路由、HTTP 請求解析、輸入驗證、回傳 status code；不寫 SQL。
- `SeatingService`：業務規則與 `@Transactional` 交易邊界，不管 HTTP 也不寫 SQL。
- `SeatingRepository`：唯一會呼叫 SP 的 Java 類別；若日後換 Oracle、改參數，只需主要調整這裡與 DB SQL。
- `dto` / `common`：API 契約與共用錯誤回應，不將資料表欄位結構直接暴露成 ORM Entity。

為何用 Spring JDBC 而非 JPA？本題強制 **Stored Procedure**；JPA 的 ORM/Entity 管理是可以用，但在單純 SP 呼叫情境下會額外增加複雜度。`SimpleJdbcCall` 能明確指定 SP 與參數，程式較短也容易講解。

## 5. REST API 為什麼這樣設計？

- `GET /api/employees` / `GET /api/seats`：不修改資料，適合 GET。
- `GET /api/seats?floor=2`：以查詢參數過濾樓層。
- `POST /api/seating/changes`：一個明確的座位異動命令（ASSIGN/CLEAR），並記錄日誌，POST 表示有副作用的命令操作。
- `204 No Content`：操作成功，不需回傳最新整張座位圖；前端再 GET 最新資料，避免依賴過期的前端狀態。
- `400`：不合法請求；`404`：員工/座位不存在；`409`：衝突（座位已被佔用、員工無座位卻要求清除）；`500`：未知 DB 錯誤。

這是便於兩天內完成的 REST 風格設計。另可用 PUT `/api/employees/{empId}/seat` 與 DELETE 表現，但本範例用一個變更入口方便寫入稽核日誌。

## 6. 為什麼 Vue 要有 pending（草稿）？

題目說「選員工 → 點空位變請選擇顏色 → 按送出才寫入資料庫」，因此不能讓點擊當下就直接呼叫 POST。

使用 `pending`：

```js
{ action: 'ASSIGN', employeeId: '18234', seatSeq: 102 }
```

資料庫給的是 `seats`（真實狀態），`displayedSeats` 是以 `seats + pending` 計算出的畫面狀態。

- 沒按送出，重新整理就丟掉 pending，因此不會污染資料庫。
- 已有座位的人改選新座位，畫面先把舊座位「假設」空出、目標座位顯示綠色。真正能不能移動以後端檢查為準。
- 已佔用的座位點下去會轉成 CLEAR 草稿，按送出才清除。
- 送出成功，重新 GET DB，因為別的使用者可能同時修改座位。

這份範例一次只有一個 `pending`，避免兩天內還要處理「多位員工互換座位、鏈式搬移」的批次複雜度。題目沒有要求一次送多筆，選擇可驗證的最小完整功能。

## 7. SQL Injection / XSS 怎麼防？

**SQL Injection**：後端不是把使用者輸入直接字串拼接成 `CALL sp_...('${empId}')`，而是透過 JDBC `SqlParameter` + `MapSqlParameterSource` 綁定參數。Stored Procedure 也無任何把參數拼成動態 SQL 的片段。

**XSS**：Vue 模板用 `{{ employee.name }}` 進行 HTML escaping，不使用 `v-html` / `innerHTML` 顯示 DB 或使用者資料；Java 輸入 DTO 加上員編五碼格式驗證；API 不直接回應不可信資料庫錯誤字串。

要進入正式公司內網仍需登入、授權、CSRF 策略、HTTPS、稽核、資安掃描與權限管控；不應把此練習視為可直接營運的正式 HR 系統。

## 8. 三層式部署為什麼加 Nginx？

三層構成：

```
Browser → Nginx(Web Server; port 8088) → Spring Boot + Tomcat(Application; port 8080) → MySQL(DB; port 3306)
```

Nginx 發送 Vue 編譯產物，並把 `/api` 轉交 Spring Boot；瀏覽器和 API 同源，故不必依賴開放式 CORS 設定。Docker Compose 一次拉起三個容器，評分者也容易重現環境。

開發時 Vite dev server 是前端開發伺服器，不等同最終三層部署；提交時以 Compose 作為展示環境。

## 9. 設計的取捨與可改善處

- **刻意不做**身分驗證、角色權限：題目未指定，兩天內以題目功能為優先。若正式使用，人資員工權限是必要條件。
- **刻意不做**複雜「座位互換」或一次批次異動：目前單筆變更在同一次操作中，已可更新 Employee 與 Log 兩表並驗證交易。
- **未做**真正的多使用者 WebSocket 即時同步：重新 GET 與唯一鍵鎖可確保資料正確，提示衝突後可重新整理。
- **沒有內部資訊**：姓名、email 都是虛構資料；請勿將企業內部資料帶入練習專案。
- **測試**：提供 Service unit tests 及完整手動驗收流程，但真實資料庫併發及端到端測試仍需在有 Docker 的電腦實際執行。

## 10. 面試可用自己的話這樣說

**問：為什麼要 Stored Procedure + Transaction？**

> 題目要求資料庫操作使用 Stored Procedure，所以我把查詢、指派與清除都封裝成 SP。指派時會同時更新員工座位與寫入異動日誌，這兩件事放在 Spring Service 的 @Transactional 裡，讓其中一件出錯時全部回滾。為了避免同時搶同個空位，我在 SP 使用 FOR UPDATE，資料庫還有 UNIQUE 約束做最後保護。

**問：前端資料和資料庫怎麼分？**

> 資料庫讀來的 seats 是實際狀態，pending 是使用者尚未送出的選擇。Vue computed 負責暫時把座位顯示為綠色；按送出時才呼叫 API，成功後重新讀取最新資料。

**問：為什麼不用 JPA？**

> 這份題目指定 Stored Procedure，所以選 Spring JDBC 的 SimpleJdbcCall 最直接。若系統改為以 Entity 為中心、需跨資料表複雜物件關聯，再評估 JPA；在這個題目的規模用 JDBC 更容易呈現資料存取邊界。
