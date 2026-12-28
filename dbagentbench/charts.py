"""Charts for one or more benchmark runs (e.g. the .NET/SQL Server and Python/PostgreSQL runs side by side).

    python -m dbagentbench.charts                                   # latest run in ./results
    python -m dbagentbench.charts --run ".NET / SQL Server=../DbAgentBench/results/<run>" \
                                  --run "Python / PostgreSQL=results/<run>" --out docs/charts

Writes one PNG per metric (accuracy, turns, tokens, tool calls, DB requests, latency, cost), an overview grid,
accuracy vs cost, accuracy by category and an accuracy-per-question heatmap. Cost uses ``Pricing`` from
config/benchsettings.json applied to the recorded token counts.
"""
from __future__ import annotations

import argparse
import statistics
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402
import numpy as np  # noqa: E402
from matplotlib.colors import LinearSegmentedColormap  # noqa: E402

from . import report  # noqa: E402
from .config import BenchSettings, load_settings  # noqa: E402

STRATEGY_ORDER = ["baseline", "inspect-first", "schema-rag", "full-schema", "inspect-hints"]
STACK_COLORS = ["#512BD4", "#2E86C1", "#E67E22", "#27AE60"]
TOKEN_COLORS = {"Uncached input": "#2E86C1", "Cached input": "#AED6F1", "Output": "#E67E22"}
DOMAIN_NAMES = {"Q": "Marketplace", "ECM": "E-commerce", "LGX": "Logistics", "BNK": "Banking", "HRM": "HR",
                "HLT": "Healthcare", "SOC": "Social"}


class Stack:
    def __init__(self, label: str, run_dir: Path):
        self.label = label
        self.records = report.load_records(run_dir)
        if not self.records:
            raise SystemExit(f"No records in {run_dir}")
        present = {r.strategy for r in self.records}
        self.strategies = [s for s in STRATEGY_ORDER if s in present] + sorted(present - set(STRATEGY_ORDER))

    def of(self, strategy: str) -> list[report.RunRecord]:
        return [r for r in self.records if r.strategy == strategy]


def _strategies(stacks: list[Stack]) -> list[str]:
    seen = {s for st in stacks for s in st.strategies}
    return [s for s in STRATEGY_ORDER if s in seen] + sorted(seen - set(STRATEGY_ORDER))


def _accuracy(rs) -> float:
    return 100 * sum(r.correct for r in rs) / len(rs) if rs else float("nan")


def _cost(r, settings: BenchSettings) -> dict[str, float]:
    return report.cost_at(r, settings) or {"uncachedInput": 0, "cachedInput": 0, "output": 0, "embedding": 0, "total": 0}


def _save(fig, out: Path, name: str) -> Path:
    path = out / name
    fig.savefig(path, dpi=130, bbox_inches="tight")
    plt.close(fig)
    return path


def _grouped_bars(ax, stacks: list[Stack], strategies: list[str], value, fmt: str, ylabel: str, title: str,
                  whiskers=None) -> None:
    """One group per strategy, one bar per stack; optional (low, high) whiskers per bar."""
    x = np.arange(len(strategies))
    width = 0.8 / len(stacks)
    for i, st in enumerate(stacks):
        vals, lo, hi = [], [], []
        for s in strategies:
            rs = st.of(s)
            v = value(rs) if rs else float("nan")
            vals.append(v)
            if whiskers and rs:
                a, b = whiskers(rs)
                lo.append(max(0.0, v - a))
                hi.append(max(0.0, b - v))
            else:
                lo.append(0.0)
                hi.append(0.0)
        pos = x - 0.4 + width * (i + 0.5)
        bars = ax.bar(pos, vals, width, label=st.label, color=STACK_COLORS[i % len(STACK_COLORS)],
                      yerr=[lo, hi] if whiskers else None, capsize=3 if whiskers else 0,
                      error_kw={"elinewidth": 0.8, "alpha": 0.6})
        for b, v in zip(bars, vals):
            if np.isnan(v):
                continue
            if whiskers:
                ax.annotate(fmt.format(v), (b.get_x() + b.get_width() / 2, v / 2), ha="center", va="center",
                            fontsize=7, color="white", fontweight="bold")
            else:
                ax.annotate(fmt.format(v), (b.get_x() + b.get_width() / 2, v), ha="center", va="bottom",
                            fontsize=7, xytext=(0, 2), textcoords="offset points")
    ax.set_xticks(x, strategies, rotation=15)
    ax.set_ylabel(ylabel)
    ax.set_title(title, fontsize=11)
    ax.grid(axis="y", alpha=0.3)
    ax.set_axisbelow(True)


