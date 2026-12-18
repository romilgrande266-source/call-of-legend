extends Control
## Loadout picker shared by the main menu and the in-match LOADOUT button.
## Pick the one gun you carry. The combat knife is always carried (SWITCH button).
## Emits closed when DONE is pressed; whoever opened it frees it.

signal closed

var _cards: Dictionary = {}   # weapon id -> {"button", "badge", "name"}
var _max: Dictionary = {}     # largest value of each stat across the guns, for the bars
var _equipped: Label


func _ready() -> void:
	# Keeps working while the match is paused (in-match LOADOUT button).
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.04, 0.05, 0.06, 0.94)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var card := UIKit.card(24)
	card.custom_minimum_size = Vector2(960, 0)
	center.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	card.add_child(v)

	v.add_child(UIKit.eyebrow("Loadout"))
	v.add_child(UIKit.label("Choose your gun", 34, UIKit.TEXT))
	v.add_child(UIKit.label("One gun per match. You always carry the combat knife, drawn with the SWITCH button.", 15, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT, true))

	_compute_maxima()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	v.add_child(row)
	var all := WeaponData.get_all()
	for wid in WeaponData.ORDER:
		if wid != WeaponData.KNIFE:
			row.add_child(_build_card(wid, all[wid] as Dictionary))

	_equipped = UIKit.label("", 17, UIKit.ACCENT)
	v.add_child(_equipped)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	v.add_child(foot)
	var default_btn := UIKit.button("DEFAULT", "ghost", 56.0)
	default_btn.pressed.connect(_on_default)
	foot.add_child(default_btn)
	var done := UIKit.button("DONE", "primary", 56.0)
	done.pressed.connect(_on_done)
	foot.add_child(done)

	_refresh()


func _compute_maxima() -> void:
	_max = {"damage": 0.0, "rate": 0.0, "mag": 0.0, "range": 0.0}
	var all := WeaponData.get_all()
	for wid in WeaponData.ORDER:
		if wid == WeaponData.KNIFE:
			continue
		var s: Dictionary = all[wid] as Dictionary
		_max["damage"] = maxf(float(_max["damage"]), float(s["damage"]))
		_max["rate"] = maxf(float(_max["rate"]), 1.0 / float(s["fire_interval"]))
		_max["mag"] = maxf(float(_max["mag"]), float(s["mag_size"]))
		_max["range"] = maxf(float(_max["range"]), float(s["range"]))


func _build_card(wid: String, spec: Dictionary) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(200, 300)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(_on_card.bind(wid))

	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		m.add_theme_constant_override(side, 16)
	b.add_child(m)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(v)

	var badge := UIKit.label("", 12, UIKit.TEXT_DIM)
	v.add_child(badge)
	var name_l := UIKit.label(String(spec["name"]), 22, UIKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, true)
	v.add_child(name_l)
	v.add_child(UIKit.label("%s  ·  %d RD" % [String(spec["fire_mode"]), int(spec["mag_size"])], 14, UIKit.TEXT_DIM))
	v.add_child(UIKit.divider())
	_add_meter(v, "DAMAGE", float(spec["damage"]) / float(_max["damage"]))
	_add_meter(v, "FIRE RATE", (1.0 / float(spec["fire_interval"])) / float(_max["rate"]))
	_add_meter(v, "MAGAZINE", float(spec["mag_size"]) / float(_max["mag"]))
	_add_meter(v, "RANGE", float(spec["range"]) / float(_max["range"]))

	_cards[wid] = {"button": b, "badge": badge, "name": name_l}
	return b


func _add_meter(parent: Control, title: String, value: float) -> void:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(UIKit.label(title, 11, UIKit.TEXT_DIM))
	row.add_child(UIKit.meter(value, UIKit.ACCENT))
	parent.add_child(row)


func _refresh() -> void:
	var sel: String = GameManager.loadout[0]
	for wid in _cards.keys():
		var c: Dictionary = _cards[wid]
		var on: bool = wid == sel
		var b := c["button"] as Button
		var fill := Color(0.89, 0.63, 0.23, 0.14) if on else UIKit.SURFACE_HI
		var edge := UIKit.ACCENT if on else UIKit.EDGE
		var edge_w: int = 2 if on else 1
		b.add_theme_stylebox_override("normal", UIKit.box(fill, 16, edge, edge_w, 0))
		b.add_theme_stylebox_override("hover", UIKit.box(fill.lightened(0.06), 16, edge, edge_w, 0))
		b.add_theme_stylebox_override("pressed", UIKit.box(fill.darkened(0.1), 16, edge, edge_w, 0))
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		var badge := c["badge"] as Label
		badge.text = "EQUIPPED" if on else "TAP TO EQUIP"
		badge.add_theme_color_override("font_color", UIKit.ACCENT if on else UIKit.TEXT_DIM)
		(c["name"] as Label).add_theme_color_override("font_color", UIKit.ACCENT_HI if on else UIKit.TEXT)
	var spec: Dictionary = WeaponData.get_all()[sel] as Dictionary
	_equipped.text = "EQUIPPED:  %s  +  COMBAT KNIFE" % String(spec["name"])


func _on_card(wid: String) -> void:
	AudioManager.play_sfx("ui_tap")
	GameManager.set_loadout([wid])
	_refresh()


func _on_default() -> void:
	AudioManager.play_sfx("ui_tap")
	GameManager.set_loadout(GameManager.default_loadout())
	_refresh()


func _on_done() -> void:
	AudioManager.play_sfx("ui_tap")
	closed.emit()
