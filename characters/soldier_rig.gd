class_name SoldierRig
extends CharacterRig
## The armored sci-fi soldier model, used for bots and remote players. It is a set of rigid parts hung on a
## bone hierarchy, with no skin. Idle, walk and sprint come from the model's own clips. Crouch, jump, slide,
## shoot, reload, hit flinch and death are built here on the same bones. Every clip sets the whole body, so a
## pose from one clip does not linger into the next.

## The model's bones, from the pelvis out to the hands and feet.
const BONES: Array[String] = [
	"Pelvis", "Spine", "Chest", "Neck", "Head",
	"Shoulder_L", "Shoulder_R",
	"UpperArm_L", "UpperArm_R", "LowerArm_L", "LowerArm_R", "Hand_L", "Hand_R",
	"Thigh_L", "Thigh_R", "Shin_L", "Shin_R", "Foot_L", "Foot_R",
]
## The model's own clips, and the names the game plays them under.
const MODEL_CLIPS: Dictionary = {"idle": "Idle", "walk": "Walk", "sprint": "Run_Smooth"}
## Pelvis height at rest, in model units. Crouch, slide and death lower the body from here.
const PELVIS_REST: Vector3 = Vector3(0.0, 1.18, 0.0)

var _root_node: Node = null
var _bones: Dictionary = {}


func bind_parts() -> void:
	var body: Node = get_node_or_null("Body")
	if body == null:
		push_error("SoldierRig: the model is missing its Body node.")
		return
	anim_player = body.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if anim_player == null:
		push_error("SoldierRig: the model has no AnimationPlayer.")
		return
	_root_node = anim_player.get_node(anim_player.root_node)
	for b in BONES:
		_bones[b] = body.find_child(b, true, false)
	_build_clips()
	# The muzzle sits at the end of the right hand, pointing forward.
	var hand: Node3D = _bones.get("Hand_R") as Node3D
	if hand != null:
		muzzle = Marker3D.new()
		muzzle.position = Vector3(0.0, 0.0, -0.35)
		hand.add_child(muzzle)


func _build_clips() -> void:
	var lib: AnimationLibrary = anim_player.get_animation_library("")
	if lib == null:
		lib = AnimationLibrary.new()
		anim_player.add_animation_library("", lib)
	for logical in MODEL_CLIPS.keys():
		var src: String = MODEL_CLIPS[logical]
		if anim_player.has_animation(src):
			var clip: Animation = anim_player.get_animation(src).duplicate() as Animation
			clip.loop_mode = Animation.LOOP_LINEAR
			_normalize(clip)
			_put(lib, String(logical), clip)
	_put(lib, "RESET", _pose_clip(0.001, {}, false))
	_put(lib, "crouch", _pose_clip(1.0, _crouch_pose(), true))
	_put(lib, "slide", _pose_clip(0.55, _slide_pose(), true))
	_put(lib, "jump", _pose_clip(0.6, _jump_pose(), true))
	_put(lib, "shoot", _pose_clip(0.18, _shoot_pose(), false))
	_put(lib, "reload", _pose_clip(1.2, _reload_pose(), false))
	_put(lib, "hit_flinch", _pose_clip(0.22, _hit_pose(), false))
	_put(lib, "death", _pose_clip(0.65, _death_pose(), false))


func _put(lib: AnimationLibrary, clip_name: String, clip: Animation) -> void:
	if lib.has_animation(clip_name):
		lib.remove_animation(clip_name)
	lib.add_animation(clip_name, clip)


## Builds a clip from keyframes. The keys map a bone name to [time, value] pairs: Pelvis takes a position,
## every other bone takes a rotation in euler radians. Bones the keys leave out are held at rest.
func _pose_clip(length: float, keys: Dictionary, loop: bool) -> Animation:
	var a := Animation.new()
	a.length = length
	a.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	for b in keys.keys():
		var node: Node3D = _bones.get(b) as Node3D
		if node == null:
			continue
		var rel: NodePath = _root_node.get_path_to(node)
		if b == "Pelvis":
			var pos_i: int = a.add_track(Animation.TYPE_POSITION_3D)
			a.track_set_path(pos_i, rel)
			for k in keys[b]:
				a.position_track_insert_key(pos_i, float(k[0]), k[1] as Vector3)
		else:
			var rot_i: int = a.add_track(Animation.TYPE_ROTATION_3D)
			a.track_set_path(rot_i, rel)
			for k in keys[b]:
				a.rotation_track_insert_key(rot_i, float(k[0]), Quaternion.from_euler(k[1] as Vector3))
	_normalize(a)
	return a


