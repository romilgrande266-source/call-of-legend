class_name PlayerMobile
extends CharacterBody3D
## Mobile-only 3D FPS operator controller for Godot 4.8.0 (Android & iOS).
## Reads TouchInput singleton (virtual joystick, right-screen drag look, buttons),
## optional gyroscope aim, optional auto-fire assist, ADS, sprint/slide & regen.

const STAND_HEIGHT := 1.78
const CROUCH_HEIGHT := 1.15
const STAND_EYE := 1.66
const CROUCH_EYE := 1.06
const SLIDE_EYE := 0.86
## How long a FIRE press is kept while the gun is cooling down or reloading, before it is dropped.
const FIRE_PRESS_BUFFER := 0.35

var camera: Camera3D
var head: Node3D
var vm_holder: Node3D
var col_shape: CollisionShape3D
var capsule: CapsuleShape3D

var weapons: Dictionary = {}
var viewmodels: Dictionary = {}
var ammo: Dictionary = {}
var active_weapon: String = "m4a1"
var last_gun: String = "m4a1"

var health: float = 100.0
var max_health: float = 100.0
var grenades: int = 2
var stance: String = "stand"
var is_reloading: bool = false
var reload_timer: float = 0.0
var fire_timer: float = 0.0
var grenade_cooldown: float = 0.0
var ads_blend: float = 0.0
var is_scoped: bool = false
var _scope_layer: CanvasLayer = null
var _scope_mat: ShaderMaterial = null
var _fire_was_held: bool = false
var _fire_buffer: float = 0.0
var recoil_pitch_offset: float = 0.0
var sway: Vector2 = Vector2.ZERO
var bob_phase: float = 0.0
var step_accum: float = 0.0
var coyote_timer: float = 0.0
var crouch_toggled: bool = false
var slide_timer: float = 0.0
var slide_cooldown: float = 0.0
var slide_dir: Vector3 = Vector3.ZERO
var last_damage_time: float = -99.0
var damage_flash: float = 0.0
var screen_shake: float = 0.0
var respawn_timer: float = 0.0
var spawn_points: Array[Vector3] = [Vector3(0, 0.2, 26)]
var crosshair_spread: float = 10.0
var aim_target_name: String = ""
const WALL_PEN_DEPTH: float = 1.5  # how far past a wall's face a shot still reaches a target (m)
const WALL_DAMAGE: float = 0.6     # share of the damage left after a shot goes through a wall

var _airdrop: AirDrop = null

func _ready() -> void:
	add_to_group("player")
	collision_layer = 2
	collision_mask = 1 | 4
	GameManager.player_ref = self

	col_shape = CollisionShape3D.new()
	capsule = CapsuleShape3D.new()
	capsule.radius = 0.42
	capsule.height = STAND_HEIGHT
	col_shape.shape = capsule
	col_shape.position.y = STAND_HEIGHT * 0.5
	add_child(col_shape)

	head = Node3D.new()
	head.position.y = STAND_EYE
	add_child(head)

	camera = Camera3D.new()
	camera.fov = GameManager.base_fov
	camera.near = 0.05
	camera.far = GameManager.view_distance()
	camera.current = true
	head.add_child(camera)

	vm_holder = Node3D.new()
	camera.add_child(vm_holder)

	_scope_mat = ShaderMaterial.new()
	_scope_mat.shader = load("res://shaders/scope_overlay.gdshader") as Shader
	if _scope_mat.shader != null:
		# A ColorRect is opaque white unless its colour is set. Start it fully clear so a
		# shader that fails to apply can never paint the whole screen white.
		var scope_rect := ColorRect.new()
		scope_rect.color = Color(0.0, 0.0, 0.0, 0.0)
		scope_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		scope_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		scope_rect.material = _scope_mat
		_scope_layer = CanvasLayer.new()
		_scope_layer.layer = -1
		_scope_layer.visible = false
		add_child(_scope_layer)
		_scope_layer.add_child(scope_rect)
	else:
		push_warning("scope_overlay.gdshader did not load; sniper scope overlay disabled.")

	weapons = WeaponData.get_all()
	# Viewmodels are built the first time a weapon is used (see _viewmodel), not all at once here. Building every gun and
	# its arms in one frame stalled the match start on low phones, while the loading screen was still on top.

	_reset_loadout()
	_select_weapon(GameManager.loadout[0], true)
	GameManager.loadout_changed.connect(_apply_loadout)

