class_name RemotePlayer
extends Node3D
## Another phone's operator in a room match. Its position arrives over the network. It is drawn with the same
## articulated operator rig as the other characters, animated from its movement, with a name tag and the weapon it is
## holding. Shots at it are sent to its phone, which applies the damage.
##
## The weapon is held in both hands. Each frame the gun is placed in front of the chest, tilted by the aim pitch the
## other phone sends, and both arms are bent to reach its grips (two-bone IK), so the weapon is never left hanging
## at the hip. When the player goes down the body plays its death clip and stays visible for DEATH_LINGER seconds, so
## the killer's 3D kill effect can be seen on it from every phone.

const RIG_SCENE_PATH: String = "res://characters/soldier_glb.tscn"
## Horizontal speed (m/s) above which the figure plays its walk cycle instead of idle.
const WALK_SPEED: float = 0.6
## Seconds a downed player stays on screen (death clip plus kill effect) before it is hidden until respawn.
const DEATH_LINGER: float = 2.6
## Where the trigger hand holds the gun, in multiples of the arm's reach, from the middle of the shoulders
## (x to the right, y up, -z forward). The gun then tilts with the aim pitch around the shoulders.
const GRIP_OFFSET: Vector3 = Vector3(0.05, -0.28, -0.40)
## The armored model has very wide shoulders, so the gun points a little toward the left arm. This lets the
## support hand reach well along the gun.
const GUN_YAW: float = 0.12
## Elbow direction hints (rig space): elbows drop and point outward.
const POLE_R: Vector3 = Vector3(0.5, -1.0, 0.3)
const POLE_L: Vector3 = Vector3(-0.5, -1.0, 0.3)

var peer_id: int = 0
var alive: bool = true
var _rig: CharacterRig = null
var _zones: Array[StaticBody3D] = []
var _gun: Node3D = null
var _weapon_id: String = ""
var _target_pos: Vector3 = Vector3.ZERO
var _target_yaw: float = 0.0
var _target_pitch: float = 0.0
var _pitch: float = 0.0
var _stance: String = "stand"
var _has_pose: bool = false
var _last_pose_ms: int = 0
var _linger_until_ms: int = 0
var _prev_pos: Vector3 = Vector3.ZERO
# Gun grips in the gun's own space, and the arm bones used to reach them.
var _grip_rear: Vector3 = Vector3.ZERO
var _grip_front: Vector3 = Vector3.ZERO
var _has_front: bool = false
var _arms: Dictionary = {}
var _arms_ok: bool = false
var _len_upper: float = 0.0
var _len_lower: float = 0.0


func setup(pid: int, display_name: String) -> void:
    peer_id = pid
    # Runs after the rig's animation player, so the arm pose set here is the one drawn.
    process_priority = 100
    var ps: PackedScene = load(RIG_SCENE_PATH) as PackedScene
    _rig = ps.instantiate() as CharacterRig
    add_child(_rig)

    var tag := Label3D.new()
    tag.text = display_name
    tag.font_size = 40
    tag.pixel_size = 0.004
    tag.outline_size = 8
    tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    tag.position.y = 2.1
    add_child(tag)

    # Shot zones: body and head, fitted to the soldier model and carried by its bones (see HitZones).
    _zones = HitZones.build_on_rig(self, _rig, "net_peer", pid)


func push_pose(p: Vector3, yaw: float, pitch: float, stance: String, is_alive: bool, wid: String = "m4a1") -> void:
    _target_pos = p
    _target_yaw = yaw
    _target_pitch = clampf(pitch, -1.2, 1.2)
    _stance = stance
    _last_pose_ms = Time.get_ticks_msec()
    _show_weapon(wid)
    if not _has_pose:
        _has_pose = true
        global_position = p
        _prev_pos = p
        rotation.y = yaw
        _pitch = _target_pitch
    set_alive(is_alive)


## The other phone fired: flash the muzzle on the gun this figure is holding.
func show_fire() -> void:
    var w: WeaponRig = _gun as WeaponRig
    if w != null and alive:
        w.trigger_fire()


