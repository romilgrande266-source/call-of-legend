class_name GunModels
extends RefCounted
## Builds the four loadout guns (M4A1, MP7, M870, M24) from the .glb models in res://models/. Each rig has the node
## names that WeaponRig and weapon_animations.tres expect (GunPivot, Magazine, Pump, Muzzle, FlashQuad, FlashLight,
## RearHand, FrontHand, AnimationPlayer), so the same reload, fire, pump, equip and idle clips play on every gun.
## The models point their muzzle along +Z, so each model is turned 180 degrees about Y to face Godot's -Z.
## If a model file is missing, the old weapon_*.tscn scene is used instead.

const ANIMS: String = "res://animations/weapon_animations.tres"
const FLASH_SHADER: String = "res://shaders/muzzle_flash.gdshader"
## How much light an optic lens lets through (0 is none, 1 is solid).
const GLASS_ALPHA: float = 0.22

## Positions are in each model's own space (metres), before the turn. origin is the receiver centre, the point the
## gun rotates about for recoil and reload. rear_hand and front_hand are where the trigger hand and the support hand
## sit; FpArms and the remote figure match their arms to them. movers maps a node name in the model to the animated
## node it drives: each one hangs from an empty node at the pivot, which is what the clips move. hand_on_slide puts the
## support hand on the moving forend. box_mag draws a reload magazine for a model that has none.
## glass lists material names that are optic lenses: they stay see-through, so they do not hide the view.
## aim_fade lists material names that thin out while aiming, so they do not hide the sights.
## arms_fade: the first-person arms fade out while aiming, so a hand does not cover the sights (the shotgun).
## sight: the front sight. The gun is held so this point sits on the crosshair when aimed ("perfect aim").
## A skin can replace the model and fit (turn, muzzle, sight, hands) with ShotgunSkinCatalog.fit_of.
const GUNS: Dictionary = {
	"m4a1": {
		"file": "res://models/m4a1.glb",
		"origin": Vector3(0.0, 0.23, 0.0),
		"muzzle": Vector3(0.0, 0.229, 0.47),
		"rear_hand": Vector3(0.0, 0.14, -0.07),
		"front_hand": Vector3(0.0, 0.20, 0.25),
		"movers": {"Magazine": "Magazine"},
		"glass": ["Lens"],
		"flash_size": 0.3,
	},
	"mp7": {
		"file": "res://models/mp7.glb",
		"origin": Vector3(0.0, 0.166, 0.0),
		"muzzle": Vector3(0.0, 0.18, 0.359),
		"rear_hand": Vector3(0.0, 0.10, -0.05),
		"front_hand": Vector3(0.0, 0.16, 0.25),
		"movers": {"Magazine": "Magazine"},
		"glass": ["Lens"],
		"flash_size": 0.3,
	},
	"m870": {
		"file": "res://models/m870.glb",
		"origin": Vector3(0.0, 0.115, 0.0),
		"muzzle": Vector3(0.0, 0.12, 0.52),
		"rear_hand": Vector3(0.0, 0.10, -0.20),
		"front_hand": Vector3(0.0, 0.095, 0.21),
		"sight": Vector3(0.0, 0.150, 0.512),
		"movers": {"Pump": "Pump"},
		"hand_on_slide": true,
		"aim_fade": ["Walnut", "Rubber"],
		"arms_fade": true,
		"flash_size": 0.42,
	},
	"sniper": {
		"file": "res://models/m24.glb",
		"origin": Vector3(0.0, 0.16, 0.0),
		"muzzle": Vector3(0.0, 0.189, 0.687),
		"rear_hand": Vector3(0.0, 0.045, -0.18),
		"front_hand": Vector3(0.0, 0.09, 0.12),
		"movers": {"Bolt": "Pump"},
		"box_mag": Vector3(0.0, 0.075, -0.05),
		"flash_size": 0.42,
	},
}


## The rig for a loadout gun: built from its model when the model is there, otherwise the old scene.
## skin_id puts a shop skin on the M870 (ShotgunSkinCatalog); "" is the standard gun.
static func build(wid: String, skin_id: String = "") -> WeaponRig:
	var rig: WeaponRig = _build_from_model(wid, skin_id)
	if rig != null:
		return rig
	var specs: Dictionary = WeaponData.get_all()
	var ps: PackedScene = load(String((specs[wid] as Dictionary)["scene"])) as PackedScene
	return ps.instantiate() as WeaponRig


