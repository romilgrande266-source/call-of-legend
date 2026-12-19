#!/usr/bin/env python3
"""Online services for Call of Legends V2: the 1v1 leaderboard and player accounts.

Runs on Render (see render.yaml) or on your own VPS. Standard library only, plus psycopg when DATABASE_URL is set.

Environment:
    LEADERBOARD_KEY    required. Shared secret the game server sends in the X-Key header.
    DATABASE_URL       optional. Postgres connection string (Neon). Keeps accounts across restarts.
    ACCOUNT_FILE       optional. SQLite file for accounts when DATABASE_URL is not set (default: accounts.sqlite3 next to
                       this script). Free hosts lose local files on restart, so without DATABASE_URL keep admin backups.
    ADMIN_KEY          optional. Secret for the private /admin page. Empty = the page is off.
    LEADERBOARD_FILE   optional. JSON file for the stats (default: leaderboard.json next to this script).
    LEADERBOARD_HOST   optional. Address to listen on (default: 0.0.0.0).
    LEADERBOARD_PORT   optional. Port to listen on (default: 8080).

Endpoints:
    GET  /health                 -> {"ok": true}
    GET  /top?limit=20           -> ranked players (wins, then kills, fewer deaths, then name)
    POST /result                 -> one finished 1v1 match, JSON body, requires X-Key. Each match_id counts once.
    POST /account/register       -> {"name", "password", "data"} -> {"ok", "token", "name", "data"}
    POST /account/login          -> {"name", "password"}         -> {"ok", "token", "name", "data"}
    POST /account/save           -> {"token", "data"}            -> {"ok"}
    POST /account/logout         -> {"token"}                    -> {"ok"}
    GET  /admin?key=KEY          -> private page: registered players, backup, restore, delete
    GET  /admin/backup?key=KEY   -> JSON backup (salted password hashes, never plain passwords)
    POST /admin/restore          -> {"key", "data"} adds accounts from a backup; existing names are skipped
    POST /admin/delete           -> {"key", "name"} removes an account and its logins
    POST /admin/role             -> {"key", "name", "role"} sets developer, admin or member

Only results from real online matches are accepted: exactly two different players per match, no bots.
"""
import hashlib
import hmac
import html
import json
import os
import re
import secrets
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse, parse_qs

HERE = os.path.dirname(os.path.abspath(__file__))
KEY = os.environ.get("LEADERBOARD_KEY", "")
DATA_FILE = os.environ.get("LEADERBOARD_FILE", os.path.join(HERE, "leaderboard.json"))
DATABASE_URL = os.environ.get("DATABASE_URL", "").strip()
ACCOUNT_FILE = os.environ.get("ACCOUNT_FILE", os.path.join(HERE, "accounts.sqlite3"))
ADMIN_KEY = os.environ.get("ADMIN_KEY", "")

ROLES = ("developer", "admin", "member")
DEFAULT_ROLE = "member"


def _valid_role(value):
    return value if value in ROLES else DEFAULT_ROLE

MAX_BODY = 2048                    # /result
MAX_ACCOUNT_BODY = 131072          # account calls, with the profile inside
MAX_RESTORE_BODY = 20 * 1024 * 1024
MAX_PROFILE_JSON = 65536           # one saved profile, as JSON text
MAX_MATCH_IDS = 20000
MAX_RESTORE_ACCOUNTS = 100000

NAME_RE = re.compile(r"^[A-Za-z0-9 _.\-]{1,16}$")
MATCH_RE = re.compile(r"^[A-Za-z0-9_\-]{8,64}$")
ACCOUNT_NAME_RE = re.compile(r"^[A-Za-z0-9 _.\-]{3,14}$")
HEX_RE = re.compile(r"^[0-9a-f]{1,256}$")
PASSWORD_MIN = 6
PASSWORD_MAX = 100

_lock = threading.Lock()
ACCOUNTS = None  # set in main()


# ---------------------------------------------------------------- leaderboard (unchanged rules)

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


# ---------------------------------------------------------------- accounts

def _clean_name(raw):
    """The trimmed account name, or None when it is not a valid one."""
    if not isinstance(raw, str):
        return None
    name = raw.strip()
    return name if ACCOUNT_NAME_RE.match(name) else None


def _clean_profile(raw):
    """Returns (error, json_text) for the profile the game sends."""
    if raw is None:
        raw = {}
    if not isinstance(raw, dict):
        return "profile must be an object", None
    text = json.dumps(raw, ensure_ascii=False, separators=(",", ":"))
    if len(text.encode("utf-8")) > MAX_PROFILE_JSON:
        return "profile is too large", None
    return None, text


