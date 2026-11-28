USE FraudLens;
GO
SELECT 'merchant_category' AS table_name, COUNT(*) AS row_count FROM core.merchant_category
UNION ALL SELECT 'merchant', COUNT(*) FROM core.merchant
UNION ALL SELECT 'location', COUNT(*) FROM core.location
UNION ALL SELECT 'customer', COUNT(*) FROM core.customer
UNION ALL SELECT 'card', COUNT(*) FROM core.card;
GO
SELECT location_type, COUNT(*) AS how_many FROM core.location GROUP BY location_type ORDER BY location_type;
GO
-- Locations with per-capita income (one per distinct customer zip)
SELECT COUNT(*) AS locations_with_income FROM core.location WHERE per_capita_income IS NOT NULL;
GO
-- Do customer home cities match the merchant-side city for the same zip?
SELECT COUNT(*) AS home_city_differs
FROM stg.users_raw u
JOIN core.location l ON l.zip_code = RIGHT('00000' + LTRIM(RTRIM(u.zipcode)), 5)
WHERE l.city <> LTRIM(RTRIM(u.city));
GO
-- Parsed columns that should never be empty
SELECT SUM(CASE WHEN credit_limit IS NULL THEN 1 ELSE 0 END) AS card_null_limit,
       SUM(CASE WHEN has_chip IS NULL THEN 1 ELSE 0 END) AS card_null_chip,
       SUM(CASE WHEN on_dark_web IS NULL THEN 1 ELSE 0 END) AS card_null_dark_web,
       SUM(CASE WHEN expires IS NULL OR account_open_date IS NULL THEN 1 ELSE 0 END) AS card_null_dates
FROM core.card;
GO
SELECT SUM(CASE WHEN yearly_income IS NULL THEN 1 ELSE 0 END) AS cust_null_income,
       SUM(CASE WHEN total_debt IS NULL THEN 1 ELSE 0 END) AS cust_null_debt,
       SUM(CASE WHEN latitude IS NULL OR longitude IS NULL THEN 1 ELSE 0 END) AS cust_null_coords
FROM core.customer;
GO