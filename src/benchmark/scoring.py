"""Deterministic answer scoring against gold result cells."""
from __future__ import annotations

import re
from dataclasses import dataclass
from decimal import Decimal

from .questions import GoldAnswer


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
    return _WS.sub(" ", s.lower().replace("\u2019", "'")).strip()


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
