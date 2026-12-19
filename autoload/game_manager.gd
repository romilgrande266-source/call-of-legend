extends Node
## Global mobile match state, scoring, killstreaks, settings, and signals.

signal hud_updated
signal hitmarker_triggered(kind: String)
signal callout_triggered(points: String, label: String, color: Color)
signal killfeed_added(killer: String, victim: String, weapon: String, headshot: bool, is_player_kill: bool)
## Fired on each of your kills with the world spot where the enemy went down (feet level).
signal player_kill_at(world_pos: Vector3, victim_node: Node3D)
## Fired on each of your M24 sniper kills (same spot as player_kill_at), with whether it was a headshot.
signal sniper_kill_at(world_pos: Vector3, victim_node: Node3D, headshot: bool)
signal damage_taken(source_pos: Vector3, amount: float)
signal damage_dealt(amount: float, is_head: bool, through_wall: bool)
signal match_ended(victory: bool)
signal pause_requested
signal scoreboard_requested
signal loadout_requested
signal loadout_changed

var selected_map: String = "res://scenes/sector_09.tscn"
## The scene the current match runs in. Training uses its own range and leaves selected_map alone.
var match_scene: String = ""
var bot_count: int = 6
var kill_target: int = 20
const DEFAULT_MATCH_DURATION: float = 240.0
var match_duration: float = DEFAULT_MATCH_DURATION

# Mobile-specific settings
var touch_sensitivity: float = 1.0
var ads_sensitivity_mult: float = 0.58
var gyro_enabled: bool = false
var gyro_sensitivity: float = 0.85
var auto_fire: bool = false
## Per-button size multipliers (missing = 1.0). Sizes never move a button.
var button_sizes: Dictionary = {}
const BUTTON_SIZE_MIN: float = 0.7
const BUTTON_SIZE_MAX: float = 5.0
var base_fov: float = 74.0
var audio_enabled: bool = true
var enable_glow: bool = true
## Small FPS readout at the top of the match HUD.
var show_fps: bool = true
## Keeps 60 FPS on weak phones by lowering the 3D resolution while the frame rate sags.
var keep_60fps: bool = true
## The frame rate the player picked: AUTO (0), 30, 60, 120 or 144. A picked rate is kept on any preset;
## only the screen's refresh rate and the overheat guard can lower it.
var fps_pick: int = FPS_AUTO
## The rate the overheat guard has stepped down to, or -1 for none. Lifted again by RECOVER_SECONDS of steady frames.
var fps_ceiling: int = -1
## Graphics preset the player picked: "auto" (from this phone's RAM, cores and GPU), "low", "medium" or "high".
var graphics_preset: String = "auto"
const VALID_PRESETS: Array[String] = ["auto", "low", "medium", "high"]
## The tier this phone starts on, read once at startup (see DeviceProfile).
var detected_tier: int = DeviceProfile.Tier.MEDIUM
## The tier the game is using now: the chosen preset, or the detected one for AUTO, after any session lowering.
var active_tier: int = DeviceProfile.Tier.MEDIUM
## The active preset (see GraphicsPresets). Read its fields; do not copy them.
var preset: Dictionary = GraphicsPresets.for_tier(DeviceProfile.Tier.MEDIUM)
## True when the active tier is LOW. Kept for older code that checks it; new code reads preset or the helpers below.
var low_graphics: bool = false
## Set by the game, not the player, when memory runs low or the phone keeps overheating. Not saved.
var session_tier_override: int = -1
## Sun shadows. Off by default on Android and iOS, where the shadow pass is the biggest cost.
## Android never uses them, whatever was saved (see shadows_allowed).
var enable_shadows: bool = false
## Current 3D resolution scale (1.0 = full). Only drops below 1.0 on presets that adjust it.
var render_scale: float = 1.0
var _msaa_default: Viewport.MSAA = Viewport.MSAA_DISABLED
## Frame rate choices the player can pick. 0 is AUTO: the active preset's default rate (see GraphicsPresets).
const FPS_CHOICES: Array[int] = [0, 30, 60, 120, 144]
const FPS_AUTO: int = 0
const RENDER_SCALE_MIN: float = 0.6
const RENDER_SCALE_STEP: float = 0.05
## Longest frame step the match timer and governor will use. After a pause or a phone call the real gap can be
## many seconds; counting all of it would drain the match clock and make the governor drop quality for no reason.
const MAX_FRAME_DT: float = 0.1
## Overheating guard, for every preset. When the frame rate stays under HOT_MARK of the target for HOT_SECONDS
## while the 3D resolution cannot drop any further, the phone is probably hot and the frame rate steps down one
## level. Under AUTO, HOT_STEPS_TO_LOW steps in one session also lower the preset to LOW (effects and resolution).
## After RECOVER_SECONDS of steady frames near the target, a lowered rate steps back up.
## The governor compares the frame rate with the target, so these are shares of the target (60 target: 52, 58, 45).
const LOW_MARK: float = 0.87
const HIGH_MARK: float = 0.97
const HOT_MARK: float = 0.75
const HOT_SECONDS: float = 8.0
const HOT_STEPS_TO_LOW: int = 2
const RECOVER_SECONDS: float = 60.0
var _fps_low_time: float = 0.0
var _fps_high_time: float = 0.0
var _hot_time: float = 0.0
var _recover_time: float = 0.0
var _hot_steps: int = 0
var _was_fixed: bool = false

