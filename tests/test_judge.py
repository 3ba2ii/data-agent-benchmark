"""Checks for scorer-validation metrics and judge responses."""
from __future__ import annotations

import argparse
import asyncio
import tempfile
import unittest
from collections import Counter
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import AsyncMock, patch

from src.benchmark import judge
from src.benchmark.questions import GoldAnswer
from src.config import AgentSettings, BenchSettings, LlmSettings, PricingSettings
from src.reporting.report import RunRecord


class JudgeTests(unittest.TestCase):
    def test_classification_metrics(self):
        metrics = judge._classification(Counter({(True, True): 8, (True, False): 2,
                                                 (False, True): 1, (False, False): 9}))
        self.assertEqual(metrics["Accuracy"], 0.85)
        self.assertEqual(metrics["Precision"], 0.8)
        self.assertAlmostEqual(metrics["Recall / sensitivity"], 8 / 9)
        self.assertAlmostEqual(metrics["Specificity"], 9 / 11)
        self.assertAlmostEqual(metrics["F1"], 16 / 19)
        self.assertAlmostEqual(metrics["False-positive rate"], 2 / 11)
        self.assertAlmostEqual(metrics["False-negative rate"], 1 / 9)

    def test_all_failed_judgments_are_not_reported_as_agreement(self):
        settings = BenchSettings(LlmSettings(), PricingSettings(2.5, 0.25, 15), AgentSettings(), [], [])
        rows = [{"stack": "test", "strategy": "baseline", "scorer": True, "judge": "error",
                 "judgeTokensIn": 100, "judgeCachedTokensIn": 80, "judgeTokensOut": 10}]
        text = judge._report(rows, {("test", "baseline", True): 1}, {}, {}, settings)
        self.assertIn("0/0 = not defined", text)
        self.assertIn("estimated measured cost: $0.0002", text)
        self.assertIn("Population covered by valid strata | 0/1", text)
        self.assertIsNone(judge._kappa([]))
        self.assertIsNone(judge._kappa([(True, True)]))
        self.assertEqual(judge._kappa([(True, True), (False, False)]), 1)

    def test_stratified_metrics_use_population_weights(self):
        settings = BenchSettings(LlmSettings(), PricingSettings(), AgentSettings(), [], [])
        rows = [{"stack": "test", "strategy": "baseline", "scorer": scorer, "judge": verdict,
                 "questionId": "Q", "answer": "42", "reason": "matches", "judgeTokensIn": 0, "judgeTokensOut": 0}
                for scorer, verdict in [(True, "correct"), (True, "incorrect"), (False, "incorrect")]]
        text = judge._report(rows, {("test", "baseline", True): 90, ("test", "baseline", False): 10},
                             {}, {"Q": GoldAnswer("Q", ["count"], [["42"]])}, settings)
        self.assertIn("| Accuracy | 66.67% | 55.00% |", text)
        self.assertIn("| Specificity | 50.00% | 18.18% |", text)
        self.assertIn("Population covered by valid strata | 100/100", text)


class JudgeResponseTests(unittest.IsolatedAsyncioTestCase):
    async def test_judge_run_closes_client_and_credentials(self):
        for verdict, status in [("correct", 0), ("error", 1)]:
            with self.subTest(verdict=verdict), tempfile.TemporaryDirectory() as temp:
                settings = BenchSettings(LlmSettings(), PricingSettings(), AgentSettings(), [], [], Path(temp))
                provider = SimpleNamespace(close=AsyncMock())
                client = SimpleNamespace(close=AsyncMock())
                args = argparse.Namespace(run=[f"test={temp}"], targeted=False, per_stratum=20, seed=42, parallel=1)
                q = SimpleNamespace(id="Q", question="How many?", tolerance=0)
                r = RunRecord(strategy="baseline", questionId="Q", rep=1, correct=True, answer="42")
                with (patch.object(judge, "load_settings", return_value=settings),
                      patch.object(judge, "load_questions", return_value=[q]),
                      patch.object(judge, "load_gold", return_value={"Q": GoldAnswer("Q", ["count"], [["42"]])}),
                      patch.object(judge.report, "load_records", return_value=[r]),
                      patch.object(judge, "TokenProvider", return_value=provider),
                      patch.object(judge, "create_client", return_value=client),
                      patch.object(judge, "_judge_one", new=AsyncMock(
                          return_value=({"verdict": verdict, "reason": "test"}, 0, 0)))):
                    self.assertEqual(await judge.run(args), status)
                client.close.assert_awaited_once()
                provider.close.assert_awaited_once()
                self.assertEqual(len(list(Path(temp).glob("results\\judge-*\\judgments.jsonl"))), 1)

    async def test_invalid_verdict_is_retried_and_usage_accumulated(self):
        def response(content):
            return SimpleNamespace(choices=[SimpleNamespace(message=SimpleNamespace(content=content))],
                                   usage=SimpleNamespace(prompt_tokens=100, completion_tokens=10,
                                                         prompt_tokens_details=SimpleNamespace(cached_tokens=80)))

        create = AsyncMock(side_effect=[response('{"verdict": "maybe", "reason": "unclear"}'),
                                       response('{"verdict": "correct", "reason": "matches"}')])
        client = SimpleNamespace(chat=SimpleNamespace(completions=SimpleNamespace(create=create)))
        q = SimpleNamespace(question="How many?", tolerance=0)
        with patch.object(judge.asyncio, "sleep", new=AsyncMock()):
            verdict, tin, tout = await judge._judge_one(
                client, "test", q, GoldAnswer("Q", ["count"], [["42"]]), "42", asyncio.Semaphore(1))
        self.assertEqual((verdict["verdict"], verdict["attempts"], tin, tout), ("correct", 2, 200, 20))
        self.assertEqual(verdict["cachedTokensIn"], 160)
        self.assertGreaterEqual(verdict["latencyMs"], 0)
        for call in create.call_args_list:
            self.assertNotIn("scorer", call.kwargs["messages"][1]["content"].lower())
