USE FraudLens;
GO
SELECT g.state_code, g.city, g.zip_code,
       (SELECT COUNT(*) FROM dw.fact_transaction f
        WHERE f.merchant_geography_key = g.geography_key) AS transactions
FROM dw.dim_geography g
WHERE g.location_type = 'US'
  AND NOT EXISTS (SELECT 1 FROM dq.valid_state_code v WHERE v.state_code = g.state_code);
GO