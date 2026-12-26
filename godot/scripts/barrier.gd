class_name Barrier
extends Node3D
## What stands between the player and the dead (outbreak.gd): windows and doorways boarded up, that they tear at and
## he mends; barred gates that open for money; wire between them; and the guns that hang on a wall for sale.
## Its own -z looks away from the player's side.

const PLANKS := 6
static var _made := {}

static func wood() -> ShaderMaterial:
	if not _made.has("wood"):
		_made["wood"] = Props.paint(Color(0.36, 0.27, 0.18), 0.86, 0.0, 0.6, 0.8, 1.0)
	return _made["wood"]

static func iron() -> ShaderMaterial:
	if not _made.has("iron"):
		_made["iron"] = Props.paint(Color(0.17, 0.18, 0.18), 0.55, 0.7, 0.9, 0.8)
	return _made["iron"]

static func zinc() -> ShaderMaterial:
	if not _made.has("zinc"):
		_made["zinc"] = Props.paint(Color(0.42, 0.44, 0.45), 0.48, 0.85, 0.35, 0.7)
	return _made["zinc"]

static func stone() -> ShaderMaterial:
	if not _made.has("stone"):
		_made["stone"] = Props.paint(Color(0.40, 0.39, 0.37), 0.92, 0.0, 0.3, 0.9)
	return _made["stone"]

static func wire() -> ShaderMaterial:
	if not _made.has("wire"):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/wire.gdshader")
		_made["wire"] = m
	return _made["wire"]

static func box(to: Node3D, s: Vector3, at: Vector3, m: Material, turn := Basis.IDENTITY) -> MeshInstance3D:
	return Props._mesh(to, Props._rounded(s, minf(minf(s.x, s.y), s.z) * 0.12), m, at, turn)

static func rod(to: Node3D, a: Vector3, b: Vector3, r: float, m: Material) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = a.distance_to(b)
	c.radial_segments = 10
	c.rings = 1
	return Props._mesh(to, c, m, (a + b) * 0.5, Basis(Rig.arc(Vector3.UP, (b - a).normalized())))

## A caged work lamp on a bent arm over what is for sale: found from afar in the dark. Lit only while the player is about.
static func lamp_over(to: Node3D, y: float, wide: float) -> SpotLight3D:
	rod(to, Vector3(0, y - 0.1, 0.01), Vector3(0, y + 0.02, 0.01), 0.008, iron())
	rod(to, Vector3(0, y + 0.02, 0.01), Vector3(0, y + 0.05, 0.3), 0.008, iron())
	var shade := CylinderMesh.new()
	shade.top_radius = 0.022
	shade.bottom_radius = 0.075
	shade.height = 0.07
	shade.cap_bottom = false
	shade.radial_segments = 20
	Props._mesh(to, shade, iron(), Vector3(0, y + 0.02, 0.32), Basis.IDENTITY)
	var ball := SphereMesh.new()
	ball.radius = 0.026
	ball.height = 0.052
	ball.radial_segments = 14
	ball.rings = 8
	var inside: Dictionary = Site.KINDS.get(Settings.place(), {})
	var e := 0.32 if inside.is_empty() else 0.8 / pow(2.0, float(inside["ev"][0]))
	var hot := ShaderMaterial.new()
	hot.shader = load("res://shaders/ember.gdshader")
	hot.set_shader_parameter("light", Vector3(1.0, 0.72, 0.42) * e * 14.0)
	var b := Props._mesh(to, ball, hot, Vector3(0, y - 0.005, 0.32), Basis.IDENTITY)
	b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var l := SpotLight3D.new()
	l.light_color = Color(1.0, 0.86, 0.68)
	l.light_energy = e
	l.spot_angle = 62.0
	l.spot_angle_attenuation = 0.7
	l.spot_range = 3.2 + wide
	l.spot_attenuation = 1.5
	l.light_specular = 0.6
	l.shadow_enabled = false
	l.visible = false
	to.add_child(l)
	l.position = Vector3(0, y - 0.01, 0.34)
	l.rotation = Vector3(-PI * 0.5 + 0.22, 0, 0)
	Weigh.add(l, 3.0)
	OwnLight.bulbs.append(l)
	return l

