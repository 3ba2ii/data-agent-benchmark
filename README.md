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

## Results (gpt-5.4, 2026-12-30)

**110 questions x 3 repetitions x 5 strategies = 1,650 executions**, with
zero remaining infrastructure errors. Parallelism was 3 except for full-schema,
which ran serially to reduce token-rate throttling.

| Strategy | Accuracy | Estimated run cost |
|---|---:|---:|
| baseline | 85.15% | $8.32 |
| inspect-first | 78.18% | $4.89 |
| schema-rag | 83.64% | $5.89 |
| full-schema | 73.94% | $5.64 |
| inspect-hints | **95.15%** | $5.89 |

Estimated total cost: **$30.63**, based on recorded tokens and configured prices.
Prices per million tokens are $2.50 input, $0.25 cached input, $15.00 output and
$0.02 embedding. One-time index construction and unrecorded warm-up calls are
not included. Changing `Pricing` and regenerating a report re-prices saved runs.

The latest results are in
`results\20261230-113353-baseline+inspect-first+schema-rag+full-schema+inspect-hints\`.

### Charts

Generated from the latest PostgreSQL run with `src.reporting.charts`.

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
individual disagreements. Use its stratified sampling mode for a general check,
or `--targeted` for answers with many numbers, hedging or near-miss values.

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