def hash_password(password, salt_hex=None):
    """Salted scrypt. Returns (salt_hex, hash_hex)."""
    salt = bytes.fromhex(salt_hex) if salt_hex else secrets.token_bytes(16)
    digest = hashlib.scrypt(password.encode("utf-8"), salt=salt, n=2 ** 14, r=8, p=1, dklen=32)
    return salt.hex(), digest.hex()


def check_password(password, salt_hex, hash_hex):
    _, digest = hash_password(password, salt_hex)
    return hmac.compare_digest(digest, hash_hex)


SCHEMA = [
    "CREATE TABLE IF NOT EXISTS accounts (name_key TEXT PRIMARY KEY, name TEXT NOT NULL, "
    "salt TEXT NOT NULL, hash TEXT NOT NULL, data TEXT NOT NULL, created_at BIGINT NOT NULL, "
    "role TEXT NOT NULL DEFAULT 'member')",
    "CREATE TABLE IF NOT EXISTS sessions (token TEXT PRIMARY KEY, name_key TEXT NOT NULL, "
    "created_at BIGINT NOT NULL)",
]


class Store:
    """Accounts and logins. Postgres when DATABASE_URL is set, otherwise one SQLite file."""

    def __init__(self, url, sqlite_path):
        self.url = url
        self.sqlite_path = sqlite_path
        self.kind = "postgres" if url else "sqlite"
        self.lock = threading.Lock()
        self.conn = None
        self._connect()
        for stmt in SCHEMA:
            self._run(stmt)
        self._migrate()

    def _connect(self):
        if self.kind == "postgres":
            import psycopg  # installed from requirements.txt in the Render image
            self.conn = psycopg.connect(self.url, autocommit=True)
        else:
            import sqlite3
            self.conn = sqlite3.connect(self.sqlite_path, check_same_thread=False, isolation_level=None)

    def _run(self, sql, params=(), fetch=None):
        """fetch None returns the cursor; "one" or "all" returns rows. A Postgres connection that went to sleep is reopened once."""
        if self.kind == "sqlite":
            sql = sql.replace("%s", "?")
        with self.lock:
            for attempt in (1, 2):
                try:
                    if self.conn is None or getattr(self.conn, "closed", False):
                        self._connect()
                    cur = self.conn.execute(sql, params)
                    if fetch == "one":
                        return cur.fetchone()
                    if fetch == "all":
                        return cur.fetchall()
                    return cur
                except Exception:
                    if attempt == 2 or self.kind == "sqlite":
                        raise
                    try:
                        self.conn.close()
                    except Exception:
                        pass
                    self.conn = None

    def _migrate(self):
        """Adds the role column to accounts that were created before roles existed."""
        if self.kind == "postgres":
            self._run("ALTER TABLE accounts ADD COLUMN IF NOT EXISTS role TEXT NOT NULL DEFAULT 'member'")
        else:
            cols = [row[1] for row in self._run("PRAGMA table_info(accounts)", (), "all")]
            if "role" not in cols:
                self._run("ALTER TABLE accounts ADD COLUMN role TEXT NOT NULL DEFAULT 'member'")

    def find(self, name_key):
        return self._run("SELECT name, salt, hash, data, created_at, role FROM accounts WHERE name_key = %s",
                         (name_key,), "one")

    def create(self, name, name_key, salt, digest, profile_json, created_at):
        self._run("INSERT INTO accounts (name_key, name, salt, hash, data, created_at) VALUES (%s, %s, %s, %s, %s, %s)",
                  (name_key, name, salt, digest, profile_json, created_at))

    def insert_if_missing(self, name, name_key, salt, digest, profile_json, created_at, role=DEFAULT_ROLE):
        cur = self._run("INSERT INTO accounts (name_key, name, salt, hash, data, created_at, role) "
                        "VALUES (%s, %s, %s, %s, %s, %s, %s) ON CONFLICT (name_key) DO NOTHING",
                        (name_key, name, salt, digest, profile_json, created_at, role))
        return cur.rowcount == 1

    def save_profile(self, name_key, profile_json):
        self._run("UPDATE accounts SET data = %s WHERE name_key = %s", (profile_json, name_key))

    def new_login(self, name_key):
        token = secrets.token_urlsafe(32)
        self._run("INSERT INTO sessions (token, name_key, created_at) VALUES (%s, %s, %s)",
                  (token, name_key, int(time.time())))
        return token

    def login_owner(self, token):
        row = self._run("SELECT name_key FROM sessions WHERE token = %s", (token,), "one")
        return row[0] if row else None

    def end_login(self, token):
        self._run("DELETE FROM sessions WHERE token = %s", (token,))

    def list_accounts(self):
        return self._run("SELECT name, created_at, role FROM accounts ORDER BY created_at, name_key", (), "all")

    def all_accounts(self):
        return self._run("SELECT name, salt, hash, data, created_at, role FROM accounts ORDER BY created_at, name_key",
                         (), "all")

    def set_role(self, name_key, role):
        cur = self._run("UPDATE accounts SET role = %s WHERE name_key = %s", (role, name_key))
        return cur.rowcount > 0

    def delete_account(self, name_key):
        cur = self._run("DELETE FROM accounts WHERE name_key = %s", (name_key,))
        self._run("DELETE FROM sessions WHERE name_key = %s", (name_key,))
        return cur.rowcount > 0