static func solid(to: Node3D, s: Vector3, at: Vector3, layer: int) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = layer
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	cs.shape.size = s
	cs.position = at
	b.add_child(cs)
	to.add_child(b)
	return b

static func sign_of(to: Node3D, words: String, at: Vector3, size := 0.0022, turn := 0.0) -> Label3D:
	var l := Label3D.new()
	l.text = words
	l.font = Hud.FT
	l.font_size = 72
	l.pixel_size = size
	l.modulate = Color(0.86, 0.82, 0.70)
	l.outline_size = 0
	l.shaded = true
	l.double_sided = false
	l.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	l.position = at
	l.rotation.y = turn
	to.add_child(l)
	return l

# ===================================================================== boards
class Boards extends Barrier:
	var away := 0.0 # (how far from the player, on foot)
	var mode: Node
	var at := Vector3.ZERO # the middle of its foot
	var out := Vector3.ZERO # away from the player's side
	var side := Vector3.ZERO
	var wide := 1.2
	var high := 2.1
	var sill := 0.0
	var inner := 0 # the zone it lets into
	var outer := -1 # the zone behind it, if the player can ever be there
	var planks: Array = [] # [node, its place, 0..1 how much on it is]
	var mending := false
	var _t := 0.0

	func make(m: Node, p: Vector3, yaw: float, w: float, h: float, s: float, posts: bool) -> void:
		mode = m
		at = p
		wide = w
		high = h
		sill = s
		position = p
		rotation.y = yaw
		out = Basis(Vector3.UP, yaw) * Vector3.FORWARD
		side = Basis(Vector3.UP, yaw) * Vector3.RIGHT
		if posts:
			for x: float in [-w * 0.5 - 0.07, w * 0.5 + 0.07]:
				Barrier.box(self, Vector3(0.14, h + 0.25, 0.14), Vector3(x, (h + 0.25) * 0.5, 0), Barrier.wood())
			Barrier.box(self, Vector3(w + 0.42, 0.15, 0.13), Vector3(0, h + 0.18, 0), Barrier.wood())
			Barrier.solid(self, Vector3(0.14, h, 0.14), Vector3(-w * 0.5 - 0.07, h * 0.5, 0), Phys.WORLD)
			Barrier.solid(self, Vector3(0.14, h, 0.14), Vector3(w * 0.5 + 0.07, h * 0.5, 0), Phys.WORLD)
		Barrier.solid(self, Vector3(w, 3.0, 0.3), Vector3(0, 1.5, 0), Phys.LIMIT)
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(p)
		for i in PLANKS:
			var y := sill + (high - sill) * (i + 0.5) / PLANKS
			var b := Basis(Vector3.BACK, rng.randf_range(-0.13, 0.13)) * Basis(Vector3.RIGHT, rng.randf_range(-0.04, 0.04))
			var n := Barrier.box(self, Vector3(w + rng.randf_range(0.22, 0.38), rng.randf_range(0.13, 0.18), 0.028), Vector3.ZERO, Barrier.wood())
			var t := Transform3D(b, Vector3(rng.randf_range(-0.04, 0.04), y + rng.randf_range(-0.02, 0.02), 0.085 + 0.03 * (i % 2)))
			n.transform = t
			for x: float in [-1.0, 1.0]: # (two nails an end)
				for q: float in [-0.03, 0.03]:
					Barrier.rod(n, Vector3(x * (w * 0.5 + 0.05), q, 0.012), Vector3(x * (w * 0.5 + 0.05), q, 0.018), 0.006, Barrier.iron())
			planks.append([n, t, 1.0])
		Floods.follow(self, 1.6, 1.0, true)

	func left() -> int:
		var n := 0
		for p: Array in planks:
			n += int(p[2] > 0.0)
		return n

	func up() -> bool:
		return left() > 0

	## Is p in front of it, going along d through it?
	func meets(p: Vector3, d: Vector3) -> bool:
		if absf(p.y - at.y) > 1.3:
			return false
		var r := p - at
		var s := r.dot(out)
		return s > -0.15 and s < 1.15 and absf(r.dot(side)) < wide * 0.5 + 0.5 and d.dot(out) < -0.25

	func through(p: Vector3) -> Vector3:
		var x := clampf((p - at).dot(side), -maxf(0.0, wide * 0.5 - 0.42), maxf(0.0, wide * 0.5 - 0.42))
		return at + side * x - out * (1.0 if sill < 0.2 else 1.15)

	func tear(z: Zombie) -> void:
		var on := planks.filter(func(q: Array) -> bool: return q[2] > 0.0)
		if on.is_empty():
			return
		var p: Array = on[randi() % on.size()]
		p[2] = 0.0
		mending = false
		var n: MeshInstance3D = p[0]
		var rb := RigidBody3D.new()
		rb.mass = 2.4
		rb.collision_layer = Phys.PROP
		rb.collision_mask = Phys.SOLID | Phys.PROP
		rb.set_meta("prop", true)
		rb.set_meta("hit", "wood")
		var cs := CollisionShape3D.new()
		cs.shape = BoxShape3D.new()
		cs.shape.size = n.mesh.get_aabb().size
		rb.add_child(cs)
		var c := n.duplicate() as MeshInstance3D
		c.transform = Transform3D.IDENTITY
		rb.add_child(c)
		mode.add_child(rb)
		rb.global_transform = n.global_transform
		rb.linear_velocity = (-out * randf_range(0.6, 2.0) if randf() < 0.6 else out) + Vector3(0, randf_range(0.5, 1.6), 0)
		rb.angular_velocity = Vector3(randf_range(-4, 4), randf_range(-3, 3), randf_range(-4, 4))
		n.visible = false
		mode.rubbish(rb)
		Sfx.at("plank_break", n.global_position, 0.0, randf_range(0.9, 1.1), 4.0, 70.0)
		if randf() < 0.3:
			mode.voice(z, "strike")

	func whole() -> void:
		mending = false
		for p: Array in planks:
			p[2] = 1.0
			p[0].visible = true
			p[0].transform = p[1]

	## The player puts one back, and another, while he stays by it.
	func _process(dt: float) -> void:
		if not mending:
			return
		var pp: Vector3 = mode.player.global_position
		if left() == PLANKS and planks.all(func(q: Array) -> bool: return q[2] >= 1.0):
			mending = false
			return
		if mode.game.dead or pp.distance_to(at) > 2.3 or mode.hud.firing:
			mending = false
		for p: Array in planks:
			if p[2] > 0.0 and p[2] < 1.0:
				p[2] = minf(1.0, p[2] + dt / 0.42)
				var u := smoothstep(0.0, 1.0, p[2])
				var t: Transform3D = p[1]
				var a := Transform3D(Basis(Vector3.BACK, 0.9), Vector3(0.25, 0.75, 0.8))
				p[0].transform = a.interpolate_with(t, u)
				if p[2] >= 1.0:
					Sfx.at("hammer", p[0].global_position, 0.0, randf_range(0.93, 1.08), 5.0, 60.0)
					mode.mended(self)
				return
		if not mending:
			return
		_t += dt
		if _t > 0.35:
			_t = 0.0
			for p: Array in planks:
				if p[2] <= 0.0:
					p[2] = 0.001
					p[0].visible = true
					return