## Practice mode: no timer, kill target or death limit. Set by begin_match().
var practice_mode: bool = false
## Training: a practice match with no bots and unlimited ammo, for aim and movement. Set by begin_match().
var training_mode: bool = false
var practice_bots: int = 3
var practice_unlimited_ammo: bool = false
## LAN room match: practice rules, plus the match timer and scoreboard from LanNet. Set by begin_match().
var lan_room: bool = false
## Time limit for offline LAN matches, in minutes (1-30).
var lan_match_minutes: int = 5

## Touch button customization. Positions are stored as screen fractions (0-1) in the
## right-handed layout; left-handed mode mirrors them horizontally.
var button_layout: Dictionary = {}
var button_opacity: float = 1.0
var left_handed: bool = false
## Aim mode: false = tap to toggle aiming, true = aim only while the ADS button is held.
var ads_hold: bool = false
## The one gun carried into matches. The knife is always carried (SWITCH).
var loadout: Array[String] = ["m4a1"]
const BUTTON_RADIUS := {"fire_r": 54.0, "fire_l": 38.0, "ads": 40.0, "jump": 34.0, "crouch": 34.0, "slide": 34.0, "reload": 32.0, "grenade": 30.0, "uav": 30.0, "switch": 30.0, "loadout": 28.0, "score": 26.0, "pause": 24.0}
const NORMAL_BOT_COUNT: int = 6
## 1v1 box fight: one smart AI opponent in the killhouse, first to DUEL_KILL_TARGET kills.
const DUEL_MAP: String = "res://scenes/killhouse.tscn"
const DUEL_KILL_TARGET: int = 5
const DUEL_DURATION: float = 180.0
const DEFAULT_KILL_TARGET: int = 20
## True for a 1v1 duel. map_base gives its bot the smart behaviour when this is set.
var duel_mode: bool = false
const SETTINGS_PATH: String = "user://settings.cfg"
## The operator's profile picture: cropped to a square and saved as a PNG in the user folder.
const AVATAR_PATH: String = "user://avatar.png"
const AVATAR_SIZE: int = 256
signal avatar_changed
## The operator's name, shown on the profile and used in LAN games. Empty means a random name is used.
const PROFILE_NAME_MAX: int = 14
var profile_name: String = ""
## True while a profile from the online server is applied: those changes are not sent back.
var _suppress_sync: bool = false
signal profile_name_changed

## Shop profile, kept in the [profile] section of the settings file. Coins come from kills in matches.
const STARTING_COINS: int = 500
const KILL_COIN_REWARD: int = 25
var coins: int = STARTING_COINS
var owned_fx: Array[String] = []
## The kill effect that plays on your kills. "" means no effect.
var equipped_fx: String = ""
## Sniper skins the player owns, and the one on their own rifle. "" means the standard M24.
var owned_skins: Array[String] = []
var equipped_skin: String = ""
## Shotgun skins the player owns, and the one on their own M870. "" means the standard shotgun.
var owned_shotgun_skins: Array[String] = []
var equipped_shotgun_skin: String = ""
## Kills scored with each weapon in real matches (not practice), keyed by weapon id. The favorite is the one with the most.
var kills_by_weapon: Dictionary = {}
## Codes that give coins. Each code works once per profile. Typed codes are matched in capitals, ignoring spaces.
const REDEEM_CODES: Dictionary = {
	"GOLDMINE": 100000,
}
var redeemed_codes: Array[String] = []

# Match stats
var kills: int = 0
var deaths: int = 0
var headshots: int = 0
var score: int = 0
var streak: int = 0
var best_streak: int = 0
var kills_since_uav: int = 0
var uav_ready: bool = false
var uav_remaining: float = 0.0
var time_remaining: float = 240.0
var match_active: bool = false
var shots_fired: int = 0
var shots_hit: int = 0

var player_ref: Node3D = null
var enemies: Array[Node3D] = []
var minimap_rects: Array[Dictionary] = []
var arena_half: float = 32.0

func _ready() -> void:
	detected_tier = DeviceProfile.detect_tier()
	load_settings()
	_resolve_preset()
	# Never run above 60 FPS, so 90/120 Hz phones do not burn battery or heat.
	Engine.max_fps = 60
	_msaa_default = get_viewport().msaa_3d

func reset_match() -> void:
	kills = 0
	deaths = 0
	headshots = 0
	score = 0
	streak = 0
	best_streak = 0
	kills_since_uav = 0
	uav_ready = false
	uav_remaining = 0.0
	time_remaining = match_duration
	shots_fired = 0
	shots_hit = 0
	match_active = true
	enemies.clear()
	minimap_rects.clear()
	TouchInput.reset_all()
	hud_updated.emit()

func _process(delta: float) -> void:
	var dt: float = minf(delta, MAX_FRAME_DT)
	_update_render_scale(dt)
	if not match_active or get_tree().paused:
		return
	time_remaining = maxf(0.0, time_remaining - dt)
	if uav_remaining > 0.0:
		uav_remaining = maxf(0.0, uav_remaining - dt)
	if time_remaining <= 0.0 and (not practice_mode or lan_room):
		if lan_room:
			LanNet.finish_on_time()
		else:
			finish_match(kills >= deaths)

## The kill sound for a kill with this weapon. A kill with the M870 under a skin that has its own kill sound uses it,
## if the file is there. Everything else gets the standard kill sound.
func _kill_sfx(weapon: String) -> String:
	if weapon == "M870" and equipped_shotgun_skin != "":
		var sid: String = ShotgunSkinCatalog.kill_sound_of(equipped_shotgun_skin)
		if sid != "" and AudioManager.has_sfx(sid):
			return sid
	return "kill"


