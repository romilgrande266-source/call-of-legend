extends Control
## Drag-to-place editor for the in-game touch buttons.
## Tap a button to select it, drag it to move it, and use the Size slider to resize
## only the selected button. Changes save as you go.

const GOLD := Color("e3a13a")
const INK := Color("0b0e11")
const PANEL_EDGE := Color("2b343f")
const BUTTON := Color("1e252d")
const BONE := Color("f4f1ea")
const MUTED := Color("8e98a4")

const BUTTON_IDS := ["fire_r", "fire_l", "ads", "jump", "crouch", "slide", "reload", "grenade", "uav", "loadout", "score", "switch", "pause"]
const BUTTON_ICON := {
	"fire_r": "btn_fire", "fire_l": "btn_fire", "ads": "btn_ads", "jump": "btn_jump",
	"crouch": "btn_crouch", "slide": "btn_slide", "reload": "btn_reload", "grenade": "btn_grenade", "uav": "btn_uav", "loadout": "btn_loadout", "score": "btn_score", "switch": "btn_switch", "pause": "btn_pause",
}
const BUTTON_LABEL := {
	"fire_r": "FIRE", "fire_l": "FIRE", "ads": "ADS", "jump": "JUMP", "crouch": "CROUCH", "slide": "SLIDE",
	"reload": "RLD", "grenade": "FRAG", "uav": "UAV", "loadout": "LOADOUT", "switch": "SWITCH", "score": "SCORE", "pause": "",
}
const BUTTON_NAME := {
	"fire_r": "FIRE (right)", "fire_l": "FIRE (left)", "ads": "ADS", "jump": "JUMP",
	"crouch": "CROUCH", "slide": "SLIDE", "reload": "RELOAD", "grenade": "FRAG", "uav": "UAV", "loadout": "LOADOUT", "switch": "SWITCH (GUN/KNIFE)", "score": "SCORE", "pause": "PAUSE",
}

var _icons: Dictionary = {}
var _selected: String = ""
var _drag_id: String = ""
var _drag_offset: Vector2 = Vector2.ZERO
var _drag_pos: Vector2 = Vector2.ZERO
var _selected_label: Label
var _size_slider: HSlider
var _size_value: Label
var _panel: PanelContainer = null
var _title_label: Label = null
var _panel_dragging: bool = false
var _panel_grab: Vector2 = Vector2.ZERO

func _init() -> void:
	anchor_right = 1.0
	anchor_bottom = 1.0
	mouse_filter = Control.MOUSE_FILTER_STOP

func _ready() -> void:
	_load_icons()
	_build_panel()
	_refresh_selection()

func _load_icons() -> void:
	var names := ["btn_fire", "btn_ads", "btn_jump", "btn_crouch", "btn_slide", "btn_reload", "btn_grenade", "btn_uav", "btn_loadout", "btn_switch", "btn_score", "btn_pause", "joystick_base"]
	for n in names:
		var path := "res://assets/ui/%s.png" % n
		if not ResourceLoader.exists(path):
			path = "res://assets/ui/%s.svg" % n
		if ResourceLoader.exists(path):
			_icons[n] = load(path)

func _build_panel() -> void:
	var panel := PanelContainer.new()
	_panel = panel
	panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	panel.offset_left = -240.0
	panel.offset_right = 240.0
	panel.offset_top = 12.0
	panel.add_theme_stylebox_override("panel", _box(Color(0.09, 0.11, 0.14, 0.95), 16, PANEL_EDGE))
	add_child(panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	panel.add_child(v)

	var title := Label.new()
	_title_label = title
	title.text = "CUSTOMIZE BUTTONS  ·  drag this bar to move the panel"
	title.mouse_filter = Control.MOUSE_FILTER_STOP
	title.gui_input.connect(_on_title_input)
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", GOLD)
	v.add_child(title)

	_selected_label = Label.new()
	_selected_label.add_theme_font_size_override("font_size", 16)
	_selected_label.add_theme_color_override("font_color", BONE)
	v.add_child(_selected_label)

	var size_head := HBoxContainer.new()
	var size_name := Label.new()
	size_name.text = "Size (selected button only)"
	size_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_name.add_theme_font_size_override("font_size", 16)
	size_head.add_child(size_name)
	_size_value = Label.new()
	_size_value.add_theme_font_size_override("font_size", 16)
	_size_value.add_theme_color_override("font_color", GOLD)
	size_head.add_child(_size_value)
	v.add_child(size_head)

	_size_slider = HSlider.new()
	_size_slider.min_value = GameManager.BUTTON_SIZE_MIN
	_size_slider.max_value = GameManager.BUTTON_SIZE_MAX
	_size_slider.step = 0.1
	_size_slider.custom_minimum_size = Vector2(0, 30)
	_size_slider.value_changed.connect(_on_size_changed)
	v.add_child(_size_slider)

	v.add_child(_slider_row("Opacity", 0.3, 1.0, 0.05, "button_opacity", "%.2f"))
	v.add_child(_toggle_row("Left-handed layout", "left_handed"))

	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 8)
	v.add_child(bottom)
	var same := _button("SIZE ALL", false)
	same.pressed.connect(_on_size_all)
	bottom.add_child(same)
	var reset := _button("RESET ALL", false)
	reset.pressed.connect(_on_reset_all)
	bottom.add_child(reset)
	var done := _button("DONE", true)
	done.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap")
		queue_free()
	)
	bottom.add_child(done)

