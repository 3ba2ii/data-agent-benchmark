CREATE SCHEMA core;
CREATE SCHEMA cards;
CREATE SCHEMA risk;
CREATE SCHEMA lending;
-- Legacy core-banking system (cryptic 8.3-era naming kept after the 2024 platform migration).
-- Branch network: regions (RGN) -> districts (DST) -> branches (BRN) via parnt_brnch_id.
CREATE TABLE core.brnch_mstr (
    brnch_id       int          NOT NULL CONSTRAINT pk_brnch_mstr PRIMARY KEY,
    brnch_cd       varchar(6)   NOT NULL,
    brnch_nm       varchar(80) NOT NULL,
    brnch_typ      char(3)      NOT NULL,   -- RGN / DST / BRN
    parnt_brnch_id int          NULL CONSTRAINT fk_brnch_parent REFERENCES core.brnch_mstr(brnch_id),
    opn_dt         date         NOT NULL,
    cls_dt         date         NULL
);
CREATE TABLE core.ccy_lkp (
    ccy_cd   char(3)      NOT NULL CONSTRAINT pk_ccy_lkp PRIMARY KEY,
    ccy_nm   varchar(40) NOT NULL,
    dec_plcs smallint      NOT NULL
);
-- Effective-dated FX: usd_rt = USD value of one unit of ccy_cd, valid from eff_dt until the next eff_dt.
CREATE TABLE core.fx_rt_hist (
    ccy_cd char(3)       NOT NULL CONSTRAINT fk_fx_ccy REFERENCES core.ccy_lkp(ccy_cd),
    eff_dt date          NOT NULL,
    usd_rt numeric(12,6) NOT NULL,
    CONSTRAINT pk_fx_rt_hist PRIMARY KEY (ccy_cd, eff_dt)
);
-- Customer master. cust_typ_cd: I = individual, C = corporate. del_flg = 'Y' marks logically deleted (merged/duplicate) records.
CREATE TABLE core.cust_mstr (
    cust_no       int           NOT NULL CONSTRAINT pk_cust_mstr PRIMARY KEY,
    cust_typ_cd   char(1)       NOT NULL,
    cust_nm       varchar(120) NOT NULL,
    brth_dt       date          NULL,
    home_brnch_id int           NOT NULL CONSTRAINT fk_cust_brnch REFERENCES core.brnch_mstr(brnch_id),
    kyc_rsk_cd    char(1)       NOT NULL,   -- L / M / H
    onbrd_dt      date          NOT NULL,
    del_flg       char(1)       NOT NULL,
    lst_upd_ts    timestamp(0)  NOT NULL
);
-- Extended customer attributes (EAV): MKT_UREF, PREF_LANG, EMAIL_OPTIN, SEGMENT.
CREATE TABLE core.cust_xattr (
    cust_no  int           NOT NULL CONSTRAINT fk_xattr_cust REFERENCES core.cust_mstr(cust_no),
    attr_cd  varchar(12)   NOT NULL,
    attr_val varchar(100) NOT NULL,
    upd_ts   timestamp(0)  NOT NULL,
    CONSTRAINT pk_cust_xattr PRIMARY KEY (cust_no, attr_cd)
);
-- Corporate banking profile; biz_id = marketplace business account (Accounts.business_accounts.biz_id).
CREATE TABLE core.corp_prfl (
    cust_no    int           NOT NULL CONSTRAINT pk_corp_prfl PRIMARY KEY CONSTRAINT fk_corp_cust REFERENCES core.cust_mstr(cust_no),
    biz_id     int           NULL,
    lgl_nm     varchar(120) NOT NULL,
    rgstrn_no  varchar(16)   NOT NULL,
    rm_cd      varchar(8)    NOT NULL,
    annl_rev_band varchar(8) NOT NULL
);
CREATE TABLE core.prod_lkp (
    prod_cd  varchar(4)   NOT NULL CONSTRAINT pk_prod_lkp PRIMARY KEY,
    prod_nm  varchar(60) NOT NULL,
    prod_cls varchar(8)   NOT NULL
);
-- Deposit accounts. acct_stat_cd: A active, D dormant, F frozen, C closed.
CREATE TABLE core.acct_mstr (
    acct_id      int           NOT NULL CONSTRAINT pk_acct_mstr PRIMARY KEY,
    acct_no      varchar(12)   NOT NULL,
    cust_no      int           NOT NULL CONSTRAINT fk_acct_cust REFERENCES core.cust_mstr(cust_no),
    prod_cd      varchar(4)    NOT NULL CONSTRAINT fk_acct_prod REFERENCES core.prod_lkp(prod_cd),
    ccy_cd       char(3)       NOT NULL CONSTRAINT fk_acct_ccy REFERENCES core.ccy_lkp(ccy_cd),
    brnch_id     int           NOT NULL CONSTRAINT fk_acct_brnch REFERENCES core.brnch_mstr(brnch_id),
    opn_dt       date          NOT NULL,
    cls_dt       date          NULL,
    acct_stat_cd char(1)       NOT NULL,
    od_lmt       numeric(12,2) NOT NULL
);
CREATE TABLE core.txn_cd_lkp (
    txn_cd     varchar(4)   NOT NULL CONSTRAINT pk_txn_cd_lkp PRIMARY KEY,
    txn_desc   varchar(60) NOT NULL,
    txn_cat    varchar(4)   NOT NULL,   -- DEP / WDL / XFR / PMT / FEE / FRF / INT / SYS
    dflt_dr_cr char(1)      NOT NULL
);
-- Posted transactions in account currency. txn_amt is always positive; dr_cr_ind (D = debit, C = credit) gives the direction.
CREATE TABLE core.txn_hist (
    txn_id    bigint        NOT NULL CONSTRAINT pk_txn_hist PRIMARY KEY,
    acct_id   int           NOT NULL CONSTRAINT fk_txn_acct REFERENCES core.acct_mstr(acct_id),
    txn_cd    varchar(4)    NOT NULL CONSTRAINT fk_txn_cd REFERENCES core.txn_cd_lkp(txn_cd),
    dr_cr_ind char(1)       NOT NULL,
    txn_amt   numeric(14,2) NOT NULL,
    val_dt    date          NOT NULL,
    post_ts   timestamp(0)  NOT NULL,
    chnl_cd   varchar(4)    NOT NULL
);
-- Balance snapshot produced by the nightly batch (job disabled after the Q1-2026 close).
CREATE TABLE core.acct_bal_snap (
    acct_id  int           NOT NULL CONSTRAINT pk_acct_bal_snap PRIMARY KEY,
    snap_dt  date          NOT NULL,
    ccy_cd   char(3)       NOT NULL,
    ldgr_bal numeric(14,2) NOT NULL,
    avl_bal  numeric(14,2) NOT NULL
);
CREATE TABLE cards.mcc_lkp (
    mcc      char(4)      NOT NULL CONSTRAINT pk_mcc_lkp PRIMARY KEY,
    mcc_desc varchar(80) NOT NULL,
    mcc_grp  varchar(20)  NOT NULL
);
-- Debit cards. card_stat_cd: ACT active, BLK blocked, LST lost/stolen (replaced), CLS closed with account. blk_dt = date it stopped working.
CREATE TABLE cards.card_mstr (
    card_id      int          NOT NULL CONSTRAINT pk_card_mstr PRIMARY KEY,
    acct_id      int          NOT NULL CONSTRAINT fk_card_acct REFERENCES core.acct_mstr(acct_id),
    pan_msk      varchar(19)  NOT NULL,
    ntwrk        varchar(4)   NOT NULL,
    iss_dt       date         NOT NULL,
    exp_dt       date         NOT NULL,
    card_stat_cd char(3)      NOT NULL,
    blk_dt       date         NULL
);
-- Card authorization requests. resp_cd '00' = approved, anything else = declined. Amount in merchant currency.
CREATE TABLE cards.auth_log (
    auth_id     bigint        NOT NULL CONSTRAINT pk_auth_log PRIMARY KEY,
    card_id     int           NOT NULL CONSTRAINT fk_auth_card REFERENCES cards.card_mstr(card_id),
    auth_ts     timestamp(0)  NOT NULL,
    mcc         char(4)       NOT NULL CONSTRAINT fk_auth_mcc REFERENCES cards.mcc_lkp(mcc),
    merch_nm    varchar(60)  NOT NULL,
    merch_cntry char(2)       NOT NULL,
    auth_amt    numeric(12,2) NOT NULL,
    auth_ccy    char(3)       NOT NULL,
    entry_md    varchar(6)    NOT NULL,
    resp_cd     char(2)       NOT NULL
);
CREATE TABLE cards.resp_cd_lkp (
    resp_cd   char(2)      NOT NULL CONSTRAINT pk_resp_cd_lkp PRIMARY KEY,
    resp_desc varchar(60) NOT NULL
);
-- Fraud alerts raised by the real-time scoring engine. rule_hits = JSON array [{"rule":..., "w":...}]; rsk_scr = sum of weights.
CREATE TABLE risk.frd_alrt (
    alrt_id    int           NOT NULL CONSTRAINT pk_frd_alrt PRIMARY KEY,
    auth_id    bigint        NOT NULL CONSTRAINT fk_alrt_auth REFERENCES cards.auth_log(auth_id),
    card_id    int           NOT NULL CONSTRAINT fk_alrt_card REFERENCES cards.card_mstr(card_id),
    crt_ts     timestamp(0)  NOT NULL,
    rsk_scr    smallint      NOT NULL,
    rule_hits  jsonb NOT NULL,
    alrt_stat  varchar(10)   NOT NULL,  -- OPEN / CONFIRMED / FALSE_POS / DISMISSED
    analyst_cd varchar(8)    NULL,
    rslv_ts    timestamp(0)  NULL
);
-- Loans. dlq_bkt_cd is computed by the month-end delinquency batch as of dlq_asof_dt.
CREATE TABLE lending.loan_mstr (
    loan_id      int           NOT NULL CONSTRAINT pk_loan_mstr PRIMARY KEY,
    loan_no      varchar(12)   NOT NULL,
    cust_no      int           NOT NULL CONSTRAINT fk_loan_cust REFERENCES core.cust_mstr(cust_no),
    loan_typ     varchar(5)    NOT NULL,   -- MTG / AUTO / PERS / HELOC / SME
    brnch_id     int           NOT NULL CONSTRAINT fk_loan_brnch REFERENCES core.brnch_mstr(brnch_id),
    prin_amt     numeric(14,2) NOT NULL,
    int_rt       numeric(6,4)  NOT NULL,   -- annual rate, e.g. 0.0675
    term_mth     smallint      NOT NULL,
    orig_dt      date          NOT NULL,
    inst_amt     numeric(12,2) NOT NULL,
    loan_stat_cd varchar(6)    NOT NULL,   -- ACTV / CLSD / CHGOFF
    dlq_bkt_cd   varchar(6)    NULL,   -- CUR / 1-29 / 30-59 / 60-89 / 90+ / CO
    dlq_asof_dt  date          NULL
);
-- Repayment schedule (materialised up to 12 months ahead).
CREATE TABLE lending.rpmt_sched (
    loan_id int           NOT NULL CONSTRAINT fk_sched_loan REFERENCES lending.loan_mstr(loan_id),
    inst_no smallint      NOT NULL,
    due_dt  date          NOT NULL,
    due_amt numeric(12,2) NOT NULL,
    CONSTRAINT pk_rpmt_sched PRIMARY KEY (loan_id, inst_no)
);
-- Payments received against installments (an installment may be paid in several parts, late, or not at all).
CREATE TABLE lending.rpmt_txn (
    pmt_id  int           NOT NULL CONSTRAINT pk_rpmt_txn PRIMARY KEY,
    loan_id int           NOT NULL,
    inst_no smallint      NOT NULL,
    pmt_dt  date          NOT NULL,
    pmt_amt numeric(12,2) NOT NULL,
    CONSTRAINT fk_pmt_sched FOREIGN KEY (loan_id, inst_no) REFERENCES lending.rpmt_sched(loan_id, inst_no)
);
