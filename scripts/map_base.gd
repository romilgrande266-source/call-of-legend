class_name MapBuilderBase
extends Node3D
## Shared mobile-optimized arena builder using real res://assets/materials/*.tres.

var player_spawns: Array[Vector3] = []
var enemy_spawns: Array[Vector3] = []
var waypoints: Array[Vector3] = []
var radar_pivot: Node3D = null

func load_mat(path: String, fallback_hex: String = "888888") -> Material:
	if ResourceLoader.exists(path):
		var r: Resource = load(path)
		if r is Material:
			return r as Material
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(fallback_hex)
	m.roughness = 0.85
	return m

func _setup_lighting(sun_color: Color, sun_energy: float, sky_top: Color, sky_horizon: Color, fog_col: Color, fog_density: float) -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = sky_top
	sky_mat.sky_horizon_color = sky_horizon
	sky_mat.ground_horizon_color = fog_col
	sky_mat.ground_bottom_color = fog_col.darkened(0.35)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.fog_enabled = true
	env.fog_light_color = fog_col
	env.fog_density = fog_density
	if GameManager.glow_on():
		env.glow_enabled = true
		env.glow_intensity = 0.3
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.light_color = sun_color
	sun.light_energy = sun_energy
	sun.shadow_enabled = GameManager.enable_shadows and not GameManager.low_graphics
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.rotation_degrees = Vector3(-48, 42, 0)
	add_child(sun)

func add_box(x: float, y_bottom: float, z: float, w: float, h: float, d: float, mat: Material, kind: String = "cover", collide: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(w, h, d)
	mi.mesh = bm
	mi.material_override = mat
	mi.position = Vector3(x, y_bottom + h * 0.5, z)
	if collide:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.collision_mask = 0
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(w, h, d)
		cs.shape = bs
		sb.add_child(cs)
		mi.add_child(sb)
	add_child(mi)
	if kind != "":
		GameManager.minimap_rects.append({"x": x, "z": z, "w": w, "d": d, "kind": kind})
	return mi

func add_ramp(x: float, z_north: float, w: float, length: float, height: float, mat: Material) -> void:
	var angle: float = atan2(height, length)
	var hyp: float = sqrt(length * length + height * height)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(w, 0.24, hyp)
	mi.mesh = bm
	mi.material_override = mat
	mi.position = Vector3(x, height * 0.5 - 0.08, z_north + length * 0.5)
	mi.rotation.x = angle
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(w, 0.24, hyp)
	cs.shape = bs
	sb.add_child(cs)
	mi.add_child(sb)
	add_child(mi)
	GameManager.minimap_rects.append({"x": x, "z": z_north + length * 0.5, "w": w, "d": length, "kind": "deck"})

func spawn_match_entities() -> void:
	var p_scene: PackedScene = load("res://scenes/player_mobile.tscn") as PackedScene
	var player: PlayerMobile = p_scene.instantiate() as PlayerMobile
	# Room and online matches have no bots, so players can use every spot on the map. Bot matches use the player spawns.
	var spots: Array[Vector3] = []
	spots.assign(player_spawns)
	if LanNet.net_match:
		spots.append_array(enemy_spawns)
	player.spawn_points = spots
	add_child(player)
	if LanNet.net_match:
		var start: Dictionary = LanNet.start_spot(spots)
		player.global_position = start["position"] as Vector3
		player.rotation = Vector3(0.0, float(start["yaw"]), 0.0)
	else:
		player.global_position = player_spawns[0]

	var e_scene: PackedScene = load("res://scenes/enemy_soldier.tscn") as PackedScene
	for i in range(GameManager.bot_count):
		var bot: EnemyAI = e_scene.instantiate() as EnemyAI
		bot.bot_id = i
		bot.waypoints = waypoints
		bot.spawn_points = enemy_spawns
		bot.waypoint_idx = i % maxi(1, waypoints.size())
		bot.smart = GameManager.duel_mode
		add_child(bot)
		bot.global_position = enemy_spawns[i % enemy_spawns.size()]

	var hud_scene: PackedScene = load("res://scenes/mobile_hud.tscn") as PackedScene
	add_child(hud_scene.instantiate())

	var tc_scene: PackedScene = load("res://scenes/touch_controls.tscn") as PackedScene
	var tc_layer := CanvasLayer.new()
	tc_layer.layer = 5
	tc_layer.add_child(tc_scene.instantiate())
	add_child(tc_layer)
	LanNet.enter_match(self)


func _exit_tree() -> void:
	LanNet.leave_match(self)
