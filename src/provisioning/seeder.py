"""Seeder CLI: create + seed the PostgreSQL databases, compute gold answers, run ad-hoc read-only queries.

    python -m src.provisioning.seeder seed   [--force] [--only id1,id2]
    python -m src.provisioning.seeder status [--only ...]
    python -m src.provisioning.seeder gold   [--ids Q01,Q02]
    python -m src.provisioning.seeder query  <source> "<sql>"
"""
from __future__ import annotations

import argparse
import asyncio
import datetime as dt
import re
import sys
import threading
import time
from concurrent.futures import ThreadPoolExecutor

import psycopg
from psycopg import sql as pgsql

from . import distractors, warehouse_etl
from ..config import READER_LOGIN, BenchSettings, DataSourceSettings, ServerSettings, load_settings
from ..database.executor import QueryExecutor, format_cell, render
from ..benchmark.questions import GoldAnswer, load_gold, load_questions, save_gold

_GO = re.compile(r"^\s*--GO\s*$", re.MULTILINE)
_log_lock = threading.Lock()

HELPERS = """
CREATE FUNCTION __i(x float8) RETURNS int LANGUAGE sql IMMUTABLE PARALLEL SAFE AS $$ SELECT floor(x)::int $$;
CREATE FUNCTION __rnd(n int, salt text)
RETURNS TABLE (r1 float8, r2 float8, r3 float8, r4 float8, r5 float8, r6 float8, r7 float8, r8 float8)
LANGUAGE sql IMMUTABLE PARALLEL SAFE AS $$
    SELECT (('x' || encode(substring(h FROM 1 FOR 4), 'hex'))::bit(32)::int & 2147483647)::float8 / 2147483648.0,
           (('x' || encode(substring(h FROM 5 FOR 4), 'hex'))::bit(32)::int & 2147483647)::float8 / 2147483648.0,
           (('x' || encode(substring(h FROM 9 FOR 4), 'hex'))::bit(32)::int & 2147483647)::float8 / 2147483648.0,
           (('x' || encode(substring(h FROM 13 FOR 4), 'hex'))::bit(32)::int & 2147483647)::float8 / 2147483648.0,
           (('x' || encode(substring(h FROM 17 FOR 4), 'hex'))::bit(32)::int & 2147483647)::float8 / 2147483648.0,
           (('x' || encode(substring(h FROM 21 FOR 4), 'hex'))::bit(32)::int & 2147483647)::float8 / 2147483648.0,
           (('x' || encode(substring(h FROM 25 FOR 4), 'hex'))::bit(32)::int & 2147483647)::float8 / 2147483648.0,
           (('x' || encode(substring(h FROM 29 FOR 4), 'hex'))::bit(32)::int & 2147483647)::float8 / 2147483648.0
    FROM (SELECT sha256(convert_to(salt || ':' || n::text, 'UTF8')) AS h) x
$$;
"""


def log(scope: str, message: str) -> None:
    with _log_lock:
        print(f"{dt.datetime.now():%H:%M:%S} [{scope:<15}] {message}", flush=True)


def is_warehouse(s: DataSourceSettings) -> bool:
    return s.database == "warehouse"


def wait_for_servers(settings: BenchSettings) -> None:
    for server in settings.servers:
        for attempt in range(60):
            try:
                psycopg.connect(settings.conninfo(admin=True, server=server, database="postgres")).close()
                break
            except psycopg.OperationalError:
                if attempt == 59:
                    raise
                log(server.id, "waiting for PostgreSQL...")
                time.sleep(3)


_reader_lock = threading.Lock()


def ensure_reader(settings: BenchSettings, server: ServerSettings) -> None:
    pw = settings.reader_password.replace("'", "''")
    with _reader_lock, psycopg.connect(settings.conninfo(admin=True, server=server, database="postgres"), autocommit=True) as conn:
        conn.execute(f"""
            DO $$ BEGIN
                IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = '{READER_LOGIN}') THEN
                    CREATE ROLE {READER_LOGIN} LOGIN PASSWORD '{pw}';
                ELSE
                    ALTER ROLE {READER_LOGIN} WITH LOGIN PASSWORD '{pw}';
                END IF;
            END $$;
            GRANT pg_read_all_data TO {READER_LOGIN};
            ALTER ROLE {READER_LOGIN} SET default_transaction_read_only = on;
        """)


