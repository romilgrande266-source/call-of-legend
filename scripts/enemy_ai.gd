class_name EnemyAI
extends CharacterBody3D
## Tactical OpFor AI that instances an articulated CharacterRig .tscn
## (soldier, heavy, or scout) and drives its AnimationPlayer clips.

const CALLSIGNS: Array[String] = [
	"VIPER-01", "KESTREL-4", "JACKAL-07", "NOMAD-03",
	"REAPER-09", "SCORPION-2", "WRAITH-06", "TALON-05"
]

## Every bot wears the armored soldier model. Health and speed still follow the old classes below.
const RIG_SCENE: String = "res://characters/soldier_glb.tscn"
const BOT_WEAPON: String = "AK-74M"
## Health and speed per bot slot: the old soldier, soldier, scout and heavy classes.
const BOT_HP: Array[float] = [100.0, 100.0, 75.0, 160.0]
const BOT_SPEED: Array[float] = [3.6, 3.6, 4.8, 2.7]

var bot_id: int = 0
var callsign: String = "VIPER-01"
var hp: float = 100.0
var max_hp: float = 100.0
var base_speed: float = 3.5
var state: String = "patrol"
var waypoints: Array[Vector3] = []
var spawn_points: Array[Vector3] = []
var waypoint_idx: int = 0
var alert_timer: float = 0.0
var spotted_timer: float = 0.0
var last_fire_time: float = -99.0
var fire_cooldown: float = 0.8
var burst_left: int = 0
var strafe_dir: float = 1.0
var strafe_timer: float = 1.5
var respawn_timer: float = 0.0
## Training target: stands still, never fires, and respawns on the spot it was placed.
var training_target: bool = false
var home_pos: Vector3 = Vector3.ZERO
## Duel bot: a smarter opponent for the 1v1 box fight. map_base sets it before the bot joins the scene.
var smart: bool = false
var seen_time: float = 0.0
var reaction_time: float = 0.4
var last_seen: Vector3 = Vector3.ZERO
var has_last_seen: bool = false
var cover_pos: Vector3 = Vector3.ZERO
var has_cover: bool = false
var cover_recalc: float = 0.0

var rig: CharacterRig
var col_shape: CollisionShape3D
var hit_zones: Array[StaticBody3D] = []

func _ready() -> void:
	callsign = CALLSIGNS[bot_id % CALLSIGNS.size()]
	add_to_group("enemy")
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	GameManager.enemies.append(self)

	col_shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.44
	cap.height = 1.82
	col_shape.shape = cap
	col_shape.position.y = 0.91
	add_child(col_shape)

	var ps: PackedScene = load(RIG_SCENE) as PackedScene
	rig = ps.instantiate() as CharacterRig
	rig.default_max_hp = BOT_HP[bot_id % BOT_HP.size()]
	rig.default_move_speed = BOT_SPEED[bot_id % BOT_SPEED.size()]
	add_child(rig)
	# Shot zones sit on the rig bones, so they follow crouch, slide and lean. Built after the rig is in the tree.
	hit_zones = HitZones.build_on_rig(self, rig, "enemy_owner", self)
	max_hp = rig.default_max_hp
	hp = max_hp
	base_speed = rig.default_move_speed

