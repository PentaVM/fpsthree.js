class_name Debris
extends Node3D
## What falls off a fight, each a body of its own: spent brass that rings and rolls, empty
## magazines, dropped rifles, helmets.

static var I: Debris

const CASES := 90
# (a case is a few millimetres thick and a flood's map has a dot every few centimetres: thrown into
# all ten it was never seen there, and had them drawn anew every frame. The sun's finds it.)
const SMALL := 1 << 2 | Floods.MIRRORED
const MAGS := 14

var _cases: Array[RigidBody3D] = []
var _ci := 0
var _mags: Array[RigidBody3D] = []
static var _case_mesh := {}

func _ready() -> void:
	I = self

static func _case_of(cal: String) -> Array: # [mesh, radius, length]
	if _case_mesh.has(cal):
		return _case_mesh[cal]
	# (metres) rim, body, shoulder, neck: real cases by calibre
	var P := {
		"5.56": [0.0048, 0.0048, 0.0045, 0.0032, 0.0447, 0.0365, 0.0395],
		"5.45": [0.0050, 0.0050, 0.0046, 0.0030, 0.0395, 0.0305, 0.0345],
		"7.62": [0.0060, 0.0060, 0.0056, 0.0043, 0.0512, 0.0395, 0.0437],
		"9": [0.0050, 0.0050, 0.0048, 0.0048, 0.0191, 0.017, 0.018],
		".45": [0.0061, 0.0061, 0.0060, 0.0060, 0.0228, 0.02, 0.021],
		"50": [0.0065, 0.0069, 0.0068, 0.0068, 0.0326, 0.029, 0.03],
		".50": [0.0102, 0.0102, 0.0093, 0.0071, 0.0993, 0.0765, 0.0835],
	}
	var out: Array
	if cal == "12":
		var g := Node3D.new()
		var brass := _brass()
		var hull := Props.paint(Color(0.62, 0.05, 0.04), 0.35, 0.0, 0.0, 0.3)
		var L := 0.070
		Props._mesh(g, Props.lathe([[0.0, 0.0], [0.0112, 0.0], [0.0112, 0.0016], [0.0103, 0.0022], [0.0103, 0.016], [0.0101, 0.016]], 32), brass, Vector3(0, -L / 2, 0))
		Props._mesh(g, Props.lathe([[0.0101, 0.0155], [0.0101, L], [0.0094, L], [0.0094, 0.018], [0.0, 0.018]], 32), hull, Vector3(0, -L / 2, 0))
		out = [g, 0.0105, L]
	else:
		var p: Array = P.get(cal, P["5.56"])
		var L: float = p[4]
		var g := Node3D.new()
		Props._mesh(g, Props.lathe([[0.0, 0.0004], [0.0022, 0.0004], [0.0023, 0.0], [p[0], 0.0], [p[0], 0.0012], [p[0] * 0.87, 0.0016], [p[0] * 0.87, 0.0028], [p[1], 0.0036], [p[2], p[5]], [p[3], p[6]], [p[3], L], [p[3] * 0.93, L], [p[3] * 0.92, L * 0.4], [0.0, L * 0.35]], 32), _brass(), Vector3(0, -L / 2, 0))
		out = [g, p[1], L]
	_case_mesh[cal] = out
	return out

static var _brass_m: StandardMaterial3D
static func _brass() -> StandardMaterial3D:
	if _brass_m == null:
		_brass_m = StandardMaterial3D.new()
		_brass_m.albedo_color = Color(0.86, 0.62, 0.28)
		_brass_m.metallic = 1.0
		_brass_m.roughness = 0.28
		_brass_m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _brass_m

static func case_visual(cal: String) -> Node3D:
	return (_case_of(cal)[0] as Node3D).duplicate()