## world_pos is where the enemy went down. Vector3.INF means unknown, and then no kill effect is shown.
## Practice kills still count and show the effect, but they do not pay coins.
func register_player_kill(victim: String, weapon: String, headshot: bool, world_pos: Vector3 = Vector3.INF, victim_node: Node3D = null) -> void:
	if not match_active:
		return
	kills += 1
	streak += 1
	kills_since_uav += 1
	if streak > best_streak:
		best_streak = streak
	if headshot:
		headshots += 1
	var pts: int = 150 if headshot else 100
	score += pts
	var reward: int = 0
	if not practice_mode:
		reward = KILL_COIN_REWARD
		coins += reward
		_count_weapon_kill(weapon)
		save_profile()
	# Every kill the player scores plays the kill sound, whether the victim was a bot or another player.
	# Headshots layer the headshot sound on top.
	AudioManager.play_sfx(_kill_sfx(weapon), -2.0)
	if headshot:
		AudioManager.play_sfx("headshot", -4.0)
	hitmarker_triggered.emit("headshot" if headshot else "kill")
	var sub: String = "HEADSHOT" if headshot else "ELIMINATION"
	if reward > 0:
		sub += "  ·  +%d COINS" % reward
	callout_triggered.emit("+%d" % pts, sub, Color(1.0, 0.28, 0.24) if headshot else Color(0.92, 0.68, 0.2))
	killfeed_added.emit("YOU", victim, weapon, headshot, true)
	if world_pos.is_finite():
		player_kill_at.emit(world_pos, victim_node)
		if weapon == "SNIPER":
			sniper_kill_at.emit(world_pos, victim_node, headshot)
	if kills_since_uav >= 3 and not uav_ready and uav_remaining <= 0.0:
		uav_ready = true
		kills_since_uav = 0
		callout_triggered.emit("UAV", "TAP UAV READY", Color(0.92, 0.68, 0.2))
	hud_updated.emit()
	if kills >= kill_target and not practice_mode:
		finish_match(true)

## killer: the name shown as the one who dealt the damage ("YOU" for the local player's own grenade).
## weapon: the short weapon name the shot was fired with, the same label kills show in the feed.
func register_player_death(killer: String, weapon: String) -> void:
	if not match_active:
		return
	deaths += 1
	streak = 0
	kills_since_uav = 0
	killfeed_added.emit(killer, "YOU", weapon, false, false)
	hud_updated.emit()
	if deaths >= 12 and not practice_mode:
		finish_match(false)

func activate_uav() -> bool:
	if not uav_ready:
		return false
	uav_ready = false
	uav_remaining = 14.0
	AudioManager.play_sfx("uav_ping")
	callout_triggered.emit("UAV", "RECON SWEEP ONLINE", Color(0.92, 0.68, 0.2))
	hud_updated.emit()
	return true

func finish_match(victory: bool) -> void:
	if not match_active:
		return
	match_active = false
	TouchInput.reset_all()
	match_ended.emit(victory)

## Starts a match on a map. Practice matches have no timer, kill target or death limit.
## bots: 0 or more sets the bot count (0 = just the player); -1 uses the usual count.
## duration: match time in seconds, used for a match that is not practice; -1 uses the default.
## in_lan_room: a LAN room match. It uses practice rules, but the timer ends it and LanNet keeps the scoreboard.
## training: a training match. It uses practice rules with no bots and unlimited ammo.
func begin_match(map_path: String, practice: bool, bots: int = -1, duration: float = -1.0, in_lan_room: bool = false, training: bool = false) -> void:
	match_scene = map_path
	if not training:
		selected_map = map_path
	match_duration = duration if duration > 0.0 else DEFAULT_MATCH_DURATION
	duel_mode = false
	kill_target = DEFAULT_KILL_TARGET
	lan_room = in_lan_room
	practice_mode = practice
	training_mode = training
	if bots >= 0:
		bot_count = bots
	else:
		bot_count = practice_bots if practice else NORMAL_BOT_COUNT
	enable_shadows = enable_shadows and shadows_allowed()
	_resolve_preset()
	# Loads the map on a background thread behind a loading screen, then switches (see MatchLoader).
	MatchLoader.start(get_tree(), map_path)

## Starts the 1v1 box fight: one smart AI in the killhouse. The player's selected map is kept.
func begin_duel() -> void:
	var keep_map: String = selected_map
	begin_match(DUEL_MAP, false, 1, DUEL_DURATION)
	selected_map = keep_map
	duel_mode = true
	kill_target = DUEL_KILL_TARGET


## Unlimited ammo applies to practice with the setting on, and to every training match.
func unlimited_ammo() -> bool:
	return practice_unlimited_ammo or training_mode

