"""Inner agent loop: Azure OpenAI chat completions + automatic (parallel) tool invocation, with per-turn metrics."""
from __future__ import annotations

import asyncio
import json
import time
from dataclasses import asdict, dataclass, field
from typing import Any, Awaitable, Callable

from azure.identity.aio import DefaultAzureCredential
from openai import AsyncAzureOpenAI

from .config import BenchSettings
from .db import QueryExecutor
from .metrics import RunMetrics


@dataclass
class Tool:
    name: str
    description: str
    parameters: dict
    func: Callable[..., Awaitable[str]]

    def schema(self) -> dict:
        return {"type": "function", "function": {"name": self.name, "description": self.description, "parameters": self.parameters}}


def metered(tool: Tool, metrics: RunMetrics) -> Tool:
    """Counts tool invocations and records them in the trace."""
    async def call(**kwargs: Any) -> str:
        start = time.perf_counter()
        result = await tool.func(**kwargs)
        metrics.record_tool_call(tool.name, json.dumps(kwargs), result, int((time.perf_counter() - start) * 1000))
        return result
    return Tool(tool.name, tool.description, tool.parameters, call)


@dataclass
class StrategyContext:
    settings: BenchSettings
    executor: QueryExecutor
    metrics: RunMetrics
    question: str
    client: AsyncAzureOpenAI


@dataclass
class StrategyPlan:
    system_prompt: str
    tools: list[Tool]
    extra_messages: list[dict] = field(default_factory=list)


class TokenProvider:
    """Azure AD token for Azure OpenAI, cached until shortly before expiry. Tries DefaultAzureCredential first and
    falls back to Azure PowerShell (Get-AzAccessToken), whose module load can exceed the SDK's subprocess timeout."""

    SCOPE = "https://cognitiveservices.azure.com/.default"
    _PWSH = ("$t = Get-AzAccessToken -ResourceUrl 'https://cognitiveservices.azure.com' -ErrorAction Stop; "
             "$tok = if ($t.Token -is [securestring]) { [System.Net.NetworkCredential]::new('', $t.Token).Password } else { $t.Token }; "
             "@{ token = $tok; expires = $t.ExpiresOn.ToUnixTimeSeconds() } | ConvertTo-Json -Compress")

    def __init__(self, settings: BenchSettings) -> None:
        self._credential = DefaultAzureCredential(
            exclude_interactive_browser_credential=True, exclude_powershell_credential=True,
            **({"tenant_id": settings.llm.tenant_id} if settings.llm.tenant_id else {}))
        self._token: str | None = None
        self._expires = 0.0
        self._lock = asyncio.Lock()

    async def __call__(self) -> str:
        async with self._lock:
            if self._token and time.time() < self._expires - 300:
                return self._token
            try:
                t = await self._credential.get_token(self.SCOPE)
                self._token, self._expires = t.token, float(t.expires_on)
            except Exception:
                proc = await asyncio.create_subprocess_exec(
                    "pwsh", "-NoProfile", "-NonInteractive", "-Command", self._PWSH,
                    stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.PIPE)
                out, err = await asyncio.wait_for(proc.communicate(), timeout=180)
                if proc.returncode != 0:
                    raise RuntimeError(f"Could not get an Azure token (DefaultAzureCredential and Azure PowerShell failed): {err.decode()[:300]}")
                data = json.loads(out.decode())
                self._token, self._expires = data["token"], float(data["expires"])
            return self._token


def create_client(settings: BenchSettings) -> AsyncAzureOpenAI:
    return AsyncAzureOpenAI(
        azure_endpoint=settings.llm.endpoint,
        api_version=settings.llm.api_version,
        azure_ad_token_provider=TokenProvider(settings),
        timeout=settings.llm.network_timeout_seconds,
        max_retries=4,
    )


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
        except Exception as ex:  # surfaced to the model, like IncludeDetailedErrors in the .NET loop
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
