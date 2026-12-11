/*
========================================================================
Quality checks: Silver Layer
===========================================================================================
Script purpose:
  This script performs various quality checks to validate the integrity, consistency
  and accuracy of the Gold layer. These checks ensure:
  -  Unique surrugate keys in dimension tables
  -  Integrity between dimension and fact tables
  -  Validation of relationships in the data model for analytical purposes.
Usage:
  -  Run these checks after loading the Silver layer.
  -  Investigate and resolve any discrepancies found during the checks.
===========================================================================================
*/

-- ===========================================================================================
-- Checking: gold.dim_customers
-- ===========================================================================================
-- Checks for unique customer_keys in gold.dim_customers
-- Expected result: no results
SELECT 
    customer_key, 
    COUNT(*) AS duplicate_count
FROM gold.dim_customers
GROUP BY customer_key
HAVING COUNT(*) > 1;

-- ===========================================================================================
-- Checking: gold.dim_products
-- ===========================================================================================
-- Checks for unique product_keys in gold.dim_products
-- Expected result: no results
SELECT 
    product_key, 
    COUNT(*) AS duplicate_count
FROM gold.dim_products
GROUP BY product_key
HAVING COUNT(*) > 1;

-- ===========================================================================================
-- Checking: gold.fact_sales
-- ===========================================================================================
-- Check the foreign keys integrity by joining the facts table and the dimension tables
-- on the surrugate keys and validate if there are NULLs
-- Expected result: no results
SELECT *
FROM gold.fact_sales AS sl
LEFT JOIN gold.dim_customers AS cu
ON cu.customer_key = sl.customer_key
LEFT JOIN gold.dim_products AS pr
ON pr.product_key = sl.product_key
WHERE cu.customer_key IS NULL
OR pr.product_key IS NULL;
