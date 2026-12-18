class_name MatchmakingScreen
extends Control
## Matchmaking for the 1v1 box fight, styled as a search screen: the player's card on the left with a spinning
## search ring and a timer, the opponent's card on the right with a radar sweep and a loading bar. The opponent is
## a smart AI, so the search plays for a few seconds, then opponent_found is sent and the duel starts.

signal opponent_found(callsign: String)
signal cancelled

const SEARCH_LIMIT_SEC: float = 60.0
const SEARCH_MIN_SEC: float = 3.2
const SEARCH_MAX_SEC: float = 5.4
const FOUND_HOLD_SEC: float = 1.2
const CYAN: Color = Color("3fd7ff")
const CYAN_DIM: Color = Color(0.25, 0.85, 1.0, 0.3)
const PANEL: Color = Color(0.03, 0.09, 0.13, 0.86)
const SILHOUETTE: Color = Color(0.1, 0.35, 0.45, 0.45)

var _search_for: float = 4.0
var _elapsed: float = 0.0
var _found: bool = false
var _hold_left: float = 0.0
var _callsign: String = ""
var _ring_t: float = 0.0
var _radar_t: float = 0.0

var _ring: Control = null
var _opp_art: Control = null
var _timer_label: Label = null
var _left_status: Label = null
var _find_title: Label = null
var _opp_title: Label = null
var _opp_status: Label = null
var _bar: ProgressBar = null
var _cancel_btn: Button = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_search_for = randf_range(SEARCH_MIN_SEC, SEARCH_MAX_SEC)
	_callsign = EnemyAI.CALLSIGNS[randi() % EnemyAI.CALLSIGNS.size()]
	_build()


func _build() -> void:
	var backdrop := Control.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.draw.connect(_draw_backdrop.bind(backdrop))
	add_child(backdrop)

	var pad: Vector4 = UIKit.safe_padding()
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", int(pad.x) + 24)
	margin.add_theme_constant_override("margin_top", int(pad.y) + 12)
	margin.add_theme_constant_override("margin_right", int(pad.z) + 24)
	margin.add_theme_constant_override("margin_bottom", int(pad.w) + 12)
	add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	margin.add_child(col)

	# Top banner, like the matchmaking header in the reference.
	var banner := PanelContainer.new()
	banner.add_theme_stylebox_override("panel", UIKit.box(PANEL, 14, CYAN_DIM, 2, 12))
	banner.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bv := VBoxContainer.new()
	bv.alignment = BoxContainer.ALIGNMENT_CENTER
	banner.add_child(bv)
	bv.add_child(UIKit.label("MATCHMAKING: 1v1 BOX FIGHT", 22, CYAN, HORIZONTAL_ALIGNMENT_CENTER))
	bv.add_child(UIKit.label("SERVER: OFFLINE  ·  SMART AI OPPONENT", 13, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_CENTER))
	col.add_child(banner)

	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 18)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(row)
	row.add_child(_build_player_card())
	row.add_child(_build_opponent_card())

	_cancel_btn = UIKit.button("CANCEL", "ghost", 52.0, false)
	_cancel_btn.custom_minimum_size = Vector2(260.0, 52.0)
	_cancel_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_cancel_btn.pressed.connect(_on_cancel)
	col.add_child(_cancel_btn)


