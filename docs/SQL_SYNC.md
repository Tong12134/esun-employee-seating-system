# SQL 初始化檔同步檢查

請保留你自己目前修改過的 SQL 邏輯；這份文件只要求**確認宣告和字元編碼**，不直接覆蓋 `DB/`。

## 1. `DB/03_procedures.sql`

確認四支 Procedure 的 `CREATE PROCEDURE` 宣告區段，分別包含：

```sql
CREATE PROCEDURE sp_get_employees()
READS SQL DATA
BEGIN
    -- SELECT ...
END$$

CREATE PROCEDURE sp_get_seats(IN p_floor_no INT)
READS SQL DATA
BEGIN
    -- SELECT ...
END$$

CREATE PROCEDURE sp_assign_seat(IN p_emp_id CHAR(5), IN p_seat_seq BIGINT)
MODIFIES SQL DATA
BEGIN
    -- UPDATE Employee; INSERT SeatChangeLog;
END$$

CREATE PROCEDURE sp_clear_seat(IN p_emp_id CHAR(5))
MODIFIES SQL DATA
BEGIN
    -- UPDATE Employee; INSERT SeatChangeLog;
END$$
```

以上為**語法骨架**，不是完整 Procedure；不要用骨架覆蓋原本 `BEGIN ... END` 中的邏輯。

`ALTER PROCEDURE` 只改目前資料庫的 Routine 屬性，**不會修改原始 SQL 檔**。這是為什麼需要手動同步原始檔。

## 2. `DB/02_sample_data.sql`

請確認檔案實際以 UTF-8 儲存，且最前面設有：

```sql
SET NAMES utf8mb4;
USE seating_db;
```

以前已經寫入錯誤編碼的姓名，改檔案不會自動修復；應另行修復既有資料。本次**全新環境**檢查會驗證測試員工 `12006` 的姓名是否為「王小明」。

## 3. 查詢目前資料庫 Routine 屬性

```bash
docker compose exec db sh -lc 'mysql -u"$MYSQL_USER" -p"$MYSQL_PASSWORD" "$MYSQL_DATABASE" -e "SELECT ROUTINE_NAME, SQL_DATA_ACCESS FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA=DATABASE() ORDER BY ROUTINE_NAME;"'
```

應看到兩支 `READS SQL DATA` 及兩支 `MODIFIES SQL DATA`，但仍要用**乾淨環境重建**確認 GitHub 中的 SQL 原始碼真的可重現上述結果。
