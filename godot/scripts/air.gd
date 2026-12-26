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
var _view: SubViewport

func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set("g_air_on", 0.0)

func _shown() -> void:
	RenderingServer.global_shader_parameter_set("g_air_on", float(is_visible_in_tree()))
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_visible_in_tree() else SubViewport.UPDATE_DISABLED

## From where the picture is about to be drawn, and which way its corners look.
func _look() -> void:
	var c := get_viewport().get_camera_3d()
	if c == null or not is_visible_in_tree():
		return
	var t := c.get_global_transform_interpolated()
	var p := c.get_camera_projection()
	m.set_shader_parameter("eye", t.origin)
	m.set_shader_parameter("rays", Basis(t.basis.x / p.x.x, t.basis.y / p.y.y, -t.basis.z))

static var _plain := {} # the engine's own kind of material -> the same with the air before it
## Of the yard's things, those in the engine's own material: it knows nothing of this air.
func _airy(world: Node3D) -> void:
	for g: GeometryInstance3D in world.find_children("*", "GeometryInstance3D", true, false):
		if g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		var me: Mesh = g.mesh if g is MeshInstance3D else (g.multimesh.mesh if g is MultiMeshInstance3D and g.multimesh else null)
		for i in range(-1, me.get_surface_count() if me else 0):
			var was := g.material_override if i < 0 else me.surface_get_material(i)
			if not was is StandardMaterial3D:
				continue
			if not _plain.has(was):
				var n := ShaderMaterial.new()
				n.shader = preload("res://shaders/black.gdshader") if was.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED else (preload("res://shaders/plain_cut.gdshader") if was.albedo_texture else preload("res://shaders/plain.gdshader"))
				n.render_priority = was.render_priority
				if was.albedo_texture:
					n.set_shader_parameter("map", was.albedo_texture)
					n.set_shader_parameter("cut", was.alpha_scissor_threshold)
				n.set_shader_parameter("albedo", was.albedo_color)
				n.set_shader_parameter("metallic", was.metallic)
				n.set_shader_parameter("roughness", was.roughness)
				n.set_shader_parameter("specular", was.metallic_specular)
				_plain[was] = n
			if i < 0:
				g.material_override = _plain[was]
			else:
				me.surface_set_material(i, _plain[was])

func setup(world: Node3D, l: Lamps) -> void:
	I = self
	lamps = l
	m = ShaderMaterial.new()
	# (summed on a grid before the eye, on both renderers. Forward+ had it in the engine's volumes: a
	# quarter of its frame, and a blur over four frames to hide how coarse they are)
	m.shader = preload("res://shaders/haze.gdshader")
	_view = SubViewport.new()
	_view.name = "Haze"
	_view.add_to_group(Eye.PICTURES)
	_view.size = Vector2i(72 * 4, 40) # (haze.gdshaderinc HAZE_W, HAZE_H)
	_view.disable_3d = true
	_view.use_hdr_2d = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var r := ColorRect.new()
	r.size = _view.size
	r.material = m
	_view.add_child(r)
	add_child(_view)
	RenderingServer.global_shader_parameter_set("g_air", _view.get_texture())
	visibility_changed.connect(_shown)
	_shown()
	RenderingServer.frame_pre_draw.connect(_look)
	_airy(world)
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

var _clouds := -1
func _smoke(eye: Vector3) -> void:
	if blobs.is_empty() and _clouds == 0:
		return
	var l := blobs.filter(func(b: Blob) -> bool: return b.d > 0.002)
	if l.size() > 8:
		l.sort_custom(func(a: Blob, b: Blob) -> bool: return a.p.distance_squared_to(eye) < b.p.distance_squared_to(eye))
		l.resize(8)
	if l.size() != _clouds:
		_clouds = l.size()
		m.set_shader_parameter("cloud_count", _clouds)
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
		_smoke(c.global_position)
	_n += 1
	if _n % 3 == 0:
		_tick()

var _told: Array[Vector4] = []
func _tick() -> void:
	for h in lamps.heads:
		_at[h.i].w = h.light.light_energy / h.energy if h.light.visible else 0.0
	if _at != _told:
		_told = _at.duplicate()
		m.set_shader_parameter("lamp_at", _told)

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
