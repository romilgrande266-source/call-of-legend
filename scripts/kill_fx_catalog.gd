class_name KillFxCatalog
extends RefCounted
## The kill effects sold in the shop. Each effect is one PNG strip of FRAME_COUNT frames, left to
## right, on a transparent background, drawn with normal alpha blending so each colour stays true.

const FRAME_W: int = 292
const FRAME_H: int = 132
const FRAME_COUNT: int = 7
const PLAY_FPS: float = 12.0
const DIR: String = "res://assets/kill_fx/"

## id, shop name, price in coins, accent colour (hex), strip file.
const EFFECTS: Array = [
	{"id": "pixel_shatter", "name": "Pixel Shatter", "price": 300, "color": "ff5a3c", "file": "fx_01_pixel_shatter.png"},
	{"id": "soul_ascension", "name": "Soul Ascension", "price": 400, "color": "3fe0d0", "file": "fx_02_soul_ascension.png"},
	{"id": "lightning_strike", "name": "Lightning Strike", "price": 500, "color": "6cb8ff", "file": "fx_03_lightning_strike.png"},
	{"id": "black_hole", "name": "Black Hole", "price": 700, "color": "9b5cff", "file": "fx_04_black_hole.png"},
	{"id": "flame_pillar", "name": "Flame Pillar", "price": 600, "color": "ff7a1f", "file": "fx_05_flame_pillar.png"},
	{"id": "frost_shatter", "name": "Frost Shatter", "price": 600, "color": "8fd8ff", "file": "fx_06_frost_shatter.png"},
	{"id": "gold_coins", "name": "Gold Coins", "price": 800, "color": "f2c357", "file": "fx_07_gold_coins.png"},
	{"id": "skull_nova", "name": "Skull Nova", "price": 900, "color": "ff3b3b", "file": "fx_08_skull_nova.png"},
	{"id": "matrix_glitch", "name": "Matrix Glitch", "price": 1000, "color": "3ddc84", "file": "fx_09_matrix_glitch.png"},
	{"id": "angelic_beam", "name": "Angelic Beam", "price": 1500, "color": "ffe08a", "file": "fx_10_angelic_beam.png"},
]

static var _textures: Dictionary = {}


## Releases the decoded strips. Only the shop shows them, so it calls this when it closes, and the game calls
## it on a low-memory warning. They load again the next time they are needed.
static func clear_cache() -> void:
	_textures.clear()


## The catalog entry for an effect id, or an empty dictionary if the id is unknown.
static func find(id: String) -> Dictionary:
	for e in EFFECTS:
		if String((e as Dictionary)["id"]) == id:
			return e
	return {}


static func color_of(id: String) -> Color:
	var e: Dictionary = find(id)
	if e.is_empty():
		return Color.WHITE
	return Color(String(e["color"]))


## The whole strip for one effect.
static func strip(id: String) -> Texture2D:
	if not _textures.has(id):
		var e: Dictionary = find(id)
		if e.is_empty():
			return null
		_textures[id] = load(DIR + String(e["file"])) as Texture2D
	return _textures[id]


## The frames of one effect as separate textures, ready for a TextureRect.
static func frames(id: String) -> Array[AtlasTexture]:
	var out: Array[AtlasTexture] = []
	var tex: Texture2D = strip(id)
	if tex == null:
		return out
	for i in range(FRAME_COUNT):
		var at := AtlasTexture.new()
		at.atlas = tex
		at.region = Rect2(i * FRAME_W, 0, FRAME_W, FRAME_H)
		out.append(at)
	return out
