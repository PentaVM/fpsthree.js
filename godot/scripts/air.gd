class_name Air
extends Node3D
## The storm's air over the whole yard (post.js, the fog pass; airlight.js): how thick it is at
## each spot, and the rain that glows round the lamp heads.

const WIND := Vector3(6.85, 0, 18.93) # m/s (main.js windBase)
const BASE := 0.0045 # per metre (post.js uDensity)
const UNIT := 60.0 / PI # the web's light (candela) to this yard's (world.gd LIGHT_DIV)

var m: ShaderMaterial
var lamps: Lamps
var _n := 0
var _at: Array[Vector4] = []

func setup(world: Node3D, l: Lamps) -> void:
	I = self
	lamps = l
	m = ShaderMaterial.new()
	# (summed on a grid before the eye, on both renderers. Forward+ had it in the engine's volumes: a
	# quarter of its frame, and a blur over four frames to hide how coarse they are)
	m.shader = preload("res://shaders/airgrid.gdshader")
	m.set_shader_parameter("dither", 0.002 if RenderingServer.get_current_rendering_method() == "mobile" else 0.0)
	m.render_priority = -100 # (before the rain, the smoke and the sparks)
	var q := PlaneMesh.new()
	q.size = Vector2.ONE
	q.orientation = PlaneMesh.FACE_Z
	q.subdivide_width = 71
	q.subdivide_depth = 39
	var g := MeshInstance3D.new()
	g.mesh = q
	g.material_override = m
	g.layers = 16 # (the eye's, not the mirror's)
	g.custom_aabb = AABB(Vector3.ONE * -1e4, Vector3.ONE * 2e4)
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(g)
	m.set_shader_parameter("noise3", _noise())
	m.set_shader_parameter("cover", world.cover_map())
	var c: Rect2 = world.COVER
	m.set_shader_parameter("cover_at", Vector4(c.position.x, c.position.y, c.size.x, c.size.y))
	m.set_shader_parameter("wind", WIND)
	var cols: Array[Vector3] = []
	var cones: Array[Vector4] = []
	for l0: Dictionary in world.lamp_list:
		var lc: Array = l0["color"]
		cols.append(Vector3(lc[0], lc[1], lc[2]) * (float(l0["cd"]) / UNIT))
		var a := float(l0["angle"])
		cones.append(Vector4(cos(a), cos(a * (1.0 - float(l0["penumbra"]))), 0.0 if l0["kind"] == "halide" else 1.0, 0.0))
		_at.append(Vector4(l0["pos"][0], l0["pos"][1], l0["pos"][2], 1.0))
	m.set_shader_parameter("lamp_col", cols)
	m.set_shader_parameter("lamp_cone", cones)
	m.set_shader_parameter("lamp_count", cols.size())
	var maps: Array = world.get_meta("air")
	for i in 4:
		m.set_shader_parameter(["cookie", "ceil0", "ceil1", "ceil2"][i], maps[i])
	_tick()

var part := 1.0 # of the storm's air, what this weather has (weather.gd)
func thick(clarity: float, swell: float) -> void:
	var d := BASE * part * (1.0 - 0.45 * clarity) * (0.78 + 0.26 * swell)
	m.set_shader_parameter("density", d)
	m.set_shader_parameter("glow", d)

## A body of smoke in the air (a grenade's, a blast's): whoever made it moves and thins it.
class Blob:
	var p: Vector3
	var r := 0.1
	var h := 0.7 # its height over its radius
	var d := 0.0 # density, 1/m
	var grey := 0.8
	var seed := randf() * 40.0

static var I: Air
var blobs: Array[Blob] = []

static func blob(grey: float, h := 0.7) -> Blob:
	if I == null or not is_instance_valid(I):
		return null
	var b := Blob.new()
	b.grey = grey
	b.h = h
	I.blobs.append(b)
	return b

static func gone(b: Blob) -> void:
	if b and I and is_instance_valid(I):
		I.blobs.erase(b)

func _smoke(eye: Vector3) -> void:
	var l := blobs.filter(func(b: Blob) -> bool: return b.d > 0.002)
	if l.size() > 8:
		l.sort_custom(func(a: Blob, b: Blob) -> bool: return a.p.distance_squared_to(eye) < b.p.distance_squared_to(eye))
		l.resize(8)
	m.set_shader_parameter("cloud_count", l.size())
	if l.is_empty():
		return
	var at := PackedVector4Array()
	var k := PackedVector4Array()
	for b: Blob in l:
		at.append(Vector4(b.p.x, b.p.y, b.p.z, b.r))
		k.append(Vector4(b.d, b.h, b.grey, b.seed))
	at.resize(8)
	k.resize(8)
	m.set_shader_parameter("cloud_at", at)
	m.set_shader_parameter("cloud_k", k)

func _process(_dt: float) -> void:
	var c := get_viewport().get_camera_3d()
	if c:
		m.set_shader_parameter("eye", c.global_position)
		_smoke(c.global_position)
	_n += 1
	if _n % 3 == 0:
		_tick()

func _tick() -> void:
	for h in lamps.heads:
		_at[h.i].w = h.light.light_energy / h.energy if h.light.visible else 0.0
	m.set_shader_parameter("lamp_at", _at)

## Value noise in a tile of 32 cells, the same on every side it repeats.
static func _noise() -> ImageTexture3D:
	var r := RandomNumberGenerator.new()
	r.seed = 5
	var l: Array[Image] = []
	for z in 32:
		var b := PackedByteArray()
		b.resize(1024)
		for i in 1024:
			b[i] = r.randi() & 255
		l.append(Image.create_from_data(32, 32, false, Image.FORMAT_R8, b))
	var t := ImageTexture3D.new()
	t.create(Image.FORMAT_R8, 32, 32, 32, false, l)
	return t
