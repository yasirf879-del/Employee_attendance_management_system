-- ===============================
-- 0) Database
-- ===============================
CREATE DATABASE employee_attendance_hr;
USE employee_attendance_hr;

-- ===============================
-- 1) People & Org
-- ===============================
CREATE TABLE departments (
  dep_id INT PRIMARY KEY AUTO_INCREMENT,
  dep_name VARCHAR(100) NOT NULL UNIQUE,
  is_active BOOLEAN DEFAULT TRUE,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
);

CREATE TABLE employees (
  emp_id INT PRIMARY KEY AUTO_INCREMENT,
  emp_code VARCHAR(20) NOT NULL UNIQUE,
  emp_name VARCHAR(80) NOT NULL,
  email VARCHAR(120) NOT NULL UNIQUE,
  dep_id INT NOT NULL,
  join_date DATE NOT NULL,
  is_active BOOLEAN DEFAULT TRUE,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  FOREIGN KEY (dep_id) REFERENCES departments(dep_id)
);

CREATE TABLE users (
  user_id INT PRIMARY KEY AUTO_INCREMENT,
  user_name VARCHAR(40) NOT NULL UNIQUE,
  password_hash VARCHAR(255) NOT NULL,
  role ENUM('admin','employee','manager') DEFAULT 'employee',
  emp_id INT UNIQUE,
  is_active BOOLEAN DEFAULT TRUE,
  last_login TIMESTAMP NULL,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  FOREIGN KEY (emp_id) REFERENCES employees(emp_id)
);

CREATE INDEX idx_emp_name ON employees(emp_name);

-- ===============================
-- 2) Shifts & Scheduling
-- ===============================
CREATE TABLE shifts (
  shift_id INT PRIMARY KEY AUTO_INCREMENT,
  shift_name VARCHAR(40) NOT NULL UNIQUE,
  start_time TIME NOT NULL,
  end_time TIME NOT NULL,
  grace_minutes INT NOT NULL DEFAULT 0,
  is_overnight BOOLEAN NOT NULL DEFAULT FALSE,
  is_active BOOLEAN DEFAULT TRUE
);

CREATE TABLE employee_shift_assignments (
  assign_id INT PRIMARY KEY AUTO_INCREMENT,
  emp_id INT NOT NULL,
  shift_id INT NOT NULL,
  start_date DATE NOT NULL,
  end_date DATE NULL,
  FOREIGN KEY (emp_id) REFERENCES employees(emp_id),
  FOREIGN KEY (shift_id) REFERENCES shifts(shift_id),
  INDEX idx_emp_shift (emp_id, start_date, end_date)
);

-- ===============================
-- 3) Holidays & Weekends
-- ===============================
CREATE TABLE holidays (
  holiday_id INT PRIMARY KEY AUTO_INCREMENT,
  holiday_date DATE NOT NULL UNIQUE,
  holiday_name VARCHAR(100) NOT NULL,
  holiday_type ENUM('Public','Company') DEFAULT 'Public',
  is_active BOOLEAN DEFAULT TRUE
);

CREATE TABLE weekend_config (
  day_of_week TINYINT NOT NULL PRIMARY KEY
);

INSERT INTO weekend_config (day_of_week) VALUES (1),(7);

-- ===============================
-- 4) Attendance + Logs + Breaks
-- ===============================
CREATE TABLE attendance_days (
  att_day_id INT PRIMARY KEY AUTO_INCREMENT,
  emp_id INT NOT NULL,
  att_date DATE NOT NULL,
  shift_id INT NOT NULL,
  status ENUM(
    'Present','Absent','Late','Leave','Half-Leave','Holiday','Weekend','Incomplete','Short'
  ) DEFAULT 'Absent',
  first_in DATETIME NULL,
  last_out DATETIME NULL,
  work_minutes INT NULL,
  late_minutes INT NULL,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  UNIQUE (emp_id, att_date),
  FOREIGN KEY (emp_id) REFERENCES employees(emp_id),
  FOREIGN KEY (shift_id) REFERENCES shifts(shift_id),
  INDEX idx_att_date (att_date),
  INDEX idx_status (status)
);

CREATE TABLE attendance_logs (
  log_id INT PRIMARY KEY AUTO_INCREMENT,
  emp_id INT NOT NULL,
  log_time DATETIME NOT NULL,
  log_type ENUM('IN','OUT') NOT NULL,
  source ENUM('web','mobile','device','admin') DEFAULT 'web',
  created_by INT NULL,
  FOREIGN KEY (emp_id) REFERENCES employees(emp_id),
  FOREIGN KEY (created_by) REFERENCES users(user_id),
  INDEX idx_emp_time (emp_id, log_time)
);

CREATE TABLE break_logs (
  break_id INT PRIMARY KEY AUTO_INCREMENT,
  emp_id INT NOT NULL,
  break_start DATETIME NOT NULL,
  break_end DATETIME NULL,
  created_by INT NULL,
  FOREIGN KEY (emp_id) REFERENCES employees(emp_id),
  FOREIGN KEY (created_by) REFERENCES users(user_id),
  INDEX idx_emp_break (emp_id, break_start)
);

-- ===============================
-- 5) Leave
-- ===============================
CREATE TABLE leave_requests (
  leave_id INT PRIMARY KEY AUTO_INCREMENT,
  emp_id INT NOT NULL,
  leave_type ENUM('Casual','Sick','Annual','Unpaid','Other') NOT NULL,
  start_date DATE NOT NULL,
  end_date DATE NOT NULL,
  day_type ENUM('Full','Half') DEFAULT 'Full',
  reason TEXT,
  status ENUM('Pending','Approved','Rejected') DEFAULT 'Pending',
  approved_by INT NULL,
  approved_at TIMESTAMP NULL,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (emp_id) REFERENCES employees(emp_id),
  FOREIGN KEY (approved_by) REFERENCES users(user_id),
  INDEX idx_leave_emp (emp_id, start_date, end_date),
  INDEX idx_leave_status (status)
);

-- ===============================
-- 6) Policy + Audit
-- ===============================
CREATE TABLE attendance_policy (
  policy_id INT PRIMARY KEY AUTO_INCREMENT,
  policy_name VARCHAR(80) NOT NULL UNIQUE,
  grace_minutes INT NOT NULL DEFAULT 0,
  late_after_minutes INT NOT NULL DEFAULT 0,
  min_work_minutes INT NOT NULL DEFAULT 0,
  is_active BOOLEAN DEFAULT TRUE
);

CREATE TABLE policy_assignment (
  policy_assign_id INT PRIMARY KEY AUTO_INCREMENT,
  emp_id INT NOT NULL,
  policy_id INT NOT NULL,
  start_date DATE NOT NULL,
  end_date DATE NULL,
  FOREIGN KEY (emp_id) REFERENCES employees(emp_id),
  FOREIGN KEY (policy_id) REFERENCES attendance_policy(policy_id),
  INDEX idx_policy_emp (emp_id, start_date, end_date)
);

CREATE TABLE attendance_audit (
  audit_id INT PRIMARY KEY AUTO_INCREMENT,
  emp_id INT NOT NULL,
  att_date DATE NOT NULL,
  action ENUM('INSERT','UPDATE','DELETE') NOT NULL,
  old_status VARCHAR(20) NULL,
  new_status VARCHAR(20) NULL,
  old_first_in DATETIME NULL,
  new_first_in DATETIME NULL,
  old_last_out DATETIME NULL,
  new_last_out DATETIME NULL,
  changed_by INT NULL,
  changed_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  reason VARCHAR(255) NULL,
  FOREIGN KEY (emp_id) REFERENCES employees(emp_id),
  FOREIGN KEY (changed_by) REFERENCES users(user_id),
  INDEX idx_audit_emp (emp_id, att_date)
);

-- ===============================
-- 7) Leave Overlap Triggers
-- ===============================
DELIMITER $$

