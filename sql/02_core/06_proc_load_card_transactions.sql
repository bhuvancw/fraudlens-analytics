-- FraudLens: clean and load the transactions into core, in batches.
-- Resumable: continues after the last committed transaction_id.
-- transaction_id equals the staging row_id.

USE FraudLens;
GO

CREATE OR ALTER PROCEDURE core.usp_load_card_transactions
    @batch_size INT = 2000000
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @from BIGINT, @to BIGINT, @max BIGINT, @expected BIGINT, @inserted BIGINT;

    -- Lookup from the cleaned location columns to location_id
    SELECT l.location_id,
           l.city,
           COALESCE(CAST(l.state_code AS VARCHAR(50)), l.country, '') AS state_key,
           ISNULL(l.zip_code, '') AS zip_key
    INTO #locmap
    FROM core.location l;

    SET @max  = (SELECT MAX(row_id) FROM stg.card_transaction_raw);
    SET @from = ISNULL((SELECT MAX(transaction_id) FROM core.card_transaction), 0) + 1;

    BEGIN TRY
        SET IDENTITY_INSERT core.card_transaction ON;

        WHILE @from <= @max
        BEGIN
            SET @to = CASE WHEN @from + @batch_size - 1 > @max THEN @max ELSE @from + @batch_size - 1 END;
            SET @expected = @to - @from + 1;

            BEGIN TRANSACTION;

            INSERT INTO core.card_transaction
                (transaction_id, customer_id, card_index, merchant_id, location_id, mcc,
                 transaction_datetime, amount, channel, is_fraud)
            SELECT
                s.row_id,
                CAST(s.user_id AS INT),
                CAST(s.card_index AS TINYINT),
                CAST(s.merchant_name AS BIGINT),
                m.location_id,
                CAST(s.mcc AS INT),
                DATETIME2FROMPARTS(CAST(s.txn_year AS INT), CAST(s.txn_month AS INT), CAST(s.txn_day AS INT),
                                   CAST(LEFT(s.txn_time, 2) AS INT), CAST(SUBSTRING(s.txn_time, 4, 2) AS INT),
                                   0, 0, 0),
                CAST(REPLACE(REPLACE(s.amount, '$', ''), ',', '') AS DECIMAL(10,2)),
                CASE s.use_chip WHEN 'Swipe Transaction'  THEN 'Swipe'
                                WHEN 'Chip Transaction'   THEN 'Chip'
                                WHEN 'Online Transaction' THEN 'Online' END,
                CASE UPPER(LTRIM(RTRIM(s.is_fraud))) WHEN 'YES' THEN 1 WHEN 'NO' THEN 0 END
            FROM stg.card_transaction_raw s
            CROSS APPLY (SELECT
                LTRIM(RTRIM(s.merchant_city)) AS city_key,
                ISNULL(NULLIF(LTRIM(RTRIM(s.merchant_state)), ''), '') AS state_key,
                ISNULL(RIGHT('00000' + LEFT(NULLIF(LTRIM(RTRIM(s.zip)), ''),
                       CHARINDEX('.', NULLIF(LTRIM(RTRIM(s.zip)), '') + '.') - 1), 5), '') AS zip_key
            ) k
            JOIN #locmap m
              ON m.city = k.city_key AND m.state_key = k.state_key AND m.zip_key = k.zip_key
            WHERE s.row_id BETWEEN @from AND @to
            ORDER BY s.row_id;

            SET @inserted = @@ROWCOUNT;
            IF @inserted <> @expected
                THROW 50010, 'Batch row count does not match staging: a location key did not match', 1;

            INSERT INTO core.transaction_error (transaction_id, error_type_id)
            SELECT DISTINCT s.row_id, e.error_type_id
            FROM stg.card_transaction_raw s
            CROSS APPLY STRING_SPLIT(s.errors, ',') p
            JOIN core.error_type e ON e.error_name = LTRIM(RTRIM(p.value))
            WHERE s.row_id BETWEEN @from AND @to
              AND s.errors IS NOT NULL AND s.errors <> ''
              AND LTRIM(RTRIM(p.value)) <> '';

            COMMIT TRANSACTION;

            SELECT @from AS from_row, @to AS to_row, @inserted AS rows_inserted;
            SET @from = @to + 1;
        END

        SET IDENTITY_INSERT core.card_transaction OFF;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SET IDENTITY_INSERT core.card_transaction OFF;
        THROW;
    END CATCH
END;
GO