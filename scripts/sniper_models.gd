class_name SniperModels
extends RefCounted
## Builds each sniper skin as its own rifle. Every skin has its own receiver, barrel, stock, scope and signature
## parts (crystal, coils, ice, vents, orb, crown...) and its own reload prop, so none of them is a recolour of the M24.
## Node names match what WeaponRig and weapon_animations.tres use: GunPivot, Magazine/MagMesh, Pump/BoltMesh,
## Muzzle, FlashQuad, FlashLight and AnimationPlayer. An empty id gives the standard M24, built by GunModels.

const ANIMS: String = "res://animations/weapon_animations.tres"
const FLASH_SHADER: String = "res://shaders/muzzle_flash.gdshader"

## Receiver width, receiver height, receiver length, barrel length, stock length (metres) for each skin.
const SHAPES: Dictionary = {
	"railgun": [0.060, 0.080, 0.32, 0.80, 0.26],
	"bio_crystal": [0.058, 0.080, 0.30, 0.74, 0.28],
	"toxic": [0.064, 0.090, 0.30, 0.70, 0.24],
	"inferno": [0.058, 0.076, 0.28, 0.78, 0.26],
	"frost": [0.078, 0.098, 0.34, 0.76, 0.30],
	"laser": [0.046, 0.062, 0.34, 0.86, 0.24],
	"gauss": [0.056, 0.074, 0.30, 0.90, 0.26],
	"cyber": [0.062, 0.084, 0.30, 0.74, 0.27],
	"void": [0.060, 0.080, 0.29, 0.72, 0.25],
	"solar": [0.060, 0.070, 0.31, 0.92, 0.28],
}


## A complete rifle for this skin, ready for WeaponRig. An empty or unknown id gives the standard M24.
## Uses res://models/sniper_<id>.glb when it is there (made by tools/make_sniper_glb.py), otherwise builds it from code.
static func build(skin_id: String) -> WeaponRig:
	var skin: Dictionary = SniperSkinCatalog.find(skin_id)
	if skin.is_empty() or not SHAPES.has(skin_id):
		return GunModels.build("sniper")
	var sh: Array = SHAPES[skin_id]
	var glow: Color = Color(String(skin["glow"]))
	var body: Color = Color(String(skin["body"]))
	var core: Color = Color(String(skin["flash_core"]))

	var rig := WeaponRig.new()
	rig.name = "Sniper_" + skin_id
	var pivot: Node3D = _from_glb(skin_id)
	if pivot == null:
		pivot = Node3D.new()
		pivot.name = "GunPivot"
		_build_procedural(pivot, skin_id, sh, glow, body)
	rig.add_child(pivot)

	rig.skin_burst = _muzzle(pivot, glow, core, -0.1 - float(sh[3]), String(skin["haze"]))

	var ap := AnimationPlayer.new()
	ap.name = "AnimationPlayer"
	rig.add_child(ap)
	ap.add_animation_library("", load(ANIMS) as AnimationLibrary)
	ap.autoplay = "idle"
	return rig


## The rifle from its .glb file. Returns the GunPivot node, or null when the file is not there.
static func _from_glb(skin_id: String) -> Node3D:
	var path: String = "res://models/sniper_%s.glb" % skin_id
	if not ResourceLoader.exists(path):
		return null
	var inst := (load(path) as PackedScene).instantiate() as Node3D
	var pivot := inst.find_child("GunPivot", true, false) as Node3D
	if pivot == null:
		inst.free()
		return null
	pivot.get_parent().remove_child(pivot)
	inst.free()
	return pivot


## The rifle built from code, used when the skin has no .glb.
static func _build_procedural(pivot: Node3D, skin_id: String, sh: Array, glow: Color, body: Color) -> void:
	var metal: StandardMaterial3D = _mat(body, 0.4, 0.75)
	var dark: StandardMaterial3D = _mat(body.darkened(0.35), 0.6, 0.3)
	var lit: StandardMaterial3D = _glow(glow, 2.2)
	_chassis(pivot, sh, metal, dark)
	_signature(pivot, skin_id, sh, glow, body, lit)
	_scope(pivot, glow, dark)
	_hands(pivot)
	_bolt(pivot, metal)
	_magazine(pivot, skin_id, lit, metal)


