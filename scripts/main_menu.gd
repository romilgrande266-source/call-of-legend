extends Control
## Main menu: pick a map and your gun, then play.
## Practice, LAN multiplayer, settings, the layout editor and the loadout picker open from here.

var MAP_PATHS: Array[String] = ["res://scenes/sector_09.tscn", "res://scenes/killhouse.tscn", "res://scenes/shipment_mobile.tscn"]
var MAP_NAMES: Array[String] = ["SECTOR 09", "KILLHOUSE", "SHIPMENT"]
var MAP_BLURBS: Array[String] = ["The default street map. Open ground and cover.", "Close quarters inside a building.", "A container yard with tight lanes."]

const TRAINING_MAP: String = "res://scenes/training_range.tscn"
var MAP_TAGS: Array[String] = ["STREETS & OPEN COVER", "CLOSE QUARTERS", "CONTAINER YARD"]
var MAP_TINTS: Array[Color] = [Color(0.20, 0.19, 0.17), Color(0.23, 0.17, 0.11), Color(0.13, 0.19, 0.25)]
var _big_map_host: VBoxContainer = null
var _small_map_row: HBoxContainer = null
var _coins_label: Label = null
var _map_blurb: Label
var _next_label: Label
var _gun_name: Label
var _gun_stats: Label
var _settings_overlay: Control = null
var _practice_overlay: Control = null
var _practice_bots_value: Label = null
var _button_editor: Control = null
var _loadout_overlay: Control = null
var _shop_overlay: Control = null
var _redeem_overlay: Control = null
var _shop_button: Button = null
var _training_button: Button = null
var _avatar: ProfileAvatar = null
var _avatar_remove: Button = null
var _profile_overlay: Control = null
var _play_overlay: Control = null
var _matchmaking: MatchmakingScreen = null
var _updater: UpdateChecker = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Ask for photo access once the menu is on screen, so the profile picture can use the phone's photos.
	call_deferred("_ask_photo_permission")
	var backdrop := Control.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.draw.connect(_draw_menu_backdrop.bind(backdrop))
	backdrop.resized.connect(backdrop.queue_redraw)
	add_child(backdrop)

	var pad: Vector4 = UIKit.safe_padding()
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", int(pad.x) + 22)
	margin.add_theme_constant_override("margin_top", int(pad.y) + 14)
	margin.add_theme_constant_override("margin_right", int(pad.z) + 22)
	margin.add_theme_constant_override("margin_bottom", int(pad.w) + 14)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 14)
	margin.add_child(root)
	root.add_child(_build_top_bar())
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 26)
	root.add_child(body)
	body.add_child(_build_brand_column())
	body.add_child(_build_mission_card())
	_refresh()
	# Look for a newer APK once the menu is on screen. Android only; see UpdateChecker.
	call_deferred("_start_update_check")


func _start_update_check() -> void:
	_updater = UpdateChecker.new()
	add_child(_updater)
	_updater.update_available.connect(_on_update_available)
	_updater.check()


func _on_update_available(version: String, url: String) -> void:
	var dlg := AcceptDialog.new()
	dlg.title = "Update available"
	dlg.dialog_text = "Version %s is out. Download it now? Android will ask you to confirm the install." % version
	dlg.ok_button_text = "Download"
	dlg.add_cancel_button("Later")
	dlg.confirmed.connect(OS.shell_open.bind(url))
	dlg.confirmed.connect(dlg.queue_free)
	dlg.canceled.connect(_updater.dismiss.bind(version))
	dlg.canceled.connect(dlg.queue_free)
	add_child(dlg)
	dlg.popup_centered()


## Background: a dark slate gradient with a warm glow, in place of the old diagonal grid.
func _draw_menu_backdrop(c: Control) -> void:
	var sz: Vector2 = c.size
	var steps: int = 40
	for i in range(steps):
		var t: float = float(i) / float(steps)
		c.draw_rect(Rect2(0.0, sz.y * t, sz.x, sz.y / float(steps) + 1.0), Color("1b232c").lerp(Color("070a0d"), t), true)
	for k in range(12):
		var r: float = lerpf(sz.x * 0.40, sz.x * 0.06, float(k) / 12.0)
		c.draw_circle(Vector2(sz.x * 0.36, sz.y * 0.30), r, Color(0.89, 0.63, 0.23, 0.02))


