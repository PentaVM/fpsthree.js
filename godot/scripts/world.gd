extends Node3D
## The container yard, built at load from what tools/export-world.cjs took
## out of the web game: every static mesh, the container instances with
## their paint and lettering data, the lights, the collision boxes. The
## yard's own shaders (shaders/) paint it the way the web version did.

const DIR := "res://world/"

var data: Dictionary
var bin: PackedByteArray
var textures := {}
var ground_mat: ShaderMaterial
var colliders: Array = []   # [{x0,x1,z0,z1,h,y0}]
var solids: Array = []      # low obstacles with their heights
var spawn := {"pos": Vector3(40, 0, -4.6), "yaw": 1.57}
var lamp_list: Array = []   # mast and crane floods, for halos and the ground
var mobile := false
var portable := false # baking (tools/bake_world.gd): compressed meshes and textures, kept in world.scn
var compress_meshes := true
var LIGHT_DIV := 1500.0
var VFOG := 1.0

const SH_STEEL := preload("res://shaders/steel.gdshader")
const SH_GLASS := preload("res://shaders/glass.gdshader")
const SH_SEA := preload("res://shaders/sea.gdshader")
const SH_GROUND := preload("res://shaders/ground.gdshader")
const SH_BOX_D := preload("res://shaders/container_detailed.gdshader")
const SH_BOX_S := preload("res://shaders/container_flat.gdshader")
const SH_BOX_R := preload("res://shaders/container_reefer.gdshader")
const SH_HALO := preload("res://shaders/halo.gdshader")


func build(is_mobile: bool) -> void:
	mobile = is_mobile
	data = JSON.parse_string(FileAccess.get_file_as_string(DIR + "world.json"))
	bin = FileAccess.get_file_as_bytes(DIR + "world.bin")
	var geos := {}
	for g in data.geos:
		geos[g.id] = g
	var mesh_cache := {}
	for m in data.meshes:
		var mat_desc: Dictionary = m.mats[0]
		var mat := material_for(mat_desc)
		if mat == null:
			continue
		var key: String = m.geo
		var am: ArrayMesh = mesh_cache.get(key)
		if am == null:
			am = make_mesh(geos[key])
			mesh_cache[key] = am
		var xf := mat4(m.matrix)
		if m.has("inst"):
			add_child(make_multimesh(am, m, mat, xf))
		else:
			var mi := MeshInstance3D.new()
			mi.mesh = am
			mi.material_override = mat
			mi.transform = xf
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if m.cast else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if mat_desc.key == "tt-ground":
				mi.layers = 2  # not in the wet ground's own mirror
			if mat_desc.key == "tt-sea":
				mi.layers = 2
			add_child(mi)
	build_colliders()
	build_lights()
	var s = data.spawn
	spawn = {"pos": Vector3(s.pos[0], s.pos[1], s.pos[2]), "yaw": float(s.yaw)}
	solids = data.solids
	data = {}
	bin = PackedByteArray()


# --------------------------------------------------------------- geometry

func f32(ref: Array) -> PackedFloat32Array:
	var off := int(ref[0])
	return bin.slice(off, off + int(ref[1]) * 4).to_float32_array()


func bytes_of(ref: Array) -> PackedByteArray:
	var off := int(ref[0])
	return bin.slice(off, off + int(ref[1]) * 4)


func make_mesh(g: Dictionary) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	var a: Dictionary = g.attrs
	arr[Mesh.ARRAY_VERTEX] = bytes_of(a.position.data).to_vector3_array()
	if a.has("normal"):
		arr[Mesh.ARRAY_NORMAL] = bytes_of(a.normal.data).to_vector3_array()
	if a.has("uv"):
		arr[Mesh.ARRAY_TEX_UV] = bytes_of(a.uv.data).to_vector2_array()
	if a.has("color") and int(a.color.size) == 4:
		arr[Mesh.ARRAY_COLOR] = bytes_of(a.color.data).to_color_array()
	var flags := 0
	if a.has("aPart"):
		arr[Mesh.ARRAY_CUSTOM0] = f32(a.aPart.data)
		flags |= Mesh.ARRAY_CUSTOM_R_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	if g.has("index"):
		var off := int(g.index[0])
		arr[Mesh.ARRAY_INDEX] = bin.slice(off, off + int(g.index[1]) * 4).to_int32_array()
	if portable and compress_meshes and arr[Mesh.ARRAY_NORMAL] != null:
		flags |= Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
	return am