def seed(settings: BenchSettings, source: DataSourceSettings, force: bool) -> None:
    server = settings.get_server(source.server)
    db = source.database
    start = time.perf_counter()
    with psycopg.connect(settings.conninfo(admin=True, server=server, database="postgres"), autocommit=True) as master:
        exists = master.execute("SELECT 1 FROM pg_database WHERE datname = %s", (db,)).fetchone() is not None
        if exists and not force:
            marker = master.execute(
                "SELECT shobj_description(oid, 'pg_database') FROM pg_database WHERE datname = %s", (db,)).fetchone()
            if marker and marker[0] and marker[0].startswith("dbbench_seeded"):
                log(source.id, "already seeded (use --force to rebuild)")
                ensure_reader(settings, server)
                return
        if exists:
            log(source.id, "dropping existing database")
            master.execute(pgsql.SQL("DROP DATABASE {} WITH (FORCE)").format(pgsql.Identifier(db)))
        master.execute(pgsql.SQL("CREATE DATABASE {}").format(pgsql.Identifier(db)))

    with psycopg.connect(settings.conninfo(source, admin=True), autocommit=True) as conn:
        conn.execute("SET jit = off")
        log(source.id, "creating helpers")
        conn.execute(HELPERS)
        for script in ("schema.sql", "seed.sql", "transform.sql"):
            path = settings.path("sql", db, script)
            if not path.exists():
                continue
            if script == "transform.sql" and is_warehouse(source):
                warehouse_etl.load_staging(settings, conn, lambda m: log(source.id, m))
            batches = [b for b in _GO.split(path.read_text(encoding="utf-8")) if b.strip()]
            for i, batch in enumerate(batches, 1):
                t0 = time.perf_counter()
                conn.execute(batch)  # type: ignore[arg-type]
                log(source.id, f"{script} batch {i}/{len(batches)} ({time.perf_counter() - t0:.1f}s)")

        tables = distractors.load(settings.path("sql", db, "distractors.json"))
        for t in tables:
            for stmt in distractors.sql(t):
                conn.execute(stmt)  # type: ignore[arg-type]
        log(source.id, f"{len(tables)} distractor tables created")

        conn.execute("DROP FUNCTION __rnd(int, text); DROP FUNCTION __i(float8);")
        conn.execute("ANALYZE")
        conn.execute(pgsql.SQL("COMMENT ON DATABASE {} IS {}").format(
            pgsql.Identifier(db), pgsql.Literal(f"dbbench_seeded {dt.date.today()}")))
    ensure_reader(settings, server)
    log(source.id, f"done in {time.perf_counter() - start:.0f}s")


def status(settings: BenchSettings, sources: list[DataSourceSettings]) -> None:
    total = 0
    for s in sources:
        with psycopg.connect(settings.conninfo(s, admin=True)) as conn:
            rows = conn.execute("""
                SELECT n.nspname || '.' || c.relname, c.reltuples::bigint
                FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
                WHERE c.relkind = 'r' AND n.nspname NOT IN ('pg_catalog', 'information_schema')
                ORDER BY 2 DESC""").fetchall()
        db_total = sum(max(r[1], 0) for r in rows)
        total += db_total
        big = ", ".join(f"{name}={n:,}" for name, n in rows if n >= 100_000)
        print(f"{s.id:<16} {s.database:<16} tables={len(rows):>3} rows={db_total:>12,}  {big}")
    print(f"TOTAL rows (estimated): {total:,}")


async def gold(settings: BenchSettings, ids: list[str] | None) -> int:
    questions = load_questions(settings)
    executor = QueryExecutor(settings)
    try:
        existing = load_gold(settings)
    except FileNotFoundError:
        existing = {}
    failures = 0
    for q in questions:
        if ids and q.id not in ids:
            continue
        prev: str | None = None
        last = None
        for step in q.gold:
            sql = step.sql if prev is None else step.sql.replace("{{prev_raw}}", prev).replace("{{prev}}", prev.replace("'", "''"))
            last = await executor.execute(step.source, sql, 1000, None)
            if not last.success:
                break
            prev = format_cell(last.rows[0][0]) if last.rows else None
        if last is None or not last.success or not last.rows:
            failures += 1
            print(f"{q.id}: FAILED {last.error if last else 'no steps'}" if last and last.error else f"{q.id}: FAILED no rows")
            continue
        g = GoldAnswer(q.id, list(last.columns), [[None if c is None else format_cell(c) for c in r] for r in last.rows])
        existing[q.id] = g
        print(f"{q.id}: {' ; '.join(' | '.join(str(c) for c in r) for r in g.rows)}  [{last.elapsed_ms} ms]")
    save_gold(settings, [existing[q.id] for q in questions if q.id in existing])
    return 0 if failures == 0 else 1


def main() -> int:
    parser = argparse.ArgumentParser(prog="python -m src.provisioning.seeder")
    parser.add_argument("command", choices=["seed", "status", "gold", "query"])
    parser.add_argument("rest", nargs="*")
    parser.add_argument("--force", action="store_true")
    parser.add_argument("--only")
    parser.add_argument("--ids")
    args = parser.parse_args()

    settings = load_settings()
    only = args.only.split(",") if args.only else None
    sources = [s for s in settings.data_sources if only is None or s.id in only or s.database in only]

    if args.command == "seed":
        wait_for_servers(settings)
        start = time.perf_counter()
        operational = [s for s in sources if not is_warehouse(s)]
        with ThreadPoolExecutor(max_workers=max(1, len(operational))) as pool:
            for f in [pool.submit(seed, settings, s, args.force) for s in operational]:
                f.result()
        for s in [s for s in sources if is_warehouse(s)]:
            seed(settings, s, args.force)  # loaded from the operational databases, so it goes last
        log("all", f"seeding finished in {time.perf_counter() - start:.0f}s")
        status(settings, sources)
        return 0
    if args.command == "status":
        status(settings, sources)
        return 0
    if args.command == "gold":
        return asyncio.run(gold(settings, args.ids.split(",") if args.ids else None))
    if args.command == "query":
        source, sql = args.rest[0], args.rest[1]
        result = asyncio.run(QueryExecutor(settings).execute(source, sql, 200, None))
        print(render(result, 100_000))
        print(f"[{result.elapsed_ms} ms]")
        return 0 if result.success else 1
    return 1


if __name__ == "__main__":
    sys.exit(main())