## Top bar: game chip on the left; profile picture, name, and coins on the right.
func _build_top_bar() -> Control:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 14)
	var chip := UIKit.pill(12)
	chip.add_child(UIKit.eyebrow("Tactical FPS  ·  Android & iOS"))
	bar.add_child(chip)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	bar.add_child(_build_profile_block())
	var coins := UIKit.pill(12)
	_coins_label = UIKit.label("", 17, UIKit.ACCENT_HI)
	coins.add_child(_coins_label)
	bar.add_child(coins)
	return bar


## Profile picture and operator name: a round picture, the name field, and change and remove buttons.
func _build_profile_block() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_avatar = ProfileAvatar.new()
	_avatar.custom_minimum_size = Vector2(52.0, 52.0)
	_avatar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# A tap on the picture opens the picture chooser straight away.
	_avatar.set_tappable(true)
	_avatar.tapped.connect(_pick_avatar)
	row.add_child(_avatar)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 4)
	row.add_child(v)
	v.add_child(_build_name_field())
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 6)
	v.add_child(btns)
	var change := UIKit.button("CHANGE PIC", "secondary", 40.0, false)
	change.pressed.connect(_pick_avatar)
	btns.add_child(change)
	_avatar_remove = UIKit.button("REMOVE", "secondary", 40.0, false)
	_avatar_remove.pressed.connect(GameManager.clear_avatar)
	btns.add_child(_avatar_remove)
	var profile_btn := UIKit.button("PROFILE", "secondary", 40.0, false)
	profile_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap")
		_open_profile()
	)
	btns.add_child(profile_btn)
	GameManager.avatar_changed.connect(_refresh_avatar)
	GameManager.profile_name_changed.connect(_refresh_avatar)
	_refresh_avatar()
	return row


func _refresh_avatar() -> void:
	var tex: Texture2D = GameManager.avatar_texture()
	_avatar.set_picture(tex)
	_avatar.set_initials(GameManager.profile_name)
	_avatar_remove.visible = tex != null


## The profile: picture, favorite weapon, and the collection of weapons, sniper skins and kill effects.
func _open_profile() -> void:
	_close_profile()
	var panel = load("res://scripts/profile_panel.gd").new()
	panel.picture_picker = _pick_avatar
	panel.closed.connect(_close_profile)
	_profile_overlay = panel
	add_child(panel)


func _close_profile() -> void:
	if is_instance_valid(_profile_overlay):
		_profile_overlay.queue_free()
	_profile_overlay = null


## The live online leaderboard from the VPS server.
var _leaderboard_overlay: Control = null


func _open_leaderboard() -> void:
	_close_leaderboard()
	var panel = load("res://scripts/leaderboard_panel.gd").new()
	panel.closed.connect(_close_leaderboard)
	_leaderboard_overlay = panel
	add_child(panel)


func _close_leaderboard() -> void:
	if is_instance_valid(_leaderboard_overlay):
		_leaderboard_overlay.queue_free()
	_leaderboard_overlay = null


## The operator's name, typed under the picture. It is saved when Enter is pressed or the field loses focus.
func _build_name_field() -> LineEdit:
	var edit := LineEdit.new()
	edit.placeholder_text = "Operator name"
	edit.text = GameManager.profile_name
	edit.max_length = GameManager.PROFILE_NAME_MAX
	edit.custom_minimum_size = Vector2(220.0, 38.0)
	edit.add_theme_font_size_override("font_size", 17)
	edit.add_theme_color_override("font_color", UIKit.TEXT)
	edit.add_theme_color_override("font_placeholder_color", UIKit.TEXT_DIM)
	edit.add_theme_stylebox_override("normal", UIKit.box(UIKit.SURFACE_HI, 10, UIKit.EDGE, 1, 10))
	edit.add_theme_stylebox_override("focus", UIKit.box(UIKit.SURFACE_HI, 10, UIKit.ACCENT, 1, 10))
	edit.text_submitted.connect(func(_t: String) -> void: _commit_name(edit))
	edit.focus_exited.connect(_commit_name.bind(edit))
	return edit


func _commit_name(edit: LineEdit) -> void:
	GameManager.set_profile_name(edit.text)
	edit.text = GameManager.profile_name
	edit.release_focus()


## Result of the Android photo picker plugin: the picked picture is copied to the app folder, then saved as the avatar.
func _on_native_avatar(path: String) -> void:
	# On success avatar_changed refreshes this picture and the profile's at once.
	if not GameManager.set_avatar_from_file(path):
		_on_native_avatar_failed("the file could not be read")


