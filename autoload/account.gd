extends Node
## Player accounts on the online server (Render, or your own VPS). The player registers or logs in with a name and a
## password. The profile (name, coins, skins, kill effects, loadout) is saved to the server a moment after each change,
## and again when the player leaves the game, so an update or a reinstall does not lose it. Logging in loads the saved
## profile onto this phone. The phone keeps only its login token and its own copy of the profile.

signal changed
signal op_finished(ok: bool, text: String)

const ACCOUNT_PATH: String = "user://account.cfg"
const MIN_NAME: int = 3
const MIN_PASSWORD: int = 6
const PUSH_DELAY: float = 2.0
const RETRY_DELAY: float = 15.0

var username: String = ""
var role: String = "member"
var _token: String = ""
var _save_in_flight: bool = false
var _save_again: bool = false
var _push_timer: Timer = null


func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(ACCOUNT_PATH) == OK:
		_token = String(cfg.get_value("account", "token", ""))
		username = String(cfg.get_value("account", "name", ""))
		role = String(cfg.get_value("account", "role", "member"))
	_push_timer = Timer.new()
	_push_timer.one_shot = true
	_push_timer.timeout.connect(_push_now)
	add_child(_push_timer)


func _notification(what: int) -> void:
	# Leaving the game (home button, closing the window): save now instead of waiting for the timer.
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		_push_now()


func logged_in() -> bool:
	return _token != ""


## The account role from the server: "Developer", "Admin" or "Member".
func role_label() -> String:
	match role:
		"developer":
			return "Developer"
		"admin":
			return "Admin"
	return "Member"


## Creates an account with this name and password. The profile on this phone becomes the account's profile.
func register(name_text: String, password: String) -> void:
	_send_auth("/account/register", name_text, password, true)


## Logs in. The profile saved on the server replaces the profile on this phone.
func login(name_text: String, password: String) -> void:
	_send_auth("/account/login", name_text, password, false)


## Ends the login on this phone. The profile stays on the phone and on the server.
func logout() -> void:
	_push_now()
	if logged_in():
		_post("/account/logout", {"token": _token}, _ignore)
	_clear_session()
	op_finished.emit(true, "Logged out. The profile stays on this phone.")


## Saves the profile to the server a moment after the last change. GameManager calls this on every profile change.
func queue_push() -> void:
	if not logged_in() or _push_timer == null:
		return
	_push_timer.start(PUSH_DELAY)


func _send_auth(path: String, name_text: String, password: String, is_register: bool) -> void:
	var clean: String = name_text.strip_edges()
	if clean.length() < MIN_NAME:
		op_finished.emit(false, "Name must be at least %d characters." % MIN_NAME)
		return
	if password.length() < MIN_PASSWORD:
		op_finished.emit(false, "Password must be at least %d characters." % MIN_PASSWORD)
		return
	var body: Dictionary = {"name": clean, "password": password}
	if is_register:
		body["data"] = GameManager.profile_snapshot()
	_post(path, body, func(ok: bool, code: int, data: Dictionary) -> void:
		if not ok or code != 200 or not bool(data.get("ok", false)):
			op_finished.emit(false, _error_text(ok, code, data))
			return
		_token = String(data.get("token", ""))
		username = String(data.get("name", clean))
		role = String(data.get("role", "member"))
		var remote: Variant = data.get("data", {})
		if not is_register and remote is Dictionary and not (remote as Dictionary).is_empty():
			GameManager.apply_profile_snapshot(remote as Dictionary)
		_save_session()
		GameManager.set_profile_name(username)
		queue_push()
		changed.emit()
		var done_text: String = ("Account created. Logged in as %s." % username) if is_register else ("Logged in as %s." % username)
		op_finished.emit(true, done_text)
	)


func _push_now() -> void:
	if not logged_in() or _push_timer == null:
		return
	if _save_in_flight:
		_save_again = true
		return
	_push_timer.stop()
	_save_in_flight = true
	_post("/account/save", {"token": _token, "data": GameManager.profile_snapshot()}, func(ok: bool, code: int, _data: Dictionary) -> void:
		_save_in_flight = false
		if code == 401:
			# The server no longer knows this login (the account was removed, or the login ended). Keep the local copy.
			_clear_session()
			op_finished.emit(false, "Your login ended. Log in again to keep saving to the server.")
			return
		if not ok or code != 200:
			_push_timer.start(RETRY_DELAY)
			return
		if _save_again:
			_save_again = false
			queue_push()
	)


func _error_text(ok: bool, code: int, data: Dictionary) -> String:
	if not ok or code == 0:
		return "Could not reach the server. It may be waking up: wait a minute and try again."
	return String(data.get("error", "Server error %d." % code))


func _ignore(_ok: bool, _code: int, _data: Dictionary) -> void:
	pass


func _save_session() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("account", "token", _token)
	cfg.set_value("account", "name", username)
	cfg.set_value("account", "role", role)
	cfg.save(ACCOUNT_PATH)


func _clear_session() -> void:
	_token = ""
	username = ""
	role = "member"
	_save_session()
	changed.emit()


func _base_url() -> String:
	var url: String = OnlineConfig.LEADERBOARD_URL.strip_edges().rstrip("/")
	if url != "" and not url.begins_with("http"):
		url = "https://" + url
	return url


## Sends a JSON POST to the online service. on_done gets (ok, http_code, parsed_body).
func _post(path: String, body: Dictionary, on_done: Callable) -> void:
	var url: String = _base_url()
	if url == "":
		on_done.call(false, 0, {})
		return
	var req := HTTPRequest.new()
	req.timeout = 25.0
	add_child(req)
	req.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, raw: PackedByteArray) -> void:
		req.queue_free()
		var parsed: Variant = JSON.parse_string(raw.get_string_from_utf8())
		var data: Dictionary = parsed if parsed is Dictionary else {}
		on_done.call(result == HTTPRequest.RESULT_SUCCESS, code, data)
	)
	var err: int = req.request(url + path, ["Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify(body))
	if err != OK:
		req.queue_free()
		on_done.call(false, 0, {})
