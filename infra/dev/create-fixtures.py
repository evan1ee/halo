#!/usr/bin/env python3
"""Create the throwaway accounts and rooms the adapter contract tests need on infra/dev, and write
~/.config/halo-dev/contract.env (override with $HALO_CONTRACT_ENV). Idempotent: values the server still accepts are kept, and
those it doesn't (the database was wiped, or the container engine was replaced) are made again. Passwords are generated, written
only to that file (mode 600) and never printed.

    infra/dev/create-fixtures.py [--new-e2ee]   # create what is missing, repair what is stale
    infra/dev/create-fixtures.py --check        # only report; exit 1 if something is stale, 2 if the server is down

Needs infra/dev running (docker compose -f infra/dev/docker-compose.yml up -d) and Docker access (docker exec into the Synapse container).
Fixtures: the contract account; a timeline room (first, second, a notice, waves, a redacted message, blue.png 64x48); a second
throwaway account for the Encryption contract; a room without messages on the peer account. The sticker room (m.room.image_pack
"cats") is created too, and so are the two accounts the web live tests sign in to. The MAS account is included while the MAS stack
(docker-compose.mas.yml) runs. Accounts on public servers (TEST_RUNNER_HALO_PUBLIC_*) are never touched.
"""
import json, os, secrets, struct, subprocess, sys, tempfile, time, urllib.parse, urllib.request, urllib.error, zlib

HERE = os.path.dirname(os.path.abspath(__file__))
ENV_PATH = os.environ.get("HALO_CONTRACT_ENV", os.path.expanduser("~/.config/halo-dev/contract.env"))
P = "TEST_RUNNER_HALO_DEV_"
M = "TEST_RUNNER_HALO_MAS_"
SERVER = "http://localhost:8008"
# MAS answers password logins itself; its Synapse has no /login.
MAS_URL = os.environ.get("HALO_DEV_MAS_URL", "http://127.0.0.1:8080")
WEB_USERS, WEB_PASSWORD = ("halowebtest", "halowebtest2"), "halo-web-test-pass"  # the defaults in web/e2e/synapse.live.spec.ts


def read_env():
    values = {}
    if os.path.exists(ENV_PATH):
        for line in open(ENV_PATH):
            line = line.strip()
            if line and not line.startswith("#") and "=" in line:
                k, v = line.split("=", 1)
                values[k] = v
    return values


