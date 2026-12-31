"""Schema RAG enriched with source descriptions, catalog hints and glossary."""
from __future__ import annotations

from ..agent.contracts import StrategyContext, StrategyPlan
from ..config import BenchSettings
from ..database.catalog import load_all
from ..database.catalog_documents import enriched_documents
from ..database.schema_index import SchemaIndex
from .schema_rag import SchemaRagStrategy


class EnrichedSchemaRagStrategy(SchemaRagStrategy):
    name = "schema-rag-enriched"
    PROMPT = (
        "\nUse search_schema to find table schemas, source descriptions, data-owner hints and business glossary entries "
        "before querying. Search with business terms, coded values or table names; search again if the results lack "
        "the table details you need. Every catalog result is labeled with its source; glossary entries name relevant sources. "
        "Use the retrieved conventions and authoritative-table guidance, but apply exclusions only when the question asks for them. "
        "If a filter unexpectedly returns no rows, verify the coded values. "
        "A truncated result is incomplete: aggregate or chunk key sets before passing them between sources. "
        "Catalog documentation is guidance, not the answer; query the actual data."
    )

    async def initialize(self, settings: BenchSettings, client) -> None:
        tables = await load_all(settings)
        self.index = await SchemaIndex.build(settings, tables, client, documents=enriched_documents(settings, tables))

    async def plan(self, ctx: StrategyContext) -> StrategyPlan:
        plan = await super().plan(ctx)
        search = plan.tools[0]
        search.description = (
            "Semantic search across table schemas, source descriptions, catalog hints and business glossary entries. "
            "Results identify sources and include authoritative tables, coded values, conventions and cross-source keys. "
            "Search again for table details if needed."
        )
        search.parameters["properties"]["query"]["description"] = (
            "Business concept, table, code or data convention to locate, e.g. 'KYC applicant approval' or 'trip status codes'."
        )
        return plan
