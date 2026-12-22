class_name Props
extends Node3D
## Loose things on the apron that answer to the world (the web game's physprops.js on
## Jolt): traffic cones, steel drums, wooden crates, jerrycans, each with its real shape,
## weight, balance and grip. Rounds, blasts, bodies and boots move them. What the yard's own
## furniture had standing or lying loose (world.gd LOOSE) is one of them too: no cone is a picture.

const SPOTS := [
	["cone", 34.5, -6.2, 0.3, false], ["cone", 33.8, -2.9, 1.2, false], ["cone", 31.0, -6.6, 2.0, false],
	["cone", 27.5, -2.6, 0.7, false], ["cone", 24.0, -6.4, 2.6, true], ["cone", 20.5, -3.0, 0.1, false],
	["drum", 29.4, -2.5, 0.0, false], ["drum", 28.7, -2.2, 1.0, false], ["drum", 22.0, -2.2, 0.4, true],
	["crate", 26.0, -3.0, 0.15, false], ["crate", 16.0, -6.8, -0.4, false], ["crate", 15.4, -2.4, 0.9, false],
	["can", 33.0, -7.1, 0.5, false], ["can", 18.5, -2.0, 2.2, false], ["can", 28.0, -6.2, 1.4, true],
]
const HIT := {"cone": "plastic", "drum": "metal", "crate": "wood", "can": "metal", "pallet": "wood", "chock": "plastic"}

var bodies: Array[RigidBody3D] = []
static var _paint: Shader

