# GitHub Private Repository 交件流程

> 只在確認符合原題目保密條款與 HR 的交付方式後進行。GitHub 帳號建立與授權必須由你本人操作；這份文件不會自動連線或上傳。

## 1. 建立私人 Repository

1. 到 <https://github.com/new> 建立 Repository（例如 `employee-seating-system`）。
2. **Visibility 選 Private**，不要選 Public。
3. 如果本機已經有 README／`.gitignore`，建立時不要勾 GitHub 新增 README，以免首次 push 產生不必要的歷史衝突。
4. GitHub 新頁面會提供 HTTPS Repository URL（例如 `https://github.com/<YOUR_ACCOUNT>/employee-seating-system.git`）。

## 2. 初始化 Git 並檢查待提交檔案

```bash
cd ~/Desktop/玉山-技術實作/employee-seating-reference

# 如果已經有 .git，就不要再次 init；可用 git status 檢查。
git init -b main

# 只選擇必要專案路徑，避免意外加進私人備份檔
git add README.md TEST_CASES.md .gitignore .env.example \
  .github DB backend frontend nginx scripts docs \
  compose.yaml compose.integration.yaml compose.smoke.yaml

# 明確檢查這次要提交哪些檔案
git diff --cached --name-only
git diff --cached --check
bash scripts/preflight-release.sh
```

如 `git diff --cached --name-only` 列出 `.env`、題目 PDF、任何個資或私鑰，**先不要 commit / push**，先用 `git restore --staged <path>` 從暫存區移出，並依需要調整 `.gitignore`。

注意：只要敏感資料曾被 Commit，後來加入 `.gitignore` **不能從舊歷史中移除**。在 GitHub 公開前必須另行清理歷史並更新外洩憑證。

## 3. Commit 並推送

```bash
git commit -m "feat: deliver employee seating management system"
git remote add origin https://github.com/<YOUR_ACCOUNT>/employee-seating-system.git
git push -u origin main
```

如果 `git remote add origin` 提示已存在，先 `git remote -v` 確認現有目的地，再判斷是否需要 `git remote set-url origin ...`，不要盲目覆蓋遠端。

## 4. 驗證交件可用性

- Repository 頁面確認顯示 **Private**。
- 打開 **Actions**，確認 Java Unit Tests 與 Vue build 皆通過。注意 GitHub Actions 現有工作流程**不會自動執行**依賴獨立 MySQL 的 `SeatingTransactionIT`；其通過結果應記錄在 README 的本機測試部分。
- 新 Clone 後依 README 執行 `docker compose up --build -d`，並在隔離環境執行 `bash scripts/clean-room-check.sh`。
- 最後 `git status` 確認沒有未提交的必要檔案，`git log -1 --oneline` 確認最新 Commit 已存在。

## 5. 讓 HR 可以檢視私人 Repository

私人 Repository 只有提供網址是不夠的；要由 HR 確認他們的官方 GitHub 帳號或指定收件方式。GitHub 個人帳號的私人 Repository 可以從 **Settings → Collaborators → Add people** 邀請協作者；受邀者須接受邀請。官方說明：<https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/repository-access-and-collaboration/inviting-collaborators-to-a-personal-repository>。

**權限注意：** GitHub 個人 Repository 的 Collaborator 不一定能設定成單純唯讀；若公司要求只讀審查，先與 HR 協調，不要直接公開程式碼來繞過權限問題。

確認 HR 有權限後，再依招募通知信回覆 Repository 連結。不要在 Repository 裡附原始企業題目 PDF。
