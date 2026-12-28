"""PostgreSQL catalog reader, shared per-table rendering, and the embedding index for schema RAG."""
from __future__ import annotations

import asyncio
import hashlib
import json
import re
from dataclasses import dataclass

import numpy as np
import psycopg

from .config import BenchSettings, DataSourceSettings

_CATALOG_SQL = """
WITH fk AS (
    SELECT con.conrelid, a.attname AS col, nf.nspname || '.' || cf.relname || '.' || af.attname AS ref
    FROM pg_constraint con
    JOIN pg_class cf ON cf.oid = con.confrelid
    JOIN pg_namespace nf ON nf.oid = cf.relnamespace
    JOIN pg_attribute a ON a.attrelid = con.conrelid AND a.attnum = con.conkey[1]
    JOIN pg_attribute af ON af.attrelid = con.confrelid AND af.attnum = con.confkey[1]
    WHERE con.contype = 'f'
), pk AS (
    SELECT con.conrelid, a.attname AS col
    FROM pg_constraint con JOIN pg_attribute a ON a.attrelid = con.conrelid AND a.attnum = ANY (con.conkey)
    WHERE con.contype = 'p'
)
SELECT n.nspname, c.relname, c.relkind, a.attname, format_type(a.atttypid, a.atttypmod), NOT a.attnotnull,
       EXISTS (SELECT 1 FROM pk WHERE pk.conrelid = c.oid AND pk.col = a.attname),
       (SELECT fk.ref FROM fk WHERE fk.conrelid = c.oid AND fk.col = a.attname LIMIT 1),
       GREATEST(c.reltuples, 0)::bigint
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
JOIN pg_attribute a ON a.attrelid = c.oid AND a.attnum > 0 AND NOT a.attisdropped
WHERE c.relkind IN ('r', 'v') AND n.nspname NOT IN ('pg_catalog', 'information_schema') AND n.nspname NOT LIKE 'pg_toast%'
ORDER BY n.nspname, c.relname, a.attnum
"""

_TYPE_RENAMES = [
    (re.compile(r"character varying"), "varchar"),
    (re.compile(r"^character\("), "char("),
    (re.compile(r"timestamp\(\d\) without time zone|timestamp without time zone"), "timestamp"),
    (re.compile(r"^integer$"), "int"),
    (re.compile(r"^double precision$"), "float8"),
]


def _short_type(t: str) -> str:
    for pattern, repl in _TYPE_RENAMES:
        t = pattern.sub(repl, t)
    return t


@dataclass
class ColumnInfo:
    name: str
    type: str
    nullable: bool
    is_pk: bool
    references: str | None


@dataclass
class TableInfo:
    source: str
    schema: str
    name: str
    is_view: bool
    rows: int
    columns: list[ColumnInfo]

    @property
    def qualified_name(self) -> str:
        return f"{self.schema}.{self.name}"

    def render(self) -> str:
        """One-line, model-facing description shared by every schema-aware strategy."""
        head = f"{self.qualified_name} (view)" if self.is_view else f"{self.qualified_name} (~{self.rows:,} rows)"
        cols = ", ".join(
            f"{c.name} {c.type}{' PK' if c.is_pk else ''}{' NULL' if c.nullable else ''}{f' -> {c.references}' if c.references else ''}"
            for c in self.columns)
        return f"{head}: {cols}"


def load_source(settings: BenchSettings, source: DataSourceSettings) -> list[TableInfo]:
    with psycopg.connect(settings.conninfo(source, admin=False)) as conn, conn.cursor() as cur:
        cur.execute(_CATALOG_SQL)
        rows = cur.fetchall()
    tables: dict[tuple[str, str], TableInfo] = {}
    for schema, name, kind, col, typ, nullable, is_pk, ref, reltuples in rows:
        t = tables.get((schema, name))
        if t is None:
            t = tables[(schema, name)] = TableInfo(source.id, schema, name, kind == "v", int(reltuples), [])
        t.columns.append(ColumnInfo(col, _short_type(typ), nullable, is_pk, ref))
    return list(tables.values())


async def load_source_async(settings: BenchSettings, source: DataSourceSettings) -> list[TableInfo]:
    return await asyncio.to_thread(load_source, settings, source)


async def load_all(settings: BenchSettings) -> list[TableInfo]:
    parts = await asyncio.gather(*(load_source_async(settings, s) for s in settings.data_sources))
    return [t for p in parts for t in p]


def render_source(source: DataSourceSettings, tables: list[TableInfo]) -> str:
    lines = [f"## {source.id} (database {source.database}): {source.description}"]
    lines += [f"- {t.render()}" for t in tables]
    return "\n".join(lines) + "\n"


class SchemaIndex:
    """One embedded document per table; built once and cached under .cache/. Query embeddings are counted."""

    def __init__(self, texts: list[str], vectors: np.ndarray, client, deployment: str) -> None:
        self._texts = texts
        self._vectors = vectors / np.linalg.norm(vectors, axis=1, keepdims=True)
        self._client = client
        self._deployment = deployment

    @classmethod
    async def build(cls, settings: BenchSettings, tables: list[TableInfo], client) -> "SchemaIndex":
        texts = [f"[{t.source}] {t.render()}" for t in tables]
        deployment = settings.llm.embedding_deployment
        digest = hashlib.sha256((deployment + "\n" + "\n".join(texts)).encode()).hexdigest()[:16]
        cache = settings.path(".cache", f"schema-index-{digest}.json")
        if cache.exists():
            vectors = np.array(json.loads(cache.read_text(encoding="utf-8")), dtype=np.float32)
        else:
            vecs: list[list[float]] = []
            for i in range(0, len(texts), 64):
                resp = await client.embeddings.create(model=deployment, input=texts[i:i + 64])
                vecs += [d.embedding for d in resp.data]
            cache.parent.mkdir(parents=True, exist_ok=True)
            cache.write_text(json.dumps(vecs), encoding="utf-8")
            vectors = np.array(vecs, dtype=np.float32)
        return cls(texts, vectors, client, deployment)

    async def search(self, query: str, top_k: int) -> tuple[list[str], int]:
        resp = await self._client.embeddings.create(model=self._deployment, input=[query])
        q = np.array(resp.data[0].embedding, dtype=np.float32)
        scores = self._vectors @ (q / np.linalg.norm(q))
        best = np.argsort(-scores)[:top_k]
        tokens = resp.usage.prompt_tokens if resp.usage else 0
        return [self._texts[i] for i in best], tokens