def write_env(values):
    os.makedirs(os.path.dirname(ENV_PATH), exist_ok=True)
    body = "# Halo contract-test settings for infra/dev (throwaway local accounts). Never commit this file.\n"
    body += "".join(f"{k}={v}\n" for k, v in values.items())
    fd = os.open(ENV_PATH, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f:
        f.write(body)
    os.chmod(ENV_PATH, 0o600)


class Failed(SystemExit):
    def __init__(self, message, status):
        super().__init__(message)
        self.status = status


def call(method, path, body=None, token=None, raw=None, ctype="application/json", server=None):
    data = raw if raw is not None else (json.dumps(body).encode() if body is not None else None)
    req = urllib.request.Request((server or SERVER) + path, data=data, method=method)
    if data is not None:
        req.add_header("Content-Type", ctype)
    if token:
        req.add_header("Authorization", "Bearer " + token)
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return json.loads(r.read() or b"{}")
    except urllib.error.HTTPError as e:
        raise Failed(f"{method} {path.split('?')[0]} failed: {e.code} {e.read()[:200]!r}", e.code)


def docker_env():
    """An empty DOCKER_CONFIG, because the default credential helper can hang. The current context (Kiri, OrbStack, …) is part of
    the config that this hides, so its endpoint is passed on as DOCKER_HOST."""
    host = subprocess.run(["docker", "context", "inspect", "--format", "{{.Endpoints.docker.Host}}"],
                          check=True, capture_output=True, text=True, timeout=30).stdout.strip()
    env = dict(os.environ, DOCKER_CONFIG=tempfile.mkdtemp(prefix="halo-docker-"), DOCKER_HOST=host)
    env.pop("DOCKER_CONTEXT", None)  # it would win over DOCKER_HOST and name a context the empty config lacks
    return env


def ensure_user(name, password):
    # docker exec, not compose: the throwaway DOCKER_CONFIG has no compose plugin
    container = os.environ.get("HALO_DEV_SYNAPSE_CONTAINER", "halo-dev-synapse-1")
    subprocess.run(
        ["docker", "exec", "-i", container, "register_new_matrix_user", "-c", "/data/homeserver.yaml", "-u", name,
         "--password-file", "/dev/stdin", "--no-admin", "--exists-ok", "http://localhost:8008"],
        input=password.encode(), env=docker_env(), check=True, stdout=subprocess.DEVNULL, timeout=120)


_SESSIONS = []  # (token, server) of the logins below; signed out at the end so each run leaves no device behind


def login(name, password, server=None):
    r = call("POST", "/_matrix/client/v3/login", {
        "type": "m.login.password", "identifier": {"type": "m.id.user", "user": name},
        "password": password, "initial_device_display_name": "fixtures"}, server=server)
    _SESSIONS.append((r["access_token"], server))
    return r["access_token"]


def sign_in(name, password, server=None):
    """A token, or None if the server refuses the credentials (any other failure still raises)."""
    try:
        return login(name, password, server)
    except Failed as e:
        if e.status == 403:
            return None
        raise


def account(values, prefix, default):
    """Signs in to the stored account, or to a new one if the server doesn't accept it."""
    name, password = values.get(prefix + "USER") or default, values.get(prefix + "PASSWORD") or secrets.token_urlsafe(18)
    ensure_user(name, password)
    token = sign_in(name, password)
    if token is None:  # --exists-ok leaves the password of an existing user alone, so a lost password needs a new user
        print(f"{prefix}USER: the server refuses the stored password; making a new account")
        name, password = default + secrets.token_hex(3), secrets.token_urlsafe(18)
        ensure_user(name, password)
        token = login(name, password)
    values.update({prefix + "USER": name, prefix + "PASSWORD": password})
    return token


def joined(token):
    return set(call("GET", "/_matrix/client/v3/joined_rooms", token=token)["joined_rooms"])


def drop_stale_rooms(values, main_rooms, peer_rooms):
    """Forgets room ids that don't exist for the accounts that need them, so main() makes them again. Returns their names."""
    needed = {"TIMELINE_ROOM": main_rooms, "STICKER_ROOM": main_rooms, "UNREAD_ROOM": main_rooms & peer_rooms, "EMPTY_ROOM": peer_rooms}
    return [name for name, rooms in needed.items() if values.get(P + name) not in rooms and (values.pop(P + name, None) or True)]


def reachable(server, path):
    try:
        urllib.request.urlopen(server + path, timeout=5).close()
        return True
    except OSError:
        return False


def mas_running():
    return reachable(MAS_URL, "/.well-known/openid-configuration")


def ensure_mas_user(values):
    name, password = values.get(M + "USER") or "haloauth", values.get(M + "PASSWORD") or secrets.token_urlsafe(18)
    if not (values.get(M + "PASSWORD") and sign_in(name, password, MAS_URL)):
        cli = ["docker", "exec", os.environ.get("HALO_DEV_MAS_CONTAINER", "halo-dev-mas-mas-1"), "mas-cli", "manage"]
        config, env = ["-c", "/mas-data/mas.yaml"], docker_env()
        def run(*arguments):  # no check=True: the exception would print the password
            return subprocess.run([*cli, *arguments], env=env, capture_output=True, timeout=120).returncode == 0
        if not run("register-user", *config, "--yes", "--ignore-password-complexity", "--password", password, name):
            run("set-password", *config, "--ignore-complexity", name, password)  # the user exists with another password
        if not sign_in(name, password, MAS_URL):
            raise SystemExit("the MAS account could not be made; see: docker logs halo-dev-mas-mas-1")
        print(f"{M}USER: made valid again")
    values.setdefault(M + "SERVER", "http://127.0.0.1:8009")
    values.update({M + "USER": name, M + "PASSWORD": password})


def check(values):
    """Prints the state of every account and room by setting name (never a value). True if nothing is stale."""
    ok = True
    def report(name, good):
        nonlocal ok
        ok = ok and good
        print(f"  {'ok   ' if good else 'STALE'} {name}")
    tokens = {}
    for prefix in (P, P + "PEER_", P + "E2EE_"):
        name, password = values.get(prefix + "USER"), values.get(prefix + "PASSWORD")
        tokens[prefix] = sign_in(name, password) if name and password else None
        report(prefix + "USER", tokens[prefix] is not None)
    rooms = [joined(tokens[p]) if tokens[p] else set() for p in (P, P + "PEER_")]
    stale = drop_stale_rooms(dict(values), *rooms)
    for name in ("TIMELINE_ROOM", "STICKER_ROOM", "UNREAD_ROOM", "EMPTY_ROOM"):
        report(P + name, name not in stale)
    for name in WEB_USERS:
        report(f"web account {name}", sign_in(name, WEB_PASSWORD) is not None)
    if mas_running():
        name, password = values.get(M + "USER"), values.get(M + "PASSWORD")
        report(M + "USER", bool(name and password and sign_in(name, password, MAS_URL)))
    else:
        print(f"  -     {M}USER: not checked, the MAS stack isn't running")
    if any(k.startswith("TEST_RUNNER_HALO_PUBLIC_") for k in values):
        print("  -     TEST_RUNNER_HALO_PUBLIC_*: not checked, not a local server")
    return ok


def retire(name, password):
    """Deactivate the previous Encryption account, unless someone signed in to it in the app."""
    try:
        token = login(name, password)
        if any(d.get("display_name") == "Halo (iPhone)" for d in call("GET", "/_matrix/client/v3/devices", token=token)["devices"]):
            return
        req = urllib.request.Request(SERVER + "/_matrix/client/v3/account/deactivate", data=b"{}", method="POST", headers={
            "Authorization": "Bearer " + token, "Content-Type": "application/json"})
        try:
            urllib.request.urlopen(req, timeout=30)
        except urllib.error.HTTPError as e:  # user-interactive authentication: confirm with the password
            if e.code != 401:
                raise SystemExit(f"deactivate failed: {e.code}")
            auth = {"type": "m.login.password", "session": json.loads(e.read())["session"], "password": password,
                    "identifier": {"type": "m.id.user", "user": name}}
            call("POST", "/_matrix/client/v3/account/deactivate", {"auth": auth, "erase": True}, token)
    except SystemExit as e:
        print(f"kept {name}: {e}")  # an old throwaway account is no reason to stop


def png(width, height, rgb):
    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
    row = b"\x00" + bytes(rgb) * width
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(row * height)) + chunk(b"IEND", b""))