## The photo picker could not give back a usable picture: say so, so the tap does not look ignored.
func _on_native_avatar_failed(reason: String) -> void:
	var note := AcceptDialog.new()
	note.title = "Profile picture"
	note.dialog_text = "That picture could not be used (%s). Try another one." % reason
	note.confirmed.connect(note.queue_free)
	note.canceled.connect(note.queue_free)
	add_child(note)
	note.popup_centered()


## Android shows its own Photos permission prompt. The native picker opens without it, but the permission lets the
## game list the phone's photos (and it appears under the app's permissions, as on other apps).
func _ask_photo_permission() -> void:
	if not OS.has_feature("android"):
		return
	if "android.permission.READ_MEDIA_IMAGES" in OS.get_granted_permissions():
		return
	OS.request_permissions()


## The folder the picker opens in on Android: the camera photos, else Pictures. Empty on other platforms.
func _pictures_dir() -> String:
	if not OS.has_feature("android"):
		return ""
	for d in ["/storage/emulated/0/DCIM/Camera", "/storage/emulated/0/Pictures", "/storage/emulated/0/DCIM"]:
		if DirAccess.dir_exists_absolute(d):
			return d
	return "/storage/emulated/0"


## Opens a picker for a picture on this device. The chosen picture is cropped to a square and copied into the
## game's own folder, so the original file is not needed afterwards.
func _pick_avatar() -> void:
	if Engine.has_singleton("CallOfLegendsPhotoPicker"):
		var picker: Object = Engine.get_singleton("CallOfLegendsPhotoPicker")
		if not picker.is_connected("avatar_picked", _on_native_avatar):
			picker.connect("avatar_picked", _on_native_avatar)
		if not picker.is_connected("avatar_failed", _on_native_avatar_failed):
			picker.connect("avatar_failed", _on_native_avatar_failed)
		picker.pickImage()
		return
	# A phone without the native photo picker (the Android plugin is not in this build) cannot browse its photos
	# with the file dialog, so say so instead of opening an empty dialog.
	if OS.has_feature("android"):
		var note := AcceptDialog.new()
		note.title = "Profile picture"
		note.dialog_text = "Choosing a picture is not available in this build yet."
		note.confirmed.connect(note.queue_free)
		note.canceled.connect(note.queue_free)
		add_child(note)
		note.popup_centered()
		return
	var dlg := FileDialog.new()
	dlg.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dlg.access = FileDialog.ACCESS_FILESYSTEM
	var start_dir: String = _pictures_dir()
	if start_dir != "":
		dlg.current_dir = start_dir
	dlg.filters = PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp ; Pictures"])
	dlg.title = "Choose a profile picture"
	var on_pick := func(path: String) -> void:
		GameManager.set_avatar_from_file(path)
		dlg.queue_free()
	dlg.file_selected.connect(on_pick)
	dlg.canceled.connect(dlg.queue_free)
	add_child(dlg)
	dlg.popup_centered_ratio(0.8)


func _build_brand_column() -> Control:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.size_flags_stretch_ratio = 1.35
	col.add_theme_constant_override("separation", 12)

	col.add_child(UIKit.label("CALL OF", 50, UIKit.TEXT))
	var legends := HBoxContainer.new()
	legends.add_theme_constant_override("separation", 14)
	col.add_child(legends)
	legends.add_child(UIKit.label("LEGENDS", 62, UIKit.TEXT))
	var badge := UIKit.pill(4)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.add_theme_stylebox_override("panel", UIKit.box(UIKit.ACCENT, 10, Color(0.0, 0.0, 0.0, 0.0), 1, 12))
	badge.add_child(UIKit.label("V2", 26, UIKit.INK))
	legends.add_child(badge)
	col.add_child(UIKit.label("Pick a map and your gun, then play.", 17, UIKit.TEXT_DIM))

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(spacer)

	var next_pill := UIKit.pill(10)
	next_pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_next_label = UIKit.label("", 14, UIKit.TEXT_DIM)
	next_pill.add_child(_next_label)
	col.add_child(next_pill)

	var play := UIKit.button("PLAY", "primary", 84.0, false)
	play.custom_minimum_size = Vector2(420.0, 84.0)
	play.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap")
		_open_play_modes()
	)
	col.add_child(play)

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 12)
	col.add_child(row1)
	_shop_button = UIKit.button("", "secondary", 56.0)
	_shop_button.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap")
		_open_shop()
	)
	row1.add_child(_shop_button)
	var redeem := UIKit.button("REDEEM CODE", "secondary", 56.0)
	redeem.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap")
		_open_redeem()
	)
	row1.add_child(redeem)
	_training_button = UIKit.button("TRAINING MODE", "secondary", 56.0)
	_training_button.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap")
		GameManager.begin_match(TRAINING_MAP, true, 0, -1.0, false, true)
	)
	row1.add_child(_training_button)

	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 12)
	col.add_child(row2)
	row2.add_child(_menu_tile("PRACTICE", _open_practice))
	row2.add_child(_menu_tile("LAN MULTIPLAYER", _open_lan))
	row2.add_child(_menu_tile("LEADERBOARD", _open_leaderboard))
	row2.add_child(_menu_tile("LOADOUT", _open_loadout))
	row2.add_child(_menu_tile("SETTINGS", _open_settings))
	return col


