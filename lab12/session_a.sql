-- Выполнять блоки по одному в интерактивном psql, по порядку из README.
-- A0
SELECT pg_backend_pid() AS pid_a;
SELECT product_id AS p1 FROM lab.inventory12 ORDER BY product_id LIMIT 1 \gset
SELECT product_id AS p2 FROM lab.inventory12 ORDER BY product_id OFFSET 1 LIMIT 1 \gset
CREATE TEMP TABLE saved_inventory AS
SELECT product_id, qty, version FROM lab.inventory12 WHERE product_id IN (:'p1', :'p2');

-- A1
UPDATE lab.inventory12 SET qty = 10 WHERE product_id = :'p1';
BEGIN ISOLATION LEVEL READ COMMITTED;
SELECT qty, qty - 1 AS new_qty FROM lab.inventory12 WHERE product_id = :'p1' \gset
\echo A_read_qty=:qty
-- A2
UPDATE lab.inventory12 SET qty = :new_qty WHERE product_id = :'p1' RETURNING qty;
COMMIT;
-- A3
SELECT qty AS after_lost_update FROM lab.inventory12 WHERE product_id = :'p1';

-- A4
UPDATE lab.inventory12 SET qty = 10 WHERE product_id = :'p1';
BEGIN ISOLATION LEVEL READ COMMITTED;
SELECT qty FROM lab.inventory12 WHERE product_id = :'p1' FOR UPDATE;
-- A5
UPDATE lab.inventory12 SET qty = qty - 1 WHERE product_id = :'p1' RETURNING qty;
COMMIT;
-- A6
SELECT qty AS after_two_locked_updates FROM lab.inventory12 WHERE product_id = :'p1';

-- A7
UPDATE lab.inventory12 SET qty = 1 WHERE product_id = :'p1';
BEGIN ISOLATION LEVEL READ COMMITTED;
UPDATE lab.inventory12 SET qty = qty - 1, version = version + 1
WHERE product_id = :'p1' AND qty > 0 RETURNING qty;
-- A8
COMMIT;

-- A9
UPDATE lab.inventory12 SET qty = 10 WHERE product_id = :'p1';
BEGIN ISOLATION LEVEL READ COMMITTED;
SELECT qty AS rc_first FROM lab.inventory12 WHERE product_id = :'p1';
-- A10
SELECT qty AS rc_second FROM lab.inventory12 WHERE product_id = :'p1';
COMMIT;

-- A11
UPDATE lab.inventory12 SET qty = 10 WHERE product_id = :'p1';
BEGIN ISOLATION LEVEL REPEATABLE READ;
SELECT qty AS rr_first FROM lab.inventory12 WHERE product_id = :'p1';
-- A12
SELECT qty AS rr_second FROM lab.inventory12 WHERE product_id = :'p1';
COMMIT;

-- A13
SELECT -pg_backend_pid() AS demo_movement \gset
\echo Передайте сеансу B demo_movement=:demo_movement
BEGIN ISOLATION LEVEL READ COMMITTED;
SELECT count(*) AS phantom_first FROM lab.inventory_movements
WHERE product_id = :'p1' AND delta > 0;
-- A14
SELECT count(*) AS phantom_second FROM lab.inventory_movements
WHERE product_id = :'p1' AND delta > 0;
COMMIT;
DELETE FROM lab.inventory_movements WHERE movement_id = :demo_movement AND product_id = :'p1';

-- A15
BEGIN ISOLATION LEVEL READ COMMITTED;
SELECT product_id FROM lab.inventory12 WHERE product_id = :'p1' FOR UPDATE;
-- A16: ожидать B; после команды B9 PostgreSQL прервёт одну транзакцию.
SELECT product_id FROM lab.inventory12 WHERE product_id = :'p2' FOR UPDATE;
-- A17
ROLLBACK;

-- A18
UPDATE lab.inventory12 SET qty = 10 WHERE product_id = :'p1';
BEGIN ISOLATION LEVEL SERIALIZABLE;
SELECT qty FROM lab.inventory12 WHERE product_id = :'p1';
-- A19: ожидается SQLSTATE 40001 после B11.
UPDATE lab.inventory12 SET qty = qty - 1 WHERE product_id = :'p1' AND qty > 0 RETURNING qty;
\echo SQLSTATE=:SQLSTATE
ROLLBACK;
-- A20: повторить всю резервирующую транзакцию с новым снимком.
BEGIN ISOLATION LEVEL SERIALIZABLE;
SELECT qty FROM lab.inventory12 WHERE product_id = :'p1';
UPDATE lab.inventory12 SET qty = qty - 1 WHERE product_id = :'p1' AND qty > 0 RETURNING qty;
COMMIT;

-- A21: выполнить, когда сеанс B завершил транзакции.
UPDATE lab.inventory12 i SET qty = s.qty, version = s.version
FROM saved_inventory s WHERE s.product_id = i.product_id;
SELECT i.product_id, i.qty, i.version FROM lab.inventory12 i JOIN saved_inventory s USING (product_id)
ORDER BY i.product_id;
