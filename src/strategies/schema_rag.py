"""Semantic schema-search strategy."""
from __future__ import annotations

from ..agent.contracts import StrategyContext, StrategyPlan
from ..agent.tools import Tool, metered
from ..config import BenchSettings
from ..database.catalog import load_all
from ..database.schema_index import SchemaIndex
from .common import BASE_SYSTEM_PROMPT, create_query_tool, query_tool_description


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
