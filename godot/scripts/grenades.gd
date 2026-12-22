class_name Grenades
extends Node3D
## Frags and smoke (the web game's grenades.js on Jolt): real bodies that bounce off the
## stacks and roll; the frag's blast throws everything loose; the smoke blocks sight and,
## where the renderer can, fills the air itself.

static var I: Grenades
signal blast(p: Vector3)

const G := {
	"frag": {"height": 0.1, "fuse": 2.9, "r": 0.035, "mass": 0.4},
	"smoke": {"height": 0.145, "fuse": 1.4, "r": 0.03, "mass": 0.5, "burn": 9.0, "linger": 14.0, "radius": 4.6},
}

class Live:
	var kind: String
	var rb: RigidBody3D
	var t := 0.0
	var burn := -1.0
	var emit := 0.0
	var v := Vector3.ZERO
	var quiet := 0.0

class Cloud:
	var p: Vector3
	var r := 0.0
	var age := 0.0
	var life := 23.0
	var src: Live
	var fogv: FogVolume

var live: Array[Live] = []
var clouds: Array[Cloud] = []
static var _proto := {}

func _ready() -> void:
	I = self

## A grenade's model, as tall as it is, about its middle.
static func model(kind: String) -> Node3D:
	if not _proto.has(kind):
		var inner: Node3D = load("res://assets/%s.glb" % kind).instantiate()
		var g := Node3D.new()
		var h := Node3D.new()
		g.add_child(h)
		h.add_child(inner)
		var bb := Debris._bounds(h)
		var s: float = G[kind]["height"] / maxf(bb.size.y, 1e-6)
		inner.position -= bb.get_center()
		h.scale = Vector3.ONE * s
		for mi in g.find_children("*", "MeshInstance3D", true, false):
			Looks.gun(mi as MeshInstance3D)
		_proto[kind] = g
	return (_proto[kind] as Node3D).duplicate()

func throw(kind: String, p: Vector3, v: Vector3) -> void:
	var k: Dictionary = G[kind]
	var rb := RigidBody3D.new()
	rb.mass = k["mass"]
	rb.collision_layer = Phys.NADE
	rb.collision_mask = Phys.SOLID | Phys.PROP | Phys.BODY | Phys.GUN | Phys.SOLDIER
	rb.continuous_cd = true
	rb.linear_damp = 0.08
	rb.angular_damp = 1.2
	rb.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.38
	pm.friction = 0.75
	rb.physics_material_override = pm
	var cs := CollisionShape3D.new()
	var cy := CylinderShape3D.new()
	cy.radius = k["r"]
	cy.height = k["height"]
	cs.shape = cy
	rb.add_child(cs)
	rb.add_child(model(kind))
	add_child(rb)
	rb.global_position = p
	rb.linear_velocity = v
	rb.angular_velocity = Vector3(randf_range(-14, 14), randf_range(-6, 6), randf_range(-14, 14))
	rb.reset_physics_interpolation()
	var g := Live.new()
	g.kind = kind
	g.rb = rb
	g.v = v
	live.append(g)

func smoke_blocks(a: Vector3, b: Vector3) -> bool:
	for c in clouds:
		if c.r < 0.8:
			continue
		var d := Vector2(b.x - a.x, b.z - a.z)
		var o := Vector2(c.p.x - a.x, c.p.z - a.z)
		var dd := d.length_squared()
		var t := clampf(o.dot(d) / dd, 0.0, 1.0) if dd > 1e-9 else 0.0
		if (d * t - o).length_squared() < c.r * c.r * 0.7:
			return true
	return false

func smoke_at(p: Vector3) -> float:
	var k := 0.0
	for c in clouds:
		if c.r >= 0.5:
			k = maxf(k, clampf(1.0 - Vector2(p.x - c.p.x, p.z - c.p.z).length() / c.r, 0.0, 1.0))
	return k

