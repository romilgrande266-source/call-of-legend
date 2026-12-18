extends CanvasLayer
## In-match HUD: minimap, crosshair, hit markers, damage arcs, vignette, killfeed,
## score pill, ammo and health, callouts, the pause card and the match-end card.

var overlay: Control
var vignette_mat: ShaderMaterial
var score_label: Label
var fps_label: Label
var ammo_label: Label
var ammo_sub: Label
var hp_bar: ProgressBar
var hp_label: Label
var hp_ghost: ProgressBar
var hp_ticks: Control
var callout_panel: PanelContainer
var callout_label: Label
var feed_box: VBoxContainer
var pause_panel: PanelContainer
var sens_lbl: Label
var end_panel: PanelContainer
var end_title: Label
var end_grid: GridContainer
var loadout_panel: Control = null
var _hp_fill_style: StyleBoxFlat
var _hp_shown: float = 100.0
var _hp_ghost_delay: float = 0.0
var _hp_pulse: float = 0.0
var _specs: Dictionary = {}
var _minimap_style: StyleBoxFlat

var hit_alpha: float = 0.0
var hit_kind: String = "hit"
var callout_timer: float = 0.0
var damage_arcs: Array[Dictionary] = []
## On-screen damage numbers: {text, color, pos, life, size}.
var dmg_popups: Array[Dictionary] = []
var scoreboard_panel: PanelContainer = null
var _score_box: VBoxContainer = null
var _score_dirty: bool = false
var _own_picture: Texture2D = null
var _again_btn: Button = null
var _menu_btn: Button = null
var room_kills_label: Label = null
var room_time_label: Label = null
var room_deaths_label: Label = null


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_specs = WeaponData.get_all()
	_minimap_style = UIKit.box(Color(0.03, 0.04, 0.05, 0.82), 12, Color(0.89, 0.63, 0.23, 0.5), 1, 0)

	var vig := ColorRect.new()
	vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	vig.color = Color(0.0, 0.0, 0.0, 0.0)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette_mat = ShaderMaterial.new()
	vignette_mat.shader = load("res://shaders/damage_vignette.gdshader")
	vig.material = vignette_mat
	add_child(vig)

	overlay = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.draw.connect(_on_overlay_draw)
	overlay.draw.connect(_draw_popups)
	add_child(overlay)
	add_child(load("res://scripts/kill_fx_view.gd").new())

	_build_top_bar()
	_build_killfeed()
	_build_callout()
	_build_health()
	_build_ammo()
	_build_pause_panel()
	_build_end_panel()
	_build_portrait()
	_build_scoreboard()

	GameManager.hitmarker_triggered.connect(_on_hitmarker)
	GameManager.callout_triggered.connect(_on_callout)
	GameManager.killfeed_added.connect(_on_killfeed)
	GameManager.damage_taken.connect(_on_damage_taken)
	GameManager.damage_dealt.connect(_on_damage_dealt)
	GameManager.match_ended.connect(_on_match_ended)
	GameManager.pause_requested.connect(_toggle_pause)
	GameManager.scoreboard_requested.connect(_toggle_scoreboard)
	GameManager.loadout_requested.connect(_open_loadout)
	LanNet.scores_changed.connect(_on_scores_changed)


