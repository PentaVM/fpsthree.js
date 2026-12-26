class_name Doors
extends Node3D
## Containers with doors that open (the web game's doors.js): two steel leaves on real
## hinges. They swing by a push of the hand, a shoulder, a blast; shut, they latch. Inside
## it is dark, the storm is muffled, and nobody outside sees in.

const L := 6.06
const W := 2.44
const H := 2.59
const OPEN := 1.6755 # 96 degrees
const AT := [Vector3(53.75, 0, 0.845), Vector3(28.15, 0, 14.29), Vector3(40.95, 0, 28.34)]
const PAINT := [Color(0.486, 0.173, 0.125), Color(0.541, 0.416, 0.133), Color(0.353, 0.365, 0.38)]

class Leaf:
	var rb: RigidBody3D
	var sd := 1.0
	var pivot: Vector3
	var latched := true

class Box:
	var c: Vector3
	var at: Vector3 # where one stands to open it
	var want := 0.0
	var leaves: Array[Leaf] = []
	var last := -9.0

var reach := 2.4 # from how far one opens them
var boxes: Array[Box] = []
var work: OmniLight3D
var _t := 0.0

func setup(world: Node3D) -> void:
	# the baked yard holds the leaves shut and still: ours take their place
	for mi in world.get_children():
		if mi is MeshInstance3D:
			for a in AT:
				if absf(mi.position.x - (a.x - 3.05)) < 0.03 and absf(absf(mi.position.z - a.z) - 1.2) < 0.03 and absf(mi.position.y) < 0.01:
					mi.queue_free()
	for i in AT.size():
		var b := Box.new()
		b.c = AT[i]
		b.at = b.c + Vector3(-L / 2 - 0.9, 0, 0)
		for sd in [1.0, -1.0]:
			b.leaves.append(_leaf(b.c, sd, PAINT[i]))
		boxes.append(b)
	work = OmniLight3D.new() # (the engine's own, and not a Spark: the bars' shadows on the door are its work)
	work.light_color = Color(1, 0.79, 0.57)
	work.omni_range = 11.0
	work.shadow_enabled = true
	add_child(work)
	Weigh.add(work)
	Lit.sparks.append(work)

func _leaf(c: Vector3, sd: float, col: Color) -> Leaf:
	var lw := W / 2 - 0.04
	var lh := H - 0.42
	var lf := Leaf.new()
	lf.sd = sd
	lf.pivot = c + Vector3(-L / 2 - 0.02, 0, sd * (W / 2 - 0.02))
	var rb := RigidBody3D.new()
	rb.mass = 58.0
	rb.collision_layer = Phys.DOOR
	rb.collision_mask = Phys.PLAYER | Phys.SOLDIER | Phys.LOOSE
	rb.angular_damp = 0.8
	rb.gravity_scale = 0.0
	rb.can_sleep = false
	rb.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	rb.set_meta("hit", "metal")
	rb.set_meta("door", true)
	var m := Props.paint(col, 0.5, 0.25, 0.7, 0.8)
	var steel := Props.paint(Color(0.3, 0.31, 0.32), 0.4, 0.8, 0.8, 0.6)
	var rubber := Props.paint(Color(0.03, 0.03, 0.03), 0.9, 0.0, 0.0, 0.4)
	var mid := Vector3(0, 0.21 + lh / 2, -sd * lw / 2)
	# the sheet with its three pressed ribs, the frame round it, the seal
	Props._mesh(rb, Props.bbox(Vector3(0.012, lh, lw)), m, mid)
	for k in [1, 2, 3]:
		Props._mesh(rb, Props._rounded(Vector3(0.05, lh - 0.22, 0.075), 0.012), m, mid + Vector3(-0.012, 0, sd * lw * (0.5 - k / 4.0)))
	for y in [-lh / 2 + 0.03, lh / 2 - 0.03]:
		Props._mesh(rb, Props._rounded(Vector3(0.05, 0.06, lw), 0.008), m, mid + Vector3(0, y, 0))
	for z in [-lw / 2 + 0.03, lw / 2 - 0.03]:
		Props._mesh(rb, Props._rounded(Vector3(0.05, lh, 0.06), 0.008), m, mid + Vector3(0, 0, z))
	Props._mesh(rb, Props.bbox(Vector3(0.02, lh + 0.02, 0.02)), rubber, mid + Vector3(0.02, 0, -sd * (lw / 2 + 0.004)))
	# two locking bars, their guides, cams and handles
	for f in [0.25, 0.75]:
		var z: float = -sd * lw * f
		Props._mesh(rb, Props.lathe([[0.017, 0.0], [0.017, lh + 0.12]], 20), steel, Vector3(-0.06, 0.15, z))
		for y in [0.3, 0.9, 1.6, 2.2]:
			Props._mesh(rb, Props._rounded(Vector3(0.045, 0.07, 0.085), 0.008), steel, Vector3(-0.045, y, z))
		for y in [0.15, 0.27 + lh]:
			Props._mesh(rb, Props._rounded(Vector3(0.05, 0.05, 0.09), 0.01), steel, Vector3(-0.06, y, z))
		Props._mesh(rb, Props._rounded(Vector3(0.014, 0.036, 0.42), 0.006), steel, Vector3(-0.085, 1.08 + (0.12 if f > 0.5 else 0.0), z + sd * 0.17))
		Props._mesh(rb, Props._rounded(Vector3(0.05, 0.09, 0.06), 0.008), steel, Vector3(-0.05, 1.08 + (0.12 if f > 0.5 else 0.0), z + sd * 0.33))
	for y in [0.4, 0.95, 1.5, 2.1]: # the hinges
		Props._mesh(rb, Props.lathe([[0.02, 0.0], [0.02, 0.11]], 16), steel, Vector3(-0.02, y, sd * 0.004))
		Props._mesh(rb, Props._rounded(Vector3(0.02, 0.09, 0.14), 0.006), steel, Vector3(-0.02, y + 0.055, -sd * 0.07))
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.09, lh, lw - 0.02)
	cs.shape = bs
	cs.position = mid + Vector3(-0.01, 0, 0)
	rb.add_child(cs)
	rb.set_meta("leaf", lf)
	Meld.body(rb)
	add_child(rb)
	Floods.follow(rb, 2.2, 0.0, true)
	rb.global_position = lf.pivot
	rb.freeze = true
	rb.reset_physics_interpolation()
	lf.rb = rb
	# hung on the box: the hinge's axis (the joint's z) straight up
	var j := HingeJoint3D.new()
	add_child(j)
	j.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2), lf.pivot)
	j.node_a = j.get_path_to(rb)
	j.set_flag(HingeJoint3D.FLAG_USE_LIMIT, false)
	return lf

