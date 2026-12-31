"""Source-labeled schema and catalog documentation for enriched retrieval."""
from __future__ import annotations

import re
import textwrap

from ..config import BenchSettings
from .catalog import TableInfo

_HEADING = re.compile(r"^(?:#{1,6}\s+(.+)|\*\*(.+?)\*\*:?)$")


def markdown_chunks(text: str, max_chars: int = 1800) -> list[tuple[str, str]]:
    """Keep section context while bounding each embedded documentation chunk."""
    section, lines, size = "Overview", [], 0
    chunks: list[tuple[str, str]] = []

    def flush() -> None:
        nonlocal lines, size
        body = "\n".join(lines).strip()
        if body:
            chunks.append((section, body))
        lines, size = [], 0

    for line in text.splitlines():
        if heading := _HEADING.match(line.strip()):
            flush()
            section = (heading.group(1) or heading.group(2)).rstrip(":")
            continue
        parts = textwrap.wrap(line, width=max_chars, break_long_words=True, break_on_hyphens=False) if len(line) > max_chars else [line]
        for part in parts:
            if lines and size + len(part) + 1 > max_chars:
                flush()
            lines.append(part)
            size += len(part) + 1
    flush()
    return chunks


def enriched_documents(settings: BenchSettings, tables: list[TableInfo]) -> list[str]:
    """Use only catalog descriptions, hints and glossary; never question data."""
    hints: dict[str, list[tuple[str, str]]] = {}
    for source in settings.data_sources:
        path = settings.path("data", "hints", f"{source.id}.md")
        hints[source.id] = markdown_chunks(path.read_text(encoding="utf-8")) if path.exists() else []

    documents = []
    for table in tables:
        source = settings.get_source(table.source)
        lines = [f"[{source.id}] {table.render()}", f"Source description: {source.description}"]
        reference = re.compile(rf"`(?:{re.escape(table.qualified_name)}|{re.escape(table.name)})(?:`|\.)")
        remaining = 1600
        for section, body in hints[source.id]:
            for line in body.splitlines():
                if reference.search(line):
                    contextual = f"{section}: {line}"
                    if len(contextual) <= remaining:
                        lines.append(contextual)
                        remaining -= len(contextual) + 1
        documents.append("\n".join(lines))

    for source in settings.data_sources:
        documents.append(f"[{source.id}] Source description: {source.description}")
        for section, body in hints[source.id]:
            documents.append(f"[{source.id}] Catalog hints - {section}\n{body}")

    glossary = settings.path("data", "glossary.md")
    if glossary.exists():
        documents.extend(
            f"[glossary] {section}\n{body}"
            for section, body in markdown_chunks(glossary.read_text(encoding="utf-8"))
        )
    return documents