# ===================================================================== a gate that is bought
class Gate extends Barrier:
	var mode: Node
	var at := Vector3.ZERO
	var cost := 750
	var zones := []
	var name_of := ""
	var open := false
	var wide := 1.2
	var _leaf: Array[Node3D] = []
	var _bodies: Array[StaticBody3D] = []
	var _t := 0.0

	func make(m: Node, p: Vector3, yaw: float, w: float, h: float, c: int, z: Array, what: String, posts: bool) -> void:
		mode = m
		at = p
		cost = c
		zones = z
		name_of = what
		wide = w
		position = p
		rotation.y = yaw
		if posts:
			for x: float in [-w * 0.5 - 0.06, w * 0.5 + 0.06]:
				Barrier.box(self, Vector3(0.12, h + 0.12, 0.12), Vector3(x, (h + 0.12) * 0.5, 0), Barrier.zinc())
			Barrier.box(self, Vector3(w + 0.24, 0.1, 0.1), Vector3(0, h + 0.1, 0), Barrier.zinc())
		var n := 2 if w > 1.9 else 1
		var lw := w / n - 0.02
		for i in n:
			var leaf := Node3D.new()
			var sd := 1.0 if i == 0 else -1.0
			leaf.position = Vector3(-sd * w * 0.5, 0, 0)
			add_child(leaf)
			_leaf.append(leaf)
			for y: float in [0.06, h * 0.5, h - 0.05]:
				Barrier.box(leaf, Vector3(lw, 0.05, 0.035), Vector3(sd * lw * 0.5, y, 0), Barrier.iron())
			for x: float in [0.025, lw - 0.025]:
				Barrier.box(leaf, Vector3(0.05, h - 0.02, 0.04), Vector3(sd * x, h * 0.5, 0), Barrier.iron())
			var bars := int(lw / 0.115)
			for k in range(1, bars):
				Barrier.rod(leaf, Vector3(sd * lw * k / bars, 0.06, 0), Vector3(sd * lw * k / bars, h - 0.06, 0), 0.010, Barrier.iron())
			if i == n - 1: # the lock, and what it costs
				Barrier.box(leaf, Vector3(0.12, 0.2, 0.07), Vector3(sd * (lw - 0.07), 1.02, 0), Barrier.iron())
			if i == 0:
				var plate := Barrier.box(leaf, Vector3(0.52, 0.26, 0.006), Vector3(sd * lw * 0.5, 1.45, 0.024), Barrier.stone())
				Barrier.sign_of(plate, "%d" % c, Vector3(0, 0, 0.005), 0.0021)
				var p2 := Barrier.box(leaf, Vector3(0.52, 0.26, 0.006), Vector3(sd * lw * 0.5, 1.45, -0.024), Barrier.stone())
				Barrier.sign_of(p2, "%d" % c, Vector3(0, 0, -0.005), 0.0021, PI)
		_bodies.append(Barrier.solid(self, Vector3(w, 3.0, 0.24), Vector3(0, 1.5, 0), Phys.LIMIT | Phys.FENCE))
		Floods.follow(self, w * 0.6 + 0.6, 1.0, true)
		set_process(false)

	func unlock(on: bool, quick := false) -> void:
		open = on
		_t = 1.0 if quick else 0.0
		for b in _bodies:
			b.collision_layer = 0 if on else Phys.LIMIT | Phys.FENCE
		if not quick:
			Sfx.at("door_open", at + Vector3(0, 1, 0), 2.0, 1.15, 5.0)
			Sfx.at("chain", at + Vector3(0, 1, 0), 0.0, 1.0, 5.0)
		set_process(true)

	func _process(dt: float) -> void:
		_t = minf(1.0, _t + dt / 1.1)
		var u := smoothstep(0.0, 1.0, _t) if open else 0.0
		for i in _leaf.size():
			_leaf[i].rotation.y = (1.0 if i == 0 else -1.0) * u * 1.62
		if _t >= 1.0:
			set_process(false)

# ===================================================================== a gun on the wall
class Rack extends Barrier:
	var id := ""
	var cost := 1000
	var at := Vector3.ZERO
	var lamp: SpotLight3D

	func make(p: Vector3, n: Vector3, gun: String, c: int, legs := false) -> void:
		id = gun
		cost = c
		at = p
		position = p
		basis = Basis.looking_at(-n, Vector3.UP) # (its +z off the wall)
		var d: Dictionary = Weapons.def(gun)
		var g: Dictionary = Weapons.make(gun)
		var root: Node3D = g["root"]
		var box3 := AABB()
		var first := true
		var inv := Transform3D.IDENTITY
		add_child(root)
		root.rotation.y = PI * 0.5
		inv = global_transform.affine_inverse() if is_inside_tree() else Transform3D.IDENTITY
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			if not mi.mesh or mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
				continue
			var a := (inv * mi.global_transform) * mi.get_aabb()
			box3 = a if first else box3.merge(a)
			first = false
		root.position -= box3.get_center()
		root.position.z += 0.05 + box3.size.z * 0.5
		var w := maxf(box3.size.x + 0.22, 0.5)
		var h := maxf(box3.size.y + 0.2, 0.34)
		Barrier.box(self, Vector3(w, h, 0.03), Vector3(0, 0, 0.016), Barrier.wood())
		for x: float in [-0.3, 0.3]: # the hooks it lies on
			Barrier.rod(self, Vector3(x * box3.size.x, -0.02, 0.03), Vector3(x * box3.size.x, -0.02, 0.06 + box3.size.z), 0.006, Barrier.iron())
		Barrier.sign_of(self, "%s   %d" % [String(d["name"]).to_upper(), c], Vector3(0, h * 0.5 + 0.07, 0.03), 0.0011)
		lamp = Barrier.lamp_over(self, h * 0.5 + 0.24, w)
		if legs:
			for x: float in [-1.0, 1.0]:
				Barrier.box(self, Vector3(0.05, h + 1.06, 0.045), Vector3(x * (w * 0.5 - 0.09), h * 0.5 - (h + 1.06) * 0.5 + 0.02 - 0.16 * 0.0, -0.022), Barrier.wood())
				Barrier.box(self, Vector3(0.05, 0.045, 0.5), Vector3(x * (w * 0.5 - 0.09), -1.27, 0.0), Barrier.wood())
			Barrier.box(self, Vector3(w - 0.1, 0.06, 0.03), Vector3(0, -0.95, -0.02), Barrier.wood())
		Floods.follow(self, 0.8, 0.0, true)

