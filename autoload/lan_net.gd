extends Node
## LAN multiplayer over the same Wi-Fi or a phone hotspot. The host opens a room with a 4-digit ID and
## broadcasts it on the local network every second. Players search for those broadcasts, or join by IP.
## Phones only connect to the host, so during a match the host relays positions and hits between phones.
## Each phone sends its own position about 20 times a second. A hit is applied on the victim's phone.
## Online (1v1 and free for all) runs on a dedicated server you host yourself, see the online section at the end.

signal rooms_changed
signal lobby_changed
signal status_changed(text: String)
signal scores_changed
## Players waiting in the online queue for this phone's mode, and how many the mode needs to start.
signal queue_changed(count: int, need: int)

const GAME_PORT: int = 7777
## Tried in order. 7778 is left out because it is the discovery port.
const PORT_CANDIDATES: Array[int] = [7777, 7779, 7780, 7781, 7782, 7783]
const DISCOVERY_PORT: int = 7778
const MAX_PLAYERS: int = 8
const ROOM_TAG: String = "CALL_OF_LEGENDS_LAN"
const ROOM_TIMEOUT_MS: int = 3500
const POSE_INTERVAL: float = 0.05
## Broadcast targets: the general one, plus the usual phone-hotspot subnets (Android, Windows, iPhone).
const BROADCAST_ADDRESSES: Array[String] = ["255.255.255.255", "192.168.43.255", "192.168.137.255", "172.20.10.15"]
const MODES: Array = [{"name": "1V1"}, {"name": "FREE FOR ALL"}]
const MAPS: Array = [
    {"name": "SECTOR 09", "path": "res://scenes/sector_09.tscn"},
    {"name": "KILLHOUSE", "path": "res://scenes/killhouse.tscn"},
    {"name": "SHIPMENT", "path": "res://scenes/shipment_mobile.tscn"},
]
## Online rules, indexed like MODES. min/max: players in a match. wait_ms: a match that has only min players starts
## once the first one has waited this long. kills: a 1v1 ends at this many kills (0 = no kill target). minutes: the
## time limit, then the most kills wins.
const ONLINE_RULES: Array = [
    {"min": 2, "max": 2, "wait_ms": 0, "minutes": 5, "kills": 5},
    {"min": 3, "max": 6, "wait_ms": 15000, "minutes": 6, "kills": 0},
]
const ONLINE_MAX_CLIENTS: int = 64

var hosting: bool = false
var room_code: String = ""
var room_port: int = GAME_PORT
var room_mode: int = 0
var room_map: int = 0
## peer id -> display name. The host keeps it and pushes it to everyone.
var players: Dictionary = {}
## room ID -> {"address": "IP:port", "info": Dictionary, "seen": int}
var rooms: Dictionary = {}
## Random name used when the operator has not set one in the profile.
var _fallback_name: String = ""
## True while a match runs in a room: other phones' players are shown and hits are sent.
var net_match: bool = false
## Peer ids in spawn order for the current match, set by the host when PLAY is pressed.
var spawn_order: Array = []
## Match time in minutes for the room. The host sets it, and joiners get it with the lobby.
var room_minutes: int = 5
## peer id -> {"kills": int, "deaths": int} for the current room match, filled from the death events.
var scores: Dictionary = {}

## Online. A phone is online while it has a connection to the dedicated server.
var online: bool = false
## The room this phone is playing in on the server, or -1 when it is not in an online match.
var online_room_id: int = -1
## Kills that end an online 1v1 early. 0 means no kill target.
var online_kill_target: int = 0
## Queue status for this phone's search, shown on the online lobby.
var queue_count: int = 0
var queue_need: int = 0
## True only on the dedicated server process. It runs no map, only rooms and relays.
var dedicated: bool = false
## The mode this phone is searching for, or -1.
var _search_mode: int = -1
## Online connection. A free Render service can take about a minute to wake up, so the handshake waits this long
## (Godot's default is 3 seconds), and a phone that is still searching tries again up to ONLINE_RETRIES times.
const ONLINE_HANDSHAKE_SECONDS: float = 15.0
const ONLINE_RETRIES: int = 4
const ONLINE_RETRY_SECONDS: float = 4.0
## A phone connected to the online server sends a small keepalive this often, so the connection stays busy.
const ONLINE_KEEPALIVE_SECONDS: float = 20.0
var _online_address: String = ""
var _online_retries: int = 0
## The mode to search for again after a failed attempt, or -1. Cleared when the search is cancelled.
var _retry_mode: int = -1
## Client only: true while a retry is waiting. _retry_action is the private room action (create, join or invite
## accept) to run once the retry connects, so a sleeping server does not drop it.
var _retry_pending: bool = false
var _retry_action: Callable = Callable()
var _keepalive_timer: float = 0.0
## Server only: one queue of peer ids per mode, when each queue's first player started waiting, and names by peer id.
var _queues: Array = [[], []]
var _queue_since: Array = [0, 0]
var _s_names: Dictionary = {}
## Server only: room id -> room data, and peer id -> room id.
var _s_rooms: Dictionary = {}
var _room_of: Dictionary = {}
var _next_room_id: int = 1

var _listen: PacketPeerUDP = null
var _send: PacketPeerUDP = null
var _broadcast_timer: float = 0.0
var _pose_timer: float = 0.0
var _match_root: Node3D = null
## peer id -> RemotePlayer, for the other phones in the match
var _avatars: Dictionary = {}


## The name other phones see: the profile name when one is set, otherwise the random name.
func my_name() -> String:
    var n: String = GameManager.profile_name
    return n if n != "" else _fallback_name


func _ready() -> void:
    _fallback_name = "OP-%02d" % randi_range(1, 99)
    multiplayer.peer_connected.connect(_on_peer_connected)
    multiplayer.peer_disconnected.connect(_on_peer_disconnected)
    multiplayer.connected_to_server.connect(_on_connected)
    multiplayer.connection_failed.connect(_on_connection_failed)
    multiplayer.server_disconnected.connect(_on_server_disconnected)
    GameManager.match_ended.connect(_on_match_over)
    if _dedicated_requested():
        call_deferred("_start_dedicated")


func _process(delta: float) -> void:
    if dedicated:
        _server_tick(delta)
        return
    if online and _peer_status() == MultiplayerPeer.CONNECTION_CONNECTED:
        _keepalive_timer -= delta
        if _keepalive_timer <= 0.0:
            _keepalive_timer = ONLINE_KEEPALIVE_SECONDS
            _c2s_keepalive.rpc_id(1)
    if hosting and _send != null:
        _broadcast_timer -= delta
        if _broadcast_timer <= 0.0:
            _broadcast_timer = 1.0
            _broadcast_room()
    if _listen != null:
        _read_rooms()
        _drop_old_rooms()
    _send_pose_if_due(delta)


func in_room() -> bool:
    return not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer)


func mode_name(index: int) -> String:
    return String(MODES[clampi(index, 0, MODES.size() - 1)]["name"])


func map_name(index: int) -> String:
    return String(MAPS[clampi(index, 0, MAPS.size() - 1)]["name"])


## Match time shown in the lobby: the room's time when in a room, otherwise the offline time.
func match_minutes() -> int:
    return room_minutes if in_room() else GameManager.lan_match_minutes


## Sets the match time. In a room only the host can change it. The value is also kept for offline play.
func set_minutes(value: int) -> void:
    if in_room() and not hosting:
        return
    var v: int = clampi(value, 1, 30)
    GameManager.lan_match_minutes = v
    GameManager.save_settings()
    if hosting:
        room_minutes = v
        _push_lobby()


## Opens a room on this device. Uses the first free port in PORT_CANDIDATES.
func host_room() -> bool:
    leave_room()
    var peer: ENetMultiplayerPeer = null
    var err: int = OK
    for port in PORT_CANDIDATES:
        var candidate := ENetMultiplayerPeer.new()
        err = candidate.create_server(port, MAX_PLAYERS)
        if err == OK:
            peer = candidate
            room_port = port
            break
    if peer == null:
        status_changed.emit("Could not open a game port (error %d). Close other copies of the game and network apps, then try again." % err)
        return false
    multiplayer.multiplayer_peer = peer
    hosting = true
    room_code = "%04d" % randi_range(0, 9999)
    room_minutes = GameManager.lan_match_minutes
    players = {multiplayer.get_unique_id(): my_name()}
    _send = PacketPeerUDP.new()
    _send.set_broadcast_enabled(true)
    _broadcast_timer = 0.0
    status_changed.emit("Room %s is open on port %d. Searching for players..." % [room_code, room_port])
    lobby_changed.emit()
    return true


