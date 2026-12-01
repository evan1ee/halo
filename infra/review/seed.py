#!/usr/bin/env python3
"""Seed the App Review account and sample rooms on an existing Synapse (D146, M22-8). Safe to run again: accounts and rooms that
exist are reused, only missing events are sent.

    infra/review/seed.py [--dry-run]

Settings come from a private file (default ~/.config/halo-dev/review.env, override with $HALO_REVIEW_ENV; template
infra/review/review.env.example): REVIEW_SERVER (base URL or server name, found through .well-known), one of REVIEW_ADMIN_TOKEN
(an admin's access token) or REVIEW_REGISTRATION_SECRET (Synapse's registration_shared_secret), and REVIEW_USER / REVIEW_PASSWORD /
REVIEW_SAMPLE_PASSWORD. A password left out is generated and written back to that file only (mode 600); no password, token or
secret is ever printed.

Touches only what it makes: accounts named halo-review* (the reviewer's name is REVIEW_USER) and rooms carrying the state event
one.mbm.halo.review_sample, found again on a re-run through that tag. Every account signs out again at the end.
Exit codes: 0 done, 1 failed, 2 settings missing.
"""
from __future__ import annotations

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import review_common as rc  # noqa: E402

DEVICE = "Halo review seed"


class SeedError(Exception):
    pass


