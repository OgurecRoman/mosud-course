-- На каждого клиента нужна одна строка. Город выбран как минимум
-- по сортировке «C» среди географических записей с тем же почтовым префиксом.
CREATE TEMP VIEW lab14_original AS
SELECT c.customer_id, c.customer_zip_code_prefix,
       min(g.geolocation_city COLLATE "C") AS geo_city
FROM olist.customers c
LEFT JOIN olist.geolocation g ON g.geolocation_zip_code_prefix = c.customer_zip_code_prefix
GROUP BY c.customer_id, c.customer_zip_code_prefix;

CREATE TEMP VIEW lab14_optimized AS
WITH geo_by_prefix AS (
    SELECT geolocation_zip_code_prefix,
           min(geolocation_city COLLATE "C") AS geo_city
    FROM olist.geolocation
    WHERE geolocation_zip_code_prefix IS NOT NULL
    GROUP BY geolocation_zip_code_prefix
)
SELECT c.customer_id, c.customer_zip_code_prefix, g.geo_city
FROM olist.customers c
LEFT JOIN geo_by_prefix g ON g.geolocation_zip_code_prefix = c.customer_zip_code_prefix;

EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM lab14_original;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM lab14_optimized;

-- Проверяем значения и кратность строк в обе стороны.
WITH original AS MATERIALIZED (SELECT * FROM lab14_original),
     optimized AS MATERIALIZED (SELECT * FROM lab14_optimized)
SELECT (SELECT count(*) FROM original) AS original_rows,
       (SELECT count(*) FROM optimized) AS optimized_rows,
       (SELECT count(*) FROM (TABLE original EXCEPT ALL TABLE optimized) AS diff) AS original_minus_optimized,
       (SELECT count(*) FROM (TABLE optimized EXCEPT ALL TABLE original) AS diff) AS optimized_minus_original;