func _draw() -> void:
	var vp: Vector2 = get_viewport_rect().size
	var alpha: float = GameManager.button_opacity
	draw_rect(Rect2(Vector2.ZERO, size), INK)

	# Move stick at its resting spot (fixed size)
	var jr: float = GameManager.joystick_radius()
	var jc: Vector2 = GameManager.joystick_rest_pos(vp)
	if _icons.has("joystick_base"):
		draw_texture_rect(_icons["joystick_base"] as Texture2D, Rect2(jc - Vector2.ONE * jr, Vector2.ONE * jr * 2.0), false, Color(1, 1, 1, alpha))
	else:
		draw_circle(jc, jr, Color(0.06, 0.08, 0.1, 0.4 * alpha))
	draw_string(ThemeDB.fallback_font, jc + Vector2(-jr, jr + 20.0), "MOVE", HORIZONTAL_ALIGNMENT_CENTER, jr * 2.0, 14, MUTED)

	# Weapon strip, fixed at the bottom
	var rw: float = 92.0
	var rh: float = 44.0
	var gun_count: int = GameManager.loadout.size() + 1
	var total_w: float = rw * float(gun_count) + 8.0 * float(maxi(gun_count - 1, 0))
	var wx: float = (vp.x - total_w) * 0.5
	var wy: float = vp.y - rh - 46.0
	draw_rect(Rect2(wx, wy, total_w, rh), Color(0.06, 0.08, 0.1, 0.5), true)
	draw_string(ThemeDB.fallback_font, Vector2(wx, wy + rh * 0.5 + 6.0), "WEAPONS (FIXED)", HORIZONTAL_ALIGNMENT_CENTER, total_w, 14, MUTED)
	draw_rect(Rect2(wx, vp.y - 38.0, total_w, 10.0), Color(0.06, 0.08, 0.1, 0.5), true)
	draw_string(ThemeDB.fallback_font, Vector2(wx, vp.y - 12.0), "HP BAR (FIXED)", HORIZONTAL_ALIGNMENT_CENTER, total_w, 14, MUTED)

	# Action buttons
	for id in BUTTON_IDS:
		var p: Vector2 = _pos_for(id, vp)
		var r: float = GameManager.button_radius(id)
		var iname: String = String(BUTTON_ICON[id])
		if _icons.has(iname):
			draw_texture_rect(_icons[iname] as Texture2D, Rect2(p - Vector2.ONE * r, Vector2.ONE * r * 2.0), false, Color(1, 1, 1, alpha))
		else:
			draw_circle(p, r, Color(0.08, 0.1, 0.12, 0.65 * alpha))
		if id == _selected:
			draw_arc(p, r + 7.0, 0.0, TAU, 48, GOLD, 3.0, true)
		var label: String = String(BUTTON_LABEL[id])
		if label != "":
			draw_string(ThemeDB.fallback_font, p + Vector2(-r, r + 18.0), label, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, 14, BONE)

## Dragging the title bar moves the panel, so it can be kept clear of the buttons.
func _on_title_input(event: InputEvent) -> void:
	var pressed: bool = false
	var pos: Vector2 = Vector2.ZERO
	if event is InputEventScreenTouch:
		pressed = (event as InputEventScreenTouch).pressed
		pos = (event as InputEventScreenTouch).position
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		pressed = mb.pressed
		pos = mb.position
	elif event is InputEventScreenDrag or event is InputEventMouseMotion:
		if _panel_dragging:
			var mpos: Vector2 = (event as InputEventScreenDrag).position if event is InputEventScreenDrag else (event as InputEventMouseMotion).position
			_move_panel(_title_label.get_global_transform_with_canvas() * mpos - _panel_grab)
			accept_event()
		return
	else:
		return
	_panel_dragging = pressed
	if pressed:
		_panel_grab = _title_label.get_global_transform_with_canvas() * pos - _panel.global_position
	accept_event()


func _move_panel(p: Vector2) -> void:
	if not is_instance_valid(_panel):
		return
	var vp: Vector2 = get_viewport_rect().size
	p.x = clampf(p.x, 0.0, maxf(0.0, vp.x - _panel.size.x))
	p.y = clampf(p.y, 0.0, maxf(0.0, vp.y - _panel.size.y))
	_panel.global_position = p


func _pos_for(id: String, vp: Vector2) -> Vector2:
	if id == _drag_id:
		return _drag_pos
	return GameManager.button_display_pos(id, vp)

