"""LLM-as-judge check of the deterministic scorer.

Samples recorded runs (stratified by stack x strategy x scorer verdict), asks the chat model to grade each final
answer against the gold result *without* seeing the scorer's verdict, and reports agreement (raw, Cohen's kappa,
population-weighted) plus every disagreement for manual review.

    python -m src.benchmark.judge --run "PostgreSQL=results\\<run>" --per-stratum 20
"""
from __future__ import annotations

import argparse
import asyncio
import datetime as dt
import json
import random
import re
import statistics
import time
from collections import Counter, defaultdict
from pathlib import Path

from ..reporting import report
from ..agent.client import TokenProvider, create_client
from ..config import load_settings
from .questions import load_gold, load_questions

JUDGE_PROMPT = """You grade final answers from a data-analysis agent.
You get the user's question, the reference result (column names and values) computed by a trusted SQL query,
and the agent's final answer. Decide whether the agent's answer is correct.

Rules:
- Correct if the answer states every reference value that answers the question (all columns/rows shown).
  Formatting, units, currency symbols, thousands separators and extra context do not matter.
- Numbers must match the reference; rounding to the precision printed in the answer is fine
  (e.g. 12.3 for 12.34, or 1.2 million for 1,234,567 is NOT fine because it loses precision the question asks for).{tolerance}
- Text values (names, codes) must match, ignoring case.
- Incorrect if any reference value is missing or different, if the answer lists several conflicting candidates
  without committing to one, or if it says it cannot determine the answer.
- Grade only against the reference result; do not try to re-derive or second-guess it.

Reply with JSON only: {{"verdict": "correct" or "incorrect", "reason": "<one short sentence>"}}"""


def _stratified_sample(stacks: dict[str, list[report.RunRecord]], per: int, seed: int):
    rnd = random.Random(seed)
    sample, population = [], Counter()
    strata = defaultdict(list)
    for label, records in stacks.items():
        for r in records:
            strata[(label, r.strategy, r.correct)].append(r)
    for key, rs in sorted(strata.items(), key=lambda kv: (kv[0][0], kv[0][1], kv[0][2])):
        population[key] = len(rs)
        for r in rnd.sample(rs, min(per, len(rs))):
            sample.append((key, r))
    return sample, population


_NUM = re.compile(r"-?\d+(?:\.\d+)?")
_HEDGE = re.compile(r"\b(cannot|can't|unable|either|not sure|approximately|roughly|between|could not)\b", re.I)


def _targeted_sample(stacks: dict[str, list[report.RunRecord]], gold):
    """Every answer where the scorer is most likely to be wrong: passes that contain many numbers or hedging
    (a gold value could match by coincidence) and non-error fails that are partially right or numerically close
    (within 5%) to a gold value (rounding / tolerance edge cases)."""
    sample, population = [], Counter()
    for label, records in stacks.items():
        for r in records:
            text = re.sub(r"(?<=\d),(?=\d{3}\b)", "", r.answer or "")
            nums = [float(x) for x in _NUM.findall(text)]
            gvals = [float(v) for row in gold[r.questionId].rows for v in row if v and _NUM.fullmatch(v)]
            suspect_pass = r.correct and (len(nums) >= 4 or _HEDGE.search(text))
            suspect_fail = (not r.correct and not r.error and
                            (r.scoreFraction > 0 or any(g and abs(x - g) / abs(g) <= 0.05 for x in nums for g in gvals)))
            if suspect_pass or suspect_fail:
                key = (label, r.strategy, r.correct)
                population[key] += 1
                sample.append((key, r))
    return sample, population