func _physics_process(delta: float) -> void:
	if spotted_timer > 0.0:
		spotted_timer -= delta

	if state == "dead":
		respawn_timer -= delta
		if respawn_timer <= 0.0 and GameManager.match_active:
			_respawn()
		return

	if training_target:
		_training_idle()
		return
	if smart:
		_smart_physics(delta)
		return

	var player: Node3D = GameManager.player_ref
	var can_attack: bool = GameManager.match_active and is_instance_valid(player) and float(player.get("respawn_timer")) <= 0.0
	var to_player: Vector3 = Vector3.ZERO
	var dist: float = 999.0
	var can_see: bool = false

	if can_attack:
		to_player = player.global_position - global_position
		dist = to_player.length()
		if dist < 38.0:
			can_see = _has_los(global_position + Vector3(0, 1.52, 0), player.global_position + Vector3(0, 1.38, 0))

	if can_see:
		alert_timer = 5.5
		state = "engage" if dist < 24.0 else "chase"
	elif alert_timer > 0.0 and can_attack:
		alert_timer -= delta
		state = "chase"
	else:
		state = "patrol"

	var move_dir: Vector3 = Vector3.ZERO
	var spd: float = base_speed * 0.85

	if state == "patrol" and not waypoints.is_empty():
		var wp: Vector3 = waypoints[waypoint_idx % waypoints.size()]
		var dwp: Vector3 = Vector3(wp.x - global_position.x, 0.0, wp.z - global_position.z)
		if dwp.length() < 1.8:
			waypoint_idx = (waypoint_idx + 1 + randi() % 3) % waypoints.size()
		else:
			move_dir = dwp.normalized()
	elif state == "chase":
		move_dir = Vector3(to_player.x, 0.0, to_player.z).normalized()
		spd = base_speed * 1.28
	elif state == "engage":
		strafe_timer -= delta
		if strafe_timer <= 0.0:
			strafe_timer = randf_range(1.1, 2.4)
			strafe_dir *= -1.0
		var fwd: Vector3 = Vector3(to_player.x, 0.0, to_player.z).normalized()
		var side: Vector3 = Vector3(-fwd.z, 0.0, fwd.x) * strafe_dir
		if dist > 16.0:
			move_dir += fwd * 0.55
		elif dist < 7.5:
			move_dir -= fwd * 0.5
		move_dir = (move_dir + side * 0.75).normalized()
		spd = base_speed * 0.9

		fire_cooldown -= delta
		if fire_cooldown <= 0.0 and can_see:
			if burst_left <= 0:
				burst_left = 3 + randi() % 3
			_fire_at_player(player, dist)
			burst_left -= 1
			fire_cooldown = 0.17 if burst_left > 0 else randf_range(0.8, 1.35)

	if move_dir.length_squared() > 0.01:
		var probe_from: Vector3 = global_position + Vector3(0, 0.9, 0)
		if not _has_los(probe_from, probe_from + move_dir * 1.4):
			var left: Vector3 = move_dir.rotated(Vector3.UP, 0.9)
			var right: Vector3 = move_dir.rotated(Vector3.UP, -0.9)
			move_dir = left if _has_los(probe_from, probe_from + left * 1.6) else right

	velocity.x = move_dir.x * spd
	velocity.z = move_dir.z * spd
	if not is_on_floor():
		velocity.y -= 22.0 * delta
	move_and_slide()

	var face: Vector3 = to_player if (state == "engage" or (can_see and state == "chase")) else move_dir
	if face.length_squared() > 0.01:
		var target_yaw: float = atan2(-face.x, -face.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, minf(1.0, delta * 8.0))

	if rig:
		if move_dir.length_squared() > 0.04:
			rig.set_locomotion("sprint" if state == "chase" else "walk")
		else:
			rig.set_locomotion("idle")

## A training target stays put and keeps its idle pose.
func _training_idle() -> void:
	velocity = Vector3.ZERO
	if rig:
		rig.set_locomotion("idle")