class Seeder:
    def __init__(self, env: dict[str, str], env_file: str, client: rc.Client, server_name: str, log=print):
        self.env, self.env_file, self.client, self.server_name, self.log = env, env_file, client, server_name, log
        self.sessions: dict[str, rc.Account] = {}
        self.admin_token = env.get("REVIEW_ADMIN_TOKEN", "")
        self.secret = env.get("REVIEW_REGISTRATION_SECRET", "")

    # accounts -------------------------------------------------------------------------------------------------------------
    def _create(self, user: str, display: str, password: str) -> bool:
        """Create the account; False if the name is taken."""
        mxid = f"@{user}:{self.server_name}"
        if self.admin_token:
            path = "/_synapse/admin/v2/users/" + rc.q(mxid)
            status, _ = self.client.request("GET", path, token=self.admin_token)
            if status == 200:
                return False
            if status != 404:
                raise rc.HttpError(status, "admin API, look up an account (is REVIEW_ADMIN_TOKEN an admin's token?)")
            rc.must(self.client.request("PUT", path, {"password": password, "displayname": display, "admin": False},
                                        token=self.admin_token), "admin API, create an account")
            return True
        status, data = self.client.request("GET", "/_synapse/admin/v1/register")
        if status != 200:
            raise rc.HttpError(status, "shared-secret registration is not available on this server")
        status, data = self.client.request("POST", "/_synapse/admin/v1/register", {
            "nonce": data["nonce"], "username": user, "password": password, "displayname": display, "admin": False,
            "mac": rc.registration_mac(self.secret, data["nonce"], user, password)})
        if status == 400 and data.get("errcode") == "M_USER_IN_USE":
            return False
        rc.must((status, data), "shared-secret registration (wrong REVIEW_REGISTRATION_SECRET?)")
        return True

    def ensure_account(self, key: str, user: str, display: str, pw_key: str) -> rc.Account:
        password = self.env.get(pw_key) or ""
        generated = not password
        if generated:
            password = rc.new_password()
        account = rc.Account(self.client, user, password, DEVICE)
        if not generated and account.try_login():
            self.log(f"account {user}: exists")
        else:
            if not self._create(user, display, password):
                raise SeedError(f"account {user} exists but the password in {self.env_file} ({pw_key}) does not sign it in")
            self.log(f"account {user}: created")
            if generated:  # remember the new password before anything can fail; shared by every account that uses this key
                rc.append_env(self.env_file, pw_key, password)
                self.env[pw_key] = password
            account.login()
        self.sessions[key] = account
        name = rc.must(account.api("GET", f"/profile/{rc.q(account.user_id)}/displayname"), "profile") .get("displayname")
        if name != display:
            rc.must(account.api("PUT", f"/profile/{rc.q(account.user_id)}/displayname", {"displayname": display}), "set name")
        return account

    # rooms ----------------------------------------------------------------------------------------------------------------
    def find_rooms(self, owner: rc.Account) -> dict[str, str]:
        """key -> room id of the sample rooms the owner is in (by the tag state event)."""
        found: dict[str, str] = {}
        for room_id in rc.must(owner.api("GET", "/joined_rooms"), "joined rooms").get("joined_rooms", []):
            status, tag = owner.api("GET", f"/rooms/{rc.q(room_id)}/state/{rc.TAG_TYPE}/")
            if status == 200 and tag.get("key"):
                found[tag["key"]] = room_id
        return found

    def ensure_room(self, spec: dict, found: dict[str, str], reviewer: rc.Account) -> str:
        owner = self.sessions[spec["owner"]]
        members = [self.sessions[m] for m in spec["members"]] + [reviewer]
        key = spec["key"]
        room_id = found.get(key)
        tag = {"key": key, "version": 1, "events": {}, "complete": False}
        if room_id is None:
            initial = [{"type": rc.TAG_TYPE, "state_key": "", "content": tag}]
            if spec.get("encrypted"):
                initial.append({"type": "m.room.encryption", "state_key": "", "content": {"algorithm": "m.megolm.v1.aes-sha2"}})
            body = {"preset": "trusted_private_chat" if spec.get("dm") else "private_chat", "initial_state": initial,
                    "invite": [m.user_id for m in members], "is_direct": bool(spec.get("dm"))}
            if spec["name"]:
                body["name"] = spec["name"]
            room_id = rc.must(owner.api("POST", "/createRoom", body), f"create room {key}")["room_id"]
            self.log(f"room {key}: created")
        else:
            tag = rc.must(owner.api("GET", f"/rooms/{rc.q(room_id)}/state/{rc.TAG_TYPE}/"), "read room tag")
            self.log(f"room {key}: exists")
        for member in members:
            rc.must(member.api("POST", f"/join/{rc.q(room_id)}", {}), f"join room {key} as {member.user}")
        sent = 0
        for step in spec["steps"]:
            if step["id"] in tag["events"]:
                continue
            tag["events"][step["id"]] = self.send_step(room_id, spec, step, tag["events"])
            rc.must(owner.api("PUT", f"/rooms/{rc.q(room_id)}/state/{rc.TAG_TYPE}/", tag), "update room tag")
            sent += 1
        if not tag["complete"]:
            tag["complete"] = True
            rc.must(owner.api("PUT", f"/rooms/{rc.q(room_id)}/state/{rc.TAG_TYPE}/", tag), "update room tag")
        self.log(f"room {key}: {len(spec['steps'])} events, {sent} sent now")
        self._reviewer_data(spec, room_id, reviewer)
        return room_id

    def send_step(self, room_id: str, spec: dict, step: dict, events: dict[str, str]) -> str:
        who = self.sessions[step["sender"]]
        base = f"/rooms/{rc.q(room_id)}"
        kind = step["kind"]
        if kind == "pack":
            images = {}
            for name, (label, color) in rc.STICKERS.items():
                data = rc.sticker_png(color)
                uri = self._upload(who, data, name + ".png")
                images[name] = {"url": uri, "body": label, "usage": ["sticker"],
                                "info": {"mimetype": "image/png", "w": 128, "h": 128, "size": len(data)}}
            return rc.must(who.api("PUT", f"{base}/state/m.image_pack/halo",
                                   {"pack": {"display_name": "Halo samples"}, "images": images}), "sticker pack")["event_id"]
        etype, content = "m.room.message", {}
        if kind == "text":
            content = {"msgtype": "m.text", "body": step["text"]}
        elif kind == "reply":
            content = {"msgtype": "m.text", "body": step["text"],
                       "m.relates_to": {"m.in_reply_to": {"event_id": events[step["to"]]}}}
        elif kind == "reaction":
            etype = "m.reaction"
            content = {"m.relates_to": {"rel_type": "m.annotation", "event_id": events[step["to"]], "key": step["key"]}}
        elif kind == "image":
            data = rc.landscape_png()
            content = {"msgtype": "m.image", "body": step["text"], "url": self._upload(who, data, step["text"]),
                       "info": {"mimetype": "image/png", "w": 320, "h": 200, "size": len(data)}}
        else:
            raise SeedError(f"unknown step kind {kind}")
        txn = os.urandom(8).hex()
        return rc.must(who.api("PUT", f"{base}/send/{etype}/{txn}", content), f"send {step['id']}")["event_id"]

    def _upload(self, who: rc.Account, data: bytes, filename: str) -> str:
        return rc.must(who.client.request("POST", f"/_matrix/media/v3/upload?filename={rc.q(filename)}", token=who.token, raw=data,
                                          ctype="image/png"), "upload")["content_uri"]

    def _reviewer_data(self, spec: dict, room_id: str, reviewer: rc.Account) -> None:
        """The reviewer's own lists: which room is a direct chat, which room holds a sticker pack."""
        def merged(event_type: str) -> dict:
            status, data = reviewer.api("GET", f"/user/{rc.q(reviewer.user_id)}/account_data/{event_type}")
            return data if status == 200 else {}

        path = lambda t: f"/user/{rc.q(reviewer.user_id)}/account_data/{t}"  # noqa: E731
        if spec.get("dm"):
            direct = merged("m.direct")
            rooms = direct.setdefault(self.sessions[spec["owner"]].user_id, [])
            if room_id not in rooms:
                rooms.append(room_id)
                rc.must(reviewer.api("PUT", path("m.direct"), direct), "m.direct")
        if any(s["kind"] == "pack" for s in spec["steps"]):
            packs = merged("m.image_pack.rooms")
            enabled = packs.setdefault("rooms", {}).setdefault(room_id, {})
            if "halo" not in enabled:
                enabled["halo"] = {}
                rc.must(reviewer.api("PUT", path("m.image_pack.rooms"), packs), "sticker pack list")

    def run(self) -> None:
        try:
            for key, (user, display) in rc.SAMPLE_ACCOUNTS.items():
                self.ensure_account(key, user, display, "REVIEW_SAMPLE_PASSWORD")
            reviewer = self.ensure_account("reviewer", self.env["REVIEW_USER"], rc.REVIEWER_DISPLAY_NAME, "REVIEW_PASSWORD")
            found = self.find_rooms(self.sessions["sample"])
            for spec in rc.ROOMS:
                self.ensure_room(spec, found, reviewer)
        finally:
            for session in self.sessions.values():
                session.logout()


