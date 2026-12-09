PRAGMA foreign_keys = ON;
BEGIN;
CREATE TABLE employees (
 id INTEGER PRIMARY KEY,
 full_name TEXT NOT NULL,
 hired_on TEXT NOT NULL DEFAULT (date('now','localtime')),
 dismissed_on TEXT CHECK (dismissed_on >= hired_on),
 salary_percent INTEGER NOT NULL CHECK (salary_percent BETWEEN 0 AND 100)
);
CREATE TABLE work_schedule (
 id INTEGER PRIMARY KEY,
 employee_id INTEGER NOT NULL REFERENCES employees(id) ON DELETE RESTRICT,
 starts_at TEXT NOT NULL CHECK (datetime(starts_at) IS NOT NULL AND starts_at = datetime(starts_at)),
 ends_at TEXT NOT NULL CHECK (datetime(ends_at) IS NOT NULL AND ends_at = datetime(ends_at) AND ends_at > starts_at),
 UNIQUE(employee_id, starts_at)
);
CREATE TABLE services (
 id INTEGER PRIMARY KEY,
 name TEXT NOT NULL UNIQUE,
 duration_minutes INTEGER NOT NULL CHECK (duration_minutes > 0),
 price INTEGER NOT NULL CHECK (price >= 0)
);
CREATE TABLE clients (
 id INTEGER PRIMARY KEY,
 full_name TEXT NOT NULL,
 phone TEXT NOT NULL UNIQUE
);
CREATE TABLE cars (
 id INTEGER PRIMARY KEY,
 client_id INTEGER NOT NULL REFERENCES clients(id) ON DELETE RESTRICT,
 plate TEXT NOT NULL UNIQUE,
 model TEXT NOT NULL
);
CREATE TABLE appointments (
 id INTEGER PRIMARY KEY,
 car_id INTEGER NOT NULL REFERENCES cars(id) ON DELETE RESTRICT,
 employee_id INTEGER NOT NULL REFERENCES employees(id) ON DELETE RESTRICT,
 starts_at TEXT NOT NULL CHECK (datetime(starts_at) IS NOT NULL AND starts_at = datetime(starts_at)),
 ends_at TEXT NOT NULL CHECK (datetime(ends_at) IS NOT NULL AND ends_at = datetime(ends_at) AND ends_at > starts_at),
 status TEXT NOT NULL DEFAULT 'planned' CHECK (status IN ('planned','completed','cancelled'))
);
CREATE TABLE appointment_services (
 appointment_id INTEGER NOT NULL REFERENCES appointments(id) ON DELETE RESTRICT,
 service_id INTEGER NOT NULL REFERENCES services(id) ON DELETE RESTRICT,
 PRIMARY KEY (appointment_id, service_id)
);
CREATE TABLE completed_works (
 id INTEGER PRIMARY KEY,
 appointment_id INTEGER NOT NULL,
 service_id INTEGER NOT NULL,
 completed_at TEXT NOT NULL DEFAULT (datetime('now','localtime')) CHECK (datetime(completed_at) IS NOT NULL AND completed_at = datetime(completed_at)),
 actual_price INTEGER NOT NULL CHECK (actual_price >= 0),
 salary_percent INTEGER NOT NULL CHECK (salary_percent BETWEEN 0 AND 100),
 FOREIGN KEY (appointment_id, service_id) REFERENCES appointment_services(appointment_id, service_id) ON DELETE RESTRICT,
 UNIQUE (appointment_id, service_id)
);
CREATE INDEX idx_appointments_employee_time ON appointments(employee_id, starts_at, ends_at);
CREATE INDEX idx_schedule_employee_time ON work_schedule(employee_id, starts_at, ends_at);
CREATE INDEX idx_works_date ON completed_works(completed_at);
CREATE TRIGGER appointment_check_insert
BEFORE INSERT ON appointments
WHEN NEW.status <> 'cancelled'
BEGIN
 SELECT RAISE(ABORT, 'Employee is not available on this date')
 WHERE NOT EXISTS (SELECT 1 FROM employees e WHERE e.id=NEW.employee_id AND date(NEW.starts_at)>=e.hired_on AND (e.dismissed_on IS NULL OR date(NEW.ends_at)<=e.dismissed_on));
 SELECT RAISE(ABORT, 'Outside work schedule')
 WHERE NOT EXISTS (SELECT 1 FROM work_schedule s WHERE s.employee_id=NEW.employee_id AND s.starts_at<=NEW.starts_at AND s.ends_at>=NEW.ends_at);
 SELECT RAISE(ABORT, 'Overlapping appointment')
 WHERE EXISTS (SELECT 1 FROM appointments a WHERE a.status<>'cancelled' AND (a.employee_id=NEW.employee_id OR a.car_id=NEW.car_id) AND a.starts_at<NEW.ends_at AND a.ends_at>NEW.starts_at );
