class_name Vault
extends RefCounted
## Over what stands in the way, or up onto it: what a body has before it that it could climb, felt
## with rays and with its own shape. The player and the soldiers climb by the same rule.

## What stops it: its own mask, or for the dead, who have no body of their own there, the walls.
static func _meets(b: Node3D) -> int:
	return b.collision_mask if b is CollisionObject3D else Phys.walls | Phys.PROP | Phys.LIMIT

static func fits(b: Node3D, at: Vector3, tall: float, way := Vector3.ZERO, wide := 0.27) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var c := CapsuleShape3D.new()
	c.radius = wide
	c.height = tall
	q.shape = c
	q.transform = Transform3D(Basis.IDENTITY, at + Vector3(0, tall * 0.5, 0))
	q.collision_mask = _meets(b)
	if b is CollisionObject3D:
		q.exclude = [b.get_rid()]
	var s := b.get_world_3d().direct_space_state
	if not s.intersect_shape(q, 1).is_empty():
		return false
	q.motion = way
	return way == Vector3.ZERO or s.cast_motion(q)[0] > 0.999

## Nothing, or { from, to, edge, T (seconds it takes), on (it is stood upon, not crossed), f }.
## step..reach: how high it may be; far: how near he has to be; own: his own kind; never: what is not to be climbed.
static func probe(b: Node3D, f: Vector3, step: float, reach: float, far: float, own: int, never: int) -> Dictionary:
	var p := b.global_position
	var ray := func(from: Vector3, to: Vector3) -> Dictionary: return Phys.ray(b, from, to, _meets(b) & ~own)
	var near := INF
	var hit := {}
	for i in 9:
		var y := 0.3 + 0.2 * i
		var h: Dictionary = ray.call(p + Vector3(0, y, 0), p + Vector3(0, y, 0) + f * far)
		if not h.is_empty() and absf(h["normal"].y) < 0.6 and h["normal"].dot(f) < -0.45:
			var d: float = (h["position"] - p).dot(f)
			if d < near - 0.02:
				near = d
				hit = h
	if hit.is_empty() or (hit["collider"] as CollisionObject3D).collision_layer & never:
		return {}
	# its top, felt from above; under whatever hangs over it
	var above := 2.3
	var lid: Dictionary = ray.call(p + Vector3(0, 0.9, 0), p + Vector3(0, above, 0))
	if not lid.is_empty():
		above = lid["position"].y - p.y - 0.04
	var top := func(d: float) -> float:
		var h: Dictionary = ray.call(p + f * d + Vector3(0, above, 0), p + f * d - Vector3(0, 2.6, 0))
		return h["position"].y if not h.is_empty() and h["normal"].y > 0.6 and h["position"].y < p.y + above - 0.06 else (-INF if h.is_empty() else INF)
	var y0: float = top.call(near + 0.07)
	var tall := y0 - p.y
	if tall == INF or tall < step or tall > reach:
		return {}
	var edge := p + f * near
	edge.y = y0
	# how deep it is, and what is past it
	var deep := INF
	for i in range(1, 10):
		var y: float = top.call(near + 0.07 + 0.12 * i)
		if y > y0 + 0.3:
			break
		if y < y0 - 0.35:
			deep = 0.07 + 0.12 * i
			break
	var up := p + Vector3(0, tall + 0.05, 0)
	if deep < 1.0 and tall < 1.35:
		var to := p + f * (near + deep + 0.4)
		to.y = y0 + 0.05
		var floor_y: float = top.call(near + deep + 0.4)
		if floor_y > y0 - 2.4 and floor_y < y0 and fits(b, p + Vector3(0, 0.06, 0), 0.9, Vector3(0, tall, 0)) and fits(b, up, 0.9, to - up) and fits(b, Vector3(to.x, floor_y + 0.06, to.z), 1.0):
			return {"from": p, "to": to, "edge": edge, "T": 0.42 + 0.17 * tall, "on": false, "f": f, "floor": floor_y, "tall": tall}
	var stand := p + f * (near + 0.36)
	stand.y = y0 + 0.02
	if fits(b, p + Vector3(0, 0.06, 0), 0.9, Vector3(0, tall, 0)) and fits(b, up, 0.9, Vector3(stand.x, up.y, stand.z) - up):
		return {"from": p, "to": stand, "edge": edge, "T": 0.42 + 0.3 * tall, "on": true, "f": f, "floor": y0, "tall": tall}
	return {}

## Where he is at u (0..1) of it: up on the hands, the knees after them, and across.
static func at(o: Dictionary, u: float) -> Vector3:
	var a: Vector3 = o["from"]
	var b: Vector3 = o["to"]
	var up := smoothstep(0.0, 0.62 if o["on"] else 0.55, u)
	var on := smoothstep(0.4, 1.0, u) if o["on"] else maxf(0.0, u - 0.28) / 0.72
	return Vector3(lerpf(a.x, b.x, on), lerpf(a.y, b.y, up), lerpf(a.z, b.z, on))
