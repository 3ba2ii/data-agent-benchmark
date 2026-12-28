CREATE SCHEMA crm;
CREATE SCHEMA cat;
CREATE SCHEMA sales;
CREATE SCHEMA fx;
CREATE SCHEMA archive;
CREATE SCHEMA rpt;

CREATE TABLE crm.accounts (
    account_id        int          NOT NULL PRIMARY KEY,
    account_name      varchar(160) NOT NULL,
    org_ref           varchar(12)  NULL,      -- 'BIZ-000123' = accounts business_accounts.biz_id 123 (top-level accounts only)
    parent_account_id int          NULL REFERENCES crm.accounts(account_id),
    country_code      char(2)      NOT NULL,
    segment           varchar(16)  NOT NULL,
    created_on        date         NOT NULL,
    is_deleted        boolean      NOT NULL   -- soft delete
);
CREATE TABLE sales.reps (
    rep_id         int         NOT NULL PRIMARY KEY,
    rep_name       varchar(80) NOT NULL,
    title          varchar(20) NOT NULL,      -- VP / Director / Account Manager
    region         varchar(8)  NOT NULL,
    manager_rep_id int         NULL REFERENCES sales.reps(rep_id)
);
CREATE TABLE cat.products (
    product_id   int          NOT NULL PRIMARY KEY,
    sku          varchar(24)  NOT NULL UNIQUE,
    product_name varchar(120) NOT NULL,
    product_type varchar(12)  NOT NULL,       -- Ride / AddOn / Membership / Service
    city_code    varchar(20)  NULL,           -- accounts cities.city_code for ride credits
    is_active    boolean      NOT NULL
);
CREATE TABLE cat.price_list (
    price_id   int           NOT NULL PRIMARY KEY,
    product_id int           NOT NULL REFERENCES cat.products(product_id),
    currency   char(3)       NOT NULL,
    list_price numeric(12,2) NOT NULL,
    valid_from date          NOT NULL,        -- inclusive
    valid_to   date          NULL             -- exclusive; NULL = still valid
);
CREATE TABLE fx.daily_rates (
    rate_date    date          NOT NULL,      -- business days only
    currency     char(3)       NOT NULL,
    usd_per_unit numeric(18,8) NOT NULL,
    CONSTRAINT pk_daily_rates PRIMARY KEY (rate_date, currency)
);
CREATE TABLE sales.orders (
    order_id   int         NOT NULL PRIMARY KEY,
    account_id int         NOT NULL REFERENCES crm.accounts(account_id),
    rep_id     int         NOT NULL REFERENCES sales.reps(rep_id),
    order_date date        NOT NULL,
    currency   char(3)     NOT NULL,          -- currency of unit prices on the lines
    channel    varchar(10) NOT NULL,
    status     varchar(10) NOT NULL           -- Placed / Fulfilled / Cancelled / Refunded
);
CREATE TABLE sales.order_lines (
    order_id     int           NOT NULL REFERENCES sales.orders(order_id),
    line_no      smallint      NOT NULL,
    product_id   int           NOT NULL REFERENCES cat.products(product_id),
    qty          int           NOT NULL,
    unit_price   numeric(12,2) NOT NULL,      -- list price in order currency at order date
    discount_pct numeric(5,2)  NOT NULL,      -- 10.00 = 10 %
    CONSTRAINT pk_order_lines PRIMARY KEY (order_id, line_no)
);
CREATE TABLE sales.fulfillments (
    fulfillment_id int         NOT NULL PRIMARY KEY,
    order_id       int         NOT NULL REFERENCES sales.orders(order_id),
    channel        varchar(20) NOT NULL,      -- how vouchers/credits were delivered
    issued_on      date        NOT NULL,
    activated_on   date        NULL
);
-- Decoy: orders from the previous order-management system.
CREATE TABLE archive.orders_2024 (
    order_id     int           NOT NULL PRIMARY KEY,
    account_id   int           NOT NULL,
    order_date   date          NOT NULL,
    currency     char(3)       NOT NULL,
    total_amount numeric(14,2) NOT NULL,
    status       varchar(10)   NOT NULL
);
