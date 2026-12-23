-- Transaction rollback verification; executes all statements in ONE MySQL session.
-- The test changes one employee and writes an audit log, then ROLLBACK removes both.
-- Does not depend on a particular existing seat assignment.
SET @test_emp = (SELECT EMP_ID FROM Employee ORDER BY EMP_ID LIMIT 1);
SET @free_seat = (
  SELECT MIN(s.FLOOR_SEAT_SEQ)
  FROM SeatingChart s
  LEFT JOIN Employee e ON e.FLOOR_SEAT_SEQ = s.FLOOR_SEAT_SEQ
  WHERE e.EMP_ID IS NULL
);
SET @old_seat = (SELECT FLOOR_SEAT_SEQ FROM Employee WHERE EMP_ID = @test_emp);
SET @old_log_count = (SELECT COUNT(*) FROM SeatChangeLog WHERE EMP_ID = @test_emp);

SELECT CONCAT('TEST_EMPLOYEE=', COALESCE(@test_emp, 'NONE'));
SELECT CONCAT('TEST_EMPTY_SEAT=', COALESCE(CAST(@free_seat AS CHAR), 'NONE'));

START TRANSACTION;
CALL sp_assign_seat(@test_emp, @free_seat);
SELECT CONCAT('CHECK_TEMP_EMPLOYEE=',
  IF((SELECT FLOOR_SEAT_SEQ FROM Employee WHERE EMP_ID = @test_emp) <=> @free_seat, 'PASS', 'FAIL'));
SELECT CONCAT('CHECK_TEMP_LOG=',
  IF((SELECT COUNT(*) FROM SeatChangeLog WHERE EMP_ID = @test_emp) = @old_log_count + 1, 'PASS', 'FAIL'));
ROLLBACK;
SELECT CONCAT('CHECK_ROLLBACK_EMPLOYEE=',
  IF((SELECT FLOOR_SEAT_SEQ FROM Employee WHERE EMP_ID = @test_emp) <=> @old_seat, 'PASS', 'FAIL'));
SELECT CONCAT('CHECK_ROLLBACK_LOG=',
  IF((SELECT COUNT(*) FROM SeatChangeLog WHERE EMP_ID = @test_emp) = @old_log_count, 'PASS', 'FAIL'));
