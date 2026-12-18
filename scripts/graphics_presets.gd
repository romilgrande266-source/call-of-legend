class_name GraphicsPresets
extends RefCounted
## The three graphics presets and exactly what each one turns on. GameManager reads the active one.
##
## fps_auto      the frame rate when the player leaves the frame rate on AUTO (a chosen rate is kept)
## adaptive       true: the 3D resolution steps down and up with the frame rate (keep_60fps)
## render_scale   the fixed 3D resolution when adaptive is false
## msaa           Viewport.MSAA value; -1 keeps the project default
## glow           the glow post effect is allowed (the player can still turn it off)
## kill_fx        the equipped 3D kill effect plays
## sniper_anim    the M24 bolt and ring play on your sniper kills
## view_distance  how far the camera draws
## fx_scale       share of the spark and particle counts that are drawn
## preview        shop 3D previews: "off" (plain tile), "slow" (about 4 renders a second), "live" (every frame)

const PRESETS: Array = [
	{
		"name": "LOW",
		"fps_auto": 30,
		"adaptive": false,
		"render_scale": 0.7,
		"msaa": 0,
		"glow": false,
		"kill_fx": false,
		"sniper_anim": false,
		"view_distance": 150.0,
		"fx_scale": 0.5,
		"preview": "off",
	},
	{
		"name": "MEDIUM",
		"fps_auto": 60,
		"adaptive": true,
		"render_scale": 1.0,
		"msaa": 0,
		"glow": false,
		"kill_fx": true,
		"sniper_anim": true,
		"view_distance": 220.0,
		"fx_scale": 0.75,
		"preview": "slow",
	},
	{
		"name": "HIGH",
		"fps_auto": 60,
		"adaptive": true,
		"render_scale": 1.0,
		"msaa": -1,
		"glow": true,
		"kill_fx": true,
		"sniper_anim": true,
		"view_distance": 280.0,
		"fx_scale": 1.0,
		"preview": "live",
	},
]


## The preset dictionary for a DeviceProfile.Tier value.
static func for_tier(tier: int) -> Dictionary:
	return PRESETS[clampi(tier, 0, PRESETS.size() - 1)] as Dictionary


## One line for the settings screen that says what the preset does, in plain words.
static func describe(tier: int) -> String:
	var p: Dictionary = for_tier(tier)
	var parts: PackedStringArray = []
	parts.append("%d FPS by default" % int(p["fps_auto"]))
	if bool(p["adaptive"]):
		parts.append("resolution adjusts to keep the frame rate")
	else:
		parts.append("fixed %d%% resolution" % roundi(float(p["render_scale"]) * 100.0))
	parts.append("glow on" if bool(p["glow"]) else "glow off")
	parts.append("kill effects on" if bool(p["kill_fx"]) else "kill effects off")
	match String(p["preview"]):
		"off":
			parts.append("no 3D skin previews")
		"slow":
			parts.append("skin previews refresh slowly")
		_:
			parts.append("live skin previews")
	return "  ·  ".join(parts)
