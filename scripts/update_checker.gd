class_name UpdateChecker
extends Node
## Looks for a newer APK on GitHub (the releases the Build APKs workflow publishes) and offers to download it.
## Android does not let a sideloaded game install an update by itself. So the download opens in the browser,
## and the player taps Install in the system dialog. Runs on Android only.

signal update_available(version: String, url: String)

const REPO: String = "romilgrande266-source/call-of-legend"
const SETTINGS_PATH: String = "user://update.cfg"
## Checks at most this often. GitHub limits anonymous requests per IP, and many phones share one network.
const CHECK_INTERVAL_SECS: int = 6 * 60 * 60

var _http: HTTPRequest = null
var _checking: bool = false


func _ready() -> void:
	_http = HTTPRequest.new()
	add_child(_http)
	_http.request_completed.connect(_on_request_completed)


## Asks GitHub for the latest release. Does nothing off Android, while a check is running, or if one ran
## recently (unless force is true).
func check(force: bool = false) -> void:
	if not OS.has_feature("android") or _checking:
		return
	var last: float = float(_read_setting("last_check", 0.0))
	if not force and Time.get_unix_time_from_system() - last < CHECK_INTERVAL_SECS:
		return
	_checking = true
	var headers := PackedStringArray(["Accept: application/vnd.github+json", "User-Agent: CallOfLegendsV2"])
	if _http.request("https://api.github.com/repos/%s/releases/latest" % REPO, headers) != OK:
		_checking = false


## Remembers that the player chose "Later", so the same version is not offered again.
func dismiss(version: String) -> void:
	_write_setting("dismissed", version)


func _on_request_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_checking = false
	# Record the time even when the request fails, so a bad connection does not retry on every menu open.
	_write_setting("last_check", Time.get_unix_time_from_system())
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		return
	var data: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(data) != TYPE_DICTIONARY:
		return
	var remote: String = String(data.get("tag_name", "")).trim_prefix("v")
	var local: String = String(ProjectSettings.get_setting("application/config/version", ""))
	if remote == "" or not _is_newer(remote, local):
		return
	if String(_read_setting("dismissed", "")) == remote:
		return
	var url: String = _apk_url(data, remote)
	if url != "":
		update_available.emit(remote, url)


## True when the release version is higher than the installed one, comparing major, minor, then patch.
func _is_newer(remote: String, local: String) -> bool:
	var a: PackedStringArray = remote.split(".")
	var b: PackedStringArray = local.split(".")
	for i in range(3):
		var x: int = int(a[i]) if i < a.size() else 0
		var y: int = int(b[i]) if i < b.size() else 0
		if x != y:
			return x > y
	return false


## The download link for this phone. It picks the build the app is running now (64-bit or 32-bit), so the
## update installs over it. Returns "" if the release has no APK for this build.
func _apk_url(release: Dictionary, version: String) -> String:
	var suffix: String = "64bit" if Engine.get_architecture_name().begins_with("arm64") else "32bit"
	var assets: Variant = release.get("assets", [])
	if typeof(assets) != TYPE_ARRAY:
		return ""
	for asset in assets:
		if typeof(asset) != TYPE_DICTIONARY:
			continue
		var asset_name: String = String(asset.get("name", ""))
		if asset_name.contains(version) and asset_name.ends_with("_%s.apk" % suffix):
			return String(asset.get("browser_download_url", ""))
	return ""


func _read_setting(key: String, default_value: Variant) -> Variant:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	return cfg.get_value("update", key, default_value)


func _write_setting(key: String, value: Variant) -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("update", key, value)
	cfg.save(SETTINGS_PATH)