## A spent case out of a port: xf the port's frame (x out to the right, -z the muzzle), vel of the shooter.
func casing(xf: Transform3D, cal: String, vel := Vector3.ZERO, slow := 1.0) -> void:
	var q := xf.basis.orthonormalized()
	var rb: RigidBody3D
	var c := _case_of(cal)
	if _cases.size() < CASES:
		rb = RigidBody3D.new()
		rb.collision_layer = Phys.CASE
		rb.collision_mask = Phys.SOLID | Phys.PROP | Phys.BODY
		rb.continuous_cd = true
		rb.contact_monitor = true
		rb.max_contacts_reported = 1
		rb.angular_damp = 0.6
		rb.linear_damp = 0.05
		rb.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
		var pm := PhysicsMaterial.new()
		pm.bounce = 0.42
		pm.friction = 0.45
		rb.physics_material_override = pm
		var cs := CollisionShape3D.new()
		cs.name = "S"
		rb.add_child(cs)
		add_child(rb)
		_cases.append(rb)
		rb.body_entered.connect(_tink.bind(rb))
	else:
		rb = _cases[_ci % CASES]
		_ci += 1
	if rb.get_meta("cal", "") != cal:
		rb.set_meta("cal", cal)
		var old := rb.get_node_or_null("V")
		if old:
			old.free()
		var v := case_visual(cal)
		v.name = "V"
		for mi: MeshInstance3D in v.find_children("*", "MeshInstance3D", true, false):
			mi.layers = SMALL
			if OwnLight.on:
				mi.layers = 1
				mi.material_override = Looks._gear(_brass(), false, false, false)
				OwnLight.mine(mi)
		OwnLight.casts(v)
		rb.add_child(v)
		var sh := CylinderShape3D.new()
		sh.radius = maxf(c[1], 0.005)
		sh.height = c[2]
		sh.margin = 0.001
		(rb.get_node("S") as CollisionShape3D).shape = sh
		rb.mass = 0.02
		rb.inertia = Vector3(4e-5, 1.4e-5, 4e-5)
	rb.freeze = false
	rb.set_meta("n", 0)
	rb.global_transform = Transform3D(q * Basis(Vector3.RIGHT, -PI / 2), xf.origin)
	rb.linear_velocity = vel + q * Vector3(randf_range(2.2, 3.2), randf_range(1.0, 1.8), randf_range(0.2, 0.8)) * slow
	rb.angular_velocity = q * Vector3(randf_range(-8, 8), randf_range(-30, -18), randf_range(-6, 6))
	rb.sleeping = false
	rb.reset_physics_interpolation()

func _tink(_b: Node, rb: RigidBody3D) -> void:
	var n: int = rb.get_meta("n", 0)
	if n >= 4:
		return
	rb.set_meta("n", n + 1)
	var v := rb.linear_velocity.length()
	if v > 0.4:
		Sfx.at("tink", rb.global_position, linear_to_db(clampf(v / 3.0, 0.12, 1.0)) - 4.0, randf_range(0.85, 1.2) * (0.7 if rb.get_meta("cal") == "12" else 1.0), 1.5, 25.0)

