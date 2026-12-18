extends Control
## True multi-touch CoD Mobile HUD controller for Godot 4.8.0.
## Tracks individual finger indices for simultaneous move, aim, fire, ADS, and actions.
## Button positions come from GameManager so players can customize the layout.

const BUTTON_IDS := ["fire_r", "fire_l", "ads", "jump", "crouch", "slide", "reload", "grenade", "uav", "loadout", "score", "switch", "pause"]
const BUTTON_ICON := {
	"fire_r": "btn_fire", "fire_l": "btn_fire", "ads": "btn_ads", "jump": "btn_jump",
	"crouch": "btn_crouch", "slide": "btn_slide", "reload": "btn_reload", "grenade": "btn_grenade", "uav": "btn_uav", "loadout": "btn_loadout", "score": "btn_score", "switch": "btn_switch", "pause": "btn_pause",
}
const BUTTON_LABEL := {
	"fire_r": "FIRE", "fire_l": "FIRE", "ads": "ADS", "jump": "JUMP", "crouch": "CROUCH", "slide": "SLIDE",
	"reload": "RLD", "grenade": "FRAG", "uav": "UAV", "loadout": "LOADOUT", "switch": "SWITCH", "score": "SCORE", "pause": "",
}

## Sliding a finger that holds a FIRE button used to turn the camera (CoD Mobile style). Off, so a thumb
## that drifts while firing no longer aims. Set to true to bring that back.
const FIRE_BUTTON_DRAG_AIMS: bool = false

var _joy_finger: int = -1
var _joy_origin: Vector2 = Vector2.ZERO
var _joy_pos: Vector2 = Vector2.ZERO
var _joy_radius: float = 76.0

var _look_finger: int = -1
var _fire_fingers: Dictionary = {}
var _ads_finger: int = -1

var _buttons: Array[Dictionary] = []
var _weapon_rects: Array[Dictionary] = []
var _icons: Dictionary = {}
var _last_vp: Vector2 = Vector2.ZERO
var _strip_on: StyleBoxFlat
var _strip_off: StyleBoxFlat

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip_on = UIKit.box(Color(0.89, 0.63, 0.23, 0.24), 10, Color(0.95, 0.76, 0.24, 0.95), 2, 0)
	_strip_off = UIKit.box(Color(0.04, 0.05, 0.06, 0.72), 10, Color(1, 1, 1, 0.14), 1, 0)
	_load_icons()
	_rebuild_layout()
	GameManager.loadout_changed.connect(_rebuild_layout)

func _load_icons() -> void:
	var icon_map: Dictionary = {
		"btn_fire": "res://assets/ui/btn_fire.png",
		"btn_ads": "res://assets/ui/btn_ads.png",
		"btn_jump": "res://assets/ui/btn_jump.png",
		"btn_crouch": "res://assets/ui/btn_crouch.png",
		"btn_slide": "res://assets/ui/btn_slide.png",
		"btn_reload": "res://assets/ui/btn_reload.png",
		"btn_grenade": "res://assets/ui/btn_grenade.svg",
		"btn_uav": "res://assets/ui/btn_uav.svg",
		"btn_switch": "res://assets/ui/btn_switch.png",
		"btn_loadout": "res://assets/ui/btn_loadout.svg",
		"btn_pause": "res://assets/ui/btn_pause.svg",
		"btn_score": "res://assets/ui/btn_score.svg",
		"joystick_base": "res://assets/ui/joystick_base.svg",
		"joystick_knob": "res://assets/ui/joystick_knob.svg",
	}
	for k in icon_map.keys():
		var path: String = String(icon_map[k])
		if ResourceLoader.exists(path):
			_icons[k] = load(path)

func _rebuild_layout() -> void:
	var vp: Vector2 = get_viewport_rect().size
	_last_vp = vp
	var sc: float = 1.0
	_joy_radius = GameManager.joystick_radius()
	_joy_origin = GameManager.joystick_rest_pos(vp)
	if _joy_finger == -1:
		_joy_pos = _joy_origin

	_buttons.clear()
	for id in BUTTON_IDS:
		if id == "score" and not GameManager.lan_room:
			continue
		_buttons.append({
			"id": id,
			"icon": BUTTON_ICON[id],
			"pos": GameManager.button_display_pos(id, vp),
			"r": GameManager.button_radius(id),
			"label": BUTTON_LABEL[id],
		})

	# Strip shows the carried gun and the knife. SWITCH also toggles the knife.
	_weapon_rects.clear()
	var w_labels: Array[String] = []
	for wid in GameManager.loadout:
		w_labels.append(wid)
	w_labels.append(WeaponData.KNIFE)
	var rw: float = 92.0 * sc
	var rh: float = 44.0 * sc
	var gap: float = 8.0
	var total_w: float = rw * float(w_labels.size()) + gap * float(maxi(w_labels.size() - 1, 0))
	var start_x: float = (vp.x - total_w) * 0.5
	var wy: float = vp.y - rh - 46.0
	for i in range(w_labels.size()):
		_weapon_rects.append({
			"id": w_labels[i],
			"rect": Rect2(start_x + float(i) * (rw + gap), wy, rw, rh),
		})