func load_settings() -> void:
	# Set the shadow default first. A fresh install has no settings file, and the early return below
	# would otherwise leave the value as it was.
	enable_shadows = default_shadows()
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	touch_sensitivity = float(cfg.get_value("controls", "touch_sensitivity", touch_sensitivity))
	ads_sensitivity_mult = float(cfg.get_value("controls", "ads_sensitivity_mult", ads_sensitivity_mult))
	gyro_sensitivity = float(cfg.get_value("controls", "gyro_sensitivity", gyro_sensitivity))
	gyro_enabled = bool(cfg.get_value("controls", "gyro_enabled", gyro_enabled))
	auto_fire = bool(cfg.get_value("controls", "auto_fire", auto_fire))
	var sizes = cfg.get_value("controls", "button_sizes", {})
	if sizes is Dictionary:
		button_sizes = sizes
	base_fov = float(cfg.get_value("camera", "base_fov", base_fov))
	audio_enabled = bool(cfg.get_value("audio", "enabled", audio_enabled))
	enable_glow = bool(cfg.get_value("graphics", "glow", enable_glow))
	show_fps = bool(cfg.get_value("graphics", "show_fps", show_fps))
	keep_60fps = bool(cfg.get_value("graphics", "keep_60fps", keep_60fps))
	var saved_pick: int = int(cfg.get_value("graphics", "fps_pick", FPS_AUTO))
	fps_pick = saved_pick if FPS_CHOICES.has(saved_pick) else FPS_AUTO
	var saved_preset: String = String(cfg.get_value("graphics", "preset", ""))
	if saved_preset == "":
		# Older saves only had the Low checkbox: keep Low for those players, otherwise start on AUTO.
		saved_preset = "low" if bool(cfg.get_value("graphics", "low", false)) else "auto"
	graphics_preset = saved_preset if VALID_PRESETS.has(saved_preset) else "auto"
	enable_shadows = bool(cfg.get_value("graphics", "shadows", default_shadows())) and shadows_allowed()
	practice_bots = int(cfg.get_value("practice", "bots", practice_bots))
	practice_unlimited_ammo = bool(cfg.get_value("practice", "unlimited_ammo", practice_unlimited_ammo))
	lan_match_minutes = int(cfg.get_value("lan", "match_minutes", lan_match_minutes))
	button_opacity = float(cfg.get_value("controls", "button_opacity", button_opacity))
	left_handed = bool(cfg.get_value("controls", "left_handed", left_handed))
	ads_hold = bool(cfg.get_value("controls", "ads_hold", ads_hold))
	var layout = cfg.get_value("controls", "button_layout", {})
	if layout is Dictionary:
		button_layout = layout
	# Only read the loadout when it was saved: a profile-only settings file has no [controls] section yet.
	if cfg.has_section_key("controls", "loadout"):
		var lo = cfg.get_value("controls", "loadout")
		if lo is Array:
			loadout = _clean_loadout(lo)
	_load_profile(cfg)
	_clamp_settings()

## Shadows are on for desktop and off for phones, unless the player has chosen otherwise.
func default_shadows() -> bool:
	return OS.get_name() != "Android" and OS.get_name() != "iOS"

## Android never uses shadows, whatever was saved before. The shadow pass is the biggest cost on low-end phones.
func shadows_allowed() -> bool:
	return OS.get_name() != "Android"

func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)  # keep the other sections of the settings file
	cfg.set_value("controls", "touch_sensitivity", touch_sensitivity)
	cfg.set_value("controls", "ads_sensitivity_mult", ads_sensitivity_mult)
	cfg.set_value("controls", "gyro_sensitivity", gyro_sensitivity)
	cfg.set_value("controls", "gyro_enabled", gyro_enabled)
	cfg.set_value("controls", "auto_fire", auto_fire)
	cfg.set_value("controls", "button_sizes", button_sizes)
	cfg.set_value("camera", "base_fov", base_fov)
	cfg.set_value("audio", "enabled", audio_enabled)
	cfg.set_value("graphics", "glow", enable_glow)
	cfg.set_value("graphics", "show_fps", show_fps)
	cfg.set_value("graphics", "keep_60fps", keep_60fps)
	cfg.set_value("graphics", "fps_pick", fps_pick)
	cfg.set_value("graphics", "preset", graphics_preset)
	cfg.set_value("graphics", "shadows", enable_shadows)
	cfg.set_value("practice", "bots", practice_bots)
	cfg.set_value("practice", "unlimited_ammo", practice_unlimited_ammo)
	cfg.set_value("lan", "match_minutes", lan_match_minutes)
	cfg.set_value("controls", "button_opacity", button_opacity)
	cfg.set_value("controls", "left_handed", left_handed)
	cfg.set_value("controls", "ads_hold", ads_hold)
	cfg.set_value("controls", "button_layout", button_layout)
	cfg.set_value("controls", "loadout", Array(loadout))
	cfg.save(SETTINGS_PATH)
	if not _suppress_sync:
		Account.queue_push()

func reset_settings() -> void:
	touch_sensitivity = 1.0
	ads_sensitivity_mult = 0.58
	gyro_sensitivity = 0.85
	gyro_enabled = false
	auto_fire = false
	button_sizes.clear()
	base_fov = 74.0
	audio_enabled = true
	enable_glow = true
	show_fps = true
	keep_60fps = true
	fps_pick = FPS_AUTO
	fps_ceiling = -1
	graphics_preset = "auto"
	session_tier_override = -1
	_resolve_preset()
	enable_shadows = default_shadows()
	practice_bots = 3
	practice_unlimited_ammo = false
	lan_match_minutes = 5
	button_opacity = 1.0
	left_handed = false
	ads_hold = false
	loadout = default_loadout()
	button_layout.clear()
	save_settings()

## True if the player owns this sniper skin. "" (the standard M24) is always available.
func skin_owned(id: String) -> bool:
	return id == "" or owned_skins.has(id)


## Buys a sniper skin with coins. Returns false if it is unknown, already owned, or the coins are short.
func buy_skin(id: String) -> bool:
	var skin: Dictionary = SniperSkinCatalog.find(id)
	if skin.is_empty() or owned_skins.has(id):
		return false
	var price: int = int(skin["price"])
	if coins < price:
		return false
	coins -= price
	owned_skins.append(id)
	save_profile()
	return true


## Sets the skin on your own rifle, from the next match. "" is the standard M24. Only owned skins can be equipped.
func equip_skin(id: String) -> bool:
	if not skin_owned(id):
		return false
	equipped_skin = id
	save_profile()
	return true


## True if the player owns this shotgun skin. "" (the standard shotgun) is always available.
func shotgun_skin_owned(id: String) -> bool:
	return id == "" or owned_shotgun_skins.has(id)


