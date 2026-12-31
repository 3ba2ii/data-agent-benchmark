"""Cached embedding index for schema RAG."""
from __future__ import annotations

import hashlib
import json

import numpy as np

from ..config import BenchSettings
from .catalog import TableInfo


class SchemaIndex:
    """Embedded catalog documents, cached under .cache/. Query embeddings are counted."""

    def __init__(self, texts: list[str], vectors: np.ndarray, client, deployment: str) -> None:
        self._texts = texts
        self._vectors = vectors / np.linalg.norm(vectors, axis=1, keepdims=True)
        self._client = client
        self._deployment = deployment

    @classmethod
    async def build(cls, settings: BenchSettings, tables: list[TableInfo], client,
                    *, documents: list[str] | None = None) -> "SchemaIndex":
        texts = documents if documents is not None else [f"[{t.source}] {t.render()}" for t in tables]
        deployment = settings.llm.embedding_deployment
        digest = hashlib.sha256((deployment + "\n" + "\n".join(texts)).encode()).hexdigest()[:16]
        cache = settings.path(".cache", f"schema-index-{digest}.json")
        if cache.exists():
            vectors = np.array(json.loads(cache.read_text(encoding="utf-8")), dtype=np.float32)
        else:
            vecs: list[list[float]] = []
            for i in range(0, len(texts), 64):
                resp = await client.embeddings.create(model=deployment, input=texts[i:i + 64])
                vecs += [d.embedding for d in resp.data]
            cache.parent.mkdir(parents=True, exist_ok=True)
            cache.write_text(json.dumps(vecs), encoding="utf-8")
            vectors = np.array(vecs, dtype=np.float32)
        return cls(texts, vectors, client, deployment)

    async def search(self, query: str, top_k: int) -> tuple[list[str], int]:
        resp = await self._client.embeddings.create(model=self._deployment, input=[query])
        q = np.array(resp.data[0].embedding, dtype=np.float32)
        scores = self._vectors @ (q / np.linalg.norm(q))
        best = np.argsort(-scores)[:top_k]
        tokens = resp.usage.prompt_tokens if resp.usage else 0
        return [self._texts[i] for i in best], tokens
