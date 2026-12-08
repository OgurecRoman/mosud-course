-- Выполнять блоки по одному в отдельном интерактивном psql.
-- B0
SELECT pg_backend_pid() AS pid_b;
SELECT product_id AS p1 FROM lab.inventory12 ORDER BY product_id LIMIT 1 \gset
SELECT product_id AS p2 FROM lab.inventory12 ORDER BY product_id OFFSET 1 LIMIT 1 \gset

-- B1: после A1.
BEGIN ISOLATION LEVEL READ COMMITTED;
SELECT qty, qty - 1 AS new_qty FROM lab.inventory12 WHERE product_id = :'p1' \gset
\echo B_read_qty=:qty
-- B2: после A2. Сохранённая константа всё ещё равна 9.
UPDATE lab.inventory12 SET qty = :new_qty WHERE product_id = :'p1' RETURNING qty;
COMMIT;

-- B3: после A4. SELECT ждёт, пока A5 освободит блокировку.
BEGIN ISOLATION LEVEL READ COMMITTED;
SELECT qty FROM lab.inventory12 WHERE product_id = :'p1' FOR UPDATE;
-- B4: SELECT вернул актуальный остаток 9.
UPDATE lab.inventory12 SET qty = qty - 1 WHERE product_id = :'p1' RETURNING qty;
COMMIT;

-- B5: после A7. UPDATE ждёт A8, затем больше не находит строку с qty > 0.
BEGIN ISOLATION LEVEL READ COMMITTED;
UPDATE lab.inventory12 SET qty = qty - 1, version = version + 1
WHERE product_id = :'p1' AND qty > 0 RETURNING qty;
COMMIT;

-- B6: выполнить целиком после A9, затем ещё раз после A11.
BEGIN;
UPDATE lab.inventory12 SET qty = qty + 1 WHERE product_id = :'p1';
COMMIT;

-- B7: после A13. Сначала задать значение из сеанса A командой \set demo_movement ЧИСЛО.
BEGIN;
INSERT INTO lab.inventory_movements (movement_id, product_id, delta)
VALUES (:demo_movement, :'p1', 1);
COMMIT;

-- B8: после A15.
BEGIN ISOLATION LEVEL READ COMMITTED;
SELECT product_id FROM lab.inventory12 WHERE product_id = :'p2' FOR UPDATE;
-- B9: когда A16 ожидает второй товар. Одна из транзакций получит SQLSTATE 40P01.
SELECT product_id FROM lab.inventory12 WHERE product_id = :'p1' FOR UPDATE;
-- B10
ROLLBACK;

-- B11: после A18.
BEGIN ISOLATION LEVEL SERIALIZABLE;
UPDATE lab.inventory12 SET qty = qty - 1 WHERE product_id = :'p1' AND qty > 0 RETURNING qty;
COMMIT;