func _menu_tile(text: String, cb: Callable) -> Button:
	var b := UIKit.button(text, "secondary", 56.0)
	b.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap")
		cb.call()
	)
	return b


func _build_mission_card() -> Control:
	var card := UIKit.card(20)
	card.custom_minimum_size = Vector2(440.0, 0.0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	card.add_child(v)

	v.add_child(UIKit.label("TACTICAL DEPLOYMENT", 20, UIKit.TEXT))
	v.add_child(UIKit.divider())
	v.add_child(UIKit.eyebrow("Map selection"))
	_big_map_host = VBoxContainer.new()
	v.add_child(_big_map_host)
	_small_map_row = HBoxContainer.new()
	_small_map_row.add_theme_constant_override("separation", 10)
	v.add_child(_small_map_row)
	_map_blurb = UIKit.label("", 15, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT, true)
	v.add_child(_map_blurb)

	v.add_child(UIKit.divider())
	v.add_child(UIKit.eyebrow("Current weapon"))
	var gun := PanelContainer.new()
	gun.add_theme_stylebox_override("panel", UIKit.box(UIKit.SURFACE_HI, 14, UIKit.EDGE, 1, 14))
	v.add_child(gun)
	var gh := HBoxContainer.new()
	gh.add_theme_constant_override("separation", 12)
	gun.add_child(gh)
	var gv := VBoxContainer.new()
	gv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gv.add_theme_constant_override("separation", 2)
	gh.add_child(gv)
	_gun_name = UIKit.label("", 24, UIKit.TEXT)
	gv.add_child(_gun_name)
	_gun_stats = UIKit.label("", 13, UIKit.TEXT_DIM)
	gv.add_child(_gun_stats)
	var edit := UIKit.button("EDIT LOADOUT", "ghost", 44.0, false)
	edit.custom_minimum_size = Vector2(150.0, 44.0)
	edit.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap")
		_open_loadout()
	)
	gh.add_child(edit)
	return card


func _refresh() -> void:
	MatchLoader.preload_map(GameManager.selected_map)
	_next_label.text = "NEXT MATCH  ·  %s  ·  %d BOTS  ·  FIRST TO %d" % [_map_title(GameManager.selected_map), GameManager.NORMAL_BOT_COUNT, GameManager.DEFAULT_KILL_TARGET]
	_coins_label.text = "%s COINS" % _commas(GameManager.coins)
	if is_instance_valid(_shop_button):
		_shop_button.text = "SHOP  ·  %s COINS" % _commas(GameManager.coins)
	_rebuild_map_tiles()
	_map_blurb.text = MAP_BLURBS[maxi(MAP_PATHS.find(GameManager.selected_map), 0)]
	var spec: Dictionary = WeaponData.get_all()[GameManager.loadout[0]] as Dictionary
	_gun_name.text = String(spec["name"])
	_gun_stats.text = "%s  ·  %d RD MAG  ·  + COMBAT KNIFE" % [String(spec["fire_mode"]), int(spec["mag_size"])]


## The selected map gets the big tile; the other maps sit in the row below it.
func _rebuild_map_tiles() -> void:
	_clear_children(_big_map_host)
	_clear_children(_small_map_row)
	var sel: int = maxi(MAP_PATHS.find(GameManager.selected_map), 0)
	_big_map_host.add_child(_map_tile(sel, true))
	for i in range(MAP_PATHS.size()):
		if i != sel:
			_small_map_row.add_child(_map_tile(i, false))


func _clear_children(host: Node) -> void:
	for c in host.get_children():
		host.remove_child(c)
		c.queue_free()


## One map tile. The big tile is the selected map; a small tile picks that map when tapped.
func _map_tile(idx: int, big: bool) -> PanelContainer:
	var tile := PanelContainer.new()
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.custom_minimum_size = Vector2(0.0, 140.0 if big else 92.0)
	tile.add_theme_stylebox_override("panel", UIKit.box(MAP_TINTS[idx], 14, UIKit.ACCENT if big else UIKit.EDGE, 2 if big else 1, 14))
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_END
	v.add_theme_constant_override("separation", 2)
	tile.add_child(v)
	v.add_child(UIKit.label(MAP_NAMES[idx], 26 if big else 17, UIKit.TEXT))
	if big:
		v.add_child(UIKit.label("SELECTED  ·  %s" % MAP_TAGS[idx], 13, UIKit.ACCENT))
	else:
		v.add_child(UIKit.label("%d BOTS" % GameManager.NORMAL_BOT_COUNT, 13, UIKit.TEXT_DIM))
		var pick := Button.new()
		pick.flat = true
		pick.focus_mode = Control.FOCUS_NONE
		pick.pressed.connect(func() -> void:
			AudioManager.play_sfx("ui_tap")
			GameManager.selected_map = MAP_PATHS[idx]
			_refresh()
		)
		tile.add_child(pick)
	return tile


func _map_title(path: String) -> String:
	return MAP_NAMES[maxi(MAP_PATHS.find(path), 0)]


## Groups digits in threes: 84200 becomes 84,200.
func _commas(n: int) -> String:
	var s: String = str(absi(n))
	var out: String = ""
	var count: int = 0
	for i in range(s.length() - 1, -1, -1):
		out = s.substr(i, 1) + out
		count += 1
		if count % 3 == 0 and i > 0:
			out = "," + out
	return ("-" if n < 0 else "") + out


# ---------------------------------------------------------------- practice

func _open_practice() -> void:
	_close_practice()
	_practice_overlay = UIKit.overlay(self, Color(0.0, 0.0, 0.0, 0.72))
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_practice_overlay.add_child(center)

	var card := UIKit.card(22)
	card.custom_minimum_size = Vector2(520, 0)
	center.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	card.add_child(v)

	v.add_child(UIKit.eyebrow("Practice"))
	v.add_child(UIKit.label("Training ground", 32, UIKit.TEXT))
	v.add_child(UIKit.label("No timer and no kill target. You and the bots respawn, so you can keep training.", 15, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT, true))
	v.add_child(UIKit.label("MAP  ·  " + _map_title(GameManager.selected_map), 16, UIKit.ACCENT))
	v.add_child(UIKit.divider())

	var bots := HBoxContainer.new()
	bots.add_theme_constant_override("separation", 12)
	v.add_child(bots)
	var bots_name := UIKit.label("Bots", 18, UIKit.TEXT)
	bots_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bots.add_child(bots_name)
	var minus := UIKit.button("-", "secondary", 56.0, false)
	minus.custom_minimum_size = Vector2(64, 56)
	minus.pressed.connect(_change_practice_bots.bind(-1))
	bots.add_child(minus)
	_practice_bots_value = UIKit.label("", 24, UIKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	_practice_bots_value.custom_minimum_size = Vector2(56, 0)
	bots.add_child(_practice_bots_value)
	var plus := UIKit.button("+", "secondary", 56.0, false)
	plus.custom_minimum_size = Vector2(64, 56)
	plus.pressed.connect(_change_practice_bots.bind(1))
	bots.add_child(plus)
	_refresh_bots_value()

	v.add_child(_toggle_row("Unlimited ammo", "practice_unlimited_ammo"))

	var start := UIKit.button("START PRACTICE", "primary", 72.0)
	start.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap")
		GameManager.begin_match(GameManager.selected_map, true)
	)
	v.add_child(start)
	var back := UIKit.button("BACK", "ghost", 52.0)
	back.pressed.connect(_close_practice)
	v.add_child(back)


func _change_practice_bots(delta: int) -> void:
	AudioManager.play_sfx("ui_tap")
	GameManager.practice_bots = clampi(GameManager.practice_bots + delta, 0, GameManager.NORMAL_BOT_COUNT)
	GameManager.save_settings()
	_refresh_bots_value()


func _refresh_bots_value() -> void:
	if is_instance_valid(_practice_bots_value):
		_practice_bots_value.text = str(GameManager.practice_bots)


func _close_practice() -> void:
	if is_instance_valid(_practice_overlay):
		_practice_overlay.queue_free()
	_practice_overlay = null
	_practice_bots_value = null


# ---------------------------------------------------------------- play modes

