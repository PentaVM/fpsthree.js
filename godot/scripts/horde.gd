class_name Horde
extends Node3D
## The dead as a crowd: up to forty and more on their feet at once. Each is one mesh and a line of numbers
## (shaders/crowd.gdshader does the bones); how he goes, reaches and falls was captured from people and is read
## frame by frame, so that his feet stay where they step. What is done to him is done to him alone: where he was
## hit, what he has lost, how he fell.

const NAMES := ["docker", "clerk", "shirt", "jacket", "fat", "girl", "office"]
const FPS := 1.0 / 0.03
const ROWS := 96
const COLS := 100 # texels a line: twelve of what he does, and his bones
const OWN := 12
const BONES := 29
enum {HIP, SP1, SP2, CHEST, NECK, HEAD, JAW, CLAV_L, ARM_L, FORE_L, HAND_L, FING_L, TIP_L, THUMB_L, CLAV_R, ARM_R, FORE_R, HAND_R, FING_R, TIP_R, THUMB_R, THIGH_L, CALF_L, FOOT_L, TOE_L, THIGH_R, CALF_R, FOOT_R, TOE_R}
const PARENT := [-1, 0, 1, 2, 3, 4, 5, 3, 7, 8, 9, 10, 11, 10, 3, 14, 15, 16, 17, 18, 17, 0, 21, 22, 23, 0, 25, 26, 27]
const OVER := {3: 2, 5: 4, 7: 6, 9: 8, 10: 1} # (the hand goes with the forearm)

## What of him a round may meet: [zone, bone, from, to (their rest places; Vector3 or a bone), radius, side, cut]
class Cap:
	var zone := ""
	var bone := 0
	var a: Vector3
	var b: Vector3
	var r := 0.1
	var side := 0.0
	var cut := 0

class Kind:
	var body: CrowdBody
	var mats: Array[ShaderMaterial] = []
	var shades: Array[ShaderMaterial] = [] # (of their shadows, where they are apart: dress)
	var caps: Array[Cap] = []
	var data: PackedByteArray
	var wide := 0

static var I: Horde
static var kinds := {}
static var _on := false
static var _skins: TextureLayered
static var _reliefs: TextureLayered
var _img: Image
var _tex: ImageTexture
var _buf := PackedFloat32Array()
var _rows: Array = [] # who has each line
var _dirty := true

func _ready() -> void:
	I = self
	_buf.resize(ROWS * COLS * 4)
	_rows.resize(ROWS)
	_img = Image.create_empty(COLS, ROWS, false, Image.FORMAT_RGBAF)
	_tex = ImageTexture.create_from_image(_img)
	if _on != OwnLight.on: # (another kind of place: they are lit another way)
		_on = OwnLight.on
		kinds.clear()
	for k: Kind in kinds.values():
		for m in k.mats + k.shades:
			m.set_shader_parameter("live", _tex)

static func has(name: String) -> bool:
	return ResourceLoader.exists("res://crowd/%s.res" % name)

func kind(name: String) -> Kind:
	if kinds.has(name):
		return kinds[name]
	if _skins == null:
		_skins = Strips.layers("res://crowd/albedo.webp")
		_reliefs = Strips.layers("res://crowd/normal.webp")
	var k := Kind.new()
	k.body = load("res://crowd/%s.res" % name)
	k.data = k.body.poses.get_data()
	k.wide = k.body.poses.get_width() * 8
	var poses := ImageTexture.create_from_image(k.body.poses)
	var R := k.body.rest
	for s in k.body.mesh.get_surface_count():
		var m := ShaderMaterial.new()
		m.shader = OwnLight.lit(load("res://shaders/crowd_hair.gdshader") if k.body.mesh.surface_get_name(s) == "hair" else load("res://shaders/crowd.gdshader"))
		m.set_shader_parameter("poses", poses)
		m.set_shader_parameter("live", _tex)
		m.set_shader_parameter("skins", _skins)
		m.set_shader_parameter("reliefs", _reliefs)
		m.set_shader_parameter("waist", R[SP1])
		m.set_shader_parameter("neck", R[NECK])
		var c := PackedVector4Array()
		c.resize(12)
		for q: Array in k.body.cuts:
			c[q[3]] = Vector4(q[0].x, q[0].y, q[0].z, q[2])
		m.set_shader_parameter("cuts", c)
		k.mats.append(m)
		if OwnLight.on:
			var d := m.duplicate() as ShaderMaterial
			d.shader = load("res://shaders/crowd_hair_shade.gdshader" if k.body.mesh.surface_get_name(s) == "hair" else "res://shaders/crowd_shade.gdshader")
			k.shades.append(d)
	var fat := 1.35 if name == "fat" else 1.0
	var up := k.body.tall
	_cap(k, "head", HEAD, R[HEAD] + Vector3(0, 0.055, 0.02), R[HEAD] + Vector3(0, maxf(up - R[HEAD].y - 0.105, 0.07), 0.015), 0.098, 0.0, 1)
	_cap(k, "neck", NECK, R[NECK], R[HEAD], 0.062, 0.0, 1)
	_cap(k, "chest", CHEST, R[CHEST] + Vector3(-0.07, 0.03, 0), R[CHEST] + Vector3(0.07, 0.03, 0), 0.145 * fat, 0.0)
	_cap(k, "belly", SP2, R[SP1] + Vector3(-0.05, 0.02, 0), R[SP1] + Vector3(0.05, 0.02, 0), 0.14 * fat, 0.0)
	_cap(k, "pelvis", HIP, R[HIP] + Vector3(-0.07, -0.02, 0), R[HIP] + Vector3(0.07, -0.02, 0), 0.135 * fat, 0.0)
	for s in 2:
		var o: int = [CLAV_L, CLAV_R][s]
		var l: int = [THIGH_L, THIGH_R][s]
		var sd: float = [1.0, -1.0][s]
		_cap(k, "arm", o + 1, R[o + 1], R[o + 2], 0.052, sd, 2 + s * 2)
		_cap(k, "forearm", o + 2, R[o + 2], R[o + 3], 0.042, sd, 2 + s * 2)
		_cap(k, "hand", o + 3, R[o + 3], R[o + 5], 0.036, sd, 3 + s * 2)
		_cap(k, "thigh", l, R[l] + Vector3(0, -0.05, 0), R[l + 1], 0.082 * fat, sd, 6 + s * 2)
		_cap(k, "shin", l + 1, R[l + 1], R[l + 2], 0.056, sd, 6 + s * 2)
		_cap(k, "foot", l + 2, R[l + 2] + Vector3(0, -0.03, 0), R[l + 3], 0.045, sd, 7 + s * 2)
	kinds[name] = k
	return k

