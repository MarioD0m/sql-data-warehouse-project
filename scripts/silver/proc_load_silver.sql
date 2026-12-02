/*
========================================================================
Stored Procedure: Load Silver Layer (Bronze -> Silver)
========================================================================
Script purpose:
  This stored procedure performs the ETL (Extract, Transform & Load) process
  to populate the Silver schema tables from the Bronze schema.
  layer tables, 
  It performs the following actions:
  - Truncates the silver tables.
  - Apply transformations to data from the bronze layer:
      * Data cleaning and standardization
      * Data filtering
      * Feature engineering
      * Data enrichment
  - Insert the transformed data into the silver tables.
Warnings:
  None.
Parameters:
  None.
Using example:
  CALL silver.load_silver();
========================================================================
*/

CREATE OR REPLACE PROCEDURE silver.load_silver()
LANGUAGE plpgsql
AS $$
DECLARE
    err_message TEXT;
    err_detail  TEXT;
    err_hint    TEXT;
    err_code    TEXT;
    start_time  TIMESTAMP;
    end_time  TIMESTAMP;
    batch_start_time TIMESTAMP;
    batch_end_time TIMESTAMP;

BEGIN

    RAISE NOTICE '======================================================================';
    RAISE NOTICE '                       LOADING SILVER LAYER                           ';
    RAISE NOTICE '======================================================================';

    --=================================================================================
    -- Start of the insertion process for the silver layer tables
    -- Truncate and insert data from the bronze layer tables to the silver tables
    -- Sets the start and end time to calculate the loading time of each table

    batch_start_time := clock_timestamp();
    
    RAISE NOTICE '-------------------------------------';
    RAISE NOTICE 'Loading CRM tables';
    RAISE NOTICE '-------------------------------------';

    start_time := clock_timestamp();
    TRUNCATE TABLE silver.crm_cust_info;
    RAISE NOTICE '--> Truncating table:[silver.crm_cust_info]';
    -- Insert the clean and standardized data from the bronze layer
    -- crm_cust_info table into the silver layer
    INSERT INTO silver.crm_cust_info(
        cst_id,
        cst_key,
        cst_firstname,
        cst_lastname,
        cst_marital_status,
        cst_gender,
        cst_create_date
    )
    SELECT
        cst_id,
        cst_key,
        -- Remove the unwanted spaces in the strings using trim
        TRIM(cst_firstname) AS cst_firstname,
        TRIM(cst_lastname) AS cst_lastname,
        -- Standardize the values from a character to a concept and
        -- handling missing data as n/a
        CASE
            WHEN UPPER(TRIM(cst_marital_status)) = 'M' THEN 'Married'
            WHEN UPPER(TRIM(cst_marital_status)) = 'S' THEN 'Single'
            ELSE 'n/a'
        END AS cst_marital_status,
        CASE
            WHEN UPPER(TRIM(cst_gender)) = 'F' THEN 'Female'
            WHEN UPPER(TRIM(cst_gender)) = 'M' THEN 'Male'
            ELSE 'n/a'
        END AS cst_gender,
        cst_create_date
    FROM (
        -- Rank the repeated registries of the pkey order by creation date
        -- to identify duplicates
        SELECT 
            *,
            ROW_NUMBER() OVER(  PARTITION BY cst_id
                                ORDER BY cst_create_date DESC)
            AS flag_last
        FROM bronze.crm_cust_info
        WHERE cst_id IS NOT NULL
    ) AS o
    -- Keep the last registry for the primery key cst_id as a data filter
    WHERE flag_last = 1;

    RAISE NOTICE '--> Inserting data into table:[silver.crm_cust_info]';
    end_time := clock_timestamp();
    RAISE NOTICE '>>>> Load duration: % s', ROUND(EXTRACT(EPOCH FROM (end_time - start_time))::numeric, 3);

    start_time := clock_timestamp();
    TRUNCATE TABLE silver.crm_prd_info;
    RAISE NOTICE '--> Truncating table:[silver.crm_prd_info]';

    INSERT INTO silver.crm_prd_info(
        prd_id,
        cat_id,
        prd_key,
        prd_nm,
        prd_cost,
        prd_line,
        prd_start_dt,
        prd_end_dt
    )
    SELECT
        prd_id,
        -- Split the column prd_key into two columns: the first 5 characters
        -- turn into cat_id (category) and the rest into prd_key (which is related
        -- to the column sls_prd_key in the crm_sales_details table)
        REPLACE(SUBSTRING(prd_key,1,5), '-', '_') AS cat_id,
        SUBSTRING(prd_key,7, LENGTH(prd_key)) AS prd_key,
        prd_nm,
        -- Solve the NULL values in prd_cost turning them into zeros
        COALESCE(prd_cost,0) AS prd_cost,
        -- Standardize the values of prd_line into more friendly terms
        CASE UPPER(TRIM(prd_line))
            WHEN 'M' THEN 'Mountain'
            WHEN 'R' THEN 'Road'
            WHEN 'S' THEN 'Other sales'
            WHEN 'T' THEN 'Touring'
            ELSE 'n/a'
        END AS prd_line,
        prd_start_dt,
        -- Correcting the end dates using the start date of the next registry of the same
        -- product as the end date, and the NULL values of end date setting them as NOW()
        -- with date format
        COALESCE((LEAD(prd_start_dt) OVER (PARTITION BY prd_key ORDER BY prd_start_dt) -1),NOW()::date) 
        AS prd_end_dt
    FROM bronze.crm_prd_info
    ORDER BY prd_id;

    RAISE NOTICE '--> Inserting data into table:[silver.crm_prd_info]';
    end_time := clock_timestamp();
    RAISE NOTICE '>>>> Load duration: % s', ROUND(EXTRACT(EPOCH FROM (end_time - start_time))::numeric, 3);

    start_time := clock_timestamp();
    TRUNCATE TABLE silver.crm_sales_details;
    RAISE NOTICE '--> Truncating table:[silver.crm_sales_details]';

    INSERT INTO silver.crm_sales_details (
        sls_ord_num,
        sls_prd_key,
        sls_cust_id,
        sls_order_dt,
        sls_ship_dt,
        sls_due_dt,
        sls_sales,
        sls_quantity,
        sls_price
    )
    SELECT
        sls_ord_num,
        sls_prd_key,
        sls_cust_id,
        -- As the bronze layer table columns corresponding to the dates: sls_order_dt,
        -- sls_ship_dt & sls_due_dt were set as INT, first a CAST to string is needed
        -- in order to validate if the date is valid, as it must be different from zero
        -- or having more than 8 characters, where the first 4 correspond to the year,
        -- the next 2 for the month and the last 2 for the day (ex: 20160401). If the
        -- date is not valid, the value is set to NULL
        CASE 
            WHEN sls_order_dt = 0 OR LENGTH(sls_order_dt::TEXT) != 8 THEN 
                NULL
            ELSE
                (sls_order_dt::TEXT)::DATE
        END AS sls_order_dt,
        CASE 
            WHEN sls_ship_dt = 0 OR LENGTH(sls_ship_dt::TEXT) != 8 THEN NULL
            ELSE
                (sls_ship_dt::TEXT)::DATE
        END AS sls_ship_dt,
        CASE 
            WHEN sls_due_dt = 0 OR LENGTH(sls_due_dt::TEXT) != 8 THEN NULL
            ELSE
                (sls_due_dt::TEXT)::DATE
        END AS sls_due_dt,
        -- If the sales are negative, zero or the value is different from the product of the 
        -- price by the quantity, said product is applied, otherwise no transformation is needed
        CASE
            WHEN sls_sales <= 0 OR sls_sales != sls_quantity * ABS(sls_price) OR sls_sales IS NULL THEN
                sls_quantity * ABS(sls_price)
            ELSE
                sls_sales
        END AS sls_sales,
        sls_quantity,
        -- If the price is negative, the function ABS is applied. If it is zero or null, then 
        -- the quotient of the sales by the quantity is applied, however, a validation is needed
        -- in order to not divide by zero (NULLIF), in which case the value is set to NULL.
        -- Otherwise no transformation is needed
        CASE
            WHEN sls_price < 0 THEN
                ABS(sls_price)
            WHEN sls_price = 0 OR sls_price IS NULL THEN
                sls_sales/NULLIF(sls_quantity,0)
            ELSE
                sls_price
        END AS sls_price
    FROM bronze.crm_sales_details;

    RAISE NOTICE '--> Inserting data into table:[silver.crm_sales_details]';
    end_time := clock_timestamp();
    RAISE NOTICE '>>>> Load duration: % s', ROUND(EXTRACT(EPOCH FROM (end_time - start_time))::numeric, 3);

    RAISE NOTICE '-------------------------------------';
    RAISE NOTICE 'Loading ERP tables';
    RAISE NOTICE '-------------------------------------';

    start_time := clock_timestamp();
    TRUNCATE TABLE silver.erp_cust_az12;
    RAISE NOTICE '--> Truncating table:[silver.erp_cust_az12]';

    INSERT INTO silver.erp_cust_az12 (
        cid,
        bdate,
        gen
    )
    SELECT
        -- A standardization of the values in cid is needed as some start with NASAW,
        -- while the rest start with just AW, so the first 3 characters were removed.
        -- Also, as the cid column is related to cst_key from silver.crm_cust_info, with
        -- said trasnformation the data is ready to be joined
        CASE 
            WHEN cid LIKE 'NAS%' THEN 
                SUBSTRING(cid,4) 
            ELSE cid 
        END AS cid,
        -- A validation of the dates is needed as dates in the future could exists in the
        -- registry, so any date subsequent to the present day is set to NULL, otherwise 
        -- no transformation is needed
        CASE
            WHEN bdate > NOW() THEN
                NULL
            ELSE bdate
        END AS bdate,
        -- As several forms of the gender could be added (ex: M, Male, male, MaLe), a standardization
        -- of the selected gender is needed, in this case: Male & Female, otherwise is set as n/a
        CASE
            WHEN UPPER(TRIM(gen)) IN ('F', 'FEMALE') THEN 'Female'
            WHEN UPPER(TRIM(gen)) IN ('M', 'MALE') THEN 'Male'
            ELSE 'n/a'
        END AS gen
    FROM bronze.erp_cust_az12;

    RAISE NOTICE '--> Inserting data into table:[silver.erp_cust_az12]';
    end_time := clock_timestamp();
    RAISE NOTICE '>>>> Load duration: % s', ROUND(EXTRACT(EPOCH FROM (end_time - start_time))::numeric, 3);

    start_time := clock_timestamp();
    TRUNCATE TABLE silver.erp_loc_a101;
    RAISE NOTICE '--> Truncating table:[silver.erp_loc_a101]';

    INSERT INTO silver.erp_loc_a101 (
        cid,
        cntry
    )
    SELECT
        -- As cid is related to cst_key from silver.crm_cust_info, and the former contains a dash,
        -- the removal of said dash is needed to standardize the column
        REPLACE(cid, '-','') AS cid,
        -- Inside the cntry column, several options exists, among them several forms of the same
        -- country (ex: US, USA, United States), which why a standardization of the names was
        -- perfomed. Also every value was trim to ensure that no extra values were addded to to spaces
        CASE
            WHEN TRIM(cntry) IN ('USA','US') THEN 'United States'
            WHEN TRIM(cntry) = 'DE' THEN 'Germany'
            WHEN TRIM(cntry) = '' OR TRIM(cntry) IS NULL THEN 'n/a'
            ELSE TRIM(cntry)
        END AS cntry
    FROM bronze.erp_loc_a101;

    RAISE NOTICE '--> Inserting data into table:[silver.erp_loc_a101]';
    end_time := clock_timestamp();
    RAISE NOTICE '>>>> Load duration: % s', ROUND(EXTRACT(EPOCH FROM (end_time - start_time))::numeric, 3);

    start_time := clock_timestamp();
    TRUNCATE TABLE silver.erp_px_cat_g1v2;
    RAISE NOTICE '--> Truncating table:[silver.erp_px_cat_g1v2]';

    INSERT INTO silver.erp_px_cat_g1v2 (
        id,
        cat,
        subcat,
        maintenance
    )
    SELECT 
        -- No transformation was needed
        id,
        cat,
        subcat,
        maintenance
    FROM bronze.erp_px_cat_g1v2;

    RAISE NOTICE '--> Inserting data into table:[silver.erp_px_cat_g1v2]';
    end_time := clock_timestamp();
    RAISE NOTICE '>>>> Load duration: % s', ROUND(EXTRACT(EPOCH FROM (end_time - start_time))::numeric, 3);

    --=================================================================================

    batch_end_time := clock_timestamp();
    RAISE NOTICE '======================================================================';
    RAISE NOTICE 'LOADING COMPLETE: % s', ROUND(EXTRACT(EPOCH FROM (batch_end_time - batch_start_time))::numeric, 3);
    RAISE NOTICE '======================================================================';
    
    --=================================================================================
    -- Exception management

    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS 
            err_code    = RETURNED_SQLSTATE,
            err_message = MESSAGE_TEXT,
            err_detail  = PG_EXCEPTION_DETAIL,
            err_hint    = PG_EXCEPTION_HINT;

        RAISE NOTICE '======================================================================';
        RAISE NOTICE 'ERROR OCCURRED DURING LOADING OF THE BRONZE LAYER            ';
        RAISE NOTICE 'ERROR CODE: %', err_code;
        RAISE NOTICE 'ERROR MESSAGE: %', err_message;
        RAISE NOTICE 'ERROR DETAIL: %', err_detail;
        RAISE NOTICE '======================================================================';
END;
$$;
