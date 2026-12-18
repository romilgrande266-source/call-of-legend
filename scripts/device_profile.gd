class_name DeviceProfile
extends RefCounted
## What this phone can afford. Reads RAM (from /proc/meminfo on Android, with OS.get_memory_info as a fallback),
## the CPU core count and the GPU name, then picks the graphics tier the game uses when the setting is AUTO.
## Every number here is a starting estimate; the in-match governor in GameManager corrects it while playing.

enum Tier { LOW, MEDIUM, HIGH }

## MemTotal on Android reads a little under the marketing size: a 1 GB phone shows about 0.9 GB, 2 GB about
## 1.8 GB, 3 GB about 2.7 to 2.9 GB, and 4 GB about 3.5 to 3.8 GB. The cut-offs sit between those bands.
const RAM_LOW_MAX_MB: float = 2200.0
const RAM_MEDIUM_MAX_MB: float = 3200.0
## Used when the RAM cannot be read at all. Middle tier, so an unknown phone is neither starved nor overloaded.
const FALLBACK_RAM_MB: float = 3000.0
## Refresh rate assumed for the resolution governor when the screen does not report one.
const ASSUMED_REFRESH: int = 60
## Frame rate steps the game moves between when a phone cannot hold its rate. AUTO is not a step.
const FPS_STEPS: Array[int] = [30, 60, 120, 144]
## Phones with this many cores or fewer drop one tier even with enough RAM.
const SLOW_CPU_MAX_CORES: int = 4
## Name fragments of older or entry-level GPUs. A match drops the tier by one.
const WEAK_GPU_HINTS: Array[String] = ["Mali-4", "Mali-T7", "Adreno (TM) 3", "Adreno (TM) 4", "PowerVR SGX", "SGX"]

static var _ram_mb_cache: float = -1.0


## Total RAM in MB, cached after the first read.
static func ram_mb() -> float:
	if _ram_mb_cache < 0.0:
		_ram_mb_cache = _read_meminfo_mb()
		if _ram_mb_cache <= 0.0:
			var info: Dictionary = OS.get_memory_info()
			var phys: float = float(info.get("physical", 0)) / 1048576.0
			_ram_mb_cache = phys if phys > 0.0 else FALLBACK_RAM_MB
	return _ram_mb_cache


## The MemTotal line of /proc/meminfo, in MB. 0.0 when the file cannot be read.
static func _read_meminfo_mb() -> float:
	var f: FileAccess = FileAccess.open("/proc/meminfo", FileAccess.READ)
	if f == null:
		return 0.0
	var mb: float = 0.0
	for _i in range(3):
		var line: String = f.get_line()
		if line.begins_with("MemTotal:"):
			var parts: PackedStringArray = line.split(" ", false)
			if parts.size() >= 2:
				mb = parts[1].to_float() / 1024.0
			break
	f.close()
	return mb


static func cpu_cores() -> int:
	return maxi(1, OS.get_processor_count())


static func gpu_name() -> String:
	return RenderingServer.get_video_adapter_name()


static func has_weak_gpu() -> bool:
	var gpu: String = gpu_name()
	for hint in WEAK_GPU_HINTS:
		if gpu.contains(hint):
			return true
	return false


## The tier for a given RAM, core count and GPU. Pure, so the mapping can be tested with any numbers.
static func tier_for(ram: float, cores: int, weak_gpu: bool) -> int:
	var tier: int = Tier.HIGH
	if ram <= RAM_LOW_MAX_MB:
		tier = Tier.LOW
	elif ram <= RAM_MEDIUM_MAX_MB:
		tier = Tier.MEDIUM
	if tier == Tier.HIGH and cores <= SLOW_CPU_MAX_CORES:
		tier = Tier.MEDIUM
	if weak_gpu:
		tier = maxi(Tier.LOW, tier - 1)
	return tier


## The tier this device starts on when the graphics setting is AUTO.
static func detect_tier() -> int:
	return tier_for(ram_mb(), cpu_cores(), has_weak_gpu())


static func tier_name(tier: int) -> String:
	match tier:
		Tier.LOW:
			return "LOW"
		Tier.MEDIUM:
			return "MEDIUM"
		_:
			return "HIGH"


## Tier from a saved preset name ("low", "medium", "high"). Unknown names give MEDIUM.
static func tier_from_key(key: String) -> int:
	match key:
		"low":
			return Tier.LOW
		"high":
			return Tier.HIGH
		_:
			return Tier.MEDIUM


## One line for the settings screen, e.g. "3.1 GB RAM · 8 cores · Adreno (TM) 650".
static func summary() -> String:
	var gb: float = ram_mb() / 1024.0
	var gpu: String = gpu_name()
	if gpu == "":
		gpu = "unknown GPU"
	return "%.1f GB RAM  ·  %d cores  ·  %s" % [gb, cpu_cores(), gpu]


## The highest frame rate the game may run at: the rate wanted (the player's pick, or the AUTO default), a session
## ceiling when the phone has been running hot (0 = none), and the screen's refresh rate when it is known (hz > 0).
static func fps_cap_for(wanted: int, ceiling: int, hz: int) -> int:
	var cap: int = wanted
	if ceiling > 0:
		cap = mini(cap, ceiling)
	if hz > 0:
		cap = mini(cap, hz)
	return maxi(cap, 1)


## The next lower frame rate step below cap, or 0 when cap is already the lowest step.
static func step_down(cap: int) -> int:
	var lower: int = 0
	for step in FPS_STEPS:
		if step < cap and step > lower:
			lower = step
	return lower


## The next higher frame rate step above current, or 0 when current is already the highest.
static func step_up(current: int) -> int:
	for step in FPS_STEPS:
		if step > current:
			return step
	return 0


## The frame rate the resolution governor aims for. When the screen rate is unknown it aims at 60, so a phone
## that cannot show more than 60 is never pushed down in resolution for frames it cannot make.
static func governor_target_for(cap: int, hz: int) -> int:
	if hz > 0:
		return cap
	return mini(cap, ASSUMED_REFRESH)


## The screen rate from DisplayServer: 0 when the platform gives none (-1 on headless, NaN on some desktops).
static func screen_hz_from(raw: float) -> int:
	if is_nan(raw) or raw <= 0.0:
		return 0
	return roundi(raw)