func _reset_loadout() -> void:
	for wid in WeaponData.ORDER:
		var spec: Dictionary = weapons[wid] as Dictionary
		ammo[wid] = {"mag": int(spec["mag_size"]), "reserve": int(spec["reserve_max"])}
	grenades = 2
	health = max_health
	is_reloading = false
	crouch_toggled = false
	slide_timer = 0.0
	damage_flash = 0.0
	last_damage_time = -99.0
	TouchInput.is_ads = false
	TouchInput.is_firing = false
	_fire_was_held = false
	_fire_buffer = 0.0

func respawn() -> void:
	_reset_loadout()
	var sp: Vector3 = spawn_points[randi() % spawn_points.size()]
	var yaw: float = 0.0
	if LanNet.net_match:
		var pick: Dictionary = LanNet.pick_respawn(spawn_points)
		sp = pick["position"] as Vector3
		yaw = float(pick["yaw"])
	global_position = sp
	velocity = Vector3.ZERO
	rotation = Vector3(0.0, yaw, 0.0)
	head.rotation = Vector3.ZERO
	camera.rotation = Vector3.ZERO
	vm_holder.visible = true
	respawn_timer = 0.0

func _physics_process(delta: float) -> void:
	if not GameManager.match_active:
		return
	if respawn_timer > 0.0:
		respawn_timer -= delta
		vm_holder.visible = false
		head.position.y = lerpf(head.position.y, 0.45, delta * 6.0)
		camera.rotation.z = lerpf(camera.rotation.z, 0.35, delta * 5.0)
		if respawn_timer <= 0.0:
			respawn()
		return

	# Consume queued mobile touch actions
	var req_wpn: String = TouchInput.consume_weapon()
	if req_wpn != "":
		_select_weapon(req_wpn)
	if TouchInput.consume_switch():
		_toggle_knife()
	if TouchInput.consume_reload():
		_start_reload()
	if TouchInput.consume_grenade():
		_throw_grenade()
	if TouchInput.consume_uav():
		GameManager.activate_uav()
	if TouchInput.consume_crouch():
		crouch_toggled = not crouch_toggled
	if TouchInput.consume_slide():
		if is_on_floor() and slide_cooldown <= 0.0 and slide_timer <= 0.0:
			var sdir := Vector3(velocity.x, 0.0, velocity.z)
			if sdir.length() < 0.5:
				sdir = -global_transform.basis.z
				sdir.y = 0.0
			slide_dir = sdir.normalized()
			slide_timer = 0.55
			slide_cooldown = 0.9
			AudioManager.play_sfx("slide", -4.0)

	# Touch drag look + optional gyroscope aim
	var look_d: Vector2 = TouchInput.consume_look()
	var scope_sens: float = float((weapons[active_weapon] as Dictionary).get("scope_sens", 1.0))
	var ads_scale: float = lerpf(1.0, GameManager.ads_sensitivity_mult * scope_sens, ads_blend)
	var sens: float = 0.0042 * GameManager.touch_sensitivity * ads_scale
	if look_d.length_squared() > 0.0:
		rotate_y(-look_d.x * sens)
		head.rotation.x = clampf(head.rotation.x - look_d.y * sens, -1.42, 1.42)
		sway.x = clampf(sway.x - look_d.x * 0.00022, -0.03, 0.03)
		sway.y = clampf(sway.y + look_d.y * 0.00022, -0.024, 0.024)

	if GameManager.gyro_enabled:
		var gyro: Vector3 = Input.get_gyroscope()
		var g_sens: float = GameManager.gyro_sensitivity * ads_scale * delta
		rotate_y(gyro.y * g_sens)
		head.rotation.x = clampf(head.rotation.x + gyro.x * g_sens, -1.42, 1.42)

	var spec: Dictionary = weapons[active_weapon] as Dictionary
	var mv: Vector2 = TouchInput.move_vec.limit_length(1.0)
	var wish: Vector3 = (transform.basis * Vector3(mv.x, 0.0, mv.y))
	var wish_len: float = minf(1.0, wish.length())
	if wish_len > 0.01:
		wish = wish.normalized() * wish_len

	var is_melee: bool = bool(spec.get("melee", false))
	var fire_now: bool = TouchInput.is_firing
	var aim_now: bool = TouchInput.is_ads
	var wants_ads: bool = aim_now and not is_reloading and not is_melee
	var wants_sprint: bool = (TouchInput.is_sprinting or mv.y < -0.84) and not wants_ads and not crouch_toggled and not fire_now

	if slide_cooldown > 0.0:
		slide_cooldown -= delta

	if slide_timer > 0.0:
		slide_timer -= delta
		stance = "slide"
		var sspd: float = lerpf(5.2, 11.4, slide_timer / 0.55)
		velocity.x = slide_dir.x * sspd
		velocity.z = slide_dir.z * sspd
	else:
		var target_speed: float = 6.2 * float(spec["move_mult"])
		if crouch_toggled:
			target_speed = 3.5
			stance = "crouch"
		elif wants_sprint:
			target_speed = 9.2 * float(spec["move_mult"])
			stance = "sprint"
		else:
			stance = "stand"
		if wants_ads:
			target_speed *= 0.62
		var accel: float = 14.0 if is_on_floor() else 4.2
		velocity.x = lerpf(velocity.x, wish.x * target_speed, minf(1.0, accel * delta))
		velocity.z = lerpf(velocity.z, wish.z * target_speed, minf(1.0, accel * delta))

	if is_on_floor():
		coyote_timer = 0.12
	else:
		coyote_timer = maxf(0.0, coyote_timer - delta)
		velocity.y -= 22.0 * delta

	if TouchInput.consume_jump() and coyote_timer > 0.0:
		velocity.y = 7.8
		coyote_timer = 0.0
		crouch_toggled = false
		slide_timer = 0.0

	var target_h: float = CROUCH_HEIGHT if (stance == "crouch" or stance == "slide") else STAND_HEIGHT
	capsule.height = lerpf(capsule.height, target_h, minf(1.0, delta * 12.0))
	col_shape.position.y = capsule.height * 0.5

	move_and_slide()

	# Recoil recovery
	if recoil_pitch_offset > 0.0:
		var rec: float = minf(recoil_pitch_offset, delta * 0.14)
		head.rotation.x -= rec
		recoil_pitch_offset -= rec

	# Head bob & footsteps
	var hspd: float = Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and hspd > 0.8 and stance != "slide":
		var rate: float = 13.0 if stance == "sprint" else (7.0 if stance == "crouch" else 9.5)
		bob_phase += delta * rate
		step_accum += delta * (3.1 if stance == "sprint" else 2.0)
		if step_accum >= 1.0:
			step_accum = 0.0
			AudioManager.play_sfx("footstep", -10.0 if stance == "sprint" else -16.0, randf_range(0.92, 1.08))
	else:
		bob_phase = lerpf(bob_phase, 0.0, delta * 4.0)

	var target_eye: float = SLIDE_EYE if stance == "slide" else (CROUCH_EYE if stance == "crouch" else STAND_EYE)
	var bob_amp: float = (minf(1.0, hspd / 7.0) * (1.0 - ads_blend * 0.78)) if (is_on_floor() and stance != "slide") else 0.0
	head.position.y = lerpf(head.position.y, target_eye + sin(bob_phase * 2.0) * 0.026 * bob_amp, minf(1.0, delta * 12.0))

	screen_shake = maxf(0.0, screen_shake - delta * 1.4)
	camera.position = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), 0.0) * screen_shake * 0.04
	var target_roll: float = 0.08 if stance == "slide" else -mv.x * 0.014
	camera.rotation.z = lerpf(camera.rotation.z, target_roll, minf(1.0, delta * 10.0))

	# ADS & FOV
	var target_ads: float = 1.0 if (wants_ads and stance != "sprint") else 0.0
	ads_blend = lerpf(ads_blend, target_ads, minf(1.0, delta * float(spec["ads_speed"])))
	var sprint_fov: float = 7.0 if (stance == "sprint" or stance == "slide") else 0.0
	camera.fov = lerpf(camera.fov, lerpf(GameManager.base_fov + sprint_fov, float(spec["ads_fov"]), ads_blend), minf(1.0, delta * 12.0))

	# Check enemy directly under crosshair (for nameplate + optional auto-fire)
	var enemy_in_sight: bool = _probe_crosshair_enemy()

	if fire_timer > 0.0:
		fire_timer -= delta
	if grenade_cooldown > 0.0:
		grenade_cooldown -= delta
	if is_reloading:
		reload_timer -= delta
		if reload_timer <= 0.0:
			var st: Dictionary = ammo[active_weapon] as Dictionary
			var take: int = mini(int(spec["mag_size"]) - int(st["mag"]), int(st["reserve"]))
			st["mag"] = int(st["mag"]) + take
			st["reserve"] = int(st["reserve"]) - take
			is_reloading = false

	# A FIRE press is kept briefly, so one that lands during a cooldown or reload
	# still fires as soon as the gun is ready. Holding fire still repeats on automatic guns.
	_fire_buffer = maxf(0.0, _fire_buffer - delta)
	if fire_now and not _fire_was_held:
		_fire_buffer = FIRE_PRESS_BUFFER
	var fire_pressed: bool = _fire_buffer > 0.0
	if bool(spec.get("bolt", false)) or is_melee:
		# Bolt-action and knife: one shot per tap, never repeated while held.
		if fire_pressed and not is_reloading and fire_timer <= 0.0:
			_fire_buffer = 0.0
			_fire_weapon()
	else:
		var should_fire: bool = fire_now or fire_pressed or (GameManager.auto_fire and enemy_in_sight)
		if should_fire and not is_reloading and fire_timer <= 0.0:
			_fire_buffer = 0.0
			_fire_weapon()
	_fire_was_held = fire_now
	_update_airdrop()

	_update_viewmodel(delta, spec, bob_amp)
	_update_scope(delta, spec)

	var now: float = float(Time.get_ticks_msec()) / 1000.0
	if health < max_health and now - last_damage_time > 3.8:
		health = minf(max_health, health + 22.0 * delta)
	damage_flash = maxf(0.0, damage_flash - delta * 1.6)

	crosshair_spread = (22.0 if active_weapon == "m870" else 8.0) + minf(18.0, hspd * 1.8) + (0.0 if is_on_floor() else 12.0)

