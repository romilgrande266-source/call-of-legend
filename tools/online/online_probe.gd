extends SceneTree
## Headless test client for the online server. The game does not use it; it is a test tool.
## Run from the project folder, with two terminals (one per player):
##   godot --headless --path . --script res://tools/online/online_probe.gd -- --name=Alpha --role=killer --address=wss://callofl-online.onrender.com --mode=0
##   godot --headless --path . --script res://tools/online/online_probe.gd -- --name=Bravo --role=stayer --address=wss://callofl-online.onrender.com --mode=0
## Each 1v1 run posts a result to the leaderboard. Use test names you do not mind seeing there.
## Roles: killer = find a match, hit the other player once, then forfeit.
##        stayer = find a match, stay until the server ends the match.
##        quitter = find a match, forfeit after a few seconds.

var name_text: String = "PROBE"
var role: String = "stayer"
var address: String = "ws://127.0.0.1:10000"
var mode: int = 0
var phase: String = "boot"
var t: float = 0.0
var lan: Node = null
var gm: Node = null


func _arg(key: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		var s: String = String(a)
		if s.begins_with("--%s=" % key):
			return s.substr(key.length() + 3)
	return fallback


func _process(delta: float) -> bool:
	t += delta
	match phase:
		"boot":
			lan = root.get_node_or_null("LanNet")
			gm = root.get_node_or_null("GameManager")
			if lan == null or gm == null:
				return false
			name_text = _arg("name", name_text)
			role = _arg("role", role)
			address = _arg("address", address)
			mode = int(_arg("mode", str(mode)))
			gm.profile_name = name_text
			lan.status_changed.connect(func(s: String) -> void: print("[%s] status: %s" % [name_text, s]))
			lan.queue_changed.connect(func(c: int, n: int) -> void: print("[%s] queue %d/%d" % [name_text, c, n]))
			var ok: bool = lan.find_online_match(mode, address)
			print("[%s] role=%s find_online_match(mode=%d) -> %s" % [name_text, role, mode, ok])
			phase = "wait_room"
			t = 0.0
		"wait_room":
			if lan.online_room_id >= 0:
				print("[%s] MATCHED room=%d after %.1fs" % [name_text, lan.online_room_id, t])
				phase = "wait_map"
				t = 0.0
			elif t > 120.0:
				print("[%s] FAIL: no match after 120s" % name_text)
				quit(1)
				return true
		"wait_map":
			if gm.match_active:
				print("[%s] map loaded, match active" % name_text)
				phase = "playing"
				t = 0.0
			elif t > 60.0:
				print("[%s] FAIL: map did not load (match_active false) after 60s" % name_text)
				quit(1)
				return true
		"playing":
			if role == "killer":
				if t > 3.0:
					var others: Array = []
					for p in root.multiplayer.get_peers():
						if int(p) != 1: others.append(int(p))  # 1 is the server
					var target: int = int(others[0]) if not others.is_empty() else -1
					print("[%s] peers in match: %s, hitting %d" % [name_text, str(others), target])
					lan.report_hit(target, 999.0, true, "PROBE", Vector3.ZERO)
					phase = "after_hit"
					t = 0.0
			elif role == "quitter":
				if t > 5.0:
					print("[%s] forfeiting (quitter)" % name_text)
					lan.forfeit_online()
					phase = "after_forfeit"
					t = 0.0
			else:
				if t > 90.0:
					print("[%s] FAIL: match did not end within 90s" % name_text)
					quit(1)
					return true
				if lan.online_room_id < 0:
					print("[%s] match ended by server" % name_text)
					quit(0)
					return true
		"after_hit":
			if t > 3.0:
				print("[%s] after hit: scoreboard=%s" % [name_text, str(lan.scores)])
				print("[%s] forfeiting now" % name_text)
				lan.forfeit_online()
				phase = "after_forfeit"
				t = 0.0
		"after_forfeit":
			if t > 3.0:
				print("[%s] done" % name_text)
				quit(0)
				return true
	return false
