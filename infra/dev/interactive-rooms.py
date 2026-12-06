#!/usr/bin/env python3
"""The two interactive-message benchmark rooms on infra/dev, for measuring room open on a phone signed in to the contract account:
"Interactive hundred" (100 interactive roots, 120 list updates, 80 messages) and its control "Plain three hundred" (the same
300 events as plain text), the events of `scale-fixtures.py`'s `seed_interactive`. The peer account makes them and sends half.

    infra/dev/interactive-rooms.py          # create what is missing (idempotent: a room of that name the account is in is kept)
    scripts/perf.py --device <udid> --tests test6aPlainRoomOpen test6bInteractiveRoomOpen

Uses ~/.config/halo-dev/contract.env ($HALO_CONTRACT_ENV): TEST_RUNNER_HALO_DEV_SERVER, _USER, _PASSWORD, _PEER_USER, _PEER_PASSWORD.
Never prints a value from it.
"""
import importlib.util, json, os, sys, urllib.error, urllib.parse, urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("scale", os.path.join(HERE, "scale-fixtures.py"))
scale = importlib.util.module_from_spec(spec)
spec.loader.exec_module(scale)
ENV_PATH = os.environ.get("HALO_CONTRACT_ENV", os.path.expanduser("~/.config/halo-dev/contract.env"))
P = "TEST_RUNNER_HALO_DEV_"


def settings():
    values = {}
    for line in open(ENV_PATH):
        line = line.strip()
        if line and not line.startswith("#") and "=" in line:
            key, value = line.split("=", 1)
            values[key] = value
    missing = [k for k in ("SERVER", "USER", "PASSWORD", "PEER_USER", "PEER_PASSWORD") if not values.get(P + k)]
    if missing:
        raise SystemExit(f"{ENV_PATH} lacks {', '.join(P + k for k in missing)}")
    return values


def call(server, method, path, body=None, token=None):
    request = urllib.request.Request(server + path, data=None if body is None else json.dumps(body).encode(), method=method)
    request.add_header("Content-Type", "application/json")
    if token:
        request.add_header("Authorization", "Bearer " + token)
    try:
        with urllib.request.urlopen(request, timeout=30) as answer:
            return json.loads(answer.read() or b"{}")
    except urllib.error.HTTPError as error:
        raise SystemExit(f"{method} {path.split('?')[0]} failed: {error.code}")


def main():
    values = settings()
    server = values[P + "SERVER"]
    tokens = []
    try:
        for who in ("", "PEER_"):
            tokens.append(call(server, "POST", "/_matrix/client/v3/login", {
                "type": "m.login.password", "identifier": {"type": "m.id.user", "user": values[P + who + "USER"]},
                "password": values[P + who + "PASSWORD"], "initial_device_display_name": "interactive-rooms"})["access_token"])
        own, peer = tokens
        names = {}
        for room in call(server, "GET", "/_matrix/client/v3/joined_rooms", token=own)["joined_rooms"]:
            quoted = urllib.parse.quote(room)
            try:
                names[call(server, "GET", f"/_matrix/client/v3/rooms/{quoted}/state/m.room.name/", token=own).get("name")] = room
            except SystemExit:
                pass  # a room without a name isn't one of these
        for plain, title in scale.INTERACTIVE_TITLES.items():
            if title in names:
                print(f"{title}: there")
                continue
            room = call(server, "POST", "/_matrix/client/v3/createRoom", {"preset": "public_chat", "name": title}, peer)["room_id"]
            quoted = urllib.parse.quote(room)
            call(server, "POST", f"/_matrix/client/v3/rooms/{quoted}/join", {}, own)
            tag = os.urandom(4).hex()

            def send(position, event_type, content, sender):
                token = own if sender % 2 else peer
                return call(server, "PUT", f"/_matrix/client/v3/rooms/{quoted}/send/{event_type}/{tag}-{position}", content, token)["event_id"]
            count = scale.seed_interactive(send, plain)
            print(f"{title}: made, {count} events")
    finally:
        for token in tokens:
            call(server, "POST", "/_matrix/client/v3/logout", {}, token)


if __name__ == "__main__":
    sys.exit(main())