def plan(env: dict[str, str]) -> list[str]:
    lines = ["server: " + env["REVIEW_SERVER"] + " (address found through .well-known; nothing is contacted in a dry run)",
             "accounts are created with " + ("the admin API (REVIEW_ADMIN_TOKEN)" if env.get("REVIEW_ADMIN_TOKEN")
                                             else "shared-secret registration (REVIEW_REGISTRATION_SECRET)"),
             f"reviewer account: {env['REVIEW_USER']} (password from REVIEW_PASSWORD"
             + ("" if env.get("REVIEW_PASSWORD") else ", generated and written to the settings file only") + ")"]
    for key, (user, display) in rc.SAMPLE_ACCOUNTS.items():
        lines.append(f"sample account: {user} ({display})")
    for spec in rc.ROOMS:
        what = "direct chat" if spec.get("dm") else ("encrypted room" if spec.get("encrypted") else "room")
        lines.append(f"{what} {spec['name'] or '(with Halo sample)'}: {len(spec['steps'])} events"
                     + (", reviewer and " + ", ".join(spec["members"]) + " join" if spec["members"] else ", reviewer joins"))
    lines.append("existing accounts and tagged rooms are reused, only missing events are sent; every account signs out at the end")
    return lines


def load_settings(path: str) -> tuple[dict[str, str] | None, list[str]]:
    if not os.path.exists(path):
        return None, [f"settings file {path} not found (copy infra/review/review.env.example)"]
    env = rc.read_env(path)
    missing = [k for k in ("REVIEW_SERVER", "REVIEW_USER") if not env.get(k)]
    if not env.get("REVIEW_ADMIN_TOKEN") and not env.get("REVIEW_REGISTRATION_SECRET"):
        missing.append("REVIEW_ADMIN_TOKEN or REVIEW_REGISTRATION_SECRET")
    if env.get("REVIEW_USER", "").startswith(rc.PREFIX) and env["REVIEW_USER"] in {u for u, _ in rc.SAMPLE_ACCOUNTS.values()}:
        missing.append("REVIEW_USER (must not be a sample account name)")
    return env, [f"missing in {path}: " + ", ".join(missing)] if missing else []


def main(argv: list[str]) -> int:
    path = rc.env_path()
    env, problems = load_settings(path)
    if problems:
        print("; ".join(problems), file=sys.stderr)
        return 2
    assert env is not None
    if "--dry-run" in argv:
        print("\n".join(plan(env)))
        return 0
    try:
        base = rc.discover(env["REVIEW_SERVER"])
        seeder = Seeder(env, path, rc.Client(base), rc.server_name_for(env["REVIEW_SERVER"], env.get("REVIEW_SERVER_NAME", "")))
        seeder.run()
    except (SeedError, rc.HttpError) as e:
        print(f"seed failed: {e}", file=sys.stderr)
        return 1
    print("seeded; run infra/review/check.py next")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
