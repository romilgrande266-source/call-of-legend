extends Control
## Shop: buy kill effects, sniper skins and shotgun skins with coins, then equip the ones you want.
## Emits closed when BACK is pressed; whoever opened it frees it.

signal closed

const PREVIEW_H: float = 124.0
const SKIN_PREVIEW_H: float = 150.0
## Shop keys for skin cards start with these, so a skin id can never clash with an effect id.
const SKIN_KEY: String = "skin:"
const SHOTGUN_KEY: String = "shotgun:"

var _title: Label
var _coins_label: Label
var _message: Label
var _tab_fx: Button
var _tab_skin: Button
var _tab_shotgun: Button
var _grid: GridContainer
var _buttons: Dictionary = {}                # shop key ("" = no effect, "skin:" / "shotgun:" = standard, else id) -> Button
var _previews: Array[Dictionary] = []        # effect cards: {"node": TextureRect, "frames": Array}
var _pivots: Array[Node3D] = []              # skin cards: the rifle pivot in each 3D preview
var _clock: float = 0.0
## Live 3D previews of the skins (one SubViewport each). Only the MEDIUM preset refreshes them on a timer.
var _subs: Array[SubViewport] = []
## Shop work still to do, one job a frame: decoding a kill effect strip, building a 3D skin preview. Doing them all in
## the tab's first frame froze the shop for seconds on a phone.
var _jobs: Array[Callable] = []
var _slow_timer: float = 0.0
const SLOW_PREVIEW_INTERVAL: float = 0.25
const PREVIEW_PX: Vector2i = Vector2i(320, 160)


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
	head_text.add_child(UIKit.eyebrow("Shop"))
	_title = UIKit.label("", 34, UIKit.TEXT)
	head_text.add_child(_title)
	header.add_child(head_text)
	_coins_label = UIKit.label("", 22, UIKit.ACCENT_HI, HORIZONTAL_ALIGNMENT_RIGHT)
	header.add_child(_coins_label)
	var back := UIKit.button("BACK", "ghost", 52.0, false)
	back.custom_minimum_size = Vector2(150, 52)
	back.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap")
		closed.emit()
	)
	header.add_child(back)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 12)
	v.add_child(tabs)
	_tab_fx = UIKit.button("EFFECTS", "secondary", 52.0, false)
	_tab_fx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_fx.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap")
		_show_tab("fx")
	)
	tabs.add_child(_tab_fx)
	_tab_skin = UIKit.button("SNIPER", "secondary", 52.0, false)
	_tab_skin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_skin.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap")
		_show_tab("skins")
	)
	tabs.add_child(_tab_skin)
	_tab_shotgun = UIKit.button("SHOTGUN", "secondary", 52.0, false)
	_tab_shotgun.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_shotgun.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap")
		_show_tab("shotgun")
	)
	tabs.add_child(_tab_shotgun)

	_message = UIKit.label("", 16, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT, true)
	v.add_child(_message)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)

	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 14)
	_grid.add_theme_constant_override("v_separation", 14)
	scroll.add_child(_grid)

	_show_tab("fx")


func _process(delta: float) -> void:
	_clock += delta
	# One job a frame (see _jobs), so the shop stays responsive while its cards fill in.
	if not _jobs.is_empty():
		var job: Callable = _jobs.pop_front()
		job.call()
	var idx: int = int(_clock * KillFxCatalog.PLAY_FPS) % KillFxCatalog.FRAME_COUNT
	for p in _previews:
		var frames: Array = p["frames"]
		if not frames.is_empty():
			(p["node"] as TextureRect).texture = frames[idx]
	for i in range(_pivots.size()):
		_pivots[i].rotation.y = -PI * 0.5 + sin(_clock * 0.6 + float(i)) * 0.3
	# MEDIUM: each preview renders one frame every SLOW_PREVIEW_INTERVAL seconds instead of every frame.
	if String(GameManager.preset["preview"]) == "slow":
		_slow_timer += delta
		if _slow_timer >= SLOW_PREVIEW_INTERVAL:
			_slow_timer = 0.0
			for sub in _subs:
				if is_instance_valid(sub):
					sub.render_target_update_mode = SubViewport.UPDATE_ONCE


