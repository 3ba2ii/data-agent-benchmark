CREATE SCHEMA archive;
-- Two-level catalog tree: departments (parent_category_id NULL) and their sub-categories.
CREATE TABLE public.categories (
    category_id        int          NOT NULL PRIMARY KEY,
    parent_category_id int          NULL REFERENCES public.categories(category_id),
    category_name      varchar(60) NOT NULL,
    slug               varchar(60)  NOT NULL
);
CREATE TABLE public.brands (
    brand_id      int          NOT NULL PRIMARY KEY,
    brand_name    varchar(60) NOT NULL,
    country_code  char(2)      NOT NULL
);
CREATE TABLE public.products (
    product_id      int            NOT NULL PRIMARY KEY,
    sku             varchar(20)    NOT NULL,
    product_name    varchar(120)  NOT NULL,
    category_id     int            NOT NULL REFERENCES public.categories(category_id),
    brand_id        int            NOT NULL REFERENCES public.brands(brand_id),
    list_price_usd  numeric(10,2)  NOT NULL,
    attrs           jsonb        NOT NULL,   -- JSON: color, weight_g, warranty_months, eco_certified (optional)
    is_discontinued boolean            NOT NULL,
    created_at      timestamp(0)   NOT NULL
);
CREATE TABLE public.customers (
    customer_id      int           NOT NULL PRIMARY KEY,
    email            varchar(80)   NOT NULL,
    full_name        varchar(80)  NOT NULL,
    country_code     char(2)       NOT NULL,
    loyalty_user_ref varchar(12)   NULL,      -- linked marketplace account (user_ref, e.g. U00000042)
    loyalty_tier     varchar(10)   NULL,      -- Silver / Gold / Platinum (linked accounts only)
    marketing_opt_in boolean           NOT NULL,
    is_test_account  boolean           NOT NULL,  -- internal QA accounts, exclude from business metrics
    created_at       timestamp(0)  NOT NULL,
    deleted_at       timestamp(0)  NULL       -- soft delete (GDPR erasure request)
);
CREATE TABLE public.coupons (
    coupon_id    int          NOT NULL PRIMARY KEY,
    coupon_code  varchar(20)  NOT NULL,
    discount_pct smallint      NOT NULL,
    campaign     varchar(60) NOT NULL,
    valid_from   date         NOT NULL,
    valid_to     date         NOT NULL
);
-- Monthly FX: USD value of one unit of the currency.
CREATE TABLE public.fx_rates (
    currency_code char(3)       NOT NULL,
    rate_month    date          NOT NULL,
    usd_per_unit  numeric(10,6) NOT NULL,
    CONSTRAINT pk_shop_fx_rates PRIMARY KEY (currency_code, rate_month)
);
-- Amounts on orders/order_items are in the order currency.
CREATE TABLE public.orders (
    order_id      int           NOT NULL PRIMARY KEY,
    customer_id   int           NOT NULL REFERENCES public.customers(customer_id),
    order_ts      timestamp(0)  NOT NULL,
    status        varchar(12)   NOT NULL,   -- Processing / Shipped / Delivered / Cancelled
    channel       varchar(12)   NOT NULL,   -- Web / iOS / Android / Marketplace
    coupon_id     int           NULL REFERENCES public.coupons(coupon_id),
    currency_code char(3)       NOT NULL,
    shipping_fee  numeric(10,2) NOT NULL,
    line_count    smallint       NOT NULL
);
CREATE TABLE public.order_items (
    order_item_id   int           NOT NULL PRIMARY KEY,
    order_id        int           NOT NULL REFERENCES public.orders(order_id),
    line_no         smallint       NOT NULL,
    product_id      int           NOT NULL REFERENCES public.products(product_id),
    quantity        int           NOT NULL,
    unit_price      numeric(10,2) NOT NULL,   -- order currency
    discount_amount numeric(10,2) NOT NULL    -- coupon discount for the line, order currency
);
CREATE TABLE public.warehouses (
    warehouse_id   int          NOT NULL PRIMARY KEY,
    warehouse_code varchar(10)  NOT NULL,
    city           varchar(60) NOT NULL,
    country_code   char(2)      NOT NULL,
    is_active      boolean          NOT NULL
);
-- Stock count taken on the 1st of each month; a snapshot is valid until the next one.
CREATE TABLE public.inventory_snapshots (
    snapshot_date date NOT NULL,
    warehouse_id  int  NOT NULL REFERENCES public.warehouses(warehouse_id),
    product_id    int  NOT NULL REFERENCES public.products(product_id),
    qty_on_hand   int  NOT NULL,
    qty_reserved  int  NOT NULL,
    CONSTRAINT pk_shop_inventory_snapshots PRIMARY KEY (snapshot_date, warehouse_id, product_id)
);
CREATE TABLE public.returns (
    return_id       int           NOT NULL PRIMARY KEY,
    order_item_id   int           NOT NULL REFERENCES public.order_items(order_item_id),
    requested_at    timestamp(0)  NOT NULL,
    reason_code     varchar(20)   NOT NULL,
    status          varchar(12)   NOT NULL,   -- Requested / Approved / Rejected / Refunded
    refund_amount   numeric(10,2) NULL,       -- in refund_currency
    refund_currency char(3)       NULL,
    refunded_at     timestamp(0)  NULL
);
-- Decoy: nightly product sales aggregate, job disabled since the 2025-09-30 refresh.
CREATE TABLE public.product_sales_cache (
    product_id        int           NOT NULL PRIMARY KEY,
    units_sold        int           NOT NULL,
    gross_revenue_usd numeric(14,2) NOT NULL,
    last_refreshed    timestamp(0)  NOT NULL
);
-- Decoy: partial copy of H1-2025 orders from the old storefront migration.
CREATE TABLE archive.orders_migrated (
    ord_no   int          NOT NULL PRIMARY KEY,
    cust     int          NOT NULL,
    ord_dt   timestamp(0) NOT NULL,
    stat_cd  char(1)      NOT NULL,   -- C / S / D / P
    chan     varchar(12)  NOT NULL,
    migrated timestamp(0) NOT NULL
);
