USE FraudLens;
GO
SELECT COUNT(*) AS total_rows, MIN(transaction_id) AS first_id, MAX(transaction_id) AS last_id
FROM dw.fact_transaction;
GO
-- Totals in the warehouse must equal totals in core
SELECT (SELECT SUM(amount) FROM core.card_transaction) AS core_amount,
       (SELECT SUM(amount) FROM dw.fact_transaction)   AS dw_amount,
       (SELECT COUNT(*) FROM core.card_transaction WHERE is_fraud = 1) AS core_fraud,
       (SELECT SUM(CAST(fraud_flag AS INT)) FROM dw.fact_transaction)  AS dw_fraud,
       (SELECT SUM(amount) FROM core.card_transaction WHERE is_fraud = 1) AS core_fraud_amount,
       (SELECT SUM(fraud_amount) FROM dw.fact_transaction)             AS dw_fraud_amount,
       (SELECT COUNT(*) FROM core.transaction_error)                   AS core_error_rows,
       (SELECT SUM(CAST(error_count AS INT)) FROM dw.fact_transaction) AS dw_error_count;
GO
-- No transaction should point at an Unknown member
SELECT COUNT(*) AS rows_with_unknown_key
FROM dw.fact_transaction
WHERE customer_key = -1 OR card_key = -1 OR merchant_key = -1 OR merchant_geography_key = -1
   OR home_geography_key = -1 OR mcc_key = -1 OR profile_key = -1 OR error_combination_key = -1;
GO
SELECT p.home_vs_merchant, COUNT(*) AS transactions
FROM dw.fact_transaction f
JOIN dw.dim_transaction_profile p ON p.profile_key = f.profile_key
GROUP BY p.home_vs_merchant ORDER BY p.home_vs_merchant;
GO
SELECT SUM(CAST(p.is_refund AS INT)) AS refunds, SUM(CAST(p.channel_city_mismatch AS INT)) AS channel_mismatches
FROM dw.fact_transaction f
JOIN dw.dim_transaction_profile p ON p.profile_key = f.profile_key;
GO
-- First business result straight from the star schema: fraud rate by channel
SELECT p.channel,
       COUNT(*) AS transactions,
       SUM(CAST(f.fraud_flag AS INT)) AS fraud,
       CAST(100.0 * SUM(CAST(f.fraud_flag AS INT)) / COUNT(*) AS DECIMAL(6,3)) AS fraud_pct
FROM dw.fact_transaction f
JOIN dw.dim_transaction_profile p ON p.profile_key = f.profile_key
GROUP BY p.channel ORDER BY p.channel;
GO
EXEC sp_spaceused 'dw.fact_transaction';
GO