func set_mode(index: int) -> void:
    if in_room() and not hosting:
        return
    room_mode = index
    if hosting:
        _push_lobby()


func set_map(index: int) -> void:
    if in_room() and not hosting:
        return
    room_map = index
    if hosting:
        _push_lobby()


## Every address a room is announced to: the fixed hotspot addresses, plus the broadcast address
## of each local IPv4 subnet, since a phone hotspot can pick its own range.
func _broadcast_targets() -> Array[String]:
    var targets: Array[String] = []
    for addr in BROADCAST_ADDRESSES:
        targets.append(addr)
    for laddr in IP.get_local_addresses():
        var s: String = String(laddr)
        var parts: PackedStringArray = s.split(".")
        if parts.size() != 4 or s.begins_with("127.") or s.begins_with("169.254."):
            continue
        var bcast: String = "%s.%s.%s.255" % [parts[0], parts[1], parts[2]]
        if not targets.has(bcast):
            targets.append(bcast)
    return targets


func _broadcast_room() -> void:
    var info := {"tag": ROOM_TAG, "code": room_code, "name": my_name(),
        "mode": room_mode, "map": room_map, "players": players.size(), "port": room_port}
    var bytes: PackedByteArray = JSON.stringify(info).to_utf8_buffer()
    for addr in _broadcast_targets():
        _send.set_dest_address(addr, DISCOVERY_PORT)
        _send.put_packet(bytes)


## Listens for room broadcasts on this network. Works on a phone hotspot too.
func start_search() -> void:
    if hosting:
        return
    if _listen == null:
        _listen = PacketPeerUDP.new()
        if _listen.bind(DISCOVERY_PORT, "*") != OK:
            _listen = null
            status_changed.emit("Could not listen for rooms. Join with the host IP instead.")
            return
    status_changed.emit("Searching for rooms...")


func stop_search() -> void:
    if _listen != null:
        _listen.close()
        _listen = null
    rooms.clear()


func _read_rooms() -> void:
    while _listen.get_available_packet_count() > 0:
        var pkt: PackedByteArray = _listen.get_packet()
        var ip: String = _listen.get_packet_ip()
        var data: Variant = JSON.parse_string(pkt.get_string_from_utf8())
        if typeof(data) != TYPE_DICTIONARY or String(data.get("tag", "")) != ROOM_TAG:
            continue
        var code: String = String(data.get("code", ""))
        var port: int = int(data.get("port", GAME_PORT))
        rooms[code] = {"address": "%s:%d" % [ip, port], "info": data, "seen": Time.get_ticks_msec()}
        rooms_changed.emit()


func _drop_old_rooms() -> void:
    var now := Time.get_ticks_msec()
    var gone: Array = []
    for code in rooms:
        if now - int(rooms[code]["seen"]) > ROOM_TIMEOUT_MS:
            gone.append(code)
    if gone.is_empty():
        return
    for code in gone:
        rooms.erase(code)
    rooms_changed.emit()


## Joins a room by its 4-digit ID, using the room list from the search.
func join_code(code: String) -> bool:
    if not rooms.has(code):
        status_changed.emit("Room %s not found yet. Check the hotspot or Wi-Fi, then search again." % code)
        return false
    return join_room(String(rooms[code]["address"]))


## Joins a host by IP, or by "IP:port" when the room is on another port.
## Use this when broadcasts are blocked, as some hotspots do.
func join_room(address: String) -> bool:
    leave_room()
    var parts := address.strip_edges().split(":")
    var ip: String = parts[0]
    var port: int = GAME_PORT
    if parts.size() > 1 and parts[1].is_valid_int():
        port = parts[1].to_int()
    var peer := ENetMultiplayerPeer.new()
    if peer.create_client(ip, port) != OK:
        status_changed.emit("Could not reach %s." % address)
        return false
    multiplayer.multiplayer_peer = peer
    status_changed.emit("Connecting to %s..." % address)
    return true


func leave_room() -> void:
    if in_room():
        multiplayer.multiplayer_peer.close()
    multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
    hosting = false
    room_code = ""
    players.clear()
    _send = null
    net_match = false
    scores.clear()
    _clear_avatars()
    lobby_changed.emit()
    online = false
    online_room_id = -1
    online_kill_target = 0
    _search_mode = -1
    queue_count = 0
    queue_changed.emit(0, 0)


## Starts the chosen map. The host starts it on every phone in the room. With no room open, PLAY OFFLINE
## runs a match alone. A player who joined someone else's room cannot start the match.
func start_match() -> void:
    if hosting:
        var order: Array = [multiplayer.get_unique_id()]
        for pid in multiplayer.get_peers():
            order.append(pid)
        order.sort()
        _start_match.rpc(room_map, order, room_minutes)
    elif not in_room():
        _begin_map(room_map, [], GameManager.lan_match_minutes)


@rpc("authority", "call_local", "reliable")
func _start_match(map_index: int, order: Array, minutes: int) -> void:
    _begin_map(map_index, order, minutes)


## Room matches are players only (no bots) and share positions and hits. They use practice rules: no kill limit and
## no death limit. The host's match time ends them, and the most kills wins. Offline matches are players only too,
## and end when the chosen match time runs out.
func _begin_map(map_index: int, order: Array, minutes: int) -> void:
    var path: String = String(MAPS[clampi(map_index, 0, MAPS.size() - 1)]["path"])
    net_match = in_room()
    spawn_order = order
    scores.clear()
    var duration: float = float(clampi(minutes, 1, 30)) * 60.0
    if net_match:
        for pid in order:
            scores[int(pid)] = {"kills": 0, "deaths": 0}
        GameManager.begin_match(path, true, 0, duration, true)
    else:
        GameManager.begin_match(path, false, 0, duration)


# ---------------------------------------------------------------- match: avatars, positions, hits

## A match map calls this once it is ready. The other phones' players are added under it.
func enter_match(root: Node3D) -> void:
    _clear_avatars()
    _match_root = root
    _pose_timer = 0.0


## A match map calls this when it is left, so nothing from it is kept.
func leave_match(root: Node3D) -> void:
    if root != _match_root:
        return
    _clear_avatars()
    _match_root = null


func _clear_avatars() -> void:
    for pid in _avatars.keys():
        var av = _avatars[pid]
        if is_instance_valid(av):
            av.queue_free()
    _avatars.clear()
    _clear_remote_drops()


func _avatar_for(pid: int) -> RemotePlayer:
    if not is_instance_valid(_match_root):
        return null
    if _avatars.has(pid) and is_instance_valid(_avatars[pid]):
        return _avatars[pid] as RemotePlayer
    var av := RemotePlayer.new()
    av.setup(pid, name_of(pid))
    _match_root.add_child(av)
    _avatars[pid] = av
    return av


func name_of(pid: int) -> String:
    if pid == multiplayer.get_unique_id():
        return my_name()
    return String(players.get(pid, "OP"))


## The other phone's player that a shot or blast collider belongs to, or null.
## The hit zones are fitted to the rig's bones (see HitZones), so the collider's direct parent is a bone, not the
## RemotePlayer. Walk up the tree until the RemotePlayer is found.
func remote_of_collider(col: Object) -> RemotePlayer:
    if not (col is Node) or not (col as Node).has_meta("net_peer"):
        return null
    var n: Node = col as Node
    while n != null:
        if n is RemotePlayer:
            return n as RemotePlayer
        n = n.get_parent()
    return null


## Spawn point for this phone. The host sends the order when PLAY is pressed, so every phone agrees on it.
func my_spawn_index(count: int) -> int:
    var i: int = spawn_order.find(multiplayer.get_unique_id())
    if i < 0:
        return randi() % maxi(1, count)
    return i % maxi(1, count)


## Where a player first appears in a room or online match. Every phone works this out from the same spawn order and
## spots, so they all agree. The spots are put in an order where each one is as far as possible from the ones before
## it, and each player takes the spot at their place in the order, so players do not start next to each other.
## Returns {"position": Vector3, "yaw": float}. The yaw turns the player to face the middle of the map.
func start_spot(spots: Array[Vector3]) -> Dictionary:
    var ordered: Array[Vector3] = _spread_order(spots)
    var pos: Vector3 = ordered[my_spawn_index(ordered.size())]
    return {"position": pos, "yaw": _yaw_facing(_center(spots) - pos)}


