class_name Hinged
extends Doors
## The doors of a migrated map: leaves of wood on their hinges, as Doors is asked for them. They swing
## away from who opens them, give way to who walks into them and fly open at a blast.

const TURN := 1.72

class Wing extends Doors.Box:
	var body: AnimatableBody3D
	var rest: Transform3D
	var out := 1.0 # the way it swings
	var angle := 0.0
	var speed := 0.0
	var haste := 1.0
	var turns := false # (it pushes what is loose only as it swings)
	var mid: Vector3

func setup(site: Node3D) -> void:
	reach = 1.7
	for d: Node3D in site.get_node("Doors").get_children():
		var w := Wing.new()
		w.rest = d.global_transform
		var lo: Vector3 = d.get_meta("lo")
		var hi: Vector3 = d.get_meta("hi")
		w.mid = (lo + hi) * 0.5
		w.at = w.rest * Vector3(w.mid.x, 0.0, w.mid.z)
		w.c = w.at
		var b := AnimatableBody3D.new()
		b.collision_layer = Phys.DOOR
		b.collision_mask = 0
		b.sync_to_physics = false
		b.set_meta("hit", "wood")
		b.set_meta("door", true)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(0.05, hi.y - lo.y, hi.z - lo.z - 0.02)
		cs.shape = bs
		cs.position = w.mid
		cs.set_meta("of", "wood")
		b.add_child(cs)
		add_child(b)
		b.global_transform = w.rest
		Phys.placed(b)
		var mi: Node = d.get_node("Leaf")
		mi.owner = null
		d.remove_child(mi)
		b.add_child(mi)
		w.body = b
		boxes.append(w)

## The leaves that hung in a doorway are gone (it is boarded up, or barred).
func take_off(p: Vector3, within: float) -> void:
	for i in range(boxes.size() - 1, -1, -1):
		var b := boxes[i] as Wing
		var c := b.rest * b.mid
		if absf(b.at.y - p.y) < 1.2 and Vector2(p.x - c.x, p.z - c.z).length() < within:
			b.body.queue_free()
			boxes.remove_at(i)

## The door within reach of p; of two, the one in front of who looks along `look`.
func nearest(p: Vector3, within := 1.7, look := Vector3.ZERO) -> Box:
	var best: Box = null
	var bd := INF
	for b: Wing in boxes:
		if absf(b.at.y - p.y) > 1.3:
			continue
		var d := Vector2(p.x - b.at.x, p.z - b.at.z).length()
		var c := b.body.global_transform * b.mid # (open, it is the leaf one reaches for)
		var d2 := Vector2(p.x - c.x, p.z - c.z).length()
		if minf(d, d2) > within:
			continue
		var to := (c if d2 < d else b.at) - p
		d = minf(d, d2) - 0.9 * Vector3(to.x, 0, to.z).normalized().dot(look)
		if d < bd:
			bd = d
			best = b
	return best

func inside(_p: Vector3) -> Box:
	return null

func openness(_p: Vector3) -> float:
	return 0.0

func toggle(b: Box) -> void:
	_from(b, get_viewport().get_camera_3d().global_position)
	set_open(b, b.want < 0.5)

func _from(b: Wing, p: Vector3) -> void:
	if b.angle < 0.05:
		b.out = 1.0 if (b.rest.affine_inverse() * p).x < 0.0 else -1.0

func set_open(b: Box, on: bool) -> void:
	if (b.want > 0.5) == on:
		return
	b.want = 1.0 if on else 0.0
	b.last = _t
	(b as Wing).haste = 1.0
	Sfx.at("wood_open" if on else "wood_close", b.at + Vector3(0, 1.1, 0), -2.0, randf_range(0.93, 1.07), 4.0)

func bump(p: Vector3) -> void:
	for b: Wing in boxes:
		if b.want < 0.5 and _t - b.last > 1.0 and absf(b.at.y - p.y) < 1.3 and Vector2(p.x - b.at.x, p.z - b.at.z).length() < 1.15:
			_from(b, p)
			set_open(b, true)

func blast(p: Vector3) -> void:
	for b: Wing in boxes:
		if b.at.distance_to(p) < 4.5:
			_from(b, p)
			set_open(b, true)
			b.haste = 4.0

func _physics_process(dt: float) -> void:
	_t += dt
	for b: Wing in boxes:
		var to: float = b.want * TURN
		if absf(b.angle - to) < 0.002 and absf(b.speed) < 0.01:
			if b.turns:
				b.turns = false
				Phys.placed(b.body)
			continue
		if not b.turns:
			b.turns = true
			Phys.placed(b.body, false)
		# (a hand's push and the frame's friction: quick at first, slow as it comes to rest)
		b.speed += (clampf((to - b.angle) * 26.0, -14.0, 14.0) * b.haste - b.speed * 7.5) * dt
		b.angle += b.speed * dt
		if b.angle < 0.0:
			b.angle = 0.0
			b.speed = 0.0
		if b.angle > TURN:
			b.angle = TURN
			b.speed *= -0.25
		b.body.global_transform = b.rest * Transform3D(Basis(Vector3.UP, b.angle * b.out), Vector3.ZERO)

func _process(_dt: float) -> void:
	pass

func reset() -> void:
	for b: Wing in boxes:
		b.want = 0.0
		b.angle = 0.0
		b.speed = 0.0
		b.body.global_transform = b.rest
		b.body.reset_physics_interpolation()