func _panel_card() -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.box(PANEL, 16, CYAN_DIM, 2, 16, 12))
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _build_player_card() -> PanelContainer:
	var card := _panel_card()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_child(v)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	v.add_child(head)
	var avatar := ProfileAvatar.new()
	avatar.custom_minimum_size = Vector2(56.0, 56.0)
	avatar.set_picture(GameManager.avatar_texture())
	avatar.set_initials(GameManager.profile_name)
	head.add_child(avatar)
	var names := VBoxContainer.new()
	head.add_child(names)
	names.add_child(UIKit.label("PLAYER 1 / YOU", 20, UIKit.TEXT))
	var who: String = GameManager.profile_name if GameManager.profile_name != "" else "OPERATOR"
	names.add_child(UIKit.label(who.to_upper(), 13, CYAN))
	_left_status = UIKit.label("STATUS: SEARCHING...", 13, UIKit.TEXT_DIM)
	names.add_child(_left_status)

	_ring = Control.new()
	_ring.custom_minimum_size = Vector2(0.0, 170.0)
	_ring.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.draw.connect(_draw_ring)
	v.add_child(_ring)

	_find_title = UIKit.label("FINDING OPPONENT...", 24, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(_find_title)
	_timer_label = UIKit.label("0:00 / 1:00", 20, CYAN, HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(_timer_label)
	v.add_child(UIKit.divider())

	var foot := HBoxContainer.new()
	v.add_child(foot)
	var mode := UIKit.label("1v1 BOX FIGHT  ·  FIRST TO %d" % GameManager.DUEL_KILL_TARGET, 13, UIKit.TEXT_DIM)
	mode.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(mode)
	foot.add_child(UIKit.label("SMART AI", 13, CYAN))
	return card


func _build_opponent_card() -> PanelContainer:
	var card := _panel_card()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_child(v)

	v.add_child(UIKit.label("OPPONENT", 20, UIKit.TEXT))
	_opp_status = UIKit.label("STATUS: SEARCHING...", 13, UIKit.TEXT_DIM)
	v.add_child(_opp_status)

	_opp_art = Control.new()
	_opp_art.custom_minimum_size = Vector2(0.0, 170.0)
	_opp_art.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_opp_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_opp_art.draw.connect(_draw_opponent)
	v.add_child(_opp_art)

	_opp_title = UIKit.label("SEARCHING OPPONENT...", 24, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(_opp_title)
	v.add_child(UIKit.label("MATCHMAKING IN PROGRESS...  LOOKING FOR A WORTHY ADVERSARY", 13, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_CENTER, true))

	_bar = ProgressBar.new()
	_bar.min_value = 0.0
	_bar.max_value = 100.0
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(0.0, 12.0)
	v.add_child(_bar)
	v.add_child(UIKit.label("LOADING", 12, CYAN, HORIZONTAL_ALIGNMENT_CENTER))
	return card


func _process(delta: float) -> void:
	_ring_t += delta * 4.2
	_radar_t += delta * 2.6
	if _found:
		_hold_left -= delta
		if _hold_left <= 0.0:
			set_process(false)
			opponent_found.emit(_callsign)
	else:
		_elapsed += delta
		_timer_label.text = "%s / 1:00" % _clock(minf(_elapsed, SEARCH_LIMIT_SEC))
		_bar.value = clampf(_elapsed / _search_for, 0.0, 1.0) * 100.0
		if _elapsed >= _search_for:
			_set_found()
	_ring.queue_redraw()
	_opp_art.queue_redraw()


func _set_found() -> void:
	_found = true
	_hold_left = FOUND_HOLD_SEC
	AudioManager.play_sfx("ui_tap")
	_find_title.text = "OPPONENT FOUND"
	_left_status.text = "STATUS: LOCKED IN"
	_opp_title.text = _callsign
	_opp_title.add_theme_color_override("font_color", UIKit.GOOD)
	_opp_status.text = "STATUS: READY"
	_bar.value = 100.0
	_cancel_btn.disabled = true


func _on_cancel() -> void:
	if _found:
		return
	AudioManager.play_sfx("ui_tap")
	cancelled.emit()
	queue_free()


func _clock(s: float) -> String:
	var whole: int = int(s)
	return "%d:%02d" % [whole / 60, whole % 60]


func _draw_backdrop(c: Control) -> void:
	var sz: Vector2 = c.size
	c.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.02, 0.04, 0.06), true)
	var grid: Color = Color(0.25, 0.85, 1.0, 0.06)
	var step: float = 48.0
	var x: float = 0.0
	while x < sz.x:
		c.draw_line(Vector2(x, 0.0), Vector2(x, sz.y), grid, 1.0)
		x += step
	var y: float = 0.0
	while y < sz.y:
		c.draw_line(Vector2(0.0, y), Vector2(sz.x, y), grid, 1.0)
		y += step
	c.draw_circle(sz * 0.5, sz.y * 0.6, Color(0.1, 0.45, 0.6, 0.07))


func _draw_ring() -> void:
	var c: Vector2 = _ring.size * 0.5
	var r: float = minf(c.x, c.y) - 6.0
	var col: Color = UIKit.GOOD if _found else CYAN
	_ring.draw_circle(c, r, Color(0.05, 0.16, 0.22, 0.55))
	_ring.draw_arc(c, r, 0.0, TAU, 96, CYAN_DIM, 2.0, true)
	_ring.draw_arc(c, r - 16.0, _ring_t, _ring_t + PI * 1.15, 64, col, 7.0, true)
	_ring.draw_arc(c, r - 30.0, -_ring_t * 1.7, -_ring_t * 1.7 + PI * 0.55, 48, CYAN_DIM, 4.0, true)
	for i in range(24):
		var a: float = TAU * float(i) / 24.0
		var dir: Vector2 = Vector2(cos(a), sin(a))
		_ring.draw_line(c + dir * (r - 4.0), c + dir * (r + 2.0), CYAN_DIM, 1.5)
	_ring.draw_circle(c, 7.0, col)


func _draw_opponent() -> void:
	var s: Vector2 = _opp_art.size
	var cx: float = s.x * 0.5
	var col: Color = UIKit.GOOD if _found else CYAN

	# The unknown opponent: a head and shoulders silhouette with a question mark.
	var head: Vector2 = Vector2(cx, s.y * 0.26)
	var hr: float = minf(s.y * 0.17, 34.0)
	_opp_art.draw_circle(head, hr, SILHOUETTE)
	_opp_art.draw_arc(head, hr, 0.0, TAU, 48, col, 2.0, true)
	var sw: float = minf(s.x * 0.5, 120.0)
	var shoulders := PackedVector2Array([
		Vector2(cx - sw, s.y), Vector2(cx - sw * 0.8, s.y * 0.62), Vector2(cx - sw * 0.3, s.y * 0.52),
		Vector2(cx + sw * 0.3, s.y * 0.52), Vector2(cx + sw * 0.8, s.y * 0.62), Vector2(cx + sw, s.y),
	])
	_opp_art.draw_colored_polygon(shoulders, SILHOUETTE)
	var outline := shoulders.duplicate()
	outline.append(shoulders[0])
	_opp_art.draw_polyline(outline, col, 2.0, true)
	if not _found:
		var font: Font = get_theme_default_font()
		_opp_art.draw_string(font, Vector2(cx - 30.0, head.y + hr * 0.6), "?", HORIZONTAL_ALIGNMENT_CENTER, 60.0, 48, col)

	# The radar gear on the chest: a sweep while searching, a solid lock once found.
	var rc: Vector2 = Vector2(cx, s.y * 0.66)
	var rr: float = minf(s.y * 0.2, 36.0)
	_opp_art.draw_circle(rc, rr, Color(0.02, 0.08, 0.12, 0.9))
	_opp_art.draw_arc(rc, rr, 0.0, TAU, 48, CYAN_DIM, 1.5, true)
	if not _found:
		var tip: Vector2 = rc + Vector2(cos(_radar_t), sin(_radar_t)) * rr
		_opp_art.draw_line(rc, tip, col, 2.0)
		_opp_art.draw_arc(rc, rr * 0.6, _radar_t - 1.2, _radar_t, 24, Color(col.r, col.g, col.b, 0.5), 3.0, true)
	_opp_art.draw_circle(rc, 4.0, col)
