class_name MatchLoader
extends CanvasLayer
## Loading screen between the menu and a match. It appears the moment a match starts, loads the map and the models
## a match spawns on a background thread (with a progress bar), switches scenes in one step, and then stays up for
## a few frames of the new map. The first frames of a map (shader compiles and model uploads on the phone) happen
## behind this screen, so the menu never looks frozen and the switch never flashes.

enum Phase { LOADING, WARMING, FADING }

## Frames of the new map drawn under the screen before it fades.
const WARM_FRAMES: int = 6
## The map's first frames can be slow on a phone while shaders compile. Stop waiting for them after this long, so the
## screen never sits on a frozen loader.
const WARM_MAX_SEC: float = 4.0
## The screen stays at least this long, so the switch never flashes.
const MIN_SHOW_SEC: float = 0.3
const FADE_SEC: float = 0.15
## The gun and skin models a match builds load on a background thread with the map. Do not wait longer than this for
## them; past it the match starts and anything still loading is read when first used.
const PRELOAD_TIMEOUT_SEC: float = 20.0
## Scenes a match spawns. They load in the background with the map, so the first bot or HUD does not stall.
const SPAWNED_SCENES: Array[String] = [
	"res://characters/soldier_glb.tscn",
	"res://scenes/enemy_soldier.tscn",
	"res://scenes/player_mobile.tscn",
	"res://scenes/mobile_hud.tscn",
	"res://scenes/touch_controls.tscn",
]

## True while a match is loading, so a second tap on DEPLOY does nothing.
static var active: bool = false

## The scenes and models this loader waits for, in the order they were requested. Set by request_spawned().
static var _spawned_paths: Array[String] = []

## The map the menu asked to load in the background (see preload_map), until a match takes it.
static var _preload_map: String = ""
static var _spawned_requested: bool = false


## Called by the menu while it is on screen: starts loading the selected map and the scenes a match spawns, in the
## background, so PLAY does not wait for the disk. Asking again for the same map does nothing.
static func preload_map(map_path: String) -> void:
	if map_path == _preload_map:
		return
	# A map the player no longer picked is released, unless it is still loading.
	if _preload_map != "" and ResourceLoader.load_threaded_get_status(_preload_map) == ResourceLoader.THREAD_LOAD_LOADED:
		ResourceLoader.load_threaded_get(_preload_map)
	_preload_map = map_path
	ResourceLoader.load_threaded_request(map_path)
	request_spawned()


## Asks for the scenes a match spawns, once. They stay loaded for every match after that.
static func request_spawned() -> void:
	if _spawned_requested:
		return
	_spawned_requested = true
	_spawned_paths.clear()
	for path in SPAWNED_SCENES:
		_spawned_paths.append(path)
	for path in _gear_paths():
		_spawned_paths.append(path)
	for path in _spawned_paths:
		if ResourceLoader.load_threaded_request(path) != OK:
			push_warning("MatchLoader: could not request %s early; it will load when used." % path)


## The gun and skin models a match builds on the main thread: the four loadout guns, the shotgun skins and the sniper
## skins. Loading them here, in the background, means the map does not decode them after the switch.
static func _gear_paths() -> Array[String]:
	var out: Array[String] = []
	for wid in GunModels.GUNS.keys():
		_add_path(out, String((GunModels.GUNS[wid] as Dictionary).get("file", "")))
	for skin in ShotgunSkinCatalog.SKINS:
		_add_path(out, String(((skin as Dictionary).get("fit", {}) as Dictionary).get("file", "")))
	for skin in SniperSkinCatalog.SKINS:
		_add_path(out, "res://models/sniper_%s.glb" % String((skin as Dictionary).get("id", "")))
	return out


static func _add_path(out: Array[String], path: String) -> void:
	if path != "" and not out.has(path) and ResourceLoader.exists(path):
		out.append(path)

var _map_path: String = ""
var _phase: int = Phase.LOADING
var _elapsed: float = 0.0
var _warm_left: int = WARM_FRAMES
var _warm_t: float = 0.0
var _fade_t: float = 0.0
var _backdrop: ColorRect = null
var _bar: ProgressBar = null


