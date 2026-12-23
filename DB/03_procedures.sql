USE seating_db;

DELIMITER $$

CREATE PROCEDURE sp_get_employees()
READS SQL DATA
BEGIN
  SELECT EMP_ID, NAME, EMAIL, FLOOR_SEAT_SEQ
  FROM Employee
  ORDER BY EMP_ID;
END$$

CREATE PROCEDURE sp_get_seats(IN p_floor_no INT)
READS SQL DATA
BEGIN
  SELECT s.FLOOR_SEAT_SEQ, s.FLOOR_NO, s.SEAT_NO,
         e.EMP_ID, e.NAME AS EMPLOYEE_NAME
  FROM SeatingChart s
  LEFT JOIN Employee e ON e.FLOOR_SEAT_SEQ = s.FLOOR_SEAT_SEQ
  WHERE p_floor_no IS NULL OR s.FLOOR_NO = p_floor_no
  ORDER BY s.FLOOR_NO, s.SEAT_NO;
END$$

CREATE PROCEDURE sp_assign_seat(IN p_emp_id CHAR(5), IN p_seat_seq BIGINT)
MODIFIES SQL DATA
BEGIN
  DECLARE v_employee_count INT DEFAULT 0;
  DECLARE v_seat_count INT DEFAULT 0;
  DECLARE v_current_seat BIGINT DEFAULT NULL;
  DECLARE v_locked_seat BIGINT;

  IF p_emp_id IS NULL OR p_emp_id NOT REGEXP '^[0-9]{5}$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'INVALID_EMPLOYEE_ID';
  END IF;

  IF p_seat_seq IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'INVALID_SEAT';
  END IF;

  SELECT COUNT(*) INTO v_employee_count FROM Employee WHERE EMP_ID = p_emp_id;
  IF v_employee_count = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'EMPLOYEE_NOT_FOUND';
  END IF;

  -- 鎖住該員工，避免同一員工被並行修改。
  SELECT FLOOR_SEAT_SEQ INTO v_current_seat
  FROM Employee WHERE EMP_ID = p_emp_id FOR UPDATE;

  SELECT COUNT(*) INTO v_seat_count FROM SeatingChart WHERE FLOOR_SEAT_SEQ = p_seat_seq;
  IF v_seat_count = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'SEAT_NOT_FOUND';
  END IF;

  -- 同一座位的爭用序列化；最終仍由 UNIQUE 約束作最後防線。
  SELECT FLOOR_SEAT_SEQ INTO v_locked_seat
  FROM SeatingChart WHERE FLOOR_SEAT_SEQ = p_seat_seq FOR UPDATE;

  IF NOT (v_current_seat <=> p_seat_seq) THEN
    IF EXISTS (
      SELECT 1 FROM Employee
      WHERE FLOOR_SEAT_SEQ = p_seat_seq AND EMP_ID <> p_emp_id
    ) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'SEAT_OCCUPIED';
    END IF;

    UPDATE Employee SET FLOOR_SEAT_SEQ = p_seat_seq WHERE EMP_ID = p_emp_id;
    INSERT INTO SeatChangeLog (EMP_ID, OLD_SEAT_SEQ, NEW_SEAT_SEQ, ACTION_TYPE)
    VALUES (p_emp_id, v_current_seat, p_seat_seq,
            IF(v_current_seat IS NULL, 'ASSIGN', 'MOVE'));
  END IF;
END$$

CREATE PROCEDURE sp_clear_seat(IN p_emp_id CHAR(5))
MODIFIES SQL DATA
BEGIN
  DECLARE v_employee_count INT DEFAULT 0;
  DECLARE v_current_seat BIGINT DEFAULT NULL;

  IF p_emp_id IS NULL OR p_emp_id NOT REGEXP '^[0-9]{5}$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'INVALID_EMPLOYEE_ID';
  END IF;

  SELECT COUNT(*) INTO v_employee_count FROM Employee WHERE EMP_ID = p_emp_id;
  IF v_employee_count = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'EMPLOYEE_NOT_FOUND';
  END IF;

  SELECT FLOOR_SEAT_SEQ INTO v_current_seat
  FROM Employee WHERE EMP_ID = p_emp_id FOR UPDATE;

  IF v_current_seat IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'ALREADY_EMPTY';
  END IF;

  UPDATE Employee SET FLOOR_SEAT_SEQ = NULL WHERE EMP_ID = p_emp_id;
  INSERT INTO SeatChangeLog (EMP_ID, OLD_SEAT_SEQ, NEW_SEAT_SEQ, ACTION_TYPE)
  VALUES (p_emp_id, v_current_seat, NULL, 'CLEAR');
END$$

DELIMITER ;