## Buys a shotgun skin with coins. Returns false if it is unknown, already owned, or the coins are short.
func buy_shotgun_skin(id: String) -> bool:
	var skin: Dictionary = ShotgunSkinCatalog.find(id)
	if skin.is_empty() or owned_shotgun_skins.has(id):
		return false
	var price: int = int(skin["price"])
	if coins < price:
		return false
	coins -= price
	owned_shotgun_skins.append(id)
	save_profile()
	return true


## Sets the skin on your own M870, from the next match. "" is the standard shotgun. Only owned skins can be equipped.
func equip_shotgun_skin(id: String) -> bool:
	if not shotgun_skin_owned(id):
		return false
	equipped_shotgun_skin = id
	save_profile()
	return true


## True if the player owns this kill effect. "" (no effect) is always available.
func fx_owned(id: String) -> bool:
	return id == "" or owned_fx.has(id)


## Buys a kill effect with coins. Returns false if it is unknown, already owned, or the coins are short.
func buy_fx(id: String) -> bool:
	var fx: Dictionary = KillFxCatalog.find(id)
	if fx.is_empty() or owned_fx.has(id):
		return false
	var price: int = int(fx["price"])
	if coins < price:
		return false
	coins -= price
	owned_fx.append(id)
	save_profile()
	return true


## Sets the kill effect that plays on your kills. "" turns kill effects off. Only owned effects can be equipped.
func equip_fx(id: String) -> bool:
	if not fx_owned(id):
		return false
	equipped_fx = id
	save_profile()
	return true


## Counts one kill for the weapon with this kill label, its short name such as "M4A1". Other labels, like grenades, are not counted.
func _count_weapon_kill(label: String) -> void:
	var weapons: Dictionary = WeaponData.get_all()
	for id in WeaponData.ORDER:
		if String((weapons[id] as Dictionary)["short"]) == label:
			kills_by_weapon[id] = weapon_kills(id) + 1
			return


## Kills scored with this weapon id.
func weapon_kills(id: String) -> int:
	return int(kills_by_weapon.get(id, 0))


## Every kill the player has scored with a weapon in real matches.
func total_kills() -> int:
	var n: int = 0
	for id in kills_by_weapon:
		n += int(kills_by_weapon[id])
	return n


## The weapon id with the most kills, or "" when there are none yet.
func favorite_weapon() -> String:
	var best: String = ""
	var best_kills: int = 0
	for id in WeaponData.ORDER:
		var k: int = weapon_kills(id)
		if k > best_kills:
			best = id
			best_kills = k
	return best


## Redeems a typed code for coins. Spaces and letter case do not matter. Each code works once per profile.
func redeem_code(typed: String) -> Dictionary:
	var code: String = typed.strip_edges().to_upper()
	if code == "":
		return {"ok": false, "message": "Type a code first."}
	if not REDEEM_CODES.has(code):
		return {"ok": false, "message": "That code is not valid. Check it and try again."}
	if redeemed_codes.has(code):
		return {"ok": false, "message": "You already redeemed %s." % code}
	var reward: int = int(REDEEM_CODES[code])
	coins += reward
	redeemed_codes.append(code)
	save_profile()
	return {"ok": true, "message": "%s redeemed. +%s coins added." % [code, _with_commas(reward)]}


## Groups digits in threes for display, e.g. 100000 becomes 100,000.
func _with_commas(n: int) -> String:
	var s: String = str(absi(n))
	var out: String = ""
	var count: int = 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		count += 1
		if count % 3 == 0 and i > 0:
			out = "," + out
	return out


## The saved profile picture, or null when none has been chosen.
func avatar_texture() -> Texture2D:
	if not FileAccess.file_exists(AVATAR_PATH):
		return null
	var img: Image = Image.load_from_file(AVATAR_PATH)
	if img == null or img.is_empty():
		return null
	return ImageTexture.create_from_image(img)


## Crops a picture to a centred square, scales it to AVATAR_SIZE and saves it. Returns false when the
## picture cannot be read or the copy cannot be written.
func set_avatar_from_file(src: String) -> bool:
	var img: Image = Image.load_from_file(src)
	if img == null or img.is_empty():
		return false
	var side: int = mini(img.get_width(), img.get_height())
	img = img.get_region(Rect2i((img.get_width() - side) / 2, (img.get_height() - side) / 2, side, side))
	img.resize(AVATAR_SIZE, AVATAR_SIZE, Image.INTERPOLATE_LANCZOS)
	if img.save_png(AVATAR_PATH) != OK:
		return false
	avatar_changed.emit()
	return true


func clear_avatar() -> void:
	if FileAccess.file_exists(AVATAR_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(AVATAR_PATH))
	avatar_changed.emit()


## Saves the operator's name. Spaces at the ends are removed and the name is cut to PROFILE_NAME_MAX characters.
func set_profile_name(text: String) -> void:
	var clean: String = text.strip_edges().left(PROFILE_NAME_MAX)
	if clean == profile_name:
		return
	profile_name = clean
	save_profile()
	profile_name_changed.emit()


func save_profile() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)  # keep the other sections of the settings file
	cfg.set_value("profile", "coins", coins)
	cfg.set_value("profile", "owned_fx", Array(owned_fx))
	cfg.set_value("profile", "equipped_fx", equipped_fx)
	cfg.set_value("profile", "owned_skins", Array(owned_skins))
	cfg.set_value("profile", "equipped_skin", equipped_skin)
	cfg.set_value("profile", "owned_shotgun_skins", Array(owned_shotgun_skins))
	cfg.set_value("profile", "equipped_shotgun_skin", equipped_shotgun_skin)
	cfg.set_value("profile", "redeemed_codes", Array(redeemed_codes))
	cfg.set_value("profile", "name", profile_name)
	cfg.set_value("profile", "kills_by_weapon", kills_by_weapon)
	cfg.save(SETTINGS_PATH)
	if not _suppress_sync:
		Account.queue_push()