func _angle(lf: Leaf) -> float: # 0 shut .. OPEN
	var z := lf.rb.global_transform.basis.z
	return atan2(z.x, z.z) * lf.sd

func nearest(p: Vector3, within := 2.4, _look := Vector3.ZERO) -> Box:
	var best: Box = null
	var bd := within
	for b in boxes:
		var d := Vector2(p.x - b.at.x, p.z - b.at.z).length()
		if d < bd:
			bd = d
			best = b
	if best == null:
		for b in boxes:
			var l := p - b.c
			if l.x < -L / 2 + 2.4 and l.x > -L / 2 and absf(l.z) < W / 2:
				best = b
	return best

func inside(p: Vector3) -> Box:
	for b in boxes:
		var l := p - b.c
		if absf(l.x) < L / 2 and absf(l.z) < W / 2 and p.y < H:
			return b
	return null

## How open to the storm the air is at p: 1 outside, 0 behind shut doors.
func openness(p: Vector3) -> float:
	var b := inside(p)
	if b == null:
		return 1.0
	var k := maxf(_angle(b.leaves[0]), _angle(b.leaves[1])) / OPEN
	return 0.12 + 0.55 * clampf(k, 0.0, 1.0)

func is_open(b: Box) -> bool:
	return b.want > 0.5

func toggle(b: Box) -> void:
	set_open(b, b.want < 0.5)

func set_open(b: Box, on: bool) -> void:
	if (b.want > 0.5) == on:
		return
	b.want = 1.0 if on else 0.0
	b.last = _t
	Sfx.at("door_open" if on else "door_close", b.at + Vector3(0.6, 1.2, 0), 3.0, randf_range(0.95, 1.05), 5.0)
	for lf in b.leaves:
		lf.latched = false
		lf.rb.freeze = false
		lf.rb.sleeping = false

## A soldier who walks into a shut door opens it.
func bump(p: Vector3) -> void:
	for b in boxes:
		if b.want < 0.5 and _t - b.last > 4.0 and Vector2(p.x - b.at.x, p.z - b.at.z).length() < 1.4:
			set_open(b, true)

func blast(p: Vector3) -> void:
	for b in boxes:
		var d := b.at.distance_to(p)
		if d < 5.5:
			b.want = 1.0
			b.last = _t
			for lf in b.leaves:
				lf.latched = false
				lf.rb.freeze = false
				var c := lf.rb.global_transform * Vector3(0, 1.3, -lf.sd * 0.6)
				lf.rb.apply_impulse((c - p).normalized() * 420.0 * (1.0 - d / 5.5), c - lf.rb.global_position)

func _physics_process(dt: float) -> void:
	_t += dt
	for b in boxes:
		for lf in b.leaves:
			if lf.latched:
				continue
			var a := _angle(lf)
			var w := lf.rb.angular_velocity.y * lf.sd
			var to := b.want * OPEN
			# the hand on it (or the hydraulic of habit): a soft push toward where it is wanted
			var tq := clampf((to - a) * 95.0, -75.0, 75.0) - w * 26.0
			if a > OPEN: # the next stack stops it
				tq -= (a - OPEN) * 900.0 + w * 30.0
			if a < 0.0:
				tq += -a * 900.0 - w * 30.0
			lf.rb.apply_torque(Vector3(0, tq * lf.sd, 0))
			if b.want < 0.5 and a < 0.03 and absf(w) < 0.3:
				lf.latched = true
				lf.rb.freeze = true
				lf.rb.global_transform = Transform3D(Basis.IDENTITY, lf.pivot)

func _process(_dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or work == null:
		return
	var best: Box = null
	var bd := 32.0
	for b in boxes:
		var d := cam.global_position.distance_to(b.at)
		if d < bd:
			bd = d
			best = b
	work.visible = best != null
	# (under the sun its shadows are lost in the light but for who stands at it: six sides of them drawn anew for every
	# picture in which somebody moved within its reach)
	work.shadow_enabled = bd < 9.0 or not (get_parent().get("weather") and get_parent().weather.day)
	if best:
		work.light_energy = 1.6 * minf(1.0, (32.0 - bd) / 8.0)
		work.position = best.c + Vector3(-L / 2 - 0.45, H - 0.35, 0)
		work.set_meta("cut", Vector4(1, 0, 0, best.c.x - L / 2)) # (the box stands behind it)

func reset() -> void:
	for b in boxes:
		b.want = 0.0
		for lf in b.leaves:
			lf.latched = true
			lf.rb.freeze = true
			lf.rb.global_transform = Transform3D(Basis.IDENTITY, lf.pivot)
			lf.rb.reset_physics_interpolation()
