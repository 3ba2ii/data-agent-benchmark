"""Offline regression checks for the reorganized package."""
from __future__ import annotations

import argparse
import asyncio
import importlib
import json
import os
import pkgutil
import subprocess
import sys
import tempfile
import unittest
from contextlib import asynccontextmanager
from dataclasses import replace
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import AsyncMock, patch

import src
from src.agent.contracts import StrategyContext
from src.agent.runner import AgentRunner
from src.benchmark import runner
from src.benchmark.questions import BenchQuestion, GoldAnswer, GoldStep, load_gold, load_questions
from src.benchmark.scoring import score
from src.config import AgentSettings, BenchSettings, DataSourceSettings, LlmSettings, PricingSettings, load_settings
from src.database.catalog import ColumnInfo, TableInfo
from src.database.executor import QueryResult
from src.database.schema_index import SchemaIndex
from src.metrics import RunMetrics
from src.reporting import report
from src.strategies import create_strategy

ROOT = Path(__file__).resolve().parents[1]


def settings(root: Path = ROOT) -> BenchSettings:
    return BenchSettings(
        LlmSettings(), PricingSettings(), AgentSettings(), [],
        [DataSourceSettings("test", "local", "test", "Test source")], root,
    )


def completion(content: str | None, calls: list | None = None):
    return SimpleNamespace(
        choices=[SimpleNamespace(message=SimpleNamespace(content=content, tool_calls=calls or []))],
        usage=SimpleNamespace(prompt_tokens=10, completion_tokens=2,
                              prompt_tokens_details=None, completion_tokens_details=None),
    )


class PackageTests(unittest.TestCase):
    def test_import_every_module(self):
        for module in pkgutil.walk_packages(src.__path__, src.__name__ + "."):
            with self.subTest(module=module.name):
                importlib.import_module(module.name)

    def test_cli_help(self):
        for module in ("src.benchmark.runner", "src.provisioning.seeder", "src.reporting.charts",
                       "src.benchmark.judge", "src.mcp_server"):
            with self.subTest(module=module):
                result = subprocess.run(
                    [sys.executable, "-m", module, "--help"], cwd=ROOT,
                    capture_output=True, text=True, timeout=60,
                )
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertIn("usage:", result.stdout)
                self.assertNotIn("RuntimeWarning", result.stderr)

    def test_settings_and_dataset_paths_from_nested_directory(self):
        original = Path.cwd()
        try:
            os.chdir(ROOT / "src" / "benchmark")
            with patch.dict(os.environ):
                os.environ.pop("DBBENCH_ROOT", None)
                loaded = load_settings()
                self.assertEqual(loaded.root, ROOT)
                questions, gold = load_questions(loaded), load_gold(loaded)
        finally:
            os.chdir(original)
        self.assertTrue(questions)
        self.assertEqual({q.id for q in questions}, set(gold))

    def test_extracted_scorer(self):
        gold = GoldAnswer("Q", ["name", "total"], [["O'Brien", "1234.50"]])
        self.assertTrue(score("o\u2019brien: 1,234.50", gold).correct)
        self.assertFalse(score("O'Brien: 1200", gold).correct)
        self.assertTrue(score("O'Brien: 1234.60", gold, 0.001).correct)

    def test_report_and_chart_commands(self):
        with tempfile.TemporaryDirectory() as temp:
            run_dir = Path(temp)
            record = report.RunRecord(
                runId="offline", strategy="baseline", questionId="Q01", rep=1,
                category="single-table", difficulty="easy", correct=True, answer="42",
                turns=1, inputTokens=10, outputTokens=2, totalTokens=12, endToEndLatencyMs=100,
            )
            report.append(run_dir, record)
            for args in (
                ["src.benchmark.runner", "report", str(run_dir)],
                ["src.reporting.charts", "--run", f"Offline={run_dir}", "--out", str(run_dir / "charts")],
            ):
                result = subprocess.run(
                    [sys.executable, "-m", *args], cwd=ROOT, capture_output=True, text=True, timeout=120,
                )
                self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(report.load_records(run_dir), [record])
            self.assertIn("baseline", (run_dir / "report.md").read_text(encoding="utf-8"))
            self.assertTrue((run_dir / "runs.csv").is_file())
            self.assertTrue((run_dir / "charts" / "overview.png").is_file())
            self.assertTrue((run_dir / "charts" / "accuracy_per_question.png").is_file())


