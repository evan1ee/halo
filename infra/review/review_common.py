"""Shared pieces of infra/review/seed.py and check.py (D146): the private settings file, discovery, a small Matrix client and the
sample content. Nothing here prints a password, token or secret."""
from __future__ import annotations

import binascii
import hashlib
import hmac
import json
import os
import secrets
import struct
import time
import urllib.error
import urllib.parse
import urllib.request
import zlib
from typing import Any, Callable

ENV_PATH_DEFAULT = "~/.config/halo-dev/review.env"
CLIENT = "/_matrix/client/v3"
TAG_TYPE = "one.mbm.halo.review_sample"  # state event in every sample room: {"key", "events", "complete"}
PREFIX = "halo-review-"  # every sample account's user name starts with this; nothing else on the server is touched
SAMPLE_ACCOUNTS = {  # key -> (user name, display name)
    "sample": (PREFIX + "sample", "Halo sample"),
    "maya": (PREFIX + "maya", "Maya (Halo sample)"),
    "leo": (PREFIX + "leo", "Leo (Halo sample)"),
    "ines": (PREFIX + "ines", "Ines (Halo sample)"),
}
REVIEWER_DISPLAY_NAME = "App Reviewer"

# Sample rooms. Created by `owner`; every account in `members` and the reviewer are invited and join. A step is one event; its id
# is kept in the room's tag, so a re-run (or a run that stopped halfway) sends only what is still missing.
ROOMS: list[dict[str, Any]] = [
    {"key": "stickers", "name": "Halo stickers (sample)", "owner": "sample", "members": [], "steps": [
        {"id": "intro", "sender": "sample", "kind": "text",
         "text": "This room holds the Halo sample sticker pack. Open the sticker panel in any chat to use it."},
        {"id": "pack", "sender": "sample", "kind": "pack"},
    ]},
    {"key": "chat", "name": None, "owner": "sample", "members": [], "dm": True, "steps": [
        {"id": "m1", "sender": "sample", "kind": "text", "text": "Hi! This is the Halo sample account. Welcome to Halo."},
        {"id": "m2", "sender": "sample", "kind": "text",
         "text": "Messages appear here as a conversation. Long-press one to react, reply or copy it."},
        {"id": "m3", "sender": "sample", "kind": "text",
         "text": "There is also a group room with a photo, and a sticker pack. Have a look around."},
    ]},
    {"key": "group", "name": "Weekend trip (Halo sample)", "owner": "sample", "members": ["maya", "leo", "ines"], "steps": [
        {"id": "g1", "sender": "maya", "kind": "text", "text": "Who is in for the lake on Saturday?"},
        {"id": "g2", "sender": "leo", "kind": "text", "text": "Here is where we went last time:"},
        {"id": "g3", "sender": "leo", "kind": "image", "text": "lake.png"},
        {"id": "g4", "sender": "ines", "kind": "reply", "to": "g1", "text": "Count me in, I will bring snacks."},
        {"id": "g5", "sender": "ines", "kind": "reaction", "to": "g3", "key": "❤️"},
        {"id": "g6", "sender": "maya", "kind": "text", "text": "Great, Saturday it is."},
    ]},
    {"key": "encrypted", "name": "Encrypted notes (sample)", "owner": "sample", "members": [], "encrypted": True, "steps": []},
]
# Over HTTP the sample accounts have no device keys, so an encrypted room can be created and entered but not given earlier messages:
# the reviewer writes the first one. Everything else is unencrypted.


class HttpError(Exception):
    def __init__(self, status: int, what: str):
        super().__init__(f"{what}: HTTP {status}")
        self.status = status


def parse_env(text: str) -> dict[str, str]:
    values: dict[str, str] = {}
    for line in text.splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        if line.startswith("export "):
            line = line[7:].lstrip()
        key, value = line.split("=", 1)
        value = value.strip()
        if len(value) >= 2 and value[0] == value[-1] and value[0] in "\"'":
            value = value[1:-1]
        values[key.strip()] = value
    return values


def env_path() -> str:
    return os.path.expanduser(os.environ.get("HALO_REVIEW_ENV") or ENV_PATH_DEFAULT)


def read_env(path: str | None = None) -> dict[str, str]:
    path = path or env_path()
    with open(path) as f:
        return parse_env(f.read())


def append_env(path: str, key: str, value: str) -> None:
    """Add KEY=value to the settings file (mode 600). The value is never printed."""
    existing = ""
    if os.path.exists(path):
        with open(path) as f:
            existing = f.read()
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f:
        f.write(existing + ("" if existing.endswith("\n") or not existing else "\n") + f"{key}={value}\n")
    os.chmod(path, 0o600)


def server_name_for(server: str, override: str = "") -> str:
    if override:
        return override
    if "://" in server:
        return urllib.parse.urlparse(server).hostname or server
    return server.split("/")[0]


def registration_mac(secret: str, nonce: str, user: str, password: str) -> str:
    """HMAC-SHA1 over nonce, user, password and "notadmin", NUL-separated (Synapse shared-secret registration)."""
    mac = hmac.new(secret.encode(), digestmod=hashlib.sha1)
    for part in (nonce, user, password, "notadmin"):
        mac.update(part.encode())
        if part != "notadmin":
            mac.update(b"\x00")
    return mac.hexdigest()