static func _chassis(p: Node3D, sh: Array, metal: Material, dark: Material) -> void:
	var w: float = float(sh[0])
	var h: float = float(sh[1])
	var l: float = float(sh[2])
	var bar: float = float(sh[3])
	var stk: float = float(sh[4])
	var rear: float = -0.02 + l * 0.5
	_part(p, "Body", _box(Vector3(w, h, l)), metal, Vector3(0.0, 0.04, -0.02))
	_part(p, "Stock", _box(Vector3(0.05, 0.11, stk)), dark, Vector3(0.0, 0.02, rear + stk * 0.5))
	_part(p, "Cheek", _box(Vector3(0.05, 0.022, 0.12)), dark, Vector3(0.0, 0.082, rear + 0.07))
	_part(p, "Grip", _box(Vector3(0.04, 0.11, 0.05)), dark, Vector3(0.0, -0.05, 0.06))
	_part(p, "Barrel", _cyl(0.013, bar), metal, Vector3(0.0, 0.045, -0.1 - bar * 0.5), Vector3(PI * 0.5, 0.0, 0.0))
	_part(p, "MuzzleBrake", _cyl(0.018, 0.07), dark, Vector3(0.0, 0.045, -0.1 - bar - 0.02), Vector3(PI * 0.5, 0.0, 0.0))


## The part that makes each skin look like its own rifle.
static func _signature(p: Node3D, id: String, sh: Array, glow: Color, body: Color, lit: Material) -> void:
	var w: float = float(sh[0])
	var l: float = float(sh[2])
	var tip: float = -0.1 - float(sh[3])
	var rear: float = -0.02 + l * 0.5
	var dark: StandardMaterial3D = _mat(body.darkened(0.35), 0.6, 0.3)
	match id:
		"railgun":
			for side in [-1.0, 1.0]:
				_part(p, "Coil", _cyl(0.012, 0.22), lit, Vector3(side * 0.04, 0.04, -0.12), Vector3(PI * 0.5, 0.0, 0.0))
				_part(p, "BipodLeg", _box(Vector3(0.008, 0.1, 0.008)), dark, Vector3(side * 0.012, -0.08, tip + 0.3))
			_part(p, "TopRail", _box(Vector3(0.012, 0.012, 0.42)), dark, Vector3(0.0, 0.1, -0.2))
			_part(p, "MuzzleHalo", _ring(0.024), lit, Vector3(0.0, 0.045, tip), Vector3(PI * 0.5, 0.0, 0.0))
		"bio_crystal":
			for i in 5:
				var a: float = float(i) * TAU / 5.0
				_part(p, "Shard", _prism(Vector3(0.016, 0.05, 0.016)), lit, Vector3(cos(a) * 0.03, 0.13 + sin(a) * 0.03, -0.06), Vector3(0.0, 0.0, a))
			for side in [-1.0, 1.0]:
				_part(p, "Vine", _cyl(0.004, 0.25), lit, Vector3(side * (w * 0.5 + 0.004), 0.02, -0.05), Vector3(PI * 0.5, 0.0, side * 0.3))
			_part(p, "StockShard", _prism(Vector3(0.02, 0.06, 0.02)), lit, Vector3(0.02, 0.1, rear + 0.12))
		"toxic":
			_part(p, "Canister", _cyl(0.03, 0.1), lit, Vector3(0.0, -0.06, -0.08))
			for z in [-0.22, -0.34, -0.46]:
				_part(p, "Vent", _cyl(0.02, 0.03), dark, Vector3(0.0, 0.045, z), Vector3(PI * 0.5, 0.0, 0.0))
		"inferno":
			for i in 4:
				_part(p, "Fin", _box(Vector3(0.05, 0.012, 0.02)), lit, Vector3(0.0, 0.06, -0.22 - float(i) * 0.1))
			for side in [-1.0, 1.0]:
				_part(p, "Slit", _box(Vector3(0.004, 0.02, 0.18)), lit, Vector3(side * (w * 0.5 + 0.002), 0.04, -0.05))
		"frost":
			_part(p, "IceShell", _box(Vector3(w * 1.15, float(sh[1]) * 1.1, l * 0.8)), _mat(Color(0.85, 0.95, 1.0), 0.08, 0.1), Vector3(0.0, 0.04, -0.05))
			for i in 4:
				_part(p, "Icicle", _prism(Vector3(0.012, 0.06, 0.012)), lit, Vector3(-0.03 + float(i) * 0.02, -0.02, -0.2 - float(i) * 0.05), Vector3(PI, 0.0, 0.0))
		"laser":
			_part(p, "Emitter", _cyl(0.008, 0.06), lit, Vector3(0.0, 0.1, -0.2), Vector3(PI * 0.5, 0.0, 0.0))
			_part(p, "Beam", _box(Vector3(0.003, 0.003, 0.5)), _glow(glow, 4.0), Vector3(0.0, 0.045, tip - 0.25))
		"gauss":
			for i in 4:
				_part(p, "Coil", _ring(0.02), lit, Vector3(0.0, 0.045, -0.3 - float(i) * 0.12), Vector3(PI * 0.5, 0.0, 0.0))
		"cyber":
			for side in [-1.0, 1.0]:
				_part(p, "Plate", _box(Vector3(0.006, 0.05, 0.18)), lit, Vector3(side * (w * 0.5 + 0.002), 0.0, -0.1), Vector3(0.0, 0.0, side * 0.35))
			_part(p, "Chip", _box(Vector3(0.04, 0.005, 0.1)), lit, Vector3(0.0, -0.006, -0.08))
		"void":
			_part(p, "Orb", _ball(0.026), lit, Vector3(0.0, 0.1, -0.2))
			for i in 2:
				_part(p, "Tendril", _ring(0.03), lit, Vector3(0.0, 0.04, -0.08 - float(i) * 0.16), Vector3(PI * 0.5, 0.0, 0.0))
		"solar":
			var gold: StandardMaterial3D = _glow(Color(1.0, 0.82, 0.3), 1.8)
			_part(p, "GoldRing", _ring(0.02), gold, Vector3(0.0, 0.045, tip + 0.12), Vector3(PI * 0.5, 0.0, 0.0))
			_part(p, "SunCore", _ball(0.02), lit, Vector3(w * 0.5 + 0.005, 0.04, -0.05))
			for i in 6:
				var a: float = float(i) * TAU / 6.0
				_part(p, "Crown", _cyl(0.003, 0.03), gold, Vector3(cos(a) * 0.02, 0.045 + sin(a) * 0.02, tip + 0.02), Vector3(PI * 0.5, 0.0, 0.0))