func _exit_tree() -> void:
	# The decoded effect strips are only shown here: release them when the shop goes away.
	_jobs.clear()
	KillFxCatalog.clear_cache()
	_subs.clear()


## Fills the grid with one tab's cards: "fx" for kill effects, "skins" for sniper skins, "shotgun" for shotgun skins.
func _show_tab(tab: String) -> void:
	_jobs.clear()
	for c in _grid.get_children():
		c.queue_free()
	_buttons.clear()
	_previews.clear()
	_pivots.clear()
	_subs.clear()
	if tab == "skins":
		_title.text = "Sniper skins"
		_grid.add_child(_build_skin_card("", "skin"))
		for s in SniperSkinCatalog.SKINS:
			_grid.add_child(_build_skin_card(String((s as Dictionary)["id"]), "skin"))
		_set_message("Skins change your own sniper on screen. Other players do not see them yet.", false)
	elif tab == "shotgun":
		_title.text = "Shotgun skins"
		_grid.add_child(_build_skin_card("", "shotgun"))
		for s in ShotgunSkinCatalog.SKINS:
			_grid.add_child(_build_skin_card(String((s as Dictionary)["id"]), "shotgun"))
		_set_message("Skins change your own M870 on screen, and its sight stays on the crosshair. Other players do not see them yet.", false)
	else:
		_title.text = "Kill effects"
		_grid.add_child(_build_card(""))
		for e in KillFxCatalog.EFFECTS:
			_grid.add_child(_build_card(String((e as Dictionary)["id"])))
		_set_message("Buy an effect, then tap EQUIP. Coins come from kills in matches, not practice.", false)
	UIKit.choice(_tab_fx, tab == "fx")
	UIKit.choice(_tab_skin, tab == "skins")
	UIKit.choice(_tab_shotgun, tab == "shotgun")
	# Buttons inside the list must not block the drag, or the shop cannot be scrolled by touch.
	UIKit.let_drags_scroll(_grid)
	_refresh()


func _build_card(id: String) -> Control:
	var is_none: bool = id == ""
	var accent: Color = UIKit.TEXT_DIM if is_none else KillFxCatalog.color_of(id)
	var card := UIKit.card(14)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	card.add_child(v)

	# The well shows the effect looping, or says there is none.
	var well := PanelContainer.new()
	well.mouse_filter = Control.MOUSE_FILTER_PASS
	well.custom_minimum_size = Vector2(0, PREVIEW_H)
	well.add_theme_stylebox_override("panel", UIKit.box(Color(0.02, 0.025, 0.03), 12, Color(accent.r, accent.g, accent.b, 0.35), 1, 0))
	v.add_child(well)
	if is_none:
		var none_lbl := UIKit.label("No kill effect", 18, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_CENTER)
		none_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		none_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
		well.add_child(none_lbl)
	else:
		var pv := TextureRect.new()
		pv.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pv.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		well.add_child(pv)
		# The strip is decoded in its own frame (see _jobs); until then the well is empty.
		var load_strip := func() -> void:
			var frames: Array[AtlasTexture] = KillFxCatalog.frames(id)
			if not frames.is_empty():
				pv.texture = frames[0]
			_previews.append({"node": pv, "frames": frames})
		_jobs.append(load_strip)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	var name_text: String = "No effect" if is_none else String(KillFxCatalog.find(id)["name"])
	var name_lbl := UIKit.label(name_text, 22, UIKit.TEXT)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_lbl)
	var btn := UIKit.button("", "secondary", 56.0, false)
	btn.custom_minimum_size = Vector2(200, 56)
	btn.pressed.connect(_on_action.bind(id))
	row.add_child(btn)
	_buttons[id] = btn
	return card