func _load_profile(cfg: ConfigFile) -> void:
	coins = maxi(0, int(cfg.get_value("profile", "coins", coins)))
	profile_name = String(cfg.get_value("profile", "name", "")).strip_edges().left(PROFILE_NAME_MAX)
	kills_by_weapon.clear()
	var kbw: Variant = cfg.get_value("profile", "kills_by_weapon", {})
	if kbw is Dictionary:
		for wid in kbw:
			if WeaponData.get_all().has(String(wid)):
				kills_by_weapon[String(wid)] = maxi(0, int(kbw[wid]))
	owned_fx.clear()
	var owned: Variant = cfg.get_value("profile", "owned_fx", [])
	if owned is Array:
		for id in owned:
			var s: String = String(id)
			if not KillFxCatalog.find(s).is_empty() and not owned_fx.has(s):
				owned_fx.append(s)
	var eq: String = String(cfg.get_value("profile", "equipped_fx", ""))
	equipped_fx = eq if owned_fx.has(eq) else ""
	owned_skins.clear()
	var owned_s: Variant = cfg.get_value("profile", "owned_skins", [])
	if owned_s is Array:
		for raw in owned_s:
			var sid: String = String(raw)
			if not SniperSkinCatalog.find(sid).is_empty() and not owned_skins.has(sid):
				owned_skins.append(sid)
	var eq_skin: String = String(cfg.get_value("profile", "equipped_skin", ""))
	equipped_skin = eq_skin if owned_skins.has(eq_skin) else ""
	owned_shotgun_skins.clear()
	var owned_sg: Variant = cfg.get_value("profile", "owned_shotgun_skins", [])
	if owned_sg is Array:
		for raw in owned_sg:
			var shid: String = String(raw)
			if not ShotgunSkinCatalog.find(shid).is_empty() and not owned_shotgun_skins.has(shid):
				owned_shotgun_skins.append(shid)
	var eq_sg: String = String(cfg.get_value("profile", "equipped_shotgun_skin", ""))
	equipped_shotgun_skin = eq_sg if owned_shotgun_skins.has(eq_sg) else ""
	redeemed_codes.clear()
	var rc: Variant = cfg.get_value("profile", "redeemed_codes", [])
	if rc is Array:
		for c in rc:
			var code: String = String(c)
			if REDEEM_CODES.has(code) and not redeemed_codes.has(code):
				redeemed_codes.append(code)


## The profile as a dictionary, for the online server. The keys match the saved profile, plus the loadout.
func profile_snapshot() -> Dictionary:
	return {
		"name": profile_name,
		"coins": coins,
		"owned_fx": Array(owned_fx),
		"equipped_fx": equipped_fx,
		"owned_skins": Array(owned_skins),
		"equipped_skin": equipped_skin,
		"owned_shotgun_skins": Array(owned_shotgun_skins),
		"equipped_shotgun_skin": equipped_shotgun_skin,
		"redeemed_codes": Array(redeemed_codes),
		"kills_by_weapon": kills_by_weapon.duplicate(),
		"loadout": Array(loadout),
	}


## Replaces the profile with the copy saved on the online server, after logging in. Nothing is sent back.
func apply_profile_snapshot(snap: Dictionary) -> void:
	var cfg := ConfigFile.new()
	for key in snap:
		if String(key) != "loadout":
			cfg.set_value("profile", String(key), snap[key])
	_suppress_sync = true
	_load_profile(cfg)
	if snap.get("loadout") is Array:
		loadout = _clean_loadout(snap["loadout"])
	save_settings()
	save_profile()
	_suppress_sync = false
	profile_name_changed.emit()


## Spark and particle share, from the active preset.
func fx_scale() -> float:
	return float(preset["fx_scale"])


## How far the camera draws, from the active preset. The fog already hides the far edge.
func view_distance() -> float:
	return float(preset["view_distance"])


## Glow is a HIGH-preset effect. The player's glow switch can turn it off on HIGH, but not turn it on elsewhere.
func glow_on() -> bool:
	return enable_glow and bool(preset["glow"])


## The equipped 3D kill effect plays on this preset.
func kill_fx_on() -> bool:
	return bool(preset["kill_fx"])


## The M24 bolt and ring play on your sniper kills on this preset.
func sniper_anim_on() -> bool:
	return bool(preset["sniper_anim"])


## Sets the graphics preset from the settings screen. Applies from the next match.
func set_graphics_preset(key: String) -> void:
	if not VALID_PRESETS.has(key):
		return
	graphics_preset = key
	session_tier_override = -1
	_resolve_preset()
	save_settings()


## The screen's refresh rate in Hz, or 0 when the platform does not report one.
func screen_hz() -> int:
	return DeviceProfile.screen_hz_from(DisplayServer.screen_get_refresh_rate())


## The frame rate the player asked for, with AUTO resolved to the active preset's default.
func resolved_pick() -> int:
	return fps_pick if fps_pick > 0 else int(preset["fps_auto"])


## The most frames per second the game runs at now (see DeviceProfile.fps_cap_for).
func fps_cap() -> int:
	return DeviceProfile.fps_cap_for(resolved_pick(), fps_ceiling, screen_hz())


## The frame rate the resolution governor aims for (see DeviceProfile.governor_target_for).
func governor_target() -> int:
	return DeviceProfile.governor_target_for(fps_cap(), screen_hz())