## PLAY opens the mode choice: a classic match against bots, or a 1v1 box fight against a smart AI.
func _open_play_modes() -> void:
	_close_play_modes()
	_play_overlay = UIKit.overlay(self, Color(0.0, 0.0, 0.0, 0.72))
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_play_overlay.add_child(center)

	var card := UIKit.card(22)
	card.custom_minimum_size = Vector2(560, 0)
	center.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	card.add_child(v)

	v.add_child(UIKit.eyebrow("Play"))
	v.add_child(UIKit.label("Choose a mode", 32, UIKit.TEXT))
	v.add_child(UIKit.label("MAP  ·  " + _map_title(GameManager.selected_map), 16, UIKit.ACCENT))
	v.add_child(UIKit.divider())

	var classic := UIKit.button("CLASSIC  ·  %d BOTS" % GameManager.NORMAL_BOT_COUNT, "primary", 64.0)
	classic.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap")
		_close_play_modes()
		GameManager.begin_match(GameManager.selected_map, false)
	)
	v.add_child(classic)
	v.add_child(UIKit.label("Your map with six bots. First to %d kills." % GameManager.DEFAULT_KILL_TARGET, 14, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT, true))

	var duel := UIKit.button("1V1 BOX FIGHT  ·  SMART AI", "secondary", 64.0)
	duel.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap")
		_open_matchmaking()
	)
	v.add_child(duel)
	v.add_child(UIKit.label("Killhouse, first to %d. One opponent who reads the room, takes cover and hunts you down." % GameManager.DUEL_KILL_TARGET, 14, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT, true))

	var online := UIKit.button("ONLINE  ·  1V1 & FREE FOR ALL", "secondary", 64.0)
	online.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap")
		_close_play_modes()
		get_tree().change_scene_to_file("res://scenes/online_lobby.tscn")
	)
	v.add_child(online)
	v.add_child(UIKit.label("Real players over the internet, on your own server. Queue for a 1v1 or a free for all match.", 14, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT, true))

	var back := UIKit.button("BACK", "ghost", 52.0)
	back.pressed.connect(_close_play_modes)
	v.add_child(back)


func _close_play_modes() -> void:
	if is_instance_valid(_play_overlay):
		_play_overlay.queue_free()
	_play_overlay = null


## The 1v1 search screen. Cancelling goes back to the mode choice; a found opponent starts the duel.
func _open_matchmaking() -> void:
	_close_play_modes()
	_close_matchmaking()
	_matchmaking = MatchmakingScreen.new()
	add_child(_matchmaking)
	_matchmaking.opponent_found.connect(_on_duel_found)
	_matchmaking.cancelled.connect(_open_play_modes)


func _close_matchmaking() -> void:
	if is_instance_valid(_matchmaking):
		_matchmaking.queue_free()
	_matchmaking = null


func _on_duel_found(_callsign: String) -> void:
	_close_matchmaking()
	GameManager.begin_duel()


# ---------------------------------------------------------------- settings

func _open_settings() -> void:
	_close_settings()
	_settings_overlay = UIKit.overlay(self, UIKit.BG)
	var pad: Vector4 = UIKit.safe_padding()
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", int(pad.x))
	margin.add_theme_constant_override("margin_top", int(pad.y))
	margin.add_theme_constant_override("margin_right", int(pad.z))
	margin.add_theme_constant_override("margin_bottom", int(pad.w))
	_settings_overlay.add_child(margin)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	margin.add_child(v)

	var header := HBoxContainer.new()
	var head_text := VBoxContainer.new()
	head_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_text.add_child(UIKit.eyebrow("Options"))
	head_text.add_child(UIKit.label("Settings", 34, UIKit.TEXT))
	header.add_child(head_text)
	var back := UIKit.button("BACK", "ghost", 52.0, false)
	back.custom_minimum_size = Vector2(150, 52)
	back.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap")
		_close_settings()
	)
	header.add_child(back)
	v.add_child(header)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 14)
	scroll.add_child(list)

	var controls := UIKit.section(list, "Controls")
	controls.add_child(_slider_row("Touch sensitivity", 0.4, 2.4, 0.05, "touch_sensitivity", "%.2f"))
	controls.add_child(_slider_row("Aim-down-sights sensitivity", 0.2, 1.0, 0.02, "ads_sensitivity_mult", "%.2f"))
	controls.add_child(_slider_row("Gyro sensitivity", 0.3, 2.0, 0.05, "gyro_sensitivity", "%.2f"))
	controls.add_child(_toggle_row("Auto-fire", "auto_fire"))
	controls.add_child(_toggle_row("Gyro aim", "gyro_enabled"))
	controls.add_child(_aim_mode_row())
	var customize := UIKit.button("CUSTOMIZE BUTTONS", "secondary", 52.0)
	customize.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap")
		_open_button_editor()
	)
	controls.add_child(customize)

	var camera := UIKit.section(list, "Camera")
	camera.add_child(_slider_row("Field of view", 60.0, 90.0, 1.0, "base_fov", "%.0f"))

	var graphics := UIKit.section(list, "Audio & graphics")
	graphics.add_child(_toggle_row("Sound effects", "audio_enabled"))
	graphics.add_child(_fps_row())
	graphics.add_child(_preset_row())
	graphics.add_child(_toggle_row("Glow effects (HIGH preset only, applies next match)", "enable_glow"))
	if GameManager.shadows_allowed():
		graphics.add_child(_toggle_row("Shadows (applies next match)", "enable_shadows"))
	graphics.add_child(_toggle_row("Show FPS counter (in match)", "show_fps"))
	graphics.add_child(_toggle_row("Keep the frame rate (lower resolution on weak phones)", "keep_60fps"))

	var reset := UIKit.button("RESET TO DEFAULTS", "danger", 52.0)
	reset.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap")
		GameManager.reset_settings()
		_open_settings()
	)
	list.add_child(reset)
	UIKit.let_drags_scroll(list)


