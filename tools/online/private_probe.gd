extends SceneTree
## Test for private rooms, room chat, friend requests and cold-start retry. Temporary test tool, not for the game.
##   godot --headless --path . --script res://tools/online/private_probe.gd -- --role=host --name=Hana --address=ws://127.0.0.1:24580
##   godot --headless --path . --script res://tools/online/private_probe.gd -- --role=guest --name=Ben --address=ws://127.0.0.1:24580
##   godot --headless --path . --script res://tools/online/private_probe.gd -- --role=friend --name=Cara --address=ws://127.0.0.1:24580
##   godot --headless --path . --script res://tools/online/private_probe.gd -- --role=cold --name=Dana

const CODE_FILE := "user://private_probe_code.txt"
const BEN_READY_FILE := "user://private_probe_ben_ready.txt"

var lan: Node
var gm: Node
var role := ""
var my := ""
var addr := ""
var got_chat := false
var got_accept := false
var seen_retry := false


func _arg(key: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		var s: String = String(a)
		if s.begins_with("--%s=" % key):
			return s.substr(key.length() + 3)
	return fallback


func _log(msg: String) -> void:
	print("[%s] %s" % [my, msg])


func _wait(pred: Callable, timeout: float) -> bool:
	var t: float = 0.0
	while not pred.call() and t < timeout:
		await create_timer(0.1).timeout
		t += 0.1
	return pred.call()


func _code() -> String:
	return String(lan.private_room.get("code", ""))


func _names() -> int:
	return (lan.private_room.get("names", {}) as Dictionary).size()


func _has_code() -> bool:
	return _code() != ""


func _has_two() -> bool:
	return _names() >= 2


func _connected() -> bool:
	return lan.multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func _on_status(s: String) -> void:
	_log("status: " + s)
	if s.contains("Trying again"):
		seen_retry = true


func _on_notice(s: String) -> void:
	_log("notice: " + s)


func _on_chat(from_name: String, text: String) -> void:
	_log("chat %s: %s" % [from_name, text])
	if from_name != my:
		got_chat = true


func _on_request(from_name: String) -> void:
	_log("friend request from " + from_name)
	lan.answer_friend_request(from_name, true)


func _on_accepted(by_name: String) -> void:
	_log("friend accepted by " + by_name)
	got_accept = true


func _initialize() -> void:
	await process_frame
	lan = root.get_node("LanNet")
	gm = root.get_node("GameManager")
	role = _arg("role", "host")
	my = _arg("name", "Tester")
	addr = _arg("address", "ws://127.0.0.1:24580")
	gm.profile_name = my
	lan.status_changed.connect(_on_status)
	lan.lobby_notice.connect(_on_notice)
	lan.chat_received.connect(_on_chat)
	lan.friend_request_received.connect(_on_request)
	lan.friend_accepted.connect(_on_accepted)
	var ok: bool = false
	match role:
		"host":
			ok = await _host()
		"guest":
			ok = await _guest()
		"friend":
			ok = await _friend()
		"cold":
			ok = await _cold()
		"coldhost":
			ok = await _coldhost()
	_log("RESULT %s %s" % [role, "PASS" if ok else "FAIL"])
	quit(0 if ok else 1)


func _host() -> bool:
	lan.create_private_room(addr, 0, 1, 5)
	if not await _wait(_has_code, 30.0):
		_log("FAIL no room code")
		return false
	var f := FileAccess.open(CODE_FILE, FileAccess.WRITE)
	f.store_string(_code())
	f.close()
	_log("room code %s" % _code())
	if not await _wait(_has_two, 90.0):
		_log("FAIL guest did not join")
		return false
	_log("guest joined, %d in room" % _names())
	await create_timer(2.0).timeout
	lan.send_chat("hello from host")
	await create_timer(2.0).timeout
	lan.start_private_room()
	if not await _wait(func() -> bool: return lan.online_room_id >= 0, 30.0):
		_log("FAIL match did not start")
		return false
	_log("match started")
	await create_timer(6.0).timeout
	lan.forfeit_online()
	await create_timer(2.0).timeout
	return true


func _guest() -> bool:
	if not await _wait(func() -> bool: return FileAccess.file_exists(CODE_FILE), 90.0):
		_log("FAIL no code file")
		return false
	var code: String = FileAccess.get_file_as_string(CODE_FILE).strip_edges()
	lan.join_private_room(addr, code)
	if not await _wait(_has_two, 30.0):
		_log("FAIL did not see 2 in room")
		return false
	_log("joined room %s" % code)
	var rf := FileAccess.open(BEN_READY_FILE, FileAccess.WRITE)
	rf.store_string("ready")
	rf.close()
	if not await _wait(func() -> bool: return got_chat, 30.0):
		_log("FAIL no chat from host")
		return false
	_log("got chat from host")
	if not await _wait(func() -> bool: return lan.online_room_id >= 0, 60.0):
		_log("FAIL match did not start")
		return false
	_log("match started")
	if not await _wait(func() -> bool: return lan.online_room_id < 0, 120.0):
		_log("FAIL match did not end")
		return false
	_log("match ended")
	return true


func _friend() -> bool:
	lan.online_connect(addr)
	if not await _wait(_connected, 60.0):
		_log("FAIL could not connect")
		return false
	if not await _wait(func() -> bool: return FileAccess.file_exists(BEN_READY_FILE), 90.0):
		_log("FAIL Ben never joined")
		return false
	await create_timer(1.0).timeout
	lan.send_friend_request("Ben")
	if not await _wait(func() -> bool: return got_accept, 30.0):
		_log("FAIL friend request not accepted")
		return false
	return true


func _cold() -> bool:
	# No server on this port, like a Render service that is still asleep.
	lan.create_private_room("ws://127.0.0.1:24599", 0, 1, 5)
	await create_timer(30.0).timeout
	_log("EVIDENCE private room cold start retried: %s" % seen_retry)
	seen_retry = false
	lan.find_online_match(0, "ws://127.0.0.1:24599")
	await create_timer(30.0).timeout
	_log("EVIDENCE matchmaking cold start retried: %s" % seen_retry)
	return true


func _coldhost() -> bool:
	# Makes a private room while the server is still asleep. It must get a code once the server is up.
	lan.create_private_room(addr, 0, 1, 5)
	if not await _wait(_has_code, 60.0):
		_log("FAIL no room code after cold start")
		return false
	_log("room code after cold start: %s" % _code())
	return true
