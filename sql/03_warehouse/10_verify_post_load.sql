USE FraudLens;
GO
SELECT name AS index_name, type_desc
FROM sys.indexes
WHERE object_id = OBJECT_ID('dw.fact_transaction')
ORDER BY index_id;
GO
-- Foreign keys created WITH CHECK are trusted: is_not_trusted must be 0
SELECT COUNT(*) AS foreign_keys,
       SUM(CASE WHEN is_not_trusted = 1 THEN 1 ELSE 0 END) AS not_trusted
FROM sys.foreign_keys
WHERE parent_object_id = OBJECT_ID('dw.fact_transaction');
GO
SELECT state_desc, COUNT(*) AS row_groups, SUM(total_rows) AS total_rows
FROM sys.dm_db_column_store_row_group_physical_stats
WHERE object_id = OBJECT_ID('dw.fact_transaction')
GROUP BY state_desc;
GO
SELECT COUNT(*) AS fact_rows FROM dw.fact_transaction;
GO
EXEC sp_spaceused 'dw.fact_transaction';
GO