## A skin card: a live 3D preview of the weapon with that skin, then its name and BUY / EQUIP.
## kind is "skin" for a sniper skin and "shotgun" for a shotgun skin. "" is the standard weapon.
func _build_skin_card(id: String, kind: String) -> Control:
	var is_none: bool = id == ""
	var accent: Color = UIKit.TEXT_DIM if is_none else _color_of(id, kind)
	var card := UIKit.card(14)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	card.add_child(v)

	var well := PanelContainer.new()
	well.mouse_filter = Control.MOUSE_FILTER_PASS
	well.clip_contents = true
	well.custom_minimum_size = Vector2(0, SKIN_PREVIEW_H)
	well.add_theme_stylebox_override("panel", UIKit.box(Color(0.02, 0.025, 0.03), 12, Color(accent.r, accent.g, accent.b, 0.35), 1, 0))
	v.add_child(well)
	var preview_mode: String = String(GameManager.preset["preview"])
	if preview_mode == "off":
		# LOW preset: no second world, no weapon model and no extra renderer for this card.
		well.add_child(_preview_off_note(accent))
	else:
		# The viewport is shown through a TextureRect, not a SubViewportContainer: the container makes Godot render
		# its viewport every frame whatever the update mode says, which would defeat the MEDIUM throttle.
		var view := TextureRect.new()
		view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		view.mouse_filter = Control.MOUSE_FILTER_IGNORE
		view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		well.add_child(view)
		var sub := SubViewport.new()
		sub.own_world_3d = true
		sub.transparent_bg = true
		sub.size = PREVIEW_PX
		# A slow preview starts with one frame; the timer in _process renders more. A live one renders when visible.
		sub.render_target_update_mode = SubViewport.UPDATE_ONCE if preview_mode == "slow" else SubViewport.UPDATE_WHEN_VISIBLE
		well.add_child(sub)
		view.texture = sub.get_texture()
		_subs.append(sub)
		# The 3D model is built in its own frame (see _jobs), so the tab opens at once.
		var build_model := func() -> void:
			_pivots.append(_build_preview(sub, id, kind))
		_jobs.append(build_model)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	var name_text: String = _standard_name(kind) if is_none else String(_item(id, kind)["name"])
	var name_lbl := UIKit.label(name_text, 22, UIKit.TEXT)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_lbl)
	var btn := UIKit.button("", "secondary", 56.0, false)
	btn.custom_minimum_size = Vector2(200, 56)
	btn.pressed.connect(_on_action.bind(_key_of(id, kind)))
	row.add_child(btn)
	_buttons[_key_of(id, kind)] = btn
	return card


## The plain tile a card shows instead of a 3D preview on the LOW preset.
func _preview_off_note(accent: Color) -> Control:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", UIKit.box(Color(accent.r, accent.g, accent.b, 0.14), 12, Color(0.0, 0.0, 0.0, 0.0), 0, 0))
	panel.add_child(UIKit.label("3D preview off on this phone", 15, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_CENTER, true))
	return panel


## Builds the lit 3D preview inside its own SubViewport: the rifle or shotgun with the skin on it. Returns the pivot to turn.
func _build_preview(sub: SubViewport, id: String, kind: String) -> Node3D:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.8, 0.85)
	e.ambient_light_energy = 0.9
	env.environment = e
	sub.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.2
	sun.rotation_degrees = Vector3(-35.0, 40.0, 0.0)
	sub.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 32.0
	sub.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 0.35, 2.0), Vector3(0.0, 0.02, -0.1))
	cam.current = true
	var pivot := Node3D.new()
	sub.add_child(pivot)
	var rig: Node3D
	if kind == "shotgun":
		rig = GunModels.build("m870", id)
	else:
		rig = SniperModels.build(id)
	pivot.add_child(rig)
	pivot.rotation.y = -PI * 0.5
	return pivot


func _refresh() -> void:
	_coins_label.text = "%d COINS" % GameManager.coins
	for key in _buttons:
		var k: String = String(key)
		var btn: Button = _buttons[key]
		if k.begins_with(SHOTGUN_KEY):
			_refresh_item(btn, k.substr(SHOTGUN_KEY.length()), "shotgun")
		elif k.begins_with(SKIN_KEY):
			_refresh_item(btn, k.substr(SKIN_KEY.length()), "skin")
		else:
			_refresh_item(btn, k, "fx")


