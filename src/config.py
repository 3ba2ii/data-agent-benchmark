"""Settings (config/benchsettings.json + .env) and PostgreSQL connection strings."""
from __future__ import annotations

import json
import os
from dataclasses import dataclass, field
from pathlib import Path

READER_LOGIN = "bench_reader"


@dataclass
class LlmSettings:
    endpoint: str = ""
    chat_deployment: str = "gpt-5.4"
    embedding_deployment: str = "text-embedding-3-small"
    api_version: str = "2025-04-01-preview"
    tenant_id: str | None = None
    max_iterations: int = 25
    network_timeout_seconds: int = 180


@dataclass
class PricingSettings:
    input_per_million: float | None = None
    cached_input_per_million: float | None = None
    output_per_million: float | None = None
    embedding_per_million: float | None = None


@dataclass
class AgentSettings:
    max_rows_returned: int = 50
    max_result_chars: int = 8000
    query_timeout_seconds: int = 60


@dataclass
class ServerSettings:
    id: str
    host: str
    port: int


@dataclass
class DataSourceSettings:
    id: str
    server: str
    database: str
    description: str


@dataclass
class BenchSettings:
    llm: LlmSettings
    pricing: PricingSettings
    agent: AgentSettings
    servers: list[ServerSettings]
    data_sources: list[DataSourceSettings]
    root: Path = field(default_factory=Path)

    @property
    def admin_password(self) -> str:
        return require_env("DBBENCH_PG_PASSWORD")

    @property
    def reader_password(self) -> str:
        return require_env("DBBENCH_READER_PASSWORD")

    def get_source(self, source_id: str) -> DataSourceSettings:
        for s in self.data_sources:
            if s.id.lower() == source_id.lower():
                return s
        raise KeyError(f"Unknown data source '{source_id}'.")

    def get_server(self, server_id: str) -> ServerSettings:
        return next(s for s in self.servers if s.id.lower() == server_id.lower())

    def conninfo(self, source: DataSourceSettings | None = None, *, admin: bool, server: ServerSettings | None = None,
                 database: str | None = None) -> str:
        srv = server or self.get_server(source.server)  # type: ignore[union-attr]
        db = database or source.database  # type: ignore[union-attr]
        user, pw = ("postgres", self.admin_password) if admin else (READER_LOGIN, self.reader_password)
        return (f"host={srv.host} port={srv.port} dbname={db} user={user} password={pw} "
                f"application_name=DbAgentBench-py connect_timeout=30")

    def path(self, *parts: str) -> Path:
        return self.root.joinpath(*parts)


def _pascal_to_snake(d: dict) -> dict:
    out = {}
    for k, v in d.items():
        snake = "".join("_" + c.lower() if c.isupper() else c for c in k).lstrip("_")
        out[snake] = v
    return out


def load_settings() -> BenchSettings:
    root = find_root()
    load_dotenv(root / ".env")
    raw = json.loads((root / "config" / "benchsettings.json").read_text(encoding="utf-8"))
    llm = _pascal_to_snake(raw["Llm"])
    llm["endpoint"] = os.environ.get("DBBENCH_LLM_ENDPOINT", "")
    llm["tenant_id"] = os.environ.get("DBBENCH_LLM_TENANT_ID") or None
    pricing = {k: v for k, v in _pascal_to_snake(raw.get("Pricing", {})).items() if k != "comment"}
    return BenchSettings(
        llm=LlmSettings(**llm),
        pricing=PricingSettings(**pricing),
        agent=AgentSettings(**_pascal_to_snake(raw["Agent"])),
        servers=[ServerSettings(**_pascal_to_snake(s)) for s in raw["Servers"]],
        data_sources=[DataSourceSettings(**_pascal_to_snake(s)) for s in raw["DataSources"]],
        root=root,
    )


def find_root() -> Path:
    if env := os.environ.get("DBBENCH_ROOT"):
        return Path(env)
    for start in (Path.cwd(), Path(__file__).resolve().parent):
        for d in (start, *start.parents):
            if (d / "config" / "benchsettings.json").exists():
                return d
    raise RuntimeError("Could not locate config/benchsettings.json (set DBBENCH_ROOT).")


def load_dotenv(path: Path) -> None:
    if not path.exists():
        return
    for line in path.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        os.environ.setdefault(key.strip(), value.strip())


def require_env(name: str) -> str:
    value = os.environ.get(name)
    if not value:
        raise RuntimeError(f"Environment variable {name} is not set (see .env.example).")
    return value
