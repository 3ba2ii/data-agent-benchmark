"""Benchmark harness (MCP client).

    python -m src.benchmark.runner --strategies baseline,inspect-first,schema-rag,full-schema --reps 3 --parallel 3
    python -m src.benchmark.runner --resume results/<run> [--redo Q07,Q48,strategy:full-schema,errors] ...
    python -m src.benchmark.runner ping
    python -m src.benchmark.runner report results/<run1> [results/<run2> ...]
"""
from __future__ import annotations

import argparse
import asyncio
import datetime as dt
import json
import os
import sys
import time
from pathlib import Path

from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

from ..reporting import report
from ..config import BenchSettings, load_settings
from .questions import BenchQuestion, load_gold, load_questions
from .scoring import ScoreResult, score


async def ping(settings: BenchSettings) -> int:
    from ..agent.client import create_client
    client = create_client(settings)
    r = await client.chat.completions.create(model=settings.llm.chat_deployment,
                                             messages=[{"role": "user", "content": "Reply with the single word: pong"}])
    print(f"{settings.llm.chat_deployment}: '{r.choices[0].message.content}' (in={r.usage.prompt_tokens}, out={r.usage.completion_tokens})")
    return 0


def create_run_dir(settings: BenchSettings, label: str) -> Path:
    d = settings.path("results", f"{dt.datetime.now():%Y%m%d-%H%M%S}-{label}")
    d.mkdir(parents=True, exist_ok=True)
    return d


async def run_benchmark(settings: BenchSettings, args: argparse.Namespace) -> int:
    strategies = args.strategies.split(",")
    ids = args.ids.split(",") if args.ids else None
    cats = args.categories.split(",") if args.categories else None
    questions = [q for q in load_questions(settings)
                 if (ids is None or q.id in ids) and (cats is None or q.category in cats)]
    gold = load_gold(settings)

    run_dir = Path(args.resume).resolve() if args.resume else create_run_dir(settings, "+".join(strategies))
    run_id = run_dir.name
    records = report.drop_records(run_dir, args.redo.split(",") if args.redo else []) if args.resume else []
    finished = {(r.strategy, r.questionId, r.rep) for r in records}
    print(f"Run {run_id}: {len(strategies)} strategies x {len(questions)} questions x {args.reps} reps "
          f"(parallel={args.parallel}, already done={len(finished)})", flush=True)
    write_lock = asyncio.Lock()
    env = dict(os.environ, DBBENCH_ROOT=str(settings.root), PYTHONUNBUFFERED="1")

    for strategy in strategies:
        work = [(q, rep) for q in questions for rep in range(1, args.reps + 1) if (strategy, q.id, rep) not in finished]
        if not work:
            print(f"[{strategy}] nothing to do")
            continue
        params = StdioServerParameters(command=sys.executable, args=["-m", "src.mcp_server", "--strategy", strategy],
                                       env=env, cwd=str(settings.root))
        server_log = open(run_dir / f"server-{strategy}.log", "a", encoding="utf-8")
        async with stdio_client(params, errlog=server_log) as (read, write), ClientSession(read, write) as session:
            await session.initialize()
            tools = await session.list_tools()
            print(f"[{strategy}] MCP server up; tools: {', '.join(t.name for t in tools.tools)}", flush=True)
            # Unrecorded warm-up so credential acquisition / connection setup doesn't land on the first measured question.
            await session.call_tool("ask_data", {"question": "Which data sources are available? Answer in one line without querying."},
                                    read_timeout_seconds=600)

            sem = asyncio.Semaphore(args.parallel)
            done = 0

            async def one(q: BenchQuestion, rep: int) -> None:
                nonlocal done
                async with sem:
                    rec, trace = await run_one(session, settings, strategy, run_id, q, rep, gold, args.timeout_min * 60)
                async with write_lock:
                    records.append(rec)
                    report.append(run_dir, rec)
                    if trace is not None:
                        report.append_trace(run_dir, rec, trace)
                    done += 1
                    print(f"[{strategy}] {done:>3}/{len(work)} {q.id} rep{rep} {'OK  ' if rec.correct else 'FAIL'} "
                          f"turns={rec.turns} tokens={rec.totalTokens} tools={rec.toolCalls} db={rec.dbRequests} "
                          f"{rec.endToEndLatencyMs / 1000:.1f}s" + (f" ERR={rec.error}" if rec.error else ""), flush=True)

            await asyncio.gather(*(one(q, rep) for q, rep in work))

    report.write(run_dir, records, settings)
    print(f"\nReport: {run_dir / 'report.md'}")
    return 0


