-- Diagnose why rows in the first batch do not find a location.
USE FraudLens;
GO

SELECT l.location_id,
       l.city,
       COALESCE(CAST(l.state_code AS VARCHAR(50)), l.country, '') AS state_key,
       ISNULL(l.zip_code, '') AS zip_key
INTO #locmap
FROM core.location l;
GO

-- How many rows of the first batch find a location? (batch size is 2,000,000)
SELECT COUNT(*) AS matched_rows_in_first_batch
FROM stg.card_transaction_raw s
CROSS APPLY (SELECT
    LTRIM(RTRIM(s.merchant_city)) AS city_key,
    ISNULL(NULLIF(LTRIM(RTRIM(s.merchant_state)), ''), '') AS state_key,
    ISNULL(RIGHT('00000' + LEFT(NULLIF(LTRIM(RTRIM(s.zip)), ''),
           CHARINDEX('.', NULLIF(LTRIM(RTRIM(s.zip)), '') + '.') - 1), 5), '') AS zip_key
) k
JOIN #locmap m
  ON m.city = k.city_key AND m.state_key = k.state_key AND m.zip_key = k.zip_key
WHERE s.row_id BETWEEN 1 AND 2000000;
GO

-- Which location keys fail to match, and how often?
SELECT TOP 10 k.city_key, k.state_key, k.zip_key, COUNT(*) AS unmatched_rows
FROM stg.card_transaction_raw s
CROSS APPLY (SELECT
    LTRIM(RTRIM(s.merchant_city)) AS city_key,
    ISNULL(NULLIF(LTRIM(RTRIM(s.merchant_state)), ''), '') AS state_key,
    ISNULL(RIGHT('00000' + LEFT(NULLIF(LTRIM(RTRIM(s.zip)), ''),
           CHARINDEX('.', NULLIF(LTRIM(RTRIM(s.zip)), '') + '.') - 1), 5), '') AS zip_key
) k
LEFT JOIN #locmap m
  ON m.city = k.city_key AND m.state_key = k.state_key AND m.zip_key = k.zip_key
WHERE s.row_id BETWEEN 1 AND 2000000
  AND m.location_id IS NULL
GROUP BY k.city_key, k.state_key, k.zip_key
ORDER BY COUNT(*) DESC;
GO

-- Duplicate keys in the lookup would multiply rows
SELECT COUNT(*) AS duplicate_lookup_keys
FROM (SELECT city, state_key, zip_key
      FROM #locmap
      GROUP BY city, state_key, zip_key
      HAVING COUNT(*) > 1) d;
GO