extends Control
## LAN lobby: host a room on the phone hotspot or search for one, pick the mode and map,
## then join with the room ID or the host IP. Match start is the next build.

var _status: Label
var _room_label: Label
var _ip_label: Label
var _create_btn: Button
var _mode_btns: Array[Button] = []
var _map_btns: Array[Button] = []
var _players_label: Label
var _rooms_box: VBoxContainer
var _rooms_sig: String = ""
var _code_edit: LineEdit
var _ip_edit: LineEdit
var _play_btn: Button
var _time_value: Label
var _time_minus: Button
var _time_plus: Button
var _mode_hint: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var backdrop := Control.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.draw.connect(UIKit.draw_backdrop.bind(backdrop))
	backdrop.resized.connect(backdrop.queue_redraw)
	add_child(backdrop)

	var pad: Vector4 = UIKit.safe_padding()
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", int(pad.x) + 16)
	margin.add_theme_constant_override("margin_top", int(pad.y))
	margin.add_theme_constant_override("margin_right", int(pad.z))
	margin.add_theme_constant_override("margin_bottom", int(pad.w))
	add_child(margin)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	margin.add_child(scroll)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 16)
	scroll.add_child(v)

	var head := HBoxContainer.new()
	var head_text := VBoxContainer.new()
	head_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_text.add_child(UIKit.eyebrow("Multiplayer  ·  LAN"))
	head_text.add_child(UIKit.label("LAN Lobby", 34, UIKit.TEXT))
	head.add_child(head_text)
	var back := UIKit.button("BACK", "ghost", 52.0, false)
	back.custom_minimum_size = Vector2(150, 52)
	back.pressed.connect(_on_back)
	head.add_child(back)
	v.add_child(head)

	var status_card := UIKit.card(16)
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 6)
	status_card.add_child(sv)
	sv.add_child(UIKit.label("No same Wi-Fi needed. The host turns on the phone hotspot, everyone connects to it, then joins. Room IDs are 4 digits.", 14, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT, true))
	_status = UIKit.label("Create a room, or search for one.", 17, UIKit.ACCENT)
	sv.add_child(_status)
	v.add_child(status_card)

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 16)
	v.add_child(cols)
	cols.add_child(_build_host_card())
	cols.add_child(_build_join_card())

	v.add_child(UIKit.label("Matches have no bots. With a room open, PLAY starts it on every phone in the room with the match time and map the host set. Rooms use practice rules: no kill limit and you respawn, and the timer ends the match. Players see each other on the scoreboard. With no room, PLAY OFFLINE runs a match alone for the match time you choose.", 13, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT, true))

	LanNet.status_changed.connect(_on_status)
	LanNet.lobby_changed.connect(_refresh)
	LanNet.rooms_changed.connect(_refresh_rooms)
	tree_exiting.connect(_on_exit)
	_refresh()
	_refresh_rooms()