def _pct(vals: list[float], q: float) -> float:
    v = sorted(vals)
    k = (len(v) - 1) * q
    f = int(k)
    return v[f] + (v[min(f + 1, len(v) - 1)] - v[f]) * (k - f)


def _p10_p90(f):
    return lambda rs: (_pct([f(r) for r in rs], 0.1), _pct([f(r) for r in rs], 0.9))


def _mean(f):
    return lambda rs: statistics.fmean(f(r) for r in rs)


METRICS = [
    # file, title, y label, value fn, label format, whiskers (p10/p90) or None
    ("turns.png", "Turns (model requests) per question", "turns", _mean(lambda r: r.turns), "{:.1f}", _p10_p90(lambda r: r.turns)),
    ("tool_calls.png", "Tool calls per question", "tool calls", _mean(lambda r: r.toolCalls), "{:.1f}", _p10_p90(lambda r: r.toolCalls)),
    ("db_requests.png", "Database requests per question", "DB requests", _mean(lambda r: r.dbRequests), "{:.1f}",
     _p10_p90(lambda r: r.dbRequests)),
]


def chart_accuracy(stacks, strategies, out):
    fig, ax = plt.subplots(figsize=(10, 4.8))
    _grouped_bars(ax, stacks, strategies, _accuracy, "{:.1f}%", "correct answers (%)", "Accuracy (correct / executions)")
    ax.set_ylim(0, 115)
    ax.legend(loc="upper center", ncol=len(stacks))
    return _save(fig, out, "accuracy.png")


def chart_simple(stacks, strategies, out, spec):
    name, title, ylabel, value, fmt, whiskers = spec
    fig, ax = plt.subplots(figsize=(10, 4.8))
    _grouped_bars(ax, stacks, strategies, value, fmt, ylabel, f"{title} (mean; whiskers p10-p90)", whiskers)
    ax.legend()
    return _save(fig, out, name)


def _token_parts(rs) -> dict[str, float]:
    return {"Uncached input": statistics.fmean(r.inputTokens - r.cachedInputTokens for r in rs),
            "Cached input": statistics.fmean(r.cachedInputTokens for r in rs),
            "Output": statistics.fmean(r.outputTokens for r in rs)}


def _stacked(ax, stacks, strategies, parts_fn, colors: dict[str, str], fmt_total: str, ylabel: str, title: str):
    x = np.arange(len(strategies))
    width = 0.8 / len(stacks)
    for i, st in enumerate(stacks):
        pos = x - 0.4 + width * (i + 0.5)
        bottom = np.zeros(len(strategies))
        parts = [parts_fn(st.of(s)) if st.of(s) else {k: np.nan for k in colors} for s in strategies]
        for k, color in colors.items():
            vals = np.array([p[k] for p in parts])
            ax.bar(pos, vals, width, bottom=bottom, color=color, edgecolor=STACK_COLORS[i % len(STACK_COLORS)],
                   linewidth=1.4, label=k if i == 0 else None)
            bottom = bottom + np.nan_to_num(vals)
        for p_, total in zip(pos, bottom):
            ax.annotate(fmt_total.format(total), (p_, total), ha="center", va="bottom", fontsize=7,
                        xytext=(0, 2), textcoords="offset points")
        for p_ in pos:
            ax.annotate(st.label.split(" ")[0], (p_, 0), ha="center", va="top", fontsize=6.5,
                        xytext=(0, -2), textcoords="offset points", color=STACK_COLORS[i % len(STACK_COLORS)])
    ax.set_xticks(x, strategies, rotation=15)
    ax.tick_params(axis="x", pad=12)
    ax.set_ylabel(ylabel)
    ax.set_title(title, fontsize=11)
    ax.grid(axis="y", alpha=0.3)
    ax.set_axisbelow(True)
    ax.legend()


