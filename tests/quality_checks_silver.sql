/*
========================================================================
Quality checks: Silver Layer
========================================================================
Script purpose:
  This script performs various quality checks for data consistency, accuracy,
  and standardization across the silver schemas. It includes checks for:
  - Null and duplicate primary keys.
  - Unwanted spaces in the string columns.
  - Data standardization and consistency.
  - Invalid date ranges and orders.
  - Data consistenncy between related fields.
Warnings:
  Use this checks after loading the data into the silver layer.
  Investigate and resolve any discrepancies found during the checks,
  as new inconsistencies could arise from new data.
Requirements:
  This script used a store function called data_clean_stand.sql, which is
  inside the script func_quality_checks.sql in the tests folder. 
  First query the mentioned script, and then run this script.
========================================================================
*/

-- =====================================================================
-- Checking 'silver.crm_cust_info'
-- =====================================================================

-- Checking for null or duplicate primery keys
-- Expectation: no results
SELECT * FROM silver.data_clean_stand(
    'dups', 
    'silver', 
    'crm_cust_info', 
    ARRAY['cst_id']);

-- Checking for unwanted spaces in the string fields
-- Expectation: no results
SELECT * FROM silver.data_clean_stand(
    'trim', 
    'silver', 
    'crm_cust_info', 
    ARRAY['cst_firstname','cst_lastname']);

-- Validating the distinct values from the selected string columns
-- Expectation: unique values from the selected columns
SELECT * FROM silver.data_clean_stand(
    'dist', 
    'silver', 
    'crm_cust_info', 
    ARRAY['cst_marital_status','cst_gender']);

-- =====================================================================
-- Checking 'silver.crm_prd_info'
-- =====================================================================

-- Checking for null or duplicate primery keys
-- Expectation: no results
SELECT * FROM silver.data_clean_stand(
    'dups', 
    'silver', 
    'crm_prd_info', 
    ARRAY['prd_id']);

-- Checking for unwanted spaces in the string fields
-- Expectation: no results
SELECT * FROM silver.data_clean_stand(
    'trim', 
    'silver', 
    'crm_prd_info', 
    ARRAY['prd_key','prd_nm','prd_line']);

-- Validating the distinct values from the selected string columns
-- Expectation: unique values from the selected columns
SELECT * FROM silver.data_clean_stand(
    'dist', 
    'silver', 
    'crm_prd_info', 
    ARRAY['prd_line']);

-- Check for NULLs or negative numbers
-- Expectations: no nulls but may be zeros
SELECT * FROM silver.data_clean_stand(
    'neg-null', 
    'silver', 
    'crm_prd_info', 
    ARRAY['prd_cost']);

-- =====================================================================
-- Checking 'silver.crm_sales_details'
-- =====================================================================

-- Checking for null or duplicate primery keys
-- Expectation: no results
--SELECT * FROM silver.data_clean_stand(
--    'dups', 
  --  'silver', 
    --'crm_sales_details', 
    --ARRAY['sls_ord_num']);

-- Check for unwanted spaces in the string
-- Expectation: no results
SELECT * FROM silver.data_clean_stand(
    'trim', 
    'silver', 
    'crm_sales_details', 
    ARRAY['sls_prd_key','sls_ord_num']);

-- Check for invalid dates for due date in the bronze data: 9 years before and 
-- after the median date, negative and zero, and less than 8 characters
-- Expectations: no results
WITH meadian_val_cte AS (
    SELECT PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY sls_due_dt) AS median_value
    FROM bronze.crm_sales_details
)
SELECT
    NULLIF(sls_due_dt,0) AS sls_due_dt
FROM bronze.crm_sales_details
WHERE sls_due_dt <= 0
OR LENGTH(sls_due_dt::TEXT) != 8
OR sls_due_dt > (SELECT median_value FROM meadian_val_cte) + 90000
OR sls_due_dt < (SELECT median_value FROM meadian_val_cte) - 90000;

-- Check for NULLs or negative numbers
-- Expectations: no results
SELECT * FROM silver.data_clean_stand(
    'neg-null-zero', 
    'silver', 
    'crm_sales_details', 
    ARRAY['sls_quantity', 'sls_sales', 'sls_price']);

-- Check if the order date is greater than the shipping date 
-- or the expected due date
SELECT * FROM silver.crm_sales_details 
    WHERE sls_order_dt > sls_ship_dt 
    OR sls_order_dt > sls_due_dt;

-- Check the consistency of the values of sales, as it must be price*quantity
-- also, the 3 columns must no be NULL, zero or negative
-- Expectation: no results
SELECT DISTINCT
    sls_sales,
    sls_quantity,
    sls_price
FROM silver.crm_sales_details
WHERE sls_sales != sls_price * sls_quantity
OR sls_sales IS NULL
OR sls_quantity IS NULL
OR sls_price <= 0
OR sls_sales <= 0
OR sls_quantity <= 0
OR sls_price <= 0
ORDER BY sls_sales, sls_quantity, sls_price;

-- =====================================================================
-- Checking 'silver.erp_cust_az12'
-- =====================================================================

-- Checking for null or duplicate primery keys
-- Expectation: no results
SELECT * FROM silver.data_clean_stand(
    'dups', 
    'silver', 
    'erp_cust_az12', 
    ARRAY['cid']); 

-- Validating the distinct values from the selected string columns
-- Expectation: unique values from the selected columns
SELECT * FROM silver.data_clean_stand(
    'dist', 
    'silver', 
    'erp_cust_az12', 
    ARRAY['gen']);

-- Identify birthdates greater than 100 years and in the furure
-- Expectation: bdate between checking time and 100 years ago
SELECT DISTINCT 
  bdate
FROM bronze.erp_cust_az12
WHERE bdate < (NOW() - INTERVAL '100 years')
OR bdate > NOW();

-- =====================================================================
-- Checking 'silver.erp_loc_a101'
-- =====================================================================

-- Checking for null or duplicate primery keys
-- Expectation: no results
SELECT * FROM silver.data_clean_stand(
    'dups', 
    'silver', 
    'erp_loc_a101', 
    ARRAY['cid']); 

-- =====================================================================
-- Checking 'silver.erp_px_cat_g1v2'
-- =====================================================================

-- Checking for null or duplicate primery keys
-- Expectation: no results
SELECT * FROM silver.data_clean_stand(
    'dups', 
    'silver', 
    'erp_px_cat_g1v2', 
    ARRAY['id']); 

-- Check for unwanted spaces in the string
-- Expectation: no results
SELECT * FROM silver.data_clean_stand(
    'trim', 
    'silver', 
    'erp_px_cat_g1v2', 
    ARRAY['cat', 'subcat', 'maintenance']); 

-- Review the different values of cat and subcat
-- Expectations: unique values from the selected columns
SELECT * FROM silver.data_clean_stand(
    'dist', 
    'silver', 
    'erp_px_cat_g1v2', 
    ARRAY['cat', 'subcat','maintenance']); 
