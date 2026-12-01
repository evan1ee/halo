#!/usr/bin/env python3
"""Unit tests for infra/review (seed.py, check.py, review_common.py; D146): settings parsing, passwords never printed, the sample
content, and a seed run twice against an in-memory homeserver (nothing is duplicated, nothing is left signed in)."""
from __future__ import annotations

import hashlib
import hmac
import io
import os
import re
import stat
import sys
import tempfile
import unittest
import urllib.parse
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "infra" / "review"))
import check  # noqa: E402
import review_common as rc  # noqa: E402
import seed  # noqa: E402

ADMIN = "admin-token-do-not-print"


class FakeServer(rc.Client):
    """Just enough of a homeserver for seed.py and check.py."""

    def __init__(self) -> None:
        super().__init__("http://fake")
        self.users: dict[str, str] = {}
        self.tokens: dict[str, tuple[str, str]] = {}  # token -> (user id, device id)
        self.names: dict[str, str] = {}
        self.rooms: dict[str, dict] = {}
        self.data: dict[tuple[str, str], dict] = {}
        self.counter = 0

    def _id(self, prefix: str) -> str:
        self.counter += 1
        return f"{prefix}{self.counter}"

    def request(self, method, path, body=None, token=None, raw=None, ctype="application/json"):  # noqa: C901
        path, _, query = path.partition("?")
        path = urllib.parse.unquote(path)
        if path.startswith("/_synapse/admin/v2/users/"):
            if token != ADMIN:
                return 403, {}
            mxid = path.rsplit("/", 1)[1]
            if method == "GET":
                return (200, {}) if mxid in self.users else (404, {})
            self.users[mxid] = body["password"]
            self.names[mxid] = body["displayname"]
            return 200, {}
        if path == "/_matrix/client/versions":
            return 200, {"versions": ["v1.11"]}
        if path == "/_matrix/media/v3/upload":
            return 200, {"content_uri": "mxc://fake/" + self._id("m")}
        if not path.startswith(rc.CLIENT):
            return 404, {}
        path = path[len(rc.CLIENT):]
        if path == "/login":
            mxid = "@%s:fake" % body["identifier"]["user"]
            if self.users.get(mxid) != body["password"]:
                return 403, {"errcode": "M_FORBIDDEN"}
            tok = self._id("tok")
            self.tokens[tok] = (mxid, self._id("DEV"))
            return 200, {"access_token": tok, "user_id": mxid, "device_id": self.tokens[tok][1]}
        if token not in self.tokens:
            return 401, {}
        me = self.tokens[token][0]
        if path == "/logout":
            del self.tokens[token]
            return 200, {}
        if path == "/account/whoami":
            return 200, {"user_id": me, "device_id": self.tokens[token][1]}
        if path == "/devices":
            return 200, {"devices": [{"device_id": d} for u, d in self.tokens.values() if u == me]}
        if m := re.fullmatch(r"/profile/(.+)/displayname", path):
            if method == "PUT":
                self.names[m[1]] = body["displayname"]
                return 200, {}
            return 200, {"displayname": self.names.get(m[1], "")}
        if path == "/joined_rooms":
            return 200, {"joined_rooms": [r for r, v in self.rooms.items() if me in v["joined"]]}
        if path == "/createRoom":
            rid = "!" + self._id("room") + ":fake"
            state = {(e["type"], e["state_key"]): e["content"] for e in body["initial_state"]}
            if "name" in body:
                state[("m.room.name", "")] = {"name": body["name"]}
            self.rooms[rid] = {"state": state, "events": [], "joined": {me}, "invited": set(body["invite"])}
            return 200, {"room_id": rid}
        if m := re.fullmatch(r"/join/(.+)", path):
            room = self.rooms[m[1]]
            if me not in room["joined"] and me not in room["invited"]:
                return 403, {}
            room["joined"].add(me)
            return 200, {}
        if m := re.fullmatch(r"/rooms/([^/]+)/state/([^/]+)/(.*)", path):
            room = self.rooms[m[1]]
            if me not in room["joined"]:
                return 403, {}
            if method == "PUT":
                room["state"][(m[2], m[3])] = body
                room["events"].append({"type": m[2], "state_key": m[3], "content": body, "event_id": self._id("$e")})
                return 200, {"event_id": room["events"][-1]["event_id"]}
            return (200, room["state"][(m[2], m[3])]) if (m[2], m[3]) in room["state"] else (404, {})
        if m := re.fullmatch(r"/rooms/([^/]+)/send/([^/]+)/[^/]+", path):
            room = self.rooms[m[1]]
            if me not in room["joined"]:
                return 403, {}
            ev = {"type": m[2], "content": body, "sender": me, "event_id": self._id("$e")}
            room["events"].append(ev)
            return 200, {"event_id": ev["event_id"]}
        if m := re.fullmatch(r"/user/([^/]+)/account_data/(.+)", path):
            if method == "PUT":
                self.data[(m[1], m[2])] = body
                return 200, {}
            return (200, self.data[(m[1], m[2])]) if (m[1], m[2]) in self.data else (404, {})
        if path == "/sync":
            joined = {}
            for rid, room in self.rooms.items():
                if me in room["joined"]:
                    state = [{"type": t, "state_key": k, "content": c} for (t, k), c in room["state"].items()]
                    joined[rid] = {"state": {"events": state}, "timeline": {"events": [e for e in room["events"] if "state_key" not in e]}}
            acct = [{"type": t, "content": c} for (u, t), c in self.data.items() if u == me]
            return 200, {"rooms": {"join": joined}, "account_data": {"events": acct}}
        return 404, {}


