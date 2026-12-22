class_name Air
extends FogVolume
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
	lamps = l
	shape = RenderingServer.FOG_VOLUME_SHAPE_WORLD
	m = ShaderMaterial.new()
	m.shader = preload("res://shaders/air.gdshader")
	material = m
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

func thick(clarity: float, swell: float) -> void:
	var d := BASE * (1.0 - 0.45 * clarity) * (0.78 + 0.26 * swell)
	m.set_shader_parameter("density", d)
	m.set_shader_parameter("glow", d)

func _process(_dt: float) -> void:
	var c := get_viewport().get_camera_3d()
	if c:
		m.set_shader_parameter("eye", c.global_position)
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