## Sets the frame rate from the settings screen. It applies at once and clears any guard step-down.
## Values not in FPS_CHOICES are ignored.
func set_fps_pick(value: int) -> void:
	if not FPS_CHOICES.has(value):
		return
	fps_pick = value
	fps_ceiling = -1
	_recover_time = 0.0
	save_settings()


## Works out the active tier and preset from the chosen setting, then any session lowering.
func _resolve_preset() -> void:
	var tier: int = detected_tier if graphics_preset == "auto" else DeviceProfile.tier_from_key(graphics_preset)
	if session_tier_override >= 0 and session_tier_override < tier:
		tier = session_tier_override
	active_tier = tier
	preset = GraphicsPresets.for_tier(tier)
	low_graphics = tier == DeviceProfile.Tier.LOW


## Frame-rate governor, run every frame. Holds the preset's frame rate cap, steps the 3D resolution down while
## the frame rate sags (adaptive presets), and cools the phone when even the lowest resolution cannot keep up.
func _update_render_scale(dt: float) -> void:
	_governor_step(dt, Engine.get_frames_per_second())


## One governor step. fps is passed in so tests can drive it with any frame rate.
func _governor_step(dt: float, fps: float) -> void:
	_governor_step_at(dt, fps, screen_hz())


## One governor step with the screen rate given. The game passes the display's rate; tests pass their own.
func _governor_step_at(dt: float, fps: float, hz: int) -> void:
	var cap: int = DeviceProfile.fps_cap_for(resolved_pick(), fps_ceiling, hz)
	var target: int = DeviceProfile.governor_target_for(cap, hz)
	if Engine.max_fps != cap:
		Engine.max_fps = cap
	var fixed: bool = not bool(preset["adaptive"])
	if fixed:
		render_scale = float(preset["render_scale"])
		_fps_low_time = 0.0
		_fps_high_time = 0.0
	elif keep_60fps:
		if fps < float(target) * LOW_MARK:
			_fps_low_time += dt
			_fps_high_time = 0.0
		elif fps >= float(target) * HIGH_MARK:
			_fps_high_time += dt
			_fps_low_time = 0.0
		else:
			_fps_low_time = 0.0
			_fps_high_time = 0.0
		if _fps_low_time >= 2.0:
			render_scale = maxf(RENDER_SCALE_MIN, render_scale - RENDER_SCALE_STEP)
			_fps_low_time = 0.0
		elif _fps_high_time >= 4.0:
			render_scale = minf(1.0, render_scale + RENDER_SCALE_STEP)
			_fps_high_time = 0.0
	else:
		render_scale = 1.0
		_fps_low_time = 0.0
		_fps_high_time = 0.0
	if _was_fixed and not fixed:
		render_scale = 1.0
	_was_fixed = fixed
	# Overheat guard, for every preset: the frame rate is under the target and the resolution cannot drop further.
	var at_floor: bool = fixed or render_scale <= RENDER_SCALE_MIN + 0.001
	if at_floor and fps < float(target) * HOT_MARK:
		_hot_time += dt
		if _hot_time >= HOT_SECONDS:
			_hot_time = 0.0
			_step_down_fps(cap)
	else:
		_hot_time = 0.0
	# Steady frames near the target for a minute lift a lowered rate one step.
	if fps_ceiling > 0 and fps >= float(target) * HIGH_MARK:
		_recover_time += dt
		if _recover_time >= RECOVER_SECONDS:
			_recover_time = 0.0
			_raise_fps_ceiling()
	else:
		_recover_time = 0.0
	var vp: Viewport = get_viewport()
	if vp.scaling_3d_scale != render_scale:
		vp.scaling_3d_scale = render_scale
	var aa: int = _msaa_default if int(preset["msaa"]) < 0 else int(preset["msaa"])
	if vp.msaa_3d != aa:
		vp.msaa_3d = aa


## The phone cannot hold this rate: step it down one level (144 -> 120 -> 60 -> 30) and say so.
func _step_down_fps(cap: int) -> void:
	var lower: int = DeviceProfile.step_down(cap)
	if lower <= 0:
		return
	fps_ceiling = lower
	_recover_time = 0.0
	_hot_steps += 1
	callout_triggered.emit("COOL", "PHONE RUNNING HOT · FRAME RATE %d" % lower, Color(0.92, 0.68, 0.2))
	if graphics_preset == "auto" and _hot_steps >= HOT_STEPS_TO_LOW:
		_lower_for_session("GRAPHICS LOWERED · PHONE RUNNING HOT")


## Lifts a lowered rate one step, or clears the ceiling once it reaches the rate the player picked.
func _raise_fps_ceiling() -> void:
	var up: int = DeviceProfile.step_up(fps_ceiling)
	if up <= 0 or up >= resolved_pick():
		fps_ceiling = -1
		callout_triggered.emit("FPS", "FRAME RATE BACK TO %d" % resolved_pick(), Color(0.45, 0.85, 0.55))
	else:
		fps_ceiling = up
		callout_triggered.emit("FPS", "FRAME RATE UP TO %d" % up, Color(0.45, 0.85, 0.55))


## Drops the tier to LOW until the app restarts or the player picks a preset again. Never raises it.
func _lower_for_session(reason: String) -> void:
	if active_tier == DeviceProfile.Tier.LOW:
		return
	session_tier_override = DeviceProfile.Tier.LOW
	_resolve_preset()
	callout_triggered.emit("LOW", reason, Color(0.92, 0.68, 0.2))


## Android low-memory signal: free what can be reloaded, and drop to LOW for this session.
func _on_memory_warning() -> void:
	KillFxCatalog.clear_cache()
	_lower_for_session("LOW MEMORY · GRAPHICS LOWERED")


