"""Map router model ids to the three tiers the decision model ranks.

The router serves model families beyond Anthropic (DeepSeek, GLM, Kimi, GPT); the
decision model cannot rank them, so each joins a tier by classing, not ranking. The
seed below is a judgment call per model; correct or extend it at runtime with
JEV_MODEL_CLASSES="Name=class,Name=class", which merges over the seed.
"""
from __future__ import annotations

import os
import re

CLASSES = ("haiku", "sonnet", "opus")

# Claude Code's gateway list reports router models as claude-router-<hex of the display
# name>, optionally with an ANSI-style [1m] suffix; the status line sees that form.
_ROUTER_HEX = re.compile(r"claude-router-([0-9a-f]+)")
_BRACKET_SUFFIX = re.compile(r"\[\d+m\]$")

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


def decode_router_id(model_id: str | None) -> str | None:
    """The display name behind Claude Code's encoded gateway id, or the id itself."""
    if not model_id:
        return model_id
    name = _BRACKET_SUFFIX.sub("", model_id.strip())
    match = _ROUTER_HEX.fullmatch(name)
    if match:
        try:
            name = bytes.fromhex(match.group(1)).decode("utf-8", "replace")
        except ValueError:
            pass
    return name


def class_for(model_id: str | None, overrides: dict[str, str] | None = None) -> str | None:
    """The class of an exact (case-insensitive) model id, or None when unknown."""
    if overrides is None:
        overrides = parse_overrides(os.environ.get("JEV_MODEL_CLASSES"))
    name = (decode_router_id(model_id) or "").lower()
    return {**SEED, **overrides}.get(name)