func _probe_crosshair_enemy() -> bool:
	aim_target_name = ""
	var from: Vector3 = camera.global_position
	var to: Vector3 = from + (-camera.global_basis.z) * 52.0
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [get_rid()]
	q.collision_mask = 1 | 16
	var res: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
	if not res.is_empty():
		var col: Object = res["collider"]
		if enemy_of(col) != null:
			var e: EnemyAI = enemy_of(col)
			aim_target_name = e.callsign
			e.spotted_timer = maxf(e.spotted_timer, 1.0)
			return true
	return false

## Scope overlay and hiding the gun model while looking through a scope.
func _update_scope(_delta: float, spec: Dictionary) -> void:
	var is_scope_weapon: bool = bool(spec.get("scope", false))
	var was_scoped: bool = is_scoped
	is_scoped = is_scope_weapon and ads_blend > 0.82
	# Scope-in sound, once, at the moment the sniper scope comes up.
	if is_scoped and not was_scoped:
		AudioManager.play_sfx("scope", -4.0)
	if _scope_layer:
		_scope_layer.visible = is_scope_weapon and ads_blend > 0.05
		if _scope_layer.visible:
			var vp: Vector2 = get_viewport().get_visible_rect().size
			_scope_mat.set_shader_parameter("aspect", vp.x / maxf(1.0, vp.y))
			_scope_mat.set_shader_parameter("opacity", clampf((ads_blend - 0.6) / 0.3, 0.0, 1.0))
	if is_scope_weapon:
		_viewmodel(active_weapon).visible = not is_scoped

