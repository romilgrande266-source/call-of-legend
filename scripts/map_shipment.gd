extends "res://scripts/map_base.gd"
## SHIPMENT MOBILE — Ultra-fast 4-corner container dockyard (18m half-size).

func _ready() -> void:
	GameManager.reset_match()
	GameManager.arena_half = 18.0

	_setup_lighting(Color("ffdfb4"), 2.0, Color("3c6e91"), Color("d7c29e"), Color("c2ab8a"), 0.009)

	var asphalt: Material = load_mat("res://assets/materials/mat_asphalt.tres", "4f4c47")
	var concrete: Material = load_mat("res://assets/materials/mat_concrete.tres", "9e9588")
	var crate: Material = load_mat("res://assets/materials/mat_crate.tres", "8b6d47")
	var c_olive: Material = load_mat("res://assets/materials/mat_container_olive.tres", "4e5942")
	var c_rust: Material = load_mat("res://assets/materials/mat_container_rust.tres", "7c3b2c")
	var c_navy: Material = load_mat("res://assets/materials/mat_container_navy.tres", "34495e")
	var c_tan: Material = load_mat("res://assets/materials/mat_container_tan.tres", "9a825d")

	add_box(0, -0.2, 0, 36, 0.2, 36, asphalt, "", true)
	add_box(0, 0, -18, 37.2, 4.8, 1.2, concrete, "wall")
	add_box(0, 0, 18, 37.2, 4.8, 1.2, concrete, "wall")
	add_box(-18, 0, 0, 1.2, 4.8, 36, concrete, "wall")
	add_box(18, 0, 0, 1.2, 4.8, 36, concrete, "wall")

	# 4 cross-lane shipping containers around center
	add_box(-7.5, 0, -7.5, 8.2, 3.0, 3.0, c_rust, "container")
	add_box(7.5, 0, -7.5, 3.0, 3.0, 8.2, c_navy, "container")
	add_box(7.5, 0, 7.5, 8.2, 3.0, 3.0, c_olive, "container")
	add_box(-7.5, 0, 7.5, 3.0, 3.0, 8.2, c_tan, "container")

	# Center crate stack
	add_box(0, 0, 0, 2.2, 1.4, 2.2, crate, "cover")
	add_box(0, 1.4, 0, 1.4, 1.2, 1.4, crate, "")

	# Corner cover crates
	for sx in [-13.5, 13.5]:
		for sz in [-13.5, 13.5]:
			add_box(sx, 0, sz, 1.8, 1.5, 1.8, crate, "cover")

	player_spawns = [Vector3(0, 0.2, 14.8), Vector3(-14.5, 0.2, 10.0), Vector3(14.5, 0.2, 10.0)]
	enemy_spawns = [
		Vector3(0, 0.2, -14.8), Vector3(-14.5, 0.2, -10.0), Vector3(14.5, 0.2, -10.0),
		Vector3(-14.5, 0.2, 0.0), Vector3(14.5, 0.2, 0.0), Vector3(0, 0.2, -11.0)
	]
	waypoints = [
		Vector3(0, 0, -5), Vector3(0, 0, 5), Vector3(-5, 0, 0), Vector3(5, 0, 0),
		Vector3(-12, 0, -4), Vector3(12, 0, -4), Vector3(-12, 0, 4), Vector3(12, 0, 4)
	]
	spawn_match_entities()
