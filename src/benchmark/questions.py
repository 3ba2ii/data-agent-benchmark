"""Benchmark questions, gold answers and their persistence."""
from __future__ import annotations

import json
from dataclasses import dataclass, field

from ..config import BenchSettings


@dataclass
class GoldStep:
    source: str
    sql: str


@dataclass
class BenchQuestion:
    id: str
    category: str
    difficulty: str
    question: str
    gold: list[GoldStep]
    notes: str | None = None
    tolerance: float | None = None

    @property
    def gold_sources(self) -> list[str]:
        return list(dict.fromkeys(g.source for g in self.gold))


@dataclass
class GoldAnswer:
    id: str
    columns: list[str] = field(default_factory=list)
    rows: list[list[str | None]] = field(default_factory=list)

    @property
    def expected_values(self) -> list[str]:
        return [v for r in self.rows for v in r if v is not None]


def load_questions(s: BenchSettings) -> list[BenchQuestion]:
    files = [s.path("data", "questions.json")]
    domains = s.path("data", "domains")
    if domains.exists():
        files += sorted(domains.glob("*.questions.json"))
    raw = [q for f in files for q in json.loads(f.read_text(encoding="utf-8"))]
    return [BenchQuestion(id=q["id"], category=q["category"], difficulty=q["difficulty"], question=q["question"],
                          gold=[GoldStep(g["source"], g["sql"]) for g in q["gold"]], notes=q.get("notes"),
                          tolerance=q.get("tolerance")) for q in raw]


def load_gold(s: BenchSettings) -> dict[str, GoldAnswer]:
    path = s.path("data", "questions.gold.json")
    if not path.exists():
        raise FileNotFoundError("Gold answers missing - run the seeder with 'gold' first.")
    return {g["id"]: GoldAnswer(g["id"], g["columns"], g["rows"]) for g in json.loads(path.read_text(encoding="utf-8"))}


def save_gold(s: BenchSettings, gold: list[GoldAnswer]) -> None:
    s.path("data", "questions.gold.json").write_text(
        json.dumps([g.__dict__ for g in gold], indent=2), encoding="utf-8")


