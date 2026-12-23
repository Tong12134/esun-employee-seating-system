# 交件前檢查清單

## 1. 必要檔案

- [ ] `frontend/src/App.vue` 與 `frontend/src/components/SeatGrid.vue` 為最終 v6 操作版本。
- [ ] `backend/src/main/java/.../service/SeatingService.java`、Repository、Controller、DTO 完整。
- [ ] `DB/01_schema.sql`、`DB/02_sample_data.sql`、`DB/03_procedures.sql` 與現有資料庫設定一致。
- [ ] `backend/src/test/.../integration/SeatingTransactionIT.java` 存在。
- [ ] `compose.yaml`、`compose.integration.yaml`、`compose.smoke.yaml` 和 `.env.example` 存在。
- [ ] `README.md`、`TEST_CASES.md`、`scripts/` 均已加入 Git。
- [ ] SQL 原始檔已補 `READS SQL DATA`／`MODIFIES SQL DATA`，測試資料可正確顯示繁體中文。

## 2. 驗收指令與證據

```bash
docker compose up --build -d
docker compose run --rm --no-deps api-test
bash scripts/verify-backend.sh
bash scripts/run-transaction-it.sh
bash scripts/clean-room-check.sh
bash scripts/preflight-release.sh
```

- [ ] 功能及 API 測試通過。
- [ ] 真實 Spring + MySQL Transaction 整合測試 4/4 通過。
- [ ] 全新 DB 測試通過，包含中文姓名、API 資料量、前端頁面。
- [ ] 在瀏覽器手動測試換位、清除、取消與跨樓層；靜態／單元測試不能替代瀏覽器實測。
- [ ] README 路徑、埠號、指令與實際專案一致。

## 3. Git 隱私與交付

```bash
git status --short
git diff --cached --name-only
git ls-files
git remote -v
```

- [ ] 不提交 `.env`、`.pem`、密碼、原始題目 PDF、真實員工資料或帳號識別資訊。
- [ ] 如果資料曾提交到 Git 歷史中，單純加 `.gitignore` **不會清除舊 Commit**，須先處理歷史與相關憑證。
- [ ] Repository 設為 **Private**，GitHub Actions 編譯測試成功。
- [ ] 先從無本機登入狀態確認 Private 不會被公開讀取；再使用經授權的審查帳號確認可 Clone。
- [ ] 將 Repo 連結依原信件規範提供 HR；私人 Repo 只有網址不代表 HR 一定能存取。

## 4. 已知限制（應誠實說明）

- 沒有登入、角色權限、正式環境防護；僅用於測試／示範。
- 本次 Spring Transaction 測試驗證的是四種指定場景；不等同於完整壓力、負載、並發與滲透測試。
- 請自行理解、測試與整理程式內容，遵循招募題目的獨立完成與保密要求。
