"""Agent tool definitions and invocation metering."""
from __future__ import annotations

import json
import time
from dataclasses import dataclass
from typing import Any, Awaitable, Callable

from ..metrics import RunMetrics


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