async def run_one(session: ClientSession, settings: BenchSettings, strategy: str, run_id: str, q: BenchQuestion, rep: int,
                  gold: dict, timeout_s: float) -> tuple[report.RunRecord, list[dict] | None]:
    started = dt.datetime.now(dt.timezone.utc).isoformat()
    t0 = time.perf_counter()
    result, error = None, None
    try:
        resp = await session.call_tool("ask_data", {"question": q.question, "includeDiagnostics": True}, read_timeout_seconds=timeout_s)
        text = "".join(c.text for c in resp.content if getattr(c, "type", None) == "text")
        if resp.is_error:
            error = text
        else:
            result = json.loads(text)
    except Exception as ex:
        error = f"{type(ex).__name__}: {ex}"
    e2e = int((time.perf_counter() - t0) * 1000)

    answer = (result or {}).get("answer") or ""
    g = gold.get(q.id)
    sc = score(answer, g, q.tolerance) if g else ScoreResult(False, 0, ["<no gold>"])
    m = (result or {}).get("metrics") or {}
    err = error or (result or {}).get("error")
    sources = m.get("sourcesQueried", [])
    rec = report.RunRecord(
        runId=run_id, strategy=strategy, model=settings.llm.chat_deployment, questionId=q.id, category=q.category,
        difficulty=q.difficulty, rep=rep, startedUtc=started, correct=sc.correct and err is None, scoreFraction=sc.fraction,
        missing=sc.missing, hitGoldSources=all(s in sources for s in q.gold_sources), answer=answer, error=err,
        turns=m.get("llmCalls", 0), inputTokens=m.get("inputTokens", 0), cachedInputTokens=m.get("cachedInputTokens", 0),
        outputTokens=m.get("outputTokens", 0), reasoningTokens=m.get("reasoningTokens", 0), totalTokens=m.get("totalTokens", 0),
        auxTokens=m.get("auxTokens", 0), costUsd=report.cost(m, settings) if m else None, toolCalls=m.get("toolCalls", 0),
        toolCallsByName=m.get("toolCallsByName", {}), dbRequests=m.get("dbRequests", 0), dbQueryRequests=m.get("dbQueryRequests", 0),
        dbMetadataRequests=m.get("dbMetadataRequests", 0), dbErrors=m.get("dbErrors", 0), sourcesQueried=sources,
        llmLatencyMs=m.get("llmLatencyMs", 0), dbLatencyMs=m.get("dbLatencyMs", 0), agentLatencyMs=m.get("agentLatencyMs", 0),
        endToEndLatencyMs=e2e)
    return rec, (result or {}).get("trace")


def main() -> int:
    settings = load_settings()
    if len(sys.argv) > 1 and sys.argv[1] == "ping":
        return asyncio.run(ping(settings))
    if len(sys.argv) > 1 and sys.argv[1] == "report":
        dirs = [Path(d).resolve() for d in sys.argv[2:]]
        records = [r for d in dirs for r in report.load_records(d)]
        out = dirs[0] if len(dirs) == 1 else create_run_dir(settings, "compare")
        report.write(out, records, settings)
        print(f"Report: {out / 'report.md'}")
        return 0

    p = argparse.ArgumentParser(prog="python -m src.benchmark.runner")
    p.add_argument("--strategies", default="baseline")
    p.add_argument("--reps", type=int, default=3)
    p.add_argument("--parallel", type=int, default=1)
    p.add_argument("--ids")
    p.add_argument("--categories")
    p.add_argument("--timeout-min", type=float, default=10)
    p.add_argument("--resume")
    p.add_argument("--redo")
    return asyncio.run(run_benchmark(settings, p.parse_args()))


if __name__ == "__main__":
    sys.exit(main())
