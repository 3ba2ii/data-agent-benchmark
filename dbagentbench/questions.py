"""Benchmark questions, gold answers and the deterministic scorer."""
from __future__ import annotations

import json
import re
from dataclasses import dataclass, field
from decimal import Decimal

from .config import BenchSettings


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


@dataclass
class ScoreResult:
    correct: bool
    fraction: float
    missing: list[str]


_NUMBER = re.compile(r"-?\d+(?:\.\d+)?")
_THOUSANDS = re.compile(r"(?<=\d),(?=\d{3}\b)")
_WS = re.compile(r"\s+")


def _decimals(s: str) -> int:
    """Significant decimal places ("12.30" -> 1, "12.00" -> 0)."""
    return len(s.split(".", 1)[1].rstrip("0")) if "." in s else 0


def _normalize(s: str) -> str:
    return _WS.sub(" ", s.lower().replace("’", "'")).strip()


def score(answer: str, gold: GoldAnswer, relative_tolerance: float | None = None) -> ScoreResult:
    """Every expected cell of the gold result must appear in the final answer. Numbers match at the coarser of
    the two printed precisions (optionally widened by a relative tolerance); text matches case-insensitively."""
    expected = gold.expected_values
    if not expected:
        return ScoreResult(False, 0.0, ["<empty gold>"])
    text = _THOUSANDS.sub("", answer or "")
    numbers = [(Decimal(m), _decimals(m)) for m in _NUMBER.findall(text)]
    norm = _normalize(text)
    rel = Decimal(str(relative_tolerance or 0))

    missing = []
    for value in expected:
        v = value.strip()
        m = _NUMBER.fullmatch(v)
        if not m:
            if _normalize(v) not in norm:
                missing.append(value)
            continue
        g, gd = Decimal(v), _decimals(v)
        ok = False
        for a, ad in numbers:
            if gd > 0 and ad == 0:
                continue  # a fractional gold value needs at least one printed decimal
            tol = max(Decimal("0.5") * Decimal(10) ** -min(ad, gd), rel * abs(g))
            if abs(a - g) <= tol + Decimal("0.0000001"):
                ok = True
                break
        if not ok:
            missing.append(value)
    return ScoreResult(not missing, (len(expected) - len(missing)) / len(expected), missing)
