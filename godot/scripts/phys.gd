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
const FENCE := 4096 # (zombies) wire and bars: they stop who walks, not what flies
const HULL := 2048 # a migrated map's simple solids, for those who walk (its true faces are WORLD, for what flies)

const SOLID := WORLD | DOOR
const LOOSE := PROP | BODY | GUN | NADE
static var walls := SOLID # what stops those who walk (a migrated map has simpler solids for them)

## A step of up to `most` metres taken as one: called before the body moves, it lifts it onto what is
## before its feet. How much it rose.
static func climb(b: CharacterBody3D, dt: float, most := 0.36) -> float:
	var go := Vector3(b.velocity.x, 0, b.velocity.z) * dt
	if go.length_squared() < 1e-7 or not b.is_on_floor():
		return 0.0
	var ahead := go + go.normalized() * 0.06
	var t := b.global_transform
	var hit := KinematicCollision3D.new()
	if not b.test_move(t, ahead, hit) or hit.get_normal().y > 0.7:
		return 0.0
	var up := Vector3(0, most, 0)
	if b.test_move(t, up, hit):
		up = hit.get_travel()
		if up.y < 0.05:
			return 0.0
	t.origin += up
	if b.test_move(t, ahead):
		return 0.0
	t.origin += ahead
	if not b.test_move(t, -up, hit) or hit.get_normal().y < 0.6:
		return 0.0
	var rise := up.y + hit.get_travel().y
	if rise < 0.02:
		return 0.0
	b.global_position.y += rise + 0.01
	return rise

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

## A body that is only ever put where it goes (who walks, a door): to the engine a still one. What moves by itself is worked
## out at every step on every thread there is, a hundred times what the step has to do when nothing loose is on the go;
## and who walks asks for himself what is before him.
static func placed(b: PhysicsBody3D, still := true) -> void:
	PhysicsServer3D.body_set_mode(b.get_rid(), PhysicsServer3D.BODY_MODE_STATIC if still else PhysicsServer3D.BODY_MODE_KINEMATIC)

static func ray(from: Node3D, a: Vector3, b: Vector3, mask: int, exclude: Array[RID] = []) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b, mask, exclude)
	return from.get_world_3d().direct_space_state.intersect_ray(q)
