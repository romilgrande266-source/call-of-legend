class_name WeaponRig
extends Node3D
## Drives first-person weapon AnimationPlayer & muzzle flash on weapon_*.tscn.
## Melee rigs (the knife) set is_melee and swing with a tween instead of an AnimationPlayer.

@export var is_melee: bool = false

@onready var anim_player: AnimationPlayer = get_node_or_null("AnimationPlayer") as AnimationPlayer
@onready var gun_pivot: Node3D = get_node_or_null("GunPivot") as Node3D
@onready var muzzle: Marker3D = get_node_or_null("GunPivot/Muzzle") as Marker3D
@onready var flash_quad: MeshInstance3D = get_node_or_null("GunPivot/FlashQuad") as MeshInstance3D
@onready var flash_light: OmniLight3D = get_node_or_null("GunPivot/FlashLight") as OmniLight3D

var _flash_timer: float = 0.0
var _melee_tween: Tween = null
## Set by SniperModels: a burst of particles at the muzzle, restarted on every shot.
var skin_burst: CPUParticles3D = null
## How see-through an aim_fade part gets when fully aimed (0 is invisible, 1 is solid).
const AIM_FADE_ALPHA: float = 0.2
## Parts that thin out as the gun comes up to the eye: [MeshInstance3D, surface index, see-through material].
var _aim_fade: Array = []
var _aim_last: float = -1.0
## How far the gun is brought up to the eye (0 at the hip, 1 fully aimed). Set every frame by the player.
var aim_blend: float = 0.0
## Set from GunModels: when true, the first-person arms fade out while aimed so they do not cover the sights.
var arms_fade_on_aim: bool = false
## Set by GunModels for a gun with a front sight: where the sight is, in this rig's own space. Aim lines it up.
var sight_point: Vector3 = Vector3.ZERO
var has_sight: bool = false

func _ready() -> void:
	set_flash(false)
	if anim_player and anim_player.has_animation("idle"):
		anim_player.play("idle")

func _process(delta: float) -> void:
	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0:
			set_flash(false)

func trigger_fire(is_pump: bool = false) -> void:
	if is_melee:
		_play_knife_swing()
		return
	_flash_timer = 0.045
	set_flash(true)
	if skin_burst != null:
		skin_burst.restart()
	if anim_player:
		var clip: String = "pump" if (is_pump and anim_player.has_animation("pump")) else "fire"
		if anim_player.has_animation(clip):
			anim_player.stop()
			anim_player.play(clip)
			anim_player.queue("idle")

func trigger_reload(reload_time: float) -> void:
	if anim_player and anim_player.has_animation("reload"):
		var base_len: float = anim_player.get_animation("reload").length
		var spd: float = base_len / maxf(0.3, reload_time)
		anim_player.stop()
		anim_player.play("reload", 0.05, spd)
		anim_player.queue("idle")

func trigger_equip() -> void:
	if is_melee:
		_play_knife_draw()
		return
	if anim_player and anim_player.has_animation("equip"):
		anim_player.stop()
		anim_player.play("equip")
		anim_player.queue("idle")

func set_flash(active: bool) -> void:
	if flash_quad:
		flash_quad.visible = active
		if active:
			flash_quad.rotation.z = randf() * TAU
	if flash_light:
		flash_light.light_energy = 3.0 if active else 0.0

## Hands a surface to the rig to thin out while aimed. The material should be a see-through copy of the surface's own.
func add_aim_fade(mi: MeshInstance3D, surface: int, faded: StandardMaterial3D) -> void:
	_aim_fade.append([mi, surface, faded])


## Called each frame with the aim blend (0 hip, 1 aimed). Parts added with add_aim_fade fade toward AIM_FADE_ALPHA
## and return to their normal material at the hip, so the rest of the gun is unchanged.
func set_aim_blend(t: float) -> void:
	aim_blend = t
	if _aim_fade.is_empty() or is_equal_approx(t, _aim_last):
		return
	_aim_last = t
	for entry in _aim_fade:
		var mi: MeshInstance3D = entry[0] as MeshInstance3D
		if not is_instance_valid(mi):
			continue
		var surf: int = int(entry[1])
		if t <= 0.001:
			mi.set_surface_override_material(surf, null)
		else:
			var mat: StandardMaterial3D = entry[2] as StandardMaterial3D
			var c: Color = mat.albedo_color
			c.a = lerpf(1.0, AIM_FADE_ALPHA, t)
			mat.albedo_color = c
			mi.set_surface_override_material(surf, mat)


func get_muzzle_position() -> Vector3:
	if muzzle and is_instance_valid(muzzle):
		return muzzle.global_position
	return global_position

## Knife: a quick forward slash, then back to rest.
func _play_knife_swing() -> void:
	if gun_pivot == null:
		return
	_kill_melee_tween()
	gun_pivot.rotation = Vector3.ZERO
	_melee_tween = create_tween()
	_melee_tween.tween_property(gun_pivot, "rotation", Vector3(0.15, -0.6, -0.3), 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_melee_tween.tween_property(gun_pivot, "rotation", Vector3.ZERO, 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

## Knife: draws up from a lowered pose.
func _play_knife_draw() -> void:
	if gun_pivot == null:
		return
	_kill_melee_tween()
	gun_pivot.rotation = Vector3(-0.7, 0.0, 0.0)
	_melee_tween = create_tween()
	_melee_tween.tween_property(gun_pivot, "rotation", Vector3.ZERO, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _kill_melee_tween() -> void:
	if _melee_tween and _melee_tween.is_valid():
		_melee_tween.kill()
	_melee_tween = null
