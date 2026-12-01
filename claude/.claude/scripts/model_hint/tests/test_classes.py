from __future__ import annotations

import os
import unittest
from unittest import mock

from classes import class_for, decode_router_id, parse_overrides
from tests.fixtures import stripped_env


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
        self.assertIsNone(class_for(None))
        self.assertIsNone(class_for(""))

    def test_class_for_substring_names_are_not_its_job(self):
        self.assertIsNone(class_for("Claude Sonnet 5.5"))  # substring rule lives in hint.current_tier

    def test_class_for_env_override_merges_over_seed(self):
        with mock.patch.dict(os.environ, stripped_env(JEV_MODEL_CLASSES="DeepSeek V4 Pro=opus")):
            self.assertEqual(class_for("DeepSeek V4 Pro"), "opus")
            self.assertEqual(class_for("GLM 5.3"), "sonnet")   # seed still applies

    def test_class_for_explicit_overrides_beat_seed(self):
        self.assertEqual(class_for("GLM 5.3", overrides={"glm 5.3": "opus"}), "opus")

    def test_class_for_decodes_gateway_router_ids(self):
        # Claude Code's gateway list reports ids as claude-router-<hex of the display name>,
        # optionally with an ANSI-style [1m] suffix; the status line sees that form.
        self.assertEqual(decode_router_id("claude-router-474c4d20352e3320466c617368[1m]"), "GLM 5.3 Flash")
        self.assertEqual(decode_router_id("claude-router-474c4d20352e33"), "GLM 5.3")
        self.assertEqual(decode_router_id("GLM 5.3[1m]"), "GLM 5.3")
        self.assertEqual(decode_router_id("claude-sonnet-5-5"), "claude-sonnet-5-5")
        self.assertIsNone(decode_router_id(None))
        self.assertEqual(class_for("claude-router-474c4d20352e3320466c617368[1m]"), "haiku")
        self.assertEqual(class_for("GLM 5.3[1m]"), "sonnet")
        self.assertIsNone(class_for("claude-router-zz[1m]"))  # undecodable hex keeps the id unclassed


if __name__ == "__main__":
    unittest.main()
