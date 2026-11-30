# Router Jev Backend Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add HelloFresh's AI Model Router decision model (`Joey 1`) as a third selectable backend for the status line's model hint, and fix the open-jev backend that a stale `OPENJEV_URL` override has been silently breaking.

**Architecture:** The `router` backend joins the existing `BACKENDS` registry in `openjev.py`; `Joey 1` speaks the identical `/v1/systemone` contract the existing parser already reads (verified by probe on 2026-11-30), so only backend resolution and the required-key check change. The auth key resolves from `AI_MODEL_ROUTER_API_KEY` with `ANTHROPIC_AUTH_TOKEN` as fallback, since both hold the router key in Claude Code's environment.

**Tech Stack:** Python 3 stdlib only, unittest (house style of `model_hint/tests/`).

**Spec:** `docs/superpowers/specs/2026-11-30-router-jev-backend-design.md`

## Global Constraints

- Open-Jev remains the default backend; `router` is only selectable.
- Model id sent to the router is `Joey 1` (copy verbatim; see the router docs' warning about identifiers).
- Effort thresholds default `(0.5, 1.5, 2.5)` (TypeSafe-style plain rounding; not tuned yet), overridable via `JEV_EFFORT_THRESHOLDS` through the existing `_thresholds()` helper.
- No new parser or HTTP path: reuse `ask()`, `Backend`, and `StubOpenJev` as they are.
- `~/.claude/settings.json` stays valid JSON after the edit.

## Review Focus

1. `ANTHROPIC_BASE_URL` with a trailing slash → must produce `.../v1/systemone`, never `.../v1//systemone`. Pinned by `test_router_falls_back_to_anthropic_base_url` (Task 1).
2. Neither `AI_MODEL_ROUTER_URL` nor `ANTHROPIC_BASE_URL` set (non-router machine, tests) → `backend()` raises `OpenJevError` naming `AI_MODEL_ROUTER_URL`, not a `TypeError` from a `None` URL. Pinned by `test_router_without_any_url_raises` (Task 1).
3. Router key present but empty string → treated as missing, same as unset. Pinned by `test_router_without_key_fails_before_network` running under the `CLEAN` env (Task 2).
4. Router returns 401/422 (bad key) → `OpenJevError`, hint hides, like every other backend failure; no retry loop. Covered by the existing `test_http_422_and_bad_shape_raise` mechanism; noted here because a bad key is the likeliest real-world failure.

---

### Task 1: `router` backend resolution in `openjev.py`

**Files:**
- Modify: `claude/.claude/scripts/model_hint/openjev.py` (module constants near top; `backend()` at the end)
- Modify: `claude/.claude/scripts/model_hint/tests/test_backend.py` (new tests; extend `CLEAN`)

**Interfaces:**
- Consumes: existing `Backend` dataclass, `_thresholds()` helper, `BACKENDS` tuple.
- Produces: `ROUTER_THRESHOLDS = (0.5, 1.5, 2.5)` module constant; `BACKENDS = ("open-jev", "typesafe", "router")`; `backend("router")` returning `Backend(name="router", url, model, api_key, effort_thresholds)`.

- [ ] **Step 1: Write the failing tests**

In `tests/test_backend.py`: import `ROUTER_THRESHOLDS` alongside the existing imports, extend `CLEAN` with `"AI_MODEL_ROUTER_URL", "AI_MODEL_ROUTER_API_KEY", "ANTHROPIC_BASE_URL", "ANTHROPIC_AUTH_TOKEN"`, and add:

```python
def test_router_defaults(self):
    os.environ.update(AI_MODEL_ROUTER_URL="https://router.example/v1/systemone",
                      AI_MODEL_ROUTER_API_KEY="k")
    b = backend()
    self.assertEqual((b.name, b.url, b.model, b.api_key, b.effort_thresholds),
                     ("router", "https://router.example/v1/systemone", "Joey 1", "k",
                      ROUTER_THRESHOLDS))

def test_router_falls_back_to_anthropic_base_url(self):
    os.environ.update(ANTHROPIC_BASE_URL="https://gw.example/", AI_MODEL_ROUTER_API_KEY="k")
    self.assertEqual(backend().url, "https://gw.example/v1/systemone")

def test_router_without_any_url_raises(self):
    with self.assertRaisesRegex(OpenJevError, "AI_MODEL_ROUTER_URL"):
        backend()

def test_router_uses_auth_token_as_key_fallback(self):
    os.environ.update(AI_MODEL_ROUTER_URL="https://router.example/v1/systemone",
                      ANTHROPIC_AUTH_TOKEN="tok")
    self.assertEqual(backend().api_key, "tok")

def test_router_model_overridable(self):
    os.environ.update(JEV_BACKEND="router", JEV_MODEL="joey-2",
                      AI_MODEL_ROUTER_URL="https://router.example/v1/systemone",
                      AI_MODEL_ROUTER_API_KEY="k")
    self.assertEqual(backend().model, "joey-2")
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `cd claude/.claude/scripts/model_hint && python3 -m unittest tests.test_backend -v`
Expected: FAIL — `ImportError: cannot import name 'ROUTER_THRESHOLDS'`

- [ ] **Step 3: Implement backend resolution in `openjev.py`**

- Add `ROUTER_THRESHOLDS = (0.5, 1.5, 2.5)` next to `TYPESAFE_THRESHOLDS` (same style comment: calibrated probabilities, not tuned yet — run `model_hint replay --backend router` to tune).
- `BACKENDS = ("open-jev", "typesafe", "router")`.
- In `backend()`, after the `open-jev` branch:

```python
if name == "router":
    url = env.get("AI_MODEL_ROUTER_URL") or env.get("ANTHROPIC_BASE_URL", "").rstrip("/")
    if not url:
        raise OpenJevError("set AI_MODEL_ROUTER_URL (or ANTHROPIC_BASE_URL) to use the router backend")
    return Backend(name, url + "/v1/systemone", model or "Joey 1",
                   env.get("AI_MODEL_ROUTER_API_KEY") or env.get("ANTHROPIC_AUTH_TOKEN") or None,
                   _thresholds(env.get("JEV_EFFORT_THRESHOLDS"), ROUTER_THRESHOLDS))
```

- [ ] **Step 4: Run tests to verify they pass**

Run: `cd claude/.claude/scripts/model_hint && python3 -m unittest tests.test_backend -v`
Expected: PASS (all, including the pre-existing ones)

- [ ] **Step 5: Commit**

```bash
git add claude/.claude/scripts/model_hint/openjev.py claude/.claude/scripts/model_hint/tests/test_backend.py
git commit -m "feat(model_hint): add router backend resolving Joey 1 on the AI Model Router"
```

---

### Task 2: Required-key check for keyed backends

**Files:**
- Modify: `claude/.claude/scripts/model_hint/openjev.py` (`ask()`, the typesafe-only check)
- Modify: `claude/.claude/scripts/model_hint/__main__.py:103-108` (`_asker`)
- Modify: `claude/.claude/scripts/model_hint/tests/test_backend.py`

**Interfaces:**
- Consumes: Task 1's `router` backend.
- Produces: `REQUIRED_KEY: dict[str, str]` module constant in `openjev.py` mapping backend name → env var name, `{"typesafe": "TYPESAFE_API_KEY", "router": "AI_MODEL_ROUTER_API_KEY"}`; used by both `ask()` and `_asker`.

- [ ] **Step 1: Write the failing tests**

In `tests/test_backend.py`:

```python
def test_router_without_key_fails_before_network(self):
    os.environ.update(JEV_BACKEND="router", AI_MODEL_ROUTER_URL=closed_port_url())
    with self.assertRaisesRegex(OpenJevError, "AI_MODEL_ROUTER_API_KEY"):
        ask("S")

def test_router_sends_bearer_and_model(self):
    os.environ.update(JEV_BACKEND="router", AI_MODEL_ROUTER_API_KEY="secret")
    with StubOpenJev([R]) as stub:
        os.environ["AI_MODEL_ROUTER_URL"] = stub.url
        reading = ask("S")
    self.assertEqual(stub.requests[0]["model"], "Joey 1")
    self.assertEqual(stub.headers[0].get("Authorization"), "Bearer secret")
    self.assertEqual(reading.effort_thresholds, ROUTER_THRESHOLDS)
```

Note `test_router_without_key_fails_before_network` must pass the closed-port URL to prove the check happens *before* any network attempt; `test_router_sends_bearer_and_model` resolves the URL from the environment, the way the worker actually runs.

- [ ] **Step 2: Run tests to verify they fail**

Run: `cd claude/.claude/scripts/model_hint && python3 -m unittest tests.test_backend -v`
Expected: FAIL — keyless router `ask("S")` currently attempts the network (timeout/refused `OpenJevError`, not the "AI_MODEL_ROUTER_API_KEY" message)

- [ ] **Step 3: Implement in `openjev.py` and `__main__.py`**

- In `openjev.py`, add near the other constants:

```python
REQUIRED_KEY = {"typesafe": "TYPESAFE_API_KEY", "router": "AI_MODEL_ROUTER_API_KEY"}
```

- In `ask()`, replace the typesafe-only block with:

```python
required = REQUIRED_KEY.get(target.name)
if required and not target.api_key:
    raise OpenJevError(f"{required} is not set")
```

(The header-sending code below it already sends the Bearer header whenever `api_key` is set — no change.)

- In `__main__.py` `_asker`, replace the typesafe-only check with:

```python
required = REQUIRED_KEY.get(using.name)
if required and not using.api_key:
    sys.exit(f"model_hint: set {required} to use the {using.name} backend")
```

and import `REQUIRED_KEY` from `openjev`.

- [ ] **Step 4: Run tests to verify they pass, and smoke the CLI**

Run: `cd claude/.claude/scripts/model_hint && python3 -m unittest discover -s tests -t . && env -u AI_MODEL_ROUTER_API_KEY JEV_BACKEND=router python3 __main__.py replay /dev/null; echo "exit=$?"`
Expected: all tests PASS; the replay run prints `model_hint: set AI_MODEL_ROUTER_API_KEY to use the router backend` and `exit=1`

- [ ] **Step 5: Commit**

```bash
git add claude/.claude/scripts/model_hint/openjev.py claude/.claude/scripts/model_hint/__main__.py claude/.claude/scripts/model_hint/tests/test_backend.py
git commit -m "feat(model_hint): require a key for the router backend, generalize the keyed-backend check"
```

---

### Task 3: Fix the stale `OPENJEV_URL` override and document the backend

**Files:**
- Modify: `~/.claude/settings.json` (env block, one line — outside this repo)
- Modify: `README.md` ("Claude Code Model Hint" section, backends and thresholds bullets)

**Interfaces:**
- Consumes: Task 1–2 backend behaviour, for the README wording.
- Produces: open-jev resolving to its local default again; user-facing docs listing three backends.

- [ ] **Step 1: Remove the stale override from `~/.claude/settings.json`**

Delete the line `"OPENJEV_URL": "https://ai-model-router-api.eu.foundations.prod.int.hellofresh.io/v1/systemone",` from the `env` block. `JEV_BACKEND` stays `"open-jev"`.

- [ ] **Step 2: Verify settings.json is still valid JSON and open-jev resolves to its default**

Run: `python3 -m json.tool ~/.claude/settings.json > /dev/null && echo ok && env -u OPENJEV_URL python3 -c "import sys; sys.path.insert(0, '/Users/oc/dotfiles/claude/.claude/scripts/model_hint'); from openjev import backend; print(backend().url)"`
Expected: `ok` then `http://127.0.0.1:8791/v1/systemone`

- [ ] **Step 3: Update the README "Claude Code Model Hint" section**

- Change "pick with `JEV_BACKEND`; both speak" to "all three speak".
- After the `typesafe` bullet, add: `router`: HelloFresh AI Model Router's decision model `Joey 1` at `AI_MODEL_ROUTER_URL` (default `ANTHROPIC_BASE_URL` + `/v1/systemone`). Needs `AI_MODEL_ROUTER_API_KEY` (falls back to `ANTHROPIC_AUTH_TOKEN`); without it the hint hides.
- In the thresholds bullet, note the router starts at plain rounding (`0.5,1.5,2.5`), not tuned yet.

- [ ] **Step 4: Commit**

```bash
git add README.md
git commit -m "docs: document the router Jev backend and its thresholds"
```

(`~/.claude/settings.json` is outside the repo and is not committed.)

---

## Post-completion (not a task, not committed)

- Live smoke: in a fresh Claude Code session, `JEV_BACKEND=router python3 ~/.claude/scripts/model_hint replay <a real transcript>` — the replay output shows whether `(0.5, 1.5, 2.5)` reads high or low; tuning thresholds is a separate change (see the tuning report precedent, `docs/superpowers/reports/2026-10-21-model-hint-tuning.md`).
- To switch the status line to the router backend: set `"JEV_BACKEND": "router"` in `~/.claude/settings.json`'s env block (user's call at usage time; open-jev stays the default per the spec).
