USE FraudLens;
GO
SELECT 'dim_date' AS dimension, COUNT(*) AS row_count FROM dw.dim_date
UNION ALL SELECT 'dim_time', COUNT(*) FROM dw.dim_time
UNION ALL SELECT 'dim_customer', COUNT(*) FROM dw.dim_customer
UNION ALL SELECT 'dim_card', COUNT(*) FROM dw.dim_card
UNION ALL SELECT 'dim_merchant', COUNT(*) FROM dw.dim_merchant
UNION ALL SELECT 'dim_geography', COUNT(*) FROM dw.dim_geography
UNION ALL SELECT 'dim_mcc', COUNT(*) FROM dw.dim_mcc
UNION ALL SELECT 'dim_transaction_profile', COUNT(*) FROM dw.dim_transaction_profile
UNION ALL SELECT 'dim_error_combination', COUNT(*) FROM dw.dim_error_combination;
GO
SELECT MIN(full_date) AS first_day, MAX(full_date) AS last_day,
       SUM(CASE WHEN is_partial_year = 1 THEN 1 ELSE 0 END) AS partial_year_days
FROM dw.dim_date;
GO
SELECT fico_band, COUNT(*) AS customers FROM dw.dim_customer WHERE customer_key > 0 GROUP BY fico_band ORDER BY fico_band;
GO
SELECT age_band, COUNT(*) AS customers FROM dw.dim_customer WHERE customer_key > 0 GROUP BY age_band ORDER BY age_band;
GO
SELECT merchant_scope, COUNT(*) AS merchants FROM dw.dim_merchant WHERE merchant_key > 0 GROUP BY merchant_scope ORDER BY merchant_scope;
GO
SELECT error_combination_key, error_text, error_count FROM dw.dim_error_combination WHERE error_combination_key > 0 ORDER BY error_count, error_text;
GO