-- FraudLens: load dw.fact_transaction from core, in batches.

USE FraudLens;
GO

CREATE OR ALTER PROCEDURE dw.usp_load_fact_transaction
    @batch_size INT = 2000000
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @from BIGINT, @to BIGINT, @max BIGINT, @expected BIGINT, @inserted BIGINT;

    SET @max  = (SELECT MAX(transaction_id) FROM core.card_transaction);
    SET @from = ISNULL((SELECT MAX(transaction_id) FROM dw.fact_transaction), 0) + 1;

    BEGIN TRY
        WHILE @from <= @max
        BEGIN
            SET @to = CASE WHEN @from + @batch_size - 1 > @max THEN @max ELSE @from + @batch_size - 1 END;
            SET @expected = @to - @from + 1;

            BEGIN TRANSACTION;

            INSERT INTO dw.fact_transaction
                (transaction_id, date_key, time_key, customer_key, card_key, merchant_key,
                 merchant_geography_key, home_geography_key, mcc_key, profile_key, error_combination_key,
                 amount, fraud_flag, fraud_amount, error_count)
            SELECT
                t.transaction_id,
                YEAR(t.transaction_datetime) * 10000 + MONTH(t.transaction_datetime) * 100 + DAY(t.transaction_datetime),
                DATEPART(HOUR, t.transaction_datetime) * 60 + DATEPART(MINUTE, t.transaction_datetime),
                dc.customer_key,
                dk.card_key,
                dm.merchant_key,
                mg.geography_key,
                hg.geography_key,
                dx.mcc_key,
                p.profile_key,
                ec.error_combination_key,
                t.amount,
                CAST(t.is_fraud AS TINYINT),
                CASE WHEN t.is_fraud = 1 THEN t.amount ELSE 0 END,
                ec.error_count
            FROM core.card_transaction t
            JOIN core.customer cu ON cu.customer_id = t.customer_id
            JOIN dw.dim_customer dc ON dc.customer_id = t.customer_id
                 AND CAST(t.transaction_datetime AS DATE) BETWEEN dc.effective_from AND dc.effective_to
            JOIN dw.dim_card dk ON dk.customer_id = t.customer_id AND dk.card_index = t.card_index
            JOIN dw.dim_merchant dm ON dm.merchant_id = t.merchant_id
            JOIN dw.dim_geography mg ON mg.location_id = t.location_id
            JOIN dw.dim_geography hg ON hg.location_id = cu.home_location_id
            JOIN dw.dim_mcc dx ON dx.mcc = t.mcc
            CROSS APPLY (SELECT
                CASE WHEN t.amount < 0 THEN 1 ELSE 0 END AS is_refund,
                CASE WHEN (mg.location_type = 'ONLINE'  AND t.channel <> 'Online')
                       OR (mg.location_type <> 'ONLINE' AND t.channel = 'Online') THEN 1 ELSE 0 END AS mismatch,
                CASE WHEN mg.location_type = 'ONLINE'  THEN 'Online'
                     WHEN mg.location_type = 'FOREIGN' THEN 'International'
                     WHEN mg.state_code = hg.state_code THEN 'Same state'
                     ELSE 'Other US state' END AS home_vs_merchant
            ) f
            JOIN dw.dim_transaction_profile p
                 ON p.channel = t.channel
                AND p.is_refund = f.is_refund
                AND p.channel_city_mismatch = f.mismatch
                AND p.home_vs_merchant = f.home_vs_merchant
            LEFT JOIN (
                SELECT te.transaction_id,
                       STRING_AGG(e.error_name, ', ') WITHIN GROUP (ORDER BY e.error_name) AS error_text
                FROM core.transaction_error te
                JOIN core.error_type e ON e.error_type_id = te.error_type_id
                WHERE te.transaction_id BETWEEN @from AND @to
                GROUP BY te.transaction_id
            ) er ON er.transaction_id = t.transaction_id
            JOIN dw.dim_error_combination ec ON ec.error_text = ISNULL(er.error_text, 'No error')
            WHERE t.transaction_id BETWEEN @from AND @to;

            SET @inserted = @@ROWCOUNT;
            IF @inserted <> @expected
                THROW 50201, 'Fact batch row count does not match core: a dimension key did not match', 1;

            COMMIT TRANSACTION;

            SELECT @from AS from_row, @to AS to_row, @inserted AS rows_inserted;
            SET @from = @to + 1;
        END
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO