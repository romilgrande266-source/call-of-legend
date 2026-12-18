class_name FpArms
extends Node3D
## First-person arms from models/fp_arms.glb: the sci-fi armored arms with the rifle removed.
## Guns: the trigger hand sits on RearHand and the support hand on FrontHand, with the rifle's forward and up matched.
## Knife: one hand. The trigger arm holds the knife's grip (its Hand glove box), and the support arm is hidden.
## The node sits under the camera (vm_holder), so the arms stay put on screen and follow the rig's sway, bob, ADS and swing.

const ARM_SCENE: String = "res://models/fp_arms.glb"
## Grip points in the GLB's own space: the pistol grip (trigger hand) and the underbarrel grip (support hand).
const REAR_GRIP_GLB: Vector3 = Vector3(-0.4, 0.0, -0.32)
const FRONT_GRIP_GLB: Vector3 = Vector3(0.95, 0.0, -0.2)
const UP_GLB: Vector3 = Vector3(0.0, 0.0, 1.0)
## Limits on the two-hand scale. It comes from the weapon's grip spacing, so arms match each gun.
const SCALE_MIN: float = 0.2
const SCALE_MAX: float = 0.5
## One-hand scale for the knife. Matches the M24's grip spacing, so the arm is the same size as on the guns.
const KNIFE_SCALE: float = 0.36
## Arms on a gun with arms_fade: they fade toward this transparency at full aim, and are hidden once nearly aimed.
const AIM_FADE_MAX_TRANSPARENCY: float = 0.9
const AIM_HIDE_AT: float = 0.85

var rig: WeaponRig = null
var _model: Node3D = null
var _arm_meshes: Array[MeshInstance3D] = []
var _rear: Node3D = null        # RearHand: trigger hand
var _front: Node3D = null       # FrontHand: support hand
var _knife_hand: Node3D = null  # knife's glove box, sits on the grip
var _resolved: bool = false
var _mode_set: bool = false
var _one_hand: bool = false
var _glb_basis: Basis = Basis.IDENTITY
var _glb_span: float = 1.0


func setup(target_rig: WeaponRig) -> void:
	rig = target_rig
	var ps: PackedScene = load(ARM_SCENE) as PackedScene
	if ps == null:
		push_error("fp_arms: missing " + ARM_SCENE)
		return
	_model = ps.instantiate() as Node3D
	add_child(_model)
	_arm_meshes.assign(_model.find_children("*", "MeshInstance3D", true, false))
	_glb_span = (FRONT_GRIP_GLB - REAR_GRIP_GLB).length()
	_glb_basis = _frame(FRONT_GRIP_GLB - REAR_GRIP_GLB, UP_GLB)


func _process(_delta: float) -> void:
	if rig == null or _model == null:
		visible = false
		return
	# Find the grip nodes once. FrontHand sits under Pump on some guns, so search the whole rig.
	if not _resolved:
		_resolved = true
		_rear = rig.find_child("RearHand", true, false) as Node3D
		_front = rig.find_child("FrontHand", true, false) as Node3D
		_knife_hand = rig.find_child("Hand", true, false) as Node3D
	if not _mode_set:
		_mode_set = true
		_one_hand = rig.is_melee
		if _one_hand:
			_apply_one_hand()
	visible = rig.visible
	if not visible:
		return
	if _one_hand:
		visible = _knife_hand != null
		if visible:
			_place_knife()
	else:
		visible = _rear != null and _front != null
		if visible:
			_place_two_hands()
			_apply_aim_fade()


## Guns with arms_fade: the arms fade out as the gun comes up, so they do not cover the sights, and hide at full aim.
## Guns without it keep their arms solid, as before.
func _apply_aim_fade() -> void:
	var fade: bool = rig.arms_fade_on_aim
	var t: float = clampf(rig.aim_blend, 0.0, 1.0) if fade else 0.0
	_model.visible = not (fade and t >= AIM_HIDE_AT)
	for mi in _arm_meshes:
		if is_instance_valid(mi):
			mi.transparency = t * AIM_FADE_MAX_TRANSPARENCY


## Knife: one hand. The support arm goes, and so does the knife's own floating glove box.
func _apply_one_hand() -> void:
	for n in _model.find_children("support_*", "", true, false):
		(n as Node3D).visible = false
	if _knife_hand != null:
		_knife_hand.visible = false


## Guns: both hands. The GLB grip points are matched to RearHand and FrontHand.
func _place_two_hands() -> void:
	var rear_t: Vector3 = to_local(_rear.global_position)
	var front_t: Vector3 = to_local(_front.global_position)
	var span: float = rear_t.distance_to(front_t)
	if span < 0.01:
		visible = false
		return
	var up_t: Vector3 = _local_dir(rig.global_transform.basis.y)
	var rot: Basis = _frame(front_t - rear_t, up_t) * _glb_basis.transposed()
	var s: float = clampf(span / _glb_span, SCALE_MIN, SCALE_MAX)
	_model.transform = Transform3D(rot * s, rear_t - (rot * s) * REAR_GRIP_GLB)


## Knife: the trigger hand is pinned to the grip, and the arm follows the blade direction (rig -Z).
func _place_knife() -> void:
	var grip_t: Vector3 = to_local(_knife_hand.global_position)
	var fwd_t: Vector3 = _local_dir(-rig.global_transform.basis.z)
	var up_t: Vector3 = _local_dir(rig.global_transform.basis.y)
	var rot: Basis = _frame(fwd_t, up_t) * _glb_basis.transposed()
	_model.transform = Transform3D(rot * KNIFE_SCALE, grip_t - (rot * KNIFE_SCALE) * REAR_GRIP_GLB)


## World direction into this node's space.
func _local_dir(world_dir: Vector3) -> Vector3:
	return global_transform.basis.inverse() * world_dir


## Right-handed frame from a forward direction and an up hint. Columns are forward, up, right.
func _frame(forward: Vector3, up_hint: Vector3) -> Basis:
	var f: Vector3 = forward.normalized()
	var u: Vector3 = (up_hint - f * up_hint.dot(f)).normalized()
	var r: Vector3 = f.cross(u)
	return Basis(f, u, r)
