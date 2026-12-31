"""Focused regression checks for the enriched schema-RAG variation."""
from __future__ import annotations

import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import AsyncMock, patch

from src.agent.contracts import StrategyContext
from src.config import AgentSettings, BenchSettings, DataSourceSettings, LlmSettings, PricingSettings
from src.database.catalog import ColumnInfo, TableInfo
from src.database.catalog_documents import enriched_documents, markdown_chunks
from src.database.executor import QueryResult
from src.database.schema_index import SchemaIndex
from src.metrics import RunMetrics
from src.strategies import create_strategy


def settings(root: Path) -> BenchSettings:
    return BenchSettings(
        LlmSettings(), PricingSettings(), AgentSettings(), [],
        [DataSourceSettings("test", "local", "test", "Parcel deliveries")], root,
    )


def table() -> TableInfo:
    return TableInfo("test", "public", "shipments", False, 42,
                     [ColumnInfo("shipment_id", "int", False, True, None)])


def write_hints(root: Path, text: str) -> None:
    directory = root / "data" / "hints"
    directory.mkdir(parents=True, exist_ok=True)
    (directory / "test.md").write_text(text, encoding="utf-8")


class DocumentTests(unittest.TestCase):
    def test_docs_include_catalog_context_but_never_question_data(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            write_hints(root, "**Use these tables:**\n- `shipments` records parcels.\n\n"
                        "**Avoid / caveats:**\n- `shipments_cache` is stale.\n")
            (root / "data" / "glossary.md").write_text(
                "# Glossary\n## SLA\nSource `test`: service-level agreement for parcel delivery.",
                encoding="utf-8",
            )
            (root / "data" / "questions.json").write_text("QUESTION_ANSWER_SENTINEL", encoding="utf-8")
            docs = enriched_documents(settings(root), [table()])
            self.assertIn("[test] public.shipments", docs[0])
            self.assertIn("Source description: Parcel deliveries", docs[0])
            self.assertIn("Use these tables: - `shipments` records parcels.", docs[0])
            self.assertTrue(any("[test] Catalog hints - Avoid / caveats" in doc for doc in docs))
            self.assertTrue(any("[glossary] SLA" in doc and "service-level agreement" in doc for doc in docs))
            self.assertNotIn("QUESTION_ANSWER_SENTINEL", "\n".join(docs))

    def test_missing_optional_documents_still_index_tables_and_sources(self):
        with tempfile.TemporaryDirectory() as temp:
            docs = enriched_documents(settings(Path(temp)), [table()])
            self.assertEqual(len(docs), 2)
            self.assertIn("public.shipments", docs[0])
            self.assertEqual(docs[1], "[test] Source description: Parcel deliveries")

    def test_long_hint_sections_preserve_context_and_content(self):
        text = "**Codes and values:**\n" + "\n".join(f"- code_{i}: delivery meaning {i}" for i in range(100))
        chunks = markdown_chunks(text, max_chars=150)
        self.assertGreater(len(chunks), 1)
        self.assertTrue(all(section == "Codes and values" and len(body) <= 150 for section, body in chunks))
        self.assertEqual("\n".join(body for _, body in chunks), text.split("\n", 1)[1])


class EnrichedStrategyTests(unittest.IsolatedAsyncioTestCase):
    async def test_enriched_cache_changes_with_hints_without_changing_plain_cache(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            s = settings(root)
            write_hints(root, "**Codes:**\n- `shipments` uses Delivered.\n")

            async def embed(**kwargs):
                return SimpleNamespace(
                    data=[SimpleNamespace(embedding=[1.0, 0.0]) for _ in kwargs["input"]],
                    usage=SimpleNamespace(prompt_tokens=3),
                )

            client = SimpleNamespace(embeddings=SimpleNamespace(create=AsyncMock(side_effect=embed)))
            await SchemaIndex.build(s, [table()], client)
            first_plain_calls = client.embeddings.create.await_count
            docs = enriched_documents(s, [table()])
            await SchemaIndex.build(s, [table()], client, documents=docs)
            self.assertGreater(client.embeddings.create.await_count, first_plain_calls)
            first_enriched_calls = client.embeddings.create.await_count
            await SchemaIndex.build(s, [table()], client, documents=docs)
            self.assertEqual(client.embeddings.create.await_count, first_enriched_calls)
            write_hints(root, "**Codes:**\n- `shipments` uses Delivered or Exception.\n")
            await SchemaIndex.build(s, [table()], client, documents=enriched_documents(s, [table()]))
            self.assertGreater(client.embeddings.create.await_count, first_enriched_calls)
            last_calls = client.embeddings.create.await_count
            plain = await SchemaIndex.build(s, [table()], client)
            self.assertEqual(client.embeddings.create.await_count, last_calls)
            self.assertEqual(plain._texts, [f"[test] {table().render()}"])
            self.assertEqual(len(list((root / ".cache").glob("schema-index-*.json"))), 3)

    async def test_factory_initialization_and_search_return_enriched_context_with_metering(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            s = settings(root)
            write_hints(root, "**Conventions:**\n- `shipments` uses calendar-date delivery promises.\n")
            strategy = create_strategy("schema-rag-enriched")
            index = SimpleNamespace(search=AsyncMock(return_value=(
                ["[test] Catalog hints - Conventions\nCalendar-date delivery promises."], 7)))
            with patch("src.strategies.schema_rag_enriched.load_all", new=AsyncMock(return_value=[table()])), \
                 patch("src.strategies.schema_rag_enriched.SchemaIndex.build", new=AsyncMock(return_value=index)) as build:
                await strategy.initialize(s, None)
            self.assertTrue(any("calendar-date delivery" in doc for doc in build.call_args.kwargs["documents"]))
            metrics = RunMetrics()
            executor = SimpleNamespace(execute=AsyncMock(return_value=QueryResult(["total"], [(42,)], False, None, 1)))
            plan = await strategy.plan(StrategyContext(s, executor, metrics, "Find delivery promises", None))
            tools = {t.name: t for t in plan.tools}
            self.assertEqual(set(tools), {"search_schema", "query_sql_data"})
            result = await tools["search_schema"].func(query="delivery promises", topK=99)
            self.assertIn("Calendar-date", result)
            index.search.assert_awaited_once_with("delivery promises", 15)
            self.assertEqual(metrics.snapshot().auxTokens, 7)
            self.assertEqual(metrics.snapshot().toolCalls, 1)
            self.assertIn("business glossary", tools["search_schema"].description)
            self.assertIn("apply exclusions only when the question asks", plan.system_prompt)
            self.assertIn("42", await tools["query_sql_data"].func(source="test", query="SELECT 42"))
            plain = create_strategy("schema-rag")
            plain.index = index
            plain_plan = await plain.plan(StrategyContext(s, executor, RunMetrics(), "Find tables", None))
            self.assertNotIn("business glossary", plain_plan.tools[0].description)


if __name__ == "__main__":
    unittest.main()
