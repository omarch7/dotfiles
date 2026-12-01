# Router Jev backend — design

Date: 2026-11-30

## Intent and why

HelloFresh's AI Model Router now serves a decision model, `Joey 1`, on the same
`/v1/systemone` contract the status line's model hint already speaks. The model
hint currently selects between two backends — the local Open-Jev server and
TypeSafe's hosted Jev — and should be able to use the company router's decision
model as a third selectable option. Open-Jev remains the default; the router
backend is chosen explicitly (`--backend router` or `JEV_BACKEND=router`).

While designing, we discovered the open-jev backend is currently broken inside
Claude Code: `~/.claude/settings.json` sets `OPENJEV_URL` to the router's URL,
where requests without a key get a 401. Removing that stale override is part of
this change.

A probe on 2026-11-30 confirmed `Joey 1` accepts the exact payload
`openjev.ask()` already sends — including the `score` question type, which the
router docs do not mention — and returns a response the existing parser reads
unchanged. No new parser is needed.

## Goals

- A third backend, `router`, selectable alongside `open-jev` and `typesafe`
  with the same mechanisms: `--backend` / `--model` flags, `JEV_BACKEND` /
  `JEV_MODEL` env vars, and per-backend effort thresholds.
- The open-jev backend works again inside Claude Code.

## Non-goals

- Changing the default backend.
- Calibrating the router's effort thresholds beyond a sensible default
  (tuning is a separate step, via `model_hint replay --backend router`).
- Any change to summarising, smoothing, or hint rendering.

## Anti-goals

- Silently falling back to another backend when the router is unreachable:
  a failing backend must hide the hint, as the other backends do.

## Constraints

- The router requires `Authorization: Bearer $AI_MODEL_ROUTER_API_KEY`; the
  key already exists in the session environment.
- The existing `Backend` dataclass and `ask()` contract stay as they are.

## Approaches considered

1. **Add a backend to the existing registry (chosen).** `"router"` joins
   `BACKENDS` in `openjev.py` and resolves through the same `Backend`
   dataclass. Trades off: nothing — it reuses the three-way selection shape,
   auth plumbing, and threshold mechanism that already exist.
2. **Make the router the default backend.** Rejected by decision: the router
   backend is an additional option, not a replacement for Open-Jev.
3. **A separate module/client for the router.** Rejected: the router speaks
   the identical contract, so a second client would duplicate parsing and
   error handling for no benefit.

## The design

- `openjev.py`
  - Add `"router"` to `BACKENDS`.
  - `backend()` resolves it as: URL from `AI_MODEL_ROUTER_URL`, falling back
    to `ANTHROPIC_BASE_URL + "/v1/systemone"` (stripping a trailing slash if
    present); model `Joey 1` unless `JEV_MODEL` is set; API key from
    `AI_MODEL_ROUTER_API_KEY`; effort thresholds default `(0.5, 1.5, 2.5)`
    (TypeSafe-style plain rounding, Joey reports calibrated probabilities),
    overridable via `JEV_EFFORT_THRESHOLDS` like the other backends.
  - `ask()` requires a key for both keyed backends (`typesafe` and `router`)
    and raises `OpenJevError` naming the env var when it is missing. The
    Authorization header is already sent whenever a key is present.
- `__main__.py` — `_asker`'s missing-key check covers both keyed backends,
  with the env var named in the message.
- `~/.claude/settings.json` — delete the `"OPENJEV_URL"` line from the env
  block so `open-jev` falls back to its local default
  (`http://127.0.0.1:8791/v1/systemone`).
- Tests — extend `tests/test_backend.py` and `tests/test_openjev.py`:
  router resolution from env and fallback URL, required-key error, Bearer
  header sent, and thresholds override.

## Left to the builder

- Exact wording of the missing-key error (must name `AI_MODEL_ROUTER_API_KEY`).
- Whether to strip a trailing slash from `ANTHROPIC_BASE_URL` before appending
  the path (it does not have one today; handle it defensively).
- How the settings.json edit is made (direct edit is fine; it is one line).