## Sets anchors to the bottom centre, with fixed offsets from there.
func _anchor_bottom(c: Control, left: float, right: float, top: float, bottom: float) -> void:
	c.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	c.offset_left = left
	c.offset_right = right
	c.offset_top = top
	c.offset_bottom = bottom
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _build_top_bar() -> void:
	var top := UIKit.pill(8)
	top.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top.offset_left = -230.0
	top.offset_right = 230.0
	top.offset_top = 10.0
	add_child(top)
	score_label = UIKit.label("", 18, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	if GameManager.lan_room:
		_build_room_top_row(top)
	else:
		top.add_child(score_label)

	fps_label = UIKit.label("", 13, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	fps_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	fps_label.offset_left = -150.0
	fps_label.offset_right = 150.0
	fps_label.offset_top = 96.0 if GameManager.lan_room else 62.0
	fps_label.add_theme_stylebox_override("normal", UIKit.box(Color(0.04, 0.05, 0.06, 0.78), 8, UIKit.EDGE, 1, 6))
	add_child(fps_label)


## The player's own profile picture, shown small under the minimap in every match.
func _build_portrait() -> void:
	_own_picture = GameManager.avatar_texture()
	# LAN room matches: no profile picture under the minimap.
	if LanNet.net_match:
		return
	var pic := ProfileAvatar.new()
	pic.custom_minimum_size = Vector2(56.0, 56.0)
	pic.size = Vector2(56.0, 56.0)
	pic.position = Vector2(16.0, 162.0)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.set_picture(_own_picture)
	pic.set_initials(LanNet.my_name())
	add_child(pic)


## LAN room matches: everyone's kills and deaths, top right under the pause button.
func _build_scoreboard() -> void:
	scoreboard_panel = UIKit.pill(10)
	scoreboard_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	scoreboard_panel.offset_left = -290.0
	scoreboard_panel.offset_right = -14.0
	scoreboard_panel.offset_top = 84.0
	scoreboard_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scoreboard_panel.visible = false
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scoreboard_panel.add_child(v)
	var board_title: String = "Scoreboard  ·  %s" % LanNet.mode_name(LanNet.room_mode)
	if LanNet.online_kill_target > 0:
		board_title += "  ·  FIRST TO %d" % LanNet.online_kill_target
	v.add_child(UIKit.eyebrow(board_title))
	_score_box = VBoxContainer.new()
	_score_box.add_theme_constant_override("separation", 4)
	_score_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_score_box)
	add_child(scoreboard_panel)
	_score_dirty = true


## Score button in a room match: show or hide the kills and deaths list.
func _toggle_scoreboard() -> void:
	if scoreboard_panel == null or not GameManager.lan_room or not GameManager.match_active:
		return
	scoreboard_panel.visible = not scoreboard_panel.visible
	_score_dirty = true


func _on_scores_changed() -> void:
	_score_dirty = true


func _rebuild_scoreboard() -> void:
	_score_dirty = false
	if not GameManager.lan_room or _score_box == null:
		return
	for c in _score_box.get_children():
		c.queue_free()
	var me: int = multiplayer.get_unique_id()
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(_score_cell("PLAYER", 11, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT, true))
	head.add_child(_score_cell("K", 11, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_RIGHT, false))
	head.add_child(_score_cell("D", 11, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_RIGHT, false))
	_score_box.add_child(head)
	for row in LanNet.scoreboard():
		var is_me: bool = int(row["pid"]) == me
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pic := ProfileAvatar.new()
		pic.custom_minimum_size = Vector2(30.0, 30.0)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if is_me:
			pic.set_picture(_own_picture)
		pic.set_initials(String(row["name"]))
		hb.add_child(pic)
		var name_text: String = String(row["name"])
		hb.add_child(_score_cell(name_text, 15, UIKit.ACCENT_HI if is_me else UIKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, true))
		hb.add_child(_score_cell(str(row["kills"]), 16, UIKit.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, false))
		hb.add_child(_score_cell(str(row["deaths"]), 16, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_RIGHT, false))
		_score_box.add_child(hb)


func _score_cell(text: String, font_size: int, color: Color, align: HorizontalAlignment, expand: bool) -> Label:
	var l := UIKit.label(text, font_size, color, align)
	l.custom_minimum_size = Vector2(0.0 if expand else 30.0, 0.0)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL if expand else Control.SIZE_SHRINK_END
	l.clip_text = true
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## A LAN room match goes back to the lobby, because the room is still open.
func _on_menu_pressed() -> void:
	var target: String = "res://scenes/lan_lobby.tscn" if GameManager.lan_room else "res://scenes/main_menu.tscn"
	# An online match goes back to the online lobby. Leaving before the end counts as a forfeit on the server.
	if LanNet.online:
		LanNet.forfeit_online()
		target = "res://scenes/online_lobby.tscn"
	get_tree().change_scene_to_file(target)


## Room match top bar, like the CS-style top timer: kills on the left, the countdown big in the middle, deaths on the right.
func _build_room_top_row(top: Control) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(row)
	room_kills_label = UIKit.label("", 16, UIKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	room_kills_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(room_kills_label)
	room_time_label = UIKit.label("", 30, UIKit.ACCENT_HI, HORIZONTAL_ALIGNMENT_CENTER)
	row.add_child(room_time_label)
	room_deaths_label = UIKit.label("", 16, UIKit.TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
	room_deaths_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(room_deaths_label)


func _build_killfeed() -> void:
	feed_box = VBoxContainer.new()
	feed_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	feed_box.offset_left = -320.0
	feed_box.offset_right = -78.0
	feed_box.offset_top = 16.0
	feed_box.add_theme_constant_override("separation", 4)
	feed_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(feed_box)


func _build_callout() -> void:
	callout_panel = PanelContainer.new()
	callout_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	callout_panel.offset_left = -190.0
	callout_panel.offset_right = 190.0
	callout_panel.offset_top = 98.0
	callout_panel.add_theme_stylebox_override("panel", UIKit.box(Color(0.03, 0.04, 0.05, 0.8), 12, Color(0.89, 0.63, 0.23, 0.45), 1, 10, 4))
	callout_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	callout_panel.visible = false
	callout_label = UIKit.label("", 20, UIKit.ACCENT_HI, HORIZONTAL_ALIGNMENT_CENTER)
	callout_panel.add_child(callout_label)
	add_child(callout_panel)


func _build_health() -> void:
	# Dark backing panel behind the bar and its label, so the HP readout reads over any scene.
	var hp_back := Panel.new()
	hp_back.add_theme_stylebox_override("panel", UIKit.box(Color(0.04, 0.05, 0.06, 0.78), 10, UIKit.EDGE, 1, 0))
	_anchor_bottom(hp_back, -206.0, 206.0, -46.0, -2.0)
	add_child(hp_back)

	# A pale ghost bar trails recent damage; the real HP bar sits on top of it.
	hp_ghost = _make_hp_bar()
	hp_ghost.add_theme_stylebox_override("fill", UIKit.box(Color("6f6659"), 6, Color(0, 0, 0, 0), 1, 0))
	hp_ghost.add_theme_stylebox_override("background", UIKit.box(Color(0.04, 0.05, 0.06, 0.9), 6, Color(0.89, 0.63, 0.23, 0.35), 1, 0))
	add_child(hp_ghost)

	hp_bar = _make_hp_bar()
	_hp_fill_style = UIKit.box(UIKit.GOOD, 6, Color(0, 0, 0, 0), 1, 0)
	hp_bar.add_theme_stylebox_override("fill", _hp_fill_style)
	hp_bar.add_theme_stylebox_override("background", StyleBoxEmpty.new())
	add_child(hp_bar)

	# Tick marks at 25 / 50 / 75 percent, drawn above the bar
	hp_ticks = Control.new()
	_anchor_bottom(hp_ticks, -196.0, 196.0, -38.0, -28.0)
	hp_ticks.draw.connect(_draw_hp_ticks)
	add_child(hp_ticks)

	hp_label = UIKit.label("", 14, UIKit.GOOD, HORIZONTAL_ALIGNMENT_CENTER)
	_anchor_bottom(hp_label, -196.0, 196.0, -26.0, -8.0)
	add_child(hp_label)


func _build_ammo() -> void:
	var ammo_box := UIKit.pill(10)
	_anchor_bottom(ammo_box, -120.0, 120.0, -170.0, -96.0)
	add_child(ammo_box)
	var av := VBoxContainer.new()
	av.alignment = BoxContainer.ALIGNMENT_CENTER
	av.add_theme_constant_override("separation", 0)
	ammo_box.add_child(av)
	ammo_label = UIKit.label("", 28, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	av.add_child(ammo_label)
	ammo_sub = UIKit.label("", 12, UIKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	av.add_child(ammo_sub)


func _make_hp_bar() -> ProgressBar:
	var b := ProgressBar.new()
	b.max_value = 100
	b.value = 100
	b.show_percentage = false
	_anchor_bottom(b, -196.0, 196.0, -38.0, -28.0)
	return b


func _build_pause_panel() -> void:
	pause_panel = UIKit.card(20)
	pause_panel.set_anchors_preset(Control.PRESET_CENTER)
	pause_panel.offset_left = -200.0
	pause_panel.offset_right = 200.0
	pause_panel.offset_top = -250.0
	pause_panel.offset_bottom = 250.0
	pause_panel.visible = false
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	pause_panel.add_child(vb)

	vb.add_child(UIKit.eyebrow("Paused"))
	vb.add_child(UIKit.label("Match paused", 28, UIKit.TEXT))
	sens_lbl = UIKit.label("TOUCH SENSITIVITY: %.2f" % GameManager.touch_sensitivity, 15, UIKit.TEXT_DIM)
	vb.add_child(sens_lbl)
	var sl := HSlider.new()
	sl.min_value = 0.4
	sl.max_value = 2.4
	sl.step = 0.05
	sl.value = GameManager.touch_sensitivity
	sl.custom_minimum_size = Vector2(280, 32)
	sl.value_changed.connect(func(v: float) -> void:
		GameManager.touch_sensitivity = v
		sens_lbl.text = "TOUCH SENSITIVITY: %.2f" % v
	)
	vb.add_child(sl)

	var cb_auto := CheckButton.new()
	cb_auto.text = "AUTO-FIRE ASSIST"
	cb_auto.button_pressed = GameManager.auto_fire
	cb_auto.toggled.connect(func(on: bool) -> void: GameManager.auto_fire = on)
	vb.add_child(cb_auto)
	var cb_gyro := CheckButton.new()
	cb_gyro.text = "GYROSCOPE AIM"
	cb_gyro.button_pressed = GameManager.gyro_enabled
	cb_gyro.toggled.connect(func(on: bool) -> void: GameManager.gyro_enabled = on)
	vb.add_child(cb_gyro)

	var btn_resume := UIKit.button("RESUME", "primary", 54.0)
	btn_resume.pressed.connect(_toggle_pause)
	vb.add_child(btn_resume)
	var btn_restart := UIKit.button("RESTART", "secondary", 48.0)
	btn_restart.pressed.connect(func() -> void:
		get_tree().paused = false
		get_tree().reload_current_scene()
	)
	vb.add_child(btn_restart)
	var btn_menu := UIKit.button("MAIN MENU", "ghost", 48.0)
	btn_menu.pressed.connect(func() -> void:
		get_tree().paused = false
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
	)
	vb.add_child(btn_menu)
	add_child(pause_panel)


func _build_end_panel() -> void:
	end_panel = UIKit.card(22)
	end_panel.set_anchors_preset(Control.PRESET_CENTER)
	end_panel.offset_left = -270.0
	end_panel.offset_right = 270.0
	end_panel.offset_top = -220.0
	end_panel.offset_bottom = 220.0
	end_panel.visible = false
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	end_panel.add_child(vb)

	vb.add_child(UIKit.eyebrow("Match over"))
	end_title = UIKit.label("", 42, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(end_title)
	end_grid = GridContainer.new()
	end_grid.columns = 3
	end_grid.add_theme_constant_override("h_separation", 10)
	end_grid.add_theme_constant_override("v_separation", 10)
	vb.add_child(end_grid)

	_again_btn = UIKit.button("PLAY AGAIN", "primary", 54.0)
	_again_btn.pressed.connect(func() -> void: get_tree().reload_current_scene())
	vb.add_child(_again_btn)
	_menu_btn = UIKit.button("MAIN MENU", "secondary", 48.0)
	_menu_btn.pressed.connect(_on_menu_pressed)
	vb.add_child(_menu_btn)
	add_child(end_panel)


func _fill_end_grid(acc: float) -> void:
	for c in end_grid.get_children():
		c.queue_free()
	var tiles := [
		["KILLS", str(GameManager.kills)],
		["DEATHS", str(GameManager.deaths)],
		["HEADSHOTS", str(GameManager.headshots)],
		["BEST STREAK", str(GameManager.best_streak)],
		["ACCURACY", "%.0f%%" % acc],
		["SCORE", str(GameManager.score)],
	]
	for t in tiles:
		end_grid.add_child(_stat_tile(String(t[0]), String(t[1])))


func _stat_tile(title: String, value: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(130, 70)
	p.add_theme_stylebox_override("panel", UIKit.box(UIKit.SURFACE_HI, 12, UIKit.EDGE, 1, 10))
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	p.add_child(v)
	v.add_child(UIKit.label(value, 24, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(UIKit.label(title, 11, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_CENTER))
	return p


func _toggle_pause() -> void:
	if not GameManager.match_active or loadout_panel != null:
		return
	var paused_now: bool = not get_tree().paused
	get_tree().paused = paused_now
	pause_panel.visible = paused_now
	if paused_now:
		TouchInput.reset_all()


## In-match LOADOUT button: pause the match and show the shared loadout picker.
func _open_loadout() -> void:
	if not GameManager.match_active or get_tree().paused or loadout_panel != null:
		return
	get_tree().paused = true
	TouchInput.reset_all()
	var panel = load("res://scripts/loadout_panel.gd").new()
	panel.closed.connect(_close_loadout)
	loadout_panel = panel
	add_child(panel)


func _close_loadout() -> void:
	if loadout_panel != null:
		loadout_panel.queue_free()
		loadout_panel = null
	get_tree().paused = false
	TouchInput.reset_all()


## FPS readout under the score pill. Green at 55+, amber at 40+, red below.
## Shows the lowered 3D resolution when keep_60fps has dropped it.
func _update_fps_label() -> void:
	fps_label.visible = GameManager.show_fps
	if not GameManager.show_fps:
		return
	var fps: int = int(Engine.get_frames_per_second())
	var ms: int = roundi(1000.0 / maxf(float(fps), 1.0))
	var text: String = "%d FPS  ·  %d ms" % [fps, ms]
	if GameManager.render_scale < 0.999:
		text += "  ·  %d%% RES" % roundi(GameManager.render_scale * 100.0)
	fps_label.text = text
	var col: Color = Color("7bd88f")
	var target: float = float(GameManager.governor_target())
	if float(fps) < target * 0.67:
		col = Color("e0604a")
	elif float(fps) < target * 0.92:
		col = Color("f2c357")
	fps_label.add_theme_color_override("font_color", col)


func _process(delta: float) -> void:
	_tick_popups(delta)
	_update_fps_label()
	if _score_dirty and scoreboard_panel != null and scoreboard_panel.visible:
		_rebuild_scoreboard()
	var mins: int = int(GameManager.time_remaining / 60.0)
	var secs: int = int(GameManager.time_remaining) % 60
	if GameManager.lan_room:
		room_kills_label.text = "KILLS %02d" % GameManager.kills
		room_time_label.text = "%02d:%02d" % [mins, secs]
		room_deaths_label.text = "DEATHS %02d" % GameManager.deaths
	elif GameManager.training_mode:
		score_label.text = "TRAINING   ·   KILLS %02d   ·   DEATHS %02d" % [GameManager.kills, GameManager.deaths]
	elif GameManager.practice_mode:
		score_label.text = "PRACTICE   ·   KILLS %02d   ·   DEATHS %02d" % [GameManager.kills, GameManager.deaths]
	else:
		score_label.text = "YOU %02d/%02d   ·   %02d:%02d   ·   KIA %02d" % [GameManager.kills, GameManager.kill_target, mins, secs, GameManager.deaths]

	var p: Node3D = GameManager.player_ref
	if is_instance_valid(p):
		var hp: float = float(p.get("health"))
		var dflash: float = float(p.get("damage_flash"))
		_update_hp_bar(delta, hp)
		hp_label.text = "HP %d  ·  %s  ·  FRAG %d" % [int(hp), String(p.get("stance")).to_upper(), int(p.get("grenades"))]
		var low: float = clampf((55.0 - hp) / 55.0, 0.0, 1.0)
		vignette_mat.set_shader_parameter("intensity", clampf(maxf(low * 0.78, dflash), 0.0, 1.0))
		_update_ammo(p)

	if hit_alpha > 0.0:
		hit_alpha = maxf(0.0, hit_alpha - delta * 5.2)
	if callout_timer > 0.0:
		callout_timer -= delta
		if callout_timer <= 0.0:
			callout_panel.visible = false
	for i in range(damage_arcs.size() - 1, -1, -1):
		damage_arcs[i]["alpha"] = float(damage_arcs[i]["alpha"]) - delta * 1.1
		if float(damage_arcs[i]["alpha"]) <= 0.0:
			damage_arcs.remove_at(i)

	overlay.queue_redraw()


func _update_ammo(p: Node3D) -> void:
	var wid: String = String(p.get("active_weapon"))
	var ammo_map: Dictionary = p.get("ammo") as Dictionary
	if wid == WeaponData.KNIFE:
		ammo_label.text = "KNIFE"
		ammo_sub.text = "COMBAT KNIFE"
	elif ammo_map.has(wid):
		var st: Dictionary = ammo_map[wid] as Dictionary
		ammo_sub.text = String((_specs[wid] as Dictionary)["name"])
		if bool(p.get("is_reloading")):
			ammo_label.text = "RELOADING"
		elif GameManager.unlimited_ammo():
			ammo_label.text = "%02d / --" % int(st["mag"])
		else:
			ammo_label.text = "%02d / %d" % [int(st["mag"]), int(st["reserve"])]


func _draw_hp_ticks() -> void:
	for tk in [0.25, 0.5, 0.75]:
		var tx: float = hp_ticks.size.x * float(tk)
		hp_ticks.draw_line(Vector2(tx, 0.0), Vector2(tx, hp_ticks.size.y), Color(0, 0, 0, 0.45), 1.5)


## Smooth HP bar: eases toward the real HP, the ghost bar trails recent damage,
## the colour follows health (green / amber / red) and the bar pulses when low.
func _update_hp_bar(delta: float, hp: float) -> void:
	if hp < _hp_shown - 0.5:
		_hp_ghost_delay = 0.45
	_hp_shown = lerpf(_hp_shown, hp, minf(1.0, delta * 10.0))
	hp_bar.value = _hp_shown
	if hp >= hp_ghost.value:
		hp_ghost.value = hp
	elif _hp_ghost_delay > 0.0:
		_hp_ghost_delay -= delta
	else:
		hp_ghost.value = maxf(hp, hp_ghost.value - delta * 35.0)
	var frac: float = clampf(_hp_shown / 100.0, 0.0, 1.0)
	var col: Color = UIKit.GOOD
	if frac <= 0.3:
		col = Color("e5483a")
	elif frac <= 0.6:
		col = UIKit.ACCENT_HI
	_hp_fill_style.bg_color = col
	hp_label.add_theme_color_override("font_color", col)
	var pulse: float = 0.0
	if frac < 0.25 and hp > 0.0:
		_hp_pulse += delta * 6.0
		pulse = sin(_hp_pulse) * 0.5 + 0.5
	hp_bar.modulate = Color(1.0, 1.0 - pulse * 0.5, 1.0 - pulse * 0.5, 1.0)


func _on_overlay_draw() -> void:
	var c: Vector2 = overlay.size * 0.5
	var p: Node3D = GameManager.player_ref

	if is_instance_valid(p) and float(p.get("ads_blend")) < 0.55 and float(p.get("respawn_timer")) <= 0.0 and not bool(p.get("is_scoped")):
		var g: float = float(p.get("crosshair_spread"))
		var l: float = 8.0
		var col: Color = Color(1.0, 0.35, 0.3, 0.92) if String(p.get("aim_target_name")) != "" else Color(1, 1, 1, 0.88)
		# Dark under-stroke first, so the reticle stays visible on bright backgrounds.
		var shadow := Color(0.0, 0.0, 0.0, 0.6)
		overlay.draw_line(c + Vector2(-g - l, 0), c + Vector2(-g, 0), shadow, 4.0)
		overlay.draw_line(c + Vector2(g, 0), c + Vector2(g + l, 0), shadow, 4.0)
		overlay.draw_line(c + Vector2(0, -g - l), c + Vector2(0, -g), shadow, 4.0)
		overlay.draw_line(c + Vector2(0, g), c + Vector2(0, g + l), shadow, 4.0)
		overlay.draw_line(c + Vector2(-g - l, 0), c + Vector2(-g, 0), col, 2.0)
		overlay.draw_line(c + Vector2(g, 0), c + Vector2(g + l, 0), col, 2.0)
		overlay.draw_line(c + Vector2(0, -g - l), c + Vector2(0, -g), col, 2.0)
		overlay.draw_line(c + Vector2(0, g), c + Vector2(0, g + l), col, 2.0)

	if hit_alpha > 0.0:
		var hc: Color = Color(1.0, 0.22, 0.2, hit_alpha) if hit_kind != "hit" else Color(1, 1, 1, hit_alpha)
		var r0: float = 5.0
		var r1: float = 13.0 if hit_kind != "hit" else 11.0
		overlay.draw_line(c + Vector2(-r1, -r1), c + Vector2(-r0, -r0), hc, 2.4)
		overlay.draw_line(c + Vector2(r1, -r1), c + Vector2(r0, -r0), hc, 2.4)
		overlay.draw_line(c + Vector2(-r1, r1), c + Vector2(-r0, r0), hc, 2.4)
		overlay.draw_line(c + Vector2(r1, r1), c + Vector2(r0, r0), hc, 2.4)

	for a in damage_arcs:
		var ang: float = float(a["angle"]) - PI * 0.5
		var al: float = float(a["alpha"])
		overlay.draw_arc(c, 88.0, ang - 0.35, ang + 0.35, 16, Color(0.95, 0.16, 0.14, al * 0.85), 5.0)

	# Top-left minimap
	var mpos := Vector2(16, 16)
	var msize: float = 132.0
	var half: float = GameManager.arena_half
	var map_scale: float = msize / (half * 2.0)
	overlay.draw_style_box(_minimap_style, Rect2(mpos, Vector2(msize, msize)))
	for r in GameManager.minimap_rects:
		var rx: float = mpos.x + (float(r["x"]) - float(r["w"]) * 0.5 + half) * map_scale
		var ry: float = mpos.y + (float(r["z"]) - float(r["d"]) * 0.5 + half) * map_scale
		var rc := Color(0.45, 0.48, 0.5, 0.65)
		if String(r["kind"]) == "container":
			rc = Color(0.62, 0.52, 0.36, 0.75)
		elif String(r["kind"]) == "deck":
			rc = Color(0.55, 0.6, 0.66, 0.5)
		overlay.draw_rect(Rect2(rx, ry, float(r["w"]) * map_scale, float(r["d"]) * map_scale), rc, true)

	var now: float = float(Time.get_ticks_msec()) / 1000.0
	for e in GameManager.enemies:
		if not is_instance_valid(e) or String(e.get("state")) == "dead":
			continue
		var fired: bool = now - float(e.get("last_fire_time")) < 2.2
		var spotted: bool = float(e.get("spotted_timer")) > 0.0
		if GameManager.uav_remaining > 0.0 or fired or spotted:
			var ep: Vector2 = mpos + Vector2((e.global_position.x + half) * map_scale, (e.global_position.z + half) * map_scale)
			overlay.draw_circle(ep, 3.8 if fired else 3.0, Color(1.0, 0.24, 0.2, 0.95))

	if is_instance_valid(p):
		var pp: Vector2 = mpos + Vector2((p.global_position.x + half) * map_scale, (p.global_position.z + half) * map_scale)
		var yaw: float = p.rotation.y
		var fwd := Vector2(-sin(yaw), -cos(yaw))
		overlay.draw_circle(pp, 3.8, Color(0.95, 0.76, 0.24, 1.0))
		overlay.draw_line(pp, pp + fwd * 12.0, Color(0.95, 0.76, 0.24, 0.9), 2.0)


func _on_hitmarker(kind: String) -> void:
	hit_kind = kind
	hit_alpha = 1.0


func _on_callout(points: String, label: String, col: Color) -> void:
	callout_label.text = "%s  %s" % [points, label]
	callout_label.add_theme_color_override("font_color", col)
	callout_panel.visible = true
	callout_timer = 1.25


func _on_killfeed(killer: String, victim: String, weapon: String, headshot: bool, is_player_kill: bool) -> void:
	var entry := PanelContainer.new()
	entry.add_theme_stylebox_override("panel", UIKit.box(Color(0.03, 0.04, 0.05, 0.78), 8, Color(0, 0, 0, 0), 1, 6))
	entry.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tag: String = " HS" if headshot else ""
	var col: Color = UIKit.ACCENT_HI if is_player_kill else Color("ff6b63")
	entry.add_child(UIKit.label("%s  [%s%s]  %s" % [killer, weapon, tag, victim], 14, col, HORIZONTAL_ALIGNMENT_RIGHT))
	feed_box.add_child(entry)
	feed_box.move_child(entry, 0)
	var tw: Tween = entry.create_tween()
	tw.tween_interval(4.2)
	tw.tween_property(entry, "modulate:a", 0.0, 0.7)
	tw.tween_callback(entry.queue_free)


func _on_damage_taken(source_pos: Vector3, amount: float) -> void:
	_show_incoming_number(amount)
	var p: Node3D = GameManager.player_ref
	if not is_instance_valid(p):
		return
	var to_src: Vector3 = source_pos - p.global_position
	var world_ang: float = atan2(to_src.x, to_src.z)
	var rel: float = wrapf(world_ang - (p.rotation.y + PI), -PI, PI)
	damage_arcs.append({"angle": -rel, "alpha": 1.0})


func _on_match_ended(victory: bool) -> void:
	end_panel.visible = true
	end_title.text = "VICTORY" if victory else "DEFEAT"
	end_title.add_theme_color_override("font_color", UIKit.ACCENT_HI if victory else Color("e04a42"))
	var acc: float = 0.0 if GameManager.shots_fired == 0 else (float(GameManager.shots_hit) / float(GameManager.shots_fired) * 100.0)
	_fill_end_grid(acc)
	if GameManager.lan_room:
		_again_btn.visible = false
		_menu_btn.text = "BACK TO LOBBY"


## Damage you took, on this screen: a red number near the top of the view that drifts up and fades.
func _show_incoming_number(amount: float) -> void:
	_add_popup("-" + str(roundi(amount)), Color(1.0, 0.33, 0.28), Vector2(overlay.size.x * 0.5 + randf_range(-70.0, 70.0), overlay.size.y * 0.36), 40)


## Damage you dealt, on this screen: just under the crosshair. Headshot red, through a wall cyan, body white.
func _on_damage_dealt(amount: float, is_head: bool, through_wall: bool) -> void:
	var value: String = "-" + str(roundi(amount))
	var col: Color = Color(1.0, 1.0, 1.0)
	var text: String = value
	var size: int = 34
	if is_head:
		text = "HEAD " + value
		col = Color(1.0, 0.3, 0.25)
		size = 40
	elif through_wall:
		text = "WALL " + value
		col = Color(0.45, 0.9, 1.0)
	_add_popup(text, col, Vector2(overlay.size.x * 0.5 + randf_range(-18.0, 18.0), overlay.size.y * 0.5 + 56.0), size)


func _add_popup(text: String, col: Color, pos: Vector2, size: int) -> void:
	dmg_popups.append({"text": text, "color": col, "pos": pos, "life": 1.0, "size": size})


func _tick_popups(delta: float) -> void:
	for i in range(dmg_popups.size() - 1, -1, -1):
		var d: Dictionary = dmg_popups[i]
		d["life"] = float(d["life"]) - delta
		d["pos"] = (d["pos"] as Vector2) + Vector2(0.0, -42.0 * delta)
		if float(d["life"]) <= 0.0:
			dmg_popups.remove_at(i)


func _draw_popups() -> void:
	var font: Font = ThemeDB.fallback_font
	for d in dmg_popups:
		var a: float = clampf(float(d["life"]) * 1.6, 0.0, 1.0)
		var size: int = int(d["size"])
		var text: String = String(d["text"])
		var pos: Vector2 = d["pos"] as Vector2
		var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var start: Vector2 = Vector2(pos.x - w * 0.5, pos.y)
		var col: Color = d["color"] as Color
		overlay.draw_string_outline(font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 8, Color(0.0, 0.0, 0.0, 0.9 * a))
		overlay.draw_string(font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(col.r, col.g, col.b, a))