## Gives every bone a track in the clip. A bone the clip does not move is held at rest.
func _normalize(clip: Animation) -> void:
	for b in BONES:
		var node: Node3D = _bones.get(b) as Node3D
		if node == null or _has_track(clip, b):
			continue
		var rel: NodePath = _root_node.get_path_to(node)
		if b == "Pelvis":
			var pos_i: int = clip.add_track(Animation.TYPE_POSITION_3D)
			clip.track_set_path(pos_i, rel)
			clip.position_track_insert_key(pos_i, 0.0, PELVIS_REST)
			clip.position_track_insert_key(pos_i, clip.length, PELVIS_REST)
		else:
			var rot_i: int = clip.add_track(Animation.TYPE_ROTATION_3D)
			clip.track_set_path(rot_i, rel)
			clip.rotation_track_insert_key(rot_i, 0.0, Quaternion())
			clip.rotation_track_insert_key(rot_i, clip.length, Quaternion())


func _has_track(clip: Animation, bone: String) -> bool:
	for i in clip.get_track_count():
		if String(clip.track_get_path(i).get_concatenated_names()).get_file() == bone:
			return true
	return false


## One pose held for the whole clip.
func _hold(v: Vector3, length: float) -> Array:
	return [[0.0, v], [length, v]]


func _crouch_pose() -> Dictionary:
	var n: float = 1.0
	return {
		"Pelvis": _hold(Vector3(0.0, 0.82, 0.0), n),
		"Spine": _hold(Vector3(-0.25, 0.0, 0.0), n),
		"Head": _hold(Vector3(0.25, 0.0, 0.0), n),
		"UpperArm_L": _hold(Vector3(0.35, 0.0, 0.0), n),
		"UpperArm_R": _hold(Vector3(0.35, 0.0, 0.0), n),
		"LowerArm_L": _hold(Vector3(0.5, 0.0, 0.0), n),
		"LowerArm_R": _hold(Vector3(0.5, 0.0, 0.0), n),
		"Thigh_L": _hold(Vector3(1.25, 0.0, 0.0), n),
		"Thigh_R": _hold(Vector3(1.25, 0.0, 0.0), n),
		"Shin_L": _hold(Vector3(-1.55, 0.0, 0.0), n),
		"Shin_R": _hold(Vector3(-1.55, 0.0, 0.0), n),
		"Foot_L": _hold(Vector3(0.3, 0.0, 0.0), n),
		"Foot_R": _hold(Vector3(0.3, 0.0, 0.0), n),
	}


func _slide_pose() -> Dictionary:
	var n: float = 0.55
	return {
		"Pelvis": _hold(Vector3(0.0, 0.32, 0.0), n),
		"Spine": _hold(Vector3(0.3, 0.0, 0.0), n),
		"Head": _hold(Vector3(-0.35, 0.0, 0.0), n),
		"UpperArm_L": _hold(Vector3(1.0, 0.0, 0.0), n),
		"UpperArm_R": _hold(Vector3(1.0, 0.0, 0.0), n),
		"LowerArm_L": _hold(Vector3(0.9, 0.0, 0.0), n),
		"LowerArm_R": _hold(Vector3(0.9, 0.0, 0.0), n),
		"Thigh_L": _hold(Vector3(1.45, 0.0, 0.0), n),
		"Thigh_R": _hold(Vector3(1.45, 0.0, 0.0), n),
		"Shin_L": _hold(Vector3(-0.1, 0.0, 0.0), n),
		"Shin_R": _hold(Vector3(-0.1, 0.0, 0.0), n),
		"Foot_L": _hold(Vector3(0.2, 0.0, 0.0), n),
		"Foot_R": _hold(Vector3(0.2, 0.0, 0.0), n),
	}


func _jump_pose() -> Dictionary:
	var n: float = 0.6
	return {
		"Spine": _hold(Vector3(-0.08, 0.0, 0.0), n),
		"Head": _hold(Vector3(0.08, 0.0, 0.0), n),
		"UpperArm_L": _hold(Vector3(0.55, 0.0, 0.0), n),
		"UpperArm_R": _hold(Vector3(0.55, 0.0, 0.0), n),
		"LowerArm_L": _hold(Vector3(0.35, 0.0, 0.0), n),
		"LowerArm_R": _hold(Vector3(0.35, 0.0, 0.0), n),
		"Thigh_L": _hold(Vector3(0.75, 0.0, 0.0), n),
		"Thigh_R": _hold(Vector3(0.45, 0.0, 0.0), n),
		"Shin_L": _hold(Vector3(-0.95, 0.0, 0.0), n),
		"Shin_R": _hold(Vector3(-0.6, 0.0, 0.0), n),
		"Foot_L": _hold(Vector3(0.2, 0.0, 0.0), n),
		"Foot_R": _hold(Vector3(0.2, 0.0, 0.0), n),
	}


