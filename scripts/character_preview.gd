extends Node3D
## Turntable preview scene to inspect all 4 articulated characters & animations.

const CLIPS: Array[String] = ["idle", "walk", "sprint", "crouch", "jump", "slide", "shoot", "reload", "hit_flinch", "death"]
var _idx: int = 0
var _timer: float = 0.0
var _rigs: Array[Node] = []

func _ready() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 35, 0)
	sun.light_energy = 1.9
	add_child(sun)

	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.45, 5.4)
	cam.current = true
	add_child(cam)
	cam.look_at(Vector3(0, 0.95, 0), Vector3.UP)

	for c in get_children():
		if c is CharacterRig:
			_rigs.append(c)

func _process(delta: float) -> void:
	for r in _rigs:
		(r as Node3D).rotate_y(delta * 0.45)
	_timer += delta
	if _timer >= 2.8:
		_timer = 0.0
		_idx = (_idx + 1) % CLIPS.size()
		var clip: String = CLIPS[_idx]
		for r in _rigs:
			var rig: CharacterRig = r as CharacterRig
			rig.reset_pose()
			if clip == "death":
				rig.play_death()
			elif clip == "shoot" or clip == "reload" or clip == "hit_flinch":
				rig.play_oneshot(clip, 1.2)
			else:
				rig.set_locomotion(clip)