def chart_tokens(stacks, strategies, out):
    fig, ax = plt.subplots(figsize=(11, 5))
    labels = " / ".join(f"{s.label.split(' ')[0]} (outlined {c})" for s, c in zip(stacks, ["purple", "blue"]))
    _stacked(ax, stacks, strategies, _token_parts, TOKEN_COLORS, "{:,.0f}", "tokens per question (mean)",
             f"Tokens per question: input (uncached / cached) and output\n{labels}")
    return _save(fig, out, "tokens.png")


def chart_latency(stacks, strategies, out):
    fig, ax = plt.subplots(figsize=(10, 4.8))
    x = np.arange(len(strategies))
    width = 0.8 / len(stacks)
    for i, st in enumerate(stacks):
        data = [[r.endToEndLatencyMs / 1000 for r in st.of(s)] or [np.nan] for s in strategies]
        pos = x - 0.4 + width * (i + 0.5)
        color = STACK_COLORS[i % len(STACK_COLORS)]
        bp = ax.boxplot(data, positions=pos, widths=width * 0.85, whis=(10, 90), showfliers=False, patch_artist=True,
                        medianprops={"color": "black"})
        for patch in bp["boxes"]:
            patch.set_facecolor(color)
            patch.set_alpha(0.75)
        for p_, d in zip(pos, data):
            ax.annotate(f"{statistics.median(d):.1f}s", (p_, statistics.median(d)), ha="center", va="bottom",
                        fontsize=6.5, xytext=(0, 1), textcoords="offset points", color="white", fontweight="bold")
        ax.bar([np.nan], [np.nan], color=color, label=st.label)
    ax.set_xticks(x, strategies, rotation=15)
    ax.set_ylabel("seconds (end to end)")
    ax.set_title("Latency per question (box = p25-p75, line = median, whiskers = p10-p90)", fontsize=11)
    ax.grid(axis="y", alpha=0.3)
    ax.set_axisbelow(True)
    ax.legend()
    return _save(fig, out, "latency.png")


def chart_cost(stacks, strategies, out, settings):
    fig, (a1, a2) = plt.subplots(1, 2, figsize=(15, 5))

    def parts(rs):
        cs = [_cost(r, settings) for r in rs]
        return {"Uncached input": statistics.fmean(c["uncachedInput"] for c in cs) * 1000,
                "Cached input": statistics.fmean(c["cachedInput"] for c in cs) * 1000,
                "Output": statistics.fmean(c["output"] for c in cs) * 1000}

    _stacked(a1, stacks, strategies, parts, TOKEN_COLORS, "${:.2f}", "USD per 1,000 questions",
             "Estimated cost per 1,000 questions, by token type")

    def per_correct(rs):
        correct = sum(r.correct for r in rs)
        return sum(_cost(r, settings)["total"] for r in rs) / correct * 1000 if correct else float("nan")

    _grouped_bars(a2, stacks, strategies, per_correct, "${:.2f}", "USD per 1,000 correct answers",
                  "Estimated cost per 1,000 correct answers")
    a2.legend()
    p = settings.pricing
    fig.text(0.5, -0.04, f"Prices per 1M tokens: input ${p.input_per_million:g}, cached ${p.cached_input_per_million:g}, "
             f"output ${p.output_per_million:g}", ha="center", fontsize=9)
    return _save(fig, out, "cost.png")


