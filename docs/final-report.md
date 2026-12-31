# Final PostgreSQL benchmark report

Updated: 2026-12-30. Model deployment: `gpt-5.4`.
Combined comparison: `20261230-final-six-strategies`.

**1,980 unique executions: 110 questions x 3 repetitions x 6 strategies.**
All expected records, CSV rows and matching traces are present; no infrastructure errors remain.
The first five strategies come from the final reference run
`20261230-161056-baseline+inspect-first+schema-rag+full-schema+inspect-hints` (1,650 executions).
The enriched strategy comes from the subsequent standalone run
`20261230-174420-schema-rag-enriched` (330 executions).
This is a report-only combination, not a new simultaneous six-strategy experiment.
Both source runs and the earlier runs are preserved; results were not selected for their accuracy.

## Final comparison: all six strategies

| Strategy | Accuracy | Question-bootstrap 95% interval | Turns (mean) | Tokens (mean) | Tool calls (mean) | DB requests (mean) | Latency p50 (s) | Estimated cost |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| baseline | 82.73% | 76.67%-88.48% | 6.87 | 11,212 | 7.42 | 7.40 | 5.90 | $7.8059 |
| inspect-first | 81.82% | 75.15%-88.18% | 4.08 | 9,490 | 3.52 | 3.51 | 2.65 | $4.7536 |
| schema-rag | 83.03% | 76.67%-88.79% | 4.36 | 8,948 | 3.87 | 2.46 | 3.14 | $5.9847 |
| full-schema | 70.91% | 63.03%-79.09% | 2.93 | 41,160 | 2.26 | 1.90 | 6.94 | $5.3456 |
| inspect-hints | 94.85% | 90.61%-98.18% | 3.49 | 11,469 | 2.88 | 2.86 | 3.02 | $4.9982 |
| schema-rag-enriched | 91.82% | 87.27%-95.76% | 3.73 | 11,446 | 3.32 | 1.71 | 3.28 | $6.6253 |

Estimated combined measured cost: **$35.5133** ($28.8880 for the reference run plus $6.6253 for enriched).
Costs use recorded input, cached input, output and embedding-query tokens at the current configured prices.
Preflight, unrecorded server warm-ups and one-time index construction are excluded.

### Enriched retrieval versus plain schema-RAG

The enriched index contains **388 documents**: 280 table schemas with source descriptions
and relevant hint lines, 15 source descriptions, 76 source-labeled hint chunks and 17
business-glossary chunks. Documentation is grounded in the catalog, not benchmark
questions or gold answers. Plain schema-rag retains its original table-only index.

| Metric | Plain schema-rag | schema-rag-enriched |
|---|---:|---:|
| Accuracy | 83.03% | 91.82% |
| Mean turns | 4.36 | 3.73 |
| Mean DB requests | 2.46 | 1.71 |
| Mean tool calls | 3.87 | 3.32 |
| Mean total tokens | 8,948 | 11,446 |
| Latency p50 | 3.14 s | 3.28 s |
| Measured cost for 330 executions | $5.9847 | $6.6253 |

Accuracy difference: **+8.79 percentage points**; paired question-cluster bootstrap
95% interval: **[+3.94, +14.24] percentage points**. The interval resamples the same
110 question clusters, preserving all three repetitions, using 4,000 samples and
a fixed analysis seed.

Enriched retrieval improves observed accuracy and reduces database requests and
turns, but increases measured tokens/cost and does not reduce median latency.
Inspect-hints remains the highest-accuracy strategy at **94.85%**, while enriched
RAG has the fewest mean database requests at **1.71**. These are separate-run
comparisons, not simultaneous randomized trials; sampling, caching and service
timing can differ. Index construction costs are excluded for both RAG variants.

### Accuracy by category

| Category | baseline | inspect-first | schema-rag | full-schema | inspect-hints | schema-rag-enriched |
|---|---:|---:|---:|---:|---:|---:|
| complex-sql | 84.44% | 88.89% | 86.67% | 80.00% | 93.33% | 86.67% |
| cross-db | 66.67% | 69.57% | 65.22% | 53.62% | 86.96% | 75.36% |
| join | 85.00% | 88.33% | 93.33% | 86.67% | 96.67% | 96.67% |
| semi-structured | 85.19% | 66.67% | 74.07% | 37.04% | 100.00% | 100.00% |
| single-table | 93.33% | 83.33% | 86.67% | 80.00% | 95.00% | 98.33% |
| trap | 82.46% | 85.96% | 87.72% | 68.42% | 100.00% | 98.25% |
| warehouse | 100.00% | 100.00% | 100.00% | 100.00% | 100.00% | 100.00% |

