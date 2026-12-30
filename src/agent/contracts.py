"""Shared strategy inputs and execution plans."""
from __future__ import annotations

from dataclasses import dataclass, field

from openai import AsyncAzureOpenAI

from ..config import BenchSettings
from ..database.executor import QueryExecutor
from ..metrics import RunMetrics
from .tools import Tool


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