## What one of them wears, and the line that says what he does. Where things light themselves his shadow is another mesh
## of the same, that casts it and is not seen.
static func dress(mi: MeshInstance3D, k: Kind, row: int) -> void:
	mi.mesh = k.body.mesh
	for i in k.mats.size():
		mi.set_surface_override_material(i, k.mats[i])
	mi.set_instance_shader_parameter("row", row)
	if k.shades.is_empty():
		return
	OwnLight.mine(mi)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var s := mi.get_node_or_null("Shade") as MeshInstance3D
	if s == null:
		s = MeshInstance3D.new()
		s.name = "Shade"
		s.layers = mi.layers
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		s.custom_aabb = mi.custom_aabb
		mi.add_child(s)
	s.mesh = k.body.mesh
	for i in k.shades.size():
		s.set_surface_override_material(i, k.shades[i])
	s.set_instance_shader_parameter("row", row)

static func room(mi: MeshInstance3D, box: AABB) -> void:
	mi.custom_aabb = box
	if mi.has_node("Shade"):
		(mi.get_node("Shade") as MeshInstance3D).custom_aabb = box

func _cap(k: Kind, zone: String, bone: int, a: Vector3, b: Vector3, r: float, side: float, cut := 0) -> void:
	var c := Cap.new()
	c.zone = zone
	c.bone = bone
	c.a = a
	c.b = b
	c.r = r
	c.side = side
	c.cut = cut
	k.caps.append(c)

# ------------------------------------------------------------------- the lines
func take(who: Object) -> int:
	for i in ROWS:
		if _rows[i] == null:
			_rows[i] = who
			return i
	return -1

func give_back(row: int) -> void:
	if row >= 0:
		_rows[row] = null

func put(row: int, at: int, a: float, b: float, c: float, d: float) -> void:
	var i := (row * COLS + at) * 4
	_buf[i] = a
	_buf[i + 1] = b
	_buf[i + 2] = c
	_buf[i + 3] = d
	_dirty = true

func put_bone(row: int, bone: int, x: Transform3D) -> void:
	var i := (row * COLS + OWN + bone * 3) * 4
	var b := x.basis
	var o := x.origin
	_buf[i] = b.x.x
	_buf[i + 1] = b.y.x
	_buf[i + 2] = b.z.x
	_buf[i + 3] = o.x
	_buf[i + 4] = b.x.y
	_buf[i + 5] = b.y.y
	_buf[i + 6] = b.z.y
	_buf[i + 7] = o.y
	_buf[i + 8] = b.x.z
	_buf[i + 9] = b.y.z
	_buf[i + 10] = b.z.z
	_buf[i + 11] = o.z
	_dirty = true

func _process(_dt: float) -> void:
	if _dirty:
		_dirty = false
		_img.set_data(COLS, ROWS, false, Image.FORMAT_RGBAF, _buf.to_byte_array())
		_tex.update(_img)

# ------------------------------------------------------------------- a bone at a moment of a movement
static func _row3(k: Kind, bone: int, line: float) -> Array:
	var a := int(line)
	var f := line - a
	var o := a * k.wide + bone * 24
	var d := k.data
	var r := []
	for i in 3:
		var p := o + i * 8
		var v := Vector4(d.decode_half(p), d.decode_half(p + 2), d.decode_half(p + 4), d.decode_half(p + 6))
		if f > 0.01 and p + k.wide < d.size():
			p += k.wide
			v = v.lerp(Vector4(d.decode_half(p), d.decode_half(p + 2), d.decode_half(p + 4), d.decode_half(p + 6)), f)
		r.append(v)
	return r

static func pose(k: Kind, bone: int, a: float, b := 0.0, mix := 0.0) -> Transform3D:
	var r := _row3(k, bone, a)
	if mix > 0.01:
		var s := _row3(k, bone, b)
		for i in 3:
			r[i] = (r[i] as Vector4).lerp(s[i], mix)
	var x: Vector4 = r[0]
	var y: Vector4 = r[1]
	var z: Vector4 = r[2]
	return Transform3D(Basis(Vector3(x.x, y.x, z.x), Vector3(x.y, y.y, z.y), Vector3(x.z, y.z, z.z)), Vector3(x.w, y.w, z.w))
