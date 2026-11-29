USE FraudLens;
GO
SELECT amount, COUNT(*) AS how_many
FROM stg.card_transaction_raw
WHERE amount LIKE '%-0.00'
GROUP BY amount;
GO