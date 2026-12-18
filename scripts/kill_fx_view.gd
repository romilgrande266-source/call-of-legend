extends Node
## Listens for your kills and plays the equipped kill effect in 3D where the enemy went down.
## Your M24 sniper kills also get the sniper's kill animation (SniperKillFx), drawn from the muzzle.
## Added to the match HUD. The effect itself is built by KillFx3D.

func _ready() -> void:
	GameManager.player_kill_at.connect(_on_player_kill_at)
	GameManager.sniper_kill_at.connect(_on_sniper_kill_at)


func _on_player_kill_at(world_pos: Vector3, victim: Node3D) -> void:
	var host: Node3D = get_tree().current_scene as Node3D
	if host == null:
		return
	if not GameManager.kill_fx_on():
		return
	KillFx3D.play(host, GameManager.equipped_fx, world_pos, victim)


func _on_sniper_kill_at(world_pos: Vector3, _victim: Node3D, headshot: bool) -> void:
	var host: Node3D = get_tree().current_scene as Node3D
	if host == null:
		return
	if not GameManager.sniper_anim_on():
		return
	var muzzle: Vector3 = world_pos + Vector3(0.0, 1.2, -1.0)
	var player: Node = GameManager.player_ref
	if is_instance_valid(player):
		var vms: Dictionary = player.get("viewmodels") as Dictionary
		if vms.has("sniper"):
			muzzle = (vms["sniper"] as WeaponRig).get_muzzle_position()
	SniperKillFx.play(host, muzzle, world_pos, headshot, get_viewport().get_camera_3d())
