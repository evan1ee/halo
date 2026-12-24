#!/usr/bin/env python3
"""Makes the HaloUITests fixture rooms from the Mac, for runs on a phone whose test runner has no Local Network access.

    scripts/ui-fixtures.py prepare    # make the rooms (once, then reused) and tag "Low priority fixture chat" m.lowpriority
    scripts/ui-fixtures.py clean      # remove that tag again (the shared account keeps no tag)

Then run the UI tests with TEST_RUNNER_HALO_UI_TEST_FIXTURES=prepared, so the tests skip their own setup (`fixtureRoom` in
ios/UITests/HaloUITestCase.swift and `tagLowPriority` in ios/UITests/ChatListUITests.swift). The rooms, names and message counts are the same as the tests make themselves.
Settings: TEST_RUNNER_HALO_UI_TEST_HOMESERVER / _USER / _PASSWORD (the account the phone is signed in to). Values are never printed.
"""
from __future__ import annotations

import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid

ROOMS = [("Keyboard short chat", 3), ("Keyboard long room", 60), ("Link preview fixture chat", 1), ("Low priority fixture chat", 2)]
LOW_PRIORITY = "Low priority fixture chat"


def settings() -> tuple[str, str, str]:
    names = ("HOMESERVER", "USER", "PASSWORD")
    values = [os.environ.get(f"TEST_RUNNER_HALO_UI_TEST_{n}", "") for n in names]
    missing = [f"TEST_RUNNER_HALO_UI_TEST_{n}" for n, v in zip(names, values) if not v]
    if missing:
        print("ui-fixtures: missing " + ", ".join(missing), file=sys.stderr)
        sys.exit(2)
    server, user, password = values
    if "://" not in server:
        server = "http://" + server
    return server.rstrip("/"), user, password


def plan(rooms_by_name: dict[str, str]) -> list[tuple[str, int]]:
    """The fixture rooms the account doesn't have yet."""
    return [(name, count) for name, count in ROOMS if name not in rooms_by_name]


class Client:
    def __init__(self, base: str) -> None:
        self.base, self.token = base, None

    def call(self, method: str, path: str, body: dict | None = None) -> dict:
        data = json.dumps(body).encode() if body is not None else None
        request = urllib.request.Request(self.base + path, data=data, method=method, headers={"Content-Type": "application/json"})
        if self.token:
            request.add_header("Authorization", f"Bearer {self.token}")
        with urllib.request.urlopen(request, timeout=30) as response:
            raw = response.read()
        return json.loads(raw) if raw else {}


def q(value: str) -> str:
    return urllib.parse.quote(value, safe="")


def main(argv: list[str]) -> int:
    if len(argv) != 2 or argv[1] not in ("prepare", "clean"):
        print(__doc__.strip().splitlines()[0], file=sys.stderr)
        return 2
    base, user, password = settings()
    client = Client(base)
    login = client.call("POST", "/_matrix/client/v3/login", {
        "type": "m.login.password", "identifier": {"type": "m.id.user", "user": user}, "password": password,
        "initial_device_display_name": "Halo UI test fixtures"})
    client.token, me = login["access_token"], login["user_id"]
    try:
        rooms: dict[str, str] = {}
        for room in client.call("GET", "/_matrix/client/v3/joined_rooms").get("joined_rooms", []):
            try:
                name = client.call("GET", f"/_matrix/client/v3/rooms/{q(room)}/state/m.room.name").get("name")
            except urllib.error.HTTPError:
                continue
            if name:
                rooms.setdefault(name, room)
        if argv[1] == "prepare":
            for name, count in plan(rooms):
                room = client.call("POST", "/_matrix/client/v3/createRoom", {"name": name, "preset": "private_chat"})["room_id"]
                for index in range(1, count + 1):
                    if count <= 5:
                        time.sleep(0.5)
                    client.call("PUT", f"/_matrix/client/v3/rooms/{q(room)}/send/m.room.message/{uuid.uuid4()}",
                                {"msgtype": "m.text", "body": f"{name} {index}"})
                rooms[name] = room
                print(f"made {name} ({count} messages)")
        tag = f"/_matrix/client/v3/user/{q(me)}/rooms/{q(rooms[LOW_PRIORITY])}/tags/m.lowpriority" if LOW_PRIORITY in rooms else None
        if tag and argv[1] == "prepare":
            client.call("PUT", tag, {"order": 0.5})
            print(f"tagged {LOW_PRIORITY} low priority")
        elif tag:
            client.call("DELETE", tag)
            print(f"untagged {LOW_PRIORITY}")
    finally:
        client.call("POST", "/_matrix/client/v3/logout", {})
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