func _update_viewmodel(delta: float, spec: Dictionary, bob_amp: float) -> void:
	var rig: WeaponRig = _viewmodel(active_weapon)
	sway = sway.lerp(Vector2.ZERO, minf(1.0, delta * 9.0))
	rig.set_aim_blend(ads_blend)
	var ads_pos: Vector3 = spec["ads_pos"] as Vector3
	if rig.has_sight:
		# Perfect aim: the front sight sits dead centre on the crosshair. Same distance from the eye as before.
		ads_pos = Vector3(-rig.sight_point.x, -rig.sight_point.y, ads_pos.z)
	var base_pos: Vector3 = (spec["hip_pos"] as Vector3).lerp(ads_pos, ads_blend)
	var sprint_cant: float = 1.0 if stance == "sprint" else 0.0
	rig.position = base_pos + Vector3(
		cos(bob_phase) * 0.011 * bob_amp + sway.x * (1.0 - ads_blend * 0.7) - sprint_cant * 0.08,
		absf(sin(bob_phase)) * -0.013 * bob_amp + sway.y * (1.0 - ads_blend * 0.7) - sprint_cant * 0.04,
		0.0
	)
	rig.rotation = Vector3(
		-sprint_cant * 0.22,
		sprint_cant * 0.48 + sway.x * 1.2,
		sprint_cant * 0.18
	)

