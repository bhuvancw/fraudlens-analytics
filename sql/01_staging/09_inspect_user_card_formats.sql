USE FraudLens;
GO
-- Categories in the cards file
SELECT DISTINCT card_brand, card_type, has_chip, card_on_dark_web
FROM stg.cards_raw
ORDER BY card_brand, card_type, has_chip;
GO
-- Shapes of the date and money columns in cards
SELECT TOP 5 expires, acct_open_date, credit_limit, year_pin_last_changed, cards_issued
FROM stg.cards_raw;
GO
SELECT LEN(expires) AS expires_length, LEN(acct_open_date) AS open_date_length, COUNT(*) AS how_many
FROM stg.cards_raw
GROUP BY LEN(expires), LEN(acct_open_date)
ORDER BY 1, 2;
GO
-- Categories and money formats in the users file
SELECT gender, COUNT(*) AS how_many FROM stg.users_raw GROUP BY gender ORDER BY gender;
GO
SELECT TOP 5 per_capita_income_zipcode, yearly_income_person, total_debt,
             retirement_age, birth_year, birth_month, fico_score
FROM stg.users_raw;
GO
SELECT LEN(zipcode) AS zipcode_length, COUNT(*) AS how_many
FROM stg.users_raw GROUP BY LEN(zipcode) ORDER BY 1;
GO
SELECT LEN(state) AS state_length, COUNT(*) AS how_many
FROM stg.users_raw GROUP BY LEN(state) ORDER BY 1;
GO
SELECT COUNT(*) AS apartments_filled
FROM stg.users_raw
WHERE apartment IS NOT NULL AND apartment <> '';
GO