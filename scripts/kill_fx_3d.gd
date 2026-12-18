class_name KillFx3D
extends RefCounted
## Builds the equipped kill effect in the world where the enemy went down. Every effect is made of meshes,
## shaders, light and tweens (no sprites), so it can be seen from any side, is hidden by walls, and frees
## itself after LIFE seconds. The ten effects follow the reference video: the same order, colours and
## beats, and about the same timing. Pass the dead enemy as victim to tint its body the way the video does.

const LIFE: float = 2.8

const SRC_GLOW: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;
uniform vec4 tint : source_color = vec4(1.0);
uniform float strength = 1.0;
uniform float softness = 0.6;
uniform float alpha = 1.0;
void fragment() {
	float d = length(UV * 2.0 - 1.0);
	float a = clamp(1.0 - d, 0.0, 1.0);
	a = pow(a, 1.0 + softness * 3.0);
	ALBEDO = tint.rgb * strength;
	ALPHA = clamp(a * alpha, 0.0, 1.0);
}
"""

const SRC_VORTEX: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform vec4 arm_color : source_color = vec4(0.62, 0.36, 1.0, 1.0);
uniform vec4 hi_color : source_color = vec4(1.0, 0.86, 1.0, 1.0);
uniform float phase = 0.0;
uniform float alpha = 1.0;
uniform float core = 0.3;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float s = 0.5 + 0.5 * sin(3.0 * ang - 10.0 * r + phase);
	float bright = pow(s, 2.2);
	float outer = 1.0 - smoothstep(0.7, 1.0, r);
	float core_mask = 1.0 - smoothstep(core * 0.8, core, r);
	vec3 col = mix(arm_color.rgb, hi_color.rgb, bright);
	col = mix(col, vec3(0.0), core_mask);
	float arms = (0.2 + 0.8 * bright) * outer;
	float ao = max(arms * arm_color.a, core_mask);
	ALBEDO = col * 1.1;
	ALPHA = clamp(ao * alpha, 0.0, 1.0);
}
"""