static func _bounds(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if not m.visible:
			continue
		var t := Transform3D.IDENTITY
		var k: Node = m
		while k != n:
			t = (k as Node3D).transform * t
			k = k.get_parent()
		var b := t * m.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out

static func _loose(mass: float, bounce := 0.2, friction := 0.6) -> RigidBody3D:
	var rb := RigidBody3D.new()
	rb.mass = mass
	rb.collision_layer = Phys.GUN
	rb.collision_mask = Phys.SOLID | Phys.PROP | Phys.BODY | Phys.PLAYER | Phys.NADE
	rb.continuous_cd = true
	rb.linear_damp = 0.1
	rb.angular_damp = 0.8
	rb.contact_monitor = true
	rb.max_contacts_reported = 1
	rb.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	var pm := PhysicsMaterial.new()
	pm.bounce = bounce
	pm.friction = friction
	rb.physics_material_override = pm
	rb.set_meta("hit", "metal")
	return rb

static func _clatter(rb: RigidBody3D, sound: String, ref := 3.0) -> void:
	rb.body_entered.connect(func(_b: Node) -> void:
		var n: int = rb.get_meta("n", 0)
		var v := rb.linear_velocity.length()
		if n < 5 and v > 0.7:
			rb.set_meta("n", n + 1)
			Sfx.at(sound, rb.global_position, linear_to_db(clampf(v / 4.0, 0.15, 1.0)), randf_range(0.9, 1.12), ref))

## The magazine let go in a reload.
func magazine(src: Node3D, xf: Transform3D, vel: Vector3) -> void:
	var rb := _loose(0.35, 0.2, 0.55)
	var v := src.duplicate() as Node3D
	v.transform = Transform3D.IDENTITY
	v.visible = true
	var all := v.find_children("*", "MeshInstance3D", true, false)
	var plain := all.any(func(n: Node) -> bool: return n.has_meta("shade"))
	for mi: MeshInstance3D in all:
		mi.layers = 1
		OwnLight.mine(mi)
		if not plain: # (else one is there for its shadow: meld.gd)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	OwnLight.casts(v)
	rb.add_child(v)
	var bb := _bounds(rb)
	v.position -= bb.get_center()
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = bb.size.max(Vector3.ONE * 0.012)
	cs.shape = b
	rb.add_child(cs)
	add_child(rb)
	rb.global_transform = Transform3D(xf.basis.orthonormalized(), xf * bb.get_center())
	rb.linear_velocity = vel
	rb.angular_velocity = Fx.rv(-3, 3)
	rb.reset_physics_interpolation()
	_clatter(rb, "mag_drop")
	Floods.follow(rb, 0.2, 0.0, true)
	_mags.append(rb)
	if _mags.size() > MAGS:
		_mags.pop_front().queue_free()

## The weapon out of the hands: its visual moves into a body of its own.
static func drop_gun(holder: Node3D, vel: Vector3, host: Node, _owner: Node3D, spin := Vector3.INF) -> RigidBody3D:
	var xf := holder.global_transform
	var sc := xf.basis.get_scale()
	var bb := _bounds(holder)
	var rb := _loose(3.4)
	# a long thin box along the barrel and a deeper one round the receiver
	for e in [[Vector3(0, 0.12, 0), Vector3(1.0, 0.36, 1.0)], [Vector3(0, -0.14, 0.12), Vector3(0.8, 0.7, 0.42)]]:
		var cs := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = (bb.size * sc * e[1]).max(Vector3.ONE * 0.02)
		cs.shape = b
		cs.position = (bb.get_center() + bb.size * e[0]) * sc
		rb.add_child(cs)
	host.add_child(rb)
	rb.global_transform = Transform3D(xf.basis.orthonormalized(), xf.origin)
	holder.set_meta("home", holder.get_parent())
	holder.set_meta("home_layers", 1)
	holder.reparent(rb, true)
	rb.linear_velocity = vel + Vector3(randf_range(-0.6, 0.6), randf_range(0.2, 0.9), randf_range(-0.6, 0.6))
	rb.angular_velocity = spin if spin != Vector3.INF else Fx.rv(-3, 3)
	rb.reset_physics_interpolation()
	_clatter(rb, "gun_drop", 5.0)
	Floods.follow(rb, 0.7, 0.0, true)
	return rb

static func pick_up(holder: Node3D, _owner: Node3D) -> void:
	if not holder.has_meta("home"):
		return
	var rb := holder.get_parent()
	var home: Node = holder.get_meta("home")
	holder.remove_meta("home")
	if is_instance_valid(home):
		holder.reparent(home, false)
	if rb is RigidBody3D:
		rb.queue_free()

## A helmet knocked off: xf the head's frame, mesh parts already in the head's frame.
func helmet(meshes: Array, xf: Transform3D, vel: Vector3) -> RigidBody3D:
	var rb := _loose(1.4, 0.35, 0.6)
	rb.angular_damp = 0.5
	var g := Node3D.new()
	var sc := xf.basis.get_scale().x
	rb.add_child(g)
	for m in meshes:
		var mi := MeshInstance3D.new()
		mi.mesh = m
		g.add_child(mi)
		OwnLight.mine(mi)
		OwnLight.casts(mi)
	g.scale = Vector3.ONE * sc
	var bb := _bounds(rb)
	var s := SphereShape3D.new()
	s.radius = maxf(0.1, bb.size.length() * 0.29)
	var cs := CollisionShape3D.new()
	cs.shape = s
	cs.position = bb.get_center()
	rb.add_child(cs)
	add_child(rb)
	rb.global_transform = Transform3D(xf.basis.orthonormalized(), xf.origin)
	rb.linear_velocity = vel
	rb.angular_velocity = Fx.rv(-7, 7)
	rb.reset_physics_interpolation()
	_clatter(rb, "clunk", 5.0)
	Floods.follow(rb, 0.3, 0.0, true)
	return rb

func clear() -> void:
	for c in _cases:
		c.queue_free()
	_cases.clear()
	_ci = 0
	for m in _mags:
		m.queue_free()
	_mags.clear()