class Client:
    """One homeserver base URL. `request` returns (status, json) and retries rate limits."""

    def __init__(self, base: str):
        self.base = base.rstrip("/")

    def request(self, method: str, path: str, body: Any = None, token: str | None = None, raw: bytes | None = None,
                ctype: str = "application/json") -> tuple[int, Any]:
        data = raw if raw is not None else (json.dumps(body).encode() if body is not None else None)
        for attempt in range(6):
            req = urllib.request.Request(self.base + path, data=data, method=method)
            if data is not None:
                req.add_header("Content-Type", ctype)
            if token:
                req.add_header("Authorization", "Bearer " + token)
            try:
                with urllib.request.urlopen(req, timeout=60) as r:
                    return r.status, json.loads(r.read() or b"{}")
            except urllib.error.HTTPError as e:
                payload = e.read()
                try:
                    parsed = json.loads(payload or b"{}")
                except ValueError:
                    parsed = {}
                if e.code == 429 and attempt < 5:
                    time.sleep(min(parsed.get("retry_after_ms", 2000), 30000) / 1000 + 0.2)
                    continue
                return e.code, parsed
            except urllib.error.URLError as e:
                raise HttpError(0, f"{method} {path.split('?')[0]} unreachable ({e.reason})")
        raise HttpError(429, f"{method} {path.split('?')[0]}")


def must(result: tuple[int, Any], what: str) -> Any:
    status, data = result
    if status >= 400:
        raise HttpError(status, what)
    return data


def discover(server: str, opener: Callable[[str], tuple[int, Any]] | None = None) -> str:
    """The homeserver base URL for REVIEW_SERVER: a bare server name goes through https://<name>/.well-known/matrix/client; a URL is
    used as it is unless it advertises another base URL."""
    def fetch(url: str) -> tuple[int, Any]:
        if opener:
            return opener(url)
        parts = urllib.parse.urlsplit(url)
        return Client(f"{parts.scheme}://{parts.netloc}").request("GET", parts.path)

    base = server.rstrip("/") if "://" in server else "https://" + server.split("/")[0]
    try:
        status, data = fetch(base + "/.well-known/matrix/client")
        advertised = data.get("m.homeserver", {}).get("base_url") if status == 200 and isinstance(data, dict) else None
        if advertised:
            return advertised.rstrip("/")
    except HttpError:
        pass
    return base


class Account:
    def __init__(self, client: Client, user: str, password: str, device_name: str):
        self.client, self.user, self.password, self.device_name = client, user, password, device_name
        self.token: str | None = None
        self.user_id = ""

    def try_login(self) -> bool:
        status, data = self.client.request("POST", CLIENT + "/login", {
            "type": "m.login.password", "identifier": {"type": "m.id.user", "user": self.user},
            "password": self.password, "initial_device_display_name": self.device_name})
        if status == 200:
            self.token, self.user_id = data["access_token"], data["user_id"]
            return True
        if status in (400, 401, 403):
            return False
        raise HttpError(status, "login")

    def login(self) -> None:
        if not self.try_login():
            raise HttpError(403, f"login of {self.user} refused (wrong password in the settings file?)")

    def logout(self) -> None:
        if self.token:
            self.client.request("POST", CLIENT + "/logout", {}, self.token)
            self.token = None

    def api(self, method: str, path: str, body: Any = None, **kw: Any) -> tuple[int, Any]:
        return self.client.request(method, CLIENT + path, body, self.token, **kw)


def q(value: str) -> str:
    return urllib.parse.quote(value, safe="")


def _png(width: int, height: int, pixel: Callable[[int, int], tuple[int, int, int, int]]) -> bytes:
    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", binascii.crc32(tag + data) & 0xFFFFFFFF)

    rows = b"".join(b"\x00" + b"".join(bytes(pixel(x, y)) for x in range(width)) for y in range(height))
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))


def landscape_png(width: int = 320, height: int = 200) -> bytes:
    """A sky-to-lake gradient with a sun: the group room's photo."""
    def pixel(x: int, y: int) -> tuple[int, int, int, int]:
        if (x - 240) ** 2 + (y - 50) ** 2 < 28 ** 2:
            return (255, 214, 90, 255)
        if y < height * 0.6:
            return (90 + y // 3, 150 + y // 4, 235, 255)
        return (30, 90 + (y - 120) // 2, 140 + (y - 120), 255)
    return _png(width, height, pixel)


def sticker_png(color: tuple[int, int, int], size: int = 128) -> bytes:
    """A round face with a transparent background (a stand-in sticker, drawn here, not a licensed asset)."""
    c, r = size / 2, size / 2 - 4

    def pixel(x: int, y: int) -> tuple[int, int, int, int]:
        d2 = (x - c) ** 2 + (y - c) ** 2
        if d2 > r * r:
            return (0, 0, 0, 0)
        for ex in (c - r * 0.35, c + r * 0.35):
            if (x - ex) ** 2 + (y - c * 0.8) ** 2 < (r * 0.1) ** 2:
                return (40, 40, 40, 255)
        if abs(d2 ** 0.5 - r * 0.5) < 2.5 and y > c + 4:
            return (40, 40, 40, 255)
        return (*color, 255)
    return _png(size, size, pixel)


STICKERS = {"smile": ("Smiling", (255, 200, 40)), "cool": ("Cool", (90, 190, 255)), "love": ("Loving", (255, 120, 150))}


def new_password() -> str:
    return secrets.token_urlsafe(18)