func mat4(m: Array) -> Transform3D:
	# three.js column-major 4x4
	return Transform3D(Basis(Vector3(m[0], m[1], m[2]), Vector3(m[4], m[5], m[6]), Vector3(m[8], m[9], m[10])), Vector3(m[12], m[13], m[14]))


func make_multimesh(am: ArrayMesh, m: Dictionary, mat: Material, xf: Transform3D) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = m.has("icolor")
	mm.use_custom_data = m.has("iattrs") and m.iattrs.has("aInfo")
	mm.mesh = am
	var n := int(m.count)
	mm.instance_count = n
	var mats := f32(m.inst)
	var cols := f32(m.icolor) if mm.use_colors else PackedFloat32Array()
	var info := f32(m.iattrs.aInfo.data) if mm.use_custom_data else PackedFloat32Array()
	for i in n:
		var o := i * 16
		var t := Transform3D(Basis(Vector3(mats[o], mats[o + 1], mats[o + 2]), Vector3(mats[o + 4], mats[o + 5], mats[o + 6]), Vector3(mats[o + 8], mats[o + 9], mats[o + 10])), Vector3(mats[o + 12], mats[o + 13], mats[o + 14]))
		mm.set_instance_transform(i, t)
		if mm.use_colors:
			mm.set_instance_color(i, Color(cols[i * 3], cols[i * 3 + 1], cols[i * 3 + 2]))
		if mm.use_custom_data:
			mm.set_instance_custom_data(i, Color(info[i * 4], info[i * 4 + 1], info[i * 4 + 2], info[i * 4 + 3]))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.transform = xf
	return mmi


# --------------------------------------------------------------- materials

func tex(id, srgb := true, mips := true) -> Texture2D:
	if id == null:
		return null
	var k := "%s_%s" % [id, srgb]
	if textures.has(k):
		return textures[k]
	var file := ""
	for t in data.textures:
		if t.id == id:
			file = t.file if t.file != null else ""
	if file == "":
		return null
	var img := Image.new()
	img.load_png_from_buffer(FileAccess.get_file_as_bytes(DIR + file))
	if mips:
		img.generate_mipmaps()
	var it: Texture2D
	if portable:
		var pt := PortableCompressedTexture2D.new()
		pt.keep_compressed_buffer = true
		# the big ones (the ground's fields and grain, the steel's map) lossy WebP: they are
		# noise and weather, and lossless they are most of the package
		var big := img.get_width() >= 1024
		pt.create_from_image(img, PortableCompressedTexture2D.COMPRESSION_MODE_LOSSY if big else PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS, false, 0.9)
		it = pt
	else:
		it = ImageTexture.create_from_image(img)
	textures[k] = it
	return it


func patch_tex(key: String, uniform: String, srgb := false) -> Texture2D:
	var p = data.patches.get(key)
	if p == null or not p.uniforms.has(uniform):
		return null
	return tex(p.uniforms[uniform].tex, srgb)


func srgb3(c) -> Color:
	if c == null:
		return Color.WHITE
	return Color(c[0], c[1], c[2]).linear_to_srgb()


func material_for(d: Dictionary) -> Material:
	var key: String = d.key
	match key:
		"tt-steel":
			var m := ShaderMaterial.new()
			m.shader = SH_STEEL
			m.set_shader_parameter("color", srgb3(d.color))
			m.set_shader_parameter("rough", d.rough)
			m.set_shader_parameter("metal", d.metal)
			if d.map != null:
				m.set_shader_parameter("has_map", true)
				m.set_shader_parameter("map", tex(d.map))
			return m
		"tt-box-d", "tt-box-s", "tt-box-sr":
			var m := ShaderMaterial.new()
			m.shader = SH_BOX_D if key == "tt-box-d" else (SH_BOX_R if key == "tt-box-sr" else SH_BOX_S)
			m.set_shader_parameter("atlas", patch_tex(key, "tAtlas", true))
			return m
		"tt-sea":
			var m := ShaderMaterial.new()
			m.shader = SH_SEA
			return m
		"tt-ground":
			if OS.get_cmdline_user_args().has("--plainground"):
				var pg := StandardMaterial3D.new()
				pg.albedo_color = Color(0.2, 0.2, 0.2)
				pg.roughness = 0.2
				return pg
			var m := ShaderMaterial.new()
			m.shader = SH_GROUND
			m.set_shader_parameter("fields", patch_tex(key, "tFields"))
			m.set_shader_parameter("grain_tex", patch_tex(key, "tGrain"))
			m.set_shader_parameter("labels", patch_tex(key, "tLabels"))
			ground_mat = m
			return m
		"tt-plain", "tt-actor-glb", "tt-decal", "tt-cards1":
			var m := StandardMaterial3D.new()
			m.albedo_color = srgb3(d.color)
			m.roughness = d.rough if d.rough != null else 0.6
			m.metallic = d.metal if d.metal != null else 0.0
			if d.vertexColors:
				m.vertex_color_use_as_albedo = true
			if d.map != null:
				m.albedo_texture = tex(d.map)
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			return m
	if d.type == "ShaderMaterial" and d.has("uniforms") and d.uniforms.has("uColor"):
		var m := ShaderMaterial.new()
		m.shader = SH_GLASS
		var c = d.uniforms.uColor
		m.set_shader_parameter("color", Color(c[0], c[1], c[2]))
		m.set_shader_parameter("gain", 1.0)
		return m
	return null  # the sky dome and the light shafts: Godot draws its own


