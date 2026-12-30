#!/usr/bin/env python3
"""Unit tests for infra/dev/create-fixtures.py and scale-fixtures.py: settings that outlive their server are found and replaced, and
Docker commands keep the engine of the current context. No server or Docker needed."""
from __future__ import annotations

import contextlib
import importlib.util
import io
import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest import mock

DEV = Path(__file__).resolve().parent.parent / "infra/dev"


def load(name):
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), DEV / f"{name}.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


fixtures, scale = load("create-fixtures"), load("scale-fixtures")
P = fixtures.P


class Server:
    """Accounts by name; like register_new_matrix_user --exists-ok, making an existing one keeps its password."""

    def __init__(self, **accounts):
        self.accounts = accounts

    def ensure_user(self, name, password):
        self.accounts.setdefault(name, password)

    def login(self, name, password, server=None):
        if self.accounts.get(name) != password:
            raise fixtures.Failed("login failed: 403", 403)
        return f"token {name}"


class CreateFixtures(unittest.TestCase):
    def account(self, server, values):
        with mock.patch.multiple(fixtures, ensure_user=server.ensure_user, login=server.login), contextlib.redirect_stdout(io.StringIO()) as out:
            token = fixtures.account(values, P, "contracttester")
        return token, out.getvalue()

    def test_valid_account_is_kept(self):
        values = {P + "USER": "a", P + "PASSWORD": "secret"}
        self.assertEqual(self.account(Server(a="secret"), values), ("token a", ""))
        self.assertEqual(values, {P + "USER": "a", P + "PASSWORD": "secret"})

    def test_account_missing_from_a_new_database_is_made_with_the_stored_password(self):
        server, values = Server(), {P + "USER": "a", P + "PASSWORD": "secret"}
        self.account(server, values)
        self.assertEqual(server.accounts, {"a": "secret"})

    def test_refused_password_makes_a_new_account_without_printing_it(self):
        server, values = Server(contracttester="other"), {P + "USER": "contracttester", P + "PASSWORD": "secret"}
        _, out = self.account(server, values)
        self.assertNotEqual(values[P + "USER"], "contracttester")
        self.assertEqual(server.accounts[values[P + "USER"]], values[P + "PASSWORD"])
        self.assertNotIn(values[P + "PASSWORD"], out)

    def test_other_login_failures_are_not_taken_for_a_stale_account(self):
        with mock.patch.object(fixtures, "login", side_effect=fixtures.Failed("500", 500)), self.assertRaises(fixtures.Failed):
            fixtures.sign_in("a", "b")

    def test_only_rooms_the_accounts_are_not_in_are_dropped(self):
        values = {P + "TIMELINE_ROOM": "!t", P + "STICKER_ROOM": "!gone", P + "UNREAD_ROOM": "!u", P + "EMPTY_ROOM": "!e"}
        self.assertEqual(fixtures.drop_stale_rooms(values, {"!t", "!u"}, {"!e"}), ["STICKER_ROOM", "UNREAD_ROOM"])
        self.assertEqual(values, {P + "TIMELINE_ROOM": "!t", P + "EMPTY_ROOM": "!e"})

    def test_docker_keeps_the_endpoint_of_the_current_context(self):
        answer = subprocess.CompletedProcess([], 0, stdout="unix:///kiri.sock\n")
        with mock.patch.object(fixtures.subprocess, "run", return_value=answer), mock.patch.dict(os.environ, {"DOCKER_CONTEXT": "kiri"}):
            env = fixtures.docker_env()
        os.rmdir(env["DOCKER_CONFIG"])
        self.assertEqual(env["DOCKER_HOST"], "unix:///kiri.sock")
        self.assertNotIn("DOCKER_CONTEXT", env)


class ScaleState(unittest.TestCase):
    def state_after(self, call):
        with tempfile.TemporaryDirectory() as directory, mock.patch.object(scale, "DIR", directory), \
                mock.patch.object(scale, "call", call), contextlib.redirect_stdout(io.StringIO()):
            Path(directory, "state.json").write_text(json.dumps({"account scale300": True, "done 0": True}))
            Path(directory, "passwords.json").write_text(json.dumps({"scale300": "secret"}))
            values = scale.current_state().values
            return values, sorted(p.name.split("-")[0] for p in Path(directory).iterdir())

    def test_progress_is_kept_while_the_server_knows_the_account(self):
        values, _ = self.state_after(lambda *a, **k: {"access_token": "t"})
        self.assertIn("done 0", values)

    def test_progress_of_a_server_that_is_gone_is_set_aside(self):
        def refuse(*_, **__): raise scale.Failed(403, b"{}")
        values, files = self.state_after(refuse)
        self.assertEqual(values, {})
        self.assertEqual(files, ["passwords.json", "state.stale"])


if __name__ == "__main__":
    unittest.main()