def _admin_ok(key):
    return bool(ADMIN_KEY) and isinstance(key, str) and hmac.compare_digest(key.encode("utf-8"), ADMIN_KEY.encode("utf-8"))


def _ph_time(ts):
    if not ts:
        return "(unknown)"
    return time.strftime("%Y-%m-%d %H:%M", time.gmtime(int(ts) + 8 * 3600)) + " (PH)"


ADMIN_SCRIPT = """
function keyParam(){return new URLSearchParams(location.search).get('key')||'';}
async function delAcc(b){
  var u=b.getAttribute('data-user');
  if(!confirm('Delete '+u+'? This cannot be undone.'))return;
  var r=await fetch('/admin/delete',{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({key:keyParam(),name:u})});
  var j=await r.json().catch(function(){return {};});
  if(!r.ok){alert(j.error||'Failed.');return;}
  location.reload();
}
function restoreBackup(){
  var f=document.getElementById('restoreFile').files[0];
  if(!f){alert('Choose the backup .json file first.');return;}
  var rd=new FileReader();
  rd.onload=async function(){
    var data;
    try{data=JSON.parse(rd.result);}catch(e){alert('That file is not valid JSON.');return;}
    var r=await fetch('/admin/restore',{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({key:keyParam(),data:data})});
    var j=await r.json().catch(function(){return {};});
    alert(j.message||j.error||'Done.');
    if(r.ok)location.reload();
  };
  rd.readAsText(f);
}
async function setRole(s){
  var u=s.getAttribute('data-user');
  var r=await fetch('/admin/role',{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({key:keyParam(),name:u,role:s.value})});
  var j=await r.json().catch(function(){return {};});
  if(!r.ok){alert(j.error||'Failed.');location.reload();return;}
}
document.getElementById('dl').href='/admin/backup?key='+encodeURIComponent(keyParam());
"""


def _admin_page():
    rows = []
    for name, created, role in ACCOUNTS.list_accounts():
        options = "".join('<option value="%s"%s>%s</option>'
                          % (r, " selected" if r == _valid_role(role) else "", r.capitalize()) for r in ROLES)
        rows.append('<tr><td>%s</td><td><select data-user="%s" onchange="setRole(this)">%s</select></td>'
                    '<td>%s</td><td><button data-user="%s" onclick="delAcc(this)">Delete</button></td></tr>'
                    % (html.escape(name), html.escape(name, quote=True), options,
                       _ph_time(created), html.escape(name, quote=True)))
    return (
        '<!doctype html><html><head><meta charset="utf-8">'
        '<meta name="viewport" content="width=device-width,initial-scale=1">'
        '<title>Call of Legends accounts</title></head>'
        '<body style="font-family:sans-serif;background:#111;color:#eee;padding:16px">'
        '<h2>Registered players: %d</h2>'
        '<p><a id="dl" href="#">Download backup</a></p>'
        '<p><input type="file" id="restoreFile" accept=".json,application/json"> '
        '<button onclick="restoreBackup()">Restore from backup</button></p>'
        '<table border="1" cellpadding="6" style="border-collapse:collapse">'
        '<tr><th>Name</th><th>Role</th><th>Registered</th><th></th></tr>%s</table>'
        '<script>%s</script></body></html>'
    ) % (len(rows), "".join(rows), ADMIN_SCRIPT)