class StrategyTests(unittest.IsolatedAsyncioTestCase):
    async def test_inspect_hints_guard_catalog_and_query_metering(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            hints = root / "data" / "hints"
            hints.mkdir(parents=True)
            (hints / "test.md").write_text("Status A means active.", encoding="utf-8")
            s = settings(root)
            executor = SimpleNamespace(execute=AsyncMock(return_value=QueryResult(["total"], [(42,)], False, None, 1)))
            metrics = RunMetrics()
            ctx = StrategyContext(s, executor, metrics, "Count rows", None)
            strategy = create_strategy("inspect-hints")
            await strategy.initialize(s, None)
            plan = await strategy.plan(ctx)
            describe, query = plan.tools
            self.assertIn("REJECTED", await query.func(source="test", query="SELECT 42"))
            executor.execute.assert_not_awaited()
            table = TableInfo("test", "public", "items", False, 42,
                              [ColumnInfo("id", "int", False, True, None)])
            with patch("src.strategies.inspect_first.load_source_async", new=AsyncMock(return_value=[table])):
                catalog = await describe.func(source="test")
            self.assertIn("public.items", catalog)
            self.assertIn("Status A means active.", catalog)
            self.assertIn("42", await query.func(source="test", query="SELECT 42"))
            self.assertEqual(metrics.snapshot().toolCalls, 3)
            self.assertEqual(metrics.snapshot().dbMetadataRequests, 1)

    async def test_schema_index_build_cache_and_search(self):
        with tempfile.TemporaryDirectory() as temp:
            s = settings(Path(temp))
            table = TableInfo("test", "public", "items", False, 42, [])
            embeddings = SimpleNamespace(create=AsyncMock(
                return_value=SimpleNamespace(data=[SimpleNamespace(embedding=[1.0, 0.0])],
                                             usage=SimpleNamespace(prompt_tokens=3))))
            client = SimpleNamespace(embeddings=embeddings)
            await SchemaIndex.build(s, [table], client)
            self.assertEqual(embeddings.create.await_count, 1)
            index = await SchemaIndex.build(s, [table], client)
            self.assertEqual(embeddings.create.await_count, 1)
            results, tokens = await index.search("items", 1)
            self.assertIn("public.items", results[0])
            self.assertEqual(tokens, 3)

    async def test_agent_loop_invokes_extracted_tools_and_records_metrics(self):
        call = SimpleNamespace(id="call-1", function=SimpleNamespace(
            name="query_sql_data", arguments=json.dumps({"source": "test", "query": "SELECT 42"})))
        client = SimpleNamespace(chat=SimpleNamespace(completions=SimpleNamespace(
            create=AsyncMock(side_effect=[completion(None, [call]), completion("42")]))))
        agent = AgentRunner(settings(), client)
        agent.executor = SimpleNamespace(execute=AsyncMock(
            return_value=QueryResult(["total"], [(42,)], False, None, 1)))
        result = await agent.run(create_strategy("baseline"), "Count rows")
        self.assertIsNone(result["error"])
        self.assertEqual(result["answer"], "42")
        self.assertEqual(result["metrics"]["llmCalls"], 2)
        self.assertEqual(result["metrics"]["toolCalls"], 1)
        self.assertEqual(result["metrics"]["totalTokens"], 24)
        messages = client.chat.completions.create.call_args.kwargs["messages"]
        self.assertTrue(any(m["role"] == "tool" and "42" in m["content"] for m in messages))

    async def test_benchmark_launches_mcp_subprocess_for_all_strategies(self):
        bootstrap = """
import asyncio
import os
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import AsyncMock, patch
from src import mcp_server
from src.config import AgentSettings, BenchSettings, LlmSettings, PricingSettings

response = SimpleNamespace(
    choices=[SimpleNamespace(message=SimpleNamespace(content="42", tool_calls=[]))],
    usage=SimpleNamespace(prompt_tokens=10, completion_tokens=2,
                          prompt_tokens_details=None, completion_tokens_details=None))
client = SimpleNamespace(chat=SimpleNamespace(completions=SimpleNamespace(
    create=AsyncMock(return_value=response))))
settings = BenchSettings(LlmSettings(), PricingSettings(), AgentSettings(), [], [],
                         Path(os.environ["DBBENCH_ROOT"]))
with patch.object(mcp_server, "load_settings", return_value=settings), \\
     patch.object(mcp_server, "create_client", return_value=client), \\
     patch("src.strategies.full_schema.load_all", new=AsyncMock(return_value=[])), \\
     patch("src.strategies.schema_rag.load_all", new=AsyncMock(return_value=[])), \\
     patch("src.strategies.schema_rag_enriched.load_all", new=AsyncMock(return_value=[])), \\
     patch("src.strategies.schema_rag.SchemaIndex.build", new=AsyncMock(return_value=object())):
    asyncio.run(mcp_server.main())
"""
        actual_stdio_client = runner.stdio_client
        launched = []

        @asynccontextmanager
        async def offline_stdio_client(params, **kwargs):
            self.assertEqual(params.args[:2], ["-m", "src.mcp_server"])
            launched.append(params.args[-1])
            params.args = ["-c", bootstrap, *params.args[2:]]
            with kwargs["errlog"]:
                async with actual_stdio_client(params, **kwargs) as streams:
                    yield streams

        names = ["baseline", "inspect-first", "schema-rag", "full-schema", "inspect-hints", "schema-rag-enriched"]
        question = BenchQuestion("Q01", "single-table", "easy", "What is the total?", [GoldStep("test", "SELECT 42")])
        with tempfile.TemporaryDirectory() as temp:
            s = replace(settings(), root=Path(temp))
            args = argparse.Namespace(strategies=",".join(names), ids=None, categories=None,
                                      resume=None, redo=None, reps=1, parallel=1, timeout_min=1)
            with patch.object(runner, "load_questions", return_value=[question]), \
                 patch.object(runner, "load_gold", return_value={"Q01": GoldAnswer("Q01", ["total"], [["42"]])}), \
                 patch.object(runner, "stdio_client", offline_stdio_client):
                self.assertEqual(await asyncio.wait_for(runner.run_benchmark(s, args), timeout=120), 0)
            run_dir = next((s.root / "results").iterdir())
            records = report.load_records(run_dir)
            self.assertEqual(launched, names)
            self.assertEqual(len(records), len(names))
            self.assertTrue(all(r.correct and r.error is None and r.turns == 1 for r in records))
            self.assertEqual(len((run_dir / "traces.jsonl").read_text(encoding="utf-8").splitlines()), len(names))
            self.assertTrue((run_dir / "report.md").is_file())


if __name__ == "__main__":
    unittest.main()
