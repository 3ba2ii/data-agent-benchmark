"""Inner agent loop: Azure OpenAI chat completions + automatic (parallel) tool invocation, with per-turn metrics."""
from __future__ import annotations

import asyncio
import json
import time
from dataclasses import asdict

from openai import AsyncAzureOpenAI

from ..config import BenchSettings
from ..database.executor import QueryExecutor
from ..metrics import RunMetrics
from .client import create_client
from .contracts import StrategyContext, StrategyPlan
from .tools import Tool


class AgentRunner:
    def __init__(self, settings: BenchSettings, client: AsyncAzureOpenAI | None = None) -> None:
        self.settings = settings
        self.client = client or create_client(settings)
        self.executor = QueryExecutor(settings)

    async def _chat(self, messages: list[dict], tools: list[dict], metrics: RunMetrics, tool_choice: str = "auto"):
        start = time.perf_counter()
        resp = await self.client.chat.completions.create(
            model=self.settings.llm.chat_deployment, messages=messages,  # type: ignore[arg-type]
            tools=tools or None, tool_choice=tool_choice if tools else None)  # type: ignore[arg-type]
        ms = int((time.perf_counter() - start) * 1000)
        u = resp.usage
        cached = (u.prompt_tokens_details.cached_tokens or 0) if u and u.prompt_tokens_details else 0
        reasoning = (u.completion_tokens_details.reasoning_tokens or 0) if u and u.completion_tokens_details else 0
        calls = resp.choices[0].message.tool_calls or []
        summary = "calls: " + ", ".join(c.function.name for c in calls) if calls else "final answer"
        metrics.record_llm_call(u.prompt_tokens if u else 0, cached, u.completion_tokens if u else 0, reasoning, ms, summary)
        return resp

    @staticmethod
    async def _invoke(tools: dict[str, Tool], name: str, arguments: str) -> str:
        tool = tools.get(name)
        if tool is None:
            return f'Error: Requested function "{name}" not found.'
        try:
            args = json.loads(arguments or "{}")
            return await tool.func(**args)
        except Exception as ex:  # Surface tool failures to the model so it can recover.
            return f"Error: Function failed. Exception: {type(ex).__name__}: {ex}"

    async def run(self, strategy, question: str) -> dict:
        metrics = RunMetrics()
        ctx = StrategyContext(self.settings, self.executor, metrics, question, self.client)
        answer, error = "", None
        try:
            plan: StrategyPlan = await strategy.plan(ctx)
            tools = {t.name: t for t in plan.tools}
            schemas = [t.schema() for t in plan.tools]
            messages: list[dict] = [{"role": "system", "content": plan.system_prompt}, *plan.extra_messages,
                                    {"role": "user", "content": question}]
            for _ in range(self.settings.llm.max_iterations):
                msg = (await self._chat(messages, schemas, metrics)).choices[0].message
                if not msg.tool_calls:
                    answer = msg.content or ""
                    break
                messages.append({"role": "assistant", "content": msg.content, "tool_calls": [
                    {"id": c.id, "type": "function", "function": {"name": c.function.name, "arguments": c.function.arguments}}
                    for c in msg.tool_calls]})
                results = await asyncio.gather(*(self._invoke(tools, c.function.name, c.function.arguments) for c in msg.tool_calls))
                messages += [{"role": "tool", "tool_call_id": c.id, "content": r} for c, r in zip(msg.tool_calls, results)]
            else:
                # Iteration budget exhausted: one last request with tools disabled to get an answer.
                answer = (await self._chat(messages, schemas, metrics, tool_choice="none")).choices[0].message.content or ""
        except Exception as ex:
            error = f"{type(ex).__name__}: {ex}"
        return {
            "strategy": strategy.name,
            "question": question,
            "answer": answer,
            "error": error,
            "metrics": asdict(metrics.snapshot()),
            "trace": [asdict(t) for t in metrics.trace],
        }