static func _build_from_model(wid: String, skin_id: String = "") -> WeaponRig:
	if not GUNS.has(wid):
		return null
	var g: Dictionary = (GUNS[wid] as Dictionary).duplicate()
	# A skin on this gun brings its own model and fit. A skin whose model is missing shows the standard gun.
	if skin_id != "" and wid == "m870":
		var fit: Dictionary = ShotgunSkinCatalog.fit_of(skin_id)
		if not fit.is_empty() and ResourceLoader.exists(String(fit["file"])):
			g.merge(fit, true)
	var path: String = String(g["file"])
	if not ResourceLoader.exists(path):
		return null
	var inst := (load(path) as PackedScene).instantiate() as Node3D
	if inst == null:
		return null

	# The model's turn onto the rig: a skin's own fit, or the standard one (180 degrees about Y, origin at the receiver).
	var turn: Transform3D = _stock_turn(g)
	if g.has("turn"):
		turn = g["turn"] as Transform3D

	var rig := WeaponRig.new()
	rig.arms_fade_on_aim = bool(g.get("arms_fade", false))
	if g.has("sight"):
		rig.sight_point = turn * (g["sight"] as Vector3)
		rig.has_sight = true
	rig.name = "Gun_" + wid
	var pivot := Node3D.new()
	pivot.name = "GunPivot"
	rig.add_child(pivot)

	# Moving parts: take each one out of the model and hang it from its animated node, keeping its place in the model.
	var movers: Dictionary = g["movers"] as Dictionary
	for glb_name in movers.keys():
		var part := inst.find_child(String(glb_name), true, false) as Node3D
		if part == null:
			continue
		var target: String = String(movers[glb_name])
		var xf: Transform3D = _local_to(inst, part)
		part.get_parent().remove_child(part)
		part.name = target + "Mesh"
		part.transform = turn * xf
		_group(pivot, target).add_child(part)

	# The rest of the model stays put, turned to face forward.
	inst.name = "Body"
	inst.transform = turn
	pivot.add_child(inst)

	# The animated nodes always exist, so no clip points at a missing node.
	var mag: Node3D = _group(pivot, "Magazine")
	var pump_hub: Node3D = _group(pivot, "Pump")
	if g.has("box_mag"):
		var box := MeshInstance3D.new()
		box.name = "MagMesh"
		var bm := BoxMesh.new()
		bm.size = Vector3(0.034, 0.1, 0.05)
		box.mesh = bm
		box.material_override = _poly_material()
		box.position = turn * (g["box_mag"] as Vector3)
		mag.add_child(box)

	# Muzzle, muzzle flash and light, at the barrel tip.
	var muzzle_pos: Vector3 = turn * (g["muzzle"] as Vector3)
	var muzzle := Marker3D.new()
	muzzle.name = "Muzzle"
	muzzle.position = muzzle_pos
	pivot.add_child(muzzle)

	var flash_size: float = float(g["flash_size"])
	var quad := MeshInstance3D.new()
	quad.name = "FlashQuad"
	var qm := QuadMesh.new()
	qm.size = Vector2(flash_size, flash_size)
	quad.mesh = qm
	var flash_mat := ShaderMaterial.new()
	flash_mat.shader = load(FLASH_SHADER) as Shader
	var skin_fx: Dictionary = ShotgunSkinCatalog.find(skin_id) if wid == "m870" else {}
	if not skin_fx.is_empty():
		flash_mat.set_shader_parameter("core_color", Color(String(skin_fx["flash_core"])))
		flash_mat.set_shader_parameter("edge_color", Color(String(skin_fx["glow"])))
	quad.material_override = flash_mat
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	quad.position = muzzle_pos
	quad.visible = false
	pivot.add_child(quad)

	var light := OmniLight3D.new()
	light.name = "FlashLight"
	light.position = muzzle_pos
	light.light_color = Color(1.0, 0.72, 0.36, 1.0)
	light.light_energy = 0.0
	light.omni_range = 7.5
	pivot.add_child(light)

	# A skin with fire: a burst of sparks at the muzzle on every shot, and a slow ember haze around the gun.
	if not skin_fx.is_empty():
		rig.skin_burst = _fire_burst(pivot, muzzle_pos, Color(String(skin_fx["glow"])), Color(String(skin_fx["flash_core"])))

	# Grip markers for the arms. The support hand goes on the forend when the forend moves.
	var rear := Marker3D.new()
	rear.name = "RearHand"
	rear.position = turn * (g["rear_hand"] as Vector3)
	pivot.add_child(rear)

	var front := Marker3D.new()
	front.name = "FrontHand"
	front.position = turn * (g["front_hand"] as Vector3)
	var front_parent: Node3D = pivot
	if bool(g.get("hand_on_slide", false)):
		front_parent = pump_hub
	front_parent.add_child(front)

	var ap := AnimationPlayer.new()
	ap.name = "AnimationPlayer"
	rig.add_child(ap)
	ap.add_animation_library("", load(ANIMS) as AnimationLibrary)
	ap.autoplay = "idle"

	_style_surfaces(rig, g)
	return rig