class Handler(BaseHTTPRequestHandler):
    server_version = "CallOfLegendsBoard/1.1"

    def _send(self, code, obj):
        raw = json.dumps(obj).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def _send_html(self, code, text):
        raw = text.encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(raw)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(raw)

    def _json_body(self, limit):
        """Returns (object, None), or (None, message) when the body is missing, too large or not JSON."""
        try:
            length = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            length = 0
        if length <= 0 or length > limit:
            return None, "request body is missing or too large"
        try:
            return json.loads(self.rfile.read(length).decode("utf-8")), None
        except (ValueError, UnicodeDecodeError):
            return None, "invalid JSON"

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
        if url.path in ("/admin", "/admin/backup"):
            return self._get_admin(url)
        return self._send(404, {"error": "not found"})

    def do_POST(self):
        path = urlparse(self.path).path
        if path == "/result":
            return self._post_result()
        if path.startswith("/account/"):
            return self._post_account(path)
        if path.startswith("/admin/"):
            return self._post_admin(path)
        return self._send(404, {"error": "not found"})

    # -------------------------------------------------- leaderboard

    def _post_result(self):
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

    # -------------------------------------------------- accounts

    def _post_account(self, path):
        body, err = self._json_body(MAX_ACCOUNT_BODY)
        if err:
            return self._send(400, {"ok": False, "error": err})
        if not isinstance(body, dict):
            return self._send(400, {"ok": False, "error": "body must be a JSON object"})
        if path == "/account/register":
            return self._register(body)
        if path == "/account/login":
            return self._login(body)
        if path == "/account/save":
            return self._save_profile(body)
        if path == "/account/logout":
            token = body.get("token")
            if isinstance(token, str):
                ACCOUNTS.end_login(token)
            return self._send(200, {"ok": True})
        return self._send(404, {"ok": False, "error": "not found"})

    def _register(self, body):
        name = _clean_name(body.get("name"))
        if name is None:
            return self._send(400, {"ok": False, "error": "Name must be 3 to 14 letters, numbers, spaces, '_', '.' or '-'."})
        password = body.get("password")
        if not isinstance(password, str) or not PASSWORD_MIN <= len(password) <= PASSWORD_MAX:
            return self._send(400, {"ok": False, "error": "Password must be %d to %d characters." % (PASSWORD_MIN, PASSWORD_MAX)})
        err, profile = _clean_profile(body.get("data"))
        if err:
            return self._send(400, {"ok": False, "error": err})
        key = name.lower()
        taken = {"ok": False, "error": "That name is already registered. Log in instead."}
        if ACCOUNTS.find(key) is not None:
            return self._send(409, taken)
        salt, digest = hash_password(password)
        try:
            ACCOUNTS.create(name, key, salt, digest, profile, int(time.time()))
        except Exception:
            if ACCOUNTS.find(key) is not None:  # another request registered the same name first
                return self._send(409, taken)
            raise
        token = ACCOUNTS.new_login(key)
        return self._send(200, {"ok": True, "token": token, "name": name, "data": json.loads(profile), "role": DEFAULT_ROLE})

    def _login(self, body):
        name = _clean_name(body.get("name"))
        password = body.get("password")
        row = ACCOUNTS.find(name.lower()) if name else None
        if row is None or not isinstance(password, str) or not check_password(password, row[1], row[2]):
            return self._send(401, {"ok": False, "error": "Wrong name or password."})
        token = ACCOUNTS.new_login(name.lower())
        return self._send(200, {"ok": True, "token": token, "name": row[0], "data": json.loads(row[3]), "role": _valid_role(row[5])})

    def _save_profile(self, body):
        token = body.get("token")
        owner = ACCOUNTS.login_owner(token) if isinstance(token, str) else None
        if owner is None:
            return self._send(401, {"ok": False, "error": "Your login ended. Log in again."})
        err, profile = _clean_profile(body.get("data"))
        if err:
            return self._send(400, {"ok": False, "error": err})
        ACCOUNTS.save_profile(owner, profile)
        return self._send(200, {"ok": True})

    # -------------------------------------------------- admin

    def _get_admin(self, url):
        if not ADMIN_KEY:
            return self._send(503, {"ok": False, "error": "Admin page is off. Set ADMIN_KEY on the server first."})
        key = parse_qs(url.query).get("key", [""])[0]
        if not _admin_ok(key):
            return self._send(401, {"ok": False, "error": "Wrong or missing key."})
        if url.path == "/admin":
            return self._send_html(200, _admin_page())
        rows = ACCOUNTS.all_accounts()
        accounts = [{"name": n, "salt": s, "hash": h, "data": json.loads(d), "createdAt": c, "role": _valid_role(r)}
                    for n, s, h, d, c, r in rows]
        raw = json.dumps({"version": 1, "savedAt": int(time.time() * 1000), "accounts": accounts},
                         ensure_ascii=False).encode("utf-8")
        day = time.strftime("%Y-%m-%d", time.gmtime(time.time() + 8 * 3600))
        self.send_response(200)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Disposition", 'attachment; filename="call-of-legends-accounts-%s.json"' % day)
        self.send_header("Content-Length", str(len(raw)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(raw)

    def _post_admin(self, path):
        if not ADMIN_KEY:
            return self._send(503, {"ok": False, "error": "Admin page is off. Set ADMIN_KEY on the server first."})
        limit = MAX_RESTORE_BODY if path == "/admin/restore" else MAX_ACCOUNT_BODY
        body, err = self._json_body(limit)
        if err:
            return self._send(400, {"ok": False, "error": err})
        if not isinstance(body, dict):
            return self._send(400, {"ok": False, "error": "body must be a JSON object"})
        if not _admin_ok(body.get("key")):
            return self._send(401, {"ok": False, "error": "Wrong or missing key."})
        if path == "/admin/restore":
            return self._restore(body.get("data"))
        if path == "/admin/delete":
            return self._delete(body.get("name"))
        if path == "/admin/role":
            return self._set_role(body.get("name"), body.get("role"))
        return self._send(404, {"ok": False, "error": "not found"})

    def _restore(self, data):
        accounts = data.get("accounts") if isinstance(data, dict) else None
        if not isinstance(accounts, list):
            return self._send(400, {"ok": False, "error": "This is not a Call of Legends backup file."})
        added = 0
        skipped = 0
        now = int(time.time())
        for item in accounts[:MAX_RESTORE_ACCOUNTS]:
            if not isinstance(item, dict):
                skipped += 1
                continue
            name = _clean_name(item.get("name"))
            salt = item.get("salt")
            digest = item.get("hash")
            err, profile = _clean_profile(item.get("data"))
            if (not name or err or not isinstance(salt, str) or not HEX_RE.match(salt)
                    or not isinstance(digest, str) or not HEX_RE.match(digest)):
                skipped += 1
                continue
            created = item.get("createdAt")
            if not isinstance(created, int) or isinstance(created, bool):
                created = now
            role = _valid_role(item.get("role"))
            if ACCOUNTS.insert_if_missing(name, name.lower(), salt, digest, profile, created, role):
                added += 1
            else:
                skipped += 1
        return self._send(200, {"ok": True, "message": "Restored %d account(s). Skipped %d (already here or invalid)."
                                % (added, skipped)})

    def _set_role(self, raw_name, role):
        name = _clean_name(raw_name)
        if name is None:
            return self._send(400, {"ok": False, "error": "Name is not valid."})
        if role not in ROLES:
            return self._send(400, {"ok": False, "error": "Role must be developer, admin or member."})
        if not ACCOUNTS.set_role(name.lower(), role):
            return self._send(404, {"ok": False, "error": "Player not found."})
        return self._send(200, {"ok": True, "message": "%s is now %s." % (name, role)})

    def _delete(self, raw_name):
        name = _clean_name(raw_name)
        if name is None:
            return self._send(400, {"ok": False, "error": "Name is not valid."})
        if not ACCOUNTS.delete_account(name.lower()):
            return self._send(404, {"ok": False, "error": "Player not found."})
        return self._send(200, {"ok": True, "message": "Deleted %s." % name})


def main():
    global ACCOUNTS
    if not KEY:
        sys.exit("Set LEADERBOARD_KEY before starting the leaderboard server.")
    if DATABASE_URL:
        print("Accounts: Postgres (DATABASE_URL).", flush=True)
    else:
        print("WARNING: DATABASE_URL is not set. Accounts are kept in %s and are lost when the service restarts. "
              "Download an admin backup before each update." % ACCOUNT_FILE, flush=True)
    ACCOUNTS = Store(DATABASE_URL, ACCOUNT_FILE)
    host = os.environ.get("LEADERBOARD_HOST", "0.0.0.0")
    port = int(os.environ.get("LEADERBOARD_PORT", "8080"))
    srv = ThreadingHTTPServer((host, port), Handler)
    print("Leaderboard listening on %s:%d, data in %s" % (host, port, DATA_FILE), flush=True)
    srv.serve_forever()


if __name__ == "__main__":
    main()
