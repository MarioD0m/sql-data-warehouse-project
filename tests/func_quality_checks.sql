/*
========================================================================
Stored Function: Quality checks
========================================================================
Script purpose:
  This stored function performs several operations inside a loop, allowing to
  input several columns to be analized at the same time by one operation. It performs
  the following functions:
    + Checks for duplicate primary keys.
    + Trim strings.
    + Identify the distinct values.
    + Checks for negative, nulls and zeroes
  This script was made for PostgreSQL.
Warnings:
  None.
Parameters:
  * input_proced: [TEXT] operation to perform
      - dups: checks for duplicates
      - trim: trim strings
      - dist: checks for distinct values
      - neg-null: checks for NULLS and negative values
      - neg-null-zero: checks for NULLS, zeros and negative values
  * input_schema: [TEXT] schema name
	* input_table: [TEXT] table name
	* input_columns: [ARRAY] array of columns to perform operations

Using example:
  SELECT * FROM silver.data_clean_stand(
    'dups', 
    'silver', 
    'erp_cust_az12', 
    ARRAY['cid']); 
========================================================================
*/

CREATE OR REPLACE FUNCTION silver.data_clean_stand(
	input_proced text,
	input_schema text,
	input_table text,
	input_columns text[])
    RETURNS TABLE(col_value text, record_count bigint, col_name text) 
    LANGUAGE 'plpgsql'

AS $$
DECLARE
    v_column TEXT;
BEGIN
    FOREACH v_column IN ARRAY input_columns
    LOOP
        IF input_proced = 'dups' THEN
            RETURN QUERY EXECUTE format(
                'SELECT %I::TEXT, COUNT(*), %L::TEXT FROM %I.%I GROUP BY %I HAVING COUNT(*) > 1 OR %I IS NULL',
                v_column, v_column, input_schema, input_table, v_column, v_column
            );
        ELSIF input_proced = 'trim' THEN
            RETURN QUERY EXECUTE format(
                'SELECT %I::TEXT, 1::BIGINT, %L::TEXT FROM %I.%I WHERE %I::TEXT != TRIM(%I::TEXT)',
                v_column, v_column, input_schema, input_table, v_column, v_column
            );
        ELSIF input_proced = 'dist' THEN
            RETURN QUERY EXECUTE format(
                'SELECT DISTINCT %I::TEXT, 1::BIGINT, %L::TEXT FROM %I.%I',
                v_column, v_column, input_schema, input_table
            );
        ELSIF input_proced = 'neg-null' THEN
            RETURN QUERY EXECUTE format(
                'SELECT %I::TEXT, 1::BIGINT, %L::TEXT FROM %I.%I WHERE %I IS NULL OR %I < 0',
                v_column, v_column, input_schema, input_table, v_column, v_column
            );
        ELSIF input_proced = 'neg-null-zero' THEN
            RETURN QUERY EXECUTE format(
                'SELECT %I::TEXT, 1::BIGINT, %L::TEXT FROM %I.%I WHERE %I IS NULL OR %I <= 0',
                v_column, v_column, input_schema, input_table, v_column, v_column, v_column
            );
        END IF;
    END LOOP;
END;
$$;


