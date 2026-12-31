"""Schema-access strategies and their factory."""

from .baseline import BaselineStrategy
from .full_schema import FullSchemaStrategy
from .inspect_first import InspectFirstStrategy
from .schema_rag import SchemaRagStrategy
from .schema_rag_enriched import EnrichedSchemaRagStrategy


def create_strategy(name: str):
    match name.lower():
        case "baseline" | "a":
            return BaselineStrategy()
        case "inspect-first" | "b":
            return InspectFirstStrategy()
        case "schema-rag" | "c":
            return SchemaRagStrategy()
        case "full-schema" | "d":
            return FullSchemaStrategy()
        case "inspect-hints" | "e":
            return InspectFirstStrategy(with_hints=True)
        case "schema-rag-enriched" | "f":
            return EnrichedSchemaRagStrategy()
    raise ValueError(f"Unknown strategy '{name}'. Available: baseline, inspect-first, schema-rag, full-schema, inspect-hints, schema-rag-enriched")