func _close_settings() -> void:
	if is_instance_valid(_settings_overlay):
		_settings_overlay.queue_free()
	_settings_overlay = null


# ---------------------------------------------------------------- loadout and editor

func _open_shop() -> void:
	_close_shop()
	var panel = load("res://scripts/shop_panel.gd").new()
	panel.closed.connect(_close_shop)
	_shop_overlay = panel
	add_child(panel)


func _close_shop() -> void:
	if is_instance_valid(_shop_overlay):
		_shop_overlay.queue_free()
	_shop_overlay = null
	_refresh()


func _open_redeem() -> void:
	_close_redeem()
	var panel = load("res://scripts/redeem_panel.gd").new()
	panel.closed.connect(_close_redeem)
	_redeem_overlay = panel
	add_child(panel)


func _close_redeem() -> void:
	if is_instance_valid(_redeem_overlay):
		_redeem_overlay.queue_free()
	_redeem_overlay = null
	_refresh()


func _open_loadout() -> void:
	_close_loadout()
	var panel = load("res://scripts/loadout_panel.gd").new()
	panel.closed.connect(_close_loadout)
	_loadout_overlay = panel
	add_child(panel)


func _close_loadout() -> void:
	if is_instance_valid(_loadout_overlay):
		_loadout_overlay.queue_free()
	_loadout_overlay = null
	if is_instance_valid(_gun_name):
		_refresh()


func _open_button_editor() -> void:
	if is_instance_valid(_button_editor):
		_button_editor.queue_free()
	_button_editor = load("res://scripts/button_editor.gd").new()
	add_child(_button_editor)


func _aim_mode_row() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.add_child(UIKit.label("Aim mode", 18, UIKit.TEXT))
	box.add_child(UIKit.label("TAP: tap once to aim, tap again to stop.  HOLD: aim only while your finger is on ADS.", 14, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT, true))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	var tap_btn := UIKit.button("TAP TO AIM", "secondary", 50.0)
	var hold_btn := UIKit.button("HOLD TO AIM", "secondary", 50.0)
	row.add_child(tap_btn)
	row.add_child(hold_btn)
	var refresh := func() -> void:
		UIKit.choice(tap_btn, not GameManager.ads_hold)
		UIKit.choice(hold_btn, GameManager.ads_hold)
	tap_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap")
		GameManager.ads_hold = false
		GameManager.save_settings()
		refresh.call()
	)
	hold_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap")
		GameManager.ads_hold = true
		GameManager.save_settings()
		refresh.call()
	)
	refresh.call()
	return box


## Saves one GameManager property every time the player changes it.
func _bind_setting(prop: String) -> Callable:
	return func(value: Variant) -> void:
		GameManager.set(prop, value)
		GameManager.save_settings()


