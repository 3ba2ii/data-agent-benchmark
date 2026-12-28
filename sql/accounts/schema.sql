CREATE SCHEMA legacy;

CREATE TABLE public.regions (
    region_id   int         NOT NULL PRIMARY KEY,
    region_name varchar(50) NOT NULL
);
CREATE TABLE public.cities (
    city_id       int           NOT NULL PRIMARY KEY,
    region_id     int           NOT NULL REFERENCES public.regions(region_id),
    city_name     varchar(80)   NOT NULL,
    city_code     varchar(20)   NOT NULL,
    launch_date   date          NOT NULL,
    product_mix   varchar(10)   NOT NULL,   -- Rides / Eats / Both
    base_fare_usd numeric(10,2) NOT NULL,
    is_suspended  boolean       NOT NULL
);
-- Corporate customers ("business accounts") whose employees ride / order on a business profile.
CREATE TABLE public.business_accounts (
    biz_id       int          NOT NULL PRIMARY KEY,
    biz_name     varchar(120) NOT NULL,
    industry     varchar(40)  NOT NULL,
    segment      varchar(16)  NOT NULL,
    country_code char(2)      NOT NULL,
    created_at   timestamp(0) NOT NULL
);
CREATE TABLE public.users (
    user_id         int          NOT NULL PRIMARY KEY,
    user_ref        varchar(12)  NOT NULL,   -- public user id, e.g. U00000042
    home_city_id    int          NOT NULL REFERENCES public.cities(city_id),
    biz_id          int          NULL REFERENCES public.business_accounts(biz_id),
    signed_up_at    timestamp(0) NOT NULL,
    app_version     varchar(20)  NOT NULL,
    status          varchar(16)  NOT NULL,   -- Active / Dormant / Suspended / Deleted
    signup_platform varchar(8)   NOT NULL,
    last_seen_at    timestamp(0) NULL
);
-- Decoy: stale snapshot from the v1 user service, kept for "compatibility".
CREATE TABLE legacy.users_v1 (
    uid     int          NOT NULL PRIMARY KEY,
    ref     varchar(12)  NOT NULL,
    cty     varchar(40)  NOT NULL,
    biz     int          NULL,
    created timestamp(0) NOT NULL,
    state   varchar(10)  NOT NULL
);