### Six-strategy charts

Generated from the combined records; the source run IDs are retained in those records.

![Six-strategy overview](charts/overview.png)

| | |
|---|---|
| ![Accuracy](charts/accuracy.png) | ![Accuracy vs cost](charts/accuracy_vs_cost.png) |
| ![Turns](charts/turns.png) | ![Tool calls](charts/tool_calls.png) |
| ![Database requests](charts/db_requests.png) | ![Latency](charts/latency.png) |
| ![Tokens](charts/tokens.png) | ![Accuracy by category](charts/accuracy_by_category.png) |

![Cost](charts/cost.png)

![Accuracy per question](charts/accuracy_per_question.png)

## LLM-as-judge scorer validation

A blind, seed-42 stratified sample of **237 answers** covered all six strategies
and both scorer verdicts (up to 20 per stratum). The judge agreed with **237/237**
deterministic verdicts: raw and population-weighted agreement, precision, recall
and F1 were **100.00%**, with Cohen's kappa **1.000** and zero judge errors.

Measured judge cost was **$0.3081**, separate from the benchmark's $35.5133 cost.
Judge latency was **0.63 s p50 / 0.83 s p95**. Local deterministic scoring averaged
**0.0245 ms per answer** across five timed passes of the full dataset.

These are sample-based agreement measurements against an LLM reference, not
human ground truth or a guarantee of perfect scoring across all 1,980 answers.
The original benchmark scores are unchanged. See the
[scorer validation report](scorer-validation-report.md) for sampling, confusion
matrix, per-strategy coverage, cost, timing and reproducibility.

## Comparison with the two earlier runs

This historical comparison covers the original five strategies only. Enriched
RAG was not run in Runs A or B, so no historical or pooled values are inferred for it.

- Run A: `20261228-012005-baseline+inspect-first+schema-rag`.
- Run B: `20261230-113353-baseline+inspect-first+schema-rag+full-schema+inspect-hints`.
- Final: `20261230-161056-baseline+inspect-first+schema-rag+full-schema+inspect-hints`.

| Strategy | Run A | Run B | Final | Final minus B (pp) | Paired question-bootstrap 95% interval (pp) | Pooled three-run accuracy |
|---|---:|---:|---:|---:|---:|---:|
| baseline | 80.30% | 85.15% | 82.73% | -2.42 | [-6.67, +1.82] | 82.73% |
| inspect-first | 78.48% | 78.18% | 81.82% | +3.64 | [+0.30, +6.97] | 79.49% |
| schema-rag | 82.42% | 83.64% | 83.03% | -0.61 | [-3.94, +3.03] | 83.03% |
| full-schema | 73.33% | 73.94% | 70.91% | -3.03 | [-6.97, +0.61] | 72.73% |
| inspect-hints | 93.64% | 95.15% | 94.85% | -0.30 | [-1.21, +0.61] | 94.55% |

Intervals resample the 110 questions as clusters, retaining all three repetitions per question (4,000 bootstrap samples, fixed analysis seed). Difference intervals use paired question clusters.
These intervals summarize variation across benchmark questions, not independent model trials. The three repetitions of one question are not treated as three independent questions.
Pooled accuracy is descriptive (990 executions per strategy); it does not replace the final-run estimate.

## Investigation of the discrepancy

- Rescoring all 3,300 answers in Runs A and B with the current gold answers and scorer reproduces every saved correctness verdict. The reported accuracy difference is therefore not a mismatch in scoring those saved answers.
- The agent does not send an explicit sampling seed or sampling controls. Fresh model calls can produce different SQL, tool sequences and final answers; identical settings are not a guarantee of identical outputs.
- Token counts depend on the generated tool-call trajectory and tool results. Cached-token counts additionally depend on service-side prompt caching; latency depends on database/service timing, concurrency and throttling.
- `DB errors` counts failed SQL requests inside the agent loop, including errors the agent recovers from. It is distinct from the final record's infrastructure `error` field. Nonzero average DB errors can coexist with zero infrastructure failures.
- Reference-run source/input hashes and catalog structure were captured before and after the run and are unchanged. The standalone enriched run also verified unchanged source/data/SQL inputs. Database queries were read-only; no reseeding or gold regeneration occurred.
- The earlier runs do not have equivalent input/backend-version manifests. This comparison cannot rule out historical deployment, database or configuration changes or attribute all variation exclusively to model sampling.

### Question-level changes versus Run B

Counts below are correct repetitions out of three; these identify concrete changed outcomes without averaging them away.