func _process(_delta: float) -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp != _last_vp:
		_rebuild_layout()
	visible = GameManager.match_active and not get_tree().paused
	if not visible:
		_release_fingers()
	queue_redraw()

## Touches that were down when the layer hid (pause, loadout panel) never get
## their touch-up, so forget them here or the stick, fire and ADS stay stuck.
func _release_fingers() -> void:
	if _joy_finger == -1 and _look_finger == -1 and _ads_finger == -1 and _fire_fingers.is_empty() and not TouchInput.is_ads and not TouchInput.is_firing and TouchInput.move_vec == Vector2.ZERO:
		return
	_joy_finger = -1
	_look_finger = -1
	_ads_finger = -1
	_fire_fingers.clear()
	_joy_origin = GameManager.joystick_rest_pos(get_viewport_rect().size)
	_joy_pos = _joy_origin
	TouchInput.is_ads = false
	TouchInput.is_firing = false
	TouchInput.move_vec = Vector2.ZERO
	TouchInput.is_sprinting = false

func _input(event: InputEvent) -> void:
	if not GameManager.match_active or get_tree().paused:
		return
	if event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event as InputEventScreenTouch
		if st.pressed:
			_on_touch_down(st.index, st.position)
		else:
			_on_touch_up(st.index)
	elif event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event as InputEventScreenDrag
		_on_touch_drag(sd.index, sd.position, sd.relative)

func _on_touch_down(idx: int, pos: Vector2) -> void:
	# 1. Weapon strip
	for wr in _weapon_rects:
		if (wr["rect"] as Rect2).has_point(pos):
			TouchInput.queue_weapon(String(wr["id"]))
			return

	# 2. Action buttons. Buttons can overlap (SIZE ALL makes them bigger), so the finger goes to the one
	# whose centre it is closest to, measured against that button's own size.
	var hit: Dictionary = {}
	var best: float = INF
	for b in _buttons:
		var ratio: float = pos.distance_to(b["pos"] as Vector2) / float(b["r"])
		if ratio <= 1.15 and ratio < best:
			best = ratio
			hit = b
	if not hit.is_empty():
		var bid: String = String(hit["id"])
		if bid == "fire_r" or bid == "fire_l":
			_fire_fingers[idx] = true
			TouchInput.is_firing = true
		elif bid == "ads":
			if GameManager.ads_hold:
				_ads_finger = idx
				TouchInput.is_ads = true
			else:
				TouchInput.is_ads = not TouchInput.is_ads
		elif bid == "jump":
			TouchInput.queue_jump()
		elif bid == "crouch":
			TouchInput.queue_crouch()
		elif bid == "slide":
			TouchInput.queue_slide()
		elif bid == "reload":
			TouchInput.queue_reload()
		elif bid == "grenade":
			TouchInput.queue_grenade()
		elif bid == "uav":
			TouchInput.queue_uav()
		elif bid == "switch":
			TouchInput.queue_switch()
		elif bid == "loadout":
			GameManager.loadout_requested.emit()
		elif bid == "score":
			GameManager.scoreboard_requested.emit()
		elif bid == "pause":
			GameManager.pause_requested.emit()
		return

	# 3. Move side (left, or right when left-handed) -> floating virtual joystick
	var vp: Vector2 = get_viewport_rect().size
	var in_move_zone: bool = (pos.x > vp.x * 0.56) if GameManager.left_handed else (pos.x < vp.x * 0.44)
	if in_move_zone and _joy_finger == -1:
		_joy_finger = idx
		_joy_origin = pos
		_joy_pos = pos
		return

	# 4. Other side -> camera look drag
	if _look_finger == -1:
		_look_finger = idx