static func paint(c: Color, rough: float, metal := 0.0, wear := 0.5, grime := 0.5, wood := 0.0) -> ShaderMaterial:
	if _paint == null:
		_paint = load("res://shaders/paint.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _paint
	m.set_shader_parameter("color", c)
	m.set_shader_parameter("rough", rough)
	m.set_shader_parameter("metal", metal)
	m.set_shader_parameter("wear", wear)
	m.set_shader_parameter("grime", grime)
	m.set_shader_parameter("wood", wood)
	return m

## A turned shape: [[radius, y], ...] from the bottom up, smooth where the way bends little.
## (what throws its shadow has fewer sides: five millimetres off at the most, on a drum)
static func lathe(pts: Array, seg := 64) -> ArrayMesh:
	var m := _turned(pts, seg)
	if seg > 14:
		m.set_meta("thin", _turned(pts, 14))
	return m

static func _turned(pts: Array, seg: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in pts.size() - 1:
		var a := Vector2(pts[j][0], pts[j][1])
		var b := Vector2(pts[j + 1][0], pts[j + 1][1])
		var d := (b - a).normalized()
		for i in seg:
			var t0 := float(i) / seg * TAU
			var t1 := float(i + 1) / seg * TAU
			var q := func(r: Vector2, t: float) -> void:
				st.set_normal(Vector3(cos(t) * d.y, -d.x, sin(t) * d.y).normalized())
				st.set_uv(Vector2(t / TAU, r.y))
				st.add_vertex(Vector3(cos(t) * r.x, r.y, sin(t) * r.x))
			q.call(a, t0); q.call(b, t1); q.call(b, t0)
			q.call(a, t0); q.call(a, t1); q.call(b, t1)
	return st.commit()

static func _mesh(parent: Node3D, m: Mesh, mat: Material, at := Vector3.ZERO, b := Basis.IDENTITY) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.transform = Transform3D(b, at)
	parent.add_child(mi)
	return mi

static func bbox(s: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = s
	return b

static func make(kind: String, tint := Color.TRANSPARENT) -> RigidBody3D:
	var rb := RigidBody3D.new()
	rb.collision_layer = Phys.PROP
	rb.collision_mask = 0xFFFF & ~Phys.CASE
	rb.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	rb.linear_damp = 0.05
	rb.angular_damp = 0.4
	rb.contact_monitor = true
	rb.max_contacts_reported = 3
	rb.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	var pm := PhysicsMaterial.new()
	rb.physics_material_override = pm
	var cs := CollisionShape3D.new()
	match kind:
		"cone":
			var cy := 0.2
			var R := func(y: float) -> float: return 0.14 - (y - 0.035) * (0.11 / 0.715)
			var orange := paint(Color(0.82, 0.26, 0.07), 0.55, 0.0, 0.0, 0.8)
			var white := paint(Color(0.84, 0.83, 0.79), 0.3, 0.0, 0.0, 0.6)
			var base := lathe([[0.0, 0.0], [0.27, 0.0], [0.27, 0.03], [0.262, 0.038], [0.17, 0.042]], 4)
			_mesh(rb, base, paint(Color(0.07, 0.07, 0.07), 0.8, 0.0, 0.0, 0.7), Vector3(0, -cy, 0), Basis(Vector3.UP, PI / 4))
			_mesh(rb, lathe([[0.172, 0.036], [0.168, 0.046], [0.146, 0.06], [R.call(0.27), 0.27]]), orange, Vector3(0, -cy, 0))
			_mesh(rb, lathe([[R.call(0.27) + 0.0015, 0.27], [R.call(0.37) + 0.0015, 0.37]]), white, Vector3(0, -cy, 0))
			_mesh(rb, lathe([[R.call(0.37), 0.37], [R.call(0.47), 0.47]]), orange, Vector3(0, -cy, 0))
			_mesh(rb, lathe([[R.call(0.47) + 0.0015, 0.47], [R.call(0.62) + 0.0015, 0.62]]), white, Vector3(0, -cy, 0))
			_mesh(rb, lathe([[R.call(0.62), 0.62], [R.call(0.735), 0.735], [0.029, 0.746], [0.022, 0.752], [0.018, 0.748], [0.018, 0.70]]), orange, Vector3(0, -cy, 0))
			var pts := PackedVector3Array()
			for x in [-0.19, 0.19]:
				for z in [-0.19, 0.19]:
					pts.append(Vector3(x, -cy, z))
					pts.append(Vector3(x, 0.035 - cy, z))
			for i in 8:
				pts.append(Vector3(cos(i * TAU / 8) * 0.03, 0.75 - cy, sin(i * TAU / 8) * 0.03))
			var h := ConvexPolygonShape3D.new()
			h.points = pts
			cs.shape = h
			rb.mass = 3.2
			rb.inertia = Vector3(0.09, 0.05, 0.09)
			pm.bounce = 0.25
			pm.friction = 0.7
		"drum":
			var r := 0.29
			var h := 0.44
			var c: Color = [Color(0.12, 0.31, 0.54), Color(0.54, 0.137, 0.094), Color(0.18, 0.35, 0.16)].pick_random() if tint.a == 0.0 else tint
			var m := paint(c, 0.42, 0.25, 0.9, 0.7)
			var hoop := func(y: float) -> Array: return [[r, y - 0.022], [r + 0.006, y - 0.012], [r + 0.012, y], [r + 0.006, y + 0.012], [r, y + 0.022]]
			var prof := [[0.0, -h + 0.02], [r - 0.02, -h + 0.02], [r - 0.012, -h], [r + 0.003, -h], [r + 0.006, -h + 0.012], [r, -h + 0.024]]
			prof.append_array(hoop.call(-h / 3.0))
			prof.append_array(hoop.call(h / 3.0))
			prof.append_array([[r, h - 0.024], [r + 0.006, h - 0.012], [r + 0.003, h], [r - 0.012, h], [r - 0.02, h - 0.02], [0.0, h - 0.02]])
			_mesh(rb, lathe(prof, 96), m)
			var steel := paint(Color(0.35, 0.35, 0.35), 0.4, 0.9, 0.6)
			_mesh(rb, lathe([[0.034, 0.0], [0.034, 0.016], [0.028, 0.018], [0.0, 0.018]], 24), steel, Vector3(0.19, h - 0.02, 0))
			_mesh(rb, lathe([[0.018, 0.0], [0.018, 0.014], [0.0, 0.016]], 24), steel, Vector3(-0.2, h - 0.02, 0.03))
			var cy2 := CylinderShape3D.new()
			cy2.radius = r + 0.008
			cy2.height = h * 2.0
			cs.shape = cy2
			rb.mass = 17.0
			rb.inertia = Vector3(1.45, 0.95, 1.45)
			pm.bounce = 0.3
			pm.friction = 0.5
		"crate":
			var H := Vector3(0.32, 0.24, 0.24)
			var plank := paint(Color(0.54, 0.4, 0.24), 0.8, 0.0, 0.0, 0.7, 1.0)
			var dark := paint(Color(0.42, 0.29, 0.165), 0.85, 0.0, 0.0, 0.8, 1.0)
			_mesh(rb, bbox(H * 2.0 - Vector3(0.05, 0.05, 0.05)), dark)
			for s in [-1.0, 1.0]:
				for k in 4: # the boards of each side
					var y := -H.y + 0.062 + k * 0.119
					_mesh(rb, bbox(Vector3(H.x * 2 - 0.012, 0.109, 0.02)), plank, Vector3(0, y, s * (H.z - 0.017)))
					_mesh(rb, bbox(Vector3(H.x * 2 - 0.012, 0.02, 0.109)), plank, Vector3(0, s * (H.y - 0.017), -H.z + 0.062 + k * 0.119))
					_mesh(rb, bbox(Vector3(0.02, 0.109, H.z * 2 - 0.05)), plank, Vector3(s * (H.x - 0.017), y, 0), Basis(Vector3.RIGHT, 0.0))
				for x in [-H.x + 0.04, H.x - 0.04]:
					_mesh(rb, bbox(Vector3(0.07, H.y * 2, 0.018)), plank, Vector3(x, 0, s * (H.z - 0.002)))
					_mesh(rb, bbox(Vector3(0.07, 0.018, H.z * 2)), plank, Vector3(x, s * (H.y - 0.002), 0))
			var nail := paint(Color(0.3, 0.29, 0.28), 0.4, 0.9, 0.8)
			for x in [-H.x + 0.04, H.x - 0.04]:
				for s in [-1.0, 1.0]:
					for k in 4:
						for q in [-0.016, 0.016]:
							_mesh(rb, lathe([[0.0045, 0.0], [0.0035, 0.002], [0.0, 0.0022]], 10), nail, Vector3(x + q, -H.y + 0.062 + k * 0.119, s * (H.z + 0.007)), Basis(Vector3.RIGHT, s * PI / 2))
			var b := BoxShape3D.new()
			b.size = H * 2.0
			cs.shape = b
			rb.mass = 14.0
			rb.inertia = Vector3(0.54, 0.75, 0.75)
			pm.bounce = 0.12
			pm.friction = 0.75
		"can":
			var H := Vector3(0.085, 0.235, 0.175)
			var m := paint(Color(0.24, 0.29, 0.17), 0.5, 0.2, 0.8, 0.6)
			var body := _rounded(Vector3(H.x * 2, H.y * 2 - 0.05, H.z * 2), 0.03)
			_mesh(rb, body, m, Vector3(0, -0.02, 0))
			for s in [-1.0, 1.0]: # the pressed X on each side
				for a in [-0.62, 0.62]:
					_mesh(rb, _rounded(Vector3(0.012, 0.42, 0.028), 0.005), m, Vector3(s * (H.x - 0.001), -0.02, 0), Basis(Vector3.RIGHT, a))
			for x in [-0.045, 0.0, 0.045]: # three handles
				_mesh(rb, _rounded(Vector3(0.016, 0.016, 0.16), 0.007), m, Vector3(x, H.y - 0.005, -0.035))
				for z in [-0.11, 0.035]:
					_mesh(rb, _rounded(Vector3(0.016, 0.05, 0.016), 0.007), m, Vector3(x, H.y - 0.025, z))
			_mesh(rb, lathe([[0.026, 0.0], [0.026, 0.05], [0.032, 0.05], [0.032, 0.062], [0.0, 0.064]], 32), paint(Color(0.16, 0.16, 0.15), 0.4, 0.6, 0.6), Vector3(0, H.y - 0.05, H.z - 0.045), Basis(Vector3.RIGHT, 0.6))
			var b := BoxShape3D.new()
			b.size = H * 2.0
			cs.shape = b
			rb.mass = 4.5
			rb.inertia = Vector3(0.13, 0.057, 0.094)
			rb.continuous_cd = true
			pm.bounce = 0.25
			pm.friction = 0.6
		"pallet": # EUR, 1200 x 800 x 144: five deck boards on three stringers, nine blocks, three boards under
			var w := paint(Color(0.5, 0.37, 0.23), 0.85, 0.0, 0.0, 0.8, 1.0)
			var dark := paint(Color(0.42, 0.3, 0.18), 0.88, 0.0, 0.0, 0.9, 1.0)
			var y0 := -0.072
			for q in [[-0.3275, 0.145], [-0.164, 0.1], [0.0, 0.145], [0.164, 0.1], [0.3275, 0.145]]:
				_mesh(rb, _rounded(Vector3(1.2, 0.022, q[1]), 0.003), w, Vector3(0, y0 + 0.133, q[0]))
			for x in [-0.5275, 0.0, 0.5275]:
				_mesh(rb, _rounded(Vector3(0.145, 0.022, 0.8), 0.003), w, Vector3(x, y0 + 0.111, 0))
				for z in [-0.3275, 0.0, 0.3275]:
					_mesh(rb, _rounded(Vector3(0.145, 0.078, 0.145 if z == 0.0 else 0.1), 0.003), dark, Vector3(x, y0 + 0.061, z))
			for z in [-0.35, 0.0, 0.35]:
				_mesh(rb, _rounded(Vector3(1.2, 0.022, 0.145 if z == 0.0 else 0.1), 0.003), w, Vector3(0, y0 + 0.011, z))
			var b := BoxShape3D.new()
			b.size = Vector3(1.2, 0.144, 0.8)
			cs.shape = b
			rb.mass = 22.0
			rb.inertia = Vector3(1.21, 3.8, 2.68)
			pm.bounce = 0.08
			pm.friction = 0.75
		"chock": # a lorry's wheel chock: a moulded wedge with a curved face
			var prof := [Vector2(0, 0), Vector2(0.42, 0), Vector2(0.42, 0.05), Vector2(0.37, 0.24), Vector2(0.31, 0.24), Vector2(0.2, 0.13), Vector2(0.1, 0.06), Vector2(0, 0.03)]
			var mid := Vector2(0.24, 0.09)
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			st.set_smooth_group(-1)
			var quad := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
				for v: Vector3 in [a, b, c, a, c, d]:
					st.set_uv(Vector2(v.x, v.y))
					st.add_vertex(v)
			var hull := PackedVector3Array()
			for i in prof.size():
				var a: Vector2 = prof[i] - mid
				var b: Vector2 = prof[(i + 1) % prof.size()] - mid
				quad.call(Vector3(a.x, a.y, 0.1), Vector3(a.x, a.y, -0.1), Vector3(b.x, b.y, -0.1), Vector3(b.x, b.y, 0.1))
				hull.append(Vector3(a.x, a.y, 0.1))
				hull.append(Vector3(a.x, a.y, -0.1))
			var tris := Geometry2D.triangulate_polygon(PackedVector2Array(prof))
			for s in [-1.0, 1.0]:
				for k in range(0, tris.size(), 3):
					var t: Array = [prof[tris[k]] - mid, prof[tris[k + 1]] - mid, prof[tris[k + 2]] - mid]
					if ((t[1] - t[0]).cross(t[2] - t[0]) > 0.0) == (s > 0.0): # (clockwise from outside)
						t.reverse()
					for v: Vector2 in t:
						st.set_uv(v)
						st.add_vertex(Vector3(v.x, v.y, s * 0.1))
			st.generate_normals()
			_mesh(rb, st.commit(), paint(Color(0.8, 0.58, 0.06), 0.5, 0.0, 0.3, 0.8))
			_mesh(rb, lathe([[0.03, -0.103], [0.03, 0.103], [0.0, 0.103]], 24), paint(Color(0.03, 0.03, 0.03), 0.8), Vector3(0.33 - mid.x, 0.1 - mid.y, 0), Basis(Vector3.RIGHT, PI / 2))
			var h := ConvexPolygonShape3D.new()
			h.points = hull
			cs.shape = h
			rb.mass = 5.0
			rb.inertia = Vector3(0.04, 0.08, 0.08)
			rb.continuous_cd = true
			pm.bounce = 0.15
			pm.friction = 0.85
	rb.add_child(cs)
	rb.set_meta("prop", kind)
	rb.set_meta("hit", HIT[kind])
	return rb

## A box with its edges rounded.
static func _rounded(s: Vector3, r: float) -> ArrayMesh:
	var m := _round(s, r)
	m.set_meta("thin", bbox(s))
	return m

static func _round(s: Vector3, r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 4 # steps round each edge
	var h := s * 0.5 - Vector3.ONE * r
	var N := 2 * (n + 1)
	var P := func(ax: int, sg: float, i: int, j: int) -> Array:
		var u := float(i if i <= n else i - 1) / (2 * n) * 2.0 - 1.0
		var v := float(j if j <= n else j - 1) / (2 * n) * 2.0 - 1.0
		var d := Vector3(sg, tan(u * PI / 4), tan(v * PI / 4)).normalized()
		var c := Vector3(h.x, h.y * (-1.0 if i <= n else 1.0), h.z * (-1.0 if j <= n else 1.0))
		var hh := Vector3([h.x, h.y, h.z][ax], [h.y, h.z, h.x][ax], [h.z, h.x, h.y][ax])
		c = Vector3(hh.x * sg, hh.y * (-1.0 if i <= n else 1.0), hh.z * (-1.0 if j <= n else 1.0))
		var rot := func(q: Vector3) -> Vector3:
			return q if ax == 0 else (Vector3(q.z, q.x, q.y) if ax == 1 else Vector3(q.y, q.z, q.x))
		return [rot.call(c + d * r), rot.call(d), Vector2(u, v)]
	for ax in 3:
		for sg in [-1.0, 1.0]:
			for i in N - 1:
				for j in N - 1:
					var a: Array = P.call(ax, sg, i, j)
					var b: Array = P.call(ax, sg, i + 1, j)
					var c: Array = P.call(ax, sg, i + 1, j + 1)
					var d: Array = P.call(ax, sg, i, j + 1)
					for q in ([a, c, b, a, d, c] if sg > 0 else [a, b, c, a, c, d]):
						st.set_normal(q[1])
						st.set_uv(q[2])
						st.add_vertex(q[0])
	return st.commit()

func setup(loose: Array = []) -> void:
	for s: Array in SPOTS + loose:
		var rb := make(s[0], s[2] if s[1] is Transform3D else Color.TRANSPARENT)
		var c: Color = s[2] if s[1] is Transform3D else Color.TRANSPARENT
		Meld.body(rb, "" if s[0] == "drum" and c.a == 0.0 else "%s %s" % [s[0], c.to_html()])
		add_child(rb)
		Floods.follow(rb, 1.2, 0.0, true)
		bodies.append(rb)
		rb.set_meta("home", s)
		rb.body_shape_entered.connect(_knock.bind(rb))
		place(rb)

func place(rb: RigidBody3D) -> void:
	var s: Array = rb.get_meta("home")
	rb.linear_velocity = Vector3.ZERO
	rb.angular_velocity = Vector3.ZERO
	if s[1] is Transform3D:
		rb.global_transform = s[1]
		rb.reset_physics_interpolation()
		return
	var b := Basis.from_euler(Vector3(PI / 2 if s[4] else 0.0, s[3], 0))
	var low := {"cone": 0.2, "drum": 0.44, "crate": 0.24, "can": 0.235}
	var lie := {"cone": 0.2, "drum": 0.3, "crate": 0.24, "can": 0.175}
	rb.global_transform = Transform3D(b, Vector3(s[1], (lie[s[0]] if s[4] else low[s[0]]) + 0.004, s[2]))
	rb.reset_physics_interpolation()

func reset() -> void:
	for b in bodies:
		place(b)

var _heard := {}
func _knock(_rid: RID, _other: Node, _os: int, _ls: int, rb: RigidBody3D) -> void:
	var v: float = _heard.get(rb, [0.0, 0.0])[0]
	var now := Time.get_ticks_msec()
	if v < 1.2 or now - int(_heard.get(rb, [0.0, 0])[1]) < 90:
		return
	_heard[rb][1] = now
	var name: String = {"cone": "body_fall", "drum": "drum", "crate": "crate", "can": "clunk", "pallet": "crate", "chock": "body_fall"}[rb.get_meta("prop")]
	Sfx.at(name, rb.global_position, linear_to_db(clampf(v / 5.0, 0.1, 1.0)), randf_range(0.9, 1.1), 5.0)

func _physics_process(_dt: float) -> void:
	for b in bodies:
		if b.sleeping:
			continue
		if not _heard.has(b):
			_heard[b] = [0.0, 0]
		_heard[b][0] = b.linear_velocity.length() + b.angular_velocity.length() * 0.2
		if b.global_position.y < -8.0:
			place(b)
