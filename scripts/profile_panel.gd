extends Control
## Profile: your picture (tap it to choose a new one), your favorite weapon, and your collection of weapons,
## sniper skins and kill effects. The kill effects play their animation. Emits closed when BACK is pressed;
## whoever opened it frees it.

signal closed

const PREVIEW_H: float = 124.0
const SWATCH_H: float = 96.0
## The collection tabs, in order.
const TABS: Array = ["weapons", "skins", "fx"]
const TAB_TITLES: Dictionary = {"weapons": "WEAPONS", "skins": "SKINS", "fx": "KILL EFFECTS"}

## Opens the picture chooser. The main menu sets it before the panel is added.
var picture_picker: Callable = Callable()

var _avatar: ProfileAvatar = null
var _name_label: Label = null
var _kills_label: Label = null
var _fav_label: Label = null
var _skins_label: Label = null
var _fx_label: Label = null
var _tab_buttons: Dictionary = {}          # tab id -> Button
var _grid: GridContainer = null
var _previews: Array[Dictionary] = []      # effect cards: {"node": TextureRect, "frames": Array}
var _clock: float = 0.0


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
	head_text.add_child(UIKit.eyebrow("Operator"))
	head_text.add_child(UIKit.label("Profile", 34, UIKit.TEXT))
	header.add_child(head_text)
	var back := UIKit.button("BACK", "ghost", 52.0, false)
	back.custom_minimum_size = Vector2(150, 52)
	back.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap")
		closed.emit()
	)
	header.add_child(back)

	# Everything under the header scrolls together, so the collection gets the room on a short phone screen.
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 14)
	scroll.add_child(content)

	content.add_child(_build_hero())

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 12)
	content.add_child(tabs)
	for tab in TABS:
		var b := UIKit.button(String(TAB_TITLES[tab]), "secondary", 52.0, false)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var key: String = tab
		b.pressed.connect(func() -> void:
			AudioManager.play_sfx("ui_tap")
			_show_tab(key)
		)
		tabs.add_child(b)
		_tab_buttons[tab] = b
	# Tab buttons must not block a drag, or the page cannot be scrolled from the tab row.
	UIKit.let_drags_scroll(tabs)

	content.add_child(UIKit.label("Kills in real matches count toward your favorite weapon. Buy skins and effects in the shop.", 15, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT, true))

	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 14)
	_grid.add_theme_constant_override("v_separation", 14)
	content.add_child(_grid)

	GameManager.avatar_changed.connect(_refresh_picture)
	_refresh_profile()
	_show_tab("weapons")


func _process(delta: float) -> void:
	_clock += delta
	var idx: int = int(_clock * KillFxCatalog.PLAY_FPS) % KillFxCatalog.FRAME_COUNT
	for p in _previews:
		var frames: Array = p["frames"]
		if not frames.is_empty():
			(p["node"] as TextureRect).texture = frames[idx]


func _exit_tree() -> void:
	# The decoded effect strips are only shown here: release them when the profile goes away.
	KillFxCatalog.clear_cache()
	_previews.clear()


## The picture, the name, and four numbers: kills, favorite weapon, skins owned and effects owned.
func _build_hero() -> Control:
	var card := UIKit.card(16)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 22)
	card.add_child(h)

	var pic_col := VBoxContainer.new()
	pic_col.alignment = BoxContainer.ALIGNMENT_CENTER
	pic_col.add_theme_constant_override("separation", 8)
	h.add_child(pic_col)
	_avatar = ProfileAvatar.new()
	_avatar.custom_minimum_size = Vector2(124.0, 124.0)
	_avatar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_avatar.set_tappable(true)
	_avatar.tapped.connect(_on_avatar_tapped)
	pic_col.add_child(_avatar)
	pic_col.add_child(UIKit.label("TAP TO CHANGE", 12, UIKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER))

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 8)
	h.add_child(info)
	_name_label = UIKit.label("", 30, UIKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, true)
	info.add_child(_name_label)
	var stats := GridContainer.new()
	stats.columns = 2
	stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats.add_theme_constant_override("h_separation", 22)
	stats.add_theme_constant_override("v_separation", 8)
	info.add_child(stats)
	_kills_label = _stat(stats, "KILLS")
	_fav_label = _stat(stats, "FAVORITE WEAPON")
	_skins_label = _stat(stats, "SNIPER SKINS")
	_fx_label = _stat(stats, "KILL EFFECTS")
	return card


