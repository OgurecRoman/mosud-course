-- Транзакционная копия сохраняет объём данных и использует общие буферы.
BEGIN;
CREATE SCHEMA IF NOT EXISTS lab;
SET LOCAL search_path = lab, pg_catalog;
CREATE TABLE lab.geo_index_lab AS SELECT * FROM olist.geolocation;
ANALYZE geo_index_lab;

SELECT count(*) AS total_rows,
       count(*) FILTER (WHERE geolocation_state = 'AC' AND geolocation_city = 'xapuri') AS selected_rows
FROM geo_index_lab;

-- До создания индекса.
EXPLAIN (ANALYZE, BUFFERS)
SELECT geolocation_zip_code_prefix, geolocation_lat, geolocation_lng
FROM geo_index_lab
WHERE geolocation_state = 'AC' AND geolocation_city = 'xapuri';

-- B-tree (штат, город): оба условия равенства, штат также служит ведущим префиксом.
CREATE INDEX idx_lab13_state_city ON geo_index_lab (geolocation_state, geolocation_city);
ANALYZE geo_index_lab;

EXPLAIN (ANALYZE, BUFFERS)
SELECT geolocation_zip_code_prefix, geolocation_lat, geolocation_lng
FROM geo_index_lab
WHERE geolocation_state = 'AC' AND geolocation_city = 'xapuri';

-- Низкая селективность: перечислены все 27 федеральных единиц.
EXPLAIN (ANALYZE, BUFFERS)
SELECT geolocation_zip_code_prefix, geolocation_lat, geolocation_lng
FROM geo_index_lab
WHERE geolocation_state IN ('AC', 'AL', 'AP', 'AM', 'BA', 'CE', 'DF', 'ES', 'GO',
    'MA', 'MT', 'MS', 'MG', 'PA', 'PB', 'PR', 'PE', 'PI', 'RJ', 'RN', 'RS',
    'RO', 'RR', 'SC', 'SP', 'SE', 'TO');

SELECT pg_size_pretty(pg_relation_size('lab.idx_lab13_state_city')) AS btree_size;
DROP INDEX IF EXISTS lab.idx_lab13_state_city;

-- Частичный B-tree (город) WHERE штат = 'AC'.
CREATE INDEX idx_lab13_ac_city ON geo_index_lab (geolocation_city)
WHERE geolocation_state = 'AC';
ANALYZE geo_index_lab;

EXPLAIN (ANALYZE, BUFFERS)
SELECT geolocation_zip_code_prefix, geolocation_lat, geolocation_lng
FROM geo_index_lab
WHERE geolocation_state = 'AC' AND geolocation_city = 'xapuri';

SELECT pg_size_pretty(pg_relation_size('lab.idx_lab13_ac_city')) AS partial_size;
DROP INDEX IF EXISTS lab.idx_lab13_ac_city;
ROLLBACK;
