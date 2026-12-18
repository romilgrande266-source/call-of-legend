extends Control
## Online lobby: queue for a real match on your own server, 1v1 or free for all. The server builds the matches and keeps
## the score. This screen is left when a match is found, and the map takes over.

var _status: Label
var _queue_label: Label
var _address_edit: LineEdit
var _find_1v1: Button
var _find_ffa: Button
var _cancel_btn: Button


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
	head_text.add_child(UIKit.eyebrow("Multiplayer  ·  Online"))
	head_text.add_child(UIKit.label("Online Match", 34, UIKit.TEXT))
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
	sv.add_child(UIKit.label("Matches run on your own server, over the internet, not on this phone. Type its address, then pick a mode. The server fills the queue and starts the match.", 14, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT, true))
	_status = UIKit.label("Type the server address, then pick a mode.", 17, UIKit.ACCENT)
	sv.add_child(_status)
	v.add_child(status_card)

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 16)
	v.add_child(cols)
	cols.add_child(_build_server_card())
	cols.add_child(_build_find_card())

	v.add_child(UIKit.label(_rules_text(), 13, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT, true))

	LanNet.status_changed.connect(_on_status)
	LanNet.queue_changed.connect(_on_queue)
	tree_exiting.connect(_on_exit)
	_refresh()


func _build_server_card() -> Control:
	var card := UIKit.card(18)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	card.add_child(v)

	v.add_child(UIKit.eyebrow("Server address"))
	_address_edit = LineEdit.new()
	_address_edit.placeholder_text = "wss://your-service.onrender.com"
	_address_edit.text = OnlineConfig.SERVER_ADDRESS
	_address_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_address_edit.custom_minimum_size = Vector2(0, 56)
	v.add_child(_address_edit)
	v.add_child(UIKit.label("Render: wss://NAME.onrender.com  ·  Own server: ws://IP:%d" % OnlineConfig.SERVER_PORT, 13, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT, true))
	return card


func _build_find_card() -> Control:
	var card := UIKit.card(18)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	card.add_child(v)

	v.add_child(UIKit.eyebrow("Find a match"))
	_find_1v1 = UIKit.button("1V1  ·  FIRST TO %d KILLS" % int(LanNet.ONLINE_RULES[0]["kills"]), "primary", 60.0)
	_find_1v1.pressed.connect(_on_find.bind(0))
	v.add_child(_find_1v1)
	_find_ffa = UIKit.button("FREE FOR ALL  ·  UP TO %d PLAYERS" % int(LanNet.ONLINE_RULES[1]["max"]), "secondary", 60.0)
	_find_ffa.pressed.connect(_on_find.bind(1))
	v.add_child(_find_ffa)
	_queue_label = UIKit.label("", 18, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(_queue_label)
	_cancel_btn = UIKit.button("CANCEL SEARCH", "ghost", 52.0)
	_cancel_btn.pressed.connect(_on_cancel)
	v.add_child(_cancel_btn)
	return card


func _rules_text() -> String:
	var one: Dictionary = LanNet.ONLINE_RULES[0]
	var ffa: Dictionary = LanNet.ONLINE_RULES[1]
	return "1V1: first to %d kills, or the most kills after %d minutes. Only 1V1 results count on the leaderboard. FREE FOR ALL: %d to %d players. A match starts when %d are waiting and %d seconds have passed, or as soon as %d have joined. The most kills after %d minutes wins. You respawn in both modes." % [
		int(one["kills"]), int(one["minutes"]),
		int(ffa["min"]), int(ffa["max"]),
		int(ffa["min"]), int(float(ffa["wait_ms"]) / 1000.0), int(ffa["max"]),
		int(ffa["minutes"]),
	]


func _on_find(mode: int) -> void:
	AudioManager.play_sfx("ui_tap")
	LanNet.find_online_match(mode, _address_edit.text)
	_refresh()


func _on_cancel() -> void:
	AudioManager.play_sfx("ui_tap")
	LanNet.cancel_online_search()
	_refresh()


func _on_back() -> void:
	AudioManager.play_sfx("ui_tap")
	LanNet.leave_online()
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func _on_status(text: String) -> void:
	_status.text = text
	_refresh()


func _on_queue(count: int, need: int) -> void:
	_queue_label.text = ("SEARCHING  ·  %d / %d PLAYERS" % [count, need]) if count > 0 else ""
	_refresh()


func _refresh() -> void:
	var searching: bool = LanNet.searching()
	_find_1v1.disabled = searching
	_find_ffa.disabled = searching
	_cancel_btn.visible = searching
	_address_edit.editable = not searching


func _on_exit() -> void:
	if LanNet.status_changed.is_connected(_on_status):
		LanNet.status_changed.disconnect(_on_status)
	if LanNet.queue_changed.is_connected(_on_queue):
		LanNet.queue_changed.disconnect(_on_queue)