func _gui_input(event: InputEvent) -> void:
	var vp: Vector2 = get_viewport_rect().size
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_try_start(st.position, vp)
		else:
			_end_drag(vp)
		accept_event()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			_try_start(mb.position, vp)
		else:
			_end_drag(vp)
		accept_event()
	elif event is InputEventScreenDrag or event is InputEventMouseMotion:
		if _drag_id == "":
			return
		var pos := Vector2.ZERO
		if event is InputEventScreenDrag:
			pos = (event as InputEventScreenDrag).position
		else:
			pos = (event as InputEventMouseMotion).position
		_drag_pos = pos - _drag_offset
		queue_redraw()
		accept_event()

## Tapping a button selects it and starts a drag. Tapping empty space clears the selection.
func _try_start(pos: Vector2, vp: Vector2) -> void:
	if _drag_id != "":
		return
	var best := ""
	var best_ratio := INF
	for id in BUTTON_IDS:
		var p: Vector2 = GameManager.button_display_pos(id, vp)
		var ratio: float = pos.distance_to(p) / GameManager.button_radius(id)
		if ratio <= 1.25 and ratio < best_ratio:
			best = id
			best_ratio = ratio
	_selected = best
	if best != "":
		_drag_id = best
		_drag_pos = GameManager.button_display_pos(best, vp)
		_drag_offset = pos - _drag_pos
	_refresh_selection()

func _end_drag(vp: Vector2) -> void:
	if _drag_id == "":
		return
	GameManager.set_button_pos(_drag_id, _drag_pos, vp)
	_drag_id = ""
	queue_redraw()

func _refresh_selection() -> void:
	if _selected == "":
		_selected_label.text = "Tap a button to select it"
		_size_value.text = "--"
		_size_slider.set_block_signals(true)
		_size_slider.editable = false
		_size_slider.set_block_signals(false)
	else:
		var s: float = GameManager.button_size(_selected)
		_selected_label.text = "Selected: %s" % BUTTON_NAME[_selected]
		_size_value.text = "%d%%" % roundi(s * 100.0)
		_size_slider.set_block_signals(true)
		_size_slider.editable = true
		_size_slider.value = s
		_size_slider.set_block_signals(false)
	queue_redraw()

func _on_size_changed(value: float) -> void:
	if _selected == "":
		return
	GameManager.set_button_size(_selected, value)
	_size_value.text = "%d%%" % roundi(value * 100.0)
	queue_redraw()

func _on_size_all() -> void:
	if _selected == "":
		return
	AudioManager.play_sfx("ui_tap")
	GameManager.set_all_button_sizes(GameManager.button_size(_selected))
	queue_redraw()

func _on_reset_all() -> void:
	AudioManager.play_sfx("ui_tap")
	GameManager.reset_button_layout()
	GameManager.reset_button_sizes()
	_refresh_selection()

func _slider_row(title: String, lo: float, hi: float, step: float, prop: String, fmt: String) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	var head := HBoxContainer.new()
	var name_lbl := Label.new()
	name_lbl.text = title
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.add_theme_font_size_override("font_size", 16)
	head.add_child(name_lbl)
	var val_lbl := Label.new()
	val_lbl.text = fmt % float(GameManager.get(prop))
	val_lbl.add_theme_color_override("font_color", GOLD)
	val_lbl.add_theme_font_size_override("font_size", 16)
	head.add_child(val_lbl)
	box.add_child(head)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = float(GameManager.get(prop))
	s.custom_minimum_size = Vector2(0, 30)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.value_changed.connect(func(val: float) -> void:
		val_lbl.text = fmt % val
		GameManager.set(prop, val)
		GameManager.save_settings()
		queue_redraw()
	)
	box.add_child(s)
	return box

func _toggle_row(title: String, prop: String) -> Control:
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(0, 36)
	var name_lbl := Label.new()
	name_lbl.text = title
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.add_theme_font_size_override("font_size", 16)
	row.add_child(name_lbl)
	var cb := CheckButton.new()
	cb.button_pressed = bool(GameManager.get(prop))
	cb.toggled.connect(func(on: bool) -> void:
		GameManager.set(prop, on)
		AudioManager.play_sfx("ui_tap", -4.0)
		GameManager.save_settings()
		queue_redraw()
	)
	row.add_child(cb)
	return row

func _button(text: String, primary: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 46)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 16)
	if primary:
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(state, INK)
		b.add_theme_stylebox_override("normal", _box(GOLD, 12))
		b.add_theme_stylebox_override("hover", _box(GOLD.lightened(0.12), 12))
		b.add_theme_stylebox_override("pressed", _box(GOLD.darkened(0.15), 12))
	else:
		b.add_theme_color_override("font_color", BONE)
		b.add_theme_stylebox_override("normal", _box(BUTTON, 12, PANEL_EDGE))
		b.add_theme_stylebox_override("hover", _box(BUTTON.lightened(0.08), 12, PANEL_EDGE))
		b.add_theme_stylebox_override("pressed", _box(BUTTON.darkened(0.1), 12, GOLD))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return b

func _box(bg: Color, radius: int, edge: Color = Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(10)
	if edge.a > 0.0:
		sb.set_border_width_all(2)
		sb.border_color = edge
	return sb
