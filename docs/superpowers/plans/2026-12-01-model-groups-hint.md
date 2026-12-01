# Model Groups Hint Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make the status-line model hint work and speak in model *classes* when running non-Anthropic router models (DeepSeek, GLM, Kimi, …), with effort as the headline.

**Architecture:** A new `classes.py` holds a seed table (model id → tier class) parsed from `JEV_MODEL_CLASSES` env overrides; `hint.current_tier()` resolves through it with the existing substring rule as fallback; `render_hint` renders class-context labels with parenthetical examples. The decision model, stability, cache, and CLI flow are untouched.

**Tech Stack:** Python 3 stdlib only, unittest suite in `model_hint/tests/`.

**Spec:** `docs/superpowers/specs/2026-12-01-model-groups-design.md`

## Global Constraints

- Work on branch `feature/model-groups-hint` off `master` (not a worktree of the merged router branch).
- Class values are exactly `haiku`, `sonnet`, `opus` (same strings as `TIER_ORDER` keys in `stability.py`).
- Python stdlib only — no new dependencies.
- Never modify `~/.claude/settings.json`.
- Every test that can observe the environment must use `stripped_env()` from `tests/fixtures.py` (the user's shell exports `JEV_BACKEND=router`); `JEV_MODEL_CLASSES` joins `BACKEND_ENV_VARS` in Task 1.
- Commit messages end with `Co-Authored-By: Claude Code <noreply@anthropic.com>`.

## Review Focus

Inputs the spec implies but no single test above exercises; each is pinned by the test named here:

1. `JEV_MODEL_CLASSES` entries with stray spaces and mixed case (`" GLM 5.3 = Sonnet "`) must normalise and apply — `test_parse_overrides_parses_and_normalises` (Task 1).
2. An override value that is not a class (`"GLM 5.3=mistral"`) must be ignored, not crash or poison the table — `test_parse_overrides_ignores_malformed` (Task 1).
3. An override must beat the seed for the same model (`DeepSeek V4 Pro=opus` wins over seed `sonnet`) — `test_class_for_env_override_merges_over_seed` (Task 1).
4. A statusline model id differing only in case (`"glm 5.3"`) must still class — `test_class_for_exact_match_is_case_insensitive` (Task 1).
5. An unknown model id (in neither table nor substring rule) must keep the hint hidden, not render garbage — `test_current_tier_unknown_is_none` (Task 2).

---

### Task 1: `classes.py` — seed table, override parsing, lookup

**Files:**
- Create: `claude/.claude/scripts/model_hint/classes.py`
- Test: `claude/.claude/scripts/model_hint/tests/test_classes.py`
- Modify: `claude/.claude/scripts/model_hint/tests/fixtures.py` (add `JEV_MODEL_CLASSES` to `BACKEND_ENV_VARS`)

**Interfaces:**
- Consumes: `stripped_env` from `tests/fixtures.py`.
- Produces (Task 2 consumes these):
  - `SEED: dict[str, str]` — lowercase model id → class.
  - `parse_overrides(raw: str | None) -> dict[str, str]` — `"Name=class,..."` → lowercase-keyed dict; ignores malformed entries; `{}` for `None`/empty.
  - `class_for(model_id: str | None, overrides: dict[str, str] | None = None) -> str | None` — exact case-insensitive lookup; when `overrides` is None, reads `os.environ.get("JEV_MODEL_CLASSES")`; returns None for unknown.

- [ ] **Step 1: Write the failing tests** in `tests/test_classes.py`:

```python
class ParseOverridesTest(unittest.TestCase):
    def test_parse_overrides_parses_and_normalises(self):
        self.assertEqual(parse_overrides(" GLM 5.3 = Sonnet , Kimi K3=opus "),
                         {"glm 5.3": "sonnet", "kimi k3": "opus"})
    def test_parse_overrides_ignores_malformed(self):
        self.assertEqual(parse_overrides("GLM 5.3=mistral, oops, =sonnet, DeepSeek V4 Pro="), {})
        self.assertEqual(parse_overrides(None), {})
        self.assertEqual(parse_overrides(""), {})

class ClassForTest(unittest.TestCase):
    def test_class_for_exact_match_is_case_insensitive(self):
        self.assertEqual(class_for("GLM 5.3"), "sonnet")
        self.assertEqual(class_for("deepseek v4 pro"), "sonnet")
        self.assertEqual(class_for("KIMI K3.1 PRO"), "opus")
    def test_class_for_unknown_is_none(self):
        self.assertIsNone(class_for("Some Other Model"))
        self.assertIsNone(class_for(None)); self.assertIsNone(class_for(""))
    def test_class_for_substring_names_are_not_its_job(self):
        self.assertIsNone(class_for("Claude Sonnet 5.5"))  # substring rule lives in hint.current_tier
    def test_class_for_env_override_merges_over_seed(self):
        with mock.patch.dict(os.environ, stripped_env(JEV_MODEL_CLASSES="DeepSeek V4 Pro=opus")):
            self.assertEqual(class_for("DeepSeek V4 Pro"), "opus")
            self.assertEqual(class_for("GLM 5.3"), "sonnet")   # seed still applies
    def test_class_for_explicit_overrides_beat_seed(self):
        self.assertEqual(class_for("GLM 5.3", overrides={"glm 5.3": "opus"}), "opus")
```

Seed values to encode (exact, from the spec):

```python
SEED = {
    "fast": "haiku", "deepseek v4 flash": "haiku", "deepseek v4.1 flash": "haiku",
    "glm 5.3 flash": "haiku", "gpt-6 luna": "haiku",
    "smart": "sonnet", "deepseek v4 pro": "sonnet", "glm 5.3": "sonnet",
    "kimi k3": "sonnet", "gpt-6.1 sol": "sonnet",
    "heavy": "opus", "kimi k3.1 pro": "opus", "gpt-6.1 terra": "opus", "gpt-6.2 sol": "opus",
}
```

- [ ] **Step 2: Run tests to verify they fail** — `cd /Users/oc/dotfiles/claude/.claude/scripts/model_hint && python3 -m unittest tests.test_classes -v` → FAIL (`ModuleNotFoundError`/ImportError).

- [ ] **Step 3: Implement `classes.py`** — module docstring "Map router model ids to the three tiers the decision model ranks."; `SEED` as above; `parse_overrides` splitting on `","`, stripping and lowercasing each side, keeping only entries with exactly one `=` and a class in `("haiku", "sonnet", "opus")`; `class_for` merging `{**SEED, **overrides}` (or seed + env-parsed overrides) and looking up `(model_id or "").strip().lower()`.

- [ ] **Step 4: Add `JEV_MODEL_CLASSES` to `BACKEND_ENV_VARS`** in `tests/fixtures.py` (one line in the tuple).

- [ ] **Step 5: Run tests to verify they pass** — `python3 -m unittest tests.test_classes -v` → PASS; also `python3 -m unittest discover tests` → all green (fixtures change must not disturb other tests).

- [ ] **Step 6: Commit**

```bash
git add claude/.claude/scripts/model_hint/classes.py claude/.claude/scripts/model_hint/tests/test_classes.py claude/.claude/scripts/model_hint/tests/fixtures.py
git commit -m "feat(model_hint): model-class table with JEV_MODEL_CLASSES override"
```

### Task 2: `current_tier()` resolves through the class table

**Files:**
- Modify: `claude/.claude/scripts/model_hint/hint.py` (`current_tier`, lines 19–21)
- Test: `claude/.claude/scripts/model_hint/tests/test_hint.py` (new test class)

**Interfaces:**
- Consumes: `class_for` from `classes.py` (Task 1); existing `TIER_ORDER` import from `stability.py`.
- Produces: `current_tier(model_id: str | None) -> str | None` — signature and callers unchanged (`__main__.cmd_render` untouched).

- [ ] **Step 1: Write the failing tests** — new class in `tests/test_hint.py`:

```python
class CurrentTierTest(unittest.TestCase):
    def test_router_models_class_via_table(self):
        with mock.patch.dict(os.environ, stripped_env()):
            self.assertEqual(current_tier("GLM 5.3"), "sonnet")
            self.assertEqual(current_tier("Kimi K3.1 Pro"), "opus")
            self.assertEqual(current_tier("DeepSeek V4 Flash"), "haiku")
    def test_anthropic_substring_rule_unchanged(self):
        with mock.patch.dict(os.environ, stripped_env()):
            self.assertEqual(current_tier("Claude Sonnet 5.5"), "sonnet")
            self.assertEqual(current_tier("claude-opus-5-5"), "opus")
    def test_env_override_flows_through(self):
        with mock.patch.dict(os.environ, stripped_env(JEV_MODEL_CLASSES="Claude Sonnet 5.5=opus")):
            self.assertEqual(current_tier("Claude Sonnet 5.5"), "opus")
    def test_current_tier_unknown_is_none(self):
        with mock.patch.dict(os.environ, stripped_env()):
            self.assertIsNone(current_tier("totally-unknown-model"))
```

- [ ] **Step 2: Run to verify failure** — `python3 -m unittest tests.test_hint -v` → FAIL (router models return None today).

- [ ] **Step 3: Implement** — `current_tier` returns `class_for(model_id)` if truthy, else the existing substring expression. Import `class_for` from `classes`.

- [ ] **Step 4: Run to verify pass** — `python3 -m unittest tests.test_hint -v` → PASS.

- [ ] **Step 5: Commit**

```bash
git add claude/.claude/scripts/model_hint/hint.py claude/.claude/scripts/model_hint/tests/test_hint.py
git commit -m "feat(model_hint): resolve the current model through the class table"
```

### Task 3: Class-context labels with parenthetical examples

**Files:**
- Modify: `claude/.claude/scripts/model_hint/hint.py` (`TIER_LABEL` → `CLASS_EXAMPLES`, `render_hint`)
- Test: `claude/.claude/scripts/model_hint/tests/test_hint.py` (update existing label expectations)
- Modify: `README.md` (model-hint legend/labels)

**Interfaces:**
- Consumes: `CLASS_EXAMPLES: dict[str, str]` — `{"haiku": "(Haiku, GLM Flash)", "sonnet": "(Sonnet, GLM, DeepSeek)", "opus": "(Opus, Kimi Pro)"}`.
- Produces: `render_hint(state, cur_tier, cur_effort) -> tuple[str, str]` unchanged signature; `plain` becomes `f"{marker} {CLASS_EXAMPLES[rec_tier]} · {EFFORT_NAMES[rec_effort]}"` where marker is `✓` / `⇡` / `⇡⇡` / `⇣` per the existing dm/de branching (green `✓` now also carries the label, replacing "right fit").

- [ ] **Step 1: Update `tests/test_hint.py` label expectations** — every existing `render_hint` assertion's expected plain text becomes `marker + " " + CLASS_EXAMPLES[rec_tier] + " · " + effort-name`, e.g. a sonnet/medium rec asserts `⇡ (Sonnet, GLM, DeepSeek) · medium`; the green case asserts `✓ (Sonnet, GLM, DeepSeek) · high` rather than `✓ right fit`. Add one assertion pinning the exact green shape verbatim:

```python
self.assertEqual(plain, "✓ (Sonnet, GLM, DeepSeek) · high")
```

- [ ] **Step 2: Run to verify failure** — `python3 -m unittest tests.test_hint -v` → FAIL on the label texts.

- [ ] **Step 3: Implement in `hint.py`** — replace `TIER_LABEL` with `CLASS_EXAMPLES` (values above); in `render_hint`, build `target = f"{CLASS_EXAMPLES[rec_tier]} · {EFFORT_NAMES[rec_effort]}"` (dropping the `cur_effort is None` special case — the label is class-shaped either way) and prefix `✓`/`⇡`/`⇡⇡`/`⇣` per the existing branches. Keep the confidence-floor grey override exactly as-is.

- [ ] **Step 4: Update `README.md`** — in the model-hint section, replace the sample hint labels with the four new shapes and add a `JEV_MODEL_CLASSES` row to the environment-variable documentation (one line: overrides/extends the model→class table, format `"Name=class,..."`).

- [ ] **Step 5: Run the full suite** — `cd /Users/oc/dotfiles/claude/.claude/scripts/model_hint && python3 -m unittest discover tests` → all tests PASS.

- [ ] **Step 6: Live smoke** — render against the real statusline shape with a router model id and a fake cached state, confirm the hint prints (e.g. echo a statusline JSON with `"model": {"id": "GLM 5.3"}` into `python3 model_hint render` against a temp cache dir; expect a coloured label, not silence).

- [ ] **Step 7: Commit**

```bash
git add claude/.claude/scripts/model_hint/hint.py claude/.claude/scripts/model_hint/tests/test_hint.py README.md
git commit -m "feat(model_hint): class-context labels with model-group examples"
```
