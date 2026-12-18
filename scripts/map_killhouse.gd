extends "res://scripts/map_base.gd"
## KILLHOUSE — Compact CQB plywood shoot-house (Mobile).

func _ready() -> void:
	GameManager.reset_match()
	GameManager.arena_half = 22.0

	_setup_lighting(Color("fff0d4"), 1.85, Color("4d5f70"), Color("b8b5ad"), Color("a6a29a"), 0.008)

	var floor_mat: Material = load_mat("res://assets/materials/mat_concrete_dark.tres", "5b5e61")
	var wall_mat: Material = load_mat("res://assets/materials/mat_concrete.tres", "6f7378")
	var wood: Material = load_mat("res://assets/materials/mat_crate.tres", "a37e50")
	var steel: Material = load_mat("res://assets/materials/mat_steel.tres", "383d42")
	var hazard: Material = load_mat("res://assets/materials/mat_hazard.tres", "d49a24")

	add_box(0, -0.2, 0, 44, 0.2, 44, floor_mat, "", true)
	add_box(0, 0, -22, 45.2, 6.0, 1.2, wall_mat, "wall")
	add_box(0, 0, 22, 45.2, 6.0, 1.2, wall_mat, "wall")
	add_box(-22, 0, 0, 1.2, 6.0, 44, wall_mat, "wall")
	add_box(22, 0, 0, 1.2, 6.0, 44, wall_mat, "wall")

	add_box(0, 2.4, 0, 5.6, 0.24, 5.6, steel, "deck")
	for px in [-2.4, 2.4]:
		for pz in [-2.4, 2.4]:
			add_box(px, 0, pz, 0.45, 2.4, 0.45, steel, "")
	add_ramp(0, 2.8, 2.6, 5.6, 2.5, wood)
	add_box(0, 2.64, -2.6, 5.4, 0.95, 0.3, hazard, "")

	for s in [-1.0, 1.0]:
		add_box(s * 10.5, 0, -9.0, 7.0, 2.8, 0.5, wood, "wall")
		add_box(s * 10.5, 0, 9.0, 7.0, 2.8, 0.5, wood, "wall")
		add_box(s * 14.0, 0, 0.0, 0.5, 2.8, 8.5, wood, "wall")
		add_box(s * 6.5, 0, 0.0, 1.6, 1.35, 3.6, wood, "cover")
		add_box(s * 5.5, 0, -15.5, 4.2, 2.1, 0.6, wood, "wall")
		add_box(s * 5.5, 0, 15.5, 4.2, 2.1, 0.6, wood, "wall")

	player_spawns = [Vector3(0, 0.2, 18.8), Vector3(-11, 0.2, 18.2), Vector3(11, 0.2, 18.2)]
	enemy_spawns = [
		Vector3(0, 0.2, -18.8), Vector3(-11, 0.2, -18.2), Vector3(11, 0.2, -18.2),
		Vector3(-18, 0.2, -6), Vector3(18, 0.2, -6), Vector3(-18, 0.2, 6), Vector3(18, 0.2, 6)
	]
	waypoints = [
		Vector3(-10, 0, -12), Vector3(10, 0, -12), Vector3(-10, 0, 12), Vector3(10, 0, 12),
		Vector3(-17, 0, 0), Vector3(17, 0, 0), Vector3(0, 0, -10), Vector3(0, 0, 10)
	]
	spawn_match_entities()
