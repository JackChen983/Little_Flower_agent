from functools import lru_cache
from typing import Dict, List, Optional

from core.config import get_settings

try:
    import chromadb
except Exception:  # pragma: no cover - optional dependency during scaffolding
    chromadb = None


"""向量库封装：优先使用 Chroma，没有依赖时退回进程内字典实现。"""


class MemoryVectorStore:
    def __init__(self) -> None:
        self._collection = None
        if chromadb is not None:
            settings = get_settings()
            client = chromadb.PersistentClient(path=settings.chroma_path)
            self._collection = client.get_or_create_collection(name="memories")
        self._fallback: Dict[str, Dict] = {}

    def upsert(
        self,
        memory_id: str,
        content: str,
        embedding: List[float],
        metadata: Optional[Dict] = None,
    ) -> None:
        """新增或覆盖记忆向量。"""
        if self._collection is not None:
            self._collection.upsert(
                ids=[memory_id],
                documents=[content],
                embeddings=[embedding],
                metadatas=[metadata or {}],
            )
            return
        self._fallback[memory_id] = {
            "content": content,
            "embedding": embedding,
            "metadata": metadata or {},
        }

    def delete(self, memory_id: str) -> None:
        """删除指定记忆的向量索引。"""
        if self._collection is not None:
            self._collection.delete(ids=[memory_id])
            return
        self._fallback.pop(memory_id, None)

    def query(self, embedding: List[float], limit: int = 5) -> List[str]:
        """按相似度召回最相关的记忆主键列表。"""
        if self._collection is not None:
            result = self._collection.query(query_embeddings=[embedding], n_results=limit)
            return result.get("ids", [[]])[0]

        scored = []
        for memory_id, item in self._fallback.items():
            score = _cosine_similarity(embedding, item["embedding"])
            scored.append((score, memory_id))
        scored.sort(reverse=True)
        return [memory_id for _, memory_id in scored[:limit]]


def _cosine_similarity(left: List[float], right: List[float]) -> float:
    length = min(len(left), len(right))
    if length == 0:
        return 0.0
    return sum(left[index] * right[index] for index in range(length))


@lru_cache(maxsize=1)
def get_vector_store() -> MemoryVectorStore:
    return MemoryVectorStore()
