#!/usr/bin/env python3
"""App Review acceptance check ("a fresh reviewer can sign in and see messages"): sign in as the reviewer the way the app does (server
found through .well-known), sync, assert the sample rooms and their messages are there, sign out and make sure no device is left.

    infra/review/check.py

Reads the same private settings file as seed.py (REVIEW_SERVER, REVIEW_USER, REVIEW_PASSWORD). Prints no password or token.
Exit codes: 0 all seen, 1 something missing or failed, 2 settings missing.
"""
from __future__ import annotations

import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import review_common as rc  # noqa: E402


def room_events(room: dict) -> list[dict]:
    return room.get("timeline", {}).get("events", [])


def state_events(room: dict) -> list[dict]:
    return room.get("state", {}).get("events", []) + [e for e in room_events(room) if "state_key" in e]


def verify(spec: dict, room: dict) -> list[str]:
    """What the reviewer's sync is missing for one sample room (empty list: all there)."""
    problems: list[str] = []
    key = spec["key"]
    states = state_events(room)
    if spec["name"] and not any(e["type"] == "m.room.name" and e["content"].get("name") == spec["name"] for e in states):
        problems.append(f"{key}: room name {spec['name']!r} not seen")
    if spec.get("encrypted") and not any(e["type"] == "m.room.encryption" for e in states):
        problems.append(f"{key}: encryption not enabled")
    events = room_events(room)
    by_type = lambda t: [e for e in events if e["type"] == t]  # noqa: E731
    messages = by_type("m.room.message")
    for step in spec["steps"]:
        kind = step["kind"]
        if kind == "text":
            ok = any(m["content"].get("body") == step["text"] for m in messages)
        elif kind == "image":
            ok = any(m["content"].get("msgtype") == "m.image" and m["content"].get("body") == step["text"] for m in messages)
        elif kind == "reply":
            ok = any(m["content"].get("body") == step["text"] and "m.in_reply_to" in m["content"].get("m.relates_to", {})
                     for m in messages)
        elif kind == "reaction":
            ok = any(e["content"].get("m.relates_to", {}).get("key") == step["key"] for e in by_type("m.reaction"))
        elif kind == "pack":
            ok = any(e["type"] == "m.image_pack" and e["content"].get("images") for e in states)
        else:
            ok = False
        if not ok:
            problems.append(f"{key}: step {step['id']} ({kind}) not visible")
    return problems


def find_rooms(joined: dict) -> dict[str, dict]:
    found: dict[str, dict] = {}
    for room in joined.values():
        for e in state_events(room):
            if e["type"] == rc.TAG_TYPE and e["content"].get("key"):
                found[e["content"]["key"]] = room
    return found


def run(env: dict[str, str], log=print) -> int:
    client = rc.Client(rc.discover(env["REVIEW_SERVER"]))
    status, versions = client.request("GET", "/_matrix/client/versions")
    if status != 200:
        log(f"FAIL discovery: {client.base} does not answer /versions (HTTP {status})")
        return 1
    log(f"ok   server found ({client.base})")
    account = rc.Account(client, env["REVIEW_USER"], env["REVIEW_PASSWORD"], "Halo review check")
    if not account.try_login():
        log("FAIL sign-in as the reviewer was refused")
        return 1
    log("ok   reviewer signed in")
    failures: list[str] = []
    try:
        flt = json.dumps({"room": {"timeline": {"limit": 50}}})
        status, sync = account.api("GET", f"/sync?timeout=0&full_state=true&filter={rc.q(flt)}")
        if status != 200:
            failures.append(f"sync answered HTTP {status}")
        else:
            joined = sync.get("rooms", {}).get("join", {})
            found = find_rooms(joined)
            for spec in rc.ROOMS:
                if spec["key"] not in found:
                    failures.append(f"{spec['key']}: sample room not among the reviewer's joined rooms")
                    continue
                problems = verify(spec, found[spec["key"]])
                failures += problems
                if not problems:
                    log(f"ok   room {spec['key']}: " + (f"{len(spec['steps'])} events visible" if spec["steps"] else "joined (no events seeded)"))
            if not any(e["type"] == "m.image_pack.rooms" for e in sync.get("account_data", {}).get("events", [])):
                failures.append("account data: sticker pack list not seen")
            if not any(e["type"] == "m.direct" for e in sync.get("account_data", {}).get("events", [])):
                failures.append("account data: direct chat list not seen")
    finally:
        device_id = rc.must(account.api("GET", "/account/whoami"), "whoami").get("device_id")
        account.logout()
    # signed out: the token is dead and the device is gone from the account's list
    second = rc.Account(client, env["REVIEW_USER"], env["REVIEW_PASSWORD"], "Halo review check")
    second.login()
    try:
        devices = rc.must(second.api("GET", "/devices"), "devices").get("devices", [])
        if any(d["device_id"] == device_id for d in devices):
            failures.append("sign-out left the check's device on the account")
    finally:
        second.logout()
    if not failures:
        log("ok   signed out, no device left")
    for f in failures:
        log("FAIL " + f)
    return 1 if failures else 0


def main() -> int:
    path = rc.env_path()
    if not os.path.exists(path):
        print(f"settings file {path} not found (copy infra/review/review.env.example)", file=sys.stderr)
        return 2
    env = rc.read_env(path)
    missing = [k for k in ("REVIEW_SERVER", "REVIEW_USER", "REVIEW_PASSWORD") if not env.get(k)]
    if missing:
        print(f"missing in {path}: " + ", ".join(missing), file=sys.stderr)
        return 2
    try:
        return run(env)
    except rc.HttpError as e:
        print(f"FAIL {e}")
        return 1


if __name__ == "__main__":
    sys.exit(main())
