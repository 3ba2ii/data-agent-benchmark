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
python -m venv .venv; .\.venv\Scripts\pip install openai azure-identity aiohttp "psycopg[binary]" mcp numpy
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
```

Results land in `results/<timestamp>-<strategies>/` (`runs.jsonl`, `runs.csv`, `traces.jsonl`, `report.md`,
`server-<strategy>.log`).

## Results (gpt-5.4, 110 questions x 3 reps x 5 strategies per stack, 2026-12-28)

Means per question (one `ask_data` call). Baseline, inspect-first, schema-rag and inspect-hints ran with `--parallel 3`;
full-schema ran with `--parallel 1` because its ~29k-token prompts hit the deployment's tokens-per-minute limit
(HTTP 429 retries inflate latency). Throttled/timed-out executions were rerun with `--redo errors`; both runs
finished with 0 errors. "Uncached input" = input - cached input.

| Stack | Strategy | Runs | Accuracy | Turns | Total tokens | Uncached input | Tool calls | DB requests | Latency p50 (s) | Latency mean (s) | Tokens / correct |
|---|---|---|---|---|---|---|---|---|---|---|---|
| .NET / SQL Server | baseline | 330 | 88.5% | 6.4 | 12,529 | 5,972 | 6.7 | 6.7 | 5.6 | 7.6 | 14,159 |
| .NET / SQL Server | inspect-first | 330 | 84.8% | 4.0 | 10,148 | 3,417 | 3.4 | 3.4 | 2.9 | 5.4 | 11,960 |
| .NET / SQL Server | schema-rag | 330 | 83.3% | 4.1 | 8,845 | 4,086 | 3.8 | 2.3 | 3.3 | 5.9 | 10,613 |
| .NET / SQL Server | full-schema | 330 | 80.0% | 2.6 | 39,229 | 752 | 1.9 | 1.9 | 6.9 | 7.6 | 49,036 |
| .NET / SQL Server | inspect-hints | 330 | 95.2% | 3.5 | 13,021 | 4,682 | 3.0 | 3.0 | 2.9 | 7.0 | 13,684 |
| Python / PostgreSQL | baseline | 330 | 80.3% | 6.9 | 11,592 | 5,315 | 7.4 | 7.4 | 6.6 | 8.1 | 14,435 |
| Python / PostgreSQL | inspect-first | 330 | 78.5% | 4.0 | 9,322 | 3,245 | 3.5 | 3.4 | 3.1 | 4.8 | 11,878 |
| Python / PostgreSQL | schema-rag | 330 | 82.4% | 4.4 | 8,950 | 4,488 | 3.9 | 2.4 | 3.3 | 5.5 | 10,858 |
| Python / PostgreSQL | full-schema | 330 | 73.3% | 3.0 | 43,276 | 611 | 2.5 | 2.2 | 7.0 | 8.2 | 59,013 |
| Python / PostgreSQL | inspect-hints | 330 | 93.6% | 3.5 | 11,527 | 3,651 | 2.9 | 2.9 | 2.9 | 6.2 | 12,310 |

| Category | .NET baseline | .NET inspect-first | .NET schema-rag | .NET full-schema | .NET inspect-hints | Python baseline | Python inspect-first | Python schema-rag | Python full-schema | Python inspect-hints |
|---|---|---|---|---|---|---|---|---|---|---|
| complex-sql | 84% | 93% | 87% | 87% | 93% | 84% | 84% | 89% | 78% | 93% |
| cross-db | 62% | 72% | 71% | 67% | 86% | 59% | 62% | 67% | 64% | 83% |
| join | 93% | 93% | 93% | 95% | 95% | 85% | 83% | 87% | 83% | 95% |
| semi-structured | 96% | 67% | 70% | 59% | 100% | 78% | 78% | 70% | 44% | 100% |
| single-table | 100% | 85% | 83% | 83% | 100% | 87% | 78% | 82% | 82% | 95% |
| trap | 100% | 89% | 88% | 79% | 100% | 88% | 84% | 95% | 72% | 100% |
| warehouse | 100% | 100% | 100% | 92% | 100% | 100% | 100% | 100% | 92% | 100% |

Findings:

- **Hints win (inspect-hints, 93.6-95.2%)**: inspect-first plus ~750 tokens of data-owner notes per described source is the
  most accurate strategy on both stacks, with inspect-first's turn count (3.5), ~3 DB requests and p50 latency (~2.9s),
  at roughly baseline token cost. It is 100% on trap and semi-structured questions and lifts cross-db questions to 83-86%:
  documented value domains stop the "guess the code, get 0" failure, and the key-passing guidance (STRING_AGG, chunk,
  never continue with a truncated list) fixes most of the 50-row truncation failures. The hint files (`data/hints/`)
  were written by agents from the schema, seed and live data without seeing the questions.
- **Hints must describe, not prescribe**: the first version of the hints told the agent to *exclude* test accounts,
  cancelled/refunded orders, deleted rows, etc. That dropped .NET accuracy to 87.3% (ecommerce questions fell from 3/3
  to 0/3) because the questions state their own filters. Rewriting those lines to describe what each flag means, plus a
  prompt line to apply exclusions only when asked, produced the results above.
- **Turns / tool calls / DB requests**: full-schema needs the fewest (~2.6-3 turns, ~2 DB requests), schema-rag and
  inspect-first ~4 turns, the baseline ~6.5-7 turns with ~7 DB requests (it discovers the schema with queries).
- **Tokens**: schema-rag is the cheapest in total tokens (~8.9k) and tokens per correct answer (~10.7k).
  Full-schema sends ~39-43k tokens per question, but ~97% of it is prompt-cache hits, so its *uncached* input is the
  lowest; whether it is cheapest in dollars depends on the cached-token discount.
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
