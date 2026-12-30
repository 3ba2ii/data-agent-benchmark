"""Read-only query execution as bench_reader (pg_read_all_data, read-only transactions)."""
from __future__ import annotations

import asyncio
import datetime as dt
import re
import time
from dataclasses import dataclass
from decimal import Decimal

import psycopg

from ..config import BenchSettings
from ..metrics import DbRequestKind, RunMetrics

_READ_ONLY_START = re.compile(r"^\s*(SELECT|WITH|\()", re.IGNORECASE)
_FORBIDDEN = re.compile(
    r"\b(INSERT|UPDATE|DELETE|MERGE|DROP|ALTER|CREATE|TRUNCATE|GRANT|REVOKE|COPY|CALL|DO|VACUUM|REINDEX|CLUSTER|"
    r"LOCK|SET|RESET|LISTEN|NOTIFY|INTO|PG_SLEEP|DBLINK)\b", re.IGNORECASE)
_COMMENTS = re.compile(r"--[^\r\n]*|/\*.*?\*/", re.DOTALL)


@dataclass
class QueryResult:
    columns: list[str]
    rows: list[tuple]
    truncated: bool
    error: str | None
    elapsed_ms: int

    @property
    def success(self) -> bool:
        return self.error is None


class QueryExecutor:
    def __init__(self, settings: BenchSettings) -> None:
        self.settings = settings

    async def execute(self, source_id: str, sql: str, max_rows: int, metrics: RunMetrics | None,
                      kind: DbRequestKind = DbRequestKind.QUERY) -> QueryResult:
        try:
            source = self.settings.get_source(source_id)
        except KeyError as ex:
            valid = ", ".join(s.id for s in self.settings.data_sources)
            return QueryResult([], [], False, f"{ex.args[0]} Valid sources: {valid}.", 0)

        stripped = _COMMENTS.sub(" ", sql)
        if kind is DbRequestKind.QUERY and (not _READ_ONLY_START.match(stripped) or _FORBIDDEN.search(stripped)):
            return QueryResult([], [], False, "Only read-only SELECT / WITH queries are allowed.", 0)

        start = time.perf_counter()
        timeout_ms = self.settings.agent.query_timeout_seconds * 1000
        conninfo = self.settings.conninfo(source, admin=False) + f" options='-c statement_timeout={timeout_ms}'"

        def run() -> tuple[list[str], list[tuple], bool]:
            # Sync driver in a worker thread: async psycopg cannot run on Windows' default Proactor loop.
            with psycopg.connect(conninfo) as conn:
                conn.read_only = True
                with conn.cursor() as cur:
                    cur.execute(sql)  # type: ignore[arg-type]
                    if cur.description is None:
                        return [], [], False
                    cols = [d.name for d in cur.description]
                    fetched = cur.fetchmany(max_rows + 1)
                conn.rollback()
                return cols, fetched[:max_rows], len(fetched) > max_rows

        try:
            cols, rows, truncated = await asyncio.to_thread(run)
            ms = int((time.perf_counter() - start) * 1000)
            if metrics:
                metrics.record_db_request(source.id, kind, ms, True)
            return QueryResult(cols, rows, truncated, None, ms)
        except psycopg.Error as ex:
            ms = int((time.perf_counter() - start) * 1000)
            if metrics:
                metrics.record_db_request(source.id, kind, ms, False)
            message = str(ex).strip().splitlines()[0] if str(ex).strip() else type(ex).__name__
            return QueryResult([], [], False, message, ms)


def format_cell(v: object) -> str:
    if v is None:
        return "NULL"
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, dt.datetime):
        return v.strftime("%Y-%m-%d") if v.time() == dt.time() else v.strftime("%Y-%m-%d %H:%M:%S")
    if isinstance(v, dt.date):
        return v.strftime("%Y-%m-%d")
    if isinstance(v, Decimal):
        return format(v, "f")
    if isinstance(v, float):
        return f"{v:.6f}".rstrip("0").rstrip(".")
    return str(v)


def render(result: QueryResult, max_chars: int) -> str:
    """Compact, model-facing rendering of a result (pipe-delimited, capped in size)."""
    if not result.success:
        return f"ERROR: {result.error}"
    out = [" | ".join(result.columns)]
    size = len(out[0]) + 1
    shown = 0
    for row in result.rows:
        line = " | ".join(format_cell(c) for c in row)
        if size + len(line) + 1 > max_chars:
            break
        out.append(line)
        size += len(line) + 1
        shown += 1
    tail = f"({shown} row(s) shown"
    if shown < len(result.rows) or result.truncated:
        tail += "; result truncated — refine the query or aggregate"
    out.append(tail + ")")
    return "\n".join(out)