END;
CREATE TRIGGER appointment_check_update
BEFORE UPDATE ON appointments
WHEN NEW.status <> 'cancelled'
BEGIN
 SELECT RAISE(ABORT, 'Employee is not available on this date')
 WHERE NOT EXISTS (SELECT 1 FROM employees e WHERE e.id=NEW.employee_id AND date(NEW.starts_at)>=e.hired_on AND (e.dismissed_on IS NULL OR date(NEW.ends_at)<=e.dismissed_on));
 SELECT RAISE(ABORT, 'Outside work schedule')
 WHERE NOT EXISTS (SELECT 1 FROM work_schedule s WHERE s.employee_id=NEW.employee_id AND s.starts_at<=NEW.starts_at AND s.ends_at>=NEW.ends_at);
 SELECT RAISE(ABORT, 'Overlapping appointment')
 WHERE EXISTS (SELECT 1 FROM appointments a WHERE a.status<>'cancelled' AND (a.employee_id=NEW.employee_id OR a.car_id=NEW.car_id) AND a.starts_at<NEW.ends_at AND a.ends_at>NEW.starts_at AND a.id <> OLD.id);
END;
CREATE VIEW work_report AS
SELECT w.id, a.employee_id, e.full_name, w.completed_at, s.name AS service,
 w.actual_price AS revenue_kopecks,
 (w.actual_price * w.salary_percent + 50) / 100 AS salary_kopecks
FROM completed_works w JOIN appointments a ON a.id=w.appointment_id
JOIN employees e ON e.id=a.employee_id JOIN services s ON s.id=w.service_id;
INSERT INTO employees VALUES (1,'Иван Петров','2025-01-10',NULL,40),(2,'Алексей Сидоров','2025-02-01',NULL,35),(3,'Олег Смирнов','2025-01-01','2026-11-30',45);
INSERT INTO work_schedule VALUES (1,1,'2026-12-10 09:00:00','2026-12-10 18:00:00'),(2,2,'2026-12-10 10:00:00','2026-12-10 19:00:00'),(3,3,'2026-11-20 09:00:00','2026-11-20 18:00:00');
INSERT INTO services VALUES (1,'Замена масла',60,250000),(2,'Диагностика',45,180000),(3,'Шиномонтаж',90,320000);
INSERT INTO clients VALUES (1,'Анна Иванова','+79000000001'),(2,'Павел Орлов','+79000000002');
INSERT INTO cars VALUES (1,1,'А123АА13','Lada Vesta'),(2,2,'В456ВВ13','Kia Rio');
INSERT INTO appointments VALUES (1,1,1,'2026-12-10 09:00:00','2026-12-10 10:45:00','planned'),(2,2,2,'2026-12-10 10:00:00','2026-12-10 11:30:00','planned'),(3,2,3,'2026-11-20 10:00:00','2026-11-20 11:00:00','completed');
INSERT INTO appointment_services VALUES (1,1),(1,2),(2,3),(3,1);
INSERT INTO completed_works VALUES (1,3,1,'2026-11-20 11:00:00',250000,45);
COMMIT;