## Where a player respawns in a room or online match. It picks the spot farthest from the living players, and turns the
## player to face away from the nearest one, so a new life does not start in front of an enemy. Among the best spots it
## picks at random, so the spawn is not predictable. Returns {"position": Vector3, "yaw": float}.
func pick_respawn(spots: Array[Vector3]) -> Dictionary:
    var live: Array[Vector3] = []
    for pid in _avatars.keys():
        var av = _avatars[pid]
        if is_instance_valid(av) and av.alive:
            live.append((av as Node3D).global_position)
    var spot_dist: Array[float] = []
    var best_dist: float = 0.0
    for sp in spots:
        var d: float = 1000.0
        for e in live:
            d = minf(d, sp.distance_to(e))
        spot_dist.append(d)
        best_dist = maxf(best_dist, d)
    var choices: Array[Vector3] = []
    for i in spots.size():
        if spot_dist[i] >= best_dist * 0.8:
            choices.append(spots[i])
    var pos: Vector3 = choices[randi() % choices.size()]
    var yaw: float = 0.0
    if not live.is_empty():
        var nearest: Vector3 = live[0]
        for e in live:
            if pos.distance_to(e) < pos.distance_to(nearest):
                nearest = e
        yaw = _yaw_facing(pos - nearest)
    return {"position": pos, "yaw": yaw}


## The spots in an order where each one is as far as possible from the ones before it (farthest point first).
func _spread_order(spots: Array[Vector3]) -> Array[Vector3]:
    var left: Array[Vector3] = []
    left.assign(spots)
    var ordered: Array[Vector3] = [left.pop_front()]
    while not left.is_empty():
        var best_i: int = 0
        var best_d: float = -1.0
        for i in left.size():
            var d: float = INF
            for o in ordered:
                d = minf(d, left[i].distance_to(o))
            if d > best_d:
                best_d = d
                best_i = i
        ordered.append(left.pop_at(best_i))
    return ordered


func _center(spots: Array[Vector3]) -> Vector3:
    var total: Vector3 = Vector3.ZERO
    for s in spots:
        total += s
    return total / float(maxi(1, spots.size()))


## Yaw that turns the player's forward (-Z) toward dir on the flat ground. Zero when dir has no flat direction.
func _yaw_facing(dir: Vector3) -> float:
    if Vector2(dir.x, dir.z).length() < 0.01:
        return 0.0
    return atan2(-dir.x, -dir.z)


## Called wherever a blast happens. Other phones' players inside the blast take damage on their own phone.
func explosion_hits(center: Vector3, radius: float, max_damage: float, label: String) -> void:
    if not net_match or not in_room():
        return
    for pid in _avatars.keys():
        var av = _avatars[pid]
        if not is_instance_valid(av) or not av.alive:
            continue
        var dp: float = av.global_position.distance_to(center)
        if dp < radius:
            report_hit(int(pid), max_damage * 0.68 * (1.0 - (dp / radius) * 0.75), false, label, center)


## Shooter side. The victim's phone applies the damage. A phone that is not the host sends it through the host.
func report_hit(victim: int, dmg: float, is_head: bool, weapon: String, shooter_pos: Vector3) -> void:
    if not net_match or not in_room():
        return
    if multiplayer.is_server():
        _route_hit(victim, multiplayer.get_unique_id(), dmg, is_head, weapon, shooter_pos)
    else:
        _c2h_hit.rpc_id(1, victim, dmg, is_head, weapon, shooter_pos)


func _route_hit(victim: int, shooter: int, dmg: float, is_head: bool, weapon: String, shooter_pos: Vector3) -> void:
    if victim == multiplayer.get_unique_id():
        _apply_hit(shooter, dmg, is_head, weapon, shooter_pos)
    elif _relay_peers_of(shooter).has(victim):
        _h2c_hit.rpc_id(victim, shooter, dmg, is_head, weapon, shooter_pos)


## Runs on the victim's phone.
func _apply_hit(shooter: int, dmg: float, is_head: bool, weapon: String, shooter_pos: Vector3) -> void:
    var pl = GameManager.player_ref
    if pl == null or not is_instance_valid(pl) or not GameManager.match_active:
        return
    if pl.respawn_timer > 0.0:
        return
    # The shooter is the killer. The weapon is the label the shot was fired with (a grenade reports "M67 FRAG").
    pl.take_damage(dmg, shooter_pos, name_of(shooter), weapon)
    if pl.respawn_timer > 0.0:
        _announce_death(shooter, weapon, is_head)


func _announce_death(shooter: int, weapon: String, is_head: bool) -> void:
    if multiplayer.is_server():
        _broadcast_death(multiplayer.get_unique_id(), shooter, weapon, is_head)
    else:
        _c2h_death.rpc_id(1, shooter, weapon, is_head)


## Host only: everyone learns who died and who killed them.
func _broadcast_death(victim: int, shooter: int, weapon: String, is_head: bool) -> void:
    if dedicated:
        _server_death(victim, shooter, weapon, is_head)
        return
    _h2c_death.rpc(victim, shooter, weapon, is_head)
    _on_death_event(victim, shooter, weapon, is_head)


func _on_death_event(victim: int, shooter: int, weapon: String, is_head: bool) -> void:
    var me: int = multiplayer.get_unique_id()
    # Every phone gets every death, so the scoreboard is the same on all of them.
    if net_match:
        if shooter != victim:
            _add_stat(shooter, "kills")
        _add_stat(victim, "deaths")
        scores_changed.emit()
    if victim != me:
        var av = _avatars.get(victim)
        if av != null and is_instance_valid(av):
            av.set_alive(false)
        if shooter == me:
            var kill_at: Vector3 = (av as Node3D).global_position if (av != null and is_instance_valid(av)) else Vector3.INF
            var victim_node: Node3D = (av as Node3D) if (av != null and is_instance_valid(av)) else null
            GameManager.register_player_kill(name_of(victim), weapon, is_head, kill_at, victim_node)
            _send_kill_fx(victim, kill_at, weapon, is_head)
        else:
            GameManager.killfeed_added.emit(name_of(shooter), name_of(victim), weapon, is_head, false)


## One player's stats in the room match. Created the first time the player is named.
func _stat(pid: int) -> Dictionary:
    if not scores.has(pid):
        scores[pid] = {"kills": 0, "deaths": 0}
    return scores[pid]


func _add_stat(pid: int, key: String) -> void:
    var s: Dictionary = _stat(pid)
    s[key] = int(s[key]) + 1


## Scoreboard rows for the HUD: most kills first, then fewest deaths.
func scoreboard() -> Array:
    var rows: Array = []
    for pid in scores.keys():
        var s: Dictionary = scores[pid]
        rows.append({"pid": int(pid), "name": name_of(int(pid)), "kills": int(s["kills"]), "deaths": int(s["deaths"])})
    rows.sort_custom(func(a, b): return (a["kills"] > b["kills"]) if (a["kills"] != b["kills"]) else (a["deaths"] < b["deaths"]))
    return rows


## Called by GameManager when the timer runs out in a room match. The most kills wins; a tie counts as a win.
func finish_on_time() -> void:
    # Online matches end when the server says so, so every phone agrees on the winner.
    if online:
        return
    var me: int = multiplayer.get_unique_id()
    var mine: int = int(_stat(me)["kills"])
    var best_other: int = 0
    for pid in scores.keys():
        if int(pid) != me:
            best_other = maxi(best_other, int(scores[pid]["kills"]))
    GameManager.finish_match(mine >= best_other)


## Every phone in a match sends its position about 20 times a second.
func _send_pose_if_due(delta: float) -> void:
    if not net_match or not in_room() or not is_instance_valid(_match_root):
        return
    _pose_timer -= delta
    if _pose_timer > 0.0:
        return
    _pose_timer = POSE_INTERVAL
    var pl = GameManager.player_ref
    if pl == null or not is_instance_valid(pl):
        return
    var alive: bool = pl.health > 0.0 and pl.respawn_timer <= 0.0
    var yaw: float = pl.rotation.y
    var pitch: float = pl.head.rotation.x
    var stance: String = pl.net_stance()
    var wid: String = String(pl.active_weapon)
    if multiplayer.is_server():
        _h2c_pose.rpc(multiplayer.get_unique_id(), pl.global_position, yaw, pitch, stance, alive, wid)
    else:
        _c2h_pose.rpc_id(1, pl.global_position, yaw, pitch, stance, alive, wid)


