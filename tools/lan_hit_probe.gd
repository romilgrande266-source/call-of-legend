extends SceneTree
## Temporary check for LAN hits: a shot ray that lands on another phone's hit zone must resolve to that RemotePlayer.
## Run: godot --headless --path . --script res://tools/lan_hit_probe.gd

func _initialize() -> void:
	await process_frame
	var lan: Node = root.get_node("LanNet")

	var rp := RemotePlayer.new()
	rp.setup(7, "Enemy")
	root.add_child(rp)
	rp.global_position = Vector3(0.0, 0.0, -6.0)
	await physics_frame
	await physics_frame

	var space: PhysicsDirectSpaceState3D = root.get_world_3d().direct_space_state
	var found_zone: Object = null
	var height: float = 0.2
	while height < 2.2 and found_zone == null:
		var q := PhysicsRayQueryParameters3D.create(Vector3(0.0, height, 0.0), Vector3(0.0, height, -12.0))
		q.collision_mask = 1 | 8 | 16
		var res: Dictionary = space.intersect_ray(q)
		if not res.is_empty() and (res["collider"] as Node).has_meta("hit_zone"):
			found_zone = res["collider"]
		height += 0.1

	if found_zone == null:
		print("RESULT no zone was hit by a ray (test setup problem)")
		quit(2)
		return

	var zone: Node = found_zone as Node
	print("zone hit: %s, zone meta hit_zone=%s, has net_peer=%s" % [zone.name, zone.get_meta("hit_zone"), zone.has_meta("net_peer")])
	print("zone parent class: %s (%s)" % [zone.get_parent().get_class(), zone.get_parent().name])
	var resolved: Object = lan.remote_of_collider(found_zone)
	if resolved == null:
		print("RESULT remote_of_collider = null  -> shot is NOT counted as a hit")
		quit(1)
	elif resolved == rp:
		print("RESULT remote_of_collider = RemotePlayer peer %d  -> shot counts as a hit" % (resolved as RemotePlayer).peer_id)
		quit(0)
	else:
		print("RESULT remote_of_collider returned some other object")
		quit(3)
