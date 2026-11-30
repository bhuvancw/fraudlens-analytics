-- FraudLens: run all model validation checks and log the results.
-- Each check is an (expected, actual) pair. PASS when they are equal, FAIL otherwise,
-- INFO when the check is only informative.

USE FraudLens;
GO

CREATE OR ALTER PROCEDURE dq.usp_run_model_checks
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @run_id INT;
    INSERT INTO dq.check_run DEFAULT VALUES;
    SET @run_id = SCOPE_IDENTITY();

    CREATE TABLE #r (
        check_group    VARCHAR(30)   NOT NULL,
        check_name     VARCHAR(100)  NOT NULL,
        expected_value DECIMAL(20,2) NULL,
        actual_value   DECIMAL(20,2) NULL,
        is_info        BIT           NOT NULL
    );

    -- 1. Reconciliation: counts and totals agree across layers
    INSERT INTO #r
    SELECT 'Reconciliation', 'staging rows = core transactions',
           (SELECT COUNT(*) FROM stg.card_transaction_raw), (SELECT COUNT(*) FROM core.card_transaction), 0
    UNION ALL SELECT 'Reconciliation', 'core transactions = fact rows',
           (SELECT COUNT(*) FROM core.card_transaction), (SELECT COUNT(*) FROM dw.fact_transaction), 0
    UNION ALL SELECT 'Reconciliation', 'staging users = current customer versions',
           (SELECT COUNT(*) FROM stg.users_raw),
           (SELECT COUNT(*) FROM dw.dim_customer WHERE customer_key > 0 AND is_current = 1), 0
    UNION ALL SELECT 'Reconciliation', 'staging cards = dim_card',
           (SELECT COUNT(*) FROM stg.cards_raw), (SELECT COUNT(*) FROM dw.dim_card WHERE card_key > 0), 0
    UNION ALL SELECT 'Reconciliation', 'core amount = fact amount',
           (SELECT SUM(amount) FROM core.card_transaction), (SELECT SUM(amount) FROM dw.fact_transaction), 0
    UNION ALL SELECT 'Reconciliation', 'core fraud count = fact fraud count',
           (SELECT COUNT(*) FROM core.card_transaction WHERE is_fraud = 1),
           (SELECT SUM(CAST(fraud_flag AS INT)) FROM dw.fact_transaction), 0
    UNION ALL SELECT 'Reconciliation', 'core fraud amount = fact fraud amount',
           (SELECT SUM(amount) FROM core.card_transaction WHERE is_fraud = 1),
           (SELECT SUM(fraud_amount) FROM dw.fact_transaction), 0
    UNION ALL SELECT 'Reconciliation', 'core error rows = fact error count',
           (SELECT COUNT(*) FROM core.transaction_error),
           (SELECT SUM(CAST(error_count AS INT)) FROM dw.fact_transaction), 0;

    -- 2. Grain and duplicate keys
    INSERT INTO #r
    SELECT 'Grain', 'duplicate transaction_id in fact', 0,
           (SELECT COUNT(*) - COUNT(DISTINCT transaction_id) FROM dw.fact_transaction), 0
    UNION ALL SELECT 'Grain', 'customers without exactly one current version', 0,
           (SELECT COUNT(*) FROM (SELECT customer_id FROM dw.dim_customer WHERE customer_key > 0
                                  GROUP BY customer_id
                                  HAVING SUM(CAST(is_current AS INT)) <> 1) x), 0
    UNION ALL SELECT 'Grain', 'duplicate card business keys', 0,
           (SELECT COUNT(*) FROM (SELECT customer_id, card_index FROM dw.dim_card
                                  GROUP BY customer_id, card_index HAVING COUNT(*) > 1) x), 0
    UNION ALL SELECT 'Grain', 'duplicate merchant ids', 0,
           (SELECT COUNT(*) FROM (SELECT merchant_id FROM dw.dim_merchant
                                  GROUP BY merchant_id HAVING COUNT(*) > 1) x), 0
    UNION ALL SELECT 'Grain', 'duplicate location ids in dim_geography', 0,
           (SELECT COUNT(*) FROM (SELECT location_id FROM dw.dim_geography
                                  GROUP BY location_id HAVING COUNT(*) > 1) x), 0
    UNION ALL SELECT 'Grain', 'repeated (customer, card, time, merchant, amount) groups', NULL,
           (SELECT COUNT(*) FROM (SELECT customer_id, card_index, transaction_datetime, merchant_id, amount
                                  FROM core.card_transaction
                                  GROUP BY customer_id, card_index, transaction_datetime, merchant_id, amount
                                  HAVING COUNT(*) > 1) x), 1;

    -- 3. Integrity: orphans, unknown members and null keys in the fact table
    INSERT INTO #r
    SELECT 'Integrity', 'orphan date_key', 0,
           (SELECT COUNT(*) FROM dw.fact_transaction f
            WHERE NOT EXISTS (SELECT 1 FROM dw.dim_date d WHERE d.date_key = f.date_key)), 0
    UNION ALL SELECT 'Integrity', 'orphan time_key', 0,
           (SELECT COUNT(*) FROM dw.fact_transaction f
            WHERE NOT EXISTS (SELECT 1 FROM dw.dim_time d WHERE d.time_key = f.time_key)), 0
    UNION ALL SELECT 'Integrity', 'orphan customer_key', 0,
           (SELECT COUNT(*) FROM dw.fact_transaction f
            WHERE NOT EXISTS (SELECT 1 FROM dw.dim_customer d WHERE d.customer_key = f.customer_key)), 0
    UNION ALL SELECT 'Integrity', 'orphan card_key', 0,
           (SELECT COUNT(*) FROM dw.fact_transaction f
            WHERE NOT EXISTS (SELECT 1 FROM dw.dim_card d WHERE d.card_key = f.card_key)), 0
    UNION ALL SELECT 'Integrity', 'orphan merchant_key', 0,
           (SELECT COUNT(*) FROM dw.fact_transaction f
            WHERE NOT EXISTS (SELECT 1 FROM dw.dim_merchant d WHERE d.merchant_key = f.merchant_key)), 0
    UNION ALL SELECT 'Integrity', 'orphan merchant_geography_key', 0,
           (SELECT COUNT(*) FROM dw.fact_transaction f
            WHERE NOT EXISTS (SELECT 1 FROM dw.dim_geography d WHERE d.geography_key = f.merchant_geography_key)), 0
    UNION ALL SELECT 'Integrity', 'orphan home_geography_key', 0,
           (SELECT COUNT(*) FROM dw.fact_transaction f
            WHERE NOT EXISTS (SELECT 1 FROM dw.dim_geography d WHERE d.geography_key = f.home_geography_key)), 0
    UNION ALL SELECT 'Integrity', 'orphan mcc_key', 0,
           (SELECT COUNT(*) FROM dw.fact_transaction f
            WHERE NOT EXISTS (SELECT 1 FROM dw.dim_mcc d WHERE d.mcc_key = f.mcc_key)), 0
    UNION ALL SELECT 'Integrity', 'orphan profile_key', 0,
           (SELECT COUNT(*) FROM dw.fact_transaction f
            WHERE NOT EXISTS (SELECT 1 FROM dw.dim_transaction_profile d WHERE d.profile_key = f.profile_key)), 0
    UNION ALL SELECT 'Integrity', 'orphan error_combination_key', 0,
           (SELECT COUNT(*) FROM dw.fact_transaction f
            WHERE NOT EXISTS (SELECT 1 FROM dw.dim_error_combination d
                              WHERE d.error_combination_key = f.error_combination_key)), 0
    UNION ALL SELECT 'Integrity', 'fact rows pointing at an Unknown member', 0,
           (SELECT COUNT(*) FROM dw.fact_transaction
            WHERE customer_key = -1 OR card_key = -1 OR merchant_key = -1 OR merchant_geography_key = -1
               OR home_geography_key = -1 OR mcc_key = -1 OR profile_key = -1 OR error_combination_key = -1), 0
    UNION ALL SELECT 'Integrity', 'fact rows with a null key', 0,
           (SELECT COUNT(*) FROM dw.fact_transaction
            WHERE date_key IS NULL OR time_key IS NULL OR customer_key IS NULL OR card_key IS NULL
               OR merchant_key IS NULL OR merchant_geography_key IS NULL OR home_geography_key IS NULL
               OR mcc_key IS NULL OR profile_key IS NULL OR error_combination_key IS NULL), 0;

    -- 4. Slowly changing dimension: customer versions
    INSERT INTO #r
    SELECT 'SCD', 'overlapping customer versions', 0,
           (SELECT COUNT(*) FROM dw.dim_customer a
            JOIN dw.dim_customer b ON a.customer_id = b.customer_id AND a.customer_key < b.customer_key
                                  AND a.effective_from <= b.effective_to AND b.effective_from <= a.effective_to
            WHERE a.customer_key > 0), 0
    UNION ALL SELECT 'SCD', 'fact rows dated outside their customer version', 0,
           (SELECT COUNT(*) FROM dw.fact_transaction f
            JOIN dw.dim_customer c ON c.customer_key = f.customer_key
            JOIN dw.dim_date d ON d.date_key = f.date_key
            WHERE d.full_date NOT BETWEEN c.effective_from AND c.effective_to), 0;

    -- 5. Domain rules
    INSERT INTO #r
    SELECT 'Domain', 'US locations with an invalid state code', 0,
           (SELECT COUNT(*) FROM dw.dim_geography g
            WHERE g.location_type = 'US'
              AND g.state_code NOT IN ('AL','AK','AZ','AR','CA','CO','CT','DE','FL','GA','HI','ID','IL','IN',
                  'IA','KS','KY','LA','ME','MD','MA','MI','MN','MS','MO','MT','NE','NV','NH','NJ','NM','NY',
                  'NC','ND','OH','OK','OR','PA','RI','SC','SD','TN','TX','UT','VT','VA','WA','WV','WI','WY',
                  'DC','PR','VI','GU','AS','MP')), 0
    UNION ALL SELECT 'Domain', 'US locations whose zip is not 5 digits', 0,
           (SELECT COUNT(*) FROM dw.dim_geography g
            WHERE g.location_type = 'US' AND (LEN(g.zip_code) <> 5 OR g.zip_code LIKE '%[^0-9]%')), 0;

    -- Log the results
    INSERT INTO dq.check_result (run_id, check_group, check_name, expected_value, actual_value, status)
    SELECT @run_id, check_group, check_name, expected_value, actual_value,
           CASE WHEN is_info = 1 THEN 'INFO'
                WHEN expected_value = actual_value THEN 'PASS'
                ELSE 'FAIL' END
    FROM #r;

    UPDATE dq.check_run SET finished_at = SYSUTCDATETIME() WHERE run_id = @run_id;

    SELECT check_group, check_name, expected_value, actual_value, status
    FROM dq.check_result
    WHERE run_id = @run_id
    ORDER BY result_id;
END;
GO