def chart_accuracy_vs_cost(stacks, strategies, out, settings):
    fig, ax = plt.subplots(figsize=(9, 5.5))
    markers = ["o", "s", "^", "D", "v", "P"]
    for i, st in enumerate(stacks):
        for j, s in enumerate(strategies):
            rs = st.of(s)
            if not rs:
                continue
            c = statistics.fmean(_cost(r, settings)["total"] for r in rs) * 1000
            a = _accuracy(rs)
            ax.scatter(c, a, s=90, color=STACK_COLORS[i % len(STACK_COLORS)], marker=markers[j % len(markers)],
                       edgecolor="black", linewidth=0.5, label=st.label if j == 0 else None, zorder=3)
            ax.annotate(s, (c, a), fontsize=7.5, xytext=(6, -3), textcoords="offset points")
    ax.set_xlabel("estimated cost per 1,000 questions (USD)")
    ax.set_ylabel("accuracy (%)")
    ax.set_title("Accuracy vs cost (top-left is best)", fontsize=11)
    ax.grid(alpha=0.3)
    ax.legend()
    return _save(fig, out, "accuracy_vs_cost.png")


def chart_overview(stacks, strategies, out, settings):
    fig, axes = plt.subplots(2, 4, figsize=(22, 9))
    panels = [
        ("Accuracy (%)", _accuracy, "{:.0f}"),
        ("Turns (mean)", _mean(lambda r: r.turns), "{:.1f}"),
        ("Input tokens (mean)", _mean(lambda r: r.inputTokens), "{:,.0f}"),
        ("Output tokens (mean)", _mean(lambda r: r.outputTokens), "{:,.0f}"),
        ("Tool calls (mean)", _mean(lambda r: r.toolCalls), "{:.1f}"),
        ("DB requests (mean)", _mean(lambda r: r.dbRequests), "{:.1f}"),
        ("Latency p50 (s)", lambda rs: statistics.median(r.endToEndLatencyMs / 1000 for r in rs), "{:.1f}"),
        ("Cost per 1,000 questions ($)", lambda rs: statistics.fmean(_cost(r, settings)["total"] for r in rs) * 1000, "{:.1f}"),
    ]
    for ax, (title, fn, fmt) in zip(axes.flat, panels):
        _grouped_bars(ax, stacks, strategies, fn, fmt, "", title)
        ax.tick_params(axis="x", labelsize=8)
    axes.flat[0].set_ylim(0, 115)
    axes.flat[0].legend(loc="upper center", ncol=len(stacks), fontsize=8)
    fig.suptitle("All strategies, all metrics (mean per question unless noted)", fontsize=13)
    fig.tight_layout()
    return _save(fig, out, "overview.png")


_RYG = LinearSegmentedColormap.from_list("ryg", ["#C0392B", "#F4D03F", "#27AE60"])


def _columns(stacks, strategies):
    multi = len(stacks) > 1
    return [(st, s, f"{st.label.split(' ')[0]}\n{s}" if multi else s) for st in stacks for s in strategies]


def chart_accuracy_by_category(stacks, strategies, out):
    cols = _columns(stacks, strategies)
    cats = sorted({r.category for st in stacks for r in st.records})
    m = np.array([[_accuracy([r for r in st.of(s) if r.category == c]) for st, s, _ in cols] for c in cats])
    fig, ax = plt.subplots(figsize=(1.15 * len(cols) + 2.5, 0.55 * len(cats) + 2))
    ax.imshow(m, cmap=_RYG, vmin=0, vmax=100, aspect="auto")
    for (i, j), v in np.ndenumerate(m):
        if not np.isnan(v):
            ax.text(j, i, f"{v:.0f}%", ha="center", va="center", fontsize=8)
    ax.set_xticks(range(len(cols)), [c[2] for c in cols], fontsize=8)
    ax.set_yticks(range(len(cats)), cats)
    _stack_separators(ax, stacks, strategies, len(cats))
    ax.set_title("Accuracy by question category", fontsize=11)
    return _save(fig, out, "accuracy_by_category.png")


