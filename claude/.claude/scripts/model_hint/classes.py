"""Map router model ids to the three tiers the decision model ranks.

The router serves model families beyond Anthropic (DeepSeek, GLM, Kimi, GPT); the
decision model cannot rank them, so each joins a tier by classing, not ranking. The
seed below is a judgment call per model; correct or extend it at runtime with
JEV_MODEL_CLASSES="Name=class,Name=class", which merges over the seed.
"""
from __future__ import annotations

import os

CLASSES = ("haiku", "sonnet", "opus")

SEED: dict[str, str] = {
    "fast": "haiku", "deepseek v4 flash": "haiku", "deepseek v4.1 flash": "haiku",
    "glm 5.3 flash": "haiku", "gpt-6 luna": "haiku",
    "smart": "sonnet", "deepseek v4 pro": "sonnet", "glm 5.3": "sonnet",
    "kimi k3": "sonnet", "gpt-6.1 sol": "sonnet",
    "heavy": "opus", "kimi k3.1 pro": "opus", "gpt-6.1 terra": "opus", "gpt-6.2 sol": "opus",
}


def parse_overrides(raw: str | None) -> dict[str, str]:
    """Parse "Name=class,Name=class", ignoring malformed entries."""
    merged: dict[str, str] = {}
    for entry in (raw or "").split(","):
        name, sep, klass = entry.partition("=")
        klass = klass.strip().lower()
        if not sep or not name.strip() or klass not in CLASSES:
            continue
        merged[name.strip().lower()] = klass
    return merged


def class_for(model_id: str | None, overrides: dict[str, str] | None = None) -> str | None:
    """The class of an exact (case-insensitive) model id, or None when unknown."""
    if overrides is None:
        overrides = parse_overrides(os.environ.get("JEV_MODEL_CLASSES"))
    return {**SEED, **overrides}.get((model_id or "").strip().lower())