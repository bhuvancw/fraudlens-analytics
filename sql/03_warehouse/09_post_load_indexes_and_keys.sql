-- FraudLens: indexes and foreign keys on the fact table, added after the load.
-- Re-runnable: each object is only created if it does not exist.

USE FraudLens;
GO

-- Columnstore: compressed storage, fast analytical scans
IF NOT EXISTS (SELECT 1 FROM sys.indexes
               WHERE name = 'CCI_fact_transaction' AND object_id = OBJECT_ID('dw.fact_transaction'))
CREATE CLUSTERED COLUMNSTORE INDEX CCI_fact_transaction ON dw.fact_transaction WITH (MAXDOP = 1);
GO

-- Foreign keys, validated against every existing row (WITH CHECK)
IF OBJECT_ID('dw.FK_fact_transaction_date', 'F') IS NULL
ALTER TABLE dw.fact_transaction WITH CHECK ADD CONSTRAINT FK_fact_transaction_date
    FOREIGN KEY (date_key) REFERENCES dw.dim_date (date_key);
GO
IF OBJECT_ID('dw.FK_fact_transaction_time', 'F') IS NULL
ALTER TABLE dw.fact_transaction WITH CHECK ADD CONSTRAINT FK_fact_transaction_time
    FOREIGN KEY (time_key) REFERENCES dw.dim_time (time_key);
GO
IF OBJECT_ID('dw.FK_fact_transaction_customer', 'F') IS NULL
ALTER TABLE dw.fact_transaction WITH CHECK ADD CONSTRAINT FK_fact_transaction_customer
    FOREIGN KEY (customer_key) REFERENCES dw.dim_customer (customer_key);
GO
IF OBJECT_ID('dw.FK_fact_transaction_card', 'F') IS NULL
ALTER TABLE dw.fact_transaction WITH CHECK ADD CONSTRAINT FK_fact_transaction_card
    FOREIGN KEY (card_key) REFERENCES dw.dim_card (card_key);
GO
IF OBJECT_ID('dw.FK_fact_transaction_merchant', 'F') IS NULL
ALTER TABLE dw.fact_transaction WITH CHECK ADD CONSTRAINT FK_fact_transaction_merchant
    FOREIGN KEY (merchant_key) REFERENCES dw.dim_merchant (merchant_key);
GO
IF OBJECT_ID('dw.FK_fact_transaction_merchant_geography', 'F') IS NULL
ALTER TABLE dw.fact_transaction WITH CHECK ADD CONSTRAINT FK_fact_transaction_merchant_geography
    FOREIGN KEY (merchant_geography_key) REFERENCES dw.dim_geography (geography_key);
GO
IF OBJECT_ID('dw.FK_fact_transaction_home_geography', 'F') IS NULL
ALTER TABLE dw.fact_transaction WITH CHECK ADD CONSTRAINT FK_fact_transaction_home_geography
    FOREIGN KEY (home_geography_key) REFERENCES dw.dim_geography (geography_key);
GO
IF OBJECT_ID('dw.FK_fact_transaction_mcc', 'F') IS NULL
ALTER TABLE dw.fact_transaction WITH CHECK ADD CONSTRAINT FK_fact_transaction_mcc
    FOREIGN KEY (mcc_key) REFERENCES dw.dim_mcc (mcc_key);
GO
IF OBJECT_ID('dw.FK_fact_transaction_profile', 'F') IS NULL
ALTER TABLE dw.fact_transaction WITH CHECK ADD CONSTRAINT FK_fact_transaction_profile
    FOREIGN KEY (profile_key) REFERENCES dw.dim_transaction_profile (profile_key);
GO
IF OBJECT_ID('dw.FK_fact_transaction_error_combination', 'F') IS NULL
ALTER TABLE dw.fact_transaction WITH CHECK ADD CONSTRAINT FK_fact_transaction_error_combination
    FOREIGN KEY (error_combination_key) REFERENCES dw.dim_error_combination (error_combination_key);
GO