CREATE TRIGGER trg_leave_overlap_insert
BEFORE INSERT ON leave_requests
FOR EACH ROW
BEGIN
  IF EXISTS (
    SELECT 1
    FROM leave_requests
    WHERE emp_id = NEW.emp_id
      AND status IN ('Pending','Approved')
      AND NEW.start_date <= end_date
      AND NEW.end_date >= start_date
  ) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Leave overlaps with existing request';
  END IF;
END$$

CREATE TRIGGER trg_leave_overlap_update
BEFORE UPDATE ON leave_requests
FOR EACH ROW
BEGIN
  IF EXISTS (
    SELECT 1
    FROM leave_requests
    WHERE emp_id = NEW.emp_id
      AND status IN ('Pending','Approved')
      AND leave_id <> NEW.leave_id
      AND NEW.start_date <= end_date
      AND NEW.end_date >= start_date
  ) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Leave overlaps with existing request';
  END IF;
END$$

DELIMITER ;

-- ===============================
-- 8) Break Validation Triggers
-- ===============================
DELIMITER $$

CREATE TRIGGER trg_break_validate_insert
BEFORE INSERT ON break_logs
FOR EACH ROW
BEGIN
  IF NEW.break_end IS NOT NULL AND NEW.break_end <= NEW.break_start THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Break end must be after break start';
  END IF;

  IF NEW.break_end IS NULL AND EXISTS (
    SELECT 1 FROM break_logs
    WHERE emp_id = NEW.emp_id AND break_end IS NULL
  ) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Open break already exists';
  END IF;

  IF EXISTS (
    SELECT 1 FROM break_logs
    WHERE emp_id = NEW.emp_id
      AND (
        (NEW.break_end IS NULL AND NEW.break_start < IFNULL(break_end, NEW.break_start))
        OR
        (NEW.break_end IS NOT NULL AND NEW.break_start < IFNULL(break_end, NEW.break_end)
         AND NEW.break_end > break_start)
      )
  ) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Break overlaps with existing break';
  END IF;

  IF NEW.break_end IS NOT NULL
     AND TIMESTAMPDIFF(MINUTE, NEW.break_start, NEW.break_end) > 120 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Break exceeds maximum duration';
  END IF;
END$$

CREATE TRIGGER trg_break_validate_update
BEFORE UPDATE ON break_logs
FOR EACH ROW
BEGIN
  IF NEW.break_end IS NOT NULL AND NEW.break_end <= NEW.break_start THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Break end must be after break start';
  END IF;

  IF NEW.break_end IS NULL AND EXISTS (
    SELECT 1 FROM break_logs
    WHERE emp_id = NEW.emp_id AND break_end IS NULL AND break_id <> NEW.break_id
  ) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Open break already exists';
  END IF;

  IF EXISTS (
    SELECT 1 FROM break_logs
    WHERE emp_id = NEW.emp_id
      AND break_id <> NEW.break_id
      AND (
        (NEW.break_end IS NULL AND NEW.break_start < IFNULL(break_end, NEW.break_start))
        OR
        (NEW.break_end IS NOT NULL AND NEW.break_start < IFNULL(break_end, NEW.break_end)
         AND NEW.break_end > break_start)
      )
  ) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Break overlaps with existing break';
  END IF;

  IF NEW.break_end IS NOT NULL
     AND TIMESTAMPDIFF(MINUTE, NEW.break_start, NEW.break_end) > 120 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Break exceeds maximum duration';
  END IF;
END$$

DELIMITER ;

-- ===============================
-- 9) Procedures
-- ===============================
DELIMITER $$

