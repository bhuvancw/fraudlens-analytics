-- ISNULL takes the type of its first argument. COALESCE with a cast does not truncate.
SELECT ISNULL(CAST(NULL AS CHAR(2)), 'Mexico') AS isnull_result,
       COALESCE(CAST(NULL AS VARCHAR(50)), 'Mexico') AS coalesce_result;
GO