def make_seeder(server: FakeServer, env_file: str, env: dict[str, str], logs: list[str]) -> seed.Seeder:
    return seed.Seeder(env, env_file, server, "fake", log=logs.append)


class Settings(unittest.TestCase):
    def test_parse_env(self) -> None:
        self.assertEqual(rc.parse_env('# c\nexport A=1\nB="two words"\nC=\n\nbad line\nD=x=y\n'),
                         {"A": "1", "B": "two words", "C": "", "D": "x=y"})

    def test_append_env_is_private_and_keeps_existing_lines(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "review.env")
            Path(path).write_text("REVIEW_SERVER=x")  # no trailing newline
            os.chmod(path, 0o644)
            rc.append_env(path, "REVIEW_PASSWORD", "s3cret")
            self.assertEqual(rc.parse_env(Path(path).read_text()), {"REVIEW_SERVER": "x", "REVIEW_PASSWORD": "s3cret"})
            self.assertEqual(stat.S_IMODE(os.stat(path).st_mode), 0o600)

    def test_registration_mac_matches_the_documented_formula(self) -> None:
        expected = hmac.new(b"sec", b"n\x00u\x00p\x00notadmin", hashlib.sha1).hexdigest()
        self.assertEqual(rc.registration_mac("sec", "n", "u", "p"), expected)

    def test_server_name(self) -> None:
        self.assertEqual(rc.server_name_for("https://matrix.example.org/"), "matrix.example.org")
        self.assertEqual(rc.server_name_for("example.org"), "example.org")
        self.assertEqual(rc.server_name_for("http://localhost:8008", "halo.localhost"), "halo.localhost")

    def test_discovery_prefers_the_advertised_base_url(self) -> None:
        seen = []

        def opener(url: str):
            seen.append(url)
            return 200, {"m.homeserver": {"base_url": "https://matrix.example.org/"}}

        self.assertEqual(rc.discover("example.org", opener), "https://matrix.example.org")
        self.assertEqual(seen, ["https://example.org/.well-known/matrix/client"])
        self.assertEqual(rc.discover("https://h.example.org/", lambda u: (404, {})), "https://h.example.org")

    def test_missing_settings_exit_2_without_values(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "review.env")
            Path(path).write_text("REVIEW_SERVER=https://x.example\nREVIEW_PASSWORD=hunter2hunter2\n")
            env, problems = seed.load_settings(path)
            self.assertTrue(problems)
            self.assertIn("REVIEW_USER", problems[0])
            self.assertIn("REVIEW_ADMIN_TOKEN or REVIEW_REGISTRATION_SECRET", problems[0])
            self.assertNotIn("hunter2", problems[0])
            old = os.environ.get("HALO_REVIEW_ENV")
            os.environ["HALO_REVIEW_ENV"] = path
            err = io.StringIO()
            try:
                with redirect_stderr(err):
                    self.assertEqual(seed.main([]), 2)
                    self.assertEqual(check.main(), 2)
            finally:
                os.environ.pop("HALO_REVIEW_ENV") if old is None else os.environ.update(HALO_REVIEW_ENV=old)
            self.assertNotIn("hunter2", err.getvalue())

    def test_dry_run_plans_without_contacting_or_showing_secrets(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "review.env")
            Path(path).write_text(f"REVIEW_SERVER=https://x.example\nREVIEW_USER=halo-review\nREVIEW_ADMIN_TOKEN={ADMIN}\n"
                                  "REVIEW_PASSWORD=hunter2hunter2\n")
            old = os.environ.get("HALO_REVIEW_ENV")
            os.environ["HALO_REVIEW_ENV"] = path
            out = io.StringIO()
            try:
                with redirect_stdout(out):
                    self.assertEqual(seed.main(["--dry-run"]), 0)
            finally:
                os.environ.pop("HALO_REVIEW_ENV") if old is None else os.environ.update(HALO_REVIEW_ENV=old)
            self.assertIn("halo-review-maya", out.getvalue())
            self.assertNotIn("hunter2", out.getvalue())
            self.assertNotIn(ADMIN, out.getvalue())