## Shows the weapon the other player is holding. It sits in front of the chest and both hands are moved onto it
## every frame (see _aim_arms). The viewmodel's floating glove boxes are hidden, because the soldier has its own hands.
func _show_weapon(wid: String) -> void:
    if wid == _weapon_id or _rig == null:
        return
    _weapon_id = wid
    if _gun != null:
        _gun.queue_free()
        _gun = null
    var specs: Dictionary = WeaponData.get_all()
    if not specs.has(wid):
        return
    _gun = GunModels.build(wid)
    _rig.add_child(_gun)
    _gun.transform = Transform3D.IDENTITY
    _gun.visible = alive
    var rear: Node3D = _gun.find_child("RearHand", true, false) as Node3D
    if rear == null:
        rear = _gun.find_child("Hand", true, false) as Node3D
    var front: Node3D = _gun.find_child("FrontHand", true, false) as Node3D
    _grip_rear = _gun.to_local(rear.global_position) if rear != null else Vector3.ZERO
    _has_front = front != null
    _grip_front = _gun.to_local(front.global_position) if front != null else _grip_rear
    if rear != null:
        rear.visible = false
    if front != null:
        front.visible = false


func set_alive(a: bool) -> void:
    if a == alive:
        return
    alive = a
    HitZones.set_active(_zones, a)
    if a:
        _linger_until_ms = 0
        visible = true
        global_position = _target_pos
        rotation.y = _target_yaw
        _prev_pos = _target_pos
        _pitch = _target_pitch
        if _rig != null:
            _rig.reset_pose()
        if _gun != null:
            _gun.visible = true
    else:
        # Stay visible for a moment: the body falls, and the kill effect is drawn on it.
        _linger_until_ms = Time.get_ticks_msec() + int(DEATH_LINGER * 1000.0)
        if _rig != null:
            _rig.play_death()
        if _gun != null:
            _gun.visible = false


func _process(delta: float) -> void:
    # Hide the figure when its phone stops sending positions, e.g. it went back to the menu.
    var now: int = Time.get_ticks_msec()
    var stale: bool = now - _last_pose_ms > 2000
    var shown: bool = alive or now < _linger_until_ms
    visible = shown and _has_pose and not stale
    if not visible:
        _prev_pos = global_position
        return
    if not alive:
        # Going down: keep the spot, let the death clip play.
        _prev_pos = global_position
        return
    var k: float = minf(1.0, delta * 14.0)
    global_position = global_position.lerp(_target_pos, k)
    rotation.y = lerp_angle(rotation.y, _target_yaw, k)
    _pitch = lerpf(_pitch, _target_pitch, k)
    _animate(delta)
    _aim_arms()


## Picks the rig's clip from the stance and the measured horizontal speed.
func _animate(delta: float) -> void:
    if _rig == null:
        return
    var step: Vector3 = global_position - _prev_pos
    _prev_pos = global_position
    var speed: float = Vector2(step.x, step.z).length() / maxf(delta, 0.0001)
    if _stance == "jump":
        _rig.set_locomotion("jump")
    elif _stance == "slide":
        _rig.set_locomotion("slide")
    elif _stance == "crouch":
        _rig.set_locomotion("crouch")
    elif speed > WALK_SPEED:
        _rig.set_locomotion("sprint" if _stance == "sprint" else "walk")
    else:
        _rig.set_locomotion("idle")


## Finds the arm bones once and measures the arm's two segments.
func _bind_arms() -> bool:
    if _rig == null or not is_inside_tree():
        return false
    for side in ["R", "L"]:
        var up: Node3D = _rig.find_child("UpperArm_" + side, true, false) as Node3D
        var lo: Node3D = _rig.find_child("LowerArm_" + side, true, false) as Node3D
        var hd: Node3D = _rig.find_child("Hand_" + side, true, false) as Node3D
        if up == null or lo == null or hd == null:
            return false
        _arms[side] = [up, lo, hd]
    var r: Array = _arms["R"]
    _len_upper = ((r[1] as Node3D).global_position - (r[0] as Node3D).global_position).length()
    _len_lower = ((r[2] as Node3D).global_position - (r[1] as Node3D).global_position).length()
    _arms_ok = _len_upper > 0.01 and _len_lower > 0.01
    return _arms_ok