func _build_host_card() -> Control:
	var card := UIKit.card(18)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	card.add_child(v)

	v.add_child(UIKit.eyebrow("Host a room"))
	_create_btn = UIKit.button("CREATE ROOM", "primary", 60.0)
	_create_btn.pressed.connect(_on_create)
	v.add_child(_create_btn)
	_room_label = UIKit.label("", 30, UIKit.TEXT)
	v.add_child(_room_label)
	_ip_label = UIKit.label("", 14, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT, true)
	v.add_child(_ip_label)

	v.add_child(UIKit.eyebrow("Mode  (host sets it)"))
	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 8)
	v.add_child(mode_row)
	for i in range(LanNet.MODES.size()):
		var mb := UIKit.button(LanNet.mode_name(i), "secondary", 48.0)
		mb.pressed.connect(_on_mode.bind(i))
		mode_row.add_child(mb)
		_mode_btns.append(mb)

	_mode_hint = UIKit.label("Practice rules: no kill limit, and you respawn. The match time ends it.", 14, UIKit.TEXT_DIM)
	v.add_child(_mode_hint)
	v.add_child(UIKit.eyebrow("Map  (host sets it)"))
	var map_row := HBoxContainer.new()
	map_row.add_theme_constant_override("separation", 8)
	v.add_child(map_row)
	for i in range(LanNet.MAPS.size()):
		var pb := UIKit.button(LanNet.map_name(i), "secondary", 48.0)
		pb.pressed.connect(_on_map.bind(i))
		map_row.add_child(pb)
		_map_btns.append(pb)

	v.add_child(UIKit.eyebrow("Match time  (host sets it)"))
	var time_row := HBoxContainer.new()
	time_row.add_theme_constant_override("separation", 8)
	v.add_child(time_row)
	_time_minus = UIKit.button("-", "secondary", 56.0, false)
	_time_minus.custom_minimum_size = Vector2(64, 56)
	_time_minus.pressed.connect(_change_time.bind(-1))
	time_row.add_child(_time_minus)
	_time_value = UIKit.label("", 24, UIKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	_time_value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	time_row.add_child(_time_value)
	_time_plus = UIKit.button("+", "secondary", 56.0, false)
	_time_plus.custom_minimum_size = Vector2(64, 56)
	_time_plus.pressed.connect(_change_time.bind(1))
	time_row.add_child(_time_plus)
	_play_btn = UIKit.button("PLAY", "primary", 60.0)
	_play_btn.pressed.connect(_on_play)
	v.add_child(_play_btn)
	_players_label = UIKit.label("", 15, UIKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, true)
	v.add_child(_players_label)
	return card


func _build_join_card() -> Control:
	var card := UIKit.card(18)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	card.add_child(v)

	v.add_child(UIKit.eyebrow("Join a room"))
	var search := UIKit.button("SEARCH ROOMS", "secondary", 56.0)
	search.pressed.connect(_on_search)
	v.add_child(search)
	_rooms_box = VBoxContainer.new()
	_rooms_box.add_theme_constant_override("separation", 8)
	v.add_child(_rooms_box)

	v.add_child(UIKit.eyebrow("Room ID"))
	var code_row := HBoxContainer.new()
	code_row.add_theme_constant_override("separation", 8)
	v.add_child(code_row)
	_code_edit = LineEdit.new()
	_code_edit.placeholder_text = "4-digit room ID"
	_code_edit.max_length = 4
	_code_edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	_code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code_edit.custom_minimum_size = Vector2(0, 56)
	code_row.add_child(_code_edit)
	var join_code_btn := UIKit.button("JOIN", "primary", 56.0, false)
	join_code_btn.custom_minimum_size = Vector2(130, 56)
	join_code_btn.pressed.connect(_on_join_code)
	code_row.add_child(join_code_btn)

	v.add_child(UIKit.eyebrow("Host IP  (only if no rooms show up)"))
	var ip_row := HBoxContainer.new()
	ip_row.add_theme_constant_override("separation", 8)
	v.add_child(ip_row)
	_ip_edit = LineEdit.new()
	_ip_edit.placeholder_text = "Host IP address"
	_ip_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ip_edit.custom_minimum_size = Vector2(0, 56)
	ip_row.add_child(_ip_edit)
	var join_ip_btn := UIKit.button("JOIN IP", "primary", 56.0, false)
	join_ip_btn.custom_minimum_size = Vector2(130, 56)
	join_ip_btn.pressed.connect(_on_join_ip)
	ip_row.add_child(join_ip_btn)
	return card


func _refresh() -> void:
	var in_room: bool = LanNet.in_room()
	var hosting: bool = LanNet.hosting
	var locked: bool = in_room and not hosting
	_create_btn.text = "LEAVE ROOM" if in_room else "CREATE ROOM"
	_play_btn.disabled = locked
	_play_btn.text = "PLAY" if hosting else "PLAY OFFLINE"
	_room_label.text = ("ROOM ID  %s" % LanNet.room_code) if LanNet.room_code != "" else "No room open"
	_ip_label.text = ("Your IP for manual join: %s" % _local_ip()) if hosting else "Create a room to host. Others join with the room ID."
	for i in range(_mode_btns.size()):
		_mode_btns[i].disabled = locked
		UIKit.choice(_mode_btns[i], i == LanNet.room_mode)
	for i in range(_map_btns.size()):
		_map_btns[i].disabled = locked
		UIKit.choice(_map_btns[i], i == LanNet.room_map)
	_time_value.text = "%d MIN" % LanNet.match_minutes()
	_time_minus.disabled = locked or LanNet.match_minutes() <= 1
	_time_plus.disabled = locked or LanNet.match_minutes() >= 30
	if in_room:
		var parts := PackedStringArray()
		for n in LanNet.players.values():
			parts.append(str(n))
		_players_label.text = "PLAYERS (%d/%d): %s" % [parts.size(), LanNet.MAX_PLAYERS, ", ".join(parts)]
	else:
		_players_label.text = ""


func _refresh_rooms() -> void:
	var sig := ""
	for code in LanNet.rooms:
		sig += "%s:%s;" % [code, str(LanNet.rooms[code]["info"])]
	if sig == _rooms_sig:
		return
	_rooms_sig = sig
	for c in _rooms_box.get_children():
		c.queue_free()
	if LanNet.rooms.is_empty():
		_rooms_box.add_child(UIKit.label("No rooms found yet. Use the same hotspot or Wi-Fi, then tap SEARCH ROOMS.", 14, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT, true))
		return
	for code in LanNet.rooms:
		var r: Dictionary = LanNet.rooms[code]
		var info: Dictionary = r["info"]
		var text := "ROOM %s  ·  %s  ·  %s  ·  %d PLAYERS" % [code, LanNet.mode_name(int(info.get("mode", 0))), LanNet.map_name(int(info.get("map", 0))), int(info.get("players", 1))]
		var b := UIKit.button(text, "secondary", 52.0)
		b.pressed.connect(_join_found.bind(String(r["address"])))
		_rooms_box.add_child(b)


func _on_status(text: String) -> void:
	_status.text = text
	_refresh()


func _on_back() -> void:
	AudioManager.play_sfx("ui_tap")
	LanNet.stop_search()
	LanNet.leave_room()
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func _on_create() -> void:
	AudioManager.play_sfx("ui_tap")
	if LanNet.in_room():
		LanNet.leave_room()
	else:
		LanNet.host_room()
	_refresh()


func _on_play() -> void:
	AudioManager.play_sfx("ui_tap")
	LanNet.start_match()


func _change_time(delta: int) -> void:
	AudioManager.play_sfx("ui_tap")
	LanNet.set_minutes(LanNet.match_minutes() + delta)
	_refresh()


func _on_mode(i: int) -> void:
	AudioManager.play_sfx("ui_tap")
	LanNet.set_mode(i)
	_refresh()


func _on_map(i: int) -> void:
	AudioManager.play_sfx("ui_tap")
	LanNet.set_map(i)
	_refresh()


func _on_search() -> void:
	AudioManager.play_sfx("ui_tap")
	LanNet.start_search()


func _on_join_code() -> void:
	var code := _code_edit.text.strip_edges()
	if code.length() != 4 or not code.is_valid_int():
		_status.text = "Type the 4-digit room ID."
		return
	LanNet.join_code(code)
	_refresh()


func _on_join_ip() -> void:
	var ip := _ip_edit.text.strip_edges()
	if ip == "":
		_status.text = "Type the host IP first."
		return
	LanNet.join_room(ip)
	_refresh()


func _join_found(ip: String) -> void:
	AudioManager.play_sfx("ui_tap")
	LanNet.join_room(ip)
	_refresh()


func _local_ip() -> String:
	var fallback := ""
	for a in IP.get_local_addresses():
		var s := String(a)
		if not s.contains(".") or s.begins_with("127.") or s.begins_with("169.254."):
			continue
		if s.begins_with("192.168.") or s.begins_with("172.20.10."):
			return s
		if fallback == "":
			fallback = s
	return fallback if fallback != "" else "unknown"


func _on_exit() -> void:
	if LanNet.status_changed.is_connected(_on_status):
		LanNet.status_changed.disconnect(_on_status)
	if LanNet.lobby_changed.is_connected(_refresh):
		LanNet.lobby_changed.disconnect(_refresh)
	if LanNet.rooms_changed.is_connected(_refresh_rooms):
		LanNet.rooms_changed.disconnect(_refresh_rooms)