CREATE PROCEDURE log_attendance(
  IN p_emp_id INT,
  IN p_log_time DATETIME,
  IN p_log_type ENUM('IN','OUT'),
  IN p_source ENUM('web','mobile','device','admin'),
  IN p_created_by INT
)
BEGIN
  DECLARE v_shift_id INT;
  DECLARE v_start TIME;
  DECLARE v_end TIME;
  DECLARE v_is_overnight BOOLEAN;
  DECLARE v_target_date DATE;
  DECLARE v_window_start DATETIME;
  DECLARE v_window_end DATETIME;
  DECLARE v_last_type ENUM('IN','OUT');
  DECLARE v_last_time DATETIME;

  SELECT esa.shift_id
    INTO v_shift_id
  FROM employee_shift_assignments esa
  WHERE esa.emp_id = p_emp_id
    AND esa.start_date <= DATE(p_log_time)
    AND (esa.end_date IS NULL OR esa.end_date >= DATE(p_log_time))
  ORDER BY esa.start_date DESC
  LIMIT 1;

  IF v_shift_id IS NULL THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'No shift assigned for this employee';
  END IF;

  SELECT start_time, end_time, is_overnight
    INTO v_start, v_end, v_is_overnight
  FROM shifts
  WHERE shift_id = v_shift_id;

  IF v_is_overnight = TRUE AND TIME(p_log_time) <= v_end THEN
    SET v_target_date = DATE_SUB(DATE(p_log_time), INTERVAL 1 DAY);
  ELSE
    SET v_target_date = DATE(p_log_time);
  END IF;

  SET v_window_start = TIMESTAMP(v_target_date, v_start);
  IF v_is_overnight THEN
    SET v_window_end = TIMESTAMP(DATE_ADD(v_target_date, INTERVAL 1 DAY), v_end);
  ELSE
    SET v_window_end = TIMESTAMP(v_target_date, v_end);
  END IF;

  IF p_log_time < v_window_start OR p_log_time > v_window_end THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Log time outside shift window';
  END IF;

  SELECT log_type, log_time
    INTO v_last_type, v_last_time
  FROM attendance_logs
  WHERE emp_id = p_emp_id
    AND log_time BETWEEN v_window_start AND v_window_end
  ORDER BY log_time DESC
  LIMIT 1;

  IF p_log_type = 'IN' AND v_last_type = 'IN' THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Duplicate IN not allowed';
  END IF;

  IF p_log_type = 'OUT' AND (v_last_type IS NULL OR v_last_type = 'OUT') THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'OUT without matching IN';
  END IF;

  INSERT INTO attendance_logs (emp_id, log_time, log_type, source, created_by)
  VALUES (p_emp_id, p_log_time, p_log_type, p_source, p_created_by);

  CALL refresh_attendance_day(p_emp_id, v_target_date, p_created_by);
END$$

DELIMITER ;

DELIMITER $$

