class_name VfxManager
extends RefCounted
## Lightweight mobile-friendly VFX for bullet tracers, impacts, and explosions.

static func spawn_tracer(parent: Node, from: Vector3, to: Vector3, col: Color) -> void:
	var dist: float = from.distance_to(to)
	if dist < 0.8 or not is_instance_valid(parent):
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.028, 0.028, dist)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.mesh = bm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = from.lerp(to, 0.5)
	var dir: Vector3 = (to - from).normalized()
	var up_vec: Vector3 = Vector3.FORWARD if absf(dir.y) > 0.98 else Vector3.UP
	mi.look_at(to, up_vec)
	var tw: Tween = mi.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.06)
	tw.tween_callback(mi.queue_free)

static func spawn_impact(parent: Node, pos: Vector3, col: Color, count: int) -> void:
	if not is_instance_valid(parent):
		return
	var n: int = maxi(1, roundi(float(count) * GameManager.fx_scale()))
	for i in range(n):
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.06
		sm.height = 0.12
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = col
		mi.mesh = sm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		mi.global_position = pos
		var target: Vector3 = pos + Vector3(randf_range(-0.9, 0.9), randf_range(0.2, 1.1), randf_range(-0.9, 0.9))
		var tw: Tween = mi.create_tween()
		tw.set_parallel(true)
		tw.tween_property(mi, "global_position", target, 0.22)
		tw.tween_property(mi, "scale", Vector3.ZERO, 0.22)
		tw.chain().tween_callback(mi.queue_free)

static func trigger_explosion(parent: Node, center: Vector3, radius: float, max_damage: float, label: String, visual_only: bool = false) -> void:
	if not is_instance_valid(parent):
		return
	AudioManager.play_sfx_3d("explosion", center, parent, 4.0)

	var fire := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.8
	sm.height = 1.6
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.62, 0.18, 0.95)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fire.mesh = sm
	fire.material_override = mat
	fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(fire)
	fire.global_position = center
	var tw: Tween = fire.create_tween()
	tw.set_parallel(true)
	tw.tween_property(fire, "scale", Vector3.ONE * (radius * 0.65), 0.28)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.36)
	tw.chain().tween_callback(fire.queue_free)

	# Visual only: another phone dealt this blast's damage, so this copy only shows it.
	if visual_only:
		return

	for e in GameManager.enemies:
		if is_instance_valid(e) and String(e.get("state")) != "dead":
			var d: float = (e.global_position + Vector3(0, 1.0, 0)).distance_to(center)
			if d < radius:
				e.call("take_damage", max_damage * (1.0 - (d / radius) * 0.72), false, label)

	# Other phones' players inside the blast take their own damage.
	LanNet.explosion_hits(center, radius, max_damage, label)

	var p: Node3D = GameManager.player_ref
	if is_instance_valid(p):
		var dp: float = p.global_position.distance_to(center)
		if dp < radius:
			# Only the phone that threw the grenade reaches this line (remote copies are visual_only), so it is a self-hit.
			p.call("take_damage", max_damage * 0.68 * (1.0 - (dp / radius) * 0.75), center, "YOU", label)
		p.set("screen_shake", minf(0.65, float(p.get("screen_shake")) + maxf(0.0, 1.0 - dp / 28.0) * 0.45))
