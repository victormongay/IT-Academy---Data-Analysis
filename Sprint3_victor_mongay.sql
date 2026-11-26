-- Nivell 1:
-- Exercici 1:

CREATE SCHEMA `sprint3-analytics-victor.sprint3.silver`
OPTIONS (location = 'EU');

-- Exercici 2:

CREATE OR REPLACE EXTERNAL TABLE `sprint3-analytics-victor.sprint3_bronze.transactions_raw`
OPTIONS (
  format = 'CSV',
  uris = ['gs://bootcamp-data-analytics-public/ERP/transactions.csv'],
  field_delimiter = ';'
);

CREATE OR REPLACE EXTERNAL TABLE `sprint3-analytics-victor.sprint3_bronze.companies_raw` (
  company_id      STRING,
  company_name    STRING,
  phone           STRING,
  email           STRING,
  country         STRING,
  website         STRING
)
OPTIONS (
  format = 'CSV',
  uris = ['gs://bootcamp-data-analytics-public/ERP/companies.csv'],
  skip_leading_rows = 1
);

CREATE OR REPLACE EXTERNAL TABLE `sprint3-analytics-victor.sprint3_bronze.american_users_raw`
OPTIONS (
  format = 'CSV',
  uris = ['gs://bootcamp-data-analytics-public/CRM/american_users.csv']
);

CREATE OR REPLACE EXTERNAL TABLE `sprint3-analytics-victor.sprint3_bronze.european_users_raw`
OPTIONS (
  format = 'CSV',
  uris = ['gs://bootcamp-data-analytics-public/CRM/european_users.csv']
);

CREATE OR REPLACE EXTERNAL TABLE `sprint3-analytics-victor.sprint3_bronze.credit_cards_raw`
OPTIONS (
  format = 'CSV',
  uris = ['gs://bootcamp-data-analytics-public/CRM/credit_cards.csv']
);

-- Exercici 4:

CREATE OR REPLACE TABLE `sprint3-analytics-victor.sprint3_bronze.transactions_raw_native`
AS
SELECT * FROM `sprint3-analytics-victor.sprint3_bronze.transactions_raw`;

-- Exercici 5:
WITH five_days AS (
  SELECT  DATE(timestamp) AS dates,
          ROUND(SUM(amount), 2) AS income,
          RANK() OVER (ORDER BY SUM(amount) DESC) AS ranking
  FROM `sprint3_bronze.transactions_raw_native`
  WHERE EXTRACT(YEAR FROM timestamp) = 2021 
  AND declined = 0
  GROUP BY dates
)
SELECT dates, income
FROM five_days
WHERE ranking <= 5
ORDER BY ranking;

--Exercici 6:

SELECT c.company_name, c.country, DATE(t.timestamp) AS sale_date
FROM `sprint3_bronze.transactions_raw_native` AS t
JOIN `sprint3_bronze.companies_raw`AS c ON t.business_id = c.company_id
WHERE t.amount BETWEEN 100 AND 200 AND declined = 0
AND DATE(t.timestamp) IN ('2015-04-29', '2018-07-20', '2024-03-13')
ORDER BY t.amount DESC;

-- Nivell 2:
-- Exercici 1:

CREATE OR REPLACE TABLE `sprint3_silver.products_clean` AS
SELECT 
    id AS product_id,
    product_name AS name,
    price,
    colour,
    weight,
    CAST(REPLACE(warehouse_id, 'WH-', '') AS INT64) AS warehouse_id,
    category,
    brand,
    cost,
    launch_date
FROM `sprint3_bronze.products_raw`;

-- Exercici 2:

CREATE OR REPLACE TABLE `sprint3_silver.transactions_clean`AS
SELECT
    id AS transaction_id,
    card_id,
    business_id,
    timestamp,
    IFNULL(SAFE_CAST(amount AS FLOAT64), 0) AS amount,
    declined,
    ARRAY(
      SELECT CAST(TRIM(p) AS INT64)
      FROM UNNEST(SPLIT(product_ids, ',')) AS p
    ) AS product_ids,
    user_id,
    SAFE_CAST(lat AS FLOAT64) AS lat,
    SAFE_CAST(longitude AS FLOAT64) AS longitude
FROM `sprint3_bronze.transactions_raw_native`;

-- Exercici 3:

SELECT a.id
FROM `sprint3_bronze.american_users_raw` AS a
JOIN `sprint3_bronze.european_users_raw` AS e ON a.id = e.id; 


CREATE OR REPLACE TABLE `sprint3_silver.users_combined` AS
SELECT 
    id AS user_id,
    name,
    surname,
    phone,
    email,
    PARSE_DATE('%b %e, %Y', birth_date) AS birth_date,
    country,
    city,
    postal_code,
    address,
    'North America' AS origin
FROM `sprint3_bronze.american_users_raw`

UNION ALL

SELECT
    id AS user_id,
    name,
    surname,
    phone,
    email,
    PARSE_DATE('%b %e, %Y', birth_date) AS birth_date,
    country,
    city,
    postal_code,
    address,
    'Europe' AS origin
FROM `sprint3_bronze.european_users_raw`;

-- Exercici 4:

CREATE OR REPLACE TABLE `sprint3_silver.companies_clean` AS
SELECT * FROM `sprint3_bronze.companies_raw`;

CREATE OR REPLACE TABLE `sprint3_silver.credit_cards_clean` AS
SELECT
  id AS card_id,
  user_id,
  iban,
  pan,
  CAST(pin AS STRING) AS pin,
  CAST(cvv AS STRING) AS cvv,
  track1,
  track2,
  expiring_date
FROM `sprint3_bronze.credit_cards_raw`;

-- Nivell 3
-- Exercici 1

CREATE OR REPLACE VIEW `sprint3_gold.v_marketing_kpis` AS
  SELECT  c.company_name, c.phone, c.country, 
          ROUND(AVG(t.amount), 2) AS purchase_mean,
          CASE
            WHEN AVG(t.amount) > 260 THEN 'Premium'
            ELSE 'Standard'
          END AS client_tier
  FROM `sprint3_silver.companies_clean` AS c
  JOIN `sprint3_silver.transactions_clean` AS t ON c.company_id = t.business_id
  WHERE t.declined = 0
  GROUP BY c.company_name, c.phone, c.country;

SELECT *
FROM `sprint3_gold.v_marketing_kpis`
ORDER BY client_tier, purchase_mean DESC;

-- Exercici 2

CREATE OR REPLACE TABLE `sprint3_gold.product_sales_ranking` AS
WITH sold_products AS (
  SELECT p_id
  FROM `sprint3_silver.transactions_clean` AS t,
       UNNEST(t.product_ids) AS p_id
  WHERE t.declined = 0
)
SELECT p.product_id, p.name, p.price, p.colour, COUNT(s.p_id) AS total_sold
FROM `sprint3_silver.products_clean` AS p
LEFT JOIN sold_products AS s ON p.product_id = s.p_id
GROUP BY p.product_id, p.name, p.price, p.colour;

SELECT *
FROM `sprint3_gold.product_sales_ranking`
ORDER BY total_sold DESC;
