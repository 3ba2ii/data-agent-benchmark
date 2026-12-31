# Enriched schema-RAG benchmark report

Run: `20261230-174420-schema-rag-enriched`. Generated: 2026-12-30 17:55.
**330 unique executions: only schema-rag-enriched, 110 questions x 3 repetitions.**
Complete record/trace coverage; no infrastructure errors remain; inputs unchanged during this run.

## Variation

The embedding corpus contains table schemas with source descriptions, source-level catalog descriptions, chunked data-owner hints, and a curated business glossary. Optional documentation files are not required.
The glossary and enrichment are based on catalog documentation, not benchmark questions or gold answers.
Hints retain source/section labels and retrieval does not enforce an inspect-before-query guard. The original schema-rag strategy and its table-only index are unchanged.

## Results

| Strategy | Accuracy | Turns (mean) | Input tokens (mean) | Embedding query tokens (mean) | Tool calls (mean) | DB requests (mean) | Latency p50 (s) | Measured cost |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| schema-rag (prior final run) | 83.03% | 4.36 | 8,436 | 21.38 | 3.87 | 2.46 | 3.14 | $5.9847 |
| inspect-hints (prior final run) | 94.85% | 3.49 | 11,076 | 0.00 | 2.88 | 2.86 | 3.02 | $4.9982 |
| schema-rag-enriched | 91.82% | 3.73 | 11,022 | 23.38 | 3.32 | 1.71 | 3.28 | $6.6253 |

Enriched minus plain schema-rag accuracy: **+8.79 percentage points**.
Paired question-cluster bootstrap 95% interval: [+3.94, +14.24] percentage points.
The interval resamples 110 question clusters, preserving all three repetitions (4,000 draws, fixed analysis seed). Comparisons use separate runs, not simultaneous randomized trials; sampling, caching and service timing can differ.

## Artifacts and measurement

- Standard report, raw records/traces and input hashes: `results\20261230-174420-schema-rag-enriched\`.
- Standalone chart PNGs: `docs\enriched-charts\`.
- The five-strategy final report and its charts are preserved separately.
- Model, scorer, query limits and repetition count match the final reference run; parallelism is 3.
- Costs include recorded model and embedding-query tokens; preflight, warm-ups and one-time index construction are excluded.
- The enlarged corpus can increase index construction cost even if per-question query cost decreases.
- No reseeding, gold regeneration, or database writes were performed.
