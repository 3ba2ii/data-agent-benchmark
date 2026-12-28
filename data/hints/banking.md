### Hints: banking
**Use these tables:**
- `core.cust_mstr` customers; `core.corp_prfl` corporate profile; `core.cust_xattr` extra attributes (EAV by `attr_cd`).
- `core.acct_mstr` deposit accounts; `core.txn_hist` posted transactions (source of truth for balances and flows).
- `cards.card_mstr` debit cards; `cards.auth_log` authorizations; `risk.frd_alrt` fraud alerts.
- `lending.loan_mstr` loans; `lending.rpmt_sched` installments due; `lending.rpmt_txn` payments received.

**Avoid / caveats:**
- `core.acct_bal_snap` - single snapshot as of 2026-03-31 (job disabled); recompute balances from `core.txn_hist`.
- `loan_mstr.dlq_bkt_cd` - batch frozen at `dlq_asof_dt` 2026-03-31 (NULL for later loans); derive current delinquency from schedule vs payments.
- `*_bak*`, `*_arch_*`, `rpt_cache_*`, `*_stg`, `stmt_req_q`, `etl_load_log`, `sys_param` - backups, caches, staging, logs.

**Codes and values:**
- `cust_typ_cd`: `I` individual, `C` corporate. `kyc_rsk_cd`: `L`/`M`/`H`.
- `acct_stat_cd`: `A` active, `D` dormant, `F` frozen, `C` closed. `prod_cls`: `CASA` (`CHK1`, `CHK2`, `BCHK`), `SAV` (`SAV1`, `SAV2`, `MMA1`, `BSAV`), `FCY` (`FCYA`).
- `txn_cat` (`core.txn_cd_lkp`): `DEP`, `WDL`, `XFR`, `PMT`, `FEE` (`F01`-`F04`), `FRF` fee refund (`F09`), `INT`, `SYS` (`BFW` balance brought forward at the 2025-01-01 migration, `CLS` closure settlement).
- `card_stat_cd`: `ACT`, `BLK` blocked, `LST` lost/stolen (replacement card issued), `CLS` closed. `ntwrk`: `VISA`/`MC`.
- `resp_cd`: `00` approved; else declined (`51` insufficient funds, `59` suspected fraud, `05`, `14`, `61`). `entry_md`: `CTLS`, `CHIP`, `MAG`, `MANUAL`, `ECOM`.
- `alrt_stat`: `OPEN`, `CONFIRMED` (true fraud), `FALSE_POS`, `DISMISSED`. `rule_hits` JSON `[{"rule":"GEO_MISMATCH","w":10}]`; `rsk_scr` = sum of `w`.
- `loan_typ`: `MTG`, `AUTO`, `PERS`, `HELOC`, `SME`; `loan_stat_cd`: `ACTV`, `CLSD`, `CHGOFF`; buckets `CUR`, `1-29`, `30-59`, `60-89`, `90+`, `CO`. `int_rt` annual decimal.
- Currencies: `USD`, `EUR`, `GBP`, `CAD`, `CHF`, `JPY` (0 decimals), `MXN`.

**Conventions:**
- `txn_amt` is always positive: signed = `CASE dr_cr_ind WHEN 'C' THEN txn_amt ELSE -txn_amt END`, in the account `ccy_cd`.
- `BFW` (balance brought forward at migration) and `CLS` (closure settlement) are bookkeeping entries, not customer-initiated inflows/outflows. Net fees = `FEE` minus `FRF`.
- To USD: multiply by `usd_rt` of the latest `fx_rt_hist.eff_dt` <= the date (rate valid until next `eff_dt`).
- `auth_amt` is in merchant currency `auth_ccy`, not the account currency.
- `cust_mstr.del_flg` = 'Y': logically deleted (merged/duplicate) customer record; 'N' = live record.
- Branches: `brnch_typ` `RGN` -> `DST` -> `BRN` via `parnt_brnch_id`; `cls_dt` = closed. Account `brnch_id` can differ from customer `home_brnch_id`.
- Installments may be paid late, in parts, or not at all: compare `SUM(pmt_amt)` per (`loan_id`, `inst_no`) to `due_amt`, and `pmt_dt` to `due_dt`. Schedule rows exist for future dates.

**Links to other sources:**
- `cust_xattr` `attr_cd` = 'MKT_UREF' -> accounts `users.user_ref` ('U' + 8 digits).
- `corp_prfl.biz_id` -> accounts `business_accounts.biz_id` (int; NULL if not a marketplace client).
