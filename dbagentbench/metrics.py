"""Per-question metrics shared by the model-call wrapper, tools and the SQL executor."""
from __future__ import annotations

import threading
import time
from dataclasses import asdict, dataclass, field
from enum import Enum


class DbRequestKind(Enum):
    QUERY = "query"        # written by the model
    METADATA = "metadata"  # schema lookup issued by a strategy on the model's behalf


@dataclass
class TraceEvent:
    atMs: int
    kind: str
    input: str
    output: str
    latencyMs: int


@dataclass
class MetricsSnapshot:
    llmCalls: int = 0
    inputTokens: int = 0
    cachedInputTokens: int = 0
    outputTokens: int = 0
    reasoningTokens: int = 0
    totalTokens: int = 0
    auxTokens: int = 0
    llmLatencyMs: int = 0
    toolCalls: int = 0
    toolCallsByName: dict[str, int] = field(default_factory=dict)
    dbRequests: int = 0
    dbQueryRequests: int = 0
    dbMetadataRequests: int = 0
    dbErrors: int = 0
    dbLatencyMs: int = 0
    sourcesQueried: list[str] = field(default_factory=list)
    agentLatencyMs: int = 0


def _truncate(s: str, n: int) -> str:
    return s if len(s) <= n else s[:n] + "…"


class RunMetrics:
    def __init__(self) -> None:
        self._lock = threading.Lock()
        self._start = time.perf_counter()
        self.s = MetricsSnapshot()
        self._sources: dict[str, int] = {}
        self.trace: list[TraceEvent] = []

    def elapsed_ms(self) -> int:
        return int((time.perf_counter() - self._start) * 1000)

    def _add_trace(self, kind: str, inp: str, out: str, latency_ms: int) -> None:
        self.trace.append(TraceEvent(self.elapsed_ms(), kind, _truncate(inp, 4000), _truncate(out, 2000), latency_ms))

    def record_llm_call(self, input_tokens: int, cached: int, output: int, reasoning: int, latency_ms: int, summary: str) -> None:
        with self._lock:
            self.s.llmCalls += 1
            self.s.inputTokens += input_tokens
            self.s.cachedInputTokens += cached
            self.s.outputTokens += output
            self.s.reasoningTokens += reasoning
            self.s.llmLatencyMs += latency_ms
            self._add_trace("llm", summary, f"in={input_tokens} cached={cached} out={output} reasoning={reasoning}", latency_ms)

    def record_tool_call(self, name: str, args: str, result: str, latency_ms: int) -> None:
        with self._lock:
            self.s.toolCalls += 1
            self.s.toolCallsByName[name] = self.s.toolCallsByName.get(name, 0) + 1
            self._add_trace("tool:" + name, args, result, latency_ms)

    def record_db_request(self, source: str, kind: DbRequestKind, latency_ms: int, success: bool) -> None:
        with self._lock:
            self.s.dbRequests += 1
            if kind is DbRequestKind.QUERY:
                self.s.dbQueryRequests += 1
            else:
                self.s.dbMetadataRequests += 1
            if not success:
                self.s.dbErrors += 1
            self.s.dbLatencyMs += latency_ms
            if success and kind is DbRequestKind.QUERY:
                self._sources[source] = self._sources.get(source, 0) + 1

    def record_aux_tokens(self, tokens: int) -> None:
        with self._lock:
            self.s.auxTokens += tokens

    def snapshot(self) -> MetricsSnapshot:
        with self._lock:
            snap = MetricsSnapshot(**asdict(self.s))
            snap.totalTokens = snap.inputTokens + snap.outputTokens
            snap.sourcesQueried = sorted(self._sources)
            snap.agentLatencyMs = self.elapsed_ms()
            return snap
