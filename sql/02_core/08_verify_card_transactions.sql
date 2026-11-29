USE FraudLens;
GO
SELECT COUNT(*) AS total_rows, MIN(transaction_id) AS first_id, MAX(transaction_id) AS last_id
FROM core.card_transaction;
GO
SELECT is_fraud, COUNT(*) AS how_many FROM core.card_transaction GROUP BY is_fraud ORDER BY is_fraud;
GO
SELECT channel, COUNT(*) AS how_many FROM core.card_transaction GROUP BY channel ORDER BY channel;
GO
SELECT SUM(CASE WHEN amount < 0 THEN 1 ELSE 0 END) AS negative_amounts,
       MIN(amount) AS min_amount, MAX(amount) AS max_amount,
       MIN(transaction_datetime) AS first_transaction, MAX(transaction_datetime) AS last_transaction
FROM core.card_transaction;
GO
SELECT l.location_type, COUNT(*) AS how_many
FROM core.card_transaction t
JOIN core.location l ON l.location_id = t.location_id
GROUP BY l.location_type ORDER BY l.location_type;
GO
-- Online merchants paid through a channel that is not Online
SELECT COUNT(*) AS online_city_not_online_channel
FROM core.card_transaction t
JOIN core.location l ON l.location_id = t.location_id
WHERE l.location_type = 'ONLINE' AND t.channel <> 'Online';
GO
SELECT COUNT(DISTINCT transaction_id) AS transactions_with_errors, COUNT(*) AS error_rows
FROM core.transaction_error;
GO
SELECT e.error_name, COUNT(*) AS how_many
FROM core.transaction_error te
JOIN core.error_type e ON e.error_type_id = te.error_type_id
GROUP BY e.error_name ORDER BY e.error_name;
GO
-- Every non-empty error part in staging must have landed in core
SELECT COUNT(*) AS staged_error_parts
FROM stg.card_transaction_raw s
CROSS APPLY STRING_SPLIT(s.errors, ',') p
WHERE s.errors IS NOT NULL AND s.errors <> '' AND LTRIM(RTRIM(p.value)) <> '';
GO
EXEC sp_spaceused 'core.card_transaction';
GO