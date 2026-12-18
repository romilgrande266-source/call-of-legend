extends Control
## Live leaderboard from the VPS leaderboard server. Only online 1v1 matches count, so every name here has
## played a real online match. Emits closed when BACK is pressed; whoever opened it frees it.

signal closed

const LIMIT: int = 20

var _status: Label = null
var _list: VBoxContainer = null
var _request: HTTPRequest = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = UIKit.BG
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var pad: Vector4 = UIKit.safe_padding()
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", int(pad.x))
	margin.add_theme_constant_override("margin_top", int(pad.y))
	margin.add_theme_constant_override("margin_right", int(pad.z))
	margin.add_theme_constant_override("margin_bottom", int(pad.w))
	add_child(margin)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	margin.add_child(v)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	v.add_child(header)
	var head_text := VBoxContainer.new()
	head_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_text.add_child(UIKit.eyebrow("Online  ·  live players"))
	head_text.add_child(UIKit.label("Leaderboard", 34, UIKit.TEXT))
	header.add_child(head_text)
	var back := UIKit.button("BACK", "ghost", 52.0, false)
	back.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap")
		closed.emit()
	)
	header.add_child(back)

	_status = UIKit.label("", 16, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_CENTER, true)
	v.add_child(_status)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_list)

	_request = HTTPRequest.new()
	_request.timeout = 8.0
	_request.request_completed.connect(_on_request_completed)
	add_child(_request)
	_fetch()


func _fetch() -> void:
	var base: String = OnlineConfig.LEADERBOARD_URL.strip_edges()
	if base == "":
		_status.text = "The leaderboard server is not set up yet. Set its address in scripts/online_config.gd."
		return
	_status.text = "Loading the live leaderboard..."
	var err: int = _request.request(base.trim_suffix("/") + "/top?limit=%d" % LIMIT)
	if err != OK:
		_status.text = "Could not reach the leaderboard server."


func _on_request_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_status.text = "Could not load the leaderboard. Check your connection and try again."
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY or not (parsed as Dictionary).has("players"):
		_status.text = "The leaderboard server sent an unexpected answer."
		return
	_show_rows((parsed as Dictionary)["players"] as Array)


func _show_rows(players: Array) -> void:
	for c in _list.get_children():
		c.queue_free()
	if players.is_empty():
		_status.text = "No online matches yet. Win an online 1v1 to be the first on the board."
		return
	_status.text = "Top %d live players  ·  ranked by wins, then kills" % players.size()
	for p in players:
		_list.add_child(_row(p as Dictionary))


func _row(p: Dictionary) -> Control:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UIKit.box(UIKit.SURFACE, 12, UIKit.EDGE, 1, 12))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	box.add_child(h)
	h.add_child(UIKit.label("#%d" % int(p.get("rank", 0)), 18, UIKit.ACCENT_HI))
	var name_lbl := UIKit.label(String(p.get("name", "?")), 18, UIKit.TEXT)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(name_lbl)
	h.add_child(UIKit.label("%dW  %dL" % [int(p.get("wins", 0)), int(p.get("losses", 0))], 15, UIKit.TEXT_DIM))
	h.add_child(UIKit.label("%d K / %d D" % [int(p.get("kills", 0)), int(p.get("deaths", 0))], 15, UIKit.TEXT_DIM))
	return box
