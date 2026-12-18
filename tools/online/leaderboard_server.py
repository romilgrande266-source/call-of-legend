#!/usr/bin/env python3
"""Live leaderboard for Call of Legends V2 online 1v1.

Runs on your own VPS with Python 3 only (no Render, no GitHub, no extra packages).

Environment:
    LEADERBOARD_KEY    required. Shared secret the game server sends in the X-Key header.
    LEADERBOARD_FILE   optional. JSON file for the stats (default: leaderboard.json next to this script).
    LEADERBOARD_HOST   optional. Address to listen on (default: 0.0.0.0).
    LEADERBOARD_PORT   optional. Port to listen on (default: 8080).

Endpoints:
    GET  /health            -> {"ok": true}
    GET  /top?limit=20      -> ranked players (wins, then kills, fewer deaths, then name)
    POST /result            -> one finished 1v1 match, JSON body, requires X-Key. Each match_id counts once.

Only results from real online matches are accepted: exactly two different players per match, no bots.
"""
import json
import os
import re
import sys
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse, parse_qs

HERE = os.path.dirname(os.path.abspath(__file__))
KEY = os.environ.get("LEADERBOARD_KEY", "")
DATA_FILE = os.environ.get("LEADERBOARD_FILE", os.path.join(HERE, "leaderboard.json"))
MAX_BODY = 2048
MAX_MATCH_IDS = 20000

NAME_RE = re.compile(r"^[A-Za-z0-9 _.\-]{1,16}$")
MATCH_RE = re.compile(r"^[A-Za-z0-9_\-]{8,64}$")

_lock = threading.Lock()


def _load():
    if not os.path.exists(DATA_FILE):
        return {"players": {}, "matches": []}
    with open(DATA_FILE, "r", encoding="utf-8") as f:
        return json.load(f)


def _save(data):
    tmp = DATA_FILE + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=1)
    os.replace(tmp, DATA_FILE)


def _ranked(data, limit):
    rows = []
    for p in data["players"].values():
        rows.append(p)
    rows.sort(key=lambda p: (-p["wins"], -p["kills"], p["deaths"], p["name"].lower()))
    out = []
    for i, p in enumerate(rows[:limit], start=1):
        out.append({"rank": i, "name": p["name"], "wins": p["wins"], "losses": p["losses"],
                    "draws": p["draws"], "kills": p["kills"], "deaths": p["deaths"], "matches": p["matches"]})
    return out


def _validate(body):
    """Returns (error, clean). error is None when the body is a valid 1v1 result."""
    if not isinstance(body, dict):
        return "body must be a JSON object", None
    match_id = body.get("match_id")
    if not isinstance(match_id, str) or not MATCH_RE.match(match_id):
        return "match_id must be 8-64 letters, digits, '-' or '_'", None
    players = body.get("players")
    if not isinstance(players, list) or len(players) != 2:
        return "players must be a list of exactly 2 players (1v1)", None
    clean = []
    for p in players:
        if not isinstance(p, dict):
            return "each player must be an object", None
        name = p.get("name")
        kills = p.get("kills")
        deaths = p.get("deaths")
        won = p.get("won")
        if not isinstance(name, str) or not NAME_RE.match(name.strip() or "-"):
            return "name must be 1-16 letters, digits, spaces, '_', '.' or '-'", None
        if not isinstance(kills, int) or isinstance(kills, bool) or not (0 <= kills <= 500):
            return "kills must be a whole number from 0 to 500", None
        if not isinstance(deaths, int) or isinstance(deaths, bool) or not (0 <= deaths <= 500):
            return "deaths must be a whole number from 0 to 500", None
        if not isinstance(won, bool):
            return "won must be true or false", None
        clean.append({"name": name.strip(), "kills": kills, "deaths": deaths, "won": won})
    if clean[0]["name"].lower() == clean[1]["name"].lower():
        return "the two players must have different names", None
    winners = sum(1 for p in clean if p["won"])
    if winners > 1:
        return "only one player can win", None
    return None, {"match_id": match_id, "players": clean, "draw": winners == 0}


def _apply(data, result):
    for p in result["players"]:
        key = p["name"].lower()
        row = data["players"].setdefault(key, {"name": p["name"], "wins": 0, "losses": 0, "draws": 0,
                                               "kills": 0, "deaths": 0, "matches": 0})
        row["name"] = p["name"]
        row["matches"] += 1
        row["kills"] += p["kills"]
        row["deaths"] += p["deaths"]
        if result["draw"]:
            row["draws"] += 1
        elif p["won"]:
            row["wins"] += 1
        else:
            row["losses"] += 1
    data["matches"].append(result["match_id"])
    if len(data["matches"]) > MAX_MATCH_IDS:
        del data["matches"][: len(data["matches"]) - MAX_MATCH_IDS]


class Handler(BaseHTTPRequestHandler):
    server_version = "CallOfLegendsBoard/1.0"

    def _send(self, code, obj):
        raw = json.dumps(obj).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def log_message(self, fmt, *args):
        sys.stderr.write("%s - %s\n" % (self.address_string(), fmt % args))

    def do_GET(self):
        url = urlparse(self.path)
        if url.path == "/health":
            return self._send(200, {"ok": True})
        if url.path == "/top":
            qs = parse_qs(url.query)
            try:
                limit = int(qs.get("limit", ["20"])[0])
            except ValueError:
                limit = 20
            limit = max(1, min(limit, 100))
            with _lock:
                rows = _ranked(_load(), limit)
            return self._send(200, {"players": rows})
        return self._send(404, {"error": "not found"})

    def do_POST(self):
        if urlparse(self.path).path != "/result":
            return self._send(404, {"error": "not found"})
        if not KEY or self.headers.get("X-Key", "") != KEY:
            return self._send(401, {"error": "bad key"})
        try:
            length = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            length = 0
        if length <= 0 or length > MAX_BODY:
            return self._send(413, {"error": "body must be 1-2048 bytes"})
        try:
            body = json.loads(self.rfile.read(length).decode("utf-8"))
        except (ValueError, UnicodeDecodeError):
            return self._send(400, {"error": "invalid JSON"})
        err, result = _validate(body)
        if err:
            return self._send(400, {"error": err})
        with _lock:
            data = _load()
            if result["match_id"] in data["matches"]:
                return self._send(409, {"error": "match already counted"})
            _apply(data, result)
            _save(data)
        return self._send(200, {"ok": True, "counted": True})


def main():
    if not KEY:
        sys.exit("Set LEADERBOARD_KEY before starting the leaderboard server.")
    host = os.environ.get("LEADERBOARD_HOST", "0.0.0.0")
    port = int(os.environ.get("LEADERBOARD_PORT", "8080"))
    srv = ThreadingHTTPServer((host, port), Handler)
    print("Leaderboard listening on %s:%d, data in %s" % (host, port, DATA_FILE), flush=True)
    srv.serve_forever()


if __name__ == "__main__":
    main()