func _physics_process(dt: float) -> void:
	for g in live:
		var v := g.rb.linear_velocity
		var dv := (v - g.v).length()
		if dv > 1.6 and g.v.length() > 1.2 and g.quiet <= 0.0:
			var wall := absf(v.y - g.v.y) < Vector2(v.x - g.v.x, v.z - g.v.z).length()
			Sfx.at("bounce_metal" if wall else "bounce_ground", g.rb.global_position, linear_to_db(clampf(dv / 9.0, 0.1, 1.0)) + 4.0, randf_range(0.94, 1.06), 4.0)
			g.quiet = 0.06
		g.quiet -= dt
		g.v = v

func _process(dt: float) -> void:
	for i in range(live.size() - 1, -1, -1):
		var g := live[i]
		g.t += dt
		var p := g.rb.global_position
		if p.y < -6.0:
			g.rb.queue_free()
			live.remove_at(i)
			continue
		if g.kind == "frag":
			if g.t >= G["frag"]["fuse"]:
				g.rb.queue_free()
				live.remove_at(i)
				explode(p)
			continue
		if g.burn < 0.0 and g.t >= G["smoke"]["fuse"]:
			g.burn = 0.0
			Sfx.at("smoke_hiss", p, 0.0, 1.0, 5.0)
			var c := Cloud.new()
			c.p = p
			c.src = g
			c.life = G["smoke"]["burn"] + G["smoke"]["linger"]
			if Fx.I.volumetric:
				c.fogv = Fx.I.fog(p, 0.1, 0.0, 1e9, Color(0.78, 0.79, 0.81))
				Fx.I._fogs.pop_back() # (this one is kept here)
			clouds.append(c)
		if g.burn >= 0.0:
			g.burn += dt
			g.emit -= dt
			if g.burn < G["smoke"]["burn"] and g.emit <= 0.0:
				g.emit = 0.06 if g.burn < 2.0 else 0.12
				var a := randf() * TAU
				var out := randf_range(0.6, 2.6)
				var o := Fx.I.puff(p + Vector3(0, 0.15, 0), Vector3(cos(a) * out, randf_range(0.6, 1.8), sin(a) * out), 0.35, randf_range(3.6, 5.6), Vector3(0.72, 0.73, 0.75), 1.3, randf_range(19, 26), 0.9)
				o.grow = randf_range(2.5, 4.0)
				o.hold = 0.6
				o.rise = 0.07
				o.spin = randf_range(-0.08, 0.08)
				# the jet at the can's mouth
				var j := Fx.I.puff(p + Vector3(0, 0.08, 0), Vector3(randf_range(-0.4, 0.4), randf_range(1.6, 2.6), randf_range(-0.4, 0.4)), 0.06, 0.9, Vector3(0.75, 0.76, 0.78), 1.2, 1.1, 2.0)
				j.grow = 0.8
			if g.burn > G["smoke"]["burn"] + 6.0:
				g.rb.queue_free()
				live.remove_at(i)
	for i in range(clouds.size() - 1, -1, -1):
		var c := clouds[i]
		c.age += dt
		if c.src and is_instance_valid(c.src.rb) and c.src.burn < G["smoke"]["burn"]:
			c.p = c.src.rb.global_position + Vector3(c.age * 0.1, 0, 0)
		else:
			c.p.x += dt * 0.1
		var grow := clampf(c.age / 5.0, 0.0, 1.0)
		var fade := clampf((c.life - c.age) / 6.0, 0.0, 1.0)
		c.r = G["smoke"]["radius"] * sqrt(grow) * fade
		if c.fogv:
			c.fogv.position = c.p + Vector3(0, 1.1, 0)
			c.fogv.size = Vector3(c.r * 2.1, 3.6 * sqrt(grow), c.r * 2.1) + Vector3.ONE * 0.1
			(c.fogv.material as FogMaterial).density = 1.1 * fade * minf(1.0, c.age)
		if c.age >= c.life:
			if c.fogv:
				c.fogv.queue_free()
			clouds.remove_at(i)

func explode(p: Vector3) -> void:
	Fx.I.explosion(p)
	Sfx.explosion(p)
	Phys.blast(self, p + Vector3(0, -0.25, 0), 130.0, 8.5)
	blast.emit(p)

func clear() -> void:
	for g in live:
		g.rb.queue_free()
	live.clear()
	for c in clouds:
		if c.fogv:
			c.fogv.queue_free()
	clouds.clear()