## One stat: a small title over its value. Returns the value label.
func _stat(parent: Container, title: String) -> Label:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 2)
	parent.add_child(col)
	col.add_child(UIKit.eyebrow(title))
	var value := UIKit.label("", 20, UIKit.ACCENT_HI, HORIZONTAL_ALIGNMENT_LEFT, true)
	col.add_child(value)
	return value


func _refresh_profile() -> void:
	_refresh_picture()
	_name_label.text = GameManager.profile_name if GameManager.profile_name != "" else "Unnamed operator"
	_kills_label.text = str(GameManager.total_kills())
	var fav: String = GameManager.favorite_weapon()
	if fav == "":
		_fav_label.text = "None yet"
	else:
		var spec: Dictionary = WeaponData.get_all()[fav] as Dictionary
		_fav_label.text = "%s  ·  %d kills" % [String(spec["name"]), GameManager.weapon_kills(fav)]
	_skins_label.text = "%d of %d" % [GameManager.owned_skins.size(), SniperSkinCatalog.SKINS.size()]
	_fx_label.text = "%d of %d" % [GameManager.owned_fx.size(), KillFxCatalog.EFFECTS.size()]


func _refresh_picture() -> void:
	if not is_instance_valid(_avatar):
		return
	_avatar.set_picture(GameManager.avatar_texture())
	_avatar.set_initials(GameManager.profile_name)


func _on_avatar_tapped() -> void:
	AudioManager.play_sfx("ui_tap")
	if picture_picker.is_valid():
		picture_picker.call()


## Fills the grid with one tab's cards and marks that tab as chosen.
func _show_tab(tab: String) -> void:
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	_previews.clear()
	if tab == "skins":
		_grid.add_child(_skin_card(""))
		for s in SniperSkinCatalog.SKINS:
			_grid.add_child(_skin_card(String((s as Dictionary)["id"])))
		for s in ShotgunSkinCatalog.SKINS:
			_grid.add_child(_shotgun_skin_card(String((s as Dictionary)["id"])))
	elif tab == "fx":
		for e in KillFxCatalog.EFFECTS:
			_grid.add_child(_fx_card(String((e as Dictionary)["id"])))
	else:
		for wid in WeaponData.ORDER:
			_grid.add_child(_weapon_card(String(wid)))
	for key in _tab_buttons:
		UIKit.choice(_tab_buttons[key] as Button, String(key) == tab)
	# Cards must not block a drag, or the list cannot be scrolled by touch.
	UIKit.let_drags_scroll(_grid)


## A weapon card: its name, fire mode and magazine, its kill count, and badges for favorite and carried.
func _weapon_card(id: String) -> Control:
	var spec: Dictionary = WeaponData.get_all()[id] as Dictionary
	var is_fav: bool = id == GameManager.favorite_weapon()
	var card := UIKit.card(14)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	card.add_child(v)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	v.add_child(top)
	var name_lbl := UIKit.label(String(spec["name"]), 21, UIKit.TEXT)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name_lbl)
	if is_fav:
		top.add_child(_badge("FAVORITE", UIKit.ACCENT, UIKit.INK))
	if GameManager.loadout.has(id):
		top.add_child(_badge("CARRIED", UIKit.SURFACE_HI, UIKit.TEXT))

	var mag: int = int(spec["mag_size"])
	var line: String = String(spec["fire_mode"]) if mag <= 0 else "%s  ·  %d RD MAG" % [String(spec["fire_mode"]), mag]
	v.add_child(UIKit.label(line, 14, UIKit.TEXT_DIM))
	v.add_child(UIKit.divider())
	v.add_child(UIKit.label("%d kills" % GameManager.weapon_kills(id), 20, UIKit.ACCENT_HI if is_fav else UIKit.TEXT))
	return card


## A sniper skin card: a colour swatch of the rifle, then its name and state. "" is the standard M24.
func _skin_card(id: String) -> Control:
	var is_none: bool = id == ""
	var spec: Dictionary = {} if is_none else SniperSkinCatalog.find(id)
	var body_col: Color = Color("2a2f36") if is_none else Color(String(spec["body"]))
	var glow_col: Color = UIKit.TEXT_DIM if is_none else Color(String(spec["glow"]))
	var name_text: String = "Standard M24" if is_none else String(spec["name"])
	var price: int = 0 if is_none else int(spec["price"])
	var card := UIKit.card(14)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	card.add_child(v)
	var owned: bool = GameManager.skin_owned(id)
	v.add_child(_swatch(body_col, glow_col, owned))
	v.add_child(_status_row(name_text, owned, GameManager.equipped_skin == id, price))
	return card