## The app went to the background (a call, the home button). Pause a running match, as the pause button does.
func _on_app_paused() -> void:
	if match_active and not get_tree().paused:
		pause_requested.emit()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_OS_MEMORY_WARNING:
			_on_memory_warning()
		NOTIFICATION_APPLICATION_PAUSED:
			_on_app_paused()


func _clamp_settings() -> void:
	touch_sensitivity = clampf(touch_sensitivity, 0.4, 2.4)
	ads_sensitivity_mult = clampf(ads_sensitivity_mult, 0.2, 1.0)
	gyro_sensitivity = clampf(gyro_sensitivity, 0.3, 2.0)
	for k in button_sizes.keys():
		button_sizes[k] = clampf(float(button_sizes[k]), BUTTON_SIZE_MIN, BUTTON_SIZE_MAX)
	base_fov = clampf(base_fov, 60.0, 90.0)
	practice_bots = clampi(practice_bots, 0, NORMAL_BOT_COUNT)
	lan_match_minutes = clampi(lan_match_minutes, 1, 30)
	button_opacity = clampf(button_opacity, 0.3, 1.0)

## Default right-handed button centers in pixels, before any customization.
func button_default_pos(id: String, vp: Vector2) -> Vector2:
	var sc: float = 1.0
	if id == "fire_r":
		return Vector2(vp.x - 122.0 * sc, vp.y - 152.0 * sc)
	if id == "fire_l":
		return Vector2(96.0 * sc, vp.y * 0.50)
	if id == "ads":
		return Vector2(vp.x - 236.0 * sc, vp.y - 196.0 * sc)
	if id == "jump":
		return Vector2(vp.x - 86.0 * sc, vp.y - 266.0 * sc)
	if id == "crouch":
		return Vector2(vp.x - 208.0 * sc, vp.y - 92.0 * sc)
	if id == "reload":
		return Vector2(vp.x - 304.0 * sc, vp.y - 108.0 * sc)
	if id == "grenade":
		return Vector2(vp.x - 168.0 * sc, vp.y - 286.0 * sc)
	if id == "uav":
		return Vector2(vp.x - 62.0 * sc, vp.y * 0.42)
	if id == "switch":
		return Vector2(vp.x - 330.0 * sc, vp.y - 200.0 * sc)
	if id == "loadout":
		return Vector2(84.0 * sc, 196.0 * sc)
	if id == "slide":
		return Vector2(vp.x - 62.0, vp.y - 48.0)
	if id == "score":
		return Vector2(vp.x - 110.0 * sc, 42.0)
	return Vector2(vp.x - 42.0, 42.0)

func button_radius(id: String) -> float:
	return float(BUTTON_RADIUS.get(id, 30.0)) * button_size(id)

func button_size(id: String) -> float:
	return float(button_sizes.get(id, 1.0))

func set_button_size(id: String, value: float) -> void:
	button_sizes[id] = clampf(value, BUTTON_SIZE_MIN, BUTTON_SIZE_MAX)
	save_settings()

func set_all_button_sizes(value: float) -> void:
	for id in BUTTON_RADIUS.keys():
		button_sizes[id] = clampf(value, BUTTON_SIZE_MIN, BUTTON_SIZE_MAX)
	save_settings()

func reset_button_sizes() -> void:
	button_sizes.clear()
	save_settings()

## Where a button is drawn on screen right now (custom position, mirrored if left-handed).
func button_display_pos(id: String, vp: Vector2) -> Vector2:
	var c: Vector2 = button_default_pos(id, vp)
	if button_layout.has(id):
		var n: Array = button_layout[id]
		c = Vector2(float(n[0]) * vp.x, float(n[1]) * vp.y)
	var r: float = button_radius(id)
	c.x = clampf(c.x, r, maxf(r, vp.x - r))
	c.y = clampf(c.y, r, maxf(r, vp.y - r))
	if id == "pause":
		return c
	return _mirror_x(c, vp)

func joystick_rest_pos(vp: Vector2) -> Vector2:
	return _mirror_x(Vector2(148.0, vp.y - 148.0), vp)

func joystick_radius() -> float:
	return 74.0

func _mirror_x(c: Vector2, vp: Vector2) -> Vector2:
	if left_handed:
		return Vector2(vp.x - c.x, c.y)
	return c

## Saves a button's on-screen center (from a drag) into the right-handed layout.
func set_button_pos(id: String, display_pos: Vector2, vp: Vector2) -> void:
	var r: float = button_radius(id)
	var c: Vector2 = display_pos if id == "pause" else _mirror_x(display_pos, vp)
	c.x = clampf(c.x, r, maxf(r, vp.x - r))
	c.y = clampf(c.y, r, maxf(r, vp.y - r))
	button_layout[id] = [c.x / vp.x, c.y / vp.y]
	save_settings()

## Every gun the loadout can carry (the knife is always carried, so it is not listed).
func default_loadout() -> Array[String]:
	var first: Array[String] = ["m4a1"]
	return first

## Keeps one known gun: the first valid one in the list. Empty or unknown falls back to the M4A1.
func _clean_loadout(ids: Array) -> Array[String]:
	for wid in WeaponData.ORDER:
		if wid != WeaponData.KNIFE and ids.has(wid):
			var one: Array[String] = [wid]
			return one
	return default_loadout()

## Sets the guns to carry, saves them, and tells the HUD and player to follow.
func set_loadout(ids: Array) -> void:
	loadout = _clean_loadout(ids)
	save_settings()
	loadout_changed.emit()

func reset_button_layout() -> void:
	button_layout.clear()
	save_settings()