const SRC_FLAME: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;
uniform vec4 hot : source_color = vec4(1.0, 0.92, 0.55, 1.0);
uniform vec4 cool : source_color = vec4(1.0, 0.33, 0.06, 1.0);
uniform float strength = 2.0;
uniform float alpha = 1.0;
uniform float seed_v = 0.0;
float rnd(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = rnd(i);
	float b = rnd(i + vec2(1.0, 0.0));
	float c = rnd(i + vec2(0.0, 1.0));
	float d = rnd(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}
void fragment() {
	float h = 1.0 - UV.y;
	float x = abs(UV.x * 2.0 - 1.0);
	float n = vnoise(vec2(UV.x * 4.0 + seed_v, h * 3.0 - TIME * 3.5));
	float width = mix(1.0, 0.08, pow(h, 0.9)) * (0.75 + 0.45 * n);
	float edge = 1.0 - smoothstep(width * 0.5, width, x);
	float tip = 1.0 - smoothstep(0.55 + 0.35 * n, 1.0, h);
	float base = smoothstep(0.0, 0.1, h);
	float a = clamp(edge * tip * base * alpha, 0.0, 1.0);
	vec3 col = mix(hot.rgb, cool.rgb, smoothstep(0.1, 0.8, h));
	ALBEDO = col * strength;
	ALPHA = a;
}
"""

const SRC_HOLO: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;
uniform vec4 tint : source_color = vec4(0.25, 0.9, 0.55, 1.0);
uniform float alpha = 0.0;
float rnd1(float n) {
	return fract(sin(n) * 43758.5453);
}
void fragment() {
	float t = floor(TIME * 12.0);
	float scan = 0.6 + 0.4 * step(0.5, fract(UV.y * 60.0 - TIME * 3.0));
	float row = floor(UV.y * 26.0);
	float glitch = step(0.93, rnd1(row * 7.31 + t * 3.17));
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - facing, 1.6);
	ALBEDO = tint.rgb * (0.5 + 1.3 * rim + glitch * 1.5) * scan;
	ALPHA = clamp((0.18 + 0.7 * rim + glitch * 0.5) * alpha, 0.0, 1.0);
}
"""

const SRC_BEAM: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;
uniform vec4 core_col : source_color = vec4(1.0, 0.98, 0.9, 1.0);
uniform vec4 edge_col : source_color = vec4(1.0, 0.8, 0.35, 1.0);
uniform float strength = 2.0;
uniform float alpha = 1.0;
void fragment() {
	float x = abs(UV.x * 2.0 - 1.0);
	float core = pow(1.0 - x, 7.0);
	float halo = pow(1.0 - x, 1.6);
	float h = 1.0 - UV.y;
	float top = 1.0 - 0.45 * h;
	float base = smoothstep(0.0, 0.06, h);
	vec3 col = mix(edge_col.rgb, core_col.rgb, core);
	ALBEDO = col * strength * top * base;
	ALPHA = clamp((0.25 * halo + 0.9 * core) * top * base * alpha, 0.0, 1.0);
}
"""

static var _shader_cache: Dictionary = {}


## Plays one kill effect at world_pos (the victim's feet). An empty or unknown id plays nothing.
## victim is optional: when given, its body is tinted the way the video tints the soldier.
static func play(host: Node3D, id: String, world_pos: Vector3, victim: Node3D = null) -> void:
	if id == "" or not is_instance_valid(host) or KillFxCatalog.find(id).is_empty():
		return
	var root := Node3D.new()
	root.name = "KillFx_" + id
	host.add_child(root)
	root.global_position = world_pos
	var cam: Camera3D = host.get_viewport().get_camera_3d()
	var lit: bool = _count_live(host) <= 4
	match id:
		"pixel_shatter":
			_pixel_shatter(root, victim, cam)
		"soul_ascension":
			_soul_ascension(root, victim, cam)
		"lightning_strike":
			_lightning_strike(root, victim, cam, lit)
		"black_hole":
			_black_hole(root, victim, cam, lit)
		"flame_pillar":
			_flame_pillar(root, victim, cam, lit)
		"frost_shatter":
			_frost_shatter(root, victim, cam)
		"gold_coins":
			_gold_coins(root, victim, cam, lit)
		"skull_nova":
			_skull_nova(root, victim, cam, lit)
		"matrix_glitch":
			_matrix_glitch(root, victim, cam)
		"angelic_beam":
			_angelic_beam(root, victim, cam, lit)
		_:
			pass
	var done := root.create_tween()
	done.tween_interval(LIFE)
	done.tween_callback(root.queue_free)


## How many kill effects are playing under host right now. Used to keep the number of lights low.
static func _count_live(host: Node3D) -> int:
	var n: int = 0
	for ch in host.get_children():
		if String(ch.name).begins_with("KillFx_"):
			n += 1
	return n


# ---------------------------------------------------------------- helpers

static func _mat(col: Color, alpha: float = 1.0, additive: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(col.r, col.g, col.b, alpha)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return m


## Material for a MultiMesh: each instance takes its own colour from set_instance_color.
static func _cloud_mat(additive: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if additive:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return m


static func _shader(key: String) -> Shader:
	if not _shader_cache.has(key):
		var sh := Shader.new()
		sh.code = _shader_src(key)
		_shader_cache[key] = sh
	return _shader_cache[key] as Shader


static func _shader_src(key: String) -> String:
	match key:
		"vortex":
			return SRC_VORTEX
		"flame":
			return SRC_FLAME
		"holo":
			return SRC_HOLO
		"beam":
			return SRC_BEAM
		_:
			return SRC_GLOW


static func _smat(key: String, params: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader(key)
	for k in params:
		m.set_shader_parameter(String(k), params[k])
	return m


static func _piece(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	parent.add_child(mi)
	return mi


static func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


static func _sphere(radius: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	return s


static func _cyl(top: float, bottom: float, height: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = height
	return c


static func _cone(top: float, bottom: float, height: float, segs: int) -> CylinderMesh:
	var c := _cyl(top, bottom, height)
	c.radial_segments = segs
	return c


## Fades a StandardMaterial3D to nothing, starting after delay seconds.
static func _fade(root: Node3D, mat: StandardMaterial3D, delay: float, dur: float) -> void:
	var tw := root.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, dur).set_delay(delay)


## Fades a shader's alpha parameter to nothing, starting after delay seconds.
static func _fade_shader(root: Node3D, mat: ShaderMaterial, delay: float, dur: float) -> void:
	var tw := root.create_tween()
	tw.tween_property(mat, "shader_parameter/alpha", 0.0, dur).set_delay(delay)


## Rises to peak, holds, then falls back to zero. Works on any material property path.
static func _pulse(root: Node3D, mat: Material, param: String, peak: float, attack: float, hold: float, release: float) -> void:
	var tw := root.create_tween()
	tw.tween_property(mat, param, peak, attack)
	tw.tween_interval(hold)
	tw.tween_property(mat, param, 0.0, release)


## Two quick strobes, then a fade. Used for lightning.
static func _strobe(root: Node3D, mat: StandardMaterial3D) -> void:
	var tw := root.create_tween()
	tw.tween_interval(0.12)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.05)
	tw.tween_property(mat, "albedo_color:a", 1.0, 0.04)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.35)


## Drives a whole MultiMesh from one tween: fn(s) is called every frame with the seconds elapsed.
static func _drive(root: Node3D, dur: float, fn: Callable) -> void:
	var tw := root.create_tween()
	tw.tween_method(fn, 0.0, dur, dur)


## One MultiMesh with n instances under parent. Instances start hidden; fn sets their transforms.
static func _cloud(parent: Node3D, mesh: Mesh, mat: Material, n: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = n
	var hidden := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
	for i in range(n):
		mm.set_instance_transform(i, hidden)
		mm.set_instance_color(i, Color.WHITE)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.custom_aabb = AABB(Vector3(-6.0, -2.0, -6.0), Vector3(12.0, 14.0, 12.0))
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)
	return mm


## A straight thin cylinder from a to b, used for lightning segments.
static func _beam(root: Node3D, a: Vector3, b: Vector3, radius: float, mat: Material) -> void:
	var dir: Vector3 = (b - a).normalized()
	var up: Vector3 = Vector3.RIGHT if absf(dir.y) > 0.98 else Vector3.UP
	var pivot := Node3D.new()
	root.add_child(pivot)
	pivot.transform = Transform3D(Basis.looking_at(dir, up), (a + b) * 0.5)
	var mi := _piece(pivot, _cyl(radius, radius, a.distance_to(b)), mat, Vector3.ZERO)
	mi.rotation_degrees.x = 90.0


## A jagged lightning arc from a to b made of thick and thin segments that share two materials.
static func _arc(root: Node3D, a: Vector3, b: Vector3, jag: float, segs: int, outer: Material, core: Material) -> void:
	var pts: Array[Vector3] = [a]
	for i in range(1, segs):
		var t: float = float(i) / float(segs)
		var amp: float = jag * (1.0 - 0.6 * t)
		pts.append(a.lerp(b, t) + Vector3(randf_range(-amp, amp), randf_range(-amp, amp), randf_range(-amp, amp)))
	pts.append(b)
	for i in range(pts.size() - 1):
		_beam(root, pts[i], pts[i + 1], 0.035, outer)
		_beam(root, pts[i], pts[i + 1], 0.012, core)


## A soft round light that faces the camera, or lies on the floor when flat is true.
## stretch squashes it into a streak.
static func _glow(root: Node3D, pos: Vector3, col: Color, radius: float, strength: float, cam: Camera3D,
		flat: bool = false, stretch: Vector2 = Vector2.ONE) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(radius * 2.0 * stretch.x, radius * 2.0 * stretch.y)
	var mat := _smat("glow", {"tint": col, "strength": strength, "softness": 0.6, "alpha": 1.0})
	var mi := _piece(root, q, mat, pos)
	if flat:
		mi.rotation_degrees.x = -90.0
	else:
		_face(mi, cam)
	return mi


## A pivot node that turns to face the camera. With upright, it turns only around the vertical axis.
static func _pivot(root: Node3D, pos: Vector3, cam: Camera3D, upright: bool) -> Node3D:
	var p := Node3D.new()
	root.add_child(p)
	p.position = pos
	if upright:
		_face_y(p, cam)
	else:
		_face(p, cam)
	return p


static func _face(node: Node3D, cam: Camera3D) -> void:
	if not is_instance_valid(cam) or not node.is_inside_tree():
		return
	var target: Vector3 = cam.global_position
	var here: Vector3 = node.global_position
	if target.distance_to(here) < 0.05:
		return
	var up := Vector3.UP
	if absf((target - here).normalized().y) > 0.98:
		up = Vector3.FORWARD
	node.look_at(target, up)


static func _face_y(node: Node3D, cam: Camera3D) -> void:
	if not is_instance_valid(cam) or not node.is_inside_tree():
		return
	var here: Vector3 = node.global_position
	var target := Vector3(cam.global_position.x, here.y, cam.global_position.z)
	if target.distance_to(here) < 0.05:
		return
	node.look_at(target, Vector3.UP)


static func _light(root: Node3D, pos: Vector3, col: Color, energy: float, reach: float, dur: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.light_color = col
	lamp.light_energy = energy
	lamp.omni_range = reach
	lamp.position = pos
	root.add_child(lamp)
	var lt := root.create_tween()
	lt.tween_property(lamp, "light_energy", 0.0, dur)


## Pseudo-random value in 0..1 from a seed. Used for patterns that must repeat the same way every frame.
static func _h(x: float) -> float:
	var v: float = sin(x * 12.9898) * 43758.5453
	return v - floorf(v)


static func _mesh_nodes(n: Node, out: Array) -> void:
	if n is MeshInstance3D:
		out.append(n)
	for ch in n.get_children():
		_mesh_nodes(ch, out)


## Tints the victim's body with an additive colour overlay: rises to peak, holds, then fades out.
static func _tint_body(root: Node3D, victim: Node3D, col: Color, peak: float, hold: float, fade: float) -> void:
	if not is_instance_valid(victim):
		return
	var meshes: Array = []
	_mesh_nodes(victim, meshes)
	var pairs: Array = []
	for mi in meshes:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.albedo_color = Color(col.r, col.g, col.b, 0.0)
		(mi as MeshInstance3D).material_overlay = m
		pairs.append([mi, m])
	var setter := func(a: float) -> void:
		for pr in pairs:
			(pr[1] as StandardMaterial3D).albedo_color = Color(col.r, col.g, col.b, a)
	var clear := func() -> void:
		for pr in pairs:
			var mi2: MeshInstance3D = pr[0] as MeshInstance3D
			if is_instance_valid(mi2) and mi2.material_overlay == pr[1]:
				mi2.material_overlay = null
	var tw := root.create_tween()
	tw.tween_method(setter, 0.0, peak, 0.1)
	tw.tween_interval(hold)
	tw.tween_method(setter, peak, 0.0, fade)
	tw.tween_callback(clear)
	root.tree_exiting.connect(clear)


# ---------------------------------------------------------------- effects

## Video 0.0-1.2 s: the body flares hot orange, a burst of red-orange cubes flies out across the
## screen, drops to the floor and shrinks away.
static func _pixel_shatter(root: Node3D, victim: Node3D, cam: Camera3D) -> void:
	var dur: float = 1.2
	var center := Vector3(0.0, 1.0, 0.0)
	_tint_body(root, victim, Color(1.0, 0.45, 0.16), 0.9, 0.3, 0.6)
	var flash := _glow(root, center, Color("ffb347"), 0.45, 3.0, cam)
	var fs := root.create_tween()
	fs.tween_property(flash, "scale", Vector3.ONE * 2.6, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	fs.tween_property(flash, "scale", Vector3.ZERO, 0.22)

	var n: int = 160
	var box := _box(Vector3.ONE * 0.07)
	var mm := _cloud(root, box, _cloud_mat(false), n)
	var palette: Array[Color] = [Color("ff5a3c"), Color("ffb347"), Color("ff3b3b"), Color("ffffff")]
	var peaks := PackedVector3Array()
	var lands := PackedVector3Array()
	var sizes := PackedFloat32Array()
	var spins := PackedVector3Array()
	for i in range(n):
		var dir := Vector3(randf_range(-1.0, 1.0), randf_range(-0.2, 1.0), randf_range(-1.0, 1.0)).normalized()
		var peak := center + dir * randf_range(1.2, 3.1)
		peaks.append(peak)
		lands.append(Vector3(peak.x, 0.05, peak.z))
		sizes.append(randf_range(0.6, 1.5))
		spins.append(Vector3(randf_range(-8.0, 8.0), randf_range(-8.0, 8.0), randf_range(-8.0, 8.0)))
		mm.set_instance_color(i, palette[i % palette.size()] * 1.5)
	var fn := func(s: float) -> void:
		var u: float = clampf(s / 0.4, 0.0, 1.0)
		var f: float = clampf((s - 0.4) / 0.45, 0.0, 1.0)
		var shrink: float = clampf((s - 0.85) / 0.3, 0.0, 1.0)
		for i in range(n):
			var p: Vector3 = center.lerp(peaks[i], 1.0 - pow(1.0 - u, 3.0)).lerp(lands[i], f * f)
			var sc: float = sizes[i] * (1.0 - shrink)
			var b := Basis.from_euler(spins[i] * s) * Basis.from_scale(Vector3.ONE * sc)
			mm.set_instance_transform(i, Transform3D(b, p))
	_drive(root, dur, fn)


## Video 1.5-2.9 s: a teal light flares in the chest, a spectral copy of the body rises above the head
## with teal wisps spiralling up around it, and a teal halo spreads on the floor.
static func _soul_ascension(root: Node3D, victim: Node3D, cam: Camera3D) -> void:
	var teal := Color("3fe0d0")
	_tint_body(root, victim, teal, 0.6, 0.9, 0.8)
	var core := _glow(root, Vector3(0.0, 1.1, 0.0), teal, 0.5, 2.4, cam)
	var cs := root.create_tween()
	cs.tween_property(core, "scale", Vector3.ONE * 1.5, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_fade_shader(root, core.material_override as ShaderMaterial, 1.1, 0.9)
	var halo := _glow(root, Vector3(0.0, 0.04, 0.0), teal, 0.6, 1.5, cam, true)
	var hs := root.create_tween()
	hs.tween_property(halo, "scale", Vector3.ONE * 3.0, 1.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_fade_shader(root, halo.material_override as ShaderMaterial, 0.5, 1.2)

	# The spectral copy of the soldier rises above the body.
	var gmat := _smat("holo", {"tint": teal, "alpha": 0.0})
	var ghost := Node3D.new()
	root.add_child(ghost)
	ghost.position = Vector3(0.0, 0.75, 0.0)
	ghost.scale = Vector3.ONE * 0.8
	_ghost_parts(ghost, gmat)
	var gt := root.create_tween()
	gt.tween_property(ghost, "position:y", 1.3, 2.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_pulse(root, gmat, "shader_parameter/alpha", 0.9, 0.3, 1.1, 0.8)

	# Wisps spiral up around the ghost.
	var n: int = 18
	var wm := _cloud(root, _sphere(0.03), _cloud_mat(true), n)
	var ph := PackedFloat32Array()
	var dl := PackedFloat32Array()
	for i in range(n):
		wm.set_instance_color(i, teal * 1.8)
		ph.append(float(i) / float(n) * TAU)
		dl.append(0.2 + float(i) * 0.04)
	var fn := func(s: float) -> void:
		for i in range(n):
			var u: float = clampf((s - dl[i]) / 1.6, 0.0, 1.0)
			var sc: float = 0.0
			if s > dl[i] and u < 1.0:
				sc = 1.0 - u * 0.5
			var ang: float = ph[i] + u * TAU * 1.4
			var rad: float = lerpf(0.6, 0.15, u)
			var p := Vector3(cos(ang) * rad, lerpf(0.15, 2.4, u), sin(ang) * rad)
			wm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * sc), p))
	_drive(root, 2.4, fn)


static func _ghost_parts(parent: Node3D, mat: Material) -> void:
	_piece(parent, _sphere(0.15), mat, Vector3(0.0, 1.62, 0.0))
	_piece(parent, _cyl(0.2, 0.19, 0.62), mat, Vector3(0.0, 1.22, 0.0))
	_piece(parent, _cyl(0.19, 0.18, 0.22), mat, Vector3(0.0, 0.9, 0.0))
	for sx in [-0.1, 0.1]:
		_piece(parent, _cyl(0.085, 0.075, 0.82), mat, Vector3(sx, 0.42, 0.0))
	for sx in [-0.31, 0.31]:
		_piece(parent, _cyl(0.065, 0.055, 0.62), mat, Vector3(sx, 1.25, 0.0))


## Video 3.0-4.0 s: a blue-white flash, forked bolts come down out of the sky onto the body and crackle
## across the arms. The whole thing strobes twice and lights the ground.
static func _lightning_strike(root: Node3D, victim: Node3D, cam: Camera3D, lit: bool) -> void:
	var blue := Color("6cb8ff")
	_tint_body(root, victim, Color(0.5, 0.75, 1.0), 0.75, 0.25, 0.6)
	var outer := _mat(blue * 2.0, 1.0, true)
	var core := _mat(Color("f2fbff") * 2.0, 1.0, true)
	var chest := Vector3(0.0, 1.15, 0.0)
	var top := Vector3(randf_range(-0.6, 0.6), 9.0, randf_range(-0.6, 0.6))
	_arc(root, top, chest, 0.5, 10, outer, core)
	for k in range(3):
		var side: float = 1.0 if k % 2 == 0 else -1.0
		var tip := Vector3(side * randf_range(0.6, 1.1), randf_range(0.8, 1.5), randf_range(-0.3, 0.3))
		_arc(root, Vector3(0.0, randf_range(1.0, 1.4), 0.0), tip, 0.14, 5, outer, core)
	_strobe(root, outer)
	_strobe(root, core)
	var g := _glow(root, Vector3(0.0, 1.0, 0.0), blue, 1.0, 1.6, cam)
	_fade_shader(root, g.material_override as ShaderMaterial, 0.1, 0.8)
	var ring := _glow(root, Vector3(0.0, 0.04, 0.0), Color("e8f6ff"), 0.6, 2.0, cam, true)
	var rs := root.create_tween()
	rs.tween_property(ring, "scale", Vector3.ONE * 2.5, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_fade_shader(root, ring.material_override as ShaderMaterial, 0.1, 0.4)
	if lit:
		_light(root, chest, blue, 6.0, 7.0, 0.5)


## Video 4.0-5.9 s: blue arcs crackle over the body, then a huge lavender vortex opens around the chest with
## a black core. It spins, pulls sparks inward, shrinks and is gone.
static func _black_hole(root: Node3D, victim: Node3D, cam: Camera3D, lit: bool) -> void:
	var purple := Color("9b5cff")
	_tint_body(root, victim, Color(0.6, 0.45, 1.0), 0.45, 0.6, 0.7)
	var arc_out := _mat(Color("6cb8ff") * 2.0, 1.0, true)
	var arc_core := _mat(Color("e8f6ff") * 2.0, 1.0, true)
	for k in range(3):
		var side: float = -1.0 if k % 2 == 0 else 1.0
		var tip := Vector3(side * randf_range(0.5, 0.9), randf_range(0.5, 1.7), randf_range(-0.4, 0.4))
		_arc(root, Vector3(0.0, 1.1, 0.0), tip, 0.1, 5, arc_out, arc_core)
	_strobe(root, arc_out)
	_strobe(root, arc_core)

	# The vortex faces the camera and is drawn in its own plane, so the sparks orbit inside it.
	var face := _pivot(root, Vector3(0.0, 1.05, 0.0), cam, false)
	var vmat := _smat("vortex", {"arm_color": purple, "hi_color": Color("c9a2ff"), "phase": 0.0, "alpha": 1.0, "core": 0.3})
	var q := QuadMesh.new()
	q.size = Vector2(2.6, 2.6)
	var disc := _piece(face, q, vmat, Vector3.ZERO)
	disc.scale = Vector3.ONE * 0.15
	var ds := root.create_tween()
	ds.tween_property(disc, "scale", Vector3.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	ds.tween_interval(0.7)
	ds.tween_property(disc, "scale", Vector3.ONE * 0.35, 0.55).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	var dp := root.create_tween()
	dp.tween_property(vmat, "shader_parameter/phase", 22.0, 2.0)
	var da := root.create_tween()
	da.tween_property(vmat, "shader_parameter/alpha", 0.0, 0.6).set_delay(1.3)

	var n: int = 16
	var sm := _cloud(face, _sphere(0.04), _cloud_mat(true), n)
	var sd := PackedFloat32Array()
	var sa := PackedFloat32Array()
	for i in range(n):
		sm.set_instance_color(i, Color("b58cff") * 1.0)
		sd.append(0.2 + float(i) * 0.02)
		sa.append(float(i) / float(n) * TAU)
	var fn := func(s: float) -> void:
		for i in range(n):
			var u: float = clampf((s - sd[i]) / 1.1, 0.0, 1.0)
			var on: float = 1.0 if (s > sd[i] and u < 1.0) else 0.0
			var r: float = lerpf(1.7, 0.08, u * u)
			var ang: float = sa[i] + u * TAU * 2.0
			var p := Vector3(cos(ang) * r, sin(ang) * r, 0.02)
			sm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.8 * on), p))
	_drive(root, 1.6, fn)
	if lit:
		_light(root, Vector3(0.0, 1.0, 0.0), purple, 3.0, 5.0, 1.0)


## Video 6.0-7.8 s: fire envelops the body from the floor up. Flame sheets flicker around it with a white-hot
## core at the feet, embers rise, and the body glows orange.
static func _flame_pillar(root: Node3D, victim: Node3D, cam: Camera3D, lit: bool) -> void:
	var fire := Color("ff7a1f")
	_tint_body(root, victim, Color(1.0, 0.5, 0.15), 0.55, 0.9, 0.7)
	var ground := _glow(root, Vector3(0.0, 0.05, 0.0), fire, 1.5, 1.8, cam, true)
	_fade_shader(root, ground.material_override as ShaderMaterial, 0.9, 1.1)

	var pivot := _pivot(root, Vector3.ZERO, cam, true)
	var sheet := _smat("flame", {"hot": Color("ffc24d"), "cool": Color("ff4a0a"), "strength": 1.3, "alpha": 1.0, "seed_v": 0.0})
	var core := _smat("flame", {"hot": Color("ffe9a8"), "cool": Color("ffb040"), "strength": 1.7, "alpha": 1.0, "seed_v": 3.7})
	for k in range(4):
		var card := QuadMesh.new()
		card.size = Vector2(2.0, 3.8)
		var mi := _piece(pivot, card, sheet, Vector3(0.0, 1.9, 0.0))
		mi.rotation_degrees.y = 45.0 * float(k)
	for k in range(2):
		var core_card := QuadMesh.new()
		core_card.size = Vector2(0.7, 2.6)
		var ci := _piece(pivot, core_card, core, Vector3(0.0, 1.3, 0.0))
		ci.rotation_degrees.y = 90.0 * float(k)
	pivot.scale = Vector3(1.0, 0.04, 1.0)
	var ps := root.create_tween()
	ps.tween_property(pivot, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_fade_shader(root, sheet, 1.4, 0.7)
	_fade_shader(root, core, 1.5, 0.6)

	var ne: int = 26
	var em := _cloud(root, _sphere(0.035), _cloud_mat(true), ne)
	var es := PackedVector3Array()
	var ee := PackedVector3Array()
	var ed := PackedFloat32Array()
	var ep := PackedFloat32Array()
	for i in range(ne):
		em.set_instance_color(i, Color("ffb347") * 1.8)
		es.append(Vector3(randf_range(-0.4, 0.4), 0.2, randf_range(-0.4, 0.4)))
		ee.append(es[i] + Vector3(randf_range(-0.3, 0.3), randf_range(2.4, 3.6), randf_range(-0.3, 0.3)))
		ed.append(randf() * 0.5)
		ep.append(randf() * TAU)
	var fn := func(s: float) -> void:
		for i in range(ne):
			var u: float = clampf((s - ed[i]) / 1.3, 0.0, 1.0)
			var on: float = 1.0 if (s > ed[i] and u < 1.0) else 0.0
			var p: Vector3 = es[i].lerp(ee[i], u) + Vector3(sin(u * 6.0 + ep[i]) * 0.12, 0.0, cos(u * 5.0 + ep[i]) * 0.12) * u
			em.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * (1.0 - u * 0.6) * on), p))
	_drive(root, 2.2, fn)
	if lit:
		_light(root, Vector3(0.0, 1.0, 0.0), fire, 5.0, 6.0, 0.9)


## Video 7.8-9.0 s: the body glazes over with ice, a white starburst fires out of it, ice shards blow
## outward and the floor is left covered in frost rubble and mist.
static func _frost_shatter(root: Node3D, victim: Node3D, cam: Camera3D) -> void:
	var ice := Color("8fd8ff")
	var center := Vector3(0.0, 1.0, 0.0)
	_tint_body(root, victim, Color(0.8, 0.95, 1.0), 0.55, 0.8, 0.9)
	var flash := _glow(root, center, Color("d8f4ff"), 1.5, 2.2, cam)
	var fs := root.create_tween()
	fs.tween_property(flash, "scale", Vector3.ONE * 1.2, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_fade_shader(root, flash.material_override as ShaderMaterial, 0.2, 0.7)

	var spike_mat := _mat(Color("e6f8ff") * 1.6, 0.95, false)
	for i in range(14):
		var a: float = float(i) / 14.0 * TAU + randf() * 0.25
		var dir := Vector3(cos(a), randf_range(-0.25, 0.35), sin(a)).normalized()
		var pv := Node3D.new()
		root.add_child(pv)
		pv.transform = Transform3D(Basis.looking_at(dir, Vector3.UP), center)
		var spike := _piece(pv, _cone(0.0, 0.075, 1.8, 6), spike_mat, Vector3(0.0, 0.0, -0.9))
		spike.rotation_degrees.x = -90.0
		pv.scale = Vector3(1.0, 1.0, 0.01)
		var g := root.create_tween()
		g.tween_property(pv, "scale:z", 1.0, 0.2).set_delay(float(i) * 0.012).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		g.tween_property(pv, "scale:z", 0.01, 0.2).set_delay(0.5)

	var ns: int = 22
	var shards := _cloud(root, _cone(0.0, 0.1, 0.42, 3), _cloud_mat(false), ns)
	var sdir := PackedVector3Array()
	var sreach := PackedFloat32Array()
	var slift := PackedFloat32Array()
	var sspin := PackedVector3Array()
	for i in range(ns):
		shards.set_instance_color(i, ice * 1.3)
		var d := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized()
		sdir.append(d)
		sreach.append(randf_range(1.2, 2.6))
		slift.append(randf_range(0.4, 1.2))
		sspin.append(Vector3(randf_range(-6.0, 6.0), randf_range(-6.0, 6.0), randf_range(-6.0, 6.0)))
	var sfn := func(s: float) -> void:
		var u: float = clampf((s - 0.24) / 0.85, 0.0, 1.0)
		var ease_out: float = 1.0 - pow(1.0 - u, 2.0)
		var shrink: float = clampf((u - 0.7) / 0.3, 0.0, 1.0)
		var on: float = 1.0 if s > 0.24 else 0.0
		for i in range(ns):
			var p: Vector3 = center + sdir[i] * (0.25 + sreach[i] * ease_out) + Vector3.UP * (slift[i] * u - 1.6 * u * u)
			p.y = maxf(0.06, p.y)
			var b := Basis.from_euler(sspin[i] * u) * Basis.from_scale(Vector3.ONE * on * (1.0 - shrink))
			shards.set_instance_transform(i, Transform3D(b, p))
	_drive(root, 1.6, sfn)

	var nr: int = 28
	var rubble := _cloud(root, _box(Vector3(0.16, 0.05, 0.12)), _cloud_mat(false), nr)
	var rp := PackedVector3Array()
	var rd := PackedFloat32Array()
	for i in range(nr):
		rubble.set_instance_color(i, Color("e8f8ff") * 1.2)
		var a2: float = randf() * TAU
		rp.append(Vector3(cos(a2) * randf_range(0.5, 2.3), 0.03, sin(a2) * randf_range(0.5, 2.3)))
		rd.append(randf_range(0.55, 0.8))
	var rfn := func(s: float) -> void:
		for i in range(nr):
			var grow: float = clampf((s - rd[i]) / 0.3, 0.0, 1.0)
			var gone: float = clampf((s - 1.6) / 0.5, 0.0, 1.0)
			rubble.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * grow * (1.0 - gone)), rp[i]))
	_drive(root, 2.2, rfn)

	var mist := _glow(root, Vector3(0.0, 0.04, 0.0), Color("b8e8ff"), 2.2, 0.9, cam, true)
	_fade_shader(root, mist.material_override as ShaderMaterial, 1.0, 1.2)


## Video 9.2-10.7 s: a golden flash behind the body, then dozens of gold coins burst out of it in arcs,
## bounce and settle on the floor, then vanish.
static func _gold_coins(root: Node3D, victim: Node3D, cam: Camera3D, lit: bool) -> void:
	var gold := Color("f2c357")
	var dur: float = 2.4
	_tint_body(root, victim, Color(1.0, 0.8, 0.3), 0.65, 0.5, 0.9)
	var flash := _glow(root, Vector3(0.0, 1.0, 0.0), gold, 1.4, 2.2, cam)
	var fl := root.create_tween()
	fl.tween_property(flash, "scale", Vector3.ONE * 1.3, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_fade_shader(root, flash.material_override as ShaderMaterial, 0.25, 0.7)

	var cm := _cyl(0.13, 0.13, 0.025)
	cm.radial_segments = 16
	var n: int = 40
	var coins := _cloud(root, cm, _cloud_mat(false), n)
	var cs := PackedVector3Array()
	var ce := PackedVector3Array()
	var ch := PackedFloat32Array()
	var cd := PackedFloat32Array()
	var cf := PackedFloat32Array()
	var cy := PackedFloat32Array()
	for i in range(n):
		coins.set_instance_color(i, gold * 1.4)
		var start := Vector3(randf_range(-0.15, 0.15), 0.9, randf_range(-0.15, 0.15))
		var dir := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized()
		cs.append(start)
		ce.append(Vector3(start.x + dir.x * randf_range(0.6, 1.7), 0.02, start.z + dir.z * randf_range(0.6, 1.7)))
		ch.append(randf_range(0.6, 1.3))
		cd.append(randf() * 0.12)
		cf.append(randf_range(0.45, 0.7))
		cy.append(randf() * TAU)
	var fn := func(s: float) -> void:
		for i in range(n):
			var u: float = clampf((s - cd[i]) / cf[i], 0.0, 1.0)
			var p: Vector3 = cs[i].lerp(ce[i], u) + Vector3.UP * (ch[i] * 4.0 * u * (1.0 - u))
			var k: float = clampf((s - cd[i] - cf[i]) / 0.15, 0.0, 1.0)
			var tumble := Vector3(TAU * 2.0 * (s - cd[i]), 0.0, 0.0)
			var rot: Vector3 = tumble.lerp(Vector3(0.0, cy[i], 0.0), k)
			var sc: float = 0.0
			if s > cd[i]:
				sc = 1.0 - clampf((s - (dur - 0.5)) / 0.4, 0.0, 1.0)
			coins.set_instance_transform(i, Transform3D(Basis.from_euler(rot) * Basis.from_scale(Vector3.ONE * sc), p))
	_drive(root, dur, fn)
	if lit:
		_light(root, Vector3(0.0, 1.0, 0.0), gold, 3.0, 5.0, 0.8)


## Video 10.7-12.0 s: a red-orange shockwave blooms around the body with a horizontal light streak, a glowing
## red skull pops up in front of the body, pulses, and fades. A red pool spreads on the floor.
static func _skull_nova(root: Node3D, victim: Node3D, cam: Camera3D, lit: bool) -> void:
	var red := Color("ff3b3b")
	_tint_body(root, victim, Color(1.0, 0.25, 0.2), 0.55, 0.7, 0.8)
	var nova := _glow(root, Vector3(0.0, 1.1, 0.0), Color("ff5a3c"), 2.0, 2.0, cam)
	nova.scale = Vector3.ONE * 0.3
	var ns := root.create_tween()
	ns.tween_property(nova, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_fade_shader(root, nova.material_override as ShaderMaterial, 0.9, 1.0)
	var streak := _glow(root, Vector3(0.0, 1.3, 0.0), Color("ffd0c0"), 3.0, 3.0, cam, false, Vector2(1.0, 0.07))
	streak.scale = Vector3(0.2, 1.0, 1.0)
	var st := root.create_tween()
	st.tween_property(streak, "scale:x", 1.0, 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_fade_shader(root, streak.material_override as ShaderMaterial, 0.1, 0.4)

	var skull := _pivot(root, Vector3(0.0, 1.4, 0.0), cam, false)
	skull.scale = Vector3.ONE * 0.01
	var bone := _mat(Color(1.5, 1.25, 1.15), 1.0, false)
	var halo := _mat(Color(2.0, 0.25, 0.2), 0.8, true)
	var dark := _mat(Color(0.05, 0.0, 0.0), 1.0, false)
	_piece(skull, _sphere(0.4), halo, Vector3(0.0, 0.0, 0.15))
	_piece(skull, _sphere(0.36), bone, Vector3(0.0, 0.04, 0.0)).scale = Vector3(1.0, 1.1, 0.9)
	_piece(skull, _box(Vector3(0.34, 0.2, 0.26)), bone, Vector3(0.0, -0.3, 0.0))
	for sx in [-0.14, 0.14]:
		_piece(skull, _sphere(0.1), dark, Vector3(sx, 0.06, -0.3))
	_piece(skull, _box(Vector3(0.06, 0.1, 0.04)), dark, Vector3(0.0, -0.12, -0.31))
	var sk := root.create_tween()
	sk.tween_property(skull, "scale", Vector3.ONE * 1.25, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	sk.tween_property(skull, "scale", Vector3.ONE * 1.4, 0.3)
	sk.tween_property(skull, "scale", Vector3.ONE * 1.1, 0.3)
	sk.tween_property(skull, "scale", Vector3.ZERO, 0.3)

	var pool := _glow(root, Vector3(0.0, 0.04, 0.0), red, 1.8, 1.3, cam, true)
	_fade_shader(root, pool.material_override as ShaderMaterial, 1.0, 0.8)
	if lit:
		_light(root, Vector3(0.0, 1.3, 0.0), red, 4.0, 6.0, 0.8)


## Video 12.5-13.7 s: the body turns into a green hologram that flickers, horizontal glitch bars jump around it
## and green digital cubes rise from the floor.
static func _matrix_glitch(root: Node3D, victim: Node3D, cam: Camera3D) -> void:
	var green := Color("3ddc84")
	_tint_body(root, victim, Color(0.3, 1.0, 0.55), 0.7, 0.5, 0.9)
	var holo := _smat("holo", {"tint": green, "alpha": 0.0})
	_piece(root, _cyl(0.42, 0.42, 1.95), holo, Vector3(0.0, 0.98, 0.0))
	_pulse(root, holo, "shader_parameter/alpha", 0.95, 0.15, 0.7, 0.8)
	var floor_glow := _glow(root, Vector3(0.0, 0.04, 0.0), green, 1.6, 1.3, cam, true)
	_fade_shader(root, floor_glow.material_override as ShaderMaterial, 0.4, 1.4)

	var nb: int = 18
	var bars := _cloud(root, _box(Vector3(1.0, 0.022, 0.02)), _cloud_mat(true), nb)
	for i in range(nb):
		bars.set_instance_color(i, Color(0.8, 2.4, 1.2))
	var bfn := func(s: float) -> void:
		var st: float = floorf(s * 14.0)
		for i in range(nb):
			var fi: float = float(i)
			var on: bool = s > 0.1 and s < 1.9 and _h(fi * 3.1 + st * 0.77) > 0.35
			var side: float = 1.0 if i % 2 == 0 else -1.0
			var bx: float = side * (0.3 + 0.45 * _h(fi * 1.7 + st * 0.31))
			var by: float = 0.1 + 1.8 * _h(fi * 5.3 + st * 0.13)
			var bl: float = 0.5 + 0.9 * _h(fi * 2.9 + st * 0.51)
			var sc := Vector3(bl, 1.0, 1.0) if on else Vector3.ZERO
			bars.set_instance_transform(i, Transform3D(Basis.from_scale(sc), Vector3(bx, by, 0.08)))
	_drive(root, 2.0, bfn)

	var nd: int = 22
	var cubes := _cloud(root, _box(Vector3.ONE * 0.07), _cloud_mat(true), nd)
	var cs := PackedVector3Array()
	var ce := PackedVector3Array()
	var cdl := PackedFloat32Array()
	for i in range(nd):
		cubes.set_instance_color(i, Color(0.5, 2.0, 1.0))
		var a: float = randf() * TAU
		var r: float = randf_range(0.4, 0.85)
		var p0 := Vector3(cos(a) * r, randf_range(0.05, 0.4), sin(a) * r)
		cs.append(p0)
		ce.append(p0 + Vector3(0.0, randf_range(1.6, 2.1), 0.0))
		cdl.append(randf() * 0.6)
	var cfn := func(s: float) -> void:
		for i in range(nd):
			var u: float = clampf((s - cdl[i]) / 1.3, 0.0, 1.0)
			var on: float = 1.0 if (s > cdl[i] and u < 1.0) else 0.0
			cubes.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * (1.0 - u) * on), cs[i].lerp(ce[i], u)))
	_drive(root, 2.0, cfn)


## Video 13.7-15.0 s: a tall golden-white beam drops onto the body, light rays fan out across the floor, gold
## sparks fly off, and the glow fades.
static func _angelic_beam(root: Node3D, victim: Node3D, cam: Camera3D, lit: bool) -> void:
	var gold := Color("ffe08a")
	var white := Color("fff6d6")
	_tint_body(root, victim, Color(1.0, 0.85, 0.5), 0.6, 0.6, 0.9)

	var bmat := _smat("beam", {"core_col": white, "edge_col": gold, "strength": 2.2, "alpha": 1.0})
	var beam := _pivot(root, Vector3.ZERO, cam, true)
	for k in range(2):
		var q := QuadMesh.new()
		q.size = Vector2(2.6, 18.0)
		var mi := _piece(beam, q, bmat, Vector3(0.0, 9.0, 0.0))
		mi.rotation_degrees.y = 90.0 * float(k)
		mi.scale = Vector3(0.05, 1.0, 1.0)
		var bt := root.create_tween()
		bt.tween_property(mi, "scale:x", 1.0, 0.12).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_fade_shader(root, bmat, 0.6, 1.1)

	var flare := _glow(root, Vector3(0.0, 0.04, 0.0), white, 2.3, 2.6, cam, true)
	_fade_shader(root, flare.material_override as ShaderMaterial, 0.2, 0.9)
	var body_glow := _glow(root, Vector3(0.0, 1.0, 0.0), gold, 1.2, 1.4, cam)
	_fade_shader(root, body_glow.material_override as ShaderMaterial, 0.6, 0.9)

	var ray_mat := _mat(Color(1.4, 1.0, 0.5), 1.0, true)
	for i in range(14):
		var a: float = float(i) / 14.0 * TAU + randf() * 0.15
		var d := Vector3(cos(a), randf_range(0.03, 0.22), sin(a)).normalized()
		var rp := Node3D.new()
		root.add_child(rp)
		rp.transform = Transform3D(Basis.looking_at(d, Vector3.UP), Vector3(0.0, 0.45, 0.0))
		_piece(rp, _box(Vector3(0.03, 0.03, 2.6)), ray_mat, Vector3(0.0, 0.0, -1.3))
		rp.scale = Vector3(1.0, 1.0, 0.05)
		var rt := root.create_tween()
		rt.tween_property(rp, "scale:z", 1.0, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_fade(root, ray_mat, 0.6, 0.9)

	var ns: int = 30
	var sparks := _cloud(root, _box(Vector3(0.02, 0.02, 0.22)), _cloud_mat(true), ns)
	var ss := PackedVector3Array()
	var se := PackedVector3Array()
	var sdir := PackedVector3Array()
	var sd := PackedFloat32Array()
	for i in range(ns):
		sparks.set_instance_color(i, Color("ffd66b") * 2.0)
		var d := Vector3(randf_range(-1.0, 1.0), randf_range(0.1, 0.5), randf_range(-1.0, 1.0)).normalized()
		var start := Vector3(0.0, 0.9, 0.0) + d * randf_range(0.2, 0.5)
		sdir.append(d)
		ss.append(start)
		se.append(start + d * randf_range(1.2, 2.6) + Vector3(0.0, -0.6, 0.0))
		sd.append(randf() * 0.12)
	var motes_n: int = 14
	var motes := _cloud(root, _sphere(0.03), _cloud_mat(true), motes_n)
	var mph := PackedFloat32Array()
	var mrad := PackedFloat32Array()
	for i in range(motes_n):
		motes.set_instance_color(i, gold * 2.0)
		mph.append(randf() * TAU)
		mrad.append(randf_range(0.25, 0.6))
	var fn := func(s: float) -> void:
		for i in range(ns):
			var u: float = clampf((s - sd[i]) / 1.2, 0.0, 1.0)
			var on: float = 1.0 if (s > sd[i] and u < 1.0) else 0.0
			var p: Vector3 = ss[i].lerp(se[i], 1.0 - pow(1.0 - u, 2.0))
			var b := Basis.looking_at(sdir[i], Vector3.UP) * Basis.from_scale(Vector3.ONE * (1.0 - u) * on)
			sparks.set_instance_transform(i, Transform3D(b, p))
		for i in range(motes_n):
			var mu: float = clampf(s / 1.6, 0.0, 1.0)
			var ang: float = mph[i] + mu * 1.2
			var mp := Vector3(cos(ang) * mrad[i], 0.25 + 2.6 * mu, sin(ang) * mrad[i])
			var msc: float = (1.0 - mu) * (1.0 if s > 0.0 else 0.0)
			motes.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * msc), mp))
	_drive(root, 2.2, fn)
	if lit:
		_light(root, Vector3(0.0, 1.0, 0.0), gold, 5.0, 6.0, 0.9)
