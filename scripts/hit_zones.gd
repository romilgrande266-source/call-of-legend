class_name HitZones
extends RefCounted
## Shot volumes (collision layer 16) for the armored soldier model, shared by bots and LAN players.
## The volumes are fitted to the model's own parts (each box encloses the vertices of the parts it covers, with a
## 2 cm margin) and are parented to the bones they cover, so they move with every pose: crouch, slide, lean and the
## death fall. Zones do not block walking. Shots ignore the walking capsules (layer 4), so a shot that lands on the
## helmet is always a headshot.

const LAYER: int = 16

## Fallback volumes, used only when a rig has no bones. Same numbers as the first version of the model fit.
const BODY_RADIUS: float = 0.46
const BODY_TOP: float = 1.62
const HEAD_CENTER_Y: float = 1.90
const HEAD_RADIUS: float = 0.28

## Every zone: the bone it follows, its centre and its size in that bone's own frame, in model units (the model
## is scaled 0.67 by its parent, and the shapes inherit that). Bone frames are axis aligned at rest.
const BONE_ZONES: Array = [
	{"zone": "head", "bone": "Head", "center": Vector3(0.0, 0.2781, -0.025), "size": Vector3(0.7497, 0.7635, 0.6497)},
	{"zone": "body", "bone": "Spine", "center": Vector3(0.0, -0.3617, -0.0475), "size": Vector3(1.0637, 2.4162, 0.6647)},
	{"zone": "body", "bone": "UpperArm_L", "center": Vector3(-0.08, 0.145, -0.01), "size": Vector3(0.5597, 0.9097, 0.5397)},
	{"zone": "body", "bone": "UpperArm_R", "center": Vector3(0.08, 0.145, -0.01), "size": Vector3(0.5597, 0.9097, 0.5397)},
	{"zone": "body", "bone": "LowerArm_L", "center": Vector3(-0.19, -0.11, -0.0175), "size": Vector3(0.3997, 0.9597, 0.4147)},
	{"zone": "body", "bone": "LowerArm_R", "center": Vector3(0.19, -0.11, -0.0175), "size": Vector3(0.3997, 0.9597, 0.4147)},
]


## Adds the zones to the rig's bones, so they follow its pose. Each zone stores meta_key = meta_value for lookup,
## and "hit_zone" = "body" or "head". Falls back to fixed zones on owner_node when a bone is missing.
static func build_on_rig(owner_node: Node3D, rig: Node3D, meta_key: String, meta_value: Variant) -> Array[StaticBody3D]:
	var body_root: Node = rig.get_node_or_null("Body")
	var search_root: Node = body_root if body_root != null else rig
	var bones: Array[Node3D] = []
	for spec in BONE_ZONES:
		var bone := search_root.find_child(String(spec["bone"]), true, false) as Node3D
		if bone == null:
			push_warning("HitZones: rig has no bone %s, using fixed zones." % String(spec["bone"]))
			return build(owner_node, meta_key, meta_value)
		bones.append(bone)
	var zones: Array[StaticBody3D] = []
	for i in range(BONE_ZONES.size()):
		var spec: Dictionary = BONE_ZONES[i]
		zones.append(_bone_zone(bones[i], String(spec["zone"]), spec["center"] as Vector3, spec["size"] as Vector3, meta_key, meta_value))
	return zones


## Fixed zones on owner_node (no bones): a capsule for the body and a sphere for the head. Fallback only.
static func build(owner_node: Node3D, meta_key: String, meta_value: Variant) -> Array[StaticBody3D]:
	var body_shape := CapsuleShape3D.new()
	body_shape.radius = BODY_RADIUS
	body_shape.height = BODY_TOP
	var head_shape := SphereShape3D.new()
	head_shape.radius = HEAD_RADIUS
	var zones: Array[StaticBody3D] = []
	zones.append(_zone(owner_node, "body", body_shape, Vector3(0.0, BODY_TOP * 0.5, 0.0), meta_key, meta_value))
	zones.append(_zone(owner_node, "head", head_shape, Vector3(0.0, HEAD_CENTER_Y, 0.0), meta_key, meta_value))
	return zones


static func _bone_zone(bone: Node3D, zone: String, center: Vector3, size: Vector3, meta_key: String, meta_value: Variant) -> StaticBody3D:
	var box := BoxShape3D.new()
	box.size = size
	var body := _zone(bone, zone, box, center, meta_key, meta_value)
	return body


static func _zone(parent_node: Node3D, zone: String, shape: Shape3D, pos: Vector3, meta_key: String, meta_value: Variant) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = LAYER
	body.collision_mask = 0
	body.set_meta("hit_zone", zone)
	body.set_meta(meta_key, meta_value)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = pos
	body.add_child(cs)
	parent_node.add_child(body)
	return body


## True when a shot's collider is a head zone.
static func is_head(col: Object) -> bool:
	return col is Node and String((col as Node).get_meta("hit_zone", "")) == "head"


## Turns a set of zones on (alive) or off (dead).
static func set_active(zones: Array[StaticBody3D], on: bool) -> void:
	for z in zones:
		if is_instance_valid(z):
			z.collision_layer = LAYER if on else 0
