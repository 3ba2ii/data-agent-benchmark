"""Run records, CSV/JSONL persistence and the markdown comparison report (same layout as the .NET harness)."""
from __future__ import annotations

import csv
import datetime as dt
import json
import statistics
from dataclasses import asdict, dataclass, field
from pathlib import Path

from .config import BenchSettings


@dataclass
class RunRecord:
    runId: str = ""
    strategy: str = ""
    model: str = ""
    engine: str = "postgresql"
    questionId: str = ""
    category: str = ""
    difficulty: str = ""
    rep: int = 0
    startedUtc: str = ""
    correct: bool = False
    scoreFraction: float = 0.0
    missing: list[str] = field(default_factory=list)
    hitGoldSources: bool = False
    answer: str = ""
    error: str | None = None
    turns: int = 0
    inputTokens: int = 0
    cachedInputTokens: int = 0
    outputTokens: int = 0
    reasoningTokens: int = 0
    totalTokens: int = 0
    auxTokens: int = 0
    costUsd: float | None = None
    toolCalls: int = 0
    toolCallsByName: dict[str, int] = field(default_factory=dict)
    dbRequests: int = 0
    dbQueryRequests: int = 0
    dbMetadataRequests: int = 0
    dbErrors: int = 0
    sourcesQueried: list[str] = field(default_factory=list)
    llmLatencyMs: int = 0
    dbLatencyMs: int = 0
    agentLatencyMs: int = 0
    endToEndLatencyMs: int = 0


def cost_breakdown(input_tokens: int, cached_input_tokens: int, output_tokens: int, embedding_tokens: int,
                   settings: BenchSettings) -> dict[str, float] | None:
    """USD cost split by token kind (``input_tokens`` includes the cached ones); None when pricing is not configured."""
    p = settings.pricing
    if p.input_per_million is None or p.output_per_million is None:
        return None
    cached_rate = p.cached_input_per_million if p.cached_input_per_million is not None else p.input_per_million
    b = {"uncachedInput": (input_tokens - cached_input_tokens) * p.input_per_million / 1_000_000,
         "cachedInput": cached_input_tokens * cached_rate / 1_000_000,
         "output": output_tokens * p.output_per_million / 1_000_000,
         "embedding": embedding_tokens * (p.embedding_per_million or 0) / 1_000_000}
    b["total"] = sum(b.values())
    return b


def cost(m: dict, settings: BenchSettings) -> float | None:
    b = cost_breakdown(m["inputTokens"], m["cachedInputTokens"], m["outputTokens"], m.get("auxTokens", 0), settings)
    return b["total"] if b else None


def cost_at(r: RunRecord, settings: BenchSettings) -> dict[str, float] | None:
    """Cost from the recorded token counts at the current prices (re-prices old runs without rerunning)."""
    return cost_breakdown(r.inputTokens, r.cachedInputTokens, r.outputTokens, r.auxTokens, settings)


def append(run_dir: Path, r: RunRecord) -> None:
    with open(run_dir / "runs.jsonl", "a", encoding="utf-8") as f:
        f.write(json.dumps(asdict(r)) + "\n")


def append_trace(run_dir: Path, r: RunRecord, trace: list[dict]) -> None:
    with open(run_dir / "traces.jsonl", "a", encoding="utf-8") as f:
        f.write(json.dumps({"strategy": r.strategy, "questionId": r.questionId, "rep": r.rep, "correct": r.correct,
                            "answer": r.answer, "trace": trace}) + "\n")


def load_records(run_dir: Path) -> list[RunRecord]:
    path = run_dir / "runs.jsonl"
    if not path.exists():
        return []
    return [RunRecord(**json.loads(line)) for line in path.read_text(encoding="utf-8").splitlines() if line.strip()]


def drop_records(run_dir: Path, selectors: list[str]) -> list[RunRecord]:
    """Loads a run's records, removing (and rewriting the files without) records matching any selector:
    a question id (Q07), ``strategy:<name>``, or ``errors`` (executions that ended with an infrastructure error)."""
    sel = [s.strip().lower() for s in selectors if s.strip()]
    ids = {s for s in sel if ":" not in s and s != "errors"}
    strategies = {s.split(":", 1)[1] for s in sel if s.startswith("strategy:")}
    errored = set()
    if "errors" in sel and (run_dir / "runs.jsonl").exists():
        errored = {(r.strategy, r.questionId, r.rep) for r in load_records(run_dir) if r.error}

    def keep(row: dict) -> bool:
        return (row.get("questionId", "").lower() not in ids and row.get("strategy", "").lower() not in strategies
                and (row.get("strategy"), row.get("questionId"), row.get("rep")) not in errored)

    for name in ("runs.jsonl", "traces.jsonl"):
        path = run_dir / name
        if path.exists():
            kept = [line for line in path.read_text(encoding="utf-8").splitlines() if line.strip() and keep(json.loads(line))]
            path.write_text("".join(k + "\n" for k in kept), encoding="utf-8")
    return load_records(run_dir)


