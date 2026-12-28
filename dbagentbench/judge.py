"""LLM-as-judge check of the deterministic scorer.

Samples recorded runs (stratified by stack x strategy x scorer verdict), asks the chat model to grade each final
answer against the gold result *without* seeing the scorer's verdict, and reports agreement (raw, Cohen's kappa,
population-weighted) plus every disagreement for manual review.

    python -m dbagentbench.judge --run ".NET / SQL Server=../DbAgentBench/results/<run>" \
                                 --run "Python / PostgreSQL=results/<run>" --per-stratum 20
"""
from __future__ import annotations

import argparse
import asyncio
import datetime as dt
import json
import random
import re
from collections import Counter, defaultdict
from pathlib import Path

from . import report
from .agent import create_client
from .config import load_settings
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
        for attempt in range(5):
            try:
                resp = await client.chat.completions.create(
                    model=model, response_format={"type": "json_object"},
                    messages=[{"role": "system", "content": JUDGE_PROMPT.format(tolerance=tolerance)},
                              {"role": "user", "content": user}])
                verdict = json.loads(resp.choices[0].message.content)
                return verdict, resp.usage.prompt_tokens, resp.usage.completion_tokens
            except Exception as ex:  # rate limits / transient errors
                if attempt == 4:
                    return {"verdict": "error", "reason": str(ex)[:200]}, 0, 0
                await asyncio.sleep(5 * (attempt + 1))
    raise AssertionError("unreachable")


def _kappa(pairs: list[tuple[bool, bool]]) -> float:
    n = len(pairs)
    po = sum(a == b for a, b in pairs) / n
    pa, pb = sum(a for a, _ in pairs) / n, sum(b for _, b in pairs) / n
    pe = pa * pb + (1 - pa) * (1 - pb)
    return (po - pe) / (1 - pe) if pe < 1 else 1.0


async def run(args) -> int:
    settings = load_settings()
    questions = {q.id: q for q in load_questions(settings)}
    gold = load_gold(settings)
    stacks = {}
    for spec in args.run:
        label, d = spec.split("=", 1)
        stacks[label.strip()] = report.load_records(Path(d.strip()).resolve())
    if args.targeted:
        sample, population = _targeted_sample(stacks, gold)
        print(f"Judging {len(sample)} targeted edge-case answers with {settings.llm.chat_deployment}")
    else:
        sample, population = _stratified_sample(stacks, args.per_stratum, args.seed)
        print(f"Judging {len(sample)} answers ({len(population)} strata, up to {args.per_stratum} each) with {settings.llm.chat_deployment}")

    client = create_client(settings)
    sem = asyncio.Semaphore(args.parallel)
    results = await asyncio.gather(*[
        _judge_one(client, settings.llm.chat_deployment, questions[r.questionId], gold[r.questionId], r.answer, sem)
        for _, r in sample])
    await client.close()

    out = settings.root / "results" / f"judge-{'targeted-' if args.targeted else ''}{dt.datetime.now():%Y%m%d-%H%M%S}"
    out.mkdir(parents=True)
    rows = []
    for ((label, strategy, scorer), r), (verdict, tin, tout) in zip(sample, results):
        rows.append({"stack": label, "strategy": strategy, "questionId": r.questionId, "rep": r.rep,
                     "scorer": scorer, "judge": verdict.get("verdict"), "reason": verdict.get("reason"),
                     "missing": r.missing, "answer": r.answer, "error": r.error, "judgeTokensIn": tin, "judgeTokensOut": tout})
    with open(out / "judgments.jsonl", "w", encoding="utf-8") as f:
        for row in rows:
            f.write(json.dumps(row) + "\n")
    (out / "report.md").write_text(_report(rows, population, questions, gold, settings, args.targeted), encoding="utf-8")
    print(f"Report: {out / 'report.md'}")
    return 0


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
    weighted = sum(population[k] * (sum(v) / len(v)) for k, v in by_stratum.items()) / total_pop
    tin = sum(r["judgeTokensIn"] for r in rows)
    tout = sum(r["judgeTokensOut"] for r in rows)
    p = settings.pricing
    judge_cost = (tin * (p.input_per_million or 0) + tout * (p.output_per_million or 0)) / 1e6

    out = ["# LLM judge vs deterministic scorer", "",
           f"- Judge model: {settings.llm.chat_deployment} (blind to the scorer's verdict); generated {dt.datetime.now():%Y-%m-%d %H:%M}",
           (f"- Sample: {len(rows)} targeted edge cases (passes with >=4 numbers or hedging; non-error fails that are partially right or within 5% of a gold number); judge errors: {len(rows) - len(valid)}" if targeted else f"- Sample: {len(rows)} answers, stratified by stack x strategy x scorer verdict (judge errors: {len(rows) - len(valid)})"),
           f"- Judge tokens: {tin:,} in / {tout:,} out (~${judge_cost:.2f})", "",
           "## Agreement", "",
           "| Measure | Value |", "|---|---|",
           f"| Raw agreement (sample) | {agree}/{len(valid)} = {agree / len(valid):.1%} |",
           f"| Cohen's kappa (sample) | {_kappa(pairs):.3f} |",
           f"| Population-weighted agreement | {weighted:.1%} |", "",
           "| | Judge: correct | Judge: incorrect |", "|---|---|---|",
           f"| **Scorer: correct** | {cm[(True, True)]} | {cm[(True, False)]} |",
           f"| **Scorer: incorrect** | {cm[(False, True)]} | {cm[(False, False)]} |", "",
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