## A fire burst at the muzzle, restarted on every shot (WeaponRig.trigger_fire), with embers drifting around the gun.
static func _fire_burst(pivot: Node3D, at: Vector3, glow: Color, core: Color) -> CPUParticles3D:
	var burst: CPUParticles3D = SniperModels._particles(glow.lerp(core, 0.3), 18, 0.25, 0.007)
	burst.one_shot = true
	burst.explosiveness = 1.0
	burst.direction = Vector3(0.0, 0.0, -1.0)
	burst.spread = 35.0
	burst.initial_velocity_min = 0.9
	burst.initial_velocity_max = 1.8
	var mk := Marker3D.new()
	mk.name = "FireBurst"
	mk.position = at
	pivot.add_child(mk)
	mk.add_child(burst)
	pivot.add_child(SniperModels._haze("embers", glow))
	return burst


## The standard turn for a model: 180 degrees about Y (x and z flip), with the origin moved to the receiver centre.
static func _stock_turn(g: Dictionary) -> Transform3D:
	var origin: Vector3 = g["origin"] as Vector3
	return Transform3D(Basis(Vector3.UP, PI), Vector3(origin.x, -origin.y, origin.z))


## Applies the glass and aim_fade lists to the surfaces of the finished rig.
static func _style_surfaces(rig: WeaponRig, g: Dictionary) -> void:
	var glass: Array = g.get("glass", []) as Array
	var fade: Array = g.get("aim_fade", []) as Array
	if glass.is_empty() and fade.is_empty():
		return
	for mi in _meshes(rig):
		if mi.mesh == null:
			continue
		for s in range(mi.mesh.get_surface_count()):
			var base: StandardMaterial3D = mi.mesh.surface_get_material(s) as StandardMaterial3D
			if base == null:
				continue
			if glass.has(base.resource_name):
				mi.set_surface_override_material(s, _see_through(base, GLASS_ALPHA))
			elif fade.has(base.resource_name):
				rig.add_aim_fade(mi, s, _see_through(base, 1.0))


## Every mesh under a node, however deep.
static func _meshes(root: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			out.append(n as MeshInstance3D)
		for c in n.get_children():
			stack.append(c)
	return out


## A copy of a surface's material that lets light through at the given alpha.
static func _see_through(base: StandardMaterial3D, alpha: float) -> StandardMaterial3D:
	var m: StandardMaterial3D = base.duplicate() as StandardMaterial3D
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var c: Color = m.albedo_color
	c.a = alpha
	m.albedo_color = c
	return m


## The empty node a moving part hangs from, at the pivot. Made once and reused.
static func _group(pivot: Node3D, group_name: String) -> Node3D:
	var found: Node = pivot.get_node_or_null(group_name)
	if found is Node3D:
		return found as Node3D
	var grp := Node3D.new()
	grp.name = group_name
	pivot.add_child(grp)
	return grp


## Transform of node relative to root, from the local transforms on the way up. Uses no scene-tree lookups,
## so it works before the rig is in the tree.
static func _local_to(root: Node3D, node: Node3D) -> Transform3D:
	var t: Transform3D = Transform3D.IDENTITY
	var n: Node3D = node
	while n != null and n != root:
		t = n.transform * t
		n = n.get_parent() as Node3D
	return t


## Dark polymer, the same as the magazine on the other guns.
static func _poly_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.102, 0.11, 0.122, 1.0)
	m.roughness = 0.68
	m.metallic = 0.22
	return m