-- Защита рабочего графика при наличии записей
CREATE TRIGGER IF NOT EXISTS schedule_check_update
AFTER UPDATE ON work_schedule
BEGIN
    SELECT RAISE(ABORT, 'Appointment outside schedule')
    WHERE EXISTS (
        SELECT 1 FROM appointments a
        WHERE a.employee_id = OLD.employee_id
          AND a.status <> 'cancelled'
          AND NOT EXISTS (
              SELECT 1 FROM work_schedule s
              WHERE s.employee_id = a.employee_id
                AND s.starts_at <= a.starts_at
                AND s.ends_at >= a.ends_at
          )
    );
END;

CREATE TRIGGER IF NOT EXISTS schedule_check_delete
AFTER DELETE ON work_schedule
BEGIN
    SELECT RAISE(ABORT, 'Appointment outside schedule')
    WHERE EXISTS (
        SELECT 1 FROM appointments a
        WHERE a.employee_id = OLD.employee_id
          AND a.status <> 'cancelled'
          AND NOT EXISTS (
              SELECT 1 FROM work_schedule s
              WHERE s.employee_id = a.employee_id
                AND s.starts_at <= a.starts_at
                AND s.ends_at >= a.ends_at
          )
    );
END;

-- Проверка продолжительности выбранных услуг
CREATE TRIGGER IF NOT EXISTS service_duration_insert
AFTER INSERT ON appointment_services
BEGIN
    SELECT RAISE(ABORT, 'Not enough booked time')
    WHERE EXISTS (
        SELECT 1
        FROM appointments a
        JOIN appointment_services aps
            ON aps.appointment_id = a.id
        JOIN services s ON s.id = aps.service_id
        WHERE a.id = NEW.appointment_id
        GROUP BY a.id
        HAVING SUM(s.duration_minutes) * 60 >
            strftime('%s', a.ends_at) -
            strftime('%s', a.starts_at)
    );
END;

CREATE TRIGGER IF NOT EXISTS service_duration_update
AFTER UPDATE ON appointment_services
BEGIN
    SELECT RAISE(ABORT, 'Not enough booked time')
    WHERE EXISTS (
        SELECT 1
        FROM appointments a
        JOIN appointment_services aps
            ON aps.appointment_id = a.id
        JOIN services s ON s.id = aps.service_id
        WHERE a.id = NEW.appointment_id
        GROUP BY a.id
        HAVING SUM(s.duration_minutes) * 60 >
            strftime('%s', a.ends_at) -
            strftime('%s', a.starts_at)
    );
END;

CREATE TRIGGER IF NOT EXISTS appointment_duration_update
AFTER UPDATE OF starts_at, ends_at ON appointments
BEGIN
    SELECT RAISE(ABORT, 'Not enough booked time')
    WHERE (
        SELECT COALESCE(SUM(s.duration_minutes), 0)
        FROM appointment_services aps
        JOIN services s ON s.id = aps.service_id
        WHERE aps.appointment_id = NEW.id
    ) * 60 >
        strftime('%s', NEW.ends_at) -
        strftime('%s', NEW.starts_at);
END;

CREATE TRIGGER IF NOT EXISTS catalog_duration_update
AFTER UPDATE OF duration_minutes ON services
BEGIN
    SELECT RAISE(ABORT, 'Not enough booked time')
    WHERE EXISTS (
        SELECT 1
        FROM appointments a
        JOIN appointment_services aps
            ON aps.appointment_id = a.id
        JOIN services s ON s.id = aps.service_id
        WHERE a.status = 'planned'
        GROUP BY a.id
        HAVING SUM(s.duration_minutes) * 60 >
            strftime('%s', a.ends_at) -
            strftime('%s', a.starts_at)
    );
END;