CREATE PROCEDURE refresh_attendance_day(
  IN p_emp_id INT,
  IN p_att_date DATE,
  IN p_changed_by INT
)
main_block: BEGIN
  DECLARE v_shift_id INT;
  DECLARE v_start TIME;
  DECLARE v_end TIME;
  DECLARE v_is_overnight BOOLEAN;
  DECLARE v_grace INT;
  DECLARE v_window_start DATETIME;
  DECLARE v_window_end DATETIME;

  DECLARE v_first_in DATETIME;
  DECLARE v_last_out DATETIME;
  DECLARE v_work_minutes INT;
  DECLARE v_late_minutes INT;

  DECLARE v_is_weekend BOOLEAN DEFAULT FALSE;
  DECLARE v_is_holiday BOOLEAN DEFAULT FALSE;
  DECLARE v_is_on_leave BOOLEAN DEFAULT FALSE;
  DECLARE v_break_minutes INT;
  DECLARE v_final_status VARCHAR(20);

  DECLARE v_leave_day_type ENUM('Full','Half');
  DECLARE v_min_work_minutes INT DEFAULT 0;
  DECLARE v_policy_grace INT DEFAULT 0;

  SELECT esa.shift_id
    INTO v_shift_id
  FROM employee_shift_assignments esa
  WHERE esa.emp_id = p_emp_id
    AND esa.start_date <= p_att_date
    AND (esa.end_date IS NULL OR esa.end_date >= p_att_date)
  ORDER BY esa.start_date DESC
  LIMIT 1;

  IF v_shift_id IS NULL THEN
    LEAVE main_block;
  END IF;

  SELECT start_time, end_time, is_overnight, grace_minutes
    INTO v_start, v_end, v_is_overnight, v_grace
  FROM shifts
  WHERE shift_id = v_shift_id;

  SET v_window_start = TIMESTAMP(p_att_date, v_start);
  IF v_is_overnight THEN
    SET v_window_end = TIMESTAMP(DATE_ADD(p_att_date, INTERVAL 1 DAY), v_end);
  ELSE
    SET v_window_end = TIMESTAMP(p_att_date, v_end);
  END IF;

  IF EXISTS (SELECT 1 FROM weekend_config WHERE day_of_week = DAYOFWEEK(p_att_date)) THEN
    SET v_is_weekend = TRUE;
  END IF;

  IF EXISTS (SELECT 1 FROM holidays WHERE holiday_date = p_att_date AND is_active = TRUE) THEN
    SET v_is_holiday = TRUE;
  END IF;

  SELECT day_type
    INTO v_leave_day_type
  FROM leave_requests
  WHERE emp_id = p_emp_id
    AND status = 'Approved'
    AND p_att_date BETWEEN start_date AND end_date
  LIMIT 1;

  IF v_leave_day_type IS NOT NULL THEN
    SET v_is_on_leave = TRUE;
  END IF;

  SELECT ap.min_work_minutes, ap.grace_minutes
    INTO v_min_work_minutes, v_policy_grace
  FROM policy_assignment pa
  JOIN attendance_policy ap ON ap.policy_id = pa.policy_id
  WHERE pa.emp_id = p_emp_id
    AND pa.start_date <= p_att_date
    AND (pa.end_date IS NULL OR pa.end_date >= p_att_date)
  ORDER BY pa.start_date DESC
  LIMIT 1;

  IF v_min_work_minutes IS NULL THEN
    SET v_min_work_minutes = 0;
  END IF;

  IF v_policy_grace IS NULL THEN
    SET v_policy_grace = v_grace;
  END IF;

  SELECT MIN(log_time)
    INTO v_first_in
  FROM attendance_logs
  WHERE emp_id = p_emp_id
    AND log_type = 'IN'
    AND log_time BETWEEN v_window_start AND v_window_end;

  SELECT MAX(log_time)
    INTO v_last_out
  FROM attendance_logs
  WHERE emp_id = p_emp_id
    AND log_type = 'OUT'
    AND log_time BETWEEN v_window_start AND v_window_end;

  SELECT COALESCE(SUM(TIMESTAMPDIFF(MINUTE, break_start, break_end)), 0)
    INTO v_break_minutes
  FROM break_logs
  WHERE emp_id = p_emp_id
    AND break_start BETWEEN v_window_start AND v_window_end
    AND break_end IS NOT NULL;

  IF v_first_in IS NOT NULL THEN
    SET v_late_minutes = GREATEST(0, TIMESTAMPDIFF(MINUTE, v_window_start, v_first_in) - v_policy_grace);
  ELSE
    SET v_late_minutes = NULL;
  END IF;

  IF v_first_in IS NOT NULL AND v_last_out IS NOT NULL AND v_last_out > v_first_in THEN
    SET v_work_minutes = GREATEST(
      0,
      TIMESTAMPDIFF(MINUTE, v_first_in, v_last_out) - v_break_minutes
    );
  ELSE
    SET v_work_minutes = NULL;
  END IF;

  IF v_is_on_leave THEN
    IF v_leave_day_type = 'Half' THEN
      SET v_final_status = 'Half-Leave';
    ELSE
      SET v_final_status = 'Leave';
    END IF;
  ELSEIF v_is_holiday THEN
    SET v_final_status = 'Holiday';
  ELSEIF v_is_weekend THEN
    SET v_final_status = 'Weekend';
  ELSEIF v_first_in IS NULL THEN
    SET v_final_status = 'Absent';
  ELSEIF v_first_in IS NOT NULL AND v_last_out IS NULL THEN
    SET v_final_status = 'Incomplete';
  ELSEIF v_late_minutes > 0 THEN
    SET v_final_status = 'Late';
  ELSE
    SET v_final_status = 'Present';
  END IF;

  IF v_final_status IN ('Present','Late')
     AND v_work_minutes IS NOT NULL
     AND v_work_minutes < v_min_work_minutes THEN
    SET v_final_status = 'Short';
  END IF;

  INSERT INTO attendance_days (emp_id, att_date, shift_id, status, first_in, last_out, work_minutes, late_minutes)
  VALUES (
    p_emp_id,
    p_att_date,
    v_shift_id,
    v_final_status,
    v_first_in,
    v_last_out,
    v_work_minutes,
    v_late_minutes
  )
  ON DUPLICATE KEY UPDATE
    shift_id = v_shift_id,
    status = v_final_status,
    first_in = v_first_in,
    last_out = v_last_out,
    work_minutes = v_work_minutes,
    late_minutes = v_late_minutes;

