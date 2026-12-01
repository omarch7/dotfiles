# Model groups for the status-line model hint

Date: 2026-12-01
Status: approved

## Intent and why

Omar runs non-Anthropic models (DeepSeek, GLM, Kimi) through an AI Model Router and
wants the model hint to work for them. Today `cmd_render` bails out when
`current_tier()` cannot find "haiku/sonnet/opus" in the model id, so the hint silently
disappears for any non-Anthropic model.

Beyond making it work, the hint should speak in *classes* rather than single model
names: which specific model fills a class (GLM vs Sonnet, say) is Omar's call, not the
tooltip's. The effort recommendation is the headline; the class is context. The class
label carries a parenthetical of example models so it reads as a group.

## Goals

- The hint renders when running any router model, classed into the existing three tiers.
- Labels read as groups with examples in parentheses, effort forward.
- Classing is user-correctable at runtime, without touching code.

## Non-goals / anti-goals

- No ranking across model families: the decision model (Joey 1) stays three-tier.
  Probe evidence (2026-12-01): sent criteria `haiku/sonnet/opus/deepseek/glm/kimi` to
  `/v1/systemone` on an everyday-coding state; it answered sonnet at 0.84 with the three
  non-Anthropic options at 0.008–0.016 — accepted syntactically, never ranked. So
  non-Anthropic models enter by being *classed*, never by being ranked.
- No changes to effort thresholds, confidence floors, smoothing, or the cache format.
- No new backend.

## Approach considered and rejected

Rank the router families as first-class recommendation options (a larger
recommendation space). Rejected on the probe evidence above: Joey cannot rank them,
so it would need a second-stage ranker and the "why" of a pick would get murky for
marginal value — Omar picks the model himself within a class anyway.

## Design

### Class table

A table of model id → `haiku|sonnet|opus`, seeded with the router catalog's 17 models
(probed via `GET /v1/models` on 2026-12-01). Claude models keep the existing substring
rule. Exact, case-insensitive lookup for table entries. A model matching neither the
table nor the substring rule still hides the hint (unchanged behaviour).

Seed (Omar may correct any of these via the env override; the Flash variants are
speed-first, the flagship Pro variants opus-class, the mainstream generalists
sonnet-class):

| Class | Models |
|---|---|
| haiku | Fast, DeepSeek V4 Flash, DeepSeek V4.1 Flash, GLM 5.3 Flash, GPT-6 Luna |
| sonnet | Smart, DeepSeek V4 Pro, GLM 5.3, Kimi K3, GPT-6.1 Sol |
| opus | Heavy, Kimi K3.1 Pro, GPT-6.1 Terra, GPT-6.2 Sol |

Override/extensibility: `JEV_MODEL_CLASSES="Name=class,Name=class"` merges over the
seed, following the existing env-driven configuration pattern (JEV_BACKEND,
JEV_EFFORT_THRESHOLDS). Malformed entries are ignored, like `_thresholds` does today.

### Labels (choice c: class as context, effort as the headline)

Example lists are fixed constants per class in `hint.py` (Omar's examples, kept short
for the status line):

- haiku: `Haiku, GLM Flash`
- sonnet: `Sonnet, GLM, DeepSeek`
- opus: `Opus, Kimi Pro`

Rendering, arrows and colours unchanged:

- `✓ (Sonnet, GLM, DeepSeek) · high`   class and effort both match
- `⇡ (Sonnet, GLM, DeepSeek) · high`   step up
- `⇡⇡ (Opus, Kimi Pro) · xhigh`        big step up
- `⇣ (Haiku, GLM Flash) · medium`      step down

Applies to Anthropic and non-Anthropic runs alike.

### Files touched

- `model_hint/openjev.py` (or a new small `classes.py`): seed table + `JEV_MODEL_CLASSES` parsing.
- `model_hint/hint.py`: `current_tier()` table lookup; label constants; `render_hint` text.
- `model_hint/tests/*`: table parsing/merge, lookup cases, new label shapes.
- `README.md`: legend/label examples updated.

## What's left to the builder

- Exact placement of the table (openjev.py vs a new module) — builder's call.
- The `_pick()`/replay display text: keep replay output tier-only or mirror the new
  labels — builder's call, keep replay terse (it is a tuning tool).
- Test style follows the existing unittest suite and `stripped_env()` fixtures.
