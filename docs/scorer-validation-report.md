# Scorer validation: final six-strategy comparison

Evaluated 2026-12-30 with `gpt-5.4`, using saved final answers and their gold
results. The judge received the question, reference columns/values and answer,
**not the deterministic scorer's verdict**. No agents or database queries were rerun.

**237/237 sampled answers agreed with the scorer**, with zero judge errors
and zero application-level retries. This validates the observed sample, not
perfect accuracy on every benchmark answer.

## Sample and provenance

- Population: **1,980 answers**, 110 questions x three repetitions x six strategies.
- Sampling: up to **20 answers per strategy x scorer-verdict stratum**, seed **42**.
- All 12 strata represented: 120 scorer-correct answers and 117 scorer-incorrect
  answers. Inspect-hints had only 17 incorrect answers, all included.
- Source comparison: `results\20261230-final-six-strategies`.
- Judge artifacts: `results\judge-20261230-181231`.
- All 1,980 deterministic verdicts were reproduced against current gold before
  judging; the original benchmark results remain unchanged.

The sample deliberately oversamples incorrect answers. Population-weighted
metrics weight each answer by its stratum's population size divided by the
number of valid judgments in that stratum.

## Scorer classification performance

The positive class is **correct**; the LLM judge is the reference evaluator.

| Metric | Evaluated sample | Population-weighted estimate |
|---|---:|---:|
| Agreement / classification accuracy | 100.00% | 100.00% |
| Precision | 100.00% | 100.00% |
| Recall / sensitivity | 100.00% | 100.00% |
| Specificity | 100.00% | 100.00% |
| F1 | 100.00% | 100.00% |
| False-positive rate | 0.00% | 0.00% |
| False-negative rate | 0.00% | 0.00% |

Cohen's kappa on the evaluated sample: **1.000**.

| | Judge: correct | Judge: incorrect |
|---|---:|---:|
| Scorer: correct | 120 | 0 |
| Scorer: incorrect | 0 | 117 |

| Strategy | Sampled correct / incorrect | Total sampled | Agreement |
|---|---:|---:|---:|
| baseline | 20 / 20 | 40 | 100.00% |
| inspect-first | 20 / 20 | 40 | 100.00% |
| schema-rag | 20 / 20 | 40 | 100.00% |
| full-schema | 20 / 20 | 40 | 100.00% |
| inspect-hints | 20 / 17 | 37 | 100.00% |
| schema-rag-enriched | 20 / 20 | 40 | 100.00% |

No disagreements were observed, so there are no sampled false positives or
false negatives to investigate. These classification metrics are **not**
the agents' benchmark accuracy: the six strategies still have the original
70.91%-94.85% answer-accuracy results in the [final report](final-report.md).

## Runtime and cost

| Measurement | Result |
|---|---:|
| Judge input tokens | 79,177 |
| Cached input tokens | 0 |
| Judge output tokens | 7,345 |
| Estimated measured judge cost | $0.3081 |
| Total judge evaluation wall time | 35.24 s |
| Mean judge latency per answer | 0.88 s |
| Judge latency p50 | 0.63 s |
| Judge latency p95, nearest rank | 0.83 s |
| Deterministic scorer mean latency | 0.0245 ms |
| Deterministic scorer latency p50 | 0.0180 ms |
| Deterministic scorer latency p95 | 0.0549 ms |
| Deterministic scorer measured throughput | 39,614 calls/s |

Judge evaluation used concurrency six. Per-answer latency excludes queueing,
but includes retries and authentication. Measured cost uses configured prices
of $2.50/M input, $0.25/M cached input and $15.00/M output tokens.

Deterministic timing used the full saved dataset in one local process: one
warm-up pass, then five timed passes (**9,900 calls**). It excludes imports and
file loading. Throughput includes loop and timing overhead and is a local
measurement, not a deployment-level performance guarantee.

## Interpretation

The sample found **no evidence of scorer disagreements with this judge**,
including the enriched variation. There is no basis from this check to change
the final report's correctness verdicts.

The judge used the same model deployment as the agents and is not human ground
truth. Sampling can miss rare errors, and repeated answers for the same question
are correlated; zero observed errors does not establish zero population errors.

## Reproduce

```powershell
& .\.venv\Scripts\python.exe -m src.benchmark.judge --run "PostgreSQL=results\20261230-final-six-strategies" --per-stratum 20 --seed 42 --parallel 6
```

Saved artifacts include `judgments.jsonl` (all sampled verdicts, reasons, source
run IDs, token usage and latencies), `report.md`, `evaluation.json`,
`evaluation-provenance.json` (input hashes and non-sensitive settings), and
`local-scorer-performance.json`. Repeating the command selects the same sample,
but LLM verdicts and timings need not be identical.