def upload(token, data, filename):
    r = call("POST", f"/_matrix/media/v3/upload?filename={filename}", token=token, raw=data, ctype="image/png")
    return r["content_uri"]


def send(token, room, content, etype="m.room.message"):
    return call("PUT", f"/_matrix/client/v3/rooms/{room}/send/{etype}/{secrets.token_hex(8)}", content, token)["event_id"]


def create_room(token, name):
    return call("POST", "/_matrix/client/v3/createRoom", {"name": name, "preset": "private_chat"}, token)["room_id"]


def main():
    if not reachable(SERVER, "/_matrix/client/versions"):
        print(f"{SERVER} is not reachable. Is the container engine running? See `docker ps -a`, then:\n"
              "  docker compose -f infra/dev/docker-compose.yml up -d --wait", file=sys.stderr)
        return 2
    try:
        if "--check" in sys.argv:
            if check(read_env()):
                return 0
            print("Repair with: infra/dev/create-fixtures.py")
            return 1
        return create()
    finally:
        for session, server in _SESSIONS:
            try:
                call("POST", "/_matrix/client/v3/logout", {}, session, server=server)
            except (SystemExit, OSError):
                pass  # already gone


def create():
    values = read_env()
    values[P + "SERVER"] = SERVER
    token = account(values, P, "contracttester")
    peer_token = account(values, P + "PEER_", "contractpeer")
    known = [n for n in ("TIMELINE_ROOM", "STICKER_ROOM", "UNREAD_ROOM", "EMPTY_ROOM") if values.get(P + n)]
    for name in drop_stale_rooms(values, joined(token), joined(peer_token)):
        if name in known:
            print(f"{P}{name}: not on this server; making it again")

    if not values.get(P + "TIMELINE_ROOM"):
        room = create_room(token, "Timeline fixture")
        for body in ("first", "second"):
            send(token, room, {"msgtype": "m.text", "body": body})
        send(token, room, {"msgtype": "m.notice", "body": "a notice"})
        send(token, room, {"msgtype": "m.text", "body": "waves"})
        doomed = send(token, room, {"msgtype": "m.text", "body": "to be redacted"})
        call("PUT", f"/_matrix/client/v3/rooms/{room}/redact/{doomed}/{secrets.token_hex(8)}", {"reason": "fixture"}, token)
        data = png(64, 48, (0, 0, 255))
        uri = upload(token, data, "blue.png")
        send(token, room, {"msgtype": "m.image", "body": "blue.png", "url": uri,
                           "info": {"mimetype": "image/png", "w": 64, "h": 48, "size": len(data)}})
        values[P + "TIMELINE_ROOM"] = room

    if not values.get(P + "STICKER_ROOM"):
        room = create_room(token, "Sticker fixture")
        data = png(8, 8, (255, 200, 0))
        images = {n: {"url": upload(token, data, n + ".png"), "body": label,
                      "info": {"mimetype": "image/png", "w": 8, "h": 8, "size": len(data)}, "usage": ["sticker"]}
                  for n, label in (("wave", "Waving"), ("dance", "Dancing"))}
        call("PUT", f"/_matrix/client/v3/rooms/{room}/state/m.room.image_pack/cats",
             {"pack": {"display_name": "Cats"}, "images": images}, token)
        me = call("GET", "/_matrix/client/v3/account/whoami", token=token)["user_id"]
        packs = {}
        try:
            packs = call("GET", f"/_matrix/client/v3/user/{me}/account_data/m.image_pack.rooms", token=token)
        except SystemExit:
            pass  # not set yet
        packs.setdefault("rooms", {}).setdefault(room, {})["cats"] = {}
        call("PUT", f"/_matrix/client/v3/user/{me}/account_data/m.image_pack.rooms", packs, token)
        values[P + "STICKER_ROOM"] = room

    # A second account that shares a room with the contract account, for tests that need messages from someone else.
    if not values.get(P + "UNREAD_ROOM"):
        me = call("GET", "/_matrix/client/v3/account/whoami", token=token)["user_id"]
        room = call("POST", "/_matrix/client/v3/createRoom", {"name": "Unread fixture", "preset": "private_chat", "invite": [me]}, peer_token)["room_id"]
        call("POST", f"/_matrix/client/v3/join/{urllib.parse.quote(room)}", {}, token)
        values[P + "UNREAD_ROOM"] = room

    # A room without messages on the peer account (signed in on the test iPhone) for RoomUITests.testEmptyRoomStaysResponsive.
    if not values.get(P + "EMPTY_ROOM"):
        values[P + "EMPTY_ROOM"] = create_room(peer_token, "Empty fixture")

    # The Encryption contract sets recovery up, which an account can do once: --new-e2ee makes it a fresh account.
    e2ee_valid = bool(values.get(P + "E2EE_USER") and values.get(P + "E2EE_PASSWORD")
                      and sign_in(values[P + "E2EE_USER"], values[P + "E2EE_PASSWORD"]))
    if not e2ee_valid or "--new-e2ee" in sys.argv:
        if e2ee_valid:
            retire(values[P + "E2EE_USER"], values[P + "E2EE_PASSWORD"])
        e2ee_user, e2ee_pw = "e2ee" + secrets.token_hex(4), secrets.token_urlsafe(18)
        ensure_user(e2ee_user, e2ee_pw)
        values[P + "E2EE_USER"], values[P + "E2EE_PASSWORD"] = e2ee_user, e2ee_pw

    for name in WEB_USERS:
        ensure_user(name, WEB_PASSWORD)
        if not sign_in(name, WEB_PASSWORD):
            print(f"web account {name} has another password; set HALO_TEST_USER, HALO_TEST_RECEIVER and HALO_TEST_PASS for the web live tests")

    if mas_running():
        ensure_mas_user(values)

    values.pop(P + "ROOMS", None)  # written by older versions; the tests ask the server
    write_env(values)
    print(f"wrote {ENV_PATH}: {len(values)} settings (values not shown)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