# --------------------------------------------------------------- collision

func build_colliders() -> void:
	var body := StaticBody3D.new()
	body.name = "Static"
	add_child(body)
	for c in data.solids:
		var h := float(c.h) - float(c.y0)
		if h <= 0.0:
			continue
		colliders.append(c)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(float(c.hx) * 2.0, h, float(c.hz) * 2.0)
		cs.shape = bs
		cs.position = Vector3(float(c.cx), float(c.y0) + h / 2.0, float(c.cz))
		cs.rotation.y = float(c.ry)
		body.add_child(cs)
	# the ground
	var g := CollisionShape3D.new()
	var gs := WorldBoundaryShape3D.new()
	g.shape = gs
	body.add_child(g)


# --------------------------------------------------------------- lights

func build_lights() -> void:
	lamp_list = data.list
	var cookie := patch_tex("tt-steel", "tMastCookie")
	var i := 0
	for l in data.list:
		var s := SpotLight3D.new()
		var pos := Vector3(l.pos[0], l.pos[1], l.pos[2])
		var aim := Vector3(l.aim[0], l.aim[1], l.aim[2])
		var col := Color(l.color[0], l.color[1], l.color[2])
		s.light_color = col.linear_to_srgb()
		# three.js candela over d^2 -> Godot energy, by eye against the web frames
		s.light_energy = float(l.cd) / LIGHT_DIV
		s.spot_angle = rad_to_deg(float(l.angle)) * 0.92
		s.spot_angle_attenuation = 0.6
		s.spot_range = 90.0
		s.spot_attenuation = 2.0
		s.light_volumetric_fog_energy = VFOG
		s.shadow_enabled = not mobile or l.kind == "led"
		s.shadow_bias = 0.06
		s.shadow_normal_bias = 1.5
		s.distance_fade_enabled = false
		if cookie and l.kind != "halide":
			s.light_projector = cookie
		add_child(s)
		s.look_at_from_position(pos, aim + Vector3(0.001, 0, 0.001), Vector3.FORWARD)
		# the lamp head's halo: seen from anywhere in the yard, and in the mirror
		var h := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(2, 2)
		h.mesh = q
		var hm := ShaderMaterial.new()
		hm.shader = SH_HALO
		hm.set_shader_parameter("color", col)
		hm.set_shader_parameter("gain", 6.0 if l.kind != "halide" else 4.0)
		hm.set_shader_parameter("size", 1.2)
		hm.set_shader_parameter("min_px", 5.0)
		h.material_override = hm
		h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		h.position = pos + Vector3(0, -0.3, 0)
		h.extra_cull_margin = 4.0
		add_child(h)
		i += 1
	# a dim warm fill, like the city glow under the cloud deck
	for l in data.lights:
		if l.type == "PointLight" and float(l.intensity) > 1.0 and float(l.distance) < 15.0:
			var o := OmniLight3D.new()
			o.position = Vector3(l.pos[0], l.pos[1], l.pos[2])
			o.light_color = Color(l.color[0], l.color[1], l.color[2]).linear_to_srgb()
			o.light_energy = float(l.intensity) / 60.0
			o.omni_range = float(l.distance)
			add_child(o)


# --------------------------------------------------------------- baked

## world.scn: the yard as tools/bake_world.gd left it. What the game reads off
## the builder comes back from the node's metadata; on a phone only the white
## floods keep their shadows.
func adopt_baked(is_mobile: bool) -> void:
	mobile = is_mobile
	spawn = get_meta("spawn")
	solids = get_meta("solids")
	lamp_list = get_meta("lamp_list")
	ground_mat = get_meta("ground_mat")
	var i := 0
	for c in get_children():
		if c is SpotLight3D:
			c.shadow_enabled = not mobile or lamp_list[i].kind == "led"
			i += 1
