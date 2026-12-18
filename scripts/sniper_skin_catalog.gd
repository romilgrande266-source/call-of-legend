class_name SniperSkinCatalog
extends RefCounted
## The sniper skins sold in the shop. Each skin is its own rifle, built by SniperModels: its own shape and parts,
## a body colour, a glow colour for its parts, lens, muzzle flash and shot burst, and a haze around the rifle.

## id, shop name, price in coins, glow colour (hex), body colour (hex), muzzle flash core (hex), haze kind.
## Haze kinds: "sparks", "smoke", "embers", "mist", "motes" (see SniperSkin).
const SKINS: Array = [
	{"id": "railgun", "name": "Railgun", "price": 900, "glow": "4fc3ff", "body": "2b3440", "flash_core": "e6f7ff", "haze": "sparks"},
	{"id": "bio_crystal", "name": "Bio-Crystal", "price": 1000, "glow": "b04dff", "body": "2a2236", "flash_core": "f1d9ff", "haze": "motes"},
	{"id": "toxic", "name": "Toxic", "price": 900, "glow": "7dff2a", "body": "27331f", "flash_core": "eaffd0", "haze": "smoke"},
	{"id": "inferno", "name": "Inferno", "price": 1100, "glow": "ff7a1a", "body": "2e2420", "flash_core": "fff0c2", "haze": "embers"},
	{"id": "frost", "name": "Frost", "price": 1100, "glow": "9fe6ff", "body": "d6eefa", "flash_core": "f2fbff", "haze": "mist"},
	{"id": "laser", "name": "Laser", "price": 1300, "glow": "ff2b2b", "body": "2a2a2e", "flash_core": "ffd6d6", "haze": "sparks"},
	{"id": "gauss", "name": "Gauss", "price": 1300, "glow": "2f8cff", "body": "252b36", "flash_core": "dbeaff", "haze": "sparks"},
	{"id": "cyber", "name": "Cyber", "price": 1500, "glow": "2de0d0", "body": "1f2c2e", "flash_core": "d5fff9", "haze": "motes"},
	{"id": "void", "name": "Void", "price": 1600, "glow": "8a2be2", "body": "1d1729", "flash_core": "ead6ff", "haze": "mist"},
	{"id": "solar", "name": "Solar", "price": 1800, "glow": "ffd24a", "body": "ece6d6", "flash_core": "fff6d0", "haze": "motes"},
]


## The catalog entry for a skin id, or an empty dictionary if the id is unknown.
static func find(id: String) -> Dictionary:
	for s in SKINS:
		if String((s as Dictionary)["id"]) == id:
			return s
	return {}


static func color_of(id: String) -> Color:
	var s: Dictionary = find(id)
	if s.is_empty():
		return Color.WHITE
	return Color(String(s["glow"]))
