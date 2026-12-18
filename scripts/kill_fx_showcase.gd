extends Node3D
## Plays the whole reference video in the game: the ten kill effects, one after another, on the same soldier
## and at the same times as the video (0 s to 15 s), then loops. It calls the same KillFx3D effects the game
## uses for a real kill, so what you see here is what the player gets. Open scenes/kill_fx_showcase.tscn and
## press F6 to run it.

const DURATION: float = 15.0
const LOOP_AT: float = 17.0
## Start time in seconds (from the video) and effect id.
const TIMELINE: Array = [
	[0.0, "pixel_shatter"],
	[1.5, "soul_ascension"],
	[3.0, "lightning_strike"],
	[4.0, "black_hole"],
	[6.0, "flame_pillar"],
	[7.75, "frost_shatter"],
	[9.25, "gold_coins"],
	[10.75, "skull_nova"],
	[12.5, "matrix_glitch"],
	[13.75, "angelic_beam"],
]

const GRID_SRC: String = """
shader_type spatial;
render_mode unshaded, cull_disabled;
varying vec3 wpos;
uniform vec4 base_col : source_color = vec4(0.03, 0.05, 0.085, 1.0);
uniform vec4 line_col : source_color = vec4(0.25, 0.8, 1.0, 1.0);
uniform float cell = 1.2;
uniform float thick = 0.025;
uniform float fade_dist = 18.0;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 g = wpos.xz / cell;
	vec2 f = abs(fract(g - 0.5) - 0.5) * cell;
	float d = min(f.x, f.y);
	float line = 1.0 - smoothstep(thick * 0.5, thick, d);
	float fade = 1.0 - smoothstep(fade_dist * 0.5, fade_dist, length(wpos.xz));
	ALBEDO = mix(base_col.rgb, line_col.rgb * 1.2, line * fade);
}
"""

var _t: float = 0.0
var _next: int = 0
var _soldier: Node3D
var _label: Label


func _ready() -> void:
	_build_world()
	_build_hud()
	_label.text = "Kill effects: the video, 0.0 s"


func _process(delta: float) -> void:
	_t += delta
	while _next < TIMELINE.size() and _t >= float(TIMELINE[_next][0]):
		var id: String = String(TIMELINE[_next][1])
		KillFx3D.play(self, id, Vector3.ZERO, _soldier)
		_label.text = "%s  (%.2f s)" % [_name_of(id), float(TIMELINE[_next][0])]
		_next += 1
	if _t >= LOOP_AT:
		_restart()


func _restart() -> void:
	for ch in get_children():
		if String(ch.name).begins_with("KillFx_"):
			ch.queue_free()
	_t = 0.0
	_next = 0
	_label.text = "Kill effects: the video, 0.0 s"


func _name_of(id: String) -> String:
	var e: Dictionary = KillFxCatalog.find(id)
	return String(e.get("name", id))


func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("070d18")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("3a4a66")
	env.ambient_light_energy = 0.8
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_bloom = 0.15
	env.glow_hdr_threshold = 0.9
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55.0, 30.0, 0.0)
	sun.light_energy = 0.9
	add_child(sun)

	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60.0, 60.0)
	floor_mi.mesh = pm
	var sh := Shader.new()
	sh.code = GRID_SRC
	var grid := ShaderMaterial.new()
	grid.shader = sh
	floor_mi.material_override = grid
	add_child(floor_mi)

	var soldier_scene: PackedScene = load("res://characters/opfor_soldier.tscn")
	_soldier = soldier_scene.instantiate() as Node3D
	add_child(_soldier)
	_soldier.position = Vector3.ZERO

	var cam := Camera3D.new()
	cam.fov = 45.0
	add_child(cam)
	cam.position = Vector3(0.0, 1.25, 4.0)
	cam.look_at(Vector3(0.0, 1.0, 0.0), Vector3.UP)
	cam.make_current()


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_label = Label.new()
	_label.position = Vector2(16.0, 12.0)
	_label.add_theme_font_size_override("font_size", 22)
	_label.add_theme_color_override("font_color", Color("9fe8ff"))
	layer.add_child(_label)
