class_name Phys
extends RefCounted
## The physics layers, and the small things every body in the yard shares.

const WORLD := 1 # containers, ground, machines
const PLAYER := 2
const SOLDIER := 4 # a standing soldier's capsule
const PROP := 8 # cones, drums, crates, cans
const BODY := 32 # ragdolls
const GUN := 64 # dropped rifles, magazines, helmets
const CASE := 128 # spent brass
const NADE := 256
const DOOR := 512 # the containers' leaves
const LIMIT := 1024 # the yard's end, for those who walk

const SOLID := WORLD | DOOR
const LOOSE := PROP | BODY | GUN | NADE

## A push from a point outward on everything loose within `radius`.
static func blast(from: Node3D, p: Vector3, strength: float, radius: float, mask := LOOSE | CASE, per_kg := 5.0) -> void:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = radius
	q.shape = s
	q.transform = Transform3D(Basis.IDENTITY, p)
	q.collision_mask = mask
	var done := {}
	for h in from.get_world_3d().direct_space_state.intersect_shape(q, 96):
		var b := h["collider"] as RigidBody3D
		if b == null or done.has(b) or b.freeze:
			continue
		done[b] = true
		var c := b.global_transform * b.center_of_mass
		var d := c - p
		var dist := maxf(d.length(), 0.3)
		var k := pow(maxf(0.0, 1.0 - dist / radius), 1.4)
		# (a light thing is thrown no faster than its area lets the blast throw it)
		var j := minf(strength * k, b.mass * per_kg * 6.0 * k + 4.0 * k)
		var dir := (d / dist + Vector3(0, 0.45, 0)).normalized()
		b.sleeping = false
		b.apply_impulse(dir * j, Vector3(randf_range(-0.12, 0.12), randf_range(-0.1, 0.1), randf_range(-0.12, 0.12)))

static func ray(from: Node3D, a: Vector3, b: Vector3, mask: int, exclude: Array[RID] = []) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b, mask, exclude)
	return from.get_world_3d().direct_space_state.intersect_ray(q)
