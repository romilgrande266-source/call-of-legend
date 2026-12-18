extends SceneTree
## Temporary end-to-end check of LAN shooting. Run two processes from the project folder:
##   godot --headless --path . --script res://tools/lan_e2e_probe.gd -- --role=host
##   godot --headless --path . --script res://tools/lan_e2e_probe.gd -- --role=client

var lan: Node
var gm: Node
var role: String = ""
var dmg_events: int = 0


func _arg(key: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		var s: String = String(a)
		if s.begins_with("--%s=" % key):
			return s.substr(key.length() + 3)
	return fallback


func _wait(pred: Callable, timeout: float) -> bool:
	var t: float = 0.0
	while not pred.call() and t < timeout:
		await create_timer(0.1).timeout
		t += 0.1
	return pred.call()


func _ray(a: Vector3, b: Vector3, me: Node) -> PhysicsRayQueryParameters3D:
	var q := PhysicsRayQueryParameters3D.create(a, b)
	q.exclude = [me.get_rid()]
	q.collision_mask = 1 | 8 | 16
	return q


func _on_damage(_d: float, _h: bool, _w: bool) -> void:
	dmg_events += 1


func _initialize() -> void:
	await process_frame
	lan = root.get_node("LanNet")
	gm = root.get_node("GameManager")
	role = _arg("role", "host")
	gm.profile_name = "Host" if role == "host" else "Client"
	gm.damage_dealt.connect(_on_damage)
	var ok: bool = false
	if role == "host":
		ok = await _host()
	else:
		ok = await _client()
	print("RESULT %s %s" % [role, "PASS" if ok else "FAIL"])
	quit(0 if ok else 1)


func _host() -> bool:
	lan.host_room()
	print("[host] room hosted")
	if not await _wait(func() -> bool: return lan.multiplayer.get_peers().size() >= 1, 60.0):
		print("[host] FAIL no client joined")
		return false
	await create_timer(2.0).timeout
	lan.start_match()
	if not await _wait(func() -> bool: return gm.match_active, 90.0):
		print("[host] FAIL match not active")
		return false
	print("[host] match active")
	await create_timer(3.0).timeout
	var start_hp: float = float(gm.player_ref.health)
	var min_hp: float = start_hp
	for i in range(300):
		await create_timer(0.1).timeout
		if gm.player_ref != null and is_instance_valid(gm.player_ref):
			min_hp = minf(min_hp, float(gm.player_ref.health))
	print("[host] health start %.1f, lowest %.1f" % [start_hp, min_hp])
	return min_hp < start_hp


func _client() -> bool:
	await create_timer(3.0).timeout
	lan.join_room("127.0.0.1")
	if not await _wait(func() -> bool: return gm.match_active and gm.player_ref != null, 90.0):
		print("[client] FAIL match not active")
		return false
	print("[client] match active")
	if not await _wait(func() -> bool: return lan._avatars.has(1), 60.0):
		print("[client] FAIL host avatar never appeared")
		return false
	await create_timer(3.0).timeout
	var av: Node3D = lan._avatars[1] as Node3D
	var player: Node = gm.player_ref
	var cam: Camera3D = player.camera as Camera3D
	var space: PhysicsDirectSpaceState3D = root.get_world_3d().direct_space_state
	var target: Vector3 = av.global_position
	var chest: Vector3 = target + Vector3(0.0, 1.2, 0.0)
	# Find a spot 6 to 12 m away with a clear line of sight to the host's chest, then face it.
	var spot_ok: bool = false
	var offsets: Array = []
	for r in [6.0, 9.0]:
		for a in range(0, 360, 30):
			var rad: float = deg_to_rad(float(a))
			offsets.append(Vector3(r * sin(rad), 0.0, r * cos(rad)))
	for off in offsets:
		player.global_position = target + off
		# Forward is -Z. To face the host, the forward vector must point along -off.
		player.rotation.y = atan2(off.x, off.z)
		player.head.rotation.x = 0.0
		await physics_frame
		await physics_frame
		var dres: Dictionary = space.intersect_ray(_ray(cam.global_position, chest, player))
		if not dres.is_empty() and (dres["collider"] as Node).has_meta("hit_zone"):
			print("[client] clear line of sight from offset %s" % str(off))
			spot_ok = true
			break
	if not spot_ok:
		print("[client] FAIL no clear line of sight to the host")
		return false
	player._select_weapon("m4a1", true)
	print("[client] firing %s at the host avatar, avatar at %s" % [player.active_weapon, str(target)])
	var dres2: Dictionary = space.intersect_ray(_ray(cam.global_position, chest, player))
	var dc: Object = dres2["collider"]
	print("[client] DEBUG aim ray hit zone %s, remote_of_collider=%s" % [str((dc as Node).get_meta("hit_zone", "-")), str(lan.remote_of_collider(dc))])
	var shots_before: int = gm.shots_hit
	var fired_before: int = gm.shots_fired
	for i in range(6):
		await create_timer(0.8).timeout
		player.fire_timer = 0.0
		player._fire_weapon()
	await create_timer(2.0).timeout
	print("[client] DEBUG shots fired %d -> %d" % [fired_before, gm.shots_fired])
	print("[client] damage events on this phone: %d, shots_hit %d -> %d" % [dmg_events, shots_before, gm.shots_hit])
	return dmg_events > 0