class Content(unittest.TestCase):
    def test_every_sample_account_is_named_as_a_sample_and_prefixed(self) -> None:
        for user, display in rc.SAMPLE_ACCOUNTS.values():
            self.assertTrue(user.startswith(rc.PREFIX))
            self.assertIn("Halo sample", display)

    def test_steps_are_consistent(self) -> None:
        keys = [r["key"] for r in rc.ROOMS]
        self.assertEqual(len(keys), len(set(keys)))
        for room in rc.ROOMS:
            ids = [s["id"] for s in room["steps"]]
            self.assertEqual(len(ids), len(set(ids)))
            self.assertIn(room["owner"], rc.SAMPLE_ACCOUNTS)
            for member in room["members"]:
                self.assertIn(member, rc.SAMPLE_ACCOUNTS)
            for i, step in enumerate(room["steps"]):
                self.assertIn(step["sender"], rc.SAMPLE_ACCOUNTS)
                if "to" in step:  # a reply or reaction points at an earlier step
                    self.assertIn(step["to"], ids[:i])
        kinds = {s["kind"] for r in rc.ROOMS for s in r["steps"]}
        self.assertTrue({"text", "image", "reply", "reaction", "pack"} <= kinds)

    def test_pictures_are_png(self) -> None:
        for data in (rc.landscape_png(), rc.sticker_png((1, 2, 3))):
            self.assertTrue(data.startswith(b"\x89PNG\r\n\x1a\n"))


class SeedAgainstFakeServer(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        self.env_file = os.path.join(self.tmp.name, "review.env")
        Path(self.env_file).write_text(f"REVIEW_SERVER=http://fake\nREVIEW_USER=halo-review\nREVIEW_ADMIN_TOKEN={ADMIN}\n")
        self.server = FakeServer()
        self.logs: list[str] = []

    def tearDown(self) -> None:
        self.tmp.cleanup()

    def run_seed(self) -> None:
        make_seeder(self.server, self.env_file, rc.read_env(self.env_file), self.logs).run()

    def test_second_run_changes_nothing_and_no_device_stays(self) -> None:
        self.run_seed()
        snapshot = {rid: len(r["events"]) for rid, r in self.server.rooms.items()}
        users = dict(self.server.users)
        self.assertEqual(len(snapshot), 4)
        self.assertEqual(self.server.tokens, {})
        self.run_seed()
        self.assertEqual({rid: len(r["events"]) for rid, r in self.server.rooms.items()}, snapshot)
        self.assertEqual(self.server.users, users)
        self.assertEqual(self.server.tokens, {})
        self.assertEqual(len(self.server.users), 5)

    def test_passwords_are_written_to_the_file_and_never_logged(self) -> None:
        self.run_seed()
        env = rc.read_env(self.env_file)
        self.assertTrue(env["REVIEW_PASSWORD"] and env["REVIEW_SAMPLE_PASSWORD"])
        self.assertEqual(stat.S_IMODE(os.stat(self.env_file).st_mode), 0o600)
        everything = "\n".join(self.logs)
        for secret in (env["REVIEW_PASSWORD"], env["REVIEW_SAMPLE_PASSWORD"], ADMIN):
            self.assertNotIn(secret, everything)

    def test_a_run_that_stopped_halfway_resumes_without_duplicates(self) -> None:
        original = seed.Seeder.send_step
        calls = {"n": 0}

        def failing(self, *a, **k):  # the third event of the whole run fails
            calls["n"] += 1
            if calls["n"] == 4:
                raise rc.HttpError(500, "boom")
            return original(self, *a, **k)

        seed.Seeder.send_step = failing  # type: ignore[method-assign]
        try:
            with self.assertRaises(rc.HttpError):
                self.run_seed()
        finally:
            seed.Seeder.send_step = original  # type: ignore[method-assign]
        self.assertEqual(self.server.tokens, {})
        self.run_seed()
        group = [r for r in self.server.rooms.values() if r["state"].get(("m.room.name", ""), {}).get("name") == "Weekend trip (Halo sample)"]
        self.assertEqual(len(group), 1)
        self.assertEqual(len([e for e in group[0]["events"] if "state_key" not in e]), 6)
        self.assertEqual(len(self.server.rooms), 4)

    def test_existing_account_with_unknown_password_is_an_error_not_a_reset(self) -> None:
        self.server.users["@halo-review:fake"] = "someone-elses"
        with self.assertRaises(seed.SeedError):
            self.run_seed()
        self.assertEqual(self.server.users["@halo-review:fake"], "someone-elses")

    def test_check_passes_after_seed_and_fails_when_a_message_is_missing(self) -> None:
        self.run_seed()
        env = rc.read_env(self.env_file)
        env["REVIEW_SERVER"] = "http://fake"
        lines: list[str] = []
        orig = rc.discover
        rc.discover = lambda s, opener=None: "http://fake"  # type: ignore[assignment]
        orig_client = rc.Client
        try:
            check.rc.Client = lambda base: self.server  # type: ignore[assignment]
            self.assertEqual(check.run(env, log=lines.append), 0, lines)
            self.assertEqual(self.server.tokens, {})
            group = next(r for r in self.server.rooms.values() if r["state"].get(("m.room.name", ""), {}).get("name", "").startswith("Weekend"))
            group["events"] = [e for e in group["events"] if e["content"].get("m.relates_to", {}).get("rel_type") != "m.annotation"]
            lines.clear()
            self.assertEqual(check.run(env, log=lines.append), 1)
            self.assertTrue(any("g5" in line for line in lines))
        finally:
            rc.discover = orig  # type: ignore[assignment]
            check.rc.Client = orig_client  # type: ignore[assignment]


if __name__ == "__main__":
    unittest.main()
