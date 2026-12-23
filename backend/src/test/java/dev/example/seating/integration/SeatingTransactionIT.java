package dev.example.seating.integration;

import dev.example.seating.dto.ChangeAction;
import dev.example.seating.dto.SeatChangeRequest;
import dev.example.seating.service.SeatingService;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.dao.DataAccessException;
import org.springframework.jdbc.core.JdbcTemplate;

import javax.sql.DataSource;
import java.sql.Connection;
import java.sql.SQLException;

import static org.junit.jupiter.api.Assertions.*;

/**
 * 真實 Spring + MySQL 整合測試（不是 Mockito）。
 *
 * 只允許在 compose.integration.yaml 建立的獨立 MySQL 實例執行。
 * 不要在測試類別或測試方法加 @Transactional，否則測試本身的自動
 * rollback 可能掩蓋 Service 沒有正確管理交易的問題。
 *
 * 以 Trigger 使 SeatChangeLog INSERT 失敗：Stored Procedure 在此之前
 * 已執行 Employee UPDATE；若 Spring Service 沒有交易，資料可能只更新一半。
 */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.NONE)
class SeatingTransactionIT {

    private static final String EMP_ID = "18234";  // 測試資料中未安排座位的員工
    private static final long SEAT_A = 101L;       // 初始為空位
    private static final long SEAT_B = 102L;       // 初始為空位
    private static final String FAIL_TRIGGER = "it_force_seat_log_failure";

    @Autowired private SeatingService service;   // 真正的 Spring Bean，需經過 @Transactional Proxy
    @Autowired private JdbcTemplate jdbc;
    @Autowired private DataSource dataSource;

    private boolean isVerifiedTestDb = false;

    @BeforeEach
    void prepare() throws SQLException {
        // 雙重防護：即使誤把測試指令指到正式／開發 DB，也不能執行 UPDATE。
        assertEquals("true", System.getenv("SEATING_INTEGRATION_TEST"),
                "禁止直接對一般資料庫執行此整合測試；請使用 scripts/run-transaction-it.sh");
        try (Connection connection = dataSource.getConnection()) {
            String url = connection.getMetaData().getURL();
            assertTrue(url.contains("db-it:3306/"),
                    "測試資料庫必須是獨立的 db-it 容器，實際連線為：" + url);
        }
        assertEquals("seating_db", jdbc.queryForObject("SELECT DATABASE()", String.class));
        isVerifiedTestDb = true;

        jdbc.execute("DROP TRIGGER IF EXISTS " + FAIL_TRIGGER);
        // 此資料庫為測試專用；每個案例清空測試員工的上一輪測試狀態。
        jdbc.update("DELETE FROM SeatChangeLog WHERE EMP_ID = ?", EMP_ID);
        jdbc.update("UPDATE Employee SET FLOOR_SEAT_SEQ = NULL WHERE EMP_ID = ?", EMP_ID);
        assertNull(currentSeat());
        assertEquals(0, logCount());
        assertEquals(0, occupantCount(SEAT_A));
        assertEquals(0, occupantCount(SEAT_B));
    }

    @AfterEach
    void cleanUp() {
        if (!isVerifiedTestDb) return;
        jdbc.execute("DROP TRIGGER IF EXISTS " + FAIL_TRIGGER);
        jdbc.update("DELETE FROM SeatChangeLog WHERE EMP_ID = ?", EMP_ID);
        jdbc.update("UPDATE Employee SET FLOOR_SEAT_SEQ = NULL WHERE EMP_ID = ?", EMP_ID);
    }

    @Test
    void successfulAssignCommitsBothTables() {
        service.changeSeat(new SeatChangeRequest(ChangeAction.ASSIGN, EMP_ID, SEAT_A));

        assertEquals(Long.valueOf(SEAT_A), currentSeat());
        assertEquals(1, logCount());
        assertEquals("ASSIGN", jdbc.queryForObject(
                "SELECT ACTION_TYPE FROM SeatChangeLog WHERE EMP_ID = ?", String.class, EMP_ID));
    }

    @Test
    void failedLogInsertRollsBackAssignment() {
        installFailingLogTrigger();

        assertThrows(DataAccessException.class,
                () -> service.changeSeat(new SeatChangeRequest(ChangeAction.ASSIGN, EMP_ID, SEAT_A)));

        // SELECT 是在 Service 已拋出錯誤、Spring 結束交易之後執行。
        assertNull(currentSeat(), "失敗後 Employee 仍被指派，表示 rollback 失敗");
        assertEquals(0, logCount(), "失敗後不應留下 SeatChangeLog");
    }

    @Test
    void failedLogInsertRollsBackMove() {
        service.changeSeat(new SeatChangeRequest(ChangeAction.ASSIGN, EMP_ID, SEAT_A));
        assertEquals(Long.valueOf(SEAT_A), currentSeat());
        assertEquals(1, logCount());

        installFailingLogTrigger();
        assertThrows(DataAccessException.class,
                () -> service.changeSeat(new SeatChangeRequest(ChangeAction.ASSIGN, EMP_ID, SEAT_B)));

        assertEquals(Long.valueOf(SEAT_A), currentSeat(), "換位失敗後應留在原座位");
        assertEquals(0, occupantCount(SEAT_B), "新座位應維持空位");
        assertEquals(1, logCount(), "換位失敗不應產生第二筆日誌");
    }

    @Test
    void failedLogInsertRollsBackClear() {
        service.changeSeat(new SeatChangeRequest(ChangeAction.ASSIGN, EMP_ID, SEAT_A));
        assertEquals(1, logCount());

        installFailingLogTrigger();
        assertThrows(DataAccessException.class,
                () -> service.changeSeat(new SeatChangeRequest(ChangeAction.CLEAR, EMP_ID, null)));

        assertEquals(Long.valueOf(SEAT_A), currentSeat(), "清除失敗後仍應保留原座位");
        assertEquals(1, logCount(), "清除失敗不應產生第二筆日誌");
    }

    private void installFailingLogTrigger() {
        // 只有測試資料庫有此 Trigger。正常開發與正式資料庫不會安裝。
        jdbc.execute("""
                CREATE TRIGGER it_force_seat_log_failure
                BEFORE INSERT ON SeatChangeLog
                FOR EACH ROW
                SIGNAL SQLSTATE '45000'
                  SET MESSAGE_TEXT = 'FORCED_INTEGRATION_TEST_FAILURE'
                """);
    }

    private Long currentSeat() {
        return jdbc.queryForObject(
                "SELECT FLOOR_SEAT_SEQ FROM Employee WHERE EMP_ID = ?", Long.class, EMP_ID);
    }

    private int logCount() {
        return jdbc.queryForObject(
                "SELECT COUNT(*) FROM SeatChangeLog WHERE EMP_ID = ?", Integer.class, EMP_ID);
    }

    private int occupantCount(long seatSeq) {
        return jdbc.queryForObject(
                "SELECT COUNT(*) FROM Employee WHERE FLOOR_SEAT_SEQ = ?", Integer.class, seatSeq);
    }
}
