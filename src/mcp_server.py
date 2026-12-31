"""stdio MCP server exposing a single tool, ask_data, which runs the inner agent loop with the chosen strategy.

    python -m src.mcp_server --strategy baseline|inspect-first|schema-rag|full-schema|inspect-hints|schema-rag-enriched
"""
from __future__ import annotations

import argparse
import asyncio
import json
import logging
import os
import sys
from typing import Annotated

from mcp.server.mcpserver import MCPServer
from mcp.types import ToolAnnotations
from pydantic import Field

from .agent.runner import AgentRunner
from .agent.client import create_client
from .config import load_settings
from .strategies import create_strategy

DESCRIPTION = ("Answer a natural-language question about the company's operational data: a ride-hailing and B2B marketplace "
               "(users, cities, business accounts, app analytics, trips and drivers, app releases, identity verification, "
               "customer support, B2B billing, memberships, analytics warehouse) plus online retail, parcel logistics, retail "
               "banking, HR, healthcare, and social network data. An internal agent finds the right database(s), runs "
               "read-only SQL and returns a concise answer.")


async def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--strategy", default=os.environ.get("DBBENCH_STRATEGY", "baseline"))
    args = parser.parse_args()

    # stdout is the MCP channel: logs go to stderr only.
    logging.basicConfig(stream=sys.stderr, level=logging.WARNING)

    settings = load_settings()
    client = create_client(settings)
    strategy = create_strategy(args.strategy)
    await strategy.initialize(settings, client)
    runner = AgentRunner(settings, client)

    server = MCPServer(name=f"dbbench-{strategy.name}", version="1.0.0", log_level="WARNING")

    @server.tool(name="ask_data", description=DESCRIPTION,
                 annotations=ToolAnnotations(read_only_hint=True, idempotent_hint=True), structured_output=False)
    async def ask_data(
        question: Annotated[str, Field(description="The question to answer, in plain language.")],
        includeDiagnostics: Annotated[bool, Field(description="Return JSON with the answer plus run metrics and trace (benchmark use).")] = False,
    ) -> str:
        result = await runner.run(strategy, question)
        if includeDiagnostics:
            return json.dumps(result)
        return result["answer"] if result["error"] is None else f"Error: {result['error']}"

    await server.run_stdio_async()


if __name__ == "__main__":
    asyncio.run(main())
