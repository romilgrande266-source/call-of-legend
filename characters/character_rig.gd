class_name CharacterRig
extends Node3D
## Drives the articulated 3D character AnimationPlayer (idle, walk, sprint,
## crouch, shoot, reload, hit_flinch, death) and exposes the weapon muzzle.

@export var role_name: String = "RIFLEMAN"
@export var default_max_hp: float = 100.0
@export var default_move_speed: float = 3.6

var anim_player: AnimationPlayer = null
var muzzle: Marker3D = null

var _current_loco: String = "idle"
var _oneshot_timer: float = 0.0
var _is_dead: bool = false

func _ready() -> void:
	bind_parts()
	if anim_player and anim_player.has_animation("idle"):
		anim_player.play("idle")

## Finds the animation player and the muzzle. A rig with another layout overrides this.
func bind_parts() -> void:
	anim_player = get_node_or_null("AnimationPlayer") as AnimationPlayer
	muzzle = get_node_or_null("BodyPivot/Torso/RightArm/Muzzle") as Marker3D


func _process(delta: float) -> void:
	if _is_dead or anim_player == null:
		return
	if _oneshot_timer > 0.0:
		_oneshot_timer -= delta
		if _oneshot_timer <= 0.0 and anim_player.has_animation(_current_loco):
			anim_player.play(_current_loco, 0.12)

func set_locomotion(anim_name: String) -> void:
	if _is_dead or anim_player == null:
		return
	_current_loco = anim_name
	if _oneshot_timer <= 0.0 and anim_player.current_animation != anim_name:
		if anim_player.has_animation(anim_name):
			anim_player.play(anim_name, 0.15)

func play_oneshot(anim_name: String, duration: float = 0.2) -> void:
	if _is_dead or anim_player == null:
		return
	if anim_player.has_animation(anim_name):
		_oneshot_timer = duration
		anim_player.stop()
		anim_player.play(anim_name, 0.04)

func play_death() -> void:
	_is_dead = true
	_oneshot_timer = 0.0
	if anim_player and anim_player.has_animation("death"):
		anim_player.play("death", 0.08)

func reset_pose() -> void:
	_is_dead = false
	_oneshot_timer = 0.0
	_current_loco = "idle"
	if anim_player:
		if anim_player.has_animation("RESET"):
			anim_player.play("RESET")
			anim_player.advance(0.0)
		if anim_player.has_animation("idle"):
			anim_player.play("idle")

func get_muzzle_position() -> Vector3:
	if muzzle and is_instance_valid(muzzle):
		return muzzle.global_position
	return global_position + Vector3(0, 1.3, -0.5)
