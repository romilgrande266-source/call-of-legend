class_name ShotgunSkinCatalog
extends RefCounted
## The shotgun (M870) skins sold in the shop. Each skin is its own model, fitted onto the M870's size, grips and sight.
## "fit" holds that fit: "turn" moves the model's own space onto the rig's space (muzzle at -Z, stock at +Z, origin at
## the receiver). The points are in the model's own space. "sight" is the front sight: ADS lines it up with the crosshair.

## id, shop name, price in coins, glow colour (hex), body colour (hex), fit.
const SKINS: Array = [
	{
		"id": "glorious_blaze",
		"name": "Glorious Blaze",
		"price": 1300,
		"glow": "ff7a1a",
		"flash_core": "ffe9a8",
		"body": "2b2e33",
		"fire_sound": "shot_glorious_blaze",
		"kill_sound": "kill_glorious_blaze",
		"fit": {
			"file": "res://models/shotgun_glorious_blaze.glb",
			"turn": Transform3D(Basis(Vector3(0.0, 0.0, 0.07626), Vector3(0.0, 0.030876, 0.0), Vector3(-0.020706, 0.0, 0.0)), Vector3(0.0, -0.041669, -0.197029)),
			"muzzle": Vector3(-4.25086, 0.82676, 0.0),
			"sight": Vector3(-4.00318, 1.80995, 0.0),
			"rear_hand": Vector3(5.20624, 0.86986, 0.0),
			"front_hand": Vector3(-0.17009, -0.43113, 0.0),
			"movers": {},
			"hand_on_slide": false,
		},
	},
]


## The catalog entry for a skin id, or an empty dictionary if the id is unknown.
static func find(id: String) -> Dictionary:
	for s in SKINS:
		if String((s as Dictionary)["id"]) == id:
			return s
	return {}


## The fit for a skin id (the model file and the points), or an empty dictionary if the id is unknown.
static func fit_of(id: String) -> Dictionary:
	var s: Dictionary = find(id)
	if s.is_empty():
		return {}
	return s["fit"] as Dictionary


## The kill sound id for a skin (AudioManager loads it only if its file is there), or "" for the standard kill sound.
static func kill_sound_of(id: String) -> String:
	var s: Dictionary = find(id)
	if s.is_empty() or not s.has("kill_sound"):
		return ""
	return String(s["kill_sound"])


## The fire sound id for a skin (AudioManager loads it only if its file is there), or "" for the standard shotgun sound.
static func fire_sound_of(id: String) -> String:
	var s: Dictionary = find(id)
	if s.is_empty() or not s.has("fire_sound"):
		return ""
	return String(s["fire_sound"])


static func color_of(id: String) -> Color:
	var s: Dictionary = find(id)
	if s.is_empty():
		return Color.WHITE
	return Color(String(s["glow"]))
