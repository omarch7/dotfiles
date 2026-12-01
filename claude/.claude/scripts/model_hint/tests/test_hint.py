from __future__ import annotations

import os
import unittest
from unittest import mock

from hint import current_tier, effort_index, render_hint
from stability import State
from tests.fixtures import stripped_env

GREEN = "\033[38;2;152;195;121m"
AMBER = "\033[38;2;229;192;123m"
RED = "\033[38;2;224;108;117m"
BLUE_DIM = "\033[2;38;2;97;175;239m"
GRAY = "\033[38;5;245m"
RESET = "\033[0m"


def S(tier: str, lvl: int, p: float = .8, floor: float | None = None) -> State:
    rest = (1 - p) / 2
    probs = {t: (p if t == tier else rest) for t in ("haiku", "sonnet", "opus")}
    args = [probs, float(lvl), tier, lvl]
    if floor is not None:
        args.append(floor)
    return State(*args)


class HintTest(unittest.TestCase):
    def test_states(self):
        cases = [((S("sonnet", 2), "sonnet", 2), "✓ (Sonnet, GLM, DeepSeek) · high", GREEN),
                 ((S("sonnet", 2), "sonnet", 0), "⇡ (Sonnet, GLM, DeepSeek) · high", AMBER),
                 ((S("opus", 2), "haiku", 1), "⇡⇡ (Opus, Kimi Pro) · high", RED),
                 ((S("sonnet", 3), "sonnet", 0), "⇡⇡ (Sonnet, GLM, DeepSeek) · xhigh", RED),
                 ((S("haiku", 0), "opus", 2), "⇣ (Haiku, GLM Flash) · low", BLUE_DIM),
                 ((S("sonnet", 3), "opus", 1), "⇡ (Sonnet, GLM, DeepSeek) · xhigh", AMBER),
                 ((S("opus", 3), "opus", 4), "⇣ (Opus, Kimi Pro) · xhigh", BLUE_DIM),
                 ((S("opus", 2), "sonnet", None), "⇡ (Opus, Kimi Pro) · high", AMBER),
                 ((S("sonnet", 0), "sonnet", None), "✓ (Sonnet, GLM, DeepSeek) · low", GREEN),
                 ((S("opus", 2, p=.40), "sonnet", 2), "⇡ (Opus, Kimi Pro) · high", GRAY),
                 ((S("opus", 2, p=.50), "sonnet", 2), "⇡ (Opus, Kimi Pro) · high", AMBER),
                 # the grey threshold is the state's own confidence floor, not a global constant
                 ((S("opus", 2, p=.42), "sonnet", 2), "⇡ (Opus, Kimi Pro) · high", GRAY),
                 ((S("opus", 2, p=.42, floor=.40), "sonnet", 2), "⇡ (Opus, Kimi Pro) · high", AMBER),
                 ((S("opus", 2, p=.38, floor=.40), "sonnet", 2), "⇡ (Opus, Kimi Pro) · high", GRAY)]
        for args, text, colour in cases:
            with self.subTest(text=text, args=args[1:]):
                coloured, plain = render_hint(*args)
                self.assertEqual(plain, text)
                self.assertEqual(coloured, colour + text + RESET)
                self.assertNotIn("\033", plain)

    def test_green_label_shape(self):
        self.assertEqual(render_hint(S("sonnet", 2), "sonnet", 2)[1],
                         "✓ (Sonnet, GLM, DeepSeek) · high")

    def test_parsers(self):
        self.assertEqual(current_tier("claude-opus-5-5"), "opus")
        self.assertEqual(current_tier("eu.anthropic.claude-sonnet-4-6"), "sonnet")
        self.assertEqual(current_tier("claude-haiku-5-5"), "haiku")
        self.assertIsNone(current_tier("qwen3-coder"))
        self.assertIsNone(current_tier(None))
        self.assertEqual(effort_index("max"), 4)
        self.assertEqual(effort_index("xhigh"), 3)
        self.assertIsNone(effort_index(None))
        self.assertIsNone(effort_index("turbo"))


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

    def test_current_tier_decodes_gateway_router_ids(self):
        # the id Claude Code's gateway form reports: claude-router-<hex of display name>[1m]
        with mock.patch.dict(os.environ, stripped_env()):
            self.assertEqual(current_tier("claude-router-474c4d20352e3320466c617368[1m]"), "haiku")
            self.assertEqual(
                current_tier("claude-router-436c6175646520536f6e6e657420352e35"), "sonnet")  # "Claude Sonnet 5.5"


if __name__ == "__main__":
    unittest.main()
