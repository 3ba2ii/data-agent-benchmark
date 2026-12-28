"""Small, realistic-looking "noise" tables (audit logs, staging, caches, backups).

Specs live next to each database's scripts in sql/<database>/distractors.json:
    [{"schema": "public", "name": "etl_load_log", "rows": 2000, "columns": ["load_id:id", "table_name:varchar(60)", ...]}]
Column kinds: id, int, small, userref (U00000042), datetime2, date, decimal, bit, varchar(n), nvarchar(n).
"""
from __future__ import annotations

import json
from dataclasses import dataclass
from pathlib import Path


@dataclass
class Table:
    schema: str
    name: str
    rows: int
    columns: list[str]


def load(path: Path) -> list[Table]:
    if not path.exists():
        return []
    return [Table(t["schema"], t["name"], t["rows"], t["columns"]) for t in json.loads(path.read_text(encoding="utf-8"))]


def _sql_type(kind: str) -> str:
    return {"id": "int", "int": "int", "small": "smallint", "userref": "varchar(12)", "datetime2": "timestamp(0)", "date": "date",
            "decimal": "numeric(10,2)", "bit": "boolean"}.get(kind, kind.replace("nvarchar", "varchar"))


def _r(i: int) -> str:
    return f"r.r{i + 1}" if i < 8 else f"q.r{i - 7}"


def _value(name: str, kind: str, i: int) -> str:
    r = _r(i)
    if kind == "id":
        return "g.n"
    if kind == "int":
        return f"__i({r} * 100000)"
    if kind == "small":
        return f"(1 + __i({r} * 24))::smallint"
    if kind == "userref":
        return f"'U' || lpad((1 + __i({r} * 999999))::text, 8, '0')"
    if kind == "datetime2":
        return f"timestamp '2024-01-01' + __i({r} * 900 * 1440) * interval '1 minute'"
    if kind == "date":
        return f"date '2024-01-01' + __i({r} * 900)"
    if kind == "decimal":
        return f"CAST({r} * 1000 AS numeric(10,2))"
    if kind == "bit":
        return f"{r} < 0.5"
    if kind.startswith(("varchar(", "nvarchar(")):
        length = kind[kind.index("(") + 1:-1]
        return f"left(concat('{name}-', __i({r} * 50)), {length})"
    raise ValueError(f"Unsupported distractor column kind '{kind}'.")


def sql(t: Table) -> list[str]:
    cols = [c.split(":", 1) for c in t.columns]
    ddl = ", ".join(f"{n} {_sql_type(k)}{' NOT NULL PRIMARY KEY' if k == 'id' else ' NULL'}" for n, k in cols)
    values = ", ".join(_value(n, k, i) for i, (n, k) in enumerate(cols))
    return [
        f"CREATE SCHEMA IF NOT EXISTS {t.schema}",
        f"CREATE TABLE {t.schema}.{t.name} ({ddl})",
        f"INSERT INTO {t.schema}.{t.name} ({', '.join(n for n, _ in cols)}) SELECT {values} "
        f"FROM generate_series(1, {t.rows}) AS g(n) CROSS JOIN LATERAL __rnd(g.n, '{t.name}') r "
        f"CROSS JOIN LATERAL __rnd(g.n, '{t.name}#2') q",
    ]