## A shotgun skin card: a colour swatch of the skin, then its name and state.
func _shotgun_skin_card(id: String) -> Control:
	var spec: Dictionary = ShotgunSkinCatalog.find(id)
	var body_col: Color = Color(String(spec["body"]))
	var glow_col: Color = Color(String(spec["glow"]))
	var price: int = int(spec["price"])
	var card := UIKit.card(14)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	card.add_child(v)
	var owned: bool = GameManager.shotgun_skin_owned(id)
	v.add_child(_swatch(body_col, glow_col, owned))
	v.add_child(_status_row(String(spec["name"]), owned, GameManager.equipped_shotgun_skin == id, price))
	return card


## A colour swatch: the body colour, with the glow colour as a strip beside it. Locked items are dimmed.
func _swatch(body_col: Color, glow_col: Color, owned: bool) -> Control:
	var well := PanelContainer.new()
	well.mouse_filter = Control.MOUSE_FILTER_PASS
	well.custom_minimum_size = Vector2(0.0, SWATCH_H)
	well.add_theme_stylebox_override("panel", UIKit.box(Color(0.02, 0.025, 0.03), 12, Color(glow_col.r, glow_col.g, glow_col.b, 0.35), 1, 0))
	well.modulate = Color(1.0, 1.0, 1.0, 1.0) if owned else Color(1.0, 1.0, 1.0, 0.55)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	well.add_child(h)
	var body := ColorRect.new()
	body.color = body_col
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(body)
	var glow := ColorRect.new()
	glow.color = glow_col
	glow.custom_minimum_size = Vector2(14.0, 0.0)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(glow)
	return well


## A kill effect card: its strip looping as an animation, then its name and state.
func _fx_card(id: String) -> Control:
	var e: Dictionary = KillFxCatalog.find(id)
	var accent: Color = KillFxCatalog.color_of(id)
	var owned: bool = GameManager.fx_owned(id)
	var card := UIKit.card(14)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	card.add_child(v)

	var well := PanelContainer.new()
	well.mouse_filter = Control.MOUSE_FILTER_PASS
	well.clip_contents = true
	well.custom_minimum_size = Vector2(0.0, PREVIEW_H)
	well.add_theme_stylebox_override("panel", UIKit.box(Color(0.02, 0.025, 0.03), 12, Color(accent.r, accent.g, accent.b, 0.35), 1, 0))
	well.modulate = Color(1.0, 1.0, 1.0, 1.0) if owned else Color(1.0, 1.0, 1.0, 0.55)
	v.add_child(well)
	var pv := TextureRect.new()
	pv.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pv.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frames: Array[AtlasTexture] = KillFxCatalog.frames(id)
	if not frames.is_empty():
		pv.texture = frames[0]
	well.add_child(pv)
	_previews.append({"node": pv, "frames": frames})

	v.add_child(_status_row(String(e["name"]), owned, GameManager.equipped_fx == id, int(e["price"])))
	return card


## The name, then the state: EQUIPPED, OWNED, or LOCKED with its price.
func _status_row(name_text: String, owned: bool, equipped: bool, price: int) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var name_lbl := UIKit.label(name_text, 21, UIKit.TEXT)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_lbl)
	if equipped:
		row.add_child(_badge("EQUIPPED", UIKit.ACCENT, UIKit.INK))
	elif owned:
		row.add_child(_badge("OWNED", UIKit.SURFACE_HI, UIKit.TEXT))
	else:
		row.add_child(UIKit.label("LOCKED  ·  %d" % price, 14, UIKit.TEXT_DIM))
	return row


## A small pill label, such as FAVORITE or EQUIPPED.
func _badge(text: String, fill: Color, ink: Color) -> Control:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.add_theme_stylebox_override("panel", UIKit.box(fill, 8, Color(0.0, 0.0, 0.0, 0.0), 1, 6))
	p.add_child(UIKit.label(text, 12, ink))
	return p
