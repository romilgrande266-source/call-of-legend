extends Node
## Loads bundled .wav sound effects from res://assets/audio/ into a pooled
## 2D/3D player bank optimized for mobile latency and memory.

const SFX_PATHS: Dictionary = {
	"shot_m4a1": "res://assets/audio/shot_m4a1.wav",
	"shot_mp7": "res://assets/audio/shot_mp7.wav",
	"shot_m870": "res://assets/audio/shot_m870.wav",
	"shot_sniper": "res://assets/audio/shot_sniper.wav",
	"shot_enemy": "res://assets/audio/shot_enemy.wav",
	"hitmarker": "res://assets/audio/hitmarker.wav",
	"headshot": "res://assets/audio/headshot.wav",
	"kill": "res://assets/audio/kill.wav",
	"reload": "res://assets/audio/reload.wav",
	"reload_sniper": "res://assets/audio/reload_sniper.wav",
	"pump": "res://assets/audio/pump.wav",
	"footstep": "res://assets/audio/footstep.wav",
	"slide": "res://assets/audio/slide.wav",
	"explosion": "res://assets/audio/explosion.wav",
	"uav_ping": "res://assets/audio/uav_ping.wav",
	"hurt": "res://assets/audio/hurt.wav",
	"ui_tap": "res://assets/audio/ui_tap.wav",
	"scope": "res://assets/audio/scope.wav",
	# A skin's own fire sound. Only loaded when the file is in the project; otherwise the standard shot plays.
	"shot_glorious_blaze": "res://assets/audio/shot_glorious_blaze.wav",
	"kill_glorious_blaze": "res://assets/audio/kill_glorious_blaze.wav",
}

var _streams: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _idx: int = 0
var _last_played: Dictionary = {}

func _ready() -> void:
	for i in range(12):
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_pool.append(p)
	for key in SFX_PATHS.keys():
		var path: String = String(SFX_PATHS[key])
		if ResourceLoader.exists(path):
			var res: Resource = load(path)
			if res is AudioStream:
				_streams[key] = res

## True while a map is on screen. The map scene holds the whole match, including its pause menu,
## in-match loadout and end-of-match buttons. Compared with the path the match was started with.
func _in_match_scene() -> bool:
	var scene: Node = get_tree().current_scene
	return scene != null and scene.scene_file_path == GameManager.match_scene

## True if a sound with this id is loaded (its file is in the project).
func has_sfx(id: String) -> bool:
	return _streams.has(id)


func play_sfx(id: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if not GameManager.audio_enabled or not _streams.has(id):
		return
	# Button clicks are for the menus only. Inside a match they stay silent, whatever button makes them.
	if id == "ui_tap" and _in_match_scene():
		return
	# A button can play its tap from more than one place in the same press; play it once.
	var now: int = Time.get_ticks_msec()
	if id == "ui_tap" and now - int(_last_played.get(id, -1000)) < 60:
		return
	_last_played[id] = now
	var p: AudioStreamPlayer = _pool[_idx]
	_idx = (_idx + 1) % _pool.size()
	p.stream = _streams[id] as AudioStream
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()

func play_sfx_3d(id: String, world_pos: Vector3, parent: Node, volume_db: float = 0.0) -> void:
	if not GameManager.audio_enabled or not _streams.has(id) or not is_instance_valid(parent):
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = _streams[id] as AudioStream
	p.volume_db = volume_db
	p.max_distance = 60.0
	p.unit_size = 8.0
	parent.add_child(p)
	p.global_position = world_pos
	p.play()
	p.finished.connect(p.queue_free)
