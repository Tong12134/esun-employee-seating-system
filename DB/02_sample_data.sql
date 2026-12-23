SET NAMES utf8mb4;
USE seating_db;

-- 4 樓 × 每層 4 座位，參照題目所示 4x4 範例（使用虛構人名）。
INSERT INTO SeatingChart (FLOOR_SEAT_SEQ, FLOOR_NO, SEAT_NO) VALUES
(101,1,1),(102,1,2),(103,1,3),(104,1,4),
(201,2,1),(202,2,2),(203,2,3),(204,2,4),
(301,3,1),(302,3,2),(303,3,3),(304,3,4),
(401,4,1),(402,4,2),(403,4,3),(404,4,4);

INSERT INTO Employee (EMP_ID, NAME, EMAIL, FLOOR_SEAT_SEQ) VALUES
('12006','王小明','user12006@example.invalid',103),
('16142','陳怡君','user16142@example.invalid',203),
('13040','林書廷','user13040@example.invalid',301),
('17081','劉安琪','user17081@example.invalid',302),
('11221','張庭宇','user11221@example.invalid',304),
('16722','李依柔','user16722@example.invalid',403),
('18234','黃子晴','user18234@example.invalid',NULL),
('19001','許柏翰','user19001@example.invalid',NULL);
