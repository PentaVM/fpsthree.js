class_name Lit
extends Node
## The lamps told to the shaders that work their light out by themselves, at a thing's corners and
## not at each of its pixels (drops.gdshaderinc): the rain, the crowns where it lands, the smoke.
## In that way every flood reaches them, with its shadow, for next to nothing.

## What flares and goes (shots, blasts, the work lamp): whoever makes one tells it here.
static var sparks: Array[Node3D] = [] # (Spark, or a lamp of the engine's)
static var _mats: Array[ShaderMaterial] = []
static var _I: Lit

var _fixed := {} # what never changes of them
var _spots: Array[SpotLight3D] = []
var _full: Array[float] = []
var _burn := PackedFloat32Array()
var _dark := false
var _n := -1
var _sent := [] # what the materials were told last of what flares
const SPARK: Array[StringName] = [&"g_spark0", &"g_spark1", &"g_spark2"]
const TINT: Array[StringName] = [&"g_tint0", &"g_tint1", &"g_tint2"]
const WALL: Array[StringName] = [&"g_wall0", &"g_wall1", &"g_wall2"]

static func feed(m: ShaderMaterial) -> void:
	_mats.append(m)
	if is_instance_valid(_I) and not _I._fixed.is_empty():
		_I._tell(m)

func _tell(m: ShaderMaterial) -> void:
	for k: String in _fixed:
		m.set_shader_parameter(k, _fixed[k])
	_burn.clear() # (and what they burn now, with the next frame)
	_sent = []
	_dark = false

## (a map with no floods: only what flares there)
func bare() -> void:
	_I = self
	_fixed = {"lamp_count": 0}
	for m in _mats:
		_tell(m)

## The floods as the engine lights by them.
func setup(world: Node3D) -> void:
	_I = self
	var col := PackedVector3Array()
	var turn: Array[Basis] = []
	var cone := PackedVector4Array()
	for c in world.get_children():
		if c is SpotLight3D:
			_spots.append(c)
			_full.append(c.light_energy)
			var k := Weigh.own(c)
			col.append(Vector3(k.r, k.g, k.b) * c.light_energy * PI)
			turn.append(c.global_basis.orthonormalized().inverse())
			var a := deg_to_rad(c.spot_angle)
			cone.append(Vector4(cos(a), 1.0 / tan(a), 1.0 / c.spot_angle_attenuation, 1.0 if c.light_projector else 0.0))
	_fixed = {"floods": world.get_meta("floods"), "cookie": world.get_meta("air")[0], "lamp_count": _spots.size(), "lamp_col": col, "lamp_turn": turn, "lamp_cone": cone}
	for m in _mats:
		_tell(m)
	_process(0.0)

## Something shines that is none of the floods.
static func flares() -> bool:
	return is_instance_valid(_I) and not _I._dark

## Which floods' beams come within r metres of c: a bit each (drops.gdshaderinc lamps_of).
static func reach(c: Vector3, r: float) -> int:
	var got := 0
	if is_instance_valid(_I):
		for i in _I._spots.size():
			var l := _I._spots[i]
			var v := c - l.global_position
			var d := v.length()
			if d < r or (d < l.spot_range + r and (-l.global_basis.z).angle_to(v) < deg_to_rad(l.spot_angle) + asin(r / d)):
				got |= 1 << i
	return got

func _process(_dt: float) -> void:
	var now := PackedFloat32Array()
	for i in _spots.size():
		now.append(_spots[i].light_energy / _full[i] if _spots[i].visible else 0.0)
	if now != _burn:
		_burn = now
		var at := PackedVector4Array()
		for i in _spots.size():
			var p := _spots[i].global_position
			at.append(Vector4(p.x, p.y, p.z, now[i]))
		for m in _mats:
			m.set_shader_parameter("lamp_at", at)
	var lit: Array[Node3D] = []
	var sides: Array[Plane] = []
	for i in range(sparks.size() - 1, -1, -1):
		var l := sparks[i]
		if not is_instance_valid(l):
			sparks.remove_at(i)
		elif l.light_energy > 0.001 and l.visible and l.is_inside_tree() and (l is Spark or l.is_visible_in_tree()): # (a shot round the corner lights the corner)
			# (nothing that is seen is within its reach: no material need be asked)
			if sides.is_empty() and get_viewport().get_camera_3d():
				sides = get_viewport().get_camera_3d().get_frustum()
			if not sides.any(func(q: Plane) -> bool: return q.distance_to(l.global_position) > l.omni_range + 1.0):
				lit.append(l)
	if lit.is_empty() and _dark:
		return
	_dark = lit.is_empty()
	if lit.size() > 3:
		var c := get_viewport().get_camera_3d()
		var eye := c.global_position if c else Vector3.ZERO
		lit.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(eye) < b.global_position.distance_squared_to(eye))
		lit.resize(mini(lit.size(), 4))
	var at := PackedVector4Array()
	var col := PackedVector4Array()
	var cut := PackedVector4Array()
	for l in lit:
		var p: Vector3 = l.global_position
		var k: Color = Weigh.own(l) * l.light_energy * PI
		at.append(Vector4(p.x, p.y, p.z, 1.0 / l.omni_range))
		col.append(Vector4(k.r, k.g, k.b, l.omni_attenuation))
		cut.append(l.get_meta("cut") if l.has_meta("cut") else Vector4(0, 0, 0, 1))
	_burning(lit, at, col, cut)
	at.resize(4)
	col.resize(4)
	cut.resize(4)
	if _sent.size() == 4 and _sent[0] == lit.size() and _sent[1] == at and _sent[2] == col and _sent[3] == cut:
		return
	_sent = [lit.size(), at, col, cut]
	for m in _mats:
		m.set_shader_parameter("spark_count", lit.size())
		m.set_shader_parameter("spark_at", at)
		m.set_shader_parameter("spark_col", col)
		m.set_shader_parameter("spark_cut", cut)

## The flares to the materials (spark.gdshaderinc), the nearest three.
func _burning(lit: Array[Node3D], at: PackedVector4Array, col: PackedVector4Array, cut: PackedVector4Array) -> void:
	var n := 0
	for i in lit.size():
		if lit[i] is Spark and n < 3:
			RenderingServer.global_shader_parameter_set(SPARK[n], at[i])
			RenderingServer.global_shader_parameter_set(TINT[n], Vector4(col[i].x, col[i].y, col[i].z, (lit[i] as Spark).held))
			RenderingServer.global_shader_parameter_set(WALL[n], cut[i])
			n += 1
	if n != _n:
		_n = n
		RenderingServer.global_shader_parameter_set(&"g_sparks", float(n))