| Strategy | Question | Run B correct reps | Final correct reps |
|---|---|---:|---:|
| baseline | BNK05 | 3/3 | 1/3 |
| baseline | ECM05 | 3/3 | 1/3 |
| baseline | ECM10 | 2/3 | 0/3 |
| baseline | HLT05 | 3/3 | 1/3 |
| baseline | HLT10 | 0/3 | 2/3 |
| baseline | HRM05 | 3/3 | 1/3 |
| baseline | Q50 | 1/3 | 3/3 |
| baseline | BNK04 | 1/3 | 0/3 |
| baseline | BNK10 | 2/3 | 3/3 |
| baseline | ECM07 | 0/3 | 1/3 |
| inspect-first | BNK02 | 1/3 | 3/3 |
| inspect-first | ECM07 | 0/3 | 2/3 |
| inspect-first | Q35 | 0/3 | 2/3 |
| inspect-first | Q42 | 2/3 | 0/3 |
| inspect-first | BNK04 | 1/3 | 0/3 |
| inspect-first | BNK07 | 2/3 | 3/3 |
| inspect-first | ECM04 | 2/3 | 3/3 |
| inspect-first | ECM05 | 1/3 | 0/3 |
| inspect-first | ECM06 | 3/3 | 2/3 |
| inspect-first | ECM08 | 2/3 | 3/3 |
| schema-rag | ECM02 | 1/3 | 3/3 |
| schema-rag | ECM03 | 1/3 | 3/3 |
| schema-rag | Q31 | 3/3 | 1/3 |
| schema-rag | SOC08 | 3/3 | 1/3 |
| schema-rag | BNK02 | 0/3 | 1/3 |
| schema-rag | BNK05 | 1/3 | 2/3 |
| schema-rag | BNK08 | 3/3 | 2/3 |
| schema-rag | ECM07 | 2/3 | 1/3 |
| schema-rag | ECM10 | 1/3 | 0/3 |
| schema-rag | HLT09 | 1/3 | 0/3 |
| full-schema | ECM03 | 0/3 | 3/3 |
| full-schema | LGX10 | 3/3 | 0/3 |
| full-schema | BNK06 | 3/3 | 1/3 |
| full-schema | Q29 | 1/3 | 3/3 |
| full-schema | Q38 | 3/3 | 1/3 |
| full-schema | BNK04 | 1/3 | 2/3 |
| full-schema | BNK05 | 2/3 | 1/3 |
| full-schema | BNK08 | 1/3 | 0/3 |
| full-schema | ECM04 | 2/3 | 1/3 |
| full-schema | ECM06 | 0/3 | 1/3 |
| inspect-hints | BNK04 | 0/3 | 1/3 |
| inspect-hints | HLT09 | 3/3 | 2/3 |
| inspect-hints | HRM10 | 1/3 | 0/3 |

Number of questions with changed correct-repetition counts: baseline: 29, inspect-first: 20, schema-rag: 20, full-schema: 17, inspect-hints: 3.
The table shows up to 10 of the largest changes per strategy; raw records contain all answers.

## Reproduction and artifacts

- Three repetitions; all 110 questions; maximum 25 agent iterations; 50-row / 8,000-character query-result limits.
- Parallelism 3 for baseline, inspect-first, schema-rag and inspect-hints; parallelism 1 for full-schema.
- Enriched RAG ran separately with parallelism 3, the same model, 110 questions, three repetitions, query limits and scorer.
- Only infrastructure-error records are retried, serially, up to three retry passes. Incorrect answers without infrastructure errors are retained.
- Fresh-run retry passes: 0.
- Public settings, package versions and source/data/SQL SHA-256 hashes: `results\20261230-161056-baseline+inspect-first+schema-rag+full-schema+inspect-hints\manifest.json`.
- Catalog structure: 280 tables/views; its SHA-256 fingerprint is unchanged.
- Raw data and standard per-run report: `results\20261230-161056-baseline+inspect-first+schema-rag+full-schema+inspect-hints\`.
- Standalone enriched raw data, input hashes and report: `results\20261230-174420-schema-rag-enriched\`.
- Combined records, matching traces, CSV, detailed six-strategy report and provenance hashes: `results\20261230-final-six-strategies\`.
- The combined `report.md` contains all six strategies' token/cost breakdowns, per-category and per-question metrics, and failures.
- Final chart PNGs: `docs\charts\`; README results and charts use all six strategies.
- The standalone [enriched report](enriched-report.md) and `docs\enriched-charts\` remain available.
- No sensitive endpoint, tenant ID, credentials or environment values are stored in the manifest.
