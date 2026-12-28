"""The four schema-access strategies. Only the system prompt and tool set differ; loop, model and metrics are shared."""
from __future__ import annotations

import time

from .agent import StrategyContext, StrategyPlan, Tool, metered
from .config import BenchSettings
from .db import render
from .metrics import DbRequestKind
from .schema import SchemaIndex, load_all, load_source_async, render_source

QUERY_TOOL_NAME = "query_sql_data"

BASE_SYSTEM_PROMPT = """You are a data analyst agent. Answer the user's question using the PostgreSQL databases
available through your tools (write PostgreSQL SQL). Each data source is a separate database on a separate
server, so you cannot join across data sources in one query; query them separately and combine
the results yourself.
Be efficient: use as few tool calls as you can while still being correct, and aggregate in SQL
rather than pulling raw rows.
When you have the answer, reply with a short final answer that states the exact values
(numbers, names, identifiers). Do not include SQL in the final answer."""


def source_list(settings: BenchSettings) -> str:
    return "".join(f"- {s.id}: {s.description}\n" for s in settings.data_sources)


def query_tool_description(settings: BenchSettings) -> str:
    return (f"Run a read-only PostgreSQL query against one PostgreSQL data source and return up to "
            f"{settings.agent.max_rows_returned} rows. Available data sources:\n" + source_list(settings))


def create_query_tool(ctx: StrategyContext, description: str, guard=None) -> Tool:
    s = ctx.settings

    async def query_sql_data(source: str, query: str) -> str:
        if guard and (rejection := guard(source)):
            return rejection
        result = await ctx.executor.execute(source, query, s.agent.max_rows_returned, ctx.metrics, DbRequestKind.QUERY)
        return render(result, s.agent.max_result_chars)

    params = {
        "type": "object",
        "properties": {
            "source": {"type": "string", "description": "Data source ID to query."},
            "query": {"type": "string", "description": "Read-only PostgreSQL query (SELECT or WITH)."},
        },
        "required": ["source", "query"],
    }
    return metered(Tool(QUERY_TOOL_NAME, description, params, query_sql_data), ctx.metrics)


class BaselineStrategy:
    """(a) A single plain query tool; the agent discovers tables and columns on its own."""
    name = "baseline"

    async def initialize(self, settings: BenchSettings, client) -> None:
        pass

    async def plan(self, ctx: StrategyContext) -> StrategyPlan:
        return StrategyPlan(BASE_SYSTEM_PROMPT, [create_query_tool(ctx, query_tool_description(ctx.settings))])


class InspectFirstStrategy:
    """(b) describe_data_source returns a source's full live catalog (one metadata DB request);
    the query tool rejects sources that were not described yet.
    (e) With ``with_hints`` ("inspect-hints") the description also carries the source's curated data-catalog hints
    from ``data/hints/<source>.md`` and the system prompt adds guidance on coded values and passing keys between sources."""
    PROMPT = ("\nBefore writing any query against a data source, call describe_data_source for it to get its tables, "
              "columns, keys and row counts. Queries against a source you have not described in this conversation are rejected. "
              "Describe only the sources that are relevant to the question.")

    def __init__(self, with_hints: bool = False) -> None:
        self.with_hints = with_hints
        self.name = "inspect-hints" if with_hints else "inspect-first"
        self.hints: dict[str, str] = {}

    @staticmethod
    def hints_prompt(s: BenchSettings) -> str:
        return ("\ndescribe_data_source also returns the data owner's hints for that source: which tables to use, which to avoid, "
                "exact code values, conventions and links to other sources. Follow them.\n"
                "General hints:\n"
                "- Hints describe what flags and statuses mean; apply exclusions (test, deleted, cancelled, ...) only when the question asks for them.\n"
                "- Filter coded/status columns only with exact values from the hints or from a SELECT DISTINCT check. "
                "If a filter unexpectedly returns 0 rows, re-check the values instead of answering 0.\n"
                f"- Query results are capped at {s.agent.max_rows_returned} rows and {s.agent.max_result_chars} characters; "
                "a truncated result is incomplete. "
                "To pass a set of keys to another source, aggregate it in SQL into one string of quoted keys (STRING_AGG) and paste it into "
                "an IN (...) list. If that string is too long, split the keys into chunks (e.g. by key range), run one query per chunk "
                "and combine the results. Never continue with a truncated key list.")

    async def initialize(self, settings: BenchSettings, client) -> None:
        if not self.with_hints:
            return
        for s in settings.data_sources:
            path = settings.root / "data" / "hints" / f"{s.id}.md"
            if path.exists():
                self.hints[s.id.lower()] = path.read_text(encoding="utf-8").strip()

    async def plan(self, ctx: StrategyContext) -> StrategyPlan:
        described: set[str] = set()

        async def describe_data_source(source: str) -> str:
            try:
                src = ctx.settings.get_source(source)
            except KeyError as ex:
                return f"ERROR: {ex.args[0]}"
            start = time.perf_counter()
            try:
                tables = await load_source_async(ctx.settings, src)
            except Exception as ex:
                ctx.metrics.record_db_request(src.id, DbRequestKind.METADATA, int((time.perf_counter() - start) * 1000), False)
                return f"ERROR: {ex}"
            ctx.metrics.record_db_request(src.id, DbRequestKind.METADATA, int((time.perf_counter() - start) * 1000), True)
            described.add(src.id.lower())
            rendered = render_source(src, tables)
            hints = self.hints.get(src.id.lower())
            return f"{rendered}\n\n{hints}" if hints else rendered

        describe = Tool(
            "describe_data_source",
            "Return the complete schema of one data source: every table and view with its columns, types, "
            "primary/foreign keys and approximate row counts.",
            {"type": "object", "properties": {"source": {"type": "string", "description": "Data source ID to describe."}},
             "required": ["source"]},
            describe_data_source)

        def guard(source: str) -> str | None:
            return None if source.lower() in described else f"REJECTED: call describe_data_source for '{source}' before querying it."

        tools = [metered(describe, ctx.metrics), create_query_tool(ctx, query_tool_description(ctx.settings), guard)]
        prompt = BASE_SYSTEM_PROMPT + self.PROMPT + (self.hints_prompt(ctx.settings) if self.with_hints else "")
        return StrategyPlan(prompt, tools)


class SchemaRagStrategy:
    """(c) search_schema does semantic search over one document per table (all sources); query embeddings are aux tokens."""
    name = "schema-rag"
    PROMPT = ("\nUse search_schema to find the relevant tables and columns (it searches every data source) before querying. "
              "Search with descriptive phrases of the data you need; you may search several times with different phrasings.")

    def __init__(self) -> None:
        self.index: SchemaIndex | None = None

    async def initialize(self, settings: BenchSettings, client) -> None:
        self.index = await SchemaIndex.build(settings, await load_all(settings), client)

    async def plan(self, ctx: StrategyContext) -> StrategyPlan:
        index = self.index
        assert index is not None, "Strategy not initialized."

        async def search_schema(query: str, topK: int = 8) -> str:
            results, tokens = await index.search(query, max(1, min(15, int(topK))))
            ctx.metrics.record_aux_tokens(tokens)
            return "\n".join(results)

        search = Tool(
            "search_schema",
            "Semantic search over the schemas of all data sources. Returns the best-matching tables as "
            "'[source] schema.table (~rows): column type PK/NULL/-> foreign key, ...'.",
            {"type": "object", "properties": {
                "query": {"type": "string", "description": "What data you are looking for, e.g. 'crash events per device with bugcheck code'."},
                "topK": {"type": "integer", "description": "Number of tables to return (1-15, default 8).", "default": 8}},
             "required": ["query"]},
            search_schema)
        tools = [metered(search, ctx.metrics), create_query_tool(ctx, query_tool_description(ctx.settings))]
        return StrategyPlan(BASE_SYSTEM_PROMPT + self.PROMPT, tools)


class FullSchemaStrategy:
    """(d) The whole schema of every data source is embedded in the query tool description."""
    name = "full-schema"
    PROMPT = "\nThe complete schema of every data source is in the query_sql_data tool description; use it instead of exploring the catalog."

    def __init__(self) -> None:
        self.description: str | None = None

    async def initialize(self, settings: BenchSettings, client) -> None:
        tables = await load_all(settings)
        parts = [f"Run a read-only PostgreSQL query against one PostgreSQL data source and return up to "
                 f"{settings.agent.max_rows_returned} rows.\n", "Complete schema of all data sources:\n\n"]
        for s in settings.data_sources:
            parts.append(render_source(s, [t for t in tables if t.source == s.id]) + "\n")
        self.description = "".join(parts)

    async def plan(self, ctx: StrategyContext) -> StrategyPlan:
        assert self.description is not None, "Strategy not initialized."
        return StrategyPlan(BASE_SYSTEM_PROMPT + self.PROMPT, [create_query_tool(ctx, self.description)])


def create_strategy(name: str):
    match name.lower():
        case "baseline" | "a":
            return BaselineStrategy()
        case "inspect-first" | "b":
            return InspectFirstStrategy()
        case "schema-rag" | "c":
            return SchemaRagStrategy()
        case "full-schema" | "d":
            return FullSchemaStrategy()
        case "inspect-hints" | "e":
            return InspectFirstStrategy(with_hints=True)
    raise ValueError(f"Unknown strategy '{name}'. Available: baseline, inspect-first, schema-rag, full-schema, inspect-hints")
