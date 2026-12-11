/*
========================================================================
DDL Script: Create Gold layer views 
========================================================================
Script purpose:
  This script creates views for the Gold layer in the data warehouse.
  The Gold layer represent the final dimension and fact tables (Star Schema).
  Each view performs transformations and combines data from the Silver layer
  to produce a clean, enriched and business-ready dataset.
Usage:
  - These views can be queried directly for analytics and reporting.
Note:
  This script was made for PostgreSQL.
========================================================================
*/

--========================================================================================================
-- Gold layer dimension view: gold.dim_customers

-- Creation of dimension table for customers as a VIEW table (contains descriptive info about customers)
    -- Drop view if it previously exists.
    -- Master table (crm_cust_info) with 2 joins: erp_cust_az12 and erp_loc_a101
    -- Data integration for the gender column
    -- Rename columns to be more intuitive or user-friendly
    -- Reorder the columns by relevance or relation
    -- Create a surrugate key for the table (unique identifier)
--========================================================================================================

DROP VIEW IF EXISTS gold.dim_customers;

CREATE VIEW gold.dim_customers AS
SELECT 
    ROW_NUMBER() OVER(ORDER BY cst_id) AS customer_key,
    ci.cst_id AS customer_id,
    ci.cst_key AS customer_number,
    ci.cst_firstname AS first_name,
    ci.cst_lastname AS last_name,
    la.cntry AS country,
    ci.cst_marital_status AS marital_status,
    CASE
        WHEN ci.cst_gender != 'n/a' THEN ci.cst_gender
        ELSE COALESCE(ca.gen, 'n/a')
    END AS gender,
    ca.bdate AS birthdate,
    ci.cst_create_date AS create_date
FROM silver.crm_cust_info AS ci
LEFT JOIN silver.erp_cust_az12 AS ca
ON ci.cst_key = ca.cid
LEFT JOIN silver.erp_loc_a101 AS la
ON ci.cst_key = la.cid;

--========================================================================================================
-- Gold layer dimension view: gold.dim_products

-- Creation of dimension table for products as a VIEW table (contains descriptive info about products)
    -- Drop view if it previously exists.
    -- Join the tables crm_prd_info (master) and erp_px_cat_g1v2
    -- Filter the historical data by having the end date as NULL, as if there are no end date records,
    -- it is the most recent data
    -- Group the columns by type or convenience and set user-friendly names
    -- Create a surrugate key for the table (unique identifier)
--========================================================================================================

DROP VIEW IF EXISTS gold.dim_products;

CREATE VIEW gold.dim_products AS
SELECT
    ROW_NUMBER() OVER(ORDER BY pn.prd_start_dt, pn.prd_key) AS product_key,
    pn.prd_id AS product_id,
    pn.prd_key AS product_number,
    pn.prd_nm AS product_name,
    pn.cat_id AS category_id,
    pc.cat AS category,
    pc.subcat AS subcategory,
    pc.maintenance,
    pn.prd_cost AS product_cost,
    pn.prd_line AS product_line,
    pn.prd_start_dt AS start_date
FROM silver.crm_prd_info AS pn
LEFT JOIN silver.erp_px_cat_g1v2 AS pc
ON pn.cat_id = pc.id
WHERE pn.prd_end_dt IS NULL; -- Filter out all historical data

--========================================================================================================
-- Gold layer dimension view: gold.fact_sales

-- Creation of facts table for sales as a VIEW table (contains historical data info about sales)
    -- Drop view if it previously exists.
    -- Join the dimension tables and query the surrugate keys from each dim table
    -- Group the columns by type or convenience and set user-friendly names
        -- Dimension keys:  sd.sls_ord_num, pr.product_key, cu.customer_key
        -- Dates:           sd.sls_order_dt, sd.sls_ship_dt,sd.sls_due_dt
        -- Measures:        sd.sls_sales, sd.sls_quantity, sd.sls_price
--========================================================================================================

DROP VIEW IF EXISTS gold.fact_sales;

CREATE VIEW gold.fact_sales AS
SELECT
    sd.sls_ord_num AS order_number,
    pr.product_key,
    cu.customer_key,
    sd.sls_order_dt AS order_date,
    sd.sls_ship_dt AS shipping_date,
    sd.sls_due_dt AS due_date,
    sd.sls_sales AS sales_amount,
    sd.sls_quantity AS quantity,
    sd.sls_price AS price
FROM silver.crm_sales_details AS sd
LEFT JOIN gold.dim_products AS pr
ON sd.sls_prd_key = pr.product_number
LEFT JOIN gold.dim_customers AS cu
ON sd.sls_cust_id = cu.customer_id;