## The viewmodel (gun and arms) for one weapon. Built the first time that weapon is used, then kept.
func _viewmodel(wid: String) -> WeaponRig:
	if not viewmodels.has(wid):
		var rig: WeaponRig = null
		if wid == "sniper":
			rig = SniperModels.build(GameManager.equipped_skin)
		else:
			rig = GunModels.build(wid, GameManager.equipped_shotgun_skin if wid == "m870" else "")
		rig.visible = false
		vm_holder.add_child(rig)
		var arms := FpArms.new()
		vm_holder.add_child(arms)
		arms.setup(rig)
		viewmodels[wid] = rig
	return viewmodels[wid] as WeaponRig

func _select_weapon(wid: String, instant: bool = false) -> void:
	if not weapons.has(wid):
		return
	if wid != WeaponData.KNIFE and not GameManager.loadout.has(wid):
		return
	if wid != WeaponData.KNIFE:
		last_gun = wid
	if not instant and wid == active_weapon:
		return
	active_weapon = wid
	is_reloading = false
	reload_timer = 0.0
	fire_timer = 0.0 if instant else 0.22
	var rig: WeaponRig = _viewmodel(wid)
	for k in viewmodels.keys():
		(viewmodels[k] as Node3D).visible = (k == wid)
	if not instant:
		rig.trigger_equip()
		AudioManager.play_sfx("ui_tap", -4.0)

## Knife: one stab per tap. A short ray from the crosshair, no ammo.
func _melee_attack() -> void:
	var spec: Dictionary = weapons[active_weapon] as Dictionary
	fire_timer = float(spec["fire_interval"])
	AudioManager.play_sfx(String(spec["sfx"]), -4.0, randf_range(0.94, 1.06))
	_viewmodel(active_weapon).trigger_fire(false)
	var from: Vector3 = camera.global_position
	var to: Vector3 = from + (-camera.global_basis.z) * float(spec["range"])
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [get_rid()]
	q.collision_mask = 1 | 16
	var res: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
	if res.is_empty():
		return
	var end_pt: Vector3 = res["position"] as Vector3
	var col: Object = res["collider"]
	if enemy_of(col) != null:
		var e: EnemyAI = enemy_of(col)
		GameManager.shots_hit += 1
		e.take_damage(float(spec["damage"]), false, String(spec["short"]))
		GameManager.damage_dealt.emit(float(spec["damage"]), false, false)
		VfxManager.spawn_impact(get_parent(), end_pt, Color("b83227"), 4)
	elif LanNet.remote_of_collider(col) != null:
		var rp: RemotePlayer = LanNet.remote_of_collider(col)
		LanNet.report_hit(rp.peer_id, float(spec["damage"]), HitZones.is_head(col), String(spec["short"]), camera.global_position)
		GameManager.damage_dealt.emit(float(spec["damage"]), false, false)
		VfxManager.spawn_impact(get_parent(), end_pt, Color("b83227"), 4)
	else:
		VfxManager.spawn_impact(get_parent(), end_pt, Color("d8c4a0"), 3)

## The stance other phones see. In the air it reads "jump", so remote players play the jump clip.
func net_stance() -> String:
	if not is_on_floor():
		return "jump"
	return stance