func _apply_pose(pid: int, p: Vector3, yaw: float, pitch: float, stance: String, alive: bool, wid: String) -> void:
    if pid == multiplayer.get_unique_id():
        return
    var av: RemotePlayer = _avatar_for(pid)
    if av != null:
        av.push_pose(p, yaw, pitch, stance, alive, wid)


# ---------------------------------------------------------------- network messages
# Phones only talk to the host. "c2h" messages go from a phone to the host. "h2c" messages come from the host.

@rpc("any_peer", "unreliable_ordered")
func _c2h_pose(p: Vector3, yaw: float, pitch: float, stance: String, alive: bool, wid: String) -> void:
    if not multiplayer.is_server():
        return
    var sender: int = multiplayer.get_remote_sender_id()
    _apply_pose(sender, p, yaw, pitch, stance, alive, wid)
    for pid in _relay_peers_of(sender):
        if pid != sender:
            _h2c_pose.rpc_id(pid, sender, p, yaw, pitch, stance, alive, wid)


@rpc("authority", "call_remote", "unreliable_ordered")
func _h2c_pose(sender: int, p: Vector3, yaw: float, pitch: float, stance: String, alive: bool, wid: String) -> void:
    _apply_pose(sender, p, yaw, pitch, stance, alive, wid)


@rpc("any_peer", "reliable")
func _c2h_hit(victim: int, dmg: float, is_head: bool, weapon: String, shooter_pos: Vector3) -> void:
    if not multiplayer.is_server():
        return
    _route_hit(victim, multiplayer.get_remote_sender_id(), dmg, is_head, weapon, shooter_pos)


@rpc("authority", "call_remote", "reliable")
func _h2c_hit(shooter: int, dmg: float, is_head: bool, weapon: String, shooter_pos: Vector3) -> void:
    _apply_hit(shooter, dmg, is_head, weapon, shooter_pos)


@rpc("any_peer", "reliable")
func _c2h_death(shooter: int, weapon: String, is_head: bool) -> void:
    if not multiplayer.is_server():
        return
    _broadcast_death(multiplayer.get_remote_sender_id(), shooter, weapon, is_head)


@rpc("authority", "call_remote", "reliable")
func _h2c_death(victim: int, shooter: int, weapon: String, is_head: bool) -> void:
    _on_death_event(victim, shooter, weapon, is_head)


func _on_connected() -> void:
    if online:
        _online_retries = 0
        _c2s_set_name.rpc_id(1, my_name())
        status_changed.emit("Connected to the online server.")
        if _pending_online.is_valid():
            var action: Callable = _pending_online
            _pending_online = Callable()
            action.call()
        if _search_mode >= 0:
            _c2s_queue.rpc_id(1, _search_mode, my_name())
        return
    status_changed.emit("Connected. Waiting for the host...")
    _register.rpc_id(1, my_name())


@rpc("any_peer", "reliable")
func _register(name_text: String) -> void:
    if not multiplayer.is_server():
        return
    players[multiplayer.get_remote_sender_id()] = name_text
    _push_lobby()


func _push_lobby() -> void:
    _sync_lobby.rpc({"code": room_code, "mode": room_mode, "map": room_map, "minutes": room_minutes, "players": players})
    lobby_changed.emit()


@rpc("authority", "call_local", "reliable")
func _sync_lobby(state: Dictionary) -> void:
    room_code = String(state["code"])
    room_mode = int(state["mode"])
    room_map = int(state["map"])
    room_minutes = int(state.get("minutes", room_minutes))
    players = state["players"]
    lobby_changed.emit()


func _on_peer_disconnected(id: int) -> void:
    if dedicated:
        _server_leave(id)
        _s_names.erase(id)
        return
    var av = _avatars.get(id)
    if av != null and is_instance_valid(av):
        av.queue_free()
    _avatars.erase(id)
    if hosting and players.has(id):
        players.erase(id)
        _push_lobby()


func _on_connection_failed() -> void:
    var was_online: bool = online
    var pending: Callable = _pending_online
    _pending_online = Callable()
    private_room = {}
    private_changed.emit({})
    var wanted: int = _search_mode
    leave_room()
    if was_online and (wanted >= 0 or pending.is_valid()) and _online_retries < ONLINE_RETRIES:
        _online_retries += 1
        _retry_mode = wanted
        _retry_action = pending
        _retry_pending = true
        status_changed.emit("The online server is starting up. Trying again (%d of %d)..." % [_online_retries, ONLINE_RETRIES])
        get_tree().create_timer(ONLINE_RETRY_SECONDS).timeout.connect(_retry_online)
        return
    if was_online:
        status_changed.emit("Could not reach the online server. Check the address, and that the server is running.")
        return
    status_changed.emit("Could not connect. Check the hotspot or Wi-Fi, or type the host IP.")


func _on_server_disconnected() -> void:
    var was_online: bool = online
    private_room = {}
    private_changed.emit({})
    var was_playing: bool = online_room_id >= 0
    # End the match before leaving, so the result screen still knows it is an online match.
    if was_online and was_playing and GameManager.match_active:
        GameManager.finish_match(false)
    leave_room()
    status_changed.emit("Lost the connection to the online server." if was_online else "The host left the room.")


# ---------------------------------------------------------------- visuals: shots, grenades, air drops, barrels
# The phone where something happens sends it to the host, and the host relays it to every other phone. Only the
# phone where a blast or hit happened applies the damage. The other phones show the effect and skip the damage,
# so nothing is counted twice.

var _remote_drops: Dictionary = {}  # sender pid -> AirDrop shown on this phone


## Sends a visual event to every other phone. Offline play sends nothing.
func send_event(kind: String, data: Dictionary) -> void:
    if not net_match or not in_room():
        return
    if multiplayer.is_server():
        for pid in multiplayer.get_peers():
            _h2c_event.rpc_id(pid, multiplayer.get_unique_id(), kind, data)
    else:
        _c2h_event.rpc_id(1, kind, data)


@rpc("any_peer", "reliable")
func _c2h_event(kind: String, data: Dictionary) -> void:
    if not multiplayer.is_server():
        return
    var sender: int = multiplayer.get_remote_sender_id()
    _on_visual_event(sender, kind, data)
    for pid in _relay_peers_of(sender):
        if pid != sender:
            _h2c_event.rpc_id(pid, sender, kind, data)


@rpc("authority", "call_remote", "reliable")
func _h2c_event(sender: int, kind: String, data: Dictionary) -> void:
    _on_visual_event(sender, kind, data)


func _on_visual_event(sender: int, kind: String, data: Dictionary) -> void:
    if sender == multiplayer.get_unique_id() or not is_instance_valid(_match_root):
        return
    match kind:
        "shot":
            _show_shot(data)
            var shooter_av = _avatars.get(sender)
            if shooter_av != null and is_instance_valid(shooter_av):
                (shooter_av as RemotePlayer).show_fire()
        "killfx":
            _show_kill_fx(data)
        "grenade":
            _show_grenade(data)
        "airdrop":
            _show_drop(sender, data)
        "airdrop_taken":
            _free_drop(sender)


## This phone fired: muzzle position, where each pellet or bullet ended, and the weapon id.
func shot_fired(muzzle: Vector3, ends: Array, wid: String) -> void:
    send_event("shot", {"muzzle": muzzle, "ends": ends, "wid": wid})


## This phone threw a grenade: where it left the hand and its starting velocity.
func grenade_thrown(pos: Vector3, vel: Vector3) -> void:
    send_event("grenade", {"pos": pos, "vel": vel})


## This phone called an air drop at a ground point.
func airdrop_called(ground: Vector3) -> void:
    send_event("airdrop", {"ground": ground})


## This phone took its air drop, so other phones remove their copy.
func airdrop_taken() -> void:
    send_event("airdrop_taken", {})


## This phone scored a kill on another player: tell the other phones which effect to draw where they went down,
## so everyone sees the killer's equipped kill effect (and the sniper's kill animation), not only the killer.
func _send_kill_fx(victim: int, at: Vector3, weapon: String, is_head: bool) -> void:
    if not at.is_finite():
        return
    var fx: String = GameManager.equipped_fx
    var is_sniper: bool = weapon == "SNIPER"
    if fx == "" and not is_sniper:
        return
    var muzzle: Vector3 = at + Vector3(0.0, 1.2, -1.0)
    if is_sniper:
        var pl = GameManager.player_ref
        if pl != null and is_instance_valid(pl):
            var vms: Dictionary = pl.get("viewmodels") as Dictionary
            if vms != null and vms.has("sniper"):
                muzzle = (vms["sniper"] as WeaponRig).get_muzzle_position()
    send_event("killfx", {"victim": victim, "at": at, "fx": fx, "sniper": is_sniper, "head": is_head, "muzzle": muzzle})


