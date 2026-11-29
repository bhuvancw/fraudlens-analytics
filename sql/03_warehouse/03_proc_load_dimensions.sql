-- FraudLens: fill the dw dimensions from core. Re-runnable and all-or-nothing.

USE FraudLens;
GO

CREATE OR ALTER PROCEDURE dw.usp_load_dimensions
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @start DATE, @end DATE, @last_txn DATE, @ref_year INT;
        SELECT @start    = DATEFROMPARTS(YEAR(MIN(transaction_datetime)), 1, 1),
               @end      = DATEFROMPARTS(YEAR(MAX(transaction_datetime)), 12, 31),
               @last_txn = CAST(MAX(transaction_datetime) AS DATE)
        FROM core.card_transaction;
        SET @ref_year = YEAR(@last_txn);

        -- dim_date: one row per day from the first to the last year in the data
        ;WITH n AS (
            SELECT TOP (DATEDIFF(DAY, @start, @end) + 1)
                   ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS i
            FROM sys.all_objects a CROSS JOIN sys.all_objects b
        ),
        d AS (SELECT DATEADD(DAY, i, @start) AS full_date FROM n)
        INSERT INTO dw.dim_date
            (date_key, full_date, calendar_year, calendar_quarter, month_number, month_name, year_month,
             day_of_month, day_of_week, day_name, is_weekend, is_partial_year)
        SELECT
            YEAR(full_date) * 10000 + MONTH(full_date) * 100 + DAY(full_date),
            full_date,
            YEAR(full_date),
            DATEPART(QUARTER, full_date),
            MONTH(full_date),
            DATENAME(MONTH, full_date),
            CONCAT(YEAR(full_date), '-', RIGHT('0' + CAST(MONTH(full_date) AS VARCHAR(2)), 2)),
            DAY(full_date),
            (DATEDIFF(DAY, '19000101', full_date) % 7) + 1,
            DATENAME(WEEKDAY, full_date),
            CASE WHEN (DATEDIFF(DAY, '19000101', full_date) % 7) + 1 IN (6, 7) THEN 1 ELSE 0 END,
            CASE WHEN YEAR(full_date) = @ref_year AND @last_txn < @end THEN 1 ELSE 0 END
        FROM d
        WHERE NOT EXISTS (SELECT 1 FROM dw.dim_date x WHERE x.full_date = d.full_date);

        -- dim_time: one row per minute of the day
        ;WITH m AS (
            SELECT TOP (1440) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS t
            FROM sys.all_objects a CROSS JOIN sys.all_objects b
        )
        INSERT INTO dw.dim_time (time_key, hour_of_day, minute_of_hour, day_part)
        SELECT t, t / 60, t % 60,
               CASE WHEN t / 60 < 6  THEN 'Night'
                    WHEN t / 60 < 12 THEN 'Morning'
                    WHEN t / 60 < 18 THEN 'Afternoon'
                    ELSE 'Evening' END
        FROM m
        WHERE NOT EXISTS (SELECT 1 FROM dw.dim_time x WHERE x.time_key = m.t);

        -- dim_customer (risk_segment, effective dates and is_current use their defaults)
        INSERT INTO dw.dim_customer
            (customer_id, birth_year, age_band, gender, retirement_age,
             yearly_income, total_debt, fico_score, fico_band)
        SELECT c.customer_id, c.birth_year,
               CASE WHEN @ref_year - c.birth_year < 30 THEN 'Under 30'
                    WHEN @ref_year - c.birth_year < 45 THEN '30-44'
                    WHEN @ref_year - c.birth_year < 60 THEN '45-59'
                    ELSE '60+' END,
               c.gender, c.retirement_age, c.yearly_income, c.total_debt, c.fico_score,
               CASE WHEN c.fico_score < 580 THEN 'Poor'
                    WHEN c.fico_score < 670 THEN 'Fair'
                    WHEN c.fico_score < 740 THEN 'Good'
                    WHEN c.fico_score < 800 THEN 'Very Good'
                    ELSE 'Exceptional' END
        FROM core.customer c
        WHERE NOT EXISTS (SELECT 1 FROM dw.dim_customer d
                          WHERE d.customer_id = c.customer_id AND d.is_current = 1);

        -- dim_card
        INSERT INTO dw.dim_card
            (customer_id, card_index, card_brand, card_type, has_chip, credit_limit,
             credit_limit_band, account_open_year, cards_issued, pin_last_changed_year, on_dark_web)
        SELECT k.customer_id, k.card_index, k.card_brand, k.card_type, k.has_chip, k.credit_limit,
               CASE WHEN k.credit_limit < 5000  THEN 'Under 5K'
                    WHEN k.credit_limit < 15000 THEN '5K-15K'
                    WHEN k.credit_limit < 30000 THEN '15K-30K'
                    ELSE '30K+' END,
               YEAR(k.account_open_date), k.cards_issued, k.pin_last_changed_year, k.on_dark_web
        FROM core.card k
        WHERE NOT EXISTS (SELECT 1 FROM dw.dim_card d
                          WHERE d.customer_id = k.customer_id AND d.card_index = k.card_index);

        -- dim_merchant: how many distinct locations each merchant has transacted at
        INSERT INTO dw.dim_merchant (merchant_id, location_count, merchant_scope)
        SELECT m.merchant_id, s.location_count,
               CASE WHEN s.location_count > 1 THEN 'Multi-location' ELSE 'Single location' END
        FROM core.merchant m
        JOIN (SELECT merchant_id, COUNT(DISTINCT location_id) AS location_count
              FROM core.card_transaction
              GROUP BY merchant_id) s ON s.merchant_id = m.merchant_id
        WHERE NOT EXISTS (SELECT 1 FROM dw.dim_merchant d WHERE d.merchant_id = m.merchant_id);

        -- dim_geography and dim_mcc
        INSERT INTO dw.dim_geography
            (location_id, location_type, city, state_code, country, zip_code, per_capita_income)
        SELECT l.location_id, l.location_type, l.city, l.state_code, l.country, l.zip_code, l.per_capita_income
        FROM core.location l
        WHERE NOT EXISTS (SELECT 1 FROM dw.dim_geography d WHERE d.location_id = l.location_id);

        INSERT INTO dw.dim_mcc (mcc)
        SELECT c.mcc
        FROM core.merchant_category c
        WHERE NOT EXISTS (SELECT 1 FROM dw.dim_mcc d WHERE d.mcc = c.mcc);

        -- dim_transaction_profile (junk dimension): every combination
        INSERT INTO dw.dim_transaction_profile (channel, is_refund, channel_city_mismatch, home_vs_merchant)
        SELECT ch.channel, r.v, mm.v, h.home_vs_merchant
        FROM (VALUES ('Swipe'), ('Chip'), ('Online')) AS ch (channel)
        CROSS JOIN (VALUES (0), (1)) AS r (v)
        CROSS JOIN (VALUES (0), (1)) AS mm (v)
        CROSS JOIN (VALUES ('Online'), ('Same state'), ('Other US state'), ('International')) AS h (home_vs_merchant)
        WHERE NOT EXISTS (SELECT 1 FROM dw.dim_transaction_profile p
                          WHERE p.channel = ch.channel AND p.is_refund = r.v
                            AND p.channel_city_mismatch = mm.v
                            AND p.home_vs_merchant = h.home_vs_merchant);

        -- dim_error_combination: distinct combinations of errors, plus "No error"
        ;WITH per_txn AS (
            SELECT te.transaction_id,
                   STRING_AGG(e.error_name, ', ') WITHIN GROUP (ORDER BY e.error_name) AS error_text,
                   COUNT(*) AS error_count
            FROM core.transaction_error te
            JOIN core.error_type e ON e.error_type_id = te.error_type_id
            GROUP BY te.transaction_id
        ),
        combos AS (
            SELECT DISTINCT error_text, error_count FROM per_txn
            UNION
            SELECT 'No error', 0
        )
        INSERT INTO dw.dim_error_combination
            (error_text, error_count, has_bad_cvv, has_bad_card_number, has_bad_expiration,
             has_bad_pin, has_bad_zipcode, has_insufficient_balance, has_technical_glitch)
        SELECT c.error_text, c.error_count,
               CASE WHEN c.error_text LIKE '%Bad CVV%'              THEN 1 ELSE 0 END,
               CASE WHEN c.error_text LIKE '%Bad Card Number%'      THEN 1 ELSE 0 END,
               CASE WHEN c.error_text LIKE '%Bad Expiration%'       THEN 1 ELSE 0 END,
               CASE WHEN c.error_text LIKE '%Bad PIN%'              THEN 1 ELSE 0 END,
               CASE WHEN c.error_text LIKE '%Bad Zipcode%'          THEN 1 ELSE 0 END,
               CASE WHEN c.error_text LIKE '%Insufficient Balance%' THEN 1 ELSE 0 END,
               CASE WHEN c.error_text LIKE '%Technical Glitch%'     THEN 1 ELSE 0 END
        FROM combos c
        WHERE NOT EXISTS (SELECT 1 FROM dw.dim_error_combination d WHERE d.error_text = c.error_text);

        -- Reconcile with core before committing (the -1 Unknown rows are excluded)
        IF (SELECT COUNT(*) FROM dw.dim_customer WHERE customer_key > 0) <> (SELECT COUNT(*) FROM core.customer)
            THROW 50101, 'dim_customer row count does not match core.customer', 1;
        IF (SELECT COUNT(*) FROM dw.dim_card WHERE card_key > 0) <> (SELECT COUNT(*) FROM core.card)
            THROW 50102, 'dim_card row count does not match core.card', 1;
        IF (SELECT COUNT(*) FROM dw.dim_merchant WHERE merchant_key > 0) <> (SELECT COUNT(*) FROM core.merchant)
            THROW 50103, 'dim_merchant row count does not match core.merchant', 1;
        IF (SELECT COUNT(*) FROM dw.dim_geography WHERE geography_key > 0) <> (SELECT COUNT(*) FROM core.location)
            THROW 50104, 'dim_geography row count does not match core.location', 1;
        IF (SELECT COUNT(*) FROM dw.dim_mcc WHERE mcc_key > 0) <> (SELECT COUNT(*) FROM core.merchant_category)
            THROW 50105, 'dim_mcc row count does not match core.merchant_category', 1;
        IF (SELECT COUNT(*) FROM dw.dim_transaction_profile WHERE profile_key > 0) <> 48
            THROW 50106, 'dim_transaction_profile should have 48 rows', 1;
        IF (SELECT COUNT(*) FROM dw.dim_time) <> 1440
            THROW 50107, 'dim_time should have 1440 rows', 1;
        IF (SELECT COUNT(*) FROM dw.dim_date) <> DATEDIFF(DAY, @start, @end) + 1
            THROW 50108, 'dim_date row count does not match the date range', 1;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO