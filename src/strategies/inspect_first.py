"""Inspect-first strategy and its curated-hints variant."""
from __future__ import annotations

import time

from ..agent.contracts import StrategyContext, StrategyPlan
from ..agent.tools import Tool, metered
from ..config import BenchSettings
from ..database.catalog import load_source_async, render_source
from ..metrics import DbRequestKind
from .common import BASE_SYSTEM_PROMPT, create_query_tool, query_tool_description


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
