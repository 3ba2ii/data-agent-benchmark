# DbAgentBench-py (Python / PostgreSQL)

Python port of [DbAgentBench](../DbAgentBench): an experiment harness that measures how efficiently an
**MCP tool backed by an inner agent loop** reaches the *correct data in the correct database* under different
schema-access strategies. This port runs the same dataset and questions on **PostgreSQL 17**; the .NET project runs them
on SQL Server.

| Id | Strategy | Description |
|----|----------|-------------|
| a | `baseline` | one plain `query_sql_data` tool; the agent figures out the schema itself |
| b | `inspect-first` | `describe_data_source` returns a source's full live catalog (1 metadata DB request); queries against undescribed sources are rejected |
| c | `schema-rag` | `search_schema` does semantic search (text-embedding-3-small) over one document per table across all sources; index built once and cached in `.cache/`, query embeddings counted as *embedding tokens* |
| d | `full-schema` | the complete catalog of every source is embedded in the `query_sql_data` tool description |
| e | `inspect-hints` | inspect-first plus curated data-catalog hints: `describe_data_source` also returns `data/hints/<source>.md` (tables to use/avoid, exact code values, conventions, cross-source keys) and the prompt adds guidance on coded values and passing key lists between sources |

Per question the harness records **turns** (model round-trips), **tokens** (input / cached / output / reasoning /
embedding), **DB requests**, **tool calls**, **latency** (LLM, DB, agent, end-to-end) and **correctness**.

## Architecture

```
runner (MCP client) ──stdio──► mcp_server: tool `ask_data(question)`      (mcp 2.x MCPServer)
                                   └─ AgentRunner (inner loop)            (dbagentbench/agent.py)
                                        AsyncAzureOpenAI gpt-5.4, parallel tool calls, per-turn usage metrics
                                        strategy tools (metered)          (dbagentbench/strategies.py)
                                            └ QueryExecutor (bench_reader, read-only transactions, psycopg 3)
                                                 ├ pg-core       :15431  accounts, app_analytics
                                                 ├ pg-mobility   :15432  trips, releases
                                                 ├ pg-ops        :15433  onboarding, support
                                                 ├ pg-commerce   :15434  billing, memberships
                                                 ├ pg-analytics  :15435  warehouse (COPY-streamed ETL from the others)
                                                 ├ pg-domains-a  :15436  shop, logistics, bank
                                                 └ pg-domains-b  :15437  people, clinic, social
```

| Module | Purpose |
|---|---|
| `config.py` | settings (`config/benchsettings.json` + `.env`), connection strings |
| `db.py` | read-only executor + result rendering |
| `metrics.py` | per-question metrics and trace |
| `schema.py` | `pg_catalog` reader, per-table rendering, embedding index |
| `agent.py` | Azure OpenAI tool loop |
| `strategies.py` | the four strategies (same prompts / tool descriptions as the .NET project, PostgreSQL wording) |
| `questions.py` | questions, gold answers, deterministic scorer |
| `seeder.py`, `distractors.py`, `warehouse_etl.py` | create + seed databases, noise tables, warehouse ETL |
| `mcp_server.py`, `runner.py`, `report.py` | MCP server, benchmark harness, CSV/JSONL/markdown output |

## Dataset

15 databases, ~45M rows, generated deterministically in SQL. `__rnd(n, salt)` is a SHA-256-based generator that is
bit-identical to the SQL Server version, so both projects hold the same data. Domains:

- **Ride-hailing / B2B marketplace (9 DBs)**: accounts (users, cities, business accounts), app_analytics, trips
  (legacy cryptic schema), releases, onboarding (KYC), support, billing (account hierarchy, effective-dated prices,
  FX, sales-rep hierarchy), memberships (JSON perks, EAV, coverage windows), warehouse (star schema, SCD2, fiscal
  calendar, lags operational data).
- **Extra domains (6 DBs)**: shop (e-commerce), logistics, bank, people (HR), clinic (healthcare), social.

Each database has decoys (stale caches, backups, archives, staging), noise tables (`sql/<db>/distractors.json`), and
cross-database keys (`user_ref`, `biz_id`, `emp_no`, shop order ids, ...).

Questions: `data/questions.json` (marketplace, Q01–Q50) + `data/domains/*.questions.json` (10 per extra domain).
Gold SQL is PostgreSQL; the question text is identical to the .NET project.

## Running

```powershell
python -m venv .venv; .\.venv\Scripts\pip install openai azure-identity aiohttp "psycopg[binary]" mcp numpy matplotlib
copy .env.example .env            # set two strong passwords (local containers only)
docker compose up -d

$py = ".\.venv\Scripts\python"
& $py -m dbagentbench.seeder seed            # all 15 DBs (idempotent; --force, --only src1,src2)
& $py -m dbagentbench.seeder gold            # gold answers -> data/questions.gold.json
& $py -m dbagentbench.seeder query trips "SELECT * FROM ops.st_lkp"
& $py -m dbagentbench.runner ping
& $py -m dbagentbench.runner --strategies baseline,inspect-first,schema-rag,full-schema --reps 3 --parallel 3
& $py -m dbagentbench.runner --resume results/<run> --redo Q07,errors,strategy:full-schema   # continue / redo questions, failed executions or a strategy
& $py -m dbagentbench.runner report results/<run1> results/<run2>
& $py -m dbagentbench.charts --run ".NET / SQL Server=../DbAgentBench/results/<run>" --run "Python / PostgreSQL=results/<run>"   # -> docs/charts/*.png
& $py -m dbagentbench.judge --run ".NET / SQL Server=../DbAgentBench/results/<run>" --run "Python / PostgreSQL=results/<run>" [--targeted]   # LLM judge vs scorer
```

Results land in `results/<timestamp>-<strategies>/` (`runs.jsonl`, `runs.csv`, `traces.jsonl`, `report.md`,
`server-<strategy>.log`).

## Results (gpt-5.4, 110 questions x 3 reps x 5 strategies per stack, 2026-12-28)

Means per question (one `ask_data` call). Baseline, inspect-first, schema-rag and inspect-hints ran with `--parallel 3`;
full-schema ran with `--parallel 1` because its ~29k-token prompts hit the deployment's tokens-per-minute limit
(HTTP 429 retries inflate latency). Throttled/timed-out executions were rerun with `--redo errors`; both runs
finished with 0 errors. "Input tokens" includes cached prompt tokens; "of which cached" is the prompt-cache hit share.

| Stack | Strategy | Accuracy | Turns | Input tokens | of which cached | Output tokens | Tool calls | DB requests | Latency p50 (s) | Cost / question | Cost / 1,000 questions | Cost / correct answer |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| .NET / SQL Server | baseline | 88.5% | 6.4 | 11,874 | 50% | 655 | 6.7 | 6.7 | 5.6 | $0.0262 | $26.23 | $0.0296 |
| .NET / SQL Server | inspect-first | 84.8% | 4.0 | 9,714 | 65% | 434 | 3.4 | 3.4 | 2.9 | $0.0166 | $16.63 | $0.0196 |
| .NET / SQL Server | schema-rag | 83.3% | 4.1 | 8,385 | 51% | 459 | 3.8 | 2.3 | 3.3 | $0.0182 | $18.18 | $0.0218 |
| .NET / SQL Server | full-schema | 80.0% | 2.6 | 38,918 | 98% | 311 | 1.9 | 1.9 | 6.9 | $0.0161 | $16.08 | $0.0201 |
| .NET / SQL Server | inspect-hints | 95.2% | 3.5 | 12,543 | 63% | 478 | 3.0 | 3.0 | 2.9 | $0.0208 | $20.83 | $0.0219 |
| Python / PostgreSQL | baseline | 80.3% | 6.9 | 10,876 | 51% | 716 | 7.4 | 7.4 | 6.6 | $0.0254 | $25.41 | $0.0316 |
| Python / PostgreSQL | inspect-first | 78.5% | 4.0 | 8,937 | 64% | 385 | 3.5 | 3.4 | 3.1 | $0.0153 | $15.31 | $0.0195 |
| Python / PostgreSQL | schema-rag | 82.4% | 4.4 | 8,469 | 47% | 481 | 3.9 | 2.4 | 3.3 | $0.0194 | $19.43 | $0.0236 |
| Python / PostgreSQL | full-schema | 73.3% | 3.0 | 42,872 | 99% | 404 | 2.5 | 2.2 | 7.0 | $0.0182 | $18.16 | $0.0248 |
| Python / PostgreSQL | inspect-hints | 93.6% | 3.5 | 11,181 | 67% | 346 | 2.9 | 2.9 | 2.9 | $0.0162 | $16.20 | $0.0173 |

| Stack | Strategy | Uncached input $ | Cached input $ | Output $ | Output share of cost |
|---|---|---|---|---|---|
| .NET / SQL Server | baseline | $0.0149 | $0.0015 | $0.0098 | 37% |
| .NET / SQL Server | inspect-first | $0.0085 | $0.0016 | $0.0065 | 39% |
| .NET / SQL Server | schema-rag | $0.0102 | $0.0011 | $0.0069 | 38% |
| .NET / SQL Server | full-schema | $0.0019 | $0.0095 | $0.0047 | 29% |
| .NET / SQL Server | inspect-hints | $0.0117 | $0.0020 | $0.0072 | 34% |
| Python / PostgreSQL | baseline | $0.0133 | $0.0014 | $0.0107 | 42% |
| Python / PostgreSQL | inspect-first | $0.0081 | $0.0014 | $0.0058 | 38% |
| Python / PostgreSQL | schema-rag | $0.0112 | $0.0010 | $0.0072 | 37% |
| Python / PostgreSQL | full-schema | $0.0015 | $0.0106 | $0.0061 | 33% |
| Python / PostgreSQL | inspect-hints | $0.0091 | $0.0019 | $0.0052 | 32% |

| Category | .NET baseline | .NET inspect-first | .NET schema-rag | .NET full-schema | .NET inspect-hints | Python baseline | Python inspect-first | Python schema-rag | Python full-schema | Python inspect-hints |
|---|---|---|---|---|---|---|---|---|---|---|
| complex-sql | 84% | 93% | 87% | 87% | 93% | 84% | 84% | 89% | 78% | 93% |
| cross-db | 62% | 72% | 71% | 67% | 86% | 59% | 62% | 67% | 64% | 83% |
| join | 93% | 93% | 93% | 95% | 95% | 85% | 83% | 87% | 83% | 95% |
| semi-structured | 96% | 67% | 70% | 59% | 100% | 78% | 78% | 70% | 44% | 100% |
| single-table | 100% | 85% | 83% | 83% | 100% | 87% | 78% | 82% | 82% | 95% |
| trap | 100% | 89% | 88% | 79% | 100% | 88% | 84% | 95% | 72% | 100% |
| warehouse | 100% | 100% | 100% | 92% | 100% | 100% | 100% | 100% | 92% | 100% |

Cost estimate uses gpt-5.4 list prices per 1M tokens: $2.50 input, $0.25 cached input, $15.00 output (text-embedding-3-small $0.02); the one-time schema-rag index build is not included. Reports recompute cost from token counts, so changing `Pricing` in `config/benchsettings.json` and running `report` re-prices a run.

### Charts

Generated with `python -m dbagentbench.charts` (Python project) from both runs; regenerate after new runs (see Running).

![All metrics](docs/charts/overview.png)

| | |
|---|---|
| ![Accuracy](docs/charts/accuracy.png) | ![Accuracy vs cost](docs/charts/accuracy_vs_cost.png) |
| ![Turns](docs/charts/turns.png) | ![Tool calls](docs/charts/tool_calls.png) |
| ![DB requests](docs/charts/db_requests.png) | ![Latency](docs/charts/latency.png) |
| ![Tokens](docs/charts/tokens.png) | ![Accuracy by category](docs/charts/accuracy_by_category.png) |

![Cost](docs/charts/cost.png)

Accuracy per question (correct / 3 reps for every question, strategy and stack):

![Accuracy per question](docs/charts/accuracy_per_question.png)

### Scorer validation (LLM judge)

`python -m dbagentbench.judge` asks gpt-5.4 to grade final answers against the gold result *without* seeing the
scorer's verdict, then reports agreement (Cohen's kappa) and lists every disagreement.

| Check | Answers judged | Agreement | Cohen's kappa | Judge cost |
|---|---|---|---|---|
| Random sample: up to 20 correct + 20 incorrect per stack x strategy | 396 | 396/396 (100%) | 1.000 | ~$0.51 |
| Targeted edge cases: passes with >= 4 numbers or hedging words, non-error fails that are partially right or within 5% of a gold number | 504 | 497/504 (98.6%) | 0.957 | ~$0.68 |

The 7 targeted disagreements, reviewed by hand:

- 6 times the judge was wrong. ECM04 (x3) gives exactly WH-NJ1 / 978,535 and notes that it is the latest snapshot
  before the requested date. ECM07 and Q31 (x2) are $0.16 and $13 off on $87M and $220M totals, which is inside the
  0.01% tolerance those money questions allow for FX/rounding order. The judge ignored the tolerance.
- 1 is a real scorer false positive. A schema-rag Q06 answer committed to the wrong count (7,639,900) and quoted
  the correct one (141,348) as "incomplete", so the gold number appeared in the text.

So the scorer was wrong once in 900 judged answers, and that one run moves .NET schema-rag accuracy by 0.3 points
(83.3% -> 83.0%). Accuracy figures above are left as scored.

Findings:

- **Hints win (inspect-hints, 93.6-95.2%)**: inspect-first plus ~750 tokens of data-owner notes per described source is the
  most accurate strategy on both stacks, with inspect-first's turn count (3.5), ~3 DB requests and p50 latency (~2.9s),
  at $0.016-0.021 per question (baseline: ~$0.025). It is 100% on trap and semi-structured questions and lifts cross-db questions to 83-86%:
  documented value domains stop the "guess the code, get 0" failure, and the key-passing guidance (STRING_AGG, chunk,
  never continue with a truncated list) fixes most of the 50-row truncation failures. The hint files (`data/hints/`)
  were written by agents from the schema, seed and live data without seeing the questions.
- **Hints must describe, not prescribe**: the first version of the hints told the agent to *exclude* test accounts,
  cancelled/refunded orders, deleted rows, etc. That dropped .NET accuracy to 87.3% (ecommerce questions fell from 3/3
  to 0/3) because the questions state their own filters. Rewriting those lines to describe what each flag means, plus a
  prompt line to apply exclusions only when asked, produced the results above.
- **Turns / tool calls / DB requests**: full-schema needs the fewest (~2.6-3 turns, ~2 DB requests), schema-rag and
  inspect-first ~4 turns, the baseline ~6.5-7 turns with ~7 DB requests (it discovers the schema with queries).
- **Tokens and cost**: the baseline is the most expensive (~$0.025 per question) because of its extra turns.
  inspect-first and full-schema are the cheapest per question (~$0.015-0.018): full-schema sends ~40k input tokens,
  but 98-99% of them are prompt-cache hits at a tenth of the price. Output tokens are only ~4% of all tokens but
  30-40% of the cost. Per *correct* answer, inspect-hints is the cheapest on PostgreSQL ($0.0173) and close to the
  cheapest on SQL Server ($0.0219 vs $0.0196 for inspect-first). Schema-rag's query embeddings cost <$0.000001.
- **Latency**: inspect-first and schema-rag are fastest (p50 ~3s). Full-schema is slowest (p50 ~7s) despite the
  fewest turns: every turn prefills the 278-table catalog.
- **Accuracy without hints**: none of inspect-first, schema-rag or full-schema beats the baseline everywhere. They skip looking at the data and
  guess encoded values (e.g. `enc_class = 'TEL'` instead of `'VR'`, `'completed'` instead of `'Completed'`),
  then accept an empty or zero result. This hurts single-table, trap and semi-structured questions most; full-schema
  is hit hardest (73-80%). The baseline samples rows first, so it learns the value domains.
- **Cross-db questions are the hardest category** (59-72% without hints, 83-86% with hints). The dominant failure is handing a
  large key set from one database to another: the query tool returns at most 50 rows, and agents pass the truncated
  list on instead of aggregating it (`STRING_AGG`). BNK09 and HRM10 were never answered correctly by any strategy (0/30 each); ECM10 went from 3/24 without hints to 5/6 with hints.
  HRM10 needs ~1,500 employee numbers moved between databases, which exceeds even the 8,000-character result cap,
  so it only succeeds if the agent chunks the transfer.
- **Engine**: on PostgreSQL, unqualified table names resolve to `public`, so the baseline often guesses a correct
  query in one shot. Accuracy is lower on PostgreSQL for baseline/inspect-first/full-schema and similar for
  schema-rag.

Likely next variants: generate the value-domain part of the hints automatically (low-cardinality columns), and give
the agent a way to pass result sets between sources without the 50-row limit (HRM10 still needs ~1,500 keys).