## Starts loading map_path and switches to it once it is ready. Does nothing while a match is already loading.
static func start(tree: SceneTree, map_path: String) -> void:
	if active:
		return
	active = true
	var loader := MatchLoader.new()
	loader._map_path = map_path
	tree.root.add_child(loader)


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_screen()
	# The menu usually started this map already (see preload_map), so only ask for it when it is not on its way.
	if _map_path != _preload_map and ResourceLoader.load_threaded_request(_map_path) != OK:
		push_warning("MatchLoader: background load refused for %s, loading it directly." % _map_path)
	request_spawned()


func _process(delta: float) -> void:
	_elapsed += delta
	match _phase:
		Phase.LOADING:
			_update_loading()
		Phase.WARMING:
			_warm_t += delta
			_warm_left -= 1
			if (_warm_left <= 0 or _warm_t >= WARM_MAX_SEC) and _elapsed >= MIN_SHOW_SEC:
				_phase = Phase.FADING
		Phase.FADING:
			_fade_t += delta / FADE_SEC
			_backdrop.modulate.a = 1.0 - clampf(_fade_t, 0.0, 1.0)
			if _fade_t >= 1.0:
				MatchLoader.active = false
				queue_free()


## Key art behind the loading bar. The artwork is cut above its baked-in bar and text, and it is shown
## whole (never cropped), so the logo stays visible on any phone. A dark fade at the bottom keeps the bar readable.
const ART_PATH: String = "res://assets/ui/loading_bg.jpg"


func _add_art() -> void:
	if not ResourceLoader.exists(ART_PATH):
		return
	var art := TextureRect.new()
	art.texture = load(ART_PATH) as Texture2D
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop.add_child(art)
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0.0, 0.0, 0.0, 0.0), Color(0.04, 0.05, 0.06, 0.95)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0.0, 0.5)
	gt.fill_to = Vector2(0.0, 1.0)
	var shade := TextureRect.new()
	shade.texture = gt
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop.add_child(shade)


func _build_screen() -> void:
	_backdrop = ColorRect.new()
	_backdrop.color = UIKit.BG
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_backdrop)
	_add_art()
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 16)
	col.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	col.offset_left = -180.0
	col.offset_right = 180.0
	col.offset_top = -104.0
	col.offset_bottom = -40.0
	col.custom_minimum_size = Vector2(360.0, 0.0)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop.add_child(col)
	col.add_child(UIKit.label("LOADING", 22, UIKit.ACCENT_HI, HORIZONTAL_ALIGNMENT_CENTER))
	_bar = ProgressBar.new()
	_bar.min_value = 0.0
	_bar.max_value = 100.0
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(360.0, 12.0)
	col.add_child(_bar)


func _update_loading() -> void:
	var map_state := _state_of(_map_path)
	if map_state["failed"]:
		push_warning("MatchLoader: background load failed for %s, loading it directly." % _map_path)
		_go(true)
		return
	var fraction: float = float(map_state["progress"])
	var spawned_done := true
	for path in _spawned_paths:
		var st := _state_of(path)
		fraction += float(st["progress"])
		if not (st["done"] as bool):
			spawned_done = false
	fraction /= float(_spawned_paths.size() + 1)
	_bar.value = 100.0 * fraction
	if map_state["done"] and (spawned_done or _elapsed >= PRELOAD_TIMEOUT_SEC):
		_go(false)


## Loading state of one path: done (loaded or failed), failed, and progress from 0 to 1.
func _state_of(path: String) -> Dictionary:
	var progress: Array = []
	var status := ResourceLoader.load_threaded_get_status(path, progress)
	var done := status == ResourceLoader.THREAD_LOAD_LOADED
	var failed := status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE
	var value := 1.0 if done or failed else (float(progress[0]) if progress.size() > 0 else 0.0)
	return {"done": done or failed, "failed": failed, "progress": value}


func _go(direct: bool) -> void:
	_preload_map = ""
	if direct:
		get_tree().change_scene_to_file(_map_path)
	else:
		var packed := ResourceLoader.load_threaded_get(_map_path) as PackedScene
		if packed != null:
			get_tree().change_scene_to_packed(packed)
		else:
			get_tree().change_scene_to_file(_map_path)
	_phase = Phase.WARMING
	_warm_left = WARM_FRAMES