END$$

DELIMITER ;

DELIMITER $$

CREATE PROCEDURE manual_update_attendance(
  IN p_emp_id INT,
  IN p_att_date DATE,
  IN p_new_status ENUM('Present','Absent','Late','Leave','Half-Leave','Holiday','Weekend','Incomplete','Short'),
  IN p_new_first_in DATETIME,
  IN p_new_last_out DATETIME,
  IN p_changed_by INT,
  IN p_reason VARCHAR(255)
)
BEGIN
  DECLARE v_shift_id INT;
  DECLARE v_start TIME;
  DECLARE v_end TIME;
  DECLARE v_is_overnight BOOLEAN;
  DECLARE v_grace INT;
  DECLARE v_window_start DATETIME;
  DECLARE v_late_minutes INT;
  DECLARE v_work_minutes INT;

  SET @audit_changed_by = p_changed_by;
  SET @audit_reason = p_reason;

  SELECT esa.shift_id
    INTO v_shift_id
  FROM employee_shift_assignments esa
  WHERE esa.emp_id = p_emp_id
    AND esa.start_date <= p_att_date
    AND (esa.end_date IS NULL OR esa.end_date >= p_att_date)
  ORDER BY esa.start_date DESC
  LIMIT 1;

  IF v_shift_id IS NOT NULL THEN
    SELECT start_time, end_time, is_overnight, grace_minutes
      INTO v_start, v_end, v_is_overnight, v_grace
    FROM shifts
    WHERE shift_id = v_shift_id;

    SET v_window_start = TIMESTAMP(p_att_date, v_start);

    IF p_new_first_in IS NOT NULL THEN
      SET v_late_minutes = GREATEST(0, TIMESTAMPDIFF(MINUTE, v_window_start, p_new_first_in) - v_grace);
    ELSE
      SET v_late_minutes = NULL;
    END IF;

    IF p_new_first_in IS NOT NULL AND p_new_last_out IS NOT NULL AND p_new_last_out > p_new_first_in THEN
      SET v_work_minutes = TIMESTAMPDIFF(MINUTE, p_new_first_in, p_new_last_out);
    ELSE
      SET v_work_minutes = NULL;
    END IF;
  ELSE
    SET v_late_minutes = NULL;
    SET v_work_minutes = NULL;
  END IF;

  UPDATE attendance_days
  SET
    status = p_new_status,
    first_in = p_new_first_in,
    last_out = p_new_last_out,
    work_minutes = v_work_minutes,
    late_minutes = v_late_minutes
  WHERE emp_id = p_emp_id
    AND att_date = p_att_date;

  SET @audit_changed_by = NULL;
  SET @audit_reason = NULL;
END$$

DELIMITER ;

DELIMITER $$

CREATE PROCEDURE approve_leave(
  IN p_leave_id INT,
  IN p_approved_by INT
)
BEGIN
  DECLARE v_emp_id INT;
  DECLARE v_start DATE;
  DECLARE v_end DATE;
  DECLARE d DATE;

  SELECT emp_id, start_date, end_date
    INTO v_emp_id, v_start, v_end
  FROM leave_requests
  WHERE leave_id = p_leave_id;

  UPDATE leave_requests
  SET status = 'Approved',
      approved_by = p_approved_by,
      approved_at = NOW()
  WHERE leave_id = p_leave_id;

  SET d = v_start;

  WHILE d <= v_end DO
    IF NOT EXISTS (SELECT 1 FROM weekend_config WHERE day_of_week = DAYOFWEEK(d))
       AND NOT EXISTS (SELECT 1 FROM holidays WHERE holiday_date = d AND is_active = TRUE)
    THEN
      CALL refresh_attendance_day(v_emp_id, d, p_approved_by);
    END IF;

    SET d = DATE_ADD(d, INTERVAL 1 DAY);
  END WHILE;
