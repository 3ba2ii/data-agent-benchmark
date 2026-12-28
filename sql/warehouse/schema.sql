CREATE SCHEMA dw;
CREATE SCHEMA stg;
CREATE SCHEMA mart;

CREATE TABLE dw.dim_date (
    date_key         int         NOT NULL PRIMARY KEY,   -- yyyymmdd
    full_date        date        NOT NULL,
    calendar_year    smallint    NOT NULL,
    calendar_quarter smallint    NOT NULL,
    calendar_month   smallint    NOT NULL,
    month_name       varchar(10) NOT NULL,
    day_name         varchar(10) NOT NULL,
    is_weekend       boolean     NOT NULL,
    fiscal_year      smallint    NOT NULL,   -- fiscal year starts 1 July: FY2026 = Jul 2025 - Jun 2026
    fiscal_quarter   smallint    NOT NULL,
    fiscal_month     smallint    NOT NULL
);
CREATE TABLE dw.dim_city (
    city_sk     int         NOT NULL PRIMARY KEY,
    city_bk     int         NOT NULL,   -- accounts city_id
    city_name   varchar(80) NOT NULL,
    city_code   varchar(20) NOT NULL,
    region_name varchar(50) NOT NULL,
    product_mix varchar(10) NOT NULL
);
-- Type-2 slowly changing dimension: one row per version; valid_to is exclusive.
CREATE TABLE dw.dim_business_account (
    biz_sk       int          NOT NULL PRIMARY KEY,
    biz_bk       int          NOT NULL,   -- accounts biz_id
    biz_name     varchar(120) NOT NULL,
    segment      varchar(16)  NOT NULL,
    country_code char(2)      NOT NULL,
    valid_from   date         NOT NULL,
    valid_to     date         NULL,
    is_current   boolean      NOT NULL
);
CREATE TABLE dw.dim_user (
    user_sk    int         NOT NULL PRIMARY KEY,
    user_ref   varchar(12) NOT NULL,
    city_sk    int         NULL REFERENCES dw.dim_city(city_sk),
    biz_bk     int         NULL,
    status     varchar(16) NOT NULL,
    valid_from date        NOT NULL,
    valid_to   date        NULL,
    is_current boolean     NOT NULL
);
CREATE TABLE dw.dim_trip_status (
    status_sk   int         NOT NULL PRIMARY KEY,
    status_hex  varchar(10) NOT NULL,
    status_name varchar(60) NOT NULL
);
CREATE TABLE dw.fact_trips_daily (
    date_key   int NOT NULL REFERENCES dw.dim_date(date_key),
    user_sk    int NOT NULL REFERENCES dw.dim_user(user_sk),
    status_sk  int NOT NULL REFERENCES dw.dim_trip_status(status_sk),
    trip_count int NOT NULL,
    CONSTRAINT pk_fact_trips_daily PRIMARY KEY (date_key, user_sk, status_sk)
);
-- Grain: one B2B sales order line (non-cancelled orders); business account = top-level customer at time of sale.
CREATE TABLE dw.fact_b2b_sales (
    sales_line_sk   bigint        NOT NULL PRIMARY KEY,
    date_key        int           NOT NULL REFERENCES dw.dim_date(date_key),
    biz_sk          int           NOT NULL REFERENCES dw.dim_business_account(biz_sk),
    city_sk         int           NULL REFERENCES dw.dim_city(city_sk),
    product_sku     varchar(24)   NOT NULL,
    product_type    varchar(12)   NOT NULL,
    units           int           NOT NULL,
    net_revenue_usd numeric(14,2) NOT NULL,
    source_order_id int           NOT NULL,
    source_line_no  smallint      NOT NULL
);
CREATE TABLE dw.etl_batches (
    batch_id       int          NOT NULL PRIMARY KEY,
    source_system  varchar(30)  NOT NULL,
    loaded_through date         NOT NULL,
    loaded_at      timestamp(0) NOT NULL,
    rows_loaded    int          NOT NULL
);
-- Staging, filled by the seeder's ETL (COPY streaming) and dropped after transform.
CREATE TABLE stg.users (user_id int, user_ref varchar(12), home_city_id int, biz_id int, signed_up_on date, status varchar(16));
CREATE TABLE stg.biz (biz_id int, biz_name varchar(120), segment varchar(16), country_code char(2));
CREATE TABLE stg.cities (city_id int, city_name varchar(80), city_code varchar(20), region_name varchar(50), product_mix varchar(10));
CREATE TABLE stg.statuses (st_cd int, st_hex varchar(10), st_nm varchar(60));
CREATE TABLE stg.trips (dt date, rdr_ref varchar(12), st_cd int, cnt int);
CREATE TABLE stg.sales (order_id int, line_no smallint, order_date date, biz_id int, sku varchar(24), product_type varchar(12),
                        city_code varchar(20), qty int, net_usd numeric(14,2));
