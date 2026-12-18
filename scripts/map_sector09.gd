extends "res://scripts/map_base.gd"
## SECTOR 09 — Sunlit desert-industrial 3-lane shipping compound (Mobile).

func _ready() -> void:
	GameManager.reset_match()
	GameManager.arena_half = 32.0

	_setup_lighting(Color("ffe1b0"), 2.0, Color("3a6289"), Color("e0c9a2"), Color("cbb391"), 0.0068)

	var desert: Material = load_mat("res://assets/materials/mat_desert.tres", "b79c77")
	var asphalt: Material = load_mat("res://assets/materials/mat_asphalt.tres", "4f4c47")
	var concrete: Material = load_mat("res://assets/materials/mat_concrete.tres", "a2988a")
	var concrete_d: Material = load_mat("res://assets/materials/mat_concrete_dark.tres", "77716a")
	var crate: Material = load_mat("res://assets/materials/mat_crate.tres", "8b6d47")
	var sandbag: Material = load_mat("res://assets/materials/mat_sandbag.tres", "a38d68")
	var hazard: Material = load_mat("res://assets/materials/mat_hazard.tres", "d49a24")
	var steel: Material = load_mat("res://assets/materials/mat_steel.tres", "3b4046")
	var c_olive: Material = load_mat("res://assets/materials/mat_container_olive.tres", "4e5942")
	var c_rust: Material = load_mat("res://assets/materials/mat_container_rust.tres", "7c3b2c")
	var c_navy: Material = load_mat("res://assets/materials/mat_container_navy.tres", "34495e")
	var c_tan: Material = load_mat("res://assets/materials/mat_container_tan.tres", "9a825d")

	add_box(0, -0.5, 0, 220, 0.46, 220, desert, "", true)
	add_box(0, -0.2, 0, 64, 0.2, 64, asphalt, "", true)

	add_box(0, 0, -32, 65.2, 5.2, 1.2, concrete, "wall")
	add_box(0, 0, 32, 65.2, 5.2, 1.2, concrete, "wall")
	add_box(-32, 0, 0, 1.2, 5.2, 64, concrete, "wall")
	add_box(32, 0, 0, 1.2, 5.2, 64, concrete, "wall")

	add_box(-3.6, 0, -3.2, 3.2, 1.35, 0.8, concrete, "cover")
	add_box(3.6, 0, -3.2, 3.2, 1.35, 0.8, concrete, "cover")
	add_box(-3.6, 0, 3.2, 3.2, 1.35, 0.8, concrete, "cover")
	add_box(3.6, 0, 3.2, 3.2, 1.35, 0.8, concrete, "cover")
	add_box(0, 0, 0, 2.6, 3.6, 2.6, concrete_d, "cover")
	add_box(0, 0, 0, 2.75, 0.38, 2.75, hazard, "", false)
	add_box(0, 3.6, 0, 0.35, 5.0, 0.35, steel, "", false)

	radar_pivot = Node3D.new()
	radar_pivot.position = Vector3(0, 8.6, 0)
	var dish := MeshInstance3D.new()
	var db := BoxMesh.new()
	db.size = Vector3(3.8, 0.9, 0.28)
	dish.mesh = db
	dish.material_override = steel
	radar_pivot.add_child(dish)
	add_child(radar_pivot)

	add_box(0, 0, -13.5, 6.4, 2.6, 1.1, concrete, "wall")
	add_box(0, 0, 13.5, 6.4, 2.6, 1.1, concrete, "wall")
	add_box(-1.8, 0, -12.1, 1.4, 1.4, 1.4, crate, "cover")
	add_box(1.8, 0, 12.1, 1.4, 1.4, 1.4, crate, "cover")

	add_box(-18, 0, -16, 3.2, 3.0, 9.2, c_rust, "container")
	add_box(-18, 3.0, -16, 3.1, 2.9, 9.0, c_tan, "")
	add_box(-12, 0, -7, 8.8, 3.0, 3.2, c_olive, "container")
	add_box(-21.05, 0, 1.5, 0.24, 3.0, 9.0, c_navy, "container")
	add_box(-17.95, 0, 1.5, 0.24, 3.0, 9.0, c_navy, "container")
	add_box(-19.5, 2.85, 1.5, 3.3, 0.22, 9.0, c_navy, "")
	add_box(-12, 0, 10, 8.6, 3.0, 3.2, c_rust, "container")
	add_box(-21, 0, 17, 3.2, 3.0, 8.6, c_olive, "container")
	add_box(-11, 0, 20, 1.6, 1.6, 1.6, crate, "cover")
	add_box(-9.2, 0, 20, 1.6, 1.6, 1.6, crate, "cover")

	add_box(20, 2.55, -8, 9.0, 0.25, 11.0, concrete_d, "deck")
	for px in [16.0, 24.0]:
		for pz in [-13.0, -3.0]:
			add_box(px, 0, pz, 0.7, 2.55, 0.7, steel, "")
	add_box(15.75, 2.8, -8, 0.4, 1.05, 10.6, concrete, "")
	add_box(20, 2.8, -13.25, 8.8, 1.05, 0.4, concrete, "")
	add_ramp(21.5, -2.5, 3.4, 7.0, 2.8, concrete)

	add_box(12.5, 0, 12, 3.2, 3.0, 8.6, c_tan, "container")
	add_box(20.5, 0, 17.5, 8.4, 3.0, 3.2, c_navy, "container")
	add_box(11, 0, -2.5, 4.4, 1.2, 0.95, sandbag, "cover")
	add_box(11, 0, 3.5, 4.4, 1.2, 0.95, sandbag, "cover")
	add_box(12.5, 0, -18.5, 4.6, 1.2, 0.95, sandbag, "cover")
	add_box(-11.5, 0, -18.5, 4.6, 1.2, 0.95, sandbag, "cover")

	add_box(-6.5, 0, 23.5, 4.5, 2.2, 0.9, concrete, "wall")
	add_box(6.5, 0, 23.5, 4.5, 2.2, 0.9, concrete, "wall")
	add_box(-6.5, 0, -23.5, 4.5, 2.2, 0.9, concrete, "wall")
	add_box(6.5, 0, -23.5, 4.5, 2.2, 0.9, concrete, "wall")

	player_spawns = [Vector3(0, 0.2, 27.2), Vector3(-12, 0.2, 26.5), Vector3(12, 0.2, 26.5)]
	enemy_spawns = [
		Vector3(0, 0.2, -27.2), Vector3(-14, 0.2, -26.5), Vector3(14, 0.2, -26.5),
		Vector3(-25, 0.2, -10), Vector3(26, 0.2, 8), Vector3(-25, 0.2, 12),
		Vector3(8, 0.2, -20), Vector3(-8, 0.2, -20)
	]
	waypoints = [
		Vector3(0, 0, -8), Vector3(0, 0, 8), Vector3(-8, 0, 0), Vector3(8, 0, 0),
		Vector3(-15, 0, -13), Vector3(-19.5, 0, 1.5), Vector3(-15, 0, 14),
		Vector3(-7, 0, 16), Vector3(7, 0, 16), Vector3(16, 0, 8),
		Vector3(13, 0, -9), Vector3(8, 0, -17), Vector3(-8, 0, -17)
	]
	spawn_match_entities()

func _process(delta: float) -> void:
	if radar_pivot:
		radar_pivot.rotate_y(delta * 0.7)