END$$

DELIMITER ;

DELIMITER $$

CREATE PROCEDURE rebuild_attendance_range(
  IN p_start_date DATE,
  IN p_end_date DATE,
  IN p_changed_by INT
)
BEGIN
  DECLARE v_emp_id INT;
  DECLARE v_date DATE;
  DECLARE done INT DEFAULT 0;

  DECLARE emp_cursor CURSOR FOR
    SELECT emp_id FROM employees WHERE is_active = TRUE;

  DECLARE CONTINUE HANDLER FOR NOT FOUND SET done = 1;

  DELETE FROM attendance_days
  WHERE att_date BETWEEN p_start_date AND p_end_date;

  OPEN emp_cursor;

  read_loop: LOOP
    FETCH emp_cursor INTO v_emp_id;
    IF done = 1 THEN
      LEAVE read_loop;
    END IF;

    SET v_date = p_start_date;
    WHILE v_date <= p_end_date DO
      CALL refresh_attendance_day(v_emp_id, v_date, p_changed_by);
      SET v_date = DATE_ADD(v_date, INTERVAL 1 DAY);
    END WHILE;
  END LOOP;

  CLOSE emp_cursor;
END$$

DELIMITER ;

-- ===============================
-- 10) Attendance Audit Triggers
-- ===============================
DELIMITER $$

CREATE TRIGGER trg_attendance_days_insert
AFTER INSERT ON attendance_days
FOR EACH ROW
BEGIN
  INSERT INTO attendance_audit
  (emp_id, att_date, action, new_status, new_first_in, new_last_out)
  VALUES
  (NEW.emp_id, NEW.att_date, 'INSERT', NEW.status, NEW.first_in, NEW.last_out);
END$$

CREATE TRIGGER trg_attendance_days_update
AFTER UPDATE ON attendance_days
FOR EACH ROW
BEGIN
  IF NOT (
    OLD.status <=> NEW.status AND
    OLD.first_in <=> NEW.first_in AND
    OLD.last_out <=> NEW.last_out
  ) THEN
    INSERT INTO attendance_audit
    (emp_id, att_date, action, old_status, new_status, old_first_in, new_first_in, old_last_out, new_last_out, changed_by, reason)
    VALUES
    (
      NEW.emp_id, NEW.att_date, 'UPDATE',
      OLD.status, NEW.status,
      OLD.first_in, NEW.first_in,
      OLD.last_out, NEW.last_out,
      @audit_changed_by, @audit_reason
    );
  END IF;
END$$

DELIMITER ;

-- ===============================
-- 11) Monthly Summary View
-- ===============================
CREATE VIEW monthly_attendance_summary AS
SELECT 
  e.emp_id,
  e.emp_name,
  COUNT(a.att_day_id) AS total_days,
  SUM(a.status = 'Present') AS present_days,
  SUM(a.status = 'Late') AS late_days,
  SUM(a.status = 'Absent') AS absent_days,
  SUM(a.status = 'Leave') AS leave_days,
  SUM(a.status = 'Half-Leave') AS half_leave_days,
  SUM(a.status = 'Holiday') AS holiday_days,
  SUM(a.status = 'Weekend') AS weekend_days,
  SUM(a.status = 'Short') AS short_days,
  SUM(a.status = 'Incomplete') AS incomplete_days
FROM employees e
LEFT JOIN attendance_days a
  ON e.emp_id = a.emp_id
 AND YEAR(a.att_date) = YEAR(CURDATE())
 AND MONTH(a.att_date) = MONTH(CURDATE())
GROUP BY e.emp_id, e.emp_name;