func _on_touch_drag(idx: int, pos: Vector2, rel: Vector2) -> void:
	if idx == _joy_finger:
		var diff: Vector2 = pos - _joy_origin
		var dlen: float = diff.length()
		if dlen > _joy_radius:
			diff = diff.normalized() * _joy_radius
		_joy_pos = _joy_origin + diff
		TouchInput.move_vec = diff / _joy_radius
		TouchInput.is_sprinting = TouchInput.move_vec.y < -0.84
	elif idx == _look_finger:
		TouchInput.add_look(rel)
	elif _fire_fingers.has(idx) and FIRE_BUTTON_DRAG_AIMS:
		TouchInput.add_look(rel * 0.72)

func _on_touch_up(idx: int) -> void:
	if idx == _ads_finger:
		_ads_finger = -1
		TouchInput.is_ads = false
	if idx == _joy_finger:
		_joy_finger = -1
		var vp: Vector2 = get_viewport_rect().size
		_joy_origin = GameManager.joystick_rest_pos(vp)
		_joy_pos = _joy_origin
		TouchInput.move_vec = Vector2.ZERO
		TouchInput.is_sprinting = false
	if idx == _look_finger:
		_look_finger = -1
	if _fire_fingers.has(idx):
		_fire_fingers.erase(idx)
		TouchInput.is_firing = not _fire_fingers.is_empty()

## True while the knife is in hand, so the SWITCH button can show it.
func _is_knife_out() -> bool:
	return is_instance_valid(GameManager.player_ref) and String(GameManager.player_ref.get("active_weapon")) == WeaponData.KNIFE

func _draw() -> void:
	var alpha: float = GameManager.button_opacity

	# Joystick
	if _icons.has("joystick_base"):
		var tex: Texture2D = _icons["joystick_base"] as Texture2D
		draw_texture_rect(tex, Rect2(_joy_origin - Vector2.ONE * _joy_radius, Vector2.ONE * _joy_radius * 2.0), false, Color(1, 1, 1, alpha))
	else:
		draw_circle(_joy_origin, _joy_radius, Color(0.06, 0.08, 0.1, 0.4 * alpha))
	var kr: float = _joy_radius * 0.44
	if _icons.has("joystick_knob"):
		var ktex: Texture2D = _icons["joystick_knob"] as Texture2D
		draw_texture_rect(ktex, Rect2(_joy_pos - Vector2.ONE * kr, Vector2.ONE * kr * 2.0), false, Color(1, 1, 1, alpha))
	else:
		draw_circle(_joy_pos, kr, Color(0.95, 0.76, 0.24, 0.85 * alpha))

	# Action buttons
	for b in _buttons:
		var bid: String = String(b["id"])
		var bp: Vector2 = b["pos"] as Vector2
		var br: float = float(b["r"])
		var iname: String = String(b["icon"])
		var tint: Color = Color(1, 1, 1, alpha)
		if bid == "ads" and TouchInput.is_ads:
			tint = Color(1.0, 0.82, 0.35, alpha)
		elif (bid == "fire_r" or bid == "fire_l") and TouchInput.is_firing:
			tint = Color(1.0, 0.72, 0.3, alpha)
		elif bid == "uav" and not GameManager.uav_ready:
			tint = Color(0.55, 0.55, 0.55, 0.45 * alpha)
		elif bid == "switch" and _is_knife_out():
			tint = Color(1.0, 0.82, 0.35, alpha)
		if _icons.has(iname):
			var itex: Texture2D = _icons[iname] as Texture2D
			draw_texture_rect(itex, Rect2(bp - Vector2.ONE * br, Vector2.ONE * br * 2.0), false, tint)
		else:
			draw_circle(bp, br, Color(0.08, 0.1, 0.12, 0.65 * alpha))

	# Bottom weapon selector strip
	var active_w: String = "m4a1"
	if is_instance_valid(GameManager.player_ref):
		active_w = String(GameManager.player_ref.get("active_weapon"))
	var font: Font = ThemeDB.fallback_font
	for wr in _weapon_rects:
		var rect: Rect2 = wr["rect"] as Rect2
		var wid: String = String(wr["id"])
		var is_sel: bool = wid == active_w
		draw_style_box(_strip_on if is_sel else _strip_off, rect)
		var lbl_pos: Vector2 = rect.position + Vector2(0.0, rect.size.y * 0.5 + 6.0)
		# Dark drop-shadow so the label stays readable on the gold selected tile.
		draw_string(font, lbl_pos + Vector2(1.0, 1.0), wid.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 16, Color(0.0, 0.0, 0.0, 0.7))
		draw_string(font, lbl_pos, wid.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 16, Color("f5f1e8"))