## Loadout changed (during a match): keep the return gun and the held gun inside the loadout.
func _apply_loadout() -> void:
	if not GameManager.loadout.has(last_gun):
		last_gun = GameManager.loadout[0]
	if active_weapon != WeaponData.KNIFE and not GameManager.loadout.has(active_weapon):
		_select_weapon(GameManager.loadout[0])

## SWITCH button: swaps between the current gun and the knife.
func _toggle_knife() -> void:
	TouchInput.is_ads = false
	if active_weapon == WeaponData.KNIFE:
		_select_weapon(last_gun)
	else:
		_select_weapon(WeaponData.KNIFE)

func _start_reload() -> void:
	if is_reloading:
		return
	var spec: Dictionary = weapons[active_weapon] as Dictionary
	var st: Dictionary = ammo[active_weapon] as Dictionary
	if int(st["mag"]) >= int(spec["mag_size"]) or int(st["reserve"]) <= 0:
		return
	is_reloading = true
	reload_timer = float(spec["reload_time"])
	_viewmodel(active_weapon).trigger_reload(reload_timer)
	AudioManager.play_sfx("reload_sniper" if active_weapon == "sniper" else "reload", -3.0)

## The shot sound for this weapon. The M870 with a skin that has its own fire sound uses it, if the file is there.
func _fire_sfx(spec: Dictionary) -> String:
	if String(spec.get("id", "")) == "m870" and GameManager.equipped_shotgun_skin != "":
		var skin_sfx: String = ShotgunSkinCatalog.fire_sound_of(GameManager.equipped_shotgun_skin)
		if skin_sfx != "" and AudioManager.has_sfx(skin_sfx):
			return skin_sfx
	return String(spec["sfx"])


func _fire_weapon() -> void:
	var spec: Dictionary = weapons[active_weapon] as Dictionary
	if bool(spec.get("melee", false)):
		_melee_attack()
		return
	var st: Dictionary = ammo[active_weapon] as Dictionary
	if int(st["mag"]) <= 0:
		fire_timer = 0.25
		if int(st["reserve"]) > 0:
			_start_reload()
		return

	if not GameManager.unlimited_ammo():
		st["mag"] = int(st["mag"]) - 1
	fire_timer = float(spec["fire_interval"])
	GameManager.shots_fired += 1
	AudioManager.play_sfx(_fire_sfx(spec), -2.0, randf_range(0.96, 1.04))
	var is_pump: bool = active_weapon == "m870" or active_weapon == "sniper"
	if is_pump:
		AudioManager.play_sfx("pump", -4.0)

	var rig: WeaponRig = _viewmodel(active_weapon)
	rig.trigger_fire(is_pump)

	var ads_factor: float = 1.0 - ads_blend * 0.48
	var kp: float = float(spec["recoil_pitch"]) * ads_factor
	head.rotation.x = clampf(head.rotation.x + kp, -1.42, 1.42)
	rotate_y(randf_range(-1.0, 1.0) * float(spec["recoil_yaw"]) * ads_factor)
	recoil_pitch_offset += kp * 0.55
	screen_shake = minf(0.22, screen_shake + (0.09 if is_pump else 0.02))

	var muzzle_pos: Vector3 = rig.get_muzzle_position()
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var hspd: float = Vector2(velocity.x, velocity.z).length()
	var spread: float = lerpf(float(spec["hip_spread"]), float(spec["ads_spread"]), ads_blend) + minf(1.0, hspd / 7.0) * float(spec["move_spread"]) * (1.0 - ads_blend * 0.65)

	var ends: Array = []
	var owners: Dictionary = {}  # target id -> summed damage, shown as one number per target
	var hit_enemy: bool = false
	for p in range(int(spec["pellets"])):
		var local_dir: Vector3 = Vector3(randf_range(-spread, spread), randf_range(-spread, spread), -1.0).normalized()
		var dir: Vector3 = (camera.global_basis * local_dir).normalized()
		var from: Vector3 = camera.global_position
		var to: Vector3 = from + dir * float(spec["range"])
		var q := PhysicsRayQueryParameters3D.create(from, to)
		q.exclude = [get_rid()]
		q.collision_mask = 1 | 8 | 16
		var res: Dictionary = space.intersect_ray(q)
		var end_pt: Vector3 = to
		if not res.is_empty():
			end_pt = res["position"] as Vector3
			var col: Object = res["collider"]
			var target: Node = _target_of(col)
			if target != null:
				hit_enemy = true
				_register_hit(owners, target, col, end_pt, float(spec["damage"]), 1.0, spec, false)
			else:
				# A wall. A target right behind it still takes a reduced hit, and the shot goes through to it.
				var through: Dictionary = _probe_through_wall(col, end_pt, dir)
				VfxManager.spawn_impact(get_parent(), end_pt, Color("d8c4a0"), 3)
				if not through.is_empty():
					hit_enemy = true
					end_pt = through["pos"] as Vector3
					_register_hit(owners, through["target"] as Node, through["col"] as Object, end_pt, float(spec["damage"]), WALL_DAMAGE, spec, true)
		VfxManager.spawn_tracer(get_parent(), muzzle_pos, end_pt, Color("ffe09a"))
		ends.append(end_pt)
	for target_id in owners.keys():
		var o: Dictionary = owners[target_id]
		GameManager.damage_dealt.emit(float(o["dmg"]), bool(o["head"]), bool(o["wall"]))
	LanNet.shot_fired(muzzle_pos, ends, active_weapon)
	if hit_enemy:
		GameManager.shots_hit += 1

	for e in GameManager.enemies:
		if is_instance_valid(e) and e.global_position.distance_to(global_position) < 28.0:
			e.set("alert_timer", 5.0)

	if int(st["mag"]) == 0 and int(st["reserve"]) > 0:
		_start_reload()

