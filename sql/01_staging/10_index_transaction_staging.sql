-- Lets each batch seek to its row_id range instead of scanning the whole table.
-- If staging is ever dropped and reloaded, run this again afterwards.

USE FraudLens;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes
               WHERE name = 'CIX_card_transaction_raw_row_id'
                 AND object_id = OBJECT_ID('stg.card_transaction_raw'))
CREATE CLUSTERED INDEX CIX_card_transaction_raw_row_id ON stg.card_transaction_raw (row_id);
GO