func _has_los(from: Vector3, to: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [get_rid()]
	q.collision_mask = 1
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _fire_at_player(player: Node3D, dist: float) -> void:
	last_fire_time = float(Time.get_ticks_msec()) / 1000.0
	var mpos: Vector3 = rig.get_muzzle_position() if rig else global_position + Vector3(0, 1.3, -0.6)
	if rig:
		rig.play_oneshot("shoot", 0.16)
	AudioManager.play_sfx_3d("shot_enemy", mpos, get_parent(), -4.0)
	var pvel: Vector3 = player.get("velocity") as Vector3
	var pspd: float = Vector2(pvel.x, pvel.z).length()
	var hit_chance: float = clampf(0.42 - dist * 0.009 - pspd * 0.018, 0.09, 0.4)
	var spread: float = 1.0
	if smart:
		# A smart bot aims at the body and its misses land closer to the player.
		hit_chance = clampf(0.36 - dist * 0.007 - pspd * 0.012, 0.1, 0.36)
		spread = 0.6
	var aim: Vector3 = player.global_position + Vector3(0, 1.35, 0)
	if randf() < hit_chance:
		player.call("take_damage", randf_range(8.0, 13.0), global_position, callsign, BOT_WEAPON)
	else:
		aim += Vector3(randf_range(-1.4, 1.4), randf_range(-0.7, 0.7), randf_range(-1.4, 1.4)) * spread
	VfxManager.spawn_tracer(get_parent(), mpos, aim, Color("ff9f5a"))

func take_damage(amount: float, is_head: bool, weapon_label: String) -> void:
	if state == "dead":
		return
	hp -= amount
	alert_timer = 7.0
	spotted_timer = 3.5
	if hp <= 0.0:
		state = "dead"
		respawn_timer = 3.2
		col_shape.disabled = true
		HitZones.set_active(hit_zones, false)
		if rig:
			rig.play_death()
		GameManager.register_player_kill(callsign, weapon_label, is_head, global_position, self)
	else:
		if rig:
			rig.play_oneshot("hit_flinch", 0.2)
		AudioManager.play_sfx("headshot" if is_head else "hitmarker", -4.0)
		GameManager.hitmarker_triggered.emit("headshot" if is_head else "hit")

func _respawn() -> void:
	if training_target:
		hp = max_hp
		state = "idle"
		col_shape.disabled = false
		HitZones.set_active(hit_zones, true)
		if rig:
			rig.reset_pose()
		global_position = home_pos
		velocity = Vector3.ZERO
		return
	hp = max_hp
	state = "patrol"
	has_cover = false
	has_last_seen = false
	seen_time = 0.0
	burst_left = 0
	col_shape.disabled = false
	HitZones.set_active(hit_zones, true)
	if rig:
		rig.reset_pose()
	var best: Vector3 = spawn_points[0] if not spawn_points.is_empty() else Vector3(0, 0.2, -26)
	var best_score: float = -1.0
	var ppos: Vector3 = GameManager.player_ref.global_position if is_instance_valid(GameManager.player_ref) else Vector3.ZERO
	for sp in spawn_points:
		var s: float = sp.distance_to(ppos) + randf() * 10.0
		if s > best_score:
			best_score = s
			best = sp
	global_position = best
	velocity = Vector3.ZERO


## Smart duel bot (1v1). It reacts a moment after it first sees the player, moves between cover, searches the
## player's last known spot, and pulls back behind cover when it is hurt. Walls block its sight, as for any bot.
const SMART_RETREAT_FRACTION: float = 0.4
const SMART_REACT_MIN: float = 0.3
const SMART_REACT_MAX: float = 0.55
const SMART_COVER_RADII: Array[float] = [2.5, 4.5, 6.5]

func _smart_physics(delta: float) -> void:
	var player: Node3D = GameManager.player_ref
	var can_attack: bool = GameManager.match_active and is_instance_valid(player) and float(player.get("respawn_timer")) <= 0.0
	var to_player: Vector3 = Vector3.ZERO
	var dist: float = 999.0
	var can_see: bool = false
	if can_attack:
		to_player = player.global_position - global_position
		dist = to_player.length()
		if dist < 42.0:
			can_see = _has_los(global_position + Vector3(0, 1.52, 0), player.global_position + Vector3(0, 1.38, 0))

	fire_cooldown -= delta
	cover_recalc -= delta
	if can_see:
		if seen_time <= 0.0:
			reaction_time = randf_range(SMART_REACT_MIN, SMART_REACT_MAX)
		seen_time += delta
		last_seen = player.global_position
		has_last_seen = true
		alert_timer = 6.0
	else:
		seen_time = 0.0
		alert_timer = maxf(0.0, alert_timer - delta)

	var hurt: bool = hp <= max_hp * SMART_RETREAT_FRACTION
	if can_see and not hurt:
		state = "engage"
	elif hurt and (can_see or alert_timer > 0.0):
		state = "cover"
	elif alert_timer > 0.0 and has_last_seen:
		state = "investigate"
	else:
		state = "patrol"

	var move_dir: Vector3 = Vector3.ZERO
	var spd: float = base_speed * 0.9
	match state:
		"engage":
			strafe_timer -= delta
			if strafe_timer <= 0.0:
				strafe_timer = randf_range(0.7, 1.8)
				strafe_dir *= -1.0
			var fwd: Vector3 = Vector3(to_player.x, 0.0, to_player.z).normalized()
			var side: Vector3 = Vector3(-fwd.z, 0.0, fwd.x) * strafe_dir
			if dist > 14.0:
				move_dir += fwd * 0.5
			elif dist < 6.0:
				move_dir -= fwd * 0.5
			move_dir = (move_dir + side * 0.8).normalized()
			spd = base_speed * 0.95
		"cover":
			if not has_cover or cover_recalc <= 0.0:
				var threat: Vector3 = player.global_position if can_see else last_seen
				cover_pos = _find_cover(threat)
				has_cover = true
				cover_recalc = 1.0
			var to_cover: Vector3 = Vector3(cover_pos.x - global_position.x, 0.0, cover_pos.z - global_position.z)
			if to_cover.length() > 0.7:
				move_dir = to_cover.normalized()
				spd = base_speed * 1.1
		"investigate":
			var to_last: Vector3 = Vector3(last_seen.x - global_position.x, 0.0, last_seen.z - global_position.z)
			if to_last.length() < 2.0:
				has_last_seen = false
			else:
				move_dir = to_last.normalized()
				spd = base_speed * 1.2
		_:
			if not waypoints.is_empty():
				var wp: Vector3 = waypoints[waypoint_idx % waypoints.size()]
				var dwp: Vector3 = Vector3(wp.x - global_position.x, 0.0, wp.z - global_position.z)
				if dwp.length() < 1.8:
					waypoint_idx = (waypoint_idx + 1 + randi() % 3) % waypoints.size()
				else:
					move_dir = dwp.normalized()

	# Fire whenever the player is in view and the bot has had its reaction time. In cover it peeks out to do this.
	if can_see and seen_time >= reaction_time and fire_cooldown <= 0.0:
		if burst_left <= 0:
			burst_left = 2 + randi() % 2
		_fire_at_player(player, dist)
		burst_left -= 1
		fire_cooldown = 0.2 if burst_left > 0 else randf_range(0.9, 1.3)

	if move_dir.length_squared() > 0.01:
		var probe_from: Vector3 = global_position + Vector3(0, 0.9, 0)
		if not _has_los(probe_from, probe_from + move_dir * 1.4):
			var left: Vector3 = move_dir.rotated(Vector3.UP, 0.9)
			var right: Vector3 = move_dir.rotated(Vector3.UP, -0.9)
			move_dir = left if _has_los(probe_from, probe_from + left * 1.6) else right

	velocity.x = move_dir.x * spd
	velocity.z = move_dir.z * spd
	if not is_on_floor():
		velocity.y -= 22.0 * delta
	move_and_slide()

	var face: Vector3 = to_player if can_see else move_dir
	if face.length_squared() > 0.01:
		var target_yaw: float = atan2(-face.x, -face.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, minf(1.0, delta * 8.0))
	if rig:
		if move_dir.length_squared() > 0.04:
			rig.set_locomotion("sprint" if state == "investigate" else "walk")
		else:
			rig.set_locomotion("idle")


## The nearest spot close by that the threat cannot see from where it is: behind a wall or a crate.
## When there is none, the bot backs away from the threat.
func _find_cover(threat: Vector3) -> Vector3:
	var eye: Vector3 = threat + Vector3(0.0, 1.38, 0.0)
	var here: Vector3 = global_position
	var here_body: Vector3 = here + Vector3(0.0, 1.0, 0.0)
	var best: Vector3 = here
	var best_r: float = INF
	for i in range(16):
		var ang: float = TAU * float(i) / 16.0
		var dir: Vector3 = Vector3(cos(ang), 0.0, sin(ang))
		for r in SMART_COVER_RADII:
			var cand: Vector3 = here + dir * r
			var body: Vector3 = cand + Vector3(0.0, 1.0, 0.0)
			if r < best_r and not _has_los(eye, body) and _has_los(here_body, body):
				best_r = r
				best = cand
				break
	if best_r == INF:
		var away: Vector3 = Vector3(here.x - threat.x, 0.0, here.z - threat.z)
		if away.length_squared() > 0.01:
			return here + away.normalized() * 4.0
		return here
	return best
