class_name AirDrop
extends Node3D
## Ammo air drop: a supply crate on a parachute. It drops in, lands, and waits until the player walks onto it.
## The model is built from primitive meshes in code, so it needs no imported file.

const FALL_HEIGHT: float = 40.0
const FALL_TIME: float = 7.0
const PICKUP_RADIUS: float = 2.0
const LIFETIME: float = 45.0

var _chute: Node3D = null
var _marker: MeshInstance3D = null
var _landed: bool = false
var _landed_for: float = 0.0
var _spin: float = 0.0


func _ready() -> void:
	_build_crate()
	_build_chute()
	_build_marker()


## Starts the drop: the crate falls from above the ground point and lands on it.
func begin(ground: Vector3) -> void:
	global_position = ground + Vector3.UP * FALL_HEIGHT
	var tw := create_tween()
	tw.tween_property(self, "global_position:y", ground.y, FALL_TIME)
	tw.tween_callback(_on_landed)


## True once the crate has landed and the player is standing on it.
func try_collect(from: Vector3) -> bool:
	if not _landed:
		return false
	var d := from - global_position
	return absf(d.y) < 2.0 and Vector2(d.x, d.z).length() <= PICKUP_RADIUS


## The player took the crate: remove it.
func collect() -> void:
	queue_free()


func _process(delta: float) -> void:
	if _chute != null:
		_spin += delta
		_chute.rotation.y = _spin * 0.6
	if _landed:
		_landed_for += delta
		if _landed_for >= LIFETIME:
			queue_free()
	if _marker != null:
		var pulse: float = 1.0 + 0.1 * sin(float(Time.get_ticks_msec()) / 1000.0 * 5.0)
		_marker.scale = Vector3(pulse, 1.0, pulse)


func _on_landed() -> void:
	_landed = true
	if _chute != null:
		_chute.queue_free()
		_chute = null


func _build_crate() -> void:
	var wood: Material = load("res://assets/materials/mat_crate.tres") as Material
	var gold: Material = _plain(Color(0.92, 0.68, 0.2), true)
	_add_box(Vector3(0.9, 0.6, 0.7), Vector3(0.0, 0.3, 0.0), wood, self)
	# gold band around the middle and a gold lid stripe, so the crate reads as a supply drop
	_add_box(Vector3(0.94, 0.08, 0.74), Vector3(0.0, 0.3, 0.0), gold, self)
	_add_box(Vector3(0.5, 0.03, 0.5), Vector3(0.0, 0.62, 0.0), gold, self)


func _build_chute() -> void:
	_chute = Node3D.new()
	add_child(_chute)
	var cloth: Material = _plain(Color(0.82, 0.78, 0.66), false)
	var cord: Material = _plain(Color(0.15, 0.15, 0.13), false)
	var canopy := MeshInstance3D.new()
	var dome := SphereMesh.new()
	dome.radius = 1.8
	dome.height = 3.6
	canopy.mesh = dome
	canopy.material_override = cloth
	canopy.position = Vector3(0.0, 3.4, 0.0)
	canopy.scale = Vector3(1.0, 0.42, 1.0)
	_chute.add_child(canopy)
	for corner in [Vector3(0.42, 0.62, 0.32), Vector3(-0.42, 0.62, 0.32), Vector3(0.42, 0.62, -0.32), Vector3(-0.42, 0.62, -0.32)]:
		var rim := Vector3(corner.x * 3.0, 3.2, corner.z * 3.0)
		_strut(corner, rim, cord, _chute)


func _build_marker() -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = 1.1
	disc.bottom_radius = 1.1
	disc.height = 0.02
	_marker = MeshInstance3D.new()
	_marker.mesh = disc
	_marker.material_override = _plain(Color(1.0, 0.8, 0.3), true)
	_marker.position = Vector3(0.0, 0.01, 0.0)
	add_child(_marker)


func _add_box(size: Vector3, at: Vector3, mat: Material, parent: Node3D) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = at
	parent.add_child(mi)


## A thin cylinder from point a to point b, used for the parachute cords.
func _strut(a: Vector3, b: Vector3, mat: Material, parent: Node3D) -> void:
	var dir: Vector3 = b - a
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.015
	cyl.bottom_radius = 0.015
	cyl.height = dir.length()
	mi.mesh = cyl
	mi.material_override = mat
	mi.transform = Transform3D(Basis(Quaternion(Vector3.UP, dir.normalized())), (a + b) * 0.5)
	parent.add_child(mi)


func _plain(color: Color, glow: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.8
	if glow:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = 1.4
	return m