## Puts the gun in front of the chest, tilted by the aim pitch, and reaches both hands onto its grips.
func _aim_arms() -> void:
    if _gun == null or _rig == null:
        return
    if not _arms_ok and not _bind_arms():
        return
    var arm_r: Array = _arms["R"]
    var arm_l: Array = _arms["L"]
    var rig_rot: Basis = _rig.global_basis.orthonormalized()
    var reach: float = _len_upper + _len_lower
    var shoulder_r: Vector3 = _rig.to_local((arm_r[0] as Node3D).global_position)
    var shoulder_l: Vector3 = _rig.to_local((arm_l[0] as Node3D).global_position)
    var pivot: Vector3 = (shoulder_r + shoulder_l) * 0.5
    # Gun orientation in rig space: forward (-z) tilted up or down by the pitch.
    var gb: Basis = Basis(Vector3.UP, GUN_YAW) * Basis(Vector3.RIGHT, _pitch)
    var rear_t: Vector3 = pivot + gb * (GRIP_OFFSET * reach)
    _gun.transform = Transform3D(gb, rear_t - gb * _grip_rear)
    var gun_world: Basis = rig_rot * gb

    _solve_arm(arm_r, _rig.to_global(rear_t), rig_rot * POLE_R)
    _set_global_rot(arm_r[2] as Node3D, gun_world)

    if _has_front:
        # Support hand: on the foregrip, or as far along the gun as the arm reaches.
        var span: Vector3 = _grip_front - _grip_rear
        var left_t: Vector3 = rear_t
        for i in range(20, 0, -1):
            var cand: Vector3 = rear_t + gb * (span * (float(i) / 20.0))
            if shoulder_l.distance_to(cand) <= reach * 0.98:
                left_t = cand
                break
        _solve_arm(arm_l, _rig.to_global(left_t), rig_rot * POLE_L)
        _set_global_rot(arm_l[2] as Node3D, gun_world * Basis(Vector3.RIGHT, PI * 0.5))


## Two-bone IK in world space: bends the arm so the hand reaches target, elbow toward pole.
func _solve_arm(arm: Array, target: Vector3, pole: Vector3) -> void:
    var up: Node3D = arm[0] as Node3D
    var lo: Node3D = arm[1] as Node3D
    var hd: Node3D = arm[2] as Node3D
    var s: Vector3 = up.global_position
    var to_t: Vector3 = target - s
    var dist: float = clampf(to_t.length(), 0.05, (_len_upper + _len_lower) * 0.995)
    var dir: Vector3 = to_t.normalized()
    var a: float = (_len_upper * _len_upper - _len_lower * _len_lower + dist * dist) / (2.0 * dist)
    var h: float = sqrt(maxf(_len_upper * _len_upper - a * a, 0.0))
    var side: Vector3 = pole - dir * pole.dot(dir)
    side = side.normalized() if side.length() > 0.001 else Vector3.DOWN
    var elbow: Vector3 = s + dir * a + side * h
    var wrist: Vector3 = s + dir * dist
    _point_bone(up, lo.position, elbow - s)
    _point_bone(lo, hd.position, wrist - elbow)


## Turns a bone so the direction to its child (local_off in the bone's space) points along world_dir.
func _point_bone(node: Node3D, local_off: Vector3, world_dir: Vector3) -> void:
    var parent: Node3D = node.get_parent() as Node3D
    var pb: Basis = parent.global_basis.orthonormalized()
    var want: Vector3 = (pb.inverse() * world_dir).normalized()
    node.basis = Basis(Quaternion(local_off.normalized(), want))


## Gives a bone a world-space rotation, whatever its parents' rotation and scale.
func _set_global_rot(node: Node3D, world_rot: Basis) -> void:
    var parent: Node3D = node.get_parent() as Node3D
    var pb: Basis = parent.global_basis.orthonormalized()
    node.basis = (pb.inverse() * world_rot).orthonormalized()
