-- Практическая работа №8. Вариант 10: перемещения между складами
-- Требуется предварительно загрузить исходные таблицы Olist в схему olist.

CREATE SCHEMA IF NOT EXISTS lab;

CREATE TABLE IF NOT EXISTS lab.warehouses (
    warehouse_id   text        NOT NULL,
    warehouse_name text        NOT NULL,
    city           text        NOT NULL,
    state          char(2)     NOT NULL,
    CONSTRAINT pk_warehouses PRIMARY KEY (warehouse_id),
    CONSTRAINT uq_warehouses_name_location UNIQUE (warehouse_name, city, state),
    CONSTRAINT ck_warehouses_state CHECK (state ~ '^[A-Z]{2}$')
);

CREATE TABLE IF NOT EXISTS lab.inventory (
    warehouse_id text    NOT NULL,
    product_id   text    NOT NULL,
    qty_on_hand  integer NOT NULL DEFAULT 0,
    qty_reserved integer NOT NULL DEFAULT 0,
    CONSTRAINT pk_inventory PRIMARY KEY (warehouse_id, product_id),
    CONSTRAINT fk_inventory_warehouse FOREIGN KEY (warehouse_id)
        REFERENCES lab.warehouses (warehouse_id),
    CONSTRAINT fk_inventory_product FOREIGN KEY (product_id)
        REFERENCES olist.products (product_id),
    CONSTRAINT ck_inventory_on_hand CHECK (qty_on_hand >= 0),
    CONSTRAINT ck_inventory_reserved CHECK (qty_reserved >= 0 AND qty_reserved <= qty_on_hand)
);

CREATE TABLE IF NOT EXISTS lab.transfers (
    transfer_id           bigint      NOT NULL,
    source_warehouse_id   text        NOT NULL,
    destination_warehouse_id text     NOT NULL,
    created_at            timestamp   NOT NULL,
    status                text        NOT NULL DEFAULT 'planned',
    CONSTRAINT pk_transfers PRIMARY KEY (transfer_id),
    CONSTRAINT fk_transfers_source FOREIGN KEY (source_warehouse_id)
        REFERENCES lab.warehouses (warehouse_id),
    CONSTRAINT fk_transfers_destination FOREIGN KEY (destination_warehouse_id)
        REFERENCES lab.warehouses (warehouse_id),
    CONSTRAINT ck_transfers_different_warehouses
        CHECK (source_warehouse_id <> destination_warehouse_id),
    CONSTRAINT ck_transfers_status
        CHECK (status IN ('planned', 'in_transit', 'completed', 'cancelled'))
);

CREATE TABLE IF NOT EXISTS lab.transfer_items (
    transfer_id bigint  NOT NULL,
    product_id  text     NOT NULL,
    qty         integer  NOT NULL,
    CONSTRAINT pk_transfer_items PRIMARY KEY (transfer_id, product_id),
    CONSTRAINT fk_transfer_items_transfer FOREIGN KEY (transfer_id)
        REFERENCES lab.transfers (transfer_id),
    CONSTRAINT fk_transfer_items_product FOREIGN KEY (product_id)
        REFERENCES olist.products (product_id),
    CONSTRAINT ck_transfer_items_qty CHECK (qty > 0)
);

-- Пять тестовых складов.
INSERT INTO lab.warehouses (warehouse_id, warehouse_name, city, state) VALUES
    ('WH-001', 'Склад Сан-Паулу 1', 'sao paulo', 'SP'),
    ('WH-002', 'Склад Сан-Паулу 2', 'sao paulo', 'SP'),
    ('WH-003', 'Склад Рио-де-Жанейро', 'rio de janeiro', 'RJ'),
    ('WH-004', 'Склад Белу-Оризонти', 'belo horizonte', 'MG'),
    ('WH-005', 'Склад Куритиба', 'curitiba', 'PR')
ON CONFLICT (warehouse_id) DO NOTHING;

