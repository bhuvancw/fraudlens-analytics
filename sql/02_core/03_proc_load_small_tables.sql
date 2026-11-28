-- FraudLens: fill the small core tables from staging.
-- Re-runnable: inserts only rows that are missing. All-or-nothing.

USE FraudLens;
GO

CREATE OR ALTER PROCEDURE core.usp_load_small_tables
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRANSACTION;

        -- One scan of the big staging table: distinct combinations only
        SELECT DISTINCT
            mcc,
            merchant_name,
            LTRIM(RTRIM(merchant_city))                 AS city,
            NULLIF(LTRIM(RTRIM(merchant_state)), '')    AS state_raw,
            NULLIF(LTRIM(RTRIM(zip)), '')               AS zip_raw
        INTO #keys
        FROM stg.card_transaction_raw;

        -- 1. Merchant categories
        INSERT INTO core.merchant_category (mcc)
        SELECT DISTINCT CAST(k.mcc AS INT)
        FROM #keys k
        WHERE NOT EXISTS (SELECT 1 FROM core.merchant_category m WHERE m.mcc = CAST(k.mcc AS INT));

        -- 2. Merchants
        INSERT INTO core.merchant (merchant_id)
        SELECT DISTINCT CAST(k.merchant_name AS BIGINT)
        FROM #keys k
        WHERE NOT EXISTS (SELECT 1 FROM core.merchant m WHERE m.merchant_id = CAST(k.merchant_name AS BIGINT));

        -- 3. Locations seen at merchants
        SELECT DISTINCT
            CASE WHEN city = 'ONLINE' THEN 'ONLINE'
                 WHEN LEN(state_raw) = 2 THEN 'US'
                 ELSE 'FOREIGN' END AS location_type,
            city,
            CASE WHEN city <> 'ONLINE' AND LEN(state_raw) = 2 THEN state_raw END AS state_code,
            CASE WHEN city <> 'ONLINE' AND LEN(state_raw) > 2 THEN state_raw END AS country,
            CASE WHEN city <> 'ONLINE' AND LEN(state_raw) = 2
                 THEN RIGHT('00000' + LEFT(zip_raw, CHARINDEX('.', zip_raw + '.') - 1), 5) END AS zip_code
        INTO #loc
        FROM #keys;

        INSERT INTO core.location (location_type, city, state_code, country, zip_code)
        SELECT t.location_type, t.city, t.state_code, t.country, t.zip_code
        FROM #loc t
        WHERE NOT EXISTS (
            SELECT 1 FROM core.location l
            WHERE (t.zip_code IS NOT NULL AND l.zip_code = t.zip_code)
               OR (t.zip_code IS NULL AND l.zip_code IS NULL
                   AND l.location_type = t.location_type
                   AND l.city = t.city
                   AND ISNULL(l.country, '') = ISNULL(t.country, ''))
        );

        -- 4. Customer home locations whose zip is not already known
        INSERT INTO core.location (location_type, city, state_code, zip_code)
        SELECT 'US',
               MIN(LTRIM(RTRIM(u.city))),
               MIN(LTRIM(RTRIM(u.state))),
               RIGHT('00000' + LTRIM(RTRIM(u.zipcode)), 5)
        FROM stg.users_raw u
        WHERE NOT EXISTS (SELECT 1 FROM core.location l
                          WHERE l.zip_code = RIGHT('00000' + LTRIM(RTRIM(u.zipcode)), 5))
        GROUP BY RIGHT('00000' + LTRIM(RTRIM(u.zipcode)), 5);

        -- Per-capita income belongs to the zip (customer data is the only source)
        UPDATE l
        SET l.per_capita_income = z.income
        FROM core.location l
        JOIN (
            SELECT RIGHT('00000' + LTRIM(RTRIM(zipcode)), 5) AS zip_code,
                   MAX(TRY_CAST(REPLACE(REPLACE(per_capita_income_zipcode, '$', ''), ',', '') AS DECIMAL(12,2))) AS income
            FROM stg.users_raw
            GROUP BY RIGHT('00000' + LTRIM(RTRIM(zipcode)), 5)
        ) z ON z.zip_code = l.zip_code
        WHERE l.per_capita_income IS NULL;

        -- 5. Customers (customer_id is the row position in the users file)
        INSERT INTO core.customer
            (customer_id, home_location_id, birth_year, birth_month, gender, retirement_age,
             latitude, longitude, yearly_income, total_debt, fico_score)
        SELECT
            u.row_id,
            l.location_id,
            CAST(u.birth_year AS SMALLINT),
            CAST(u.birth_month AS TINYINT),
            NULLIF(LTRIM(RTRIM(u.gender)), ''),
            CAST(u.retirement_age AS TINYINT),
            TRY_CAST(u.latitude AS DECIMAL(9,6)),
            TRY_CAST(u.longitude AS DECIMAL(9,6)),
            TRY_CAST(REPLACE(REPLACE(u.yearly_income_person, '$', ''), ',', '') AS DECIMAL(12,2)),
            TRY_CAST(REPLACE(REPLACE(u.total_debt, '$', ''), ',', '') AS DECIMAL(12,2)),
            CAST(u.fico_score AS SMALLINT)
        FROM stg.users_raw u
        JOIN core.location l ON l.zip_code = RIGHT('00000' + LTRIM(RTRIM(u.zipcode)), 5)
        WHERE NOT EXISTS (SELECT 1 FROM core.customer c WHERE c.customer_id = u.row_id);

        -- 6. Cards
        INSERT INTO core.card
            (customer_id, card_index, card_brand, card_type, expires, has_chip, cards_issued,
             credit_limit, account_open_date, pin_last_changed_year, on_dark_web)
        SELECT
            CAST(c.user_id AS INT),
            CAST(c.card_index AS TINYINT),
            NULLIF(LTRIM(RTRIM(c.card_brand)), ''),
            NULLIF(LTRIM(RTRIM(c.card_type)), ''),
            EOMONTH(DATEFROMPARTS(CAST(RIGHT(c.expires, 4) AS INT), CAST(LEFT(c.expires, 2) AS INT), 1)),
            CASE UPPER(LTRIM(RTRIM(c.has_chip))) WHEN 'YES' THEN 1 WHEN 'NO' THEN 0 END,
            CAST(c.cards_issued AS TINYINT),
            TRY_CAST(REPLACE(REPLACE(c.credit_limit, '$', ''), ',', '') AS DECIMAL(12,2)),
            DATEFROMPARTS(CAST(RIGHT(c.acct_open_date, 4) AS INT), CAST(LEFT(c.acct_open_date, 2) AS INT), 1),
            CAST(c.year_pin_last_changed AS SMALLINT),
            CASE UPPER(LTRIM(RTRIM(c.card_on_dark_web))) WHEN 'YES' THEN 1 WHEN 'NO' THEN 0 END
        FROM stg.cards_raw c
        WHERE NOT EXISTS (SELECT 1 FROM core.card x
                          WHERE x.customer_id = CAST(c.user_id AS INT)
                            AND x.card_index = CAST(c.card_index AS TINYINT));

        -- Reconcile with staging before committing
        IF (SELECT COUNT(*) FROM core.customer) <> (SELECT COUNT(*) FROM stg.users_raw)
            THROW 50001, 'core.customer row count does not match stg.users_raw', 1;
        IF (SELECT COUNT(*) FROM core.card) <> (SELECT COUNT(*) FROM stg.cards_raw)
            THROW 50002, 'core.card row count does not match stg.cards_raw', 1;
        IF (SELECT COUNT(*) FROM core.merchant) <> (SELECT COUNT(DISTINCT merchant_name) FROM #keys)
            THROW 50003, 'core.merchant row count does not match staging', 1;
        IF (SELECT COUNT(*) FROM core.merchant_category) <> (SELECT COUNT(DISTINCT mcc) FROM #keys)
            THROW 50004, 'core.merchant_category row count does not match staging', 1;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO