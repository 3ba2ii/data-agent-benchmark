# DbAgentBench-py (Python / PostgreSQL)

An experiment harness that measures how efficiently an **MCP tool backed by an
inner agent loop** reaches the *correct data in the correct database* under
different schema-access strategies. Built with Python and **PostgreSQL 17**.

| Id | Strategy | Description |
|---|---|---|
| a | `baseline` | One plain `query_sql_data` tool; the agent discovers the schema itself |
| b | `inspect-first` | `describe_data_source` returns a source's live catalog; queries against undescribed sources are rejected |
| c | `schema-rag` | `search_schema` searches embedded table descriptions across all sources; the index is cached in `.cache` |
| d | `full-schema` | The complete catalog of every source is embedded in the query tool description |
| e | `inspect-hints` | Inspect-first plus curated data-owner hints, coded values, conventions and cross-source keys |
| f | `schema-rag-enriched` | Schema RAG over source descriptions, table schemas, catalog hints and a business glossary |

Per question, the harness records model turns, input/cached/output/reasoning/
embedding tokens, database requests, tool calls, latency, correctness and cost.

## Architecture

```text
Benchmark runner (MCP client)
    -> stdio MCP server: ask_data(question)
        -> AgentRunner: Azure OpenAI tool-calling loop
            -> Strategy tools with per-question metrics
                -> QueryExecutor: read-only PostgreSQL queries as bench_reader
                    -> 15 databases across 7 PostgreSQL instances
```

| Module | Purpose |
|---|---|
| `src\config.py` | Shared settings, environment loading and connection strings |
| `src\metrics.py` | Per-question metrics and trace |
| `src\agent\` | Agent runner, Azure client/authentication, tools and strategy contracts |
| `src\strategies\` | Schema-access strategies, shared prompts and query tools |
| `src\database\` | Read-only queries, result rendering, catalog discovery and embedding index |
| `src\benchmark\` | Experiment runner/resume, questions, gold answers, scoring and LLM judge |
| `src\provisioning\` | Database creation, deterministic seeds, noise tables and warehouse ETL |
| `src\reporting\` | Run records, pricing, CSV/JSONL/Markdown reports and charts |
| `src\mcp_server.py` | Stdio MCP adapter exposing `ask_data` |

```text
DbAgentBench-py\
|-- src\                     # Python package; no nested package
|   |-- agent\
|   |-- strategies\
|   |-- database\
|   |-- benchmark\
|   |-- provisioning\
|   |-- reporting\
|   |-- config.py
|   |-- metrics.py
|   `-- mcp_server.py
|-- tests\                   # Offline regression and CLI/MCP smoke tests
|-- config\                  # Public benchmark defaults
|-- data\                    # Questions, gold answers and hints
|-- sql\                     # Schema and seed scripts
|-- docs\                    # Generated charts
|-- results\                 # Generated run artifacts
|-- .cache\                  # Generated embedding cache
|-- pyproject.toml
`-- docker-compose.yml
```

## Dataset

15 databases, approximately 45 million rows, generated deterministically in SQL.
The SHA-256-based `__rnd(n, salt)` helper produces repeatable pseudo-random values.

| PostgreSQL service | Host port | Databases |
|---|---:|---|
| pg-core | 15431 | accounts, app_analytics |
| pg-mobility | 15432 | trips, releases |
| pg-ops | 15433 | onboarding, support |
| pg-commerce | 15434 | billing, memberships |
| pg-analytics | 15435 | warehouse |
| pg-domains-a | 15436 | shop, logistics, bank |
| pg-domains-b | 15437 | people, clinic, social |

The marketplace databases cover accounts, ride-hailing, app analytics, releases,
identity verification, support, billing and memberships. The warehouse uses a
star schema, effective-dated dimensions and fiscal calendars, and can lag behind
operational data. Additional domains cover retail, logistics, banking, HR,
healthcare and social networks.

Each database includes decoys, stale caches, archives and staging tables.
Noise-table specifications live in `sql\<database>\distractors.json`.
Cross-database keys include `user_ref`, `biz_id`, `emp_no` and order identifiers.

There are **110 questions**: marketplace Q01-Q50 in `data\questions.json`, plus
10 questions per additional domain in `data\domains\*.questions.json`. Gold
queries use PostgreSQL SQL; computed answers live in `data\questions.gold.json`.

## Running

Run commands from the repository root. The package is named `src`; no
`PYTHONPATH` changes are needed.

```powershell
python -m venv .venv
$py = ".\.venv\Scripts\python.exe"
& $py -m pip install -e .
Copy-Item .env.example .env       # set your Azure endpoint and two strong passwords
docker compose up -d

& $py -m src.provisioning.seeder seed        # all databases; --force rebuilds them
& $py -m src.provisioning.seeder gold        # compute gold answers
& $py -m src.provisioning.seeder query trips "SELECT * FROM ops.st_lkp"
& $py -m src.benchmark.runner ping

# Run four strategies with parallelism 3, then full-schema serially in the same run.
& $py -m src.benchmark.runner --strategies baseline,inspect-first,schema-rag,inspect-hints --reps 3 --parallel 3
& $py -m src.benchmark.runner --resume "results\<run>" --strategies full-schema --reps 3 --parallel 1

# Resume or rerun selected executions; regenerate reports and charts.
& $py -m src.benchmark.runner --resume "results\<run>" --strategies baseline,inspect-first,schema-rag,full-schema,inspect-hints --redo errors --reps 3 --parallel 1
& $py -m src.benchmark.runner report "results\<run>"
& $py -m src.reporting.charts --run "PostgreSQL=results\<run>" --out "docs\charts"
& $py -m src.benchmark.judge --run "PostgreSQL=results\<run>"   # add --targeted for edge cases
& $py -m src.mcp_server --strategy baseline  # standalone stdio server
```

Replace `<run>` with the directory name printed by the runner. Seeder options
include `--only` for selected sources and `--ids` for selected gold questions.
Runner options include `--ids`, `--categories`, `--resume` and `--redo`;
redo selectors can be question IDs, `errors` or `strategy:<name>`.
Reports and charts can compare multiple PostgreSQL runs by accepting multiple
directories or repeated labeled `--run` arguments.

### Configuration

Keep sensitive settings in the ignored `.env` file or process environment:
`DBBENCH_LLM_ENDPOINT`, optional `DBBENCH_LLM_TENANT_ID`,
`DBBENCH_PG_PASSWORD` and `DBBENCH_READER_PASSWORD`. Process environment
variables take precedence over `.env`. The tracked JSON contains public
defaults; its endpoint is blank and tenant ID is null. Those two values are
loaded exclusively from the environment. Model calls require the endpoint and
Azure AD authentication; offline tests and report/chart commands do not.

Settings and dataset paths resolve from the repository root, or `DBBENCH_ROOT`.
Results are saved under `results\<timestamp>-<strategies>\` as `runs.jsonl`,
`runs.csv`, `traces.jsonl`, `report.md` and per-strategy server logs.

### Offline verification

```powershell
& $py -m unittest discover -s tests -v
```

The suite checks package imports, CLI commands, configuration isolation,
strategy behavior, scoring, reports, charts and MCP subprocess launches.
External model responses are mocked; PostgreSQL and Azure are not required.

### Enriched schema-RAG variation

`schema-rag-enriched` is a separate experiment, leaving plain `schema-rag`
unchanged. Its embedding corpus includes source descriptions, table schemas
with relevant hint lines, source-labeled chunks of `data\hints\*.md`, and
business vocabulary from `data\glossary.md`. Glossary entries are grounded in
catalog documentation, not benchmark questions or gold answers. Both hint and
glossary files are optional; source/table descriptions still work without them.

The cache key includes the full document content and embedding deployment, so
editing documentation builds a new index without overwriting the plain index.
Search results retain source and section context. There is no inspect-before-query
guard; the agent retrieves guidance and queries the data using the same tools
and metrics as plain schema-RAG.

Run only this variation:

```powershell
& $py -m src.benchmark.runner --strategies schema-rag-enriched --reps 3 --parallel 3
& $py -m src.benchmark.runner report "results\<enriched-run>"
& $py -m src.reporting.charts --run "Enriched PostgreSQL=results\<enriched-run>" --out "docs\enriched-charts"
```

This adds one-time embedding-index construction work; recorded per-question
costs include search-query embeddings but not index construction or warm-ups.

## Results (gpt-5.4, 2026-12-30)

**110 questions x 3 repetitions x 6 strategies = 1,980 executions**, with
zero infrastructure errors. The first five strategies use the finalized reference
run; enriched RAG uses its subsequent standalone run. This is a comparison across
two runs, not a new simultaneous six-strategy experiment. Parallelism was 3 except
for full-schema, which ran serially to reduce token-rate throttling.

| Strategy | Accuracy | Estimated run cost |
|---|---:|---:|
| baseline | 82.73% | $7.81 |
| inspect-first | 81.82% | $4.75 |
| schema-rag | 83.03% | $5.98 |
| full-schema | 70.91% | $5.35 |
| inspect-hints | 94.85% | $5.00 |
| schema-rag-enriched | 91.82% | $6.63 |

Estimated combined measured cost: **$35.51**. Unrecorded warm-ups, preflight
and one-time index construction are excluded. Reports re-price recorded tokens
using the current `Pricing` settings.

Combined records, traces and detailed six-strategy report:
`results\20261230-final-six-strategies\`.
Both source runs are preserved with their original run IDs and reports.

See the [final report](docs/final-report.md) for all six strategies, category
metrics, charts, bootstrap uncertainty, source-run provenance and the historical
run-to-run investigation. Enriched RAG improved accuracy by **8.79 percentage points**
versus plain schema-rag and reduced mean DB requests from **2.46 to 1.71**,
but used more measured tokens/cost.

### Charts

Generated from the combined six-strategy PostgreSQL records with `src.reporting.charts`.

```powershell
& $py -m src.benchmark.runner report "results\20261230-final-six-strategies"
& $py -m src.reporting.charts --run "PostgreSQL=results\20261230-final-six-strategies" --out "docs\charts"
```

![All metrics](docs/charts/overview.png)

| | |
|---|---|
| ![Accuracy](docs/charts/accuracy.png) | ![Accuracy vs cost](docs/charts/accuracy_vs_cost.png) |
| ![Turns](docs/charts/turns.png) | ![Tool calls](docs/charts/tool_calls.png) |
| ![DB requests](docs/charts/db_requests.png) | ![Latency](docs/charts/latency.png) |
| ![Tokens](docs/charts/tokens.png) | ![Accuracy by category](docs/charts/accuracy_by_category.png) |

![Cost](docs/charts/cost.png)

![Accuracy per question](docs/charts/accuracy_per_question.png)

### Scorer validation

`src.benchmark.judge` grades final answers against gold results without seeing
the deterministic scorer's verdict. It reports agreement, Cohen's kappa and
individual disagreements, sampled/population-weighted classification metrics,
judge latency and measured cost. Use its stratified sampling mode for a general
check, or `--targeted` for answers with many numbers, hedging or near-miss values.

The final six-strategy check sampled **237 answers** (up to 20 per strategy x
scorer-verdict stratum, seed 42). Judge agreement was **237/237**, with zero judge
errors and **$0.3081** measured judge cost. Precision, recall and F1 were 100% on
the evaluated sample; this is not a guarantee of perfect population scoring.
See the [scorer validation report](docs/scorer-validation-report.md).

```powershell
& $py -m src.benchmark.judge --run "PostgreSQL=results\20261230-final-six-strategies" --per-stratum 20 --seed 42 --parallel 6
```

### Findings

Inspect-hints achieved the highest accuracy. Data-owner notes help agents use
the correct coded values and pass keys between databases without silently
accepting truncated results. Hints describe flags and statuses; they should not
prescribe exclusions that the question does not request.

Schema access alone is not enough: agents still need to verify value domains,
choose authoritative tables and account for warehouse lag. Query results are
capped at 50 rows and 8,000 characters, so large cross-source key sets require
aggregation or chunking. Future variants could generate low-cardinality
value-domain hints automatically and support passing result sets between sources.

### Enriched schema-RAG standalone results

The isolated enriched run completed 330 executions with **91.82% accuracy**, zero remaining infrastructure errors, and **$6.63** estimated measured cost.

Accuracy change versus plain schema-rag in the final reference run: +8.79 percentage points. See the [standalone enriched report](docs/enriched-report.md) for metrics, uncertainty and artifacts.