-- Пять реальных товаров из Olist на складе WH-001.
WITH sample_products AS (
    SELECT product_id, row_number() OVER (ORDER BY product_id) AS rn
    FROM olist.products
    WHERE product_id IS NOT NULL
    ORDER BY product_id
    LIMIT 5
)
INSERT INTO lab.inventory (warehouse_id, product_id, qty_on_hand, qty_reserved)
SELECT 'WH-001', product_id, (rn * 10)::integer, (rn - 1)::integer
FROM sample_products
ON CONFLICT (warehouse_id, product_id) DO NOTHING;

INSERT INTO lab.transfers
    (transfer_id, source_warehouse_id, destination_warehouse_id, created_at, status)
VALUES
    (8001, 'WH-001', 'WH-002', timestamp '2026-10-01 09:00', 'completed'),
    (8002, 'WH-002', 'WH-003', timestamp '2026-10-02 10:30', 'in_transit'),
    (8003, 'WH-003', 'WH-004', timestamp '2026-10-03 12:00', 'planned'),
    (8004, 'WH-004', 'WH-005', timestamp '2026-10-04 14:15', 'planned'),
    (8005, 'WH-005', 'WH-001', timestamp '2026-10-05 16:45', 'cancelled')
ON CONFLICT (transfer_id) DO NOTHING;

-- Каждое перемещение получает один из первых пяти реальных товаров.
WITH sample_products AS (
    SELECT product_id, row_number() OVER (ORDER BY product_id) AS rn
    FROM olist.products
    WHERE product_id IS NOT NULL
    ORDER BY product_id
    LIMIT 5
)
INSERT INTO lab.transfer_items (transfer_id, product_id, qty)
SELECT 8000 + rn, product_id, (rn * 2)::integer
FROM sample_products
ON CONFLICT (transfer_id, product_id) DO NOTHING;

-- Примеры ошибочных операций (оставлены комментариями):
-- INSERT INTO lab.inventory (warehouse_id, product_id, qty_on_hand, qty_reserved)
-- SELECT 'WH-404', product_id, 1, 0 FROM olist.products ORDER BY product_id LIMIT 1;
-- Отклонит fk_inventory_warehouse: склад WH-404 не существует.
-- INSERT INTO lab.transfers VALUES (8999, 'WH-001', 'WH-001', now(), 'planned');
-- Отклонит ck_transfers_different_warehouses: источник и назначение совпадают.
-- INSERT INTO lab.transfer_items (transfer_id, product_id, qty)
-- SELECT 8001, product_id, 0 FROM olist.products ORDER BY product_id OFFSET 5 LIMIT 1;
-- Отклонит ck_transfer_items_qty: количество должно быть положительным.

-- Проверка состава новых таблиц и их ограничений.
SELECT table_name, column_name, is_nullable, data_type
FROM information_schema.columns
WHERE table_schema = 'lab'
  AND table_name IN ('warehouses', 'inventory', 'transfers', 'transfer_items')
ORDER BY table_name, ordinal_position;

SELECT conrelid::regclass AS table_name, conname AS constraint_name, contype AS constraint_type
FROM pg_constraint
WHERE connamespace = 'lab'::regnamespace
ORDER BY table_name, constraint_name;

-- Контроль числа тестовых строк и связности внешних ключей.
SELECT 'warehouses' AS table_name, count(*) AS rows FROM lab.warehouses
UNION ALL SELECT 'inventory', count(*) FROM lab.inventory
UNION ALL SELECT 'transfers', count(*) FROM lab.transfers
UNION ALL SELECT 'transfer_items', count(*) FROM lab.transfer_items
ORDER BY table_name;

SELECT count(*) AS orphan_transfer_items
FROM lab.transfer_items i
LEFT JOIN lab.transfers t ON t.transfer_id = i.transfer_id
LEFT JOIN olist.products p ON p.product_id = i.product_id
WHERE t.transfer_id IS NULL OR p.product_id IS NULL;
