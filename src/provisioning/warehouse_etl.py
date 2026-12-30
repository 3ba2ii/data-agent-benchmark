"""Simulated nightly ETL: COPY-streams operational data (through 2026-03-31) into the warehouse staging tables."""
from __future__ import annotations

import time
from typing import Callable

import psycopg

from ..config import BenchSettings

CUTOFF = "2026-04-01"

COPIES: list[tuple[str, str, str]] = [
    ("accounts", "stg.users",
     f"SELECT user_id, user_ref, home_city_id, biz_id, signed_up_at::date, status FROM public.users WHERE signed_up_at < '{CUTOFF}'"),
    ("accounts", "stg.biz", "SELECT biz_id, biz_name, segment, country_code FROM public.business_accounts"),
    ("accounts", "stg.cities",
     "SELECT c.city_id, c.city_name, c.city_code, r.region_name, c.product_mix FROM public.cities c "
     "JOIN public.regions r ON r.region_id = c.region_id"),
    ("trips", "stg.statuses", "SELECT st_cd, st_hex, st_nm FROM ops.st_lkp"),
    ("trips", "stg.trips",
     f"SELECT trp_utc::date, rdr_ref, st_cd, COUNT(*) FROM ops.trp_evt WHERE trp_utc < '{CUTOFF}' GROUP BY 1, 2, 3"),
    ("billing", "stg.sales", f"""
        WITH RECURSIVE roots AS (
            SELECT account_id, account_id AS root_id FROM crm.accounts WHERE parent_account_id IS NULL
            UNION ALL
            SELECT a.account_id, r.root_id FROM crm.accounts a JOIN roots r ON a.parent_account_id = r.account_id
        )
        SELECT o.order_id, l.line_no, o.order_date, substring(ra.org_ref FROM 5 FOR 6)::int,
               p.sku, p.product_type, p.city_code, l.qty,
               CAST(l.qty * l.unit_price * (1 - l.discount_pct / 100.0) * COALESCE(x.usd_per_unit, 1) AS numeric(14,2))
        FROM sales.orders o
        JOIN sales.order_lines l ON l.order_id = o.order_id
        JOIN cat.products p ON p.product_id = l.product_id
        JOIN roots r ON r.account_id = o.account_id
        JOIN crm.accounts ra ON ra.account_id = r.root_id
        LEFT JOIN LATERAL (SELECT d.usd_per_unit FROM fx.daily_rates d
                           WHERE d.currency = o.currency AND d.rate_date <= o.order_date
                           ORDER BY d.rate_date DESC LIMIT 1) x ON true
        WHERE o.order_date < '{CUTOFF}' AND o.status <> 'Cancelled'
    """),
]


def load_staging(settings: BenchSettings, warehouse: psycopg.Connection, log: Callable[[str], None]) -> None:
    for source_id, target, query in COPIES:
        start = time.perf_counter()
        with psycopg.connect(settings.conninfo(settings.get_source(source_id), admin=True)) as src, \
                src.cursor() as sc, warehouse.cursor() as wc:
            with sc.copy(f"COPY ({query}) TO STDOUT") as cin, wc.copy(f"COPY {target} FROM STDIN") as cout:
                for chunk in cin:
                    cout.write(chunk)
            rows = wc.execute(f"SELECT COUNT(*) FROM {target}").fetchone()[0]  # type: ignore[index]
        log(f"ETL {source_id} -> {target}: {rows:,} rows ({time.perf_counter() - start:.1f}s)")