## Arms stay up on the rifle, with a short kick back on each shot.
func _shoot_pose() -> Dictionary:
	var up: Array = [[0.0, Vector3(1.05, 0.0, 0.0)], [0.05, Vector3(1.2, 0.0, 0.0)], [0.18, Vector3(1.05, 0.0, 0.0)]]
	var fore: Array = [[0.0, Vector3(0.7, 0.0, 0.0)], [0.05, Vector3(0.85, 0.0, 0.0)], [0.18, Vector3(0.7, 0.0, 0.0)]]
	return {
		"UpperArm_L": up, "UpperArm_R": up,
		"LowerArm_L": fore, "LowerArm_R": fore,
		"Spine": [[0.0, Vector3(-0.05, 0.0, 0.0)], [0.05, Vector3(-0.09, 0.0, 0.0)], [0.18, Vector3(-0.05, 0.0, 0.0)]],
	}


## Arms bring the rifle in to the chest, hold, and go back up.
func _reload_pose() -> Dictionary:
	var up: Array = [[0.0, Vector3(1.05, 0.0, 0.0)], [0.35, Vector3(0.5, 0.0, 0.0)], [0.85, Vector3(0.5, 0.0, 0.0)], [1.2, Vector3(1.05, 0.0, 0.0)]]
	var fore: Array = [[0.0, Vector3(0.7, 0.0, 0.0)], [0.35, Vector3(1.6, 0.0, 0.0)], [0.85, Vector3(1.6, 0.0, 0.0)], [1.2, Vector3(0.7, 0.0, 0.0)]]
	return {
		"UpperArm_L": up, "UpperArm_R": up,
		"LowerArm_L": fore, "LowerArm_R": fore,
		"Spine": [[0.0, Vector3(-0.05, 0.0, 0.0)], [0.35, Vector3(-0.2, 0.0, 0.0)], [0.85, Vector3(-0.2, 0.0, 0.0)], [1.2, Vector3(-0.05, 0.0, 0.0)]],
	}


func _hit_pose() -> Dictionary:
	return {
		"Spine": [[0.0, Vector3.ZERO], [0.05, Vector3(0.16, 0.0, 0.0)], [0.22, Vector3.ZERO]],
		"Head": [[0.0, Vector3.ZERO], [0.05, Vector3(0.22, 0.0, 0.0)], [0.22, Vector3.ZERO]],
	}


## The body sinks and tips backward, and stays on the ground at the last frame.
func _death_pose() -> Dictionary:
	var z: Vector3 = Vector3.ZERO
	var legs_s: Array = [[0.0, z], [0.35, Vector3(-0.1, 0.0, 0.0)], [0.65, Vector3(-0.3, 0.0, 0.0)]]
	var shins: Array = [[0.0, z], [0.35, Vector3(-0.5, 0.0, 0.0)], [0.65, Vector3(-0.9, 0.0, 0.0)]]
	var arms: Array = [[0.0, z], [0.35, Vector3(-0.6, 0.0, 0.0)], [0.65, Vector3(-0.9, 0.0, 0.0)]]
	return {
		"Pelvis": [[0.0, PELVIS_REST], [0.35, Vector3(0.0, 0.62, 0.0)], [0.65, Vector3(0.0, 0.22, 0.0)]],
		"Spine": [[0.0, z], [0.35, Vector3(0.9, 0.0, 0.0)], [0.65, Vector3(1.45, 0.0, 0.0)]],
		"Chest": [[0.0, z], [0.35, Vector3(0.4, 0.0, 0.0)], [0.65, Vector3(0.7, 0.0, 0.0)]],
		"Head": [[0.0, z], [0.35, Vector3(0.4, 0.0, 0.0)], [0.65, Vector3(0.5, 0.0, 0.0)]],
		"Thigh_L": legs_s, "Thigh_R": legs_s,
		"Shin_L": shins, "Shin_R": shins,
		"UpperArm_L": arms, "UpperArm_R": arms,
	}