## Another phone scored a kill: draw its kill effect where the victim went down. Respects this phone's graphics preset.
func _show_kill_fx(d: Dictionary) -> void:
    if not is_instance_valid(_match_root) or not (d.get("at") is Vector3):
        return
    var at: Vector3 = d["at"] as Vector3
    if not at.is_finite():
        return
    var victim_node: Node3D = null
    var vid: int = int(d.get("victim", 0))
    if vid != multiplayer.get_unique_id():
        var av = _avatars.get(vid)
        if av != null and is_instance_valid(av):
            victim_node = av as Node3D
    var fx: String = String(d.get("fx", ""))
    if fx != "" and GameManager.kill_fx_on():
        KillFx3D.play(_match_root, fx, at, victim_node)
    if bool(d.get("sniper", false)) and GameManager.sniper_anim_on() and (d.get("muzzle") is Vector3):
        SniperKillFx.play(_match_root, d["muzzle"] as Vector3, at, bool(d.get("head", false)), _match_root.get_viewport().get_camera_3d())


func _show_shot(d: Dictionary) -> void:
    var specs: Dictionary = WeaponData.get_all()
    var wid: String = String(d.get("wid", ""))
    if not specs.has(wid):
        return
    var root: Node3D = _match_root
    var muzzle: Vector3 = d["muzzle"] as Vector3
    AudioManager.play_sfx_3d(String((specs[wid] as Dictionary)["sfx"]), muzzle, root, -4.0)
    for e in d["ends"]:
        var end_pt: Vector3 = e as Vector3
        VfxManager.spawn_tracer(root, muzzle, end_pt, Color("ffe09a"))
        VfxManager.spawn_impact(root, end_pt, Color("d8c4a0"), 2)


func _show_grenade(d: Dictionary) -> void:
    var ps: PackedScene = load("res://scenes/grenade.tscn") as PackedScene
    var g: FragGrenade = ps.instantiate() as FragGrenade
    g.visual_only = true
    _match_root.add_child(g)
    g.global_position = d["pos"] as Vector3
    g.linear_velocity = d["vel"] as Vector3


func _show_drop(sender: int, d: Dictionary) -> void:
    _free_drop(sender)
    var drop := AirDrop.new()
    _match_root.add_child(drop)
    drop.begin(d["ground"] as Vector3)
    _remote_drops[sender] = drop


func _free_drop(sender: int) -> void:
    if _remote_drops.has(sender):
        var old = _remote_drops[sender]
        if is_instance_valid(old):
            (old as Node).queue_free()
        _remote_drops.erase(sender)


func _clear_remote_drops() -> void:
    for pid in _remote_drops.keys():
        _free_drop(int(pid))


# ---------------------------------------------------------------- online: 1v1 and free for all on your own server
# The server is this same project, run headless on a VPS (see README_ONLINE.md). It loads no map. It keeps one queue per
# mode, starts a room when enough players are waiting, times every match, counts the kills and sends positions, shots and
# events only to the other players in the same room. A finished 1v1 goes to the leaderboard server. The phones play an
# online match like a LAN room match, but the server decides the winner.


func _dedicated_requested() -> bool:
    return "--dedicated" in OS.get_cmdline_user_args()


## Runs on the server: godot --headless --path <project folder> -- --dedicated --port=7790
## The online server speaks WebSocket, so it runs on Render too (see render/ and README_ONLINE.md).
func _start_dedicated() -> void:
    var port: int = OnlineConfig.SERVER_PORT
    for arg in OS.get_cmdline_user_args():
        if String(arg).begins_with("--port="):
            port = String(arg).substr(7).to_int()
    var peer := WebSocketMultiplayerPeer.new()
    var err: int = peer.create_server(port)
    if err != OK:
        push_error("[online] Could not open WebSocket port %d (error %d). Is another program using it?" % [port, err])
        return
    dedicated = true
    multiplayer.multiplayer_peer = peer
    Engine.max_fps = 30
    print("[online] Server is listening on WebSocket port %d (max %d players)." % [port, ONLINE_MAX_CLIENTS])


## WebSocket has no player limit of its own, so the server turns away players above ONLINE_MAX_CLIENTS.
func _on_peer_connected(id: int) -> void:
    if not dedicated:
        return
    if multiplayer.get_peers().size() > ONLINE_MAX_CLIENTS:
        print("[online] Room is full on the server, turning away peer %d." % id)
        multiplayer.multiplayer_peer.disconnect_peer(id)


## Who receives this phone's positions, shots and events. On a LAN host that is every phone. On the online server it is
## only the other phones in the same room.
func _relay_peers_of(pid: int) -> Array:
    var peers: Array = []
    if not dedicated:
        for other in multiplayer.get_peers():
            peers.append(other)
        return peers
    if not _room_of.has(pid):
        return peers
    var rid: int = int(_room_of[pid])
    if not _s_rooms.has(rid):
        return peers
    var room: Dictionary = _s_rooms[rid]
    for member in room["members"]:
        peers.append(member)
    return peers


## True while this phone is searching for a match.
func searching() -> bool:
    return _search_mode >= 0


## Connects this phone to the online server. address is a WebSocket address: wss://name.onrender.com for Render
## (TLS, port 443), or ws://IP:7790 for your own server. A bare name is taken as wss://name.
func online_connect(address: String) -> bool:
    leave_room()
    var text: String = address.strip_edges()
    if text == "":
        status_changed.emit("Type the server address first.")
        return false
    if not (text.begins_with("ws://") or text.begins_with("wss://")):
        text = "wss://" + text
    var peer := WebSocketMultiplayerPeer.new()
    peer.handshake_timeout = ONLINE_HANDSHAKE_SECONDS
    if peer.create_client(text) != OK:
        status_changed.emit("Could not reach the online server at %s." % text)
        return false
    multiplayer.multiplayer_peer = peer
    online = true
    _online_address = text
    status_changed.emit("Connecting to the online server...")
    return true


## Puts this phone in the queue for a mode (0 = 1V1, 1 = FREE FOR ALL). Connects first when it is not connected yet.
func find_online_match(mode: int, address: String) -> bool:
    _retry_mode = -1
    _retry_pending = false
    _retry_action = Callable()
    if not private_room.is_empty():
        private_room = {}
        private_changed.emit({})
    _online_retries = 0
    var m: int = clampi(mode, 0, ONLINE_RULES.size() - 1)
    var st: int = _peer_status()
    if st == MultiplayerPeer.CONNECTION_CONNECTED:
        _search_mode = m
        _c2s_queue.rpc_id(1, m, my_name())
    elif st == MultiplayerPeer.CONNECTION_CONNECTING:
        _search_mode = m
    else:
        if not online_connect(address):
            return false
        _search_mode = m
    status_changed.emit("Searching for a %s match..." % mode_name(m))
    return true


## Tries the online server again after a failed attempt, if the phone is still searching for a match.
func _retry_online() -> void:
    if not _retry_pending:
        return
    _retry_pending = false
    var mode: int = _retry_mode
    var action: Callable = _retry_action
    _retry_mode = -1
    _retry_action = Callable()
    if online_connect(_online_address):
        if mode >= 0:
            _search_mode = mode
        if action.is_valid():
            _pending_online = action


## Takes this phone out of the queue. It stays connected to the server.
func cancel_online_search() -> void:
    _search_mode = -1
    _retry_mode = -1
    _retry_pending = false
    _retry_action = Callable()
    queue_count = 0
    queue_changed.emit(0, 0)
    if _peer_status() == MultiplayerPeer.CONNECTION_CONNECTED:
        _c2s_dequeue.rpc_id(1)


## Leaves the online lobby: stops searching and closes the connection. Do not call it during a match.
func leave_online() -> void:
    cancel_online_search()
    private_room = {}
    private_changed.emit({})
    if online:
        leave_room()


## Leaves the online match on the server now. The server counts that as a forfeit.
func forfeit_online() -> void:
    if online_room_id < 0:
        return
    online_room_id = -1
    net_match = false
    if _peer_status() == MultiplayerPeer.CONNECTION_CONNECTED:
        _c2s_leave_match.rpc_id(1)
    GameManager.match_active = false


func _peer_status() -> int:
    if not online or multiplayer.multiplayer_peer == null:
        return -1
    return multiplayer.multiplayer_peer.get_connection_status()