def _stack_separators(ax, stacks, strategies, rows):
    for k in range(1, len(stacks)):
        ax.axvline(k * len(strategies) - 0.5, color="black", linewidth=2)


def _qkey(qid: str):
    prefix = qid.rstrip("0123456789")
    order = list(DOMAIN_NAMES)
    return (order.index(prefix) if prefix in order else len(order), prefix, int(qid[len(prefix):] or 0))


def chart_accuracy_per_question(stacks, strategies, out):
    cols = _columns(stacks, strategies)
    meta = {}
    for st in stacks:
        for r in st.records:
            meta.setdefault(r.questionId, (r.category, r.difficulty))
    qids = sorted(meta, key=_qkey)
    m = np.full((len(qids), len(cols)), np.nan)
    reps = np.zeros_like(m)
    for i, q in enumerate(qids):
        for j, (st, s, _) in enumerate(cols):
            rs = [r for r in st.of(s) if r.questionId == q]
            if rs:
                m[i, j] = 100 * sum(r.correct for r in rs) / len(rs)
                reps[i, j] = len(rs)
    fig, ax = plt.subplots(figsize=(1.05 * len(cols) + 4, 0.2 * len(qids) + 2.5))
    ax.imshow(m, cmap=_RYG, vmin=0, vmax=100, aspect="auto", interpolation="nearest")
    for (i, j), v in np.ndenumerate(m):
        if not np.isnan(v):
            ax.text(j, i, f"{round(v * reps[i, j] / 100):.0f}/{reps[i, j]:.0f}", ha="center", va="center", fontsize=5.5)
    ax.set_xticks(range(len(cols)), [c[2] for c in cols], fontsize=7)
    ax.xaxis.tick_top()
    ax.set_yticks(range(len(qids)), [f"{q}  {meta[q][0]}" for q in qids], fontsize=6)
    prev = None
    for i, q in enumerate(qids):
        prefix = q.rstrip("0123456789")
        if prefix != prev:
            if prev is not None:
                ax.axhline(i - 0.5, color="black", linewidth=1)
            ax.annotate(DOMAIN_NAMES.get(prefix, prefix), (len(cols) - 0.4, i - 0.3), fontsize=8, fontweight="bold",
                        annotation_clip=False, va="top")
            prev = prefix
    _stack_separators(ax, stacks, strategies, len(qids))
    ax.set_title("Accuracy per question (correct / reps)", fontsize=11, pad=40)
    return _save(fig, out, "accuracy_per_question.png")


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--run", action="append", default=[], help='"<label>=<run dir>" (repeatable)')
    p.add_argument("--out", default="docs/charts")
    args = p.parse_args()
    settings = load_settings()
    runs = args.run or [f"Python / PostgreSQL={sorted((settings.root / 'results').iterdir())[-1]}"]
    stacks = [Stack(label.strip(), Path(d.strip()).resolve()) for label, d in (r.split("=", 1) for r in runs)]
    strategies = _strategies(stacks)
    out = Path(args.out).resolve()
    out.mkdir(parents=True, exist_ok=True)
    written = [chart_overview(stacks, strategies, out, settings),
               chart_accuracy(stacks, strategies, out),
               *[chart_simple(stacks, strategies, out, spec) for spec in METRICS],
               chart_tokens(stacks, strategies, out),
               chart_latency(stacks, strategies, out),
               chart_cost(stacks, strategies, out, settings),
               chart_accuracy_vs_cost(stacks, strategies, out, settings),
               chart_accuracy_by_category(stacks, strategies, out),
               chart_accuracy_per_question(stacks, strategies, out)]
    for w in written:
        print(w)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
