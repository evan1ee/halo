#!/usr/bin/env python3
"""The V-CARD-2 room (ADR-0030) on infra/dev: every card state and step as Halo sends them, for looking at in Element Web and
Element X next to Halo. The contract account issues the cards to the peer account; the peer answers. Unencrypted, so any client
signed in to either account reads it without keys (an encrypted card reads the same once decrypted, V-CARD-1).

    infra/dev/card-showcase-room.py       # creates "Cards for Element (V-CARD-2)" once (a room of that name is kept)

What it holds, in order:
  1. "Breakfast in bed": accepted; a forged redeem by the issuer (Halo: "Not applied"); redeemed with a note; fulfilled; "not yet"
     with a note; fulfilled again; confirmed. Then the issuer edits the card message with a forged card object (Halo keeps the
     original card; other clients show the edited text).
  2. "Movie night": declined.  3. "Coffee on me": withdrawn.  4. "Day off chores": accepted, expires in two days.

Uses ~/.config/halo-dev/contract.env ($HALO_CONTRACT_ENV): TEST_RUNNER_HALO_DEV_SERVER, _USER, _PASSWORD, _PEER_USER, _PEER_PASSWORD.
Never prints a value from it. Message bodies and objects are those of `CardModule` (docs/cards/PROTOCOL.md §2, §3).
"""
import json, os, time, urllib.error, urllib.parse, urllib.request, uuid

ENV_PATH = os.environ.get("HALO_CONTRACT_ENV", os.path.expanduser("~/.config/halo-dev/contract.env"))
P = "TEST_RUNNER_HALO_DEV_"
ROOM_NAME = "Cards for Element (V-CARD-2)"
KEY = "one.mbm.halo.interactive"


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
    session = {}
    for who in ("", "PEER_"):
        answer = call(server, "POST", "/_matrix/client/v3/login", {
            "type": "m.login.password", "identifier": {"type": "m.id.user", "user": values[P + who + "USER"]},
            "password": values[P + who + "PASSWORD"], "initial_device_display_name": "card-showcase"})
        session[who] = (answer["access_token"], answer["user_id"])
    (own, own_id), (peer, peer_id) = session[""], session["PEER_"]
    try:
        for room in call(server, "GET", "/_matrix/client/v3/joined_rooms", token=own)["joined_rooms"]:
            try:
                name = call(server, "GET", f"/_matrix/client/v3/rooms/{urllib.parse.quote(room)}/state/m.room.name", token=own).get("name")
            except SystemExit:
                continue
            if name == ROOM_NAME:
                print(f"kept: {ROOM_NAME} ({room})")
                return
        room = call(server, "POST", "/_matrix/client/v3/createRoom",
                    {"name": ROOM_NAME, "preset": "private_chat", "invite": [peer_id]}, token=own)["room_id"]
        quoted = urllib.parse.quote(room)
        call(server, "POST", f"/_matrix/client/v3/rooms/{quoted}/join", {}, token=peer)

        profile = call(server, "GET", f"/_matrix/client/v3/profile/{urllib.parse.quote(peer_id)}", token=own)
        peer_name = profile.get("displayname") or peer_id.split(":")[0].lstrip("@")

        def send(token, content):
            event = call(server, "PUT", f"/_matrix/client/v3/rooms/{quoted}/send/m.room.message/{uuid.uuid4()}", content, token=token)
            time.sleep(0.3)  # distinct origin_server_ts: protocol order is by time
            return event["event_id"]

        def card(title, description, template, category, art, emoji, expires_at=None):
            data = {"card_id": str(uuid.uuid4()), "template": template, "category": category, "title": title,
                    "art": {"template": art, "emoji": emoji}, "recipient": peer_id}
            if description:
                data["description"] = description
            if expires_at:
                data["expires_at"] = expires_at
            body = f"🎁 A card for {peer_name}: {title}" + (f" — {description}" if description else "")
            return send(own, {"msgtype": "m.text", "body": body, "m.mentions": {"user_ids": [peer_id]},
                              KEY: {"kind": "give.card", "v": 1, "data": data}})

        sentences = {
            "accept": "✅ accepted the card “{}”", "reject": "🚫 declined the card “{}”", "cancel": "↩️ withdrew the card “{}”",
            "redeem": "🎟️ would like to use the card “{}”", "fulfill": "🤝 fulfilled the card “{}” — please confirm",
            "confirm": "🎉 confirmed the card “{}” was fulfilled", "dispute": "⏳ says the card “{}” isn't fulfilled yet",
        }

        def step(token, root, title, op, note=None):
            counterpart = own_id if token == peer else peer_id
            body = sentences[op].format(title) + (f": {note}" if note else "")
            return send(token, {"msgtype": "m.text", "body": body, "m.mentions": {"user_ids": [counterpart]},
                                "m.relates_to": {"rel_type": "m.reference", "event_id": root},
                                KEY: {"kind": "give.card", "v": 1, "op": op, "op_id": str(uuid.uuid4()),
                                      "data": {"note": note} if note else {}}})

        title = "Breakfast in bed"
        root = card(title, "Pancakes, coffee, the works", "breakfast_in_bed", "experience", "sunrise", "🥞")
        step(peer, root, title, "accept")
        step(own, root, title, "redeem")  # forged: the issuer can't redeem; Halo marks it "Not applied"
        step(peer, root, title, "redeem", "Saturday?")
        step(own, root, title, "fulfill")
        step(peer, root, title, "dispute", "The coffee never came")
        step(own, root, title, "fulfill")
        step(peer, root, title, "confirm")
        forged = {"kind": "give.card", "v": 1, "data": {"card_id": str(uuid.uuid4()), "template": "custom", "category": "gift",
                                                         "title": "Forged", "art": {"template": "gold"}, "recipient": own_id}}
        send(own, {"msgtype": "m.text", "body": "* Forged", KEY: forged,
                   "m.new_content": {"msgtype": "m.text", "body": "Forged", KEY: forged},
                   "m.relates_to": {"rel_type": "m.replace", "event_id": root}})

        movie = card("Movie night", "You pick the film", "movie_night", "experience", "midnight", "🍿")
        step(peer, movie, "Movie night", "reject")
        coffee = card("Coffee on me", None, "coffee_on_me", "gift", "gold", "☕️")
        step(own, coffee, "Coffee on me", "cancel")
        chores = card("Day off chores", "One whole day", "day_off_chores", "privilege", "forest", "🧹",
                      expires_at=int((time.time() + 2 * 86400) * 1000))
        step(peer, chores, "Day off chores", "accept")
        print(f"created: {ROOM_NAME} ({room})")
    finally:
        for token, _ in session.values():
            call(server, "POST", "/_matrix/client/v3/logout", {}, token=token)


if __name__ == "__main__":
    main()
