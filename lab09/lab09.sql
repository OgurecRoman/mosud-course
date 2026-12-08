-- Практическая работа №9. Вариант 10: нормализация перемещений между складами

CREATE SCHEMA IF NOT EXISTS lab;

CREATE TABLE IF NOT EXISTS lab.nf_transfer_warehouse (
    warehouse_id text NOT NULL,
    city         text NOT NULL,
    CONSTRAINT pk_nf_transfer_warehouse PRIMARY KEY (warehouse_id)
);

CREATE TABLE IF NOT EXISTS lab.nf_transfer_product (
    product_id    text NOT NULL,
    category_name text,
    CONSTRAINT pk_nf_transfer_product PRIMARY KEY (product_id),
    CONSTRAINT fk_nf_transfer_product_olist FOREIGN KEY (product_id)
        REFERENCES olist.products (product_id)
);

CREATE TABLE IF NOT EXISTS lab.nf_transfer (
    transfer_id bigint    NOT NULL,
    source_wh   text      NOT NULL,
    dest_wh     text      NOT NULL,
    created_at  timestamp NOT NULL,
    CONSTRAINT pk_nf_transfer PRIMARY KEY (transfer_id),
    CONSTRAINT fk_nf_transfer_source FOREIGN KEY (source_wh)
        REFERENCES lab.nf_transfer_warehouse (warehouse_id),
    CONSTRAINT fk_nf_transfer_dest FOREIGN KEY (dest_wh)
        REFERENCES lab.nf_transfer_warehouse (warehouse_id),
    CONSTRAINT ck_nf_transfer_different_warehouses CHECK (source_wh <> dest_wh)
);

CREATE TABLE IF NOT EXISTS lab.nf_transfer_item (
    transfer_id bigint  NOT NULL,
    product_id  text    NOT NULL,
    qty         integer NOT NULL,
    CONSTRAINT pk_nf_transfer_item PRIMARY KEY (transfer_id, product_id),
    CONSTRAINT fk_nf_transfer_item_transfer FOREIGN KEY (transfer_id)
        REFERENCES lab.nf_transfer (transfer_id),
    CONSTRAINT fk_nf_transfer_item_product FOREIGN KEY (product_id)
        REFERENCES lab.nf_transfer_product (product_id),
    CONSTRAINT ck_nf_transfer_item_qty CHECK (qty > 0)
);

-- Справочник складов: город хранится один раз на склад.
INSERT INTO lab.nf_transfer_warehouse (warehouse_id, city) VALUES
    ('WH-001', 'sao paulo'),
    ('WH-002', 'sao paulo'),
    ('WH-003', 'rio de janeiro'),
    ('WH-004', 'belo horizonte'),
    ('WH-005', 'curitiba')
ON CONFLICT (warehouse_id) DO NOTHING;

-- Пять реальных товаров и их категории из Olist.
INSERT INTO lab.nf_transfer_product (product_id, category_name)
SELECT product_id, product_category_name
FROM olist.products
WHERE product_id IS NOT NULL
ORDER BY product_id
LIMIT 5
ON CONFLICT (product_id) DO NOTHING;

INSERT INTO lab.nf_transfer (transfer_id, source_wh, dest_wh, created_at) VALUES
    (9001, 'WH-001', 'WH-002', timestamp '2026-10-01 09:00'),
    (9002, 'WH-002', 'WH-003', timestamp '2026-10-02 10:30'),
    (9003, 'WH-003', 'WH-004', timestamp '2026-10-03 12:00'),
    (9004, 'WH-004', 'WH-005', timestamp '2026-10-04 14:15'),
    (9005, 'WH-005', 'WH-001', timestamp '2026-10-05 16:45')
ON CONFLICT (transfer_id) DO NOTHING;

WITH sample_products AS (
    SELECT product_id, row_number() OVER (ORDER BY product_id) AS rn
    FROM olist.products
    WHERE product_id IS NOT NULL
    ORDER BY product_id
    LIMIT 3
)
INSERT INTO lab.nf_transfer_item (transfer_id, product_id, qty)
SELECT transfer_id, product_id, qty
FROM (
    SELECT 9001::bigint AS transfer_id, product_id, (rn * 2)::integer AS qty, rn
    FROM sample_products
    UNION ALL
    SELECT 9002::bigint AS transfer_id, product_id, (rn * 4)::integer AS qty, rn
    FROM sample_products
    WHERE rn <= 2
) sample_items
ON CONFLICT (transfer_id, product_id) DO NOTHING;

-- Контроль ограничений и объёма примеров.
SELECT table_name, column_name, is_nullable, data_type
FROM information_schema.columns
WHERE table_schema = 'lab'
  AND table_name IN ('nf_transfer_warehouse', 'nf_transfer_product', 'nf_transfer', 'nf_transfer_item')
ORDER BY table_name, ordinal_position;

SELECT 'nf_transfer_warehouse' AS table_name, count(*) AS rows FROM lab.nf_transfer_warehouse
UNION ALL SELECT 'nf_transfer_product', count(*) FROM lab.nf_transfer_product
UNION ALL SELECT 'nf_transfer', count(*) FROM lab.nf_transfer
UNION ALL SELECT 'nf_transfer_item', count(*) FROM lab.nf_transfer_item
ORDER BY table_name;

-- В плоской таблице повторялись бы город, категория и реквизиты перевода
-- для каждой строки товара. Здесь демонстрируется их хранение в справочниках.
SELECT i.transfer_id, t.source_wh, sw.city AS source_city,
       t.dest_wh, dw.city AS dest_city, i.product_id,
       p.category_name, i.qty, t.created_at
FROM lab.nf_transfer_item i
JOIN lab.nf_transfer t ON t.transfer_id = i.transfer_id
JOIN lab.nf_transfer_warehouse sw ON sw.warehouse_id = t.source_wh
JOIN lab.nf_transfer_warehouse dw ON dw.warehouse_id = t.dest_wh
JOIN lab.nf_transfer_product p ON p.product_id = i.product_id
ORDER BY i.transfer_id, i.product_id;