func _throw_grenade() -> void:
	if grenades <= 0 or grenade_cooldown > 0.0:
		return
	grenades -= 1
	grenade_cooldown = 0.85
	var ps: PackedScene = load("res://scenes/grenade.tscn") as PackedScene
	var g: FragGrenade = ps.instantiate() as FragGrenade
	get_parent().add_child(g)
	var dir: Vector3 = (-camera.global_basis.z).normalized()
	g.global_position = camera.global_position + dir * 0.75
	g.linear_velocity = dir * 21.0 + Vector3(0, 4.8, 0) + velocity * 0.35
	LanNet.grenade_thrown(g.global_position, g.linear_velocity)

## Ammo air drop. When the gun you are holding (or last held, if you are on the knife) is out of ammo,
## a crate drops in ahead of you. Walk onto it to refill every carried gun.
func _update_airdrop() -> void:
	if GameManager.unlimited_ammo():
		return
	if is_instance_valid(_airdrop):
		if _airdrop.try_collect(global_position):
			_collect_airdrop()
		return
	_airdrop = null
	var st: Dictionary = ammo[last_gun] as Dictionary
	if int(st["mag"]) == 0 and int(st["reserve"]) == 0:
		_spawn_airdrop()

func _spawn_airdrop() -> void:
	var fwd: Vector3 = -global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var target: Vector3 = global_position + fwd * 6.0
	var q := PhysicsRayQueryParameters3D.create(target + Vector3.UP * 30.0, target + Vector3.DOWN * 30.0)
	q.exclude = [get_rid()]
	q.collision_mask = 1
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
	var ground: Vector3 = target
	if not hit.is_empty() and (hit["normal"] as Vector3).y > 0.7:
		ground = hit["position"] as Vector3
	var drop := AirDrop.new()
	get_parent().add_child(drop)
	drop.begin(ground)
	_airdrop = drop
	LanNet.airdrop_called(ground)
	AudioManager.play_sfx("uav_ping", -4.0)
	GameManager.callout_triggered.emit("AMMO", "AIR DROP INBOUND", Color(0.92, 0.68, 0.2))

func _collect_airdrop() -> void:
	for wid in GameManager.loadout:
		var spec: Dictionary = weapons[wid] as Dictionary
		var st: Dictionary = ammo[wid] as Dictionary
		st["mag"] = int(spec["mag_size"])
		st["reserve"] = int(spec["reserve_max"])
	is_reloading = false
	reload_timer = 0.0
	LanNet.airdrop_taken()
	_airdrop.collect()
	_airdrop = null
	AudioManager.play_sfx("reload", -2.0)
	GameManager.callout_triggered.emit("AMMO", "AIR DROP", Color(0.92, 0.68, 0.2))