static func _scope(p: Node3D, glow: Color, dark: Material) -> void:
	var lens: StandardMaterial3D = _glow(glow, 1.6)
	_part(p, "MountFront", _box(Vector3(0.02, 0.028, 0.05)), dark, Vector3(0.0, 0.095, -0.12))
	_part(p, "MountRear", _box(Vector3(0.02, 0.028, 0.05)), dark, Vector3(0.0, 0.095, 0.02))
	_part(p, "Scope", _cyl(0.024, 0.36), dark, Vector3(0.0, 0.13, -0.06), Vector3(PI * 0.5, 0.0, 0.0))
	_part(p, "ScopeFrontLens", _cyl(0.021, 0.012), lens, Vector3(0.0, 0.13, -0.245), Vector3(PI * 0.5, 0.0, 0.0))
	_part(p, "ScopeRearLens", _cyl(0.021, 0.012), lens, Vector3(0.0, 0.13, 0.125), Vector3(PI * 0.5, 0.0, 0.0))
	_part(p, "ScopeTurret", _cyl(0.008, 0.024), dark, Vector3(0.0, 0.158, -0.06))


static func _hands(p: Node3D) -> void:
	var glove: StandardMaterial3D = _mat(Color(0.2, 0.188, 0.165), 0.84, 0.0)
	_part(p, "FrontHand", _box(Vector3(0.064, 0.062, 0.086)), glove, Vector3(0.0, -0.03, -0.42))
	_part(p, "RearHand", _box(Vector3(0.064, 0.062, 0.086)), glove, Vector3(0.0, -0.06, 0.06))


static func _bolt(p: Node3D, metal: Material) -> void:
	var pump := Node3D.new()
	pump.name = "Pump"
	p.add_child(pump)
	_part(pump, "BoltMesh", _box(Vector3(0.05, 0.012, 0.012)), metal, Vector3(0.04, 0.04, -0.1))
	_part(pump, "BoltKnob", _cyl(0.01, 0.03), metal, Vector3(0.07, 0.04, -0.1), Vector3(0.0, 0.0, PI * 0.5))


## The reload prop: a box mag for most skins, a crystal, an ice block or a void core for the others.
static func _magazine(p: Node3D, id: String, lit: Material, metal: Material) -> void:
	var mag := Node3D.new()
	mag.name = "Magazine"
	p.add_child(mag)
	var shape: Mesh = _box(Vector3(0.034, 0.1, 0.05))
	var mat: Material = lit
	match id:
		"bio_crystal":
			shape = _prism(Vector3(0.05, 0.1, 0.04))
		"void":
			shape = _ball(0.032)
		"frost":
			mat = _mat(Color(0.8, 0.94, 1.0), 0.08, 0.1)
	_part(mag, "MagMesh", shape, mat, Vector3(0.0, -0.05, -0.06))


