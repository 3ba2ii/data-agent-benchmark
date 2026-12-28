CREATE SCHEMA ops;
CREATE SCHEMA stg;

-- Legacy trip platform: cryptic names kept from the original dispatch system.
CREATE TABLE ops.st_lkp (
    st_cd  int         NOT NULL PRIMARY KEY,   -- trip status code (decimal)
    st_hex varchar(10) NOT NULL,               -- legacy hex code
    st_nm  varchar(60) NOT NULL
);
CREATE TABLE ops.drv (
    drv_id int         NOT NULL PRIMARY KEY,
    drv_nm varchar(60) NOT NULL,
    plt_no varchar(20) NOT NULL,               -- licence plate
    flt    varchar(40) NOT NULL                -- fleet partner
);
CREATE TABLE ops.zn (
    zn_id      int          NOT NULL PRIMARY KEY,
    zn_nm      varchar(120) NOT NULL,
    cty_id     int          NOT NULL,          -- accounts cities.city_id
    srg_tier   smallint     NOT NULL,
    zn_st      varchar(16)  NOT NULL,          -- Open / Restricted / Surge / Closed
    ops_team   varchar(40)  NOT NULL,
    opened_utc timestamp(0) NOT NULL
);
CREATE TABLE ops.trp_evt (
    trp_id  bigint        NOT NULL PRIMARY KEY,
    rdr_ref varchar(12)   NOT NULL,           -- rider user_ref
    trp_utc timestamp(0)  NOT NULL,
    zn_id   int           NOT NULL REFERENCES ops.zn(zn_id),
    st_cd   int           NOT NULL REFERENCES ops.st_lkp(st_cd),
    drv_id  int           NULL REFERENCES ops.drv(drv_id),
    app_ver varchar(20)   NOT NULL,
    fr_amt  numeric(10,2) NOT NULL,           -- fare, USD
    is_pl   boolean       NOT NULL            -- shared (pool) ride
);
-- Decoy: partial staging copy from the ingestion pipeline.
CREATE TABLE stg.trp_evt_import (
    import_row_id bigint       NOT NULL PRIMARY KEY,
    load_batch_id int          NOT NULL,
    rdr_ref       varchar(12)  NOT NULL,
    trp_utc       timestamp(0) NOT NULL,
    zn_id         int          NULL,
    st_cd         int          NULL,
    raw_len       int          NOT NULL
);
