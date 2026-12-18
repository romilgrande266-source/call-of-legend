class_name SniperKillFx
extends RefCounted
## The M24's kill animation. A bright bolt runs from the muzzle to the spot it hit, a ring spreads over the
## victim when the bolt arrives, and a headshot turns both red. It plays on top of the equipped kill effect
## (KillFx3D), which is still drawn for the same kill. Everything frees itself after LIFE seconds.

const LIFE: float = 0.9
const BOLT_GROW: float = 0.07
const BOLT_HOLD: float = 0.1
const BOLT_FADE: float = 0.35
const RING_TIME: float = 0.45
const RING_SIZE: float = 1.8
const CHEST_Y: float = 1.1
const HEAD_Y: float = 1.55

const SRC_RING: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform vec4 tint : source_color = vec4(1.0, 0.6, 0.15, 1.0);
uniform float progress = 0.0;
uniform float alpha = 0.0;
void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float radius = mix(0.12, 0.98, progress);
	float ring = 1.0 - smoothstep(0.0, 0.06 + 0.04 * (1.0 - progress), abs(r - radius));
	float fade = 1.0 - progress;
	ALBEDO = tint.rgb;
	ALPHA = clamp(ring * fade * alpha, 0.0, 1.0);
}
"""

static var _ring_shader: Shader = null


## Plays the sniper kill at world_pos (the victim's feet). muzzle is where the bolt starts.
## headshot aims the bolt and the ring at the head and colours both red. cam faces the ring toward the player.
static func play(host: Node3D, muzzle: Vector3, world_pos: Vector3, headshot: bool, cam: Camera3D) -> void:
	if not is_instance_valid(host):
		return
	var root := Node3D.new()
	root.name = "SniperKill"
	host.add_child(root)
	root.global_position = world_pos

	var aim_y: float = HEAD_Y if headshot else CHEST_Y
	var aim_local: Vector3 = Vector3(0.0, aim_y, 0.0)
	var from_local: Vector3 = root.to_local(muzzle)
	var bolt_color: Color = Color(1.0, 0.14, 0.1) if headshot else Color(1.0, 0.5, 0.1)

	_bolt(root, from_local, aim_local, bolt_color)
	_ring(root, aim_local, bolt_color, cam)

	var done: Tween = root.create_tween()
	done.tween_interval(LIFE)
	done.tween_callback(root.queue_free)


static func _bolt(root: Node3D, from_local: Vector3, to_local: Vector3, col: Color) -> void:
	var dist: float = from_local.distance_to(to_local)
	if dist < 0.5:
		return
	var dir: Vector3 = (to_local - from_local).normalized()
	var up: Vector3 = Vector3.RIGHT if absf(dir.y) > 0.98 else Vector3.UP
	var pivot := Node3D.new()
	root.add_child(pivot)
	# Pivot sits at the muzzle and points its -Z at the hit, so the bolt grows out along -Z.
	pivot.transform = Transform3D(Basis.looking_at(dir, up), from_local)

	var outer_mat: StandardMaterial3D = _glow_mat(col, 0.95)
	var core_mat: StandardMaterial3D = _glow_mat(col.lightened(0.45), 1.0)
	var outer: MeshInstance3D = _bolt_piece(pivot, 0.022, outer_mat)
	var core: MeshInstance3D = _bolt_piece(pivot, 0.008, core_mat)

	# The bolt's head travels from the muzzle to the hit over BOLT_GROW seconds, then holds and fades.
	var grow := func(s: float) -> void:
		var g: float = clampf(s / BOLT_GROW, 0.0, 1.0)
		var seg: float = dist * g
		for piece in [outer, core]:
			(piece as MeshInstance3D).scale = Vector3(1.0, seg, 1.0)
			(piece as MeshInstance3D).position = Vector3(0.0, 0.0, -seg * 0.5)
	var gt: Tween = root.create_tween()
	gt.tween_method(grow, 0.0, BOLT_GROW, BOLT_GROW)
	var ft: Tween = root.create_tween()
	ft.tween_interval(BOLT_GROW + BOLT_HOLD)
	ft.tween_property(outer_mat, "albedo_color:a", 0.0, BOLT_FADE)
	var ct: Tween = root.create_tween()
	ct.tween_interval(BOLT_GROW + BOLT_HOLD)
	ct.tween_property(core_mat, "albedo_color:a", 0.0, BOLT_FADE)


## A cylinder of height 1 rotated so that scaling its Y stretches it along the pivot's -Z.
static func _bolt_piece(pivot: Node3D, radius: float, mat: Material) -> MeshInstance3D:
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = 1.0
	cyl.radial_segments = 8
	var mi := MeshInstance3D.new()
	mi.mesh = cyl
	mi.material_override = mat
	mi.rotation_degrees.x = 90.0
	mi.scale = Vector3(1.0, 0.0001, 1.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(mi)
	return mi


static func _ring(root: Node3D, aim_local: Vector3, col: Color, cam: Camera3D) -> void:
	if _ring_shader == null:
		_ring_shader = Shader.new()
		_ring_shader.code = SRC_RING
	var mat := ShaderMaterial.new()
	mat.shader = _ring_shader
	mat.set_shader_parameter("tint", col)
	mat.set_shader_parameter("progress", 0.0)
	mat.set_shader_parameter("alpha", 0.0)

	var q := QuadMesh.new()
	q.size = Vector2(RING_SIZE, RING_SIZE)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = aim_local
	root.add_child(mi)
	_face(mi, cam)

	# The ring appears the moment the bolt lands, then spreads and fades.
	var at: Tween = root.create_tween()
	at.tween_interval(BOLT_GROW)
	at.tween_property(mat, "shader_parameter/alpha", 1.0, 0.02)
	var pt: Tween = root.create_tween()
	pt.tween_interval(BOLT_GROW)
	pt.tween_property(mat, "shader_parameter/progress", 1.0, RING_TIME)


static func _face(node: Node3D, cam: Camera3D) -> void:
	if not is_instance_valid(cam) or not node.is_inside_tree():
		return
	var here: Vector3 = node.global_position
	var target: Vector3 = cam.global_position
	if target.distance_to(here) < 0.05:
		return
	var up: Vector3 = Vector3.UP
	if absf((target - here).normalized().y) > 0.98:
		up = Vector3.FORWARD
	node.look_at(target, up)


## Normal alpha blending, not additive: additive light vanishes on the bright scope and sky.
static func _glow_mat(col: Color, alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(col.r, col.g, col.b, alpha)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m
