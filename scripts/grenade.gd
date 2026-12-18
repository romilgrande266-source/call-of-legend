class_name FragGrenade
extends RigidBody3D
## Throwable M67 fragmentation grenade with bounce physics and radial blast.

var fuse: float = 2.0
var blast_radius: float = 7.2
var max_damage: float = 145.0
## True on phones that only show another player's grenade. Its blast is visual only.
var visual_only: bool = false

func _ready() -> void:
	collision_layer = 8
	collision_mask = 1 | 4
	mass = 0.4
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.42
	pm.friction = 0.55
	physics_material_override = pm

func _physics_process(delta: float) -> void:
	fuse -= delta
	if fuse <= 0.0:
		VfxManager.trigger_explosion(get_parent(), global_position, blast_radius, max_damage, "M67 FRAG", visual_only)
		queue_free()