## Muzzle marker, flash quad and light, the haze around the receiver and a burst on every shot.
## Returns the burst, which WeaponRig restarts on each shot.
static func _muzzle(p: Node3D, glow: Color, core: Color, tip: float, haze: String) -> CPUParticles3D:
	var z: float = tip - 0.06
	var mk := Marker3D.new()
	mk.name = "Muzzle"
	mk.position = Vector3(0.0, 0.045, z)
	p.add_child(mk)
	var quad_mat := ShaderMaterial.new()
	quad_mat.shader = load(FLASH_SHADER) as Shader
	quad_mat.set_shader_parameter("core_color", core)
	quad_mat.set_shader_parameter("edge_color", glow)
	var quad_mesh := QuadMesh.new()
	quad_mesh.size = Vector2(0.42, 0.42)
	var quad: MeshInstance3D = _part(p, "FlashQuad", quad_mesh, quad_mat, Vector3(0.0, 0.045, z))
	quad.visible = false
	var light := OmniLight3D.new()
	light.name = "FlashLight"
	light.position = Vector3(0.0, 0.045, z)
	light.light_color = glow.lerp(Color.WHITE, 0.35)
	light.light_energy = 0.0
	light.omni_range = 7.5
	p.add_child(light)
	p.add_child(_haze(haze, glow))
	var burst: CPUParticles3D = _particles(glow, 16, 0.22, 0.006)
	burst.one_shot = true
	burst.explosiveness = 1.0
	burst.direction = Vector3(0.0, 0.0, -1.0)
	burst.spread = 40.0
	burst.initial_velocity_min = 0.8
	burst.initial_velocity_max = 1.6
	burst.emitting = false
	mk.add_child(burst)
	return burst


## A slow haze around the receiver: sparks, smoke, embers, mist or motes, depending on the skin.
static func _haze(kind: String, glow: Color) -> CPUParticles3D:
	var p: CPUParticles3D
	match kind:
		"smoke":
			p = _particles(Color(glow.r, glow.g, glow.b, 0.35), 10, 1.6, 0.02)
			p.direction = Vector3.UP
			p.spread = 25.0
			p.initial_velocity_min = 0.04
			p.initial_velocity_max = 0.1
			p.gravity = Vector3(0.0, 0.03, 0.0)
			p.scale_amount_min = 1.0
			p.scale_amount_max = 2.5
		"embers":
			p = _particles(glow, 12, 0.9, 0.004)
			p.direction = Vector3.UP
			p.spread = 30.0
			p.initial_velocity_min = 0.08
			p.initial_velocity_max = 0.25
			p.gravity = Vector3(0.0, 0.25, 0.0)
		"mist":
			p = _particles(Color(glow.r, glow.g, glow.b, 0.25), 8, 2.0, 0.03)
			p.spread = 180.0
			p.initial_velocity_min = 0.02
			p.initial_velocity_max = 0.06
			p.scale_amount_min = 1.0
			p.scale_amount_max = 2.0
		"motes":
			p = _particles(glow, 10, 1.2, 0.005)
			p.spread = 180.0
			p.initial_velocity_min = 0.02
			p.initial_velocity_max = 0.08
		_:
			p = _particles(glow, 12, 0.3, 0.004)
			p.spread = 180.0
			p.initial_velocity_min = 0.05
			p.initial_velocity_max = 0.25
	p.position = Vector3(0.0, 0.04, -0.05)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.04, 0.06, 0.22)
	return p


static func _part(parent: Node3D, part_name: String, mesh: Mesh, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = part_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


static func _mat(c: Color, rough: float, metal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


static func _glow(c: Color, energy: float) -> StandardMaterial3D:
	var m: StandardMaterial3D = _mat(c, 0.3, 0.0)
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m


static func _box(s: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = s
	return b


static func _cyl(r: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	return c


static func _ball(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	return s


static func _prism(s: Vector3) -> PrismMesh:
	var pr := PrismMesh.new()
	pr.size = s
	return pr


static func _ring(r: float) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = r * 0.7
	t.outer_radius = r
	return t


static func _particles(color: Color, amount: int, life: float, radius: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = maxi(2, roundi(float(amount) * GameManager.fx_scale()))
	p.lifetime = life
	p.local_coords = true
	p.color = color
	p.gravity = Vector3.ZERO
	p.mesh = _dot_mesh(radius)
	return p


static func _dot_mesh(radius: float) -> SphereMesh:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var sm := SphereMesh.new()
	sm.radial_segments = 6
	sm.rings = 3
	sm.radius = radius
	sm.height = radius * 2.0
	sm.material = mat
	return sm