def write(run_dir: Path, records: list[RunRecord], settings: BenchSettings) -> None:
    _write_csv(run_dir / "runs.csv", records, settings)
    (run_dir / "report.md").write_text(_markdown(records, settings), encoding="utf-8")


def _write_csv(path: Path, records: list[RunRecord], settings: BenchSettings) -> None:
    cols = ["runId", "strategy", "model", "engine", "questionId", "category", "difficulty", "rep", "correct", "scoreFraction",
            "hitGoldSources", "turns", "inputTokens", "cachedInputTokens", "outputTokens", "reasoningTokens", "totalTokens",
            "auxTokens", "costUsd", "toolCalls", "dbRequests", "dbQueryRequests", "dbMetadataRequests", "dbErrors",
            "sourcesQueried", "llmLatencyMs", "dbLatencyMs", "agentLatencyMs", "endToEndLatencyMs", "error"]
    with open(path, "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(cols)
        for r in records:
            d = asdict(r)
            d["sourcesQueried"] = ";".join(r.sourcesQueried)
            d["correct"], d["hitGoldSources"] = int(r.correct), int(r.hitGoldSources)
            if (b := cost_at(r, settings)) is not None:
                d["costUsd"] = round(b["total"], 6)
            w.writerow([d[c] if d[c] is not None else "" for c in cols])


def _fmt(v: float) -> str:
    return f"{v:,.0f}" if abs(v) >= 1000 else f"{v:.1f}".rstrip("0").rstrip(".")


def _pct(n: int, d: int) -> str:
    return "–" if d == 0 else f"{100 * n / d:.1f}".rstrip("0").rstrip(".") + "%"


def _mean(rs: list[RunRecord], f) -> str:
    return "–" if not rs else _fmt(statistics.fmean(f(r) for r in rs))


def _percentile(v: list[float], p: float) -> float:
    idx = (len(v) - 1) * p
    lo, hi = int(idx), min(int(idx) + 1, len(v) - 1)
    return v[lo] + (v[hi] - v[lo]) * (idx - lo)


def _dist(rs: list[RunRecord], f) -> str:
    if not rs:
        return "–"
    v = sorted(f(r) for r in rs)
    return f"{_fmt(statistics.fmean(v))} [{_fmt(_percentile(v, 0.5))}/{_fmt(_percentile(v, 0.9))}]"


def _md(s: str) -> str:
    return s.replace("|", "\\|").replace("\r", " ").replace("\n", " ")


def _markdown(records: list[RunRecord], settings: BenchSettings) -> str:
    strategies = list(dict.fromkeys(r.strategy for r in records))
    p = settings.pricing
    reps = max((sum(1 for x in records if (x.strategy, x.questionId) == (r.strategy, r.questionId)) for r in records), default=0)
    out = ["# DbAgentBench report (Python / PostgreSQL)", "",
           f"- Generated: {dt.datetime.now():%Y-%m-%d %H:%M}",
           f"- Runs: {', '.join(dict.fromkeys(r.runId for r in records))}",
           f"- Model: {', '.join(dict.fromkeys(r.model for r in records))}; engine: PostgreSQL 17",
           f"- Executions: {len(records)} ({len({r.questionId for r in records})} questions, {reps} reps)",
           "- Turns = model round-trips; tokens are from the inner agent loop; latency is end-to-end as seen by the MCP client.",
           "- Input = all prompt tokens; uncached + cached = input. Embedding tokens are schema-search query embeddings (schema-rag).", "",
           "## Summary (mean per question; p50/p90 in brackets)", "",
           "| Strategy | Accuracy | Hit gold DBs | Turns | Total tokens | Input tokens | Uncached input | Cached input | Output tokens | "
           "Embedding tokens | Tool calls | DB requests | DB errors | Latency (s) | Tokens / correct answer |",
           "|---" * 15 + "|"]
    for s in strategies:
        rs = [r for r in records if r.strategy == s]
        correct = sum(r.correct for r in rs)
        row = (f"| {s} | {_pct(correct, len(rs))} | {_pct(sum(r.hitGoldSources for r in rs), len(rs))} "
               f"| {_dist(rs, lambda r: r.turns)} | {_dist(rs, lambda r: r.totalTokens)} | {_dist(rs, lambda r: r.inputTokens)} "
               f"| {_mean(rs, lambda r: r.inputTokens - r.cachedInputTokens)} | {_mean(rs, lambda r: r.cachedInputTokens)} "
               f"| {_dist(rs, lambda r: r.outputTokens)} | {_mean(rs, lambda r: r.auxTokens)} "
               f"| {_dist(rs, lambda r: r.toolCalls)} | {_dist(rs, lambda r: r.dbRequests)} | {_mean(rs, lambda r: r.dbErrors)} "
               f"| {_dist(rs, lambda r: r.endToEndLatencyMs / 1000)} |")
        row += f" {'n/a' if correct == 0 else f'{sum(r.totalTokens for r in rs) / correct:,.0f}'} |"
        out.append(row)
    if p.input_per_million is not None and p.output_per_million is not None:
        cached = p.cached_input_per_million if p.cached_input_per_million is not None else p.input_per_million
        out += ["", "## Estimated cost (USD)", "",
                f"Prices per 1M tokens: input ${p.input_per_million:g}, cached input ${cached:g}, output ${p.output_per_million:g}, "
                f"embedding ${p.embedding_per_million or 0:g}. Computed from the recorded token counts.", "",
                "| Strategy | Accuracy | Uncached input $ | Cached input $ | Output $ | Embedding $ | Cost / question | "
                "Cost / 1,000 questions | Cost / correct answer |", "|---" * 9 + "|"]
        for s in strategies:
            rs = [r for r in records if r.strategy == s]
            costs = [cost_at(r, settings) for r in rs]
            correct = sum(r.correct for r in rs)
            avg = lambda k: statistics.fmean(c[k] for c in costs)
            total = sum(c["total"] for c in costs)
            out.append(f"| {s} | {_pct(correct, len(rs))} | {avg('uncachedInput'):.5f} | {avg('cachedInput'):.5f} | {avg('output'):.5f} "
                       f"| {avg('embedding'):.6f} | {avg('total'):.4f} | {avg('total') * 1000:.2f} "
                       f"| {'n/a' if correct == 0 else f'{total / correct:.4f}'} |")
    out += ["", "## Accuracy by category", "", "| Category | " + " | ".join(strategies) + " |", "|---|" + "---|" * len(strategies)]
    for c in sorted({r.category for r in records}):
        cells = []
        for s in strategies:
            rs = [r for r in records if r.strategy == s and r.category == c]
            cells.append(f"{_pct(sum(r.correct for r in rs), len(rs))} · {_mean(rs, lambda r: r.turns)} turns · {_mean(rs, lambda r: r.totalTokens)} tok")
        out.append(f"| {c} | " + " | ".join(cells) + " |")
    out += ["", "## Per question (correct/reps · mean turns · mean tokens · mean DB requests)", "",
            "| Question | Category | " + " | ".join(strategies) + " |", "|---|---|" + "---|" * len(strategies)]
    for qid in sorted({r.questionId for r in records}):
        q = [r for r in records if r.questionId == qid]
        cells = []
        for s in strategies:
            rs = [r for r in q if r.strategy == s]
            cells.append("–" if not rs else
                         f"{sum(r.correct for r in rs)}/{len(rs)} · {_mean(rs, lambda r: r.turns)} · {_mean(rs, lambda r: r.totalTokens)} · {_mean(rs, lambda r: r.dbRequests)}")
        out.append(f"| {qid} | {q[0].category} | " + " | ".join(cells) + " |")
    failures = sorted((r for r in records if not r.correct), key=lambda r: (r.strategy, r.questionId, r.rep))
    out += ["", f"## Failures ({len(failures)})", ""]
    if failures:
        out += ["| Strategy | Question | Rep | Missing expected values | Sources queried | Answer / error |", "|---|---|---|---|---|---|"]
        for f in failures:
            text = f"ERROR: {f.error}" if f.error else f.answer
            text = text if len(text) <= 220 else text[:220] + "…"
            out.append(f"| {f.strategy} | {f.questionId} | {f.rep} | {_md('; '.join(f.missing[:6]))} | {', '.join(f.sourcesQueried)} | {_md(text)} |")
    return "\n".join(out) + "\n"
