from __future__ import annotations

import os
import unittest
from unittest import mock

from openjev import (OPENJEV_CONFIDENCE_FLOOR, OPENJEV_THRESHOLDS, ROUTER_CONFIDENCE_FLOOR,
                     ROUTER_THRESHOLDS, TYPESAFE_CONFIDENCE_FLOOR, TYPESAFE_THRESHOLDS, TYPESAFE_URL,
                     OpenJevError, ask, backend)
from stability import State, update
from tests.fixtures import StubOpenJev, closed_port_url, reading_response

R = reading_response({"haiku": .1, "sonnet": .7, "opus": .2}, [.1, .2, .6, .1], 2.0)
CLEAN = {k: "" for k in ("JEV_BACKEND", "JEV_MODEL", "JEV_EFFORT_THRESHOLDS", "OPENJEV_URL",
                         "TYPESAFE_URL", "TYPESAFE_API_KEY", "AI_MODEL_ROUTER_URL",
                         "AI_MODEL_ROUTER_API_KEY", "ANTHROPIC_BASE_URL", "ANTHROPIC_AUTH_TOKEN")}


class BackendTest(unittest.TestCase):
    def setUp(self):
        patcher = mock.patch.dict(os.environ, CLEAN)
        patcher.start()
        self.addCleanup(patcher.stop)

    def test_default_is_local_open_jev(self):
        b = backend()
        self.assertEqual((b.name, b.model, b.api_key, b.effort_thresholds),
                         ("open-jev", "open-jev", None, OPENJEV_THRESHOLDS))

    def test_typesafe_defaults(self):
        os.environ.update(JEV_BACKEND="TypeSafe", TYPESAFE_API_KEY="k")
        b = backend()
        self.assertEqual((b.name, b.url, b.model, b.api_key, b.effort_thresholds),
                         ("typesafe", TYPESAFE_URL, "jev-latest", "k", TYPESAFE_THRESHOLDS))

    def test_typesafe_sends_bearer_and_model(self):
        os.environ.update(JEV_BACKEND="typesafe", JEV_MODEL="jev-1.13.0", TYPESAFE_API_KEY="secret")
        with StubOpenJev([R]) as stub:
            os.environ["TYPESAFE_URL"] = stub.url
            reading = ask("S")
        self.assertEqual(stub.requests[0]["model"], "jev-1.13.0")
        self.assertEqual(stub.headers[0].get("Authorization"), "Bearer secret")
        self.assertEqual(reading.effort_thresholds, TYPESAFE_THRESHOLDS)

    def test_open_jev_sends_no_auth(self):
        with StubOpenJev([R]) as stub:
            ask("S", url=stub.url)
        self.assertNotIn("Authorization", stub.headers[0])
        self.assertEqual(stub.requests[0]["model"], "open-jev")

    def test_typesafe_without_key_fails_before_network(self):
        os.environ.update(JEV_BACKEND="typesafe", TYPESAFE_URL=closed_port_url())
        with self.assertRaisesRegex(OpenJevError, "TYPESAFE_API_KEY"):
            ask("S")

    def test_unknown_backend_raises(self):
        os.environ["JEV_BACKEND"] = "gpt"
        with self.assertRaises(OpenJevError):
            backend()

    def test_confidence_floor_follows_backend(self):
        os.environ.update(AI_MODEL_ROUTER_URL="https://router.example/v1/systemone",
                          AI_MODEL_ROUTER_API_KEY="k", TYPESAFE_API_KEY="k")
        self.assertEqual(backend().confidence_floor, OPENJEV_CONFIDENCE_FLOOR)
        self.assertEqual(backend("typesafe").confidence_floor, TYPESAFE_CONFIDENCE_FLOOR)
        self.assertEqual(backend("router").confidence_floor, ROUTER_CONFIDENCE_FLOOR)

    def test_router_defaults(self):
        os.environ.update(JEV_BACKEND="router", AI_MODEL_ROUTER_URL="https://router.example/v1/systemone",
                          AI_MODEL_ROUTER_API_KEY="k")
        b = backend()
        self.assertEqual((b.name, b.url, b.model, b.api_key, b.effort_thresholds),
                         ("router", "https://router.example/v1/systemone", "Joey 1", "k",
                          ROUTER_THRESHOLDS))

    def test_router_falls_back_to_anthropic_base_url(self):
        os.environ.update(JEV_BACKEND="router", ANTHROPIC_BASE_URL="https://gw.example/",
                          AI_MODEL_ROUTER_API_KEY="k")
        self.assertEqual(backend().url, "https://gw.example/v1/systemone")

    def test_router_without_any_url_raises(self):
        os.environ["JEV_BACKEND"] = "router"
        with self.assertRaisesRegex(OpenJevError, "AI_MODEL_ROUTER_URL"):
            backend()

    def test_router_uses_auth_token_as_key_fallback(self):
        os.environ.update(JEV_BACKEND="router", AI_MODEL_ROUTER_URL="https://router.example/v1/systemone",
                          ANTHROPIC_AUTH_TOKEN="tok")
        self.assertEqual(backend().api_key, "tok")

    def test_router_model_overridable(self):
        os.environ.update(JEV_BACKEND="router", JEV_MODEL="joey-2",
                          AI_MODEL_ROUTER_URL="https://router.example/v1/systemone",
                          AI_MODEL_ROUTER_API_KEY="k")
        self.assertEqual(backend().model, "joey-2")

    def test_router_threshold_override(self):
        # Regression pin: JEV_EFFORT_THRESHOLDS must override the router default like it does
        # for the other backends (covered indirectly before; made explicit on review).
        os.environ.update(JEV_BACKEND="router", JEV_EFFORT_THRESHOLDS="0.6,1.1,1.9",
                          AI_MODEL_ROUTER_URL="https://router.example/v1/systemone",
                          AI_MODEL_ROUTER_API_KEY="k")
        self.assertEqual(backend().effort_thresholds, (0.6, 1.1, 1.9))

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
        self.assertEqual(reading.confidence_floor, ROUTER_CONFIDENCE_FLOOR)

    def test_arguments_beat_environment(self):
        os.environ.update(JEV_BACKEND="typesafe", JEV_MODEL="jev-preview")
        b = backend("open-jev", "my-ckpt")
        self.assertEqual((b.name, b.model), ("open-jev", "my-ckpt"))

    def test_threshold_override_and_bad_values(self):
        os.environ["JEV_EFFORT_THRESHOLDS"] = "0.7,1.2,1.9"
        self.assertEqual(backend().effort_thresholds, (0.7, 1.2, 1.9))
        for bad in ("1,2", "a,b,c", "2,1,3"):
            os.environ["JEV_EFFORT_THRESHOLDS"] = bad
            self.assertEqual(backend().effort_thresholds, OPENJEV_THRESHOLDS)

    def test_thresholds_follow_the_reading(self):
        # Score 2.0: past every Open-Jev boundary (xhigh) but only "high" on TypeSafe's scale.
        with StubOpenJev([R]) as stub:
            local = ask("S", url=stub.url)
            os.environ.update(JEV_BACKEND="typesafe", TYPESAFE_API_KEY="k")
            hosted = ask("S", url=stub.url)
        self.assertEqual(update(State(), local).shown_effort, 3)
        self.assertEqual(update(State(), hosted).shown_effort, 2)


if __name__ == "__main__":
    unittest.main()
