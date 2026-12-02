-- Nivell 1:
-- Exercici 1:

SELECT *
FROM `sprint3_silver.transactions_clean` AS t
JOIN `sprint3_silver.companies_clean` AS c ON t.business_id = c.company_id
WHERE DATE(t.timestamp) = '2022-03-12' AND c.country = 'Germany'; 

-- Exercici 2:

CREATE OR REPLACE TABLE `sprint3_silver.transactions_recent` AS
SELECT
  * EXCEPT (timestamp),
  TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL CAST(RAND() * 50 AS INT64) DAY) AS timestamp
FROM `sprint3_silver.transactions_clean`;

CREATE OR REPLACE TABLE `sprint3_gold.fact_transactions_optimized` 
PARTITION BY DATE(timestamp)
CLUSTER BY business_id
AS
SELECT * FROM `sprint3_silver.transactions_recent`;

-- Exercici 3:

SELECT *
FROM `sprint3_silver.transactions_recent`
WHERE timestamp >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 30 DAY);

SELECT *
FROM `sprint3_gold.fact_transactions_optimized`
WHERE timestamp >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 30 DAY);

-- Exercici 4:

CREATE MATERIALIZED VIEW `sprint3_gold.mv_daily_sales` 
OPTIONS (
  refresh_interval_minutes = 60
)
AS
SELECT DATE(timestamp) AS sales_date, SUM(CAST(amount AS NUMERIC)) AS total_amount
FROM `sprint3_gold.fact_transactions_optimized`
WHERE declined = 0
GROUP BY DATE(timestamp);

SELECT *
FROM `sprint3_gold.mv_daily_sales`
ORDER BY sales_date DESC;

-- Nivell 2:
-- Exercici 1:

WITH vip_stats AS (
  SELECT  user_id, 
          ROUND(SUM(amount), 2) AS total_spent,
          COUNT(amount) AS total_transactions,
          ROUND(AVG(amount), 2) AS mean_purchase,
          MAX(amount) AS max_purchase
  FROM `sprint3_silver.transactions_clean`
  WHERE declined = 0
  GROUP BY user_id
  HAVING SUM(amount) > 500
)
SELECT  v.user_id, CONCAT(u.name, ' ', u.surname) AS full_namej, u.email, 
        v.total_transactions, v.mean_purchase, v.max_purchase, v.total_spent
FROM vip_stats AS v
LEFT JOIN `sprint3_silver.users_combined` AS u ON v.user_id = u.user_id
ORDER BY v.total_spent DESC;

-- Exercici 2:

SELECT  sales_date, total_amount AS sales_today,
        LAG(total_amount) OVER (ORDER BY sales_date) AS yesterday_sales,
        ROUND(total_amount / LAG(total_amount) OVER (ORDER BY sales_date) * 100 - 100, 2) AS percentual_diff
FROM `sprint3_gold.mv_daily_sales`
ORDER BY sales_date;

-- Exercici 3:

SELECT  sales_date,
        total_amount AS sales_today,
        SUM(total_amount) OVER (
          PARTITION BY EXTRACT(YEAR FROM sales_date)
          ORDER BY sales_date
          ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        )  AS year_to_date
FROM `sprint3_gold.mv_daily_sales`
ORDER BY sales_date;

-- Exercici 4:

WITH first_purchases AS (
  SELECT  user_id, DATE(timestamp) AS third_purchase_date, amount,
          ROUND(AVG(amount) OVER (
            PARTITION BY user_id
            ORDER BY timestamp
            ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
          ), 2) AS mean_first_three
  FROM `sprint3_silver.transactions_clean`
  WHERE declined = 0 
  QUALIFY ROW_NUMBER() OVER (PARTITION BY user_id ORDER BY timestamp) = 3
)
SELECT  f.user_id, 
        CONCAT(u.name, ' ', u.surname) AS full_name, 
        u.email, 
        f.third_purchase_date,
        f.amount AS thrid_purchase_amount, 
        f.mean_first_three
FROM first_purchases AS f
JOIN `sprint3_silver.users_combined` AS u USING (user_id)
ORDER BY f.third_purchase_date;

-- Nivell 3:
-- Exercici 1:

CREATE OR REPLACE TABLE `sprint3_gold.dim_transactions_flat` AS
SELECT  t.transaction_id, 
        t.timestamp, 
        t.amount AS ticket_price, 
        product_id, 
        p.name AS product_name, 
        p.price AS product_price
FROM `sprint3_silver.transactions_clean` as t
CROSS JOIN UNNEST(t.product_ids) AS product_id
LEFT JOIN `sprint3_silver.products_clean`AS p USING (product_id)
WHERE declined = 0;

SELECT * 
FROM `sprint3_gold.dim_transactions_flat`
ORDER BY transaction_id;

-- Exercici 2:

SELECT COUNTIF(product_name IS NULL)
FROM `sprint3_gold.dim_transactions_flat`;

SELECT product_id, product_name, COUNT(*) AS total_sold
FROM `sprint3_gold.dim_transactions_flat`
GROUP BY product_id, product_name
QUALIFY RANK() OVER (ORDER BY COUNT(*) DESC) <= 5
ORDER BY total_sold DESC;

-- Exercici 3:

CREATE OR REPLACE FUNCTION `sprint3_gold.calculate_tax` (price FLOAT64)
RETURNS FLOAT64
AS (
  ROUND(price * 1.21, 2)
);

CREATE OR REPLACE TABLE `sprint3_gold.dim_transactions_flat` AS
SELECT  t.transaction_id, 
        t.timestamp, 
        t.amount AS ticket_price, 
        product_id, 
        p.name AS product_name, 
        p.price AS product_price,
        `sprint3_gold.calculate_tax`(p.price) AS product_price_tax_inc
FROM `sprint3_silver.transactions_clean` as t
CROSS JOIN UNNEST(t.product_ids) AS product_id
LEFT JOIN `sprint3_silver.products_clean`AS p USING (product_id)
WHERE declined = 0;

SELECT DISTINCT product_id, product_price, product_price_tax_inc
FROM `sprint3_gold.dim_transactions_flat`;