async def _judge_one(client, model: str, q, gold, answer: str, sem: asyncio.Semaphore) -> tuple[dict, int, int]:
    tolerance = (f"\n- For this question numeric values within {q.tolerance * 100:g}% of the reference are acceptable."
                 if q.tolerance else "")
    reference = {"columns": gold.columns, "rows": gold.rows}
    user = (f"Question:\n{q.question}\n\nReference result:\n{json.dumps(reference)}\n\n"
            f"Agent's final answer:\n{answer or '(empty)'}")
    async with sem:
        started = time.perf_counter()
        tin = tout = cached = 0
        for attempt in range(5):
            try:
                resp = await client.chat.completions.create(
                    model=model, response_format={"type": "json_object"},
                    messages=[{"role": "system", "content": JUDGE_PROMPT.format(tolerance=tolerance)},
                              {"role": "user", "content": user}])
                tin += resp.usage.prompt_tokens
                tout += resp.usage.completion_tokens
                details = resp.usage.prompt_tokens_details
                cached += getattr(details, "cached_tokens", 0) or 0
                verdict = json.loads(resp.choices[0].message.content)
                if (not isinstance(verdict, dict) or verdict.get("verdict") not in ("correct", "incorrect")
                        or not isinstance(verdict.get("reason"), str)):
                    raise ValueError("Judge response must contain a valid verdict and a string reason")
                verdict.update(latencyMs=(time.perf_counter() - started) * 1000,
                               cachedTokensIn=cached, attempts=attempt + 1)
                return verdict, tin, tout
            except Exception as ex:  # rate limits / transient errors
                if attempt == 4:
                    return {"verdict": "error", "reason": str(ex)[:200],
                            "latencyMs": (time.perf_counter() - started) * 1000,
                            "cachedTokensIn": cached, "attempts": attempt + 1}, tin, tout
                await asyncio.sleep(5 * (attempt + 1))
    raise AssertionError("unreachable")


def _kappa(pairs: list[tuple[bool, bool]]) -> float | None:
    n = len(pairs)
    if not n:
        return None
    po = sum(a == b for a, b in pairs) / n
    pa, pb = sum(a for a, _ in pairs) / n, sum(b for _, b in pairs) / n
    pe = pa * pb + (1 - pa) * (1 - pb)
    return (po - pe) / (1 - pe) if pe < 1 else None


def _classification(cm) -> dict[str, float | None]:
    tp, fp, fn, tn = (cm[(True, True)], cm[(True, False)], cm[(False, True)], cm[(False, False)])

    def ratio(n, d):
        return n / d if d else None

    return {"Accuracy": ratio(tp + tn, tp + fp + fn + tn),
            "Precision": ratio(tp, tp + fp), "Recall / sensitivity": ratio(tp, tp + fn),
            "Specificity": ratio(tn, tn + fp), "F1": ratio(2 * tp, 2 * tp + fp + fn),
            "False-positive rate": ratio(fp, fp + tn), "False-negative rate": ratio(fn, fn + tp)}


def _pct(value: float | None) -> str:
    return "not defined" if value is None else f"{value:.2%}"


async def run(args) -> int:
    settings = load_settings()
    questions = {q.id: q for q in load_questions(settings)}
    gold = load_gold(settings)
    stacks = {}
    for spec in args.run:
        label, d = spec.split("=", 1)
        stacks[label.strip()] = report.load_records(Path(d.strip()).resolve())
    if args.parallel < 1 or args.per_stratum < 1:
        raise ValueError("--parallel and --per-stratum must be positive")
    if args.targeted:
        sample, population = _targeted_sample(stacks, gold)
        print(f"Judging {len(sample)} targeted edge-case answers with {settings.llm.chat_deployment}")
    else:
        sample, population = _stratified_sample(stacks, args.per_stratum, args.seed)
        print(f"Judging {len(sample)} answers ({len(population)} strata, up to {args.per_stratum} each) with {settings.llm.chat_deployment}")

    if not sample:
        raise ValueError("No answers found for judging")

    out = settings.root / "results" / f"judge-{'targeted-' if args.targeted else ''}{dt.datetime.now():%Y%m%d-%H%M%S}"
    out.mkdir(parents=True)
    print(f"Saving judgments to {out}", flush=True)
    token_provider = TokenProvider(settings)
    client = create_client(settings, token_provider=token_provider)
    sem = asyncio.Semaphore(args.parallel)

    async def evaluate(key, r):
        label, strategy, scorer = key
        verdict, tin, tout = await _judge_one(
            client, settings.llm.chat_deployment, questions[r.questionId], gold[r.questionId], r.answer, sem)
        return {"stack": label, "strategy": strategy, "questionId": r.questionId, "rep": r.rep,
                "runId": r.runId, "scorer": scorer, "judge": verdict.get("verdict"), "reason": verdict.get("reason"),
                "missing": r.missing, "answer": r.answer, "error": r.error, "judgeTokensIn": tin, "judgeTokensOut": tout,
                "judgeCachedTokensIn": verdict.get("cachedTokensIn", 0),
                "judgeLatencyMs": verdict.get("latencyMs"), "judgeAttempts": verdict.get("attempts", 1)}

    rows = []
    started = time.perf_counter()
    try:
        with open(out / "judgments.jsonl", "w", encoding="utf-8") as f:
            for task in asyncio.as_completed([evaluate(key, r) for key, r in sample]):
                row = await task
                rows.append(row)
                f.write(json.dumps(row) + "\n")
                f.flush()
                if len(rows) % 50 == 0 or len(rows) == len(sample):
                    print(f"Judged {len(rows)}/{len(sample)}; errors: "
                          f"{sum(r['judge'] == 'error' for r in rows)}", flush=True)
    finally:
        try:
            await client.close()
        finally:
            await token_provider.close()
    elapsed = time.perf_counter() - started
    rows.sort(key=lambda r: (r["stack"], r["strategy"], r["questionId"], r["rep"]))
    metadata = {"model": settings.llm.chat_deployment, "sourceRuns": args.run, "targeted": args.targeted,
                "perStratum": args.per_stratum, "seed": args.seed, "parallel": args.parallel,
                "answers": len(rows), "population": sum(population.values()), "wallSeconds": elapsed}
    (out / "evaluation.json").write_text(json.dumps(metadata, indent=2) + "\n", encoding="utf-8")
    (out / "report.md").write_text(_report(rows, population, questions, gold, settings, args.targeted), encoding="utf-8")
    print(f"Report: {out / 'report.md'}")
    return int(any(r["judge"] not in ("correct", "incorrect") for r in rows))


