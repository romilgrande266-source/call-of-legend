extends "res://scripts/map_base.gd"
## TRAINING RANGE. A flat open 3D range with stationary target dummies.
## The targets never move and never shoot back. They respawn on the same spot after a kill.

const TARGET_SPOTS: Array[Vector3] = [
	Vector3(-4, 0.2, -10), Vector3(4, 0.2, -10),
	Vector3(-4, 0.2, -20), Vector3(4, 0.2, -20),
	Vector3(-4, 0.2, -30), Vector3(4, 0.2, -30),
]


func _ready() -> void:
	GameManager.reset_match()
	GameManager.arena_half = 60.0
	GameManager.bot_count = 0

	_setup_lighting(Color("fff4e0"), 1.6, Color("5b8fc7"), Color("c9d8e6"), Color("c4d2de"), 0.003)

	var ground: Material = load_mat("res://assets/materials/mat_desert.tres", "c8b38a")
	var paint: Material = load_mat("res://assets/materials/mat_concrete.tres", "9a9da1")

	# One flat plane, no walls and no cover.
	add_box(0, -0.2, 0, 120, 0.2, 120, ground, "", true)
	# Thin distance lines across the range, so you can judge range while aiming.
	for z in [-10.0, -20.0, -30.0]:
		add_box(0, 0.0, z, 24, 0.02, 0.2, paint, "", false)

	player_spawns = [Vector3(0, 0.2, 14)]
	enemy_spawns = TARGET_SPOTS
	spawn_match_entities()
	_spawn_targets()


## Stationary dummies. They face the firing line and keep their place for the whole session.
func _spawn_targets() -> void:
	var e_scene: PackedScene = load("res://scenes/enemy_soldier.tscn") as PackedScene
	for i in range(TARGET_SPOTS.size()):
		var t: EnemyAI = e_scene.instantiate() as EnemyAI
		t.bot_id = i
		t.training_target = true
		add_child(t)
		t.global_position = TARGET_SPOTS[i]
		t.home_pos = TARGET_SPOTS[i]
		t.rotation.y = PI
