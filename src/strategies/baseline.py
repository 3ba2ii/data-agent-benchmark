"""Baseline schema-access strategy."""
from __future__ import annotations

from ..agent.contracts import StrategyContext, StrategyPlan
from ..config import BenchSettings
from .common import BASE_SYSTEM_PROMPT, create_query_tool, query_tool_description


class BaselineStrategy:
    """(a) A single plain query tool; the agent discovers tables and columns on its own."""
    name = "baseline"

    async def initialize(self, settings: BenchSettings, client) -> None:
        pass

    async def plan(self, ctx: StrategyContext) -> StrategyPlan:
        return StrategyPlan(BASE_SYSTEM_PROMPT, [create_query_tool(ctx, query_tool_description(ctx.settings))])
