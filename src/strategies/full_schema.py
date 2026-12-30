"""Full-catalog schema-access strategy."""
from __future__ import annotations

from ..agent.contracts import StrategyContext, StrategyPlan
from ..config import BenchSettings
from ..database.catalog import load_all, render_source
from .common import BASE_SYSTEM_PROMPT, create_query_tool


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