func _refresh_item(btn: Button, id: String, kind: String) -> void:
	var equipped_id: String = _equipped(kind)
	if id == "":
		var none_on: bool = equipped_id == ""
		btn.text = "EQUIPPED" if none_on else "EQUIP"
		btn.disabled = none_on
		UIKit.choice(btn, not none_on)
	elif equipped_id == id:
		btn.text = "EQUIPPED"
		btn.disabled = true
		UIKit.choice(btn, true)
	elif _owned(id, kind):
		btn.text = "EQUIP"
		btn.disabled = false
		UIKit.choice(btn, true)
	else:
		var price: int = int(_item(id, kind)["price"])
		btn.text = "BUY  %d" % price
		btn.disabled = false
		UIKit.choice(btn, GameManager.coins >= price)


## The kind of card a shop key belongs to: "skin", "shotgun" or "fx". Per-kind lookups below use it.
func _key_of(id: String, kind: String) -> String:
	if kind == "shotgun":
		return SHOTGUN_KEY + id
	return SKIN_KEY + id


func _standard_name(kind: String) -> String:
	return "Standard M870" if kind == "shotgun" else "Standard M24"


func _color_of(id: String, kind: String) -> Color:
	return ShotgunSkinCatalog.color_of(id) if kind == "shotgun" else SniperSkinCatalog.color_of(id)


func _equipped(kind: String) -> String:
	match kind:
		"skin":
			return GameManager.equipped_skin
		"shotgun":
			return GameManager.equipped_shotgun_skin
	return GameManager.equipped_fx


func _owned(id: String, kind: String) -> bool:
	match kind:
		"skin":
			return GameManager.skin_owned(id)
		"shotgun":
			return GameManager.shotgun_skin_owned(id)
	return GameManager.fx_owned(id)


func _item(id: String, kind: String) -> Dictionary:
	match kind:
		"skin":
			return SniperSkinCatalog.find(id)
		"shotgun":
			return ShotgunSkinCatalog.find(id)
	return KillFxCatalog.find(id)


func _on_action(key: String) -> void:
	AudioManager.play_sfx("ui_tap")
	var kind: String = "fx"
	var id: String = key
	if key.begins_with(SHOTGUN_KEY):
		kind = "shotgun"
		id = key.substr(SHOTGUN_KEY.length())
	elif key.begins_with(SKIN_KEY):
		kind = "skin"
		id = key.substr(SKIN_KEY.length())
	if id == "" or _owned(id, kind):
		if kind == "skin":
			GameManager.equip_skin(id)
			if id == "":
				_set_message("The standard M24 is in your hands.", false)
			else:
				_set_message("%s is on your rifle from the next match." % String(_item(id, kind)["name"]), false)
		elif kind == "shotgun":
			GameManager.equip_shotgun_skin(id)
			if id == "":
				_set_message("The standard M870 is in your hands.", false)
			else:
				_set_message("%s is on your shotgun from the next match." % String(_item(id, kind)["name"]), false)
		else:
			GameManager.equip_fx(id)
			if id == "":
				_set_message("Kill effects are off.", false)
			else:
				_set_message("%s is on. It plays on every kill." % String(_item(id, kind)["name"]), false)
		_refresh()
		return
	var item: Dictionary = _item(id, kind)
	var price: int = int(item["price"])
	if GameManager.coins < price:
		_set_message("Not enough coins. You need %d more. Earn coins with kills in a match." % (price - GameManager.coins), true)
		return
	if kind == "skin":
		GameManager.buy_skin(id)
	elif kind == "shotgun":
		GameManager.buy_shotgun_skin(id)
	else:
		GameManager.buy_fx(id)
	_set_message("%s bought. Tap EQUIP to use it." % String(item["name"]), false)
	_refresh()


func _set_message(text: String, is_error: bool) -> void:
	_message.text = text
	_message.add_theme_color_override("font_color", UIKit.DANGER if is_error else UIKit.TEXT_DIM)