func take_damage(amount: float, source_pos: Vector3, attacker: String, weapon: String) -> void:
	if respawn_timer > 0.0 or not GameManager.match_active:
		return
	health = maxf(0.0, health - amount)
	last_damage_time = float(Time.get_ticks_msec()) / 1000.0
	damage_flash = minf(1.0, damage_flash + 0.55)
	screen_shake = minf(0.32, screen_shake + 0.08)
	AudioManager.play_sfx("hurt", -4.0)
	if OS.has_feature("mobile"):
		Input.vibrate_handheld(40)
	GameManager.damage_taken.emit(source_pos, amount)
	if health <= 0.0:
		respawn_timer = 2.6
		TouchInput.is_firing = false
		TouchInput.is_ads = false
		GameManager.register_player_death(attacker, weapon)

## Shots can hit an enemy's hit-only volume (layer 16). This maps it back to the enemy. Dead enemies are not targets.
func enemy_of(col: Object) -> EnemyAI:
	var e: EnemyAI = null
	if col is EnemyAI:
		e = col as EnemyAI
	elif col is Node and (col as Node).has_meta("enemy_owner"):
		e = (col as Node).get_meta("enemy_owner") as EnemyAI
	if e == null or String(e.state) == "dead":
		return null
	return e


## The enemy or other phone's player a collider belongs to, or null.
func _target_of(col: Object) -> Node:
	var e: EnemyAI = enemy_of(col)
	if e != null:
		return e
	return LanNet.remote_of_collider(col)


## A target just behind a wall the shot hit: an enemy or another player within WALL_PEN_DEPTH past the wall's face,
## with no second wall in between. Returns {} when there is none, else {"target", "col", "pos"}.
func _probe_through_wall(wall: Object, entry: Vector3, dir: Vector3) -> Dictionary:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var zq := PhysicsRayQueryParameters3D.create(entry + dir * 0.02, entry + dir * WALL_PEN_DEPTH)
	zq.exclude = [get_rid()]
	zq.collision_mask = 16
	var zr: Dictionary = space.intersect_ray(zq)
	if zr.is_empty():
		return {}
	var zone: Object = zr["collider"]
	var target: Node = _target_of(zone)
	if target == null:
		return {}
	var zone_pt: Vector3 = zr["position"] as Vector3
	# Any world surface between the wall and the target means a second wall. Ignore the first wall itself.
	var bq := PhysicsRayQueryParameters3D.create(entry + dir * 0.02, zone_pt - dir * 0.02)
	bq.exclude = [get_rid()]
	if wall is CollisionObject3D:
		bq.exclude.append((wall as CollisionObject3D).get_rid())
	bq.collision_mask = 1
	if not space.intersect_ray(bq).is_empty():
		return {}
	return {"target": target, "col": zone, "pos": zone_pt}


## One hit on an enemy or another phone's player. Applies the damage now and adds it to that target's number.
func _register_hit(owners: Dictionary, target: Node, col: Object, pt: Vector3, base: float, wall_factor: float, spec: Dictionary, wall: bool) -> void:
	var is_head: bool = HitZones.is_head(col)
	var dmg: float = base * wall_factor * (float(spec["headshot_mult"]) if is_head else 1.0)
	if target is EnemyAI:
		(target as EnemyAI).take_damage(dmg, is_head, String(spec["short"]))
	else:
		LanNet.report_hit((target as RemotePlayer).peer_id, dmg, is_head, String(spec["short"]), camera.global_position)
		# Same feedback as an enemy hit, so the shooter sees and hears that the shot landed.
		AudioManager.play_sfx("headshot" if is_head else "hitmarker", -4.0)
		GameManager.hitmarker_triggered.emit("headshot" if is_head else "hit")
	VfxManager.spawn_impact(get_parent(), pt, Color("b83227"), 4)
	var key: int = target.get_instance_id()
	var o: Dictionary = owners.get(key, {"node": target, "dmg": 0.0, "head": false, "wall": false})
	o["node"] = target
	o["dmg"] = float(o["dmg"]) + dmg
	o["head"] = bool(o["head"]) or is_head
	o["wall"] = bool(o["wall"]) or wall
	owners[key] = o