func _slider_row(title: String, lo: float, hi: float, step: float, prop: String, fmt: String) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	var head := HBoxContainer.new()
	var name_lbl := UIKit.label(title, 17, UIKit.TEXT)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name_lbl)
	var val_lbl := UIKit.label(fmt % float(GameManager.get(prop)), 17, UIKit.ACCENT, HORIZONTAL_ALIGNMENT_RIGHT)
	head.add_child(val_lbl)
	box.add_child(head)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = float(GameManager.get(prop))
	s.custom_minimum_size = Vector2(0, 36)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var save_it := _bind_setting(prop)
	s.value_changed.connect(func(v: float) -> void:
		val_lbl.text = fmt % v
		save_it.call(v)
	)
	box.add_child(s)
	return box


## The frame rate: AUTO (the preset's default), or a fixed 30, 60, 120 or 144. A rate you pick is kept.
## The note says what is in effect and why it may be lower.
func _fps_row() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.add_child(UIKit.label("Frame rate", 18, UIKit.TEXT))
	var hz: int = GameManager.screen_hz()
	var screen_text: String = "Screen: %d Hz." % hz if hz > 0 else "Screen rate not reported (60 assumed for the resolution)."
	box.add_child(UIKit.label(screen_text + "  Higher rates use more battery and heat the phone. A phone that cannot keep up steps the rate down by itself.", 14, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT, true))
	var note_lbl: Label = UIKit.label("", 14, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT, true)
	box.add_child(note_lbl)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	var buttons: Dictionary = {}
	for value in GameManager.FPS_CHOICES:
		var text: String = "AUTO" if value == GameManager.FPS_AUTO else str(value)
		var btn: Button = UIKit.button(text, "secondary", 50.0)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(btn)
		buttons[value] = btn
	var refresh := func() -> void:
		for value in buttons:
			UIKit.choice(buttons[value], GameManager.fps_pick == value)
		var cap: int = GameManager.fps_cap()
		var why: String = ""
		if GameManager.fps_pick == GameManager.FPS_AUTO:
			why = "  ·  AUTO for the %s preset" % DeviceProfile.tier_name(GameManager.active_tier)
		if GameManager.fps_ceiling > 0 and cap == GameManager.fps_ceiling:
			why = "  ·  lowered: the phone ran hot"
		elif hz > 0 and cap == hz and hz < GameManager.resolved_pick():
			why = "  ·  the screen shows %d Hz" % hz
		note_lbl.text = "Now: %d FPS%s" % [cap, why]
	for value in buttons:
		(buttons[value] as Button).pressed.connect(_on_fps_pressed.bind(int(value), refresh))
	refresh.call()
	return box


func _on_fps_pressed(value: int, refresh: Callable) -> void:
	AudioManager.play_sfx("ui_tap")
	GameManager.set_fps_pick(value)
	refresh.call()


## The graphics preset: AUTO, LOW, MEDIUM or HIGH. Shows what this phone was detected as and what the active preset does.
func _preset_row() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.add_child(UIKit.label("Graphics preset (applies next match)", 18, UIKit.TEXT))
	box.add_child(UIKit.label("AUTO picks from this phone: %s.  %s" % [DeviceProfile.tier_name(GameManager.detected_tier), DeviceProfile.summary()], 14, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT, true))
	var note_lbl: Label = UIKit.label("", 14, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT, true)
	box.add_child(note_lbl)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	var buttons: Dictionary = {}
	for key in ["auto", "low", "medium", "high"]:
		var btn: Button = UIKit.button(String(key).to_upper(), "secondary", 50.0)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(btn)
		buttons[key] = btn
	var refresh := func() -> void:
		for key in buttons:
			UIKit.choice(buttons[key], GameManager.graphics_preset == key)
		note_lbl.text = "Now: %s  ·  %s" % [DeviceProfile.tier_name(GameManager.active_tier), GraphicsPresets.describe(GameManager.active_tier)]
	for key in buttons:
		(buttons[key] as Button).pressed.connect(_on_preset_pressed.bind(String(key), refresh))
	refresh.call()
	return box


func _on_preset_pressed(key: String, refresh: Callable) -> void:
	AudioManager.play_sfx("ui_tap")
	GameManager.set_graphics_preset(key)
	refresh.call()


func _toggle_row(title: String, prop: String) -> Control:
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(0, 46)
	var name_lbl := UIKit.label(title, 17, UIKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, true)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_lbl)
	var cb := CheckButton.new()
	cb.button_pressed = bool(GameManager.get(prop))
	cb.toggled.connect(_bind_setting(prop))
	cb.toggled.connect(func(_on: bool) -> void: AudioManager.play_sfx("ui_tap", -4.0))
	row.add_child(cb)
	return row


func _open_lan() -> void:
	get_tree().change_scene_to_file("res://scenes/lan_lobby.tscn")