# ===================================================================== the ammunition chest
class Vests extends Barrier:
	const COST := 600
	var at := Vector3.ZERO
	var cost := COST

	func make(p: Vector3, yaw: float) -> void:
		at = p
		position = p
		rotation.y = yaw
		var grey := Props.paint(Color(0.10, 0.11, 0.12), 0.7, 0.2, 0.7, 0.8)
		# an open case: its floor, its sides, the lid thrown back, and the plates stood in it
		Barrier.box(self, Vector3(0.62, 0.05, 0.4), Vector3(0, 0.03, 0), grey)
		for z: float in [-0.19, 0.19]:
			Barrier.box(self, Vector3(0.62, 0.3, 0.025), Vector3(0, 0.17, z), grey)
		for x: float in [-0.3, 0.3]:
			Barrier.box(self, Vector3(0.025, 0.3, 0.38), Vector3(x, 0.17, 0), grey)
		Barrier.box(self, Vector3(0.62, 0.36, 0.03), Vector3(0, 0.49, -0.24), grey, Basis(Vector3.RIGHT, -0.25))
		for i in 5:
			var q := Plate.model()
			add_child(q)
			q.transform = Transform3D(Basis(Vector3.UP, PI / 2) * Basis(Vector3.RIGHT, -0.12), Vector3(-0.2 + i * 0.1, 0.22, 0.0))
		Barrier.sign_of(self, "PLACA  %d" % cost, Vector3(0, 0.17, 0.206), 0.0011)
		Barrier.solid(self, Vector3(0.62, 0.36, 0.4), Vector3(0, 0.18, 0), Phys.WORLD | Phys.HULL)
		Floods.follow(self, 0.8, 0.3, true)

class Chest extends Barrier:
	var cost := 750
	var at := Vector3.ZERO
	var lamp: SpotLight3D

	func make(p: Vector3, yaw: float) -> void:
		at = p
		position = p
		rotation.y = yaw
		var green := Props.paint(Color(0.13, 0.16, 0.09), 0.7, 0.2, 0.7, 0.8)
		Barrier.box(self, Vector3(0.95, 0.42, 0.46), Vector3(0, 0.23, 0), green)
		Barrier.box(self, Vector3(0.99, 0.07, 0.5), Vector3(0, 0.47, 0), green)
		for x: float in [-0.3, 0.3]:
			Barrier.box(self, Vector3(0.05, 0.5, 0.02), Vector3(x, 0.25, 0.245), Barrier.iron())
			Barrier.box(self, Vector3(0.09, 0.09, 0.03), Vector3(x, 0.4, 0.255), Barrier.iron())
		Barrier.sign_of(self, "MUNICIÓN  %d" % cost, Vector3(0, 0.24, 0.236), 0.0012)
		Barrier.solid(self, Vector3(0.95, 0.5, 0.46), Vector3(0, 0.25, 0), Phys.WORLD | Phys.HULL)
		lamp = Barrier.lamp_over(self, 1.1, 0.9)
		Floods.follow(self, 0.9, 0.3, true)