func _on_match_over(_victory: bool) -> void:
    if online:
        net_match = false


# ---- server: runs every frame on the dedicated server


## Every frame on the server: starts the rooms that are ready and ends the matches whose time is up.
func _server_tick(delta: float) -> void:
    for mode in range(ONLINE_RULES.size()):
        _server_fill_mode(mode)
    for rid in _s_rooms.keys():
        if not _s_rooms.has(rid):
            continue
        var room: Dictionary = _s_rooms[rid]
        room["time_left"] = float(room["time_left"]) - delta
        if float(room["time_left"]) <= 0.0:
            _server_end_room(int(rid), _room_winner(room))


## Starts as many rooms as the queue allows. A mode starts when its minimum is waiting, and either its maximum has
## joined or the first player has waited the mode's wait time.
func _server_fill_mode(mode: int) -> void:
    var rule: Dictionary = ONLINE_RULES[mode]
    var q: Array = _queues[mode]
    var min_n: int = int(rule["min"])
    var max_n: int = int(rule["max"])
    var waited: int = Time.get_ticks_msec() - int(_queue_since[mode])
    while q.size() >= min_n and (q.size() >= max_n or waited >= int(rule["wait_ms"])):
        _server_start_room(mode)
        waited = Time.get_ticks_msec() - int(_queue_since[mode])


func _server_start_room(mode: int) -> void:
    var rule: Dictionary = ONLINE_RULES[mode]
    var q: Array = _queues[mode]
    var count: int = mini(q.size(), int(rule["max"]))
    var members: Array = []
    for i in range(count):
        members.append(int(q.pop_front()))
    _queue_since[mode] = Time.get_ticks_msec() if not q.is_empty() else 0
    _server_open_room(mode, members, int(rule["minutes"]), int(rule["kills"]), true)


## Starts a room for these players with these settings. Private rooms pass ranked = false, so they stay off the leaderboard.
func _server_open_room(mode: int, members: Array, minutes: int, kill_target: int, ranked: bool) -> void:
    var rid: int = _next_room_id
    _next_room_id += 1
    var names: Dictionary = {}
    var scores: Dictionary = {}
    for pid in members:
        names[pid] = String(_s_names.get(pid, "OP"))
        scores[pid] = {"kills": 0, "deaths": 0}
        _room_of[pid] = rid
    var map_index: int = randi() % MAPS.size()
    var room: Dictionary = {
        "mode": mode,
        "map": map_index,
        "minutes": minutes,
        "kill_target": kill_target,
        "members": members,
        "names": names,
        "scores": scores,
        "time_left": float(minutes) * 60.0,
        "match_id": "m%d%d%d" % [int(Time.get_unix_time_from_system()), rid, randi() % 100000],
        "ranked": ranked,
    }
    _s_rooms[rid] = room
    print("[online] Room %d started: %s with %d players on %s." % [rid, mode_name(mode), members.size(), map_name(map_index)])
    for pid in members:
        _s2c_match_start.rpc_id(int(pid), rid, mode, map_index, minutes, kill_target, members, names)


## A kill or death in a room. Every player in the room gets the death, and a 1v1 ends at its kill target.
func _server_death(victim: int, shooter: int, weapon: String, is_head: bool) -> void:
    if not _room_of.has(victim):
        return
    var rid: int = int(_room_of[victim])
    if not _s_rooms.has(rid):
        return
    var room: Dictionary = _s_rooms[rid]
    var scores: Dictionary = room["scores"]
    if shooter != victim and not scores.has(shooter):
        shooter = victim
    if shooter != victim:
        _add_room_stat(scores, shooter, "kills")
    _add_room_stat(scores, victim, "deaths")
    for pid in room["members"]:
        _h2c_death.rpc_id(int(pid), victim, shooter, weapon, is_head)
    var target: int = int(room["kill_target"])
    if target > 0 and shooter != victim and int((scores[shooter] as Dictionary)["kills"]) >= target:
        _server_end_room(rid, shooter)


func _add_room_stat(scores: Dictionary, pid: int, key: String) -> void:
    var s: Dictionary = scores[pid]
    s[key] = int(s[key]) + 1


## The winner of a room: most kills, then fewest deaths. A dead heat is a draw, returned as -1.
func _room_winner(room: Dictionary) -> int:
    var scores: Dictionary = room["scores"]
    var best: int = -1
    var best_kills: int = -1
    var best_deaths: int = 0
    var tie: bool = false
    for pid in scores.keys():
        var s: Dictionary = scores[pid]
        var k: int = int(s["kills"])
        var d: int = int(s["deaths"])
        if k > best_kills or (k == best_kills and d < best_deaths):
            best = int(pid)
            best_kills = k
            best_deaths = d
            tie = false
        elif k == best_kills and d == best_deaths:
            tie = true
    return -1 if tie else best


func _server_end_room(rid: int, winner: int) -> void:
    if not _s_rooms.has(rid):
        return
    var room: Dictionary = _s_rooms[rid]
    _s_rooms.erase(rid)
    var members: Array = room["members"]
    for pid in members:
        _room_of.erase(int(pid))
    print("[online] Room %d is over. Winner peer: %d (-1 means a draw)." % [rid, winner])
    _post_result(room, winner)
    for pid in members:
        _s2c_match_end.rpc_id(int(pid), rid, winner)


## A player left: from the queue, or from a room. The players left in a room are told, and a room with fewer than two
## players left ends with the last one as the winner.
func _server_leave(pid: int) -> void:
    _dequeue(pid)
    _lobby_leave(pid)
    if not _room_of.has(pid):
        return
    var rid: int = int(_room_of[pid])
    _room_of.erase(pid)
    if not _s_rooms.has(rid):
        return
    var room: Dictionary = _s_rooms[rid]
    var members: Array = room["members"]
    members.erase(pid)
    for m in members:
        _h2c_peer_left.rpc_id(int(m), pid)
    if members.size() < 2:
        _server_end_room(rid, int(members[0]) if members.size() == 1 else -1)


func _dequeue(pid: int) -> void:
    for m in range(ONLINE_RULES.size()):
        var q: Array = _queues[m]
        if q.has(pid):
            q.erase(pid)
            if q.is_empty():
                _queue_since[m] = 0
            _send_queue_status(m)


func _send_queue_status(mode: int) -> void:
    var q: Array = _queues[mode]
    var need: int = int(ONLINE_RULES[mode]["min"])
    for pid in q:
        _s2c_queued.rpc_id(int(pid), q.size(), need)


