CREATE SCHEMA IF NOT EXISTS lab;

-- Одна строка на заказ, включая заказы без позиций.
CREATE OR REPLACE VIEW lab.v_order_summary AS
SELECT o.order_id, o.order_purchase_timestamp, c.customer_state,
       count(i.order_item_id) AS item_count,
       coalesce(sum(coalesce(i.price, 0) + coalesce(i.freight_value, 0)), 0) AS total
FROM olist.orders o
JOIN olist.customers c ON c.customer_id = o.customer_id
LEFT JOIN olist.order_items i ON i.order_id = o.order_id
GROUP BY o.order_id, o.order_purchase_timestamp, c.customer_state;

CREATE MATERIALIZED VIEW IF NOT EXISTS lab.mv_monthly_state_sales AS
SELECT date_trunc('month', order_purchase_timestamp)::date AS month, customer_state,
       count(*) AS order_count, sum(total) AS sales
FROM lab.v_order_summary
WHERE order_purchase_timestamp IS NOT NULL AND customer_state IS NOT NULL
GROUP BY 1, 2;

REFRESH MATERIALIZED VIEW lab.mv_monthly_state_sales;

-- Доля GO в продажах за месяц и изменение продаж к предыдущему доступному месяцу.
WITH monthly_totals AS (
    SELECT month, sum(sales) AS country_sales
    FROM lab.mv_monthly_state_sales
    GROUP BY month
), go_sales AS (
    SELECT month, order_count, sales
    FROM lab.mv_monthly_state_sales
    WHERE customer_state = 'GO'
), month_comparison AS (
    SELECT month, order_count, sales, lag(sales) OVER (ORDER BY month) AS previous_sales
    FROM go_sales
)
SELECT m.month, m.order_count, m.sales, m.sales - m.previous_sales AS sales_change,
       round(100 * m.sales / nullif(t.country_sales, 0), 2) AS share_pct
FROM month_comparison m JOIN monthly_totals t USING (month)
ORDER BY m.month;

CREATE TABLE IF NOT EXISTS lab.geo_tree (
    node_id text PRIMARY KEY,
    parent_id text REFERENCES lab.geo_tree(node_id),
    node_type text NOT NULL CHECK (node_type IN ('country', 'state', 'city')),
    node_name text NOT NULL
);

BEGIN;
DELETE FROM lab.geo_tree;
INSERT INTO lab.geo_tree VALUES ('BR', NULL, 'country', 'Brazil');
INSERT INTO lab.geo_tree
SELECT DISTINCT 'ST:' || customer_state, 'BR', 'state', customer_state
FROM olist.customers
WHERE nullif(btrim(customer_state), '') IS NOT NULL;

WITH city_counts AS (
    SELECT customer_state AS state, btrim(customer_city) AS city, count(*) AS clients
    FROM olist.customers
    WHERE nullif(btrim(customer_state), '') IS NOT NULL
      AND nullif(btrim(customer_city), '') IS NOT NULL
    GROUP BY 1, 2
), ranked AS (
    SELECT *, row_number() OVER (PARTITION BY state ORDER BY clients DESC, city COLLATE "C") AS rn
    FROM city_counts
)
INSERT INTO lab.geo_tree
SELECT 'CT:' || state || ':' || city, 'ST:' || state, 'city', city
FROM ranked
WHERE rn <= 20;
COMMIT;

-- Поддерево GO. Массив содержит посещённые вершины.
WITH RECURSIVE tree AS (
    SELECT node_id, node_name, 0 AS depth, ARRAY[node_id] AS visited
    FROM lab.geo_tree WHERE node_id = 'ST:GO'
    UNION ALL
    SELECT c.node_id, c.node_name, t.depth + 1, t.visited || c.node_id
    FROM tree t JOIN lab.geo_tree c ON c.parent_id = t.node_id
    WHERE NOT c.node_id = ANY(t.visited)
)
SELECT depth, node_id, array_to_string(visited, ' / ') AS path, node_name
FROM tree ORDER BY depth, node_id;

-- Цепочка от Гоянии до BR.
WITH RECURSIVE ancestors AS (
    SELECT node_id, parent_id, node_name, 0 AS depth, ARRAY[node_id] AS visited
    FROM lab.geo_tree WHERE node_id = 'CT:GO:goiania'
    UNION ALL
    SELECT p.node_id, p.parent_id, p.node_name, a.depth + 1, a.visited || p.node_id
    FROM ancestors a JOIN lab.geo_tree p ON p.node_id = a.parent_id
    WHERE NOT p.node_id = ANY(a.visited)
)
SELECT depth, node_id, array_to_string(visited, ' / ') AS path, node_name
FROM ancestors ORDER BY depth;

WITH RECURSIVE descendants AS (
    SELECT node_id AS state_id, node_id, 0 AS depth, ARRAY[node_id] AS visited
    FROM lab.geo_tree WHERE node_type = 'state'
    UNION ALL
    SELECT d.state_id, c.node_id, d.depth + 1, d.visited || c.node_id
    FROM descendants d JOIN lab.geo_tree c ON c.parent_id = d.node_id
    WHERE NOT c.node_id = ANY(d.visited)
)
SELECT state_id, count(*) FILTER (WHERE depth > 0) AS descendant_count
FROM descendants GROUP BY state_id ORDER BY state_id;

-- Искусственный цикл BR → GO → BR, только во временной копии.
BEGIN;
CREATE TEMP TABLE geo_cycle ON COMMIT DROP AS TABLE lab.geo_tree;
UPDATE geo_cycle SET parent_id = 'ST:GO' WHERE node_id = 'BR';
WITH RECURSIVE walk AS (
    SELECT node_id, ARRAY[node_id] AS visited, false AS is_cycle
    FROM geo_cycle WHERE node_id = 'BR'
    UNION ALL
    SELECT c.node_id, w.visited || c.node_id, c.node_id = ANY(w.visited)
    FROM walk w JOIN geo_cycle c ON c.parent_id = w.node_id
    WHERE NOT w.is_cycle
)
SELECT array_to_string(visited, ' / ') AS cycle_path FROM walk WHERE is_cycle;
COMMIT;