def _report(rows, population, questions, gold, settings, targeted: bool = False) -> str:
    valid = [r for r in rows if r["judge"] in ("correct", "incorrect")]
    pairs = [(r["scorer"], r["judge"] == "correct") for r in valid]
    agree = sum(a == b for a, b in pairs)
    cm = Counter((a, b) for a, b in pairs)
    # Population-weighted agreement: each stratum's sample agreement weighted by the stratum's size.
    by_stratum = defaultdict(list)
    for r in valid:
        by_stratum[(r["stack"], r["strategy"], r["scorer"])].append(r["scorer"] == (r["judge"] == "correct"))
    total_pop = sum(population[k] for k in by_stratum)
    weighted = (sum(population[k] * (sum(v) / len(v)) for k, v in by_stratum.items()) / total_pop
                if total_pop else None)
    weighted_cm = Counter()
    for r in valid:
        key = (r["stack"], r["strategy"], r["scorer"])
        weighted_cm[(r["scorer"], r["judge"] == "correct")] += population[key] / len(by_stratum[key])
    tin = sum(r["judgeTokensIn"] for r in rows)
    tout = sum(r["judgeTokensOut"] for r in rows)
    cached = sum(r.get("judgeCachedTokensIn", 0) for r in rows)
    costs = report.cost_breakdown(tin, cached, tout, 0, settings)
    judge_cost = f"${costs['total']:.4f}" if costs else "pricing not configured"
    kappa = _kappa(pairs)
    kappa_text = f"{kappa:.3f}" if kappa is not None else "not defined"
    latencies = sorted(r["judgeLatencyMs"] / 1000 for r in rows if r.get("judgeLatencyMs") is not None)

    out = ["# LLM judge vs deterministic scorer", "",
           f"- Judge model: {settings.llm.chat_deployment} (blind to the scorer's verdict); generated {dt.datetime.now():%Y-%m-%d %H:%M}",
           (f"- Sample: {len(rows)} targeted edge cases (passes with >=4 numbers or hedging; non-error fails that are partially right or within 5% of a gold number); judge errors: {len(rows) - len(valid)}" if targeted else f"- Sample: {len(rows)} answers, stratified by stack x strategy x scorer verdict (judge errors: {len(rows) - len(valid)})"),
           f"- Judge tokens: {tin:,} in ({cached:,} cached) / {tout:,} out; estimated measured cost: {judge_cost}",
           f"- Population: {sum(population.values()):,} answers; valid judgments: {len(valid):,}. "
           f"{'Full census.' if len(rows) == sum(population.values()) and not targeted else 'Selected sample.'}",
           "- The LLM judge is a reference evaluator, not human ground truth. Metrics measure agreement with its verdicts.", "",
           "## Agreement", "",
           "| Measure | Value |", "|---|---|",
           f"| Raw agreement (evaluated answers) | {agree}/{len(valid)} = {_pct(agree / len(valid) if valid else None)} |",
           f"| Cohen's kappa (evaluated answers) | {kappa_text} |",
           f"| Population-weighted agreement | {_pct(weighted)} |",
           f"| Population covered by valid strata | {total_pop}/{sum(population.values())} |", "",
           "| | Judge: correct | Judge: incorrect |", "|---|---|---|",
           f"| **Scorer: correct** | {cm[(True, True)]} | {cm[(True, False)]} |",
           f"| **Scorer: incorrect** | {cm[(False, True)]} | {cm[(False, False)]} |", "",
           "## Scorer classification performance (judge as reference)", "",
           "Correct is the positive class. Weighted estimates use population/sample size within each scorer-verdict "
           "stratum; strata without valid judgments are excluded. For targeted sampling, the population contains "
           "only selected edge cases.", "",
           "| Metric | Evaluated sample | Population-weighted estimate |", "|---|---|---|",
           *[f"| {name} | {_pct(value)} | {_pct(_classification(weighted_cm)[name])} |"
             for name, value in _classification(cm).items()], "",
           "## Judge latency and cost", "",
           "Latency excludes semaphore queueing but includes retries and authentication. Cost includes reported tokens "
           "from application-level retries; unreported SDK retries are excluded.", "",
           *([f"- Mean: {statistics.fmean(latencies):.2f} s; p50: {statistics.median(latencies):.2f} s; "
              f"p95 (nearest rank): {latencies[max(0, (95 * len(latencies) + 99) // 100 - 1)]:.2f} s."] if latencies else
             ["- Latency was not recorded."]),
           f"- Answers requiring application-level retries: {sum(r.get('judgeAttempts', 1) > 1 for r in rows)}.", "",
           "## Agreement by stack and strategy", "",
           "| Stack | Strategy | Sampled | Agree | Scorer correct, judge incorrect | Scorer incorrect, judge correct |",
           "|---|---|---|---|---|---|"]
    groups = defaultdict(list)
    for r in valid:
        groups[(r["stack"], r["strategy"])].append(r)
    for (stack, strategy), rs in groups.items():
        a = sum(r["scorer"] == (r["judge"] == "correct") for r in rs)
        fp = sum(r["scorer"] and r["judge"] == "incorrect" for r in rs)
        fn = sum(not r["scorer"] and r["judge"] == "correct" for r in rs)
        out.append(f"| {stack} | {strategy} | {len(rs)} | {a}/{len(rs)} ({a / len(rs):.0%}) | {fp} | {fn} |")
    dis = [r for r in valid if r["scorer"] != (r["judge"] == "correct")]
    out += ["", f"## Disagreements ({len(dis)})", "",
            "| Stack | Strategy | Question | Scorer | Judge | Gold | Answer | Judge reason |", "|---|---|---|---|---|---|---|---|"]
    for r in dis:
        g = gold[r["questionId"]]
        out.append(f"| {r['stack']} | {r['strategy']} | {r['questionId']} | {'correct' if r['scorer'] else 'incorrect'} "
                   f"| {r['judge']} | {_md(json.dumps(g.rows))} | {_md(r['answer'][:300])} | {_md(r['reason'] or '')} |")
    return "\n".join(out) + "\n"


def _md(s: str) -> str:
    return s.replace("|", "\\|").replace("\r", " ").replace("\n", " ")


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--run", action="append", required=True, help='"<label>=<run dir>" (repeatable)')
    p.add_argument("--per-stratum", type=int, default=20)
    p.add_argument("--parallel", type=int, default=6)
    p.add_argument("--seed", type=int, default=42)
    p.add_argument("--targeted", action="store_true",
                   help="judge every edge case (suspicious passes / near-miss fails) instead of a stratified sample")
    return asyncio.run(run(p.parse_args()))


if __name__ == "__main__":
    raise SystemExit(main())