## Posts a finished 1v1 to the leaderboard server on the same VPS. The URL and key come from the server's environment,
## so the key never ships inside the game. Free for all matches are not ranked.
func _post_result(room: Dictionary, winner: int) -> void:
    if int(room["mode"]) != 0 or not bool(room.get("ranked", true)):
        return
    var url: String = OS.get_environment("LEADERBOARD_URL").strip_edges().rstrip("/")
    if url != "" and not url.begins_with("http"):
        url = "https://" + url
    var key: String = OS.get_environment("LEADERBOARD_KEY").strip_edges()
    var scores: Dictionary = room["scores"]
    var names: Dictionary = room["names"]
    if url == "" or key == "" or scores.size() != 2:
        return
    var rows: Array = []
    for pid in scores.keys():
        var s: Dictionary = scores[pid]
        rows.append({
            "name": _leaderboard_name(String(names.get(pid, "OP"))),
            "kills": int(s["kills"]),
            "deaths": int(s["deaths"]),
            "won": winner == int(pid),
        })
    if String(rows[0]["name"]).to_lower() == String(rows[1]["name"]).to_lower():
        rows[1]["name"] = String(rows[1]["name"]).substr(0, 15) + "2"
    var req := HTTPRequest.new()
    add_child(req)
    req.request_completed.connect(func(_result: int, _code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
        req.queue_free()
    )
    var body: String = JSON.stringify({"match_id": String(room["match_id"]), "players": rows})
    var err: int = req.request(url + "/result", ["Content-Type: application/json", "X-Key: " + key], HTTPClient.METHOD_POST, body)
    if err != OK:
        req.queue_free()
        push_warning("[online] Could not send the 1v1 result to the leaderboard (error %d)." % err)


## The leaderboard accepts 1 to 16 letters, digits, spaces, '_', '.' and '-'. Other characters are dropped.
func _leaderboard_name(raw: String) -> String:
    var rx := RegEx.create_from_string("[^A-Za-z0-9 _.\\-]")
    var clean: String = rx.sub(raw, "", true).strip_edges().substr(0, 16)
    return clean if clean != "" else "OP"


# ---- network messages for the online server


## A phone asks for a match in a mode. Server only.
@rpc("any_peer", "reliable")
func _c2s_queue(mode: int, name_text: String) -> void:
    if not dedicated:
        return
    var sender: int = multiplayer.get_remote_sender_id()
    if _room_of.has(sender):
        return
    var m: int = clampi(mode, 0, ONLINE_RULES.size() - 1)
    _dequeue(sender)
    _lobby_leave(sender)
    _s_names[sender] = name_text.strip_edges().substr(0, 16)
    var q: Array = _queues[m]
    q.append(sender)
    if q.size() == 1:
        _queue_since[m] = Time.get_ticks_msec()
    _server_fill_mode(m)
    _send_queue_status(m)


## A phone leaves the queue. Server only.
@rpc("any_peer", "reliable")
func _c2s_dequeue() -> void:
    if dedicated:
        _dequeue(multiplayer.get_remote_sender_id())


## A phone in the online lobby sends this now and then. The server ignores it; it only keeps the connection busy.
@rpc("any_peer", "reliable")
func _c2s_keepalive() -> void:
    pass


## A phone leaves its match, which counts as a forfeit. Server only.
@rpc("any_peer", "reliable")
func _c2s_leave_match() -> void:
    if dedicated:
        _server_leave(multiplayer.get_remote_sender_id())


## Server to a waiting phone: how many are queued and how many the mode needs.
@rpc("authority", "call_remote", "reliable")
func _s2c_queued(count: int, need: int) -> void:
    queue_count = count
    queue_need = need
    queue_changed.emit(count, need)


## Server to every phone in a new room: the room, its mode, map, time, 1v1 kill target, spawn order and names.
@rpc("authority", "call_remote", "reliable")
func _s2c_match_start(room_id: int, mode: int, map_index: int, minutes: int, kill_target: int, order: Array, names: Dictionary) -> void:
    if dedicated:
        return
    online_room_id = room_id
    online_kill_target = kill_target
    private_room = {}
    room_mode = mode
    players = names
    _search_mode = -1
    queue_count = 0
    queue_need = 0
    queue_changed.emit(0, 0)
    status_changed.emit("Match found. Loading %s..." % map_name(map_index))
    _begin_map(map_index, order, minutes)


## Server to every phone in a room when it ends: the winning peer id, or -1 for a draw.
@rpc("authority", "call_remote", "reliable")
func _s2c_match_end(room_id: int, winner: int) -> void:
    if dedicated or room_id != online_room_id:
        return
    online_room_id = -1
    var won: bool = winner == multiplayer.get_unique_id()
    if GameManager.match_active:
        GameManager.finish_match(won)
    status_changed.emit("Match over.")


## Server to the other phones in a room: a player left, so their avatar is removed here.
@rpc("authority", "call_remote", "reliable")
func _h2c_peer_left(pid: int) -> void:
    _on_peer_disconnected(pid)


# ---- private rooms and friends (online)
# A host makes a room with its own time and kill setting and gets a 4-digit code. Friends join with that code, and the
# host starts the match. Private matches are not ranked. A friend is found by the name they set on the server, so only
# friends who are connected can be invited. Every phone sends its name to the server when it connects.

## Custom room limits: the time in minutes, and the highest kill target. A kill target of 0 means no kill limit.
const CUSTOM_MINUTES_MIN: int = 1
const CUSTOM_MINUTES_MAX: int = 15
const CUSTOM_KILLS_MAX: int = 30
## Server only: private rooms by their 4-digit code, and the code of the room each waiting phone is in.
var _s_lobbies: Dictionary = {}
var _lobby_of: Dictionary = {}
## Client only: the private room this phone is in ({} when it is in none), and an action to run once it connects.
var private_room: Dictionary = {}
var _pending_online: Callable = Callable()
signal private_changed(state: Dictionary)
signal lobby_notice(text: String)
signal invite_received(from_name: String, code: String)


## ---- client side

## True when this phone made the private room it is in.
func private_is_host() -> bool:
    return not private_room.is_empty() and int(private_room["host"]) == multiplayer.get_unique_id()


## Runs action once this phone is connected to the online server. Connects first when it is not connected.
func _with_server(address: String, action: Callable) -> void:
    if _peer_status() == MultiplayerPeer.CONNECTION_CONNECTED:
        action.call()
        return
    _pending_online = action
    if _peer_status() != MultiplayerPeer.CONNECTION_CONNECTING:
        online_connect(address)


## Makes a private room with this time and kill target. Its 4-digit code arrives through private_changed.
func create_private_room(address: String, mode: int, minutes: int, kill_target: int) -> void:
    cancel_online_search()
    _with_server(address, func() -> void:
        _c2s_create_room.rpc_id(1, mode, minutes, kill_target)
    )


## Joins a private room by its 4-digit code.
func join_private_room(address: String, code: String) -> void:
    cancel_online_search()
    _with_server(address, func() -> void:
        _c2s_join_room.rpc_id(1, code)
    )


## The host starts its private room. It needs at least two players.
func start_private_room() -> void:
    if _peer_status() == MultiplayerPeer.CONNECTION_CONNECTED:
        _c2s_start_room.rpc_id(1)


## Leaves the private room. When the host leaves, the room closes for everyone.
func leave_private_room() -> void:
    if _peer_status() == MultiplayerPeer.CONNECTION_CONNECTED:
        _c2s_leave_room.rpc_id(1)
    private_room = {}
    private_changed.emit({})


## Invites a friend by name. The friend must be online and not in a match.
func invite_friend(friend_name: String) -> void:
    if _peer_status() == MultiplayerPeer.CONNECTION_CONNECTED:
        _c2s_invite.rpc_id(1, friend_name)


## Saves the operator's name, and tells the server so friends can find it.
func set_online_name(text: String) -> void:
    GameManager.set_profile_name(text)
    if _peer_status() == MultiplayerPeer.CONNECTION_CONNECTED:
        _c2s_set_name.rpc_id(1, my_name())


@rpc("authority", "call_remote", "reliable")
func _s2c_lobby(state: Dictionary) -> void:
    private_room = state
    private_changed.emit(state)


@rpc("authority", "call_remote", "reliable")
func _s2c_lobby_error(text: String) -> void:
    lobby_notice.emit(text)


@rpc("authority", "call_remote", "reliable")
func _s2c_invite(from_name: String, code: String) -> void:
    invite_received.emit(from_name, code)


## ---- server side

## Takes a phone out of its private room. When the host leaves, the room closes for the players left in it.
func _lobby_leave(pid: int) -> void:
    if not _lobby_of.has(pid):
        return
    var code: String = String(_lobby_of[pid])
    _lobby_of.erase(pid)
    if not _s_lobbies.has(code):
        return
    var lobby: Dictionary = _s_lobbies[code]
    var members: Array = lobby["members"]
    members.erase(pid)
    if int(lobby["host"]) == pid or members.is_empty():
        _s_lobbies.erase(code)
        for m in members:
            _lobby_of.erase(int(m))
            _s2c_lobby_error.rpc_id(int(m), "The host closed the room.")
            _s2c_lobby.rpc_id(int(m), {})
        return
    _send_lobby(code)


## Sends the state of a private room to everyone in it.
func _send_lobby(code: String) -> void:
    var lobby: Dictionary = _s_lobbies[code]
    var names: Dictionary = {}
    for pid in lobby["members"]:
        names[int(pid)] = String(_s_names.get(int(pid), "OP"))
    var state: Dictionary = {
        "code": code,
        "host": int(lobby["host"]),
        "mode": int(lobby["mode"]),
        "minutes": int(lobby["minutes"]),
        "kill_target": int(lobby["kill_target"]),
        "names": names,
    }
    for pid in lobby["members"]:
        _s2c_lobby.rpc_id(int(pid), state)


## A phone makes a private room with its own time limit and kill target.
@rpc("any_peer", "reliable")
func _c2s_create_room(mode: int, minutes: int, kill_target: int) -> void:
    if not dedicated:
        return
    var sender: int = multiplayer.get_remote_sender_id()
    if _room_of.has(sender):
        _s2c_lobby_error.rpc_id(sender, "Finish your match first.")
        return
    _dequeue(sender)
    _lobby_leave(sender)
    var code: String = ""
    for _try in range(100):
        var c: String = str(randi_range(1000, 9999))
        if not _s_lobbies.has(c):
            code = c
            break
    if code == "":
        _s2c_lobby_error.rpc_id(sender, "No room code is free. Try again.")
        return
    _s_lobbies[code] = {
        "host": sender,
        "mode": clampi(mode, 0, ONLINE_RULES.size() - 1),
        "minutes": clampi(minutes, CUSTOM_MINUTES_MIN, CUSTOM_MINUTES_MAX),
        "kill_target": clampi(kill_target, 0, CUSTOM_KILLS_MAX),
        "members": [sender],
    }
    _lobby_of[sender] = code
    _send_lobby(code)


## A phone joins a private room by its code.
@rpc("any_peer", "reliable")
func _c2s_join_room(code_text: String) -> void:
    if not dedicated:
        return
    var sender: int = multiplayer.get_remote_sender_id()
    if _room_of.has(sender):
        _s2c_lobby_error.rpc_id(sender, "Finish your match first.")
        return
    var code: String = code_text.strip_edges()
    if not _s_lobbies.has(code):
        _s2c_lobby_error.rpc_id(sender, "No room with that code.")
        return
    if String(_lobby_of.get(sender, "")) == code:
        _send_lobby(code)
        return
    var lobby: Dictionary = _s_lobbies[code]
    var members: Array = lobby["members"]
    if members.size() >= int(ONLINE_RULES[int(lobby["mode"])]["max"]):
        _s2c_lobby_error.rpc_id(sender, "That room is full.")
        return
    _dequeue(sender)
    _lobby_leave(sender)
    members.append(sender)
    _lobby_of[sender] = code
    _send_lobby(code)


## The host starts its private room. Needs at least two players.
@rpc("any_peer", "reliable")
func _c2s_start_room() -> void:
    if not dedicated:
        return
    var sender: int = multiplayer.get_remote_sender_id()
    if not _lobby_of.has(sender):
        return
    var code: String = String(_lobby_of[sender])
    var lobby: Dictionary = _s_lobbies[code]
    if int(lobby["host"]) != sender:
        return
    var members: Array = lobby["members"].duplicate()
    if members.size() < 2:
        _s2c_lobby_error.rpc_id(sender, "You need at least 2 players to start.")
        return
    _s_lobbies.erase(code)
    for pid in members:
        _lobby_of.erase(int(pid))
    _server_open_room(int(lobby["mode"]), members, int(lobby["minutes"]), int(lobby["kill_target"]), false)


## A phone leaves its private room.
@rpc("any_peer", "reliable")
func _c2s_leave_room() -> void:
    if dedicated:
        _lobby_leave(multiplayer.get_remote_sender_id())


## A host invites a friend by name. The friend must be online and not in a match.
@rpc("any_peer", "reliable")
func _c2s_invite(friend_name: String) -> void:
    if not dedicated:
        return
    var sender: int = multiplayer.get_remote_sender_id()
    if not _lobby_of.has(sender):
        return
    var want: String = friend_name.strip_edges().to_lower()
    for pid in _s_names.keys():
        if int(pid) == sender or String(_s_names[pid]).to_lower() != want:
            continue
        if _room_of.has(int(pid)):
            _s2c_lobby_error.rpc_id(sender, "%s is in a match right now." % friend_name)
        else:
            _s2c_invite.rpc_id(int(pid), String(_s_names.get(sender, "OP")), String(_lobby_of[sender]))
            _s2c_lobby_error.rpc_id(sender, "Invite sent to %s." % friend_name)
        return
    _s2c_lobby_error.rpc_id(sender, "%s is not online right now." % friend_name)


## A phone tells the server its name, so friends can find it.
@rpc("any_peer", "reliable")
func _c2s_set_name(name_text: String) -> void:
    if not dedicated:
        return
    var clean: String = name_text.strip_edges().substr(0, 16)
    _s_names[multiplayer.get_remote_sender_id()] = clean if clean != "" else "OP"


# ---- chat and friend requests (online)
# Chat goes to the players of the same private room or match. A friend request goes to a player who is online, by
# name, and they can accept or decline it. A request that arrives while the Online lobby is closed is kept in
# pending_requests until the lobby opens.

signal chat_received(from_name: String, text: String)
signal friend_request_received(from_name: String)
signal friend_accepted(by_name: String)
## Client only: friend requests not answered yet, by the sender's name.
var pending_requests: Array = []
## Server only: the time each phone last sent a chat line, to slow down spam.
var _chat_last: Dictionary = {}


## Sends a chat line to the other players in this private room or match.
func send_chat(text: String) -> void:
    if _peer_status() == MultiplayerPeer.CONNECTION_CONNECTED:
        _c2s_chat.rpc_id(1, text)


## Asks an online player to be your friend. The request waits until they accept or decline.
func send_friend_request(friend_name: String) -> void:
    if _peer_status() == MultiplayerPeer.CONNECTION_CONNECTED:
        _c2s_friend_request.rpc_id(1, friend_name)
    else:
        lobby_notice.emit("Connect to the online server first.")


## Answers a friend request. Accepting tells the sender, and the request leaves the waiting list either way.
func answer_friend_request(requester_name: String, accept: bool) -> void:
    pending_requests.erase(requester_name)
    if _peer_status() == MultiplayerPeer.CONNECTION_CONNECTED:
        _c2s_friend_answer.rpc_id(1, requester_name, accept)


@rpc("authority", "call_remote", "reliable")
func _s2c_chat(from_name: String, text: String) -> void:
    chat_received.emit(from_name, text)


@rpc("authority", "call_remote", "reliable")
func _s2c_friend_request(from_name: String) -> void:
    if pending_requests.has(from_name):
        return
    pending_requests.append(from_name)
    friend_request_received.emit(from_name)


@rpc("authority", "call_remote", "reliable")
func _s2c_friend_accepted(by_name: String) -> void:
    friend_accepted.emit(by_name)


## Server: the online phones whose name matches want (lowercase), leaving out one phone.
func _peers_named(want: String, exclude: int) -> Array:
    var out: Array = []
    for pid in _s_names.keys():
        if int(pid) != exclude and String(_s_names[pid]).to_lower() == want:
            out.append(int(pid))
    return out


## A phone sends a chat line. Server only. It goes to the players of its private room or its match.
@rpc("any_peer", "reliable")
func _c2s_chat(text: String) -> void:
    if not dedicated:
        return
    var sender: int = multiplayer.get_remote_sender_id()
    var now: int = Time.get_ticks_msec()
    if now - int(_chat_last.get(sender, -10000)) < 700:
        return
    var clean: String = text.strip_edges().substr(0, 120)
    if clean == "":
        return
    var members: Array = []
    if _lobby_of.has(sender):
        members = _s_lobbies[String(_lobby_of[sender])]["members"]
    elif _room_of.has(sender) and _s_rooms.has(int(_room_of[sender])):
        members = _s_rooms[int(_room_of[sender])]["members"]
    else:
        return
    _chat_last[sender] = now
    var from_name: String = String(_s_names.get(sender, "OP"))
    for m in members:
        _s2c_chat.rpc_id(int(m), from_name, clean)


## A phone asks an online player to be its friend. Server only.
@rpc("any_peer", "reliable")
func _c2s_friend_request(friend_name: String) -> void:
    if not dedicated:
        return
    var sender: int = multiplayer.get_remote_sender_id()
    var found: Array = _peers_named(friend_name.strip_edges().to_lower(), sender)
    if found.is_empty():
        _s2c_lobby_error.rpc_id(sender, "%s is not online right now." % friend_name)
    elif found.size() > 1:
        _s2c_lobby_error.rpc_id(sender, "More than one online player is called %s. Ask them to change their name." % friend_name)
    else:
        _s2c_friend_request.rpc_id(int(found[0]), String(_s_names.get(sender, "OP")))
        _s2c_lobby_error.rpc_id(sender, "Friend request sent to %s." % friend_name)


## A phone answers a friend request. Server only. Only an accept is passed on to the sender.
@rpc("any_peer", "reliable")
func _c2s_friend_answer(requester_name: String, accept: bool) -> void:
    if not dedicated or not accept:
        return
    var sender: int = multiplayer.get_remote_sender_id()
    var found: Array = _peers_named(requester_name.strip_edges().to_lower(), sender)
    if found.size() != 1:
        _s2c_lobby_error.rpc_id(sender, "%s is no longer online." % requester_name)
        return
    _s2c_friend_accepted.rpc_id(int(found[0]), String(_s_names.get(sender, "OP")))
