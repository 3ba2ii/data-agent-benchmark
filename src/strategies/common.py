"""Shared strategy prompt and metered query tool."""
from __future__ import annotations

from ..agent.contracts import StrategyContext
from ..agent.tools import Tool, metered
from ..config import BenchSettings
from ..database.executor import render
from ..metrics import DbRequestKind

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
