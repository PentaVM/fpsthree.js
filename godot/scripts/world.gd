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
var loose: Array = []       # [kind, Transform3D, colour]: what lies about, for props.gd
var lamp_list: Array = []   # mast and crane floods, for halos and the ground
var portable := false # baking (tools/bake_world.gd): compressed meshes and textures, kept in world.scn
var compress_meshes := true
const LIGHT_DIV := 60.0 # the web's candela to this yard's energy

const SH_STEEL := preload("res://shaders/steel.gdshader")
const SH_GLASS := preload("res://shaders/glass.gdshader")
const SH_SEA := preload("res://shaders/sea.gdshader")
const SH_GROUND := preload("res://shaders/ground.gdshader")
const SH_BOX_D := preload("res://shaders/container_detailed.gdshader")
const SH_BOX_S := preload("res://shaders/container_flat.gdshader")
const SH_BOX_R := preload("res://shaders/container_reefer.gdshader")
const SH_HALO := preload("res://shaders/halo.gdshader")


func build() -> void:
	data = JSON.parse_string(FileAccess.get_file_as_string(DIR + "world.json"))
	bin = FileAccess.get_file_as_bytes(DIR + "world.bin")
	var geos := {}
	for g in data.geos:
		geos[g.id] = g
	_find_loose()
	var mesh_cache := {}
	for m in data.meshes:
		var mat_desc: Dictionary = m.mats[0]
		var mat := material_for(mat_desc)
		if mat == null:
			continue
		var key: String = m.geo
		var am: ArrayMesh = mesh_cache.get(key)
		if am == null:
			am = make_mesh(geos[key], mat4(m.matrix), not m.has("inst") and mat_desc.key not in ["tt-ground", "tt-sea"])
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
	_set_loose()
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


# ---- what lies loose among the yard's furniture (furniture.js): cut out of the still meshes
var _bits: Array = [] # {kind, box: AABB in the world, pts: what was cut out of it}

func _find_loose() -> void:
	var keep := []
	for s in data.solids:
		var kind: String = {"cone": "cone", "fallen cone": "fallen", "loose drum": "drum", "leaning pallet": "leaning"}.get(s.name, "")
		if kind == "":
			keep.append(s)
			continue
		var r := maxf(float(s.hx), float(s.hz)) * (1.42 if kind == "cone" else 1.0) + 0.012
		var half := Vector2(r, r) if kind == "cone" else Vector2(float(s.hx) + 0.012, float(s.hz) + 0.012)
		_bits.append({"kind": kind, "at": Vector3(float(s.cx), 0, float(s.cz)), "ry": float(s.ry),
			"box": AABB(Vector3(float(s.cx) - half.x, -0.02, float(s.cz) - half.y), Vector3(half.x * 2, float(s.h) + 0.04, half.y * 2)), "pts": PackedVector3Array()})
	data.solids = keep
	_bits.append({"kind": "pallet", "box": AABB(Vector3(-51.6 - 0.74, -0.02, -32.2 - 0.66), Vector3(1.48, 0.19, 1.32)), "pts": PackedVector3Array()})
	_bits.append({"kind": "chock", "box": AABB(Vector3(37.9 - 0.45, -0.02, -34.35 - 0.45), Vector3(0.9, 0.26, 0.9)), "pts": PackedVector3Array()})

## The triangles of a mesh without those that lie whole in one of the boxes.
func _cut(idx: PackedInt32Array, v: PackedVector3Array, xf: Transform3D) -> PackedInt32Array:
	var tag := PackedByteArray() # which box each vertex is in, +1
	tag.resize(v.size())
	var some := false
	var all := AABB(xf * v[0], Vector3.ZERO)
	for p in v:
		all = all.expand(xf * p)
	for k in _bits.size():
		var box: AABB = _bits[k].box
		if not all.intersects(box):
			continue
		for i in v.size():
			if box.has_point(xf * v[i]):
				tag[i] = k + 1
				some = true
	if not some:
		return idx
	var out := PackedInt32Array()
	for i in range(0, idx.size(), 3):
		var t := tag[idx[i]]
		if t > 0 and tag[idx[i + 1]] == t and tag[idx[i + 2]] == t:
			for j in 3:
				_bits[t - 1].pts.append(xf * v[idx[i + j]])
		else:
			for j in 3:
				out.append(idx[i + j])
	return out

func _set_loose() -> void:
	for b in _bits:
		var pts: PackedVector3Array = b.pts
		if pts.is_empty():
			push_warning("nothing loose found: %s %s" % [b.kind, b.box])
			continue
		var clear := Vector3(0, 0.004, 0)
		match b.kind:
			"cone":
				loose.append(["cone", Transform3D(Basis(Vector3.UP, b.ry), b.at + Vector3(0, 0.2, 0) + clear), Color.TRANSPARENT])
			"fallen": # its foot's edge and its tip on the ground: which way it points, from its points
				var foot := Vector3.ZERO
				var n := 0
				for p in pts:
					if p.y > 0.36:
						foot += p
						n += 1
				foot = Vector3(foot.x / n, 0, foot.z / n)
				var tip := foot
				for p in pts:
					if Vector2(p.x - foot.x, p.z - foot.z).length() > Vector2(tip.x - foot.x, tip.z - foot.z).length():
						tip = p
				var d := Vector3(tip.x - foot.x, 0, tip.z - foot.z).normalized()
				var lean := atan2(0.17, 0.75)
				var up := d * cos(lean) + Vector3.DOWN * sin(lean)
				var side := d.cross(Vector3.UP).normalized()
				var bs := Basis(side, up, side.cross(up))
				loose.append(["cone", Transform3D(bs, Vector3(foot.x, 0.2 * cos(lean), foot.z) + up * 0.2 + clear), Color.TRANSPARENT])
			"drum":
				loose.append(["drum", Transform3D(Basis(Vector3.UP, 0.1) * Basis(Vector3.BACK, PI / 2), Vector3(-48.5 - 0.44 * cos(0.1), 0.3, -34.68 + 0.44 * sin(0.1)) + clear), Color(0.54, 0.137, 0.094)])
			"leaning":
				var bs := Basis(Vector3.UP, 0.04) * Basis(Vector3.RIGHT, -1.29)
				loose.append(["pallet", Transform3D(bs, Vector3(32.9, 0.384, -34.115) + bs * Vector3(0, 0.072, 0) + clear), Color.TRANSPARENT])
			"pallet":
				loose.append(["pallet", Transform3D(Basis(Vector3.UP, 0.5), Vector3(-51.6, 0.072, -32.2) + clear), Color.TRANSPARENT])
			"chock":
				var bs := Basis(Vector3.UP, 2.3) * Basis(Vector3.RIGHT, PI / 2)
				loose.append(["chock", Transform3D(bs, Vector3(37.9, 0.1, -34.35) + bs * Vector3(0.24, 0.09, 0) + clear), Color.TRANSPARENT])
	_bits.clear()

func make_mesh(g: Dictionary, xf := Transform3D.IDENTITY, cut := false) -> ArrayMesh:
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
	if cut:
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx = arr[Mesh.ARRAY_INDEX]
		if idx == null:
			idx = PackedInt32Array(range(v.size()))
		arr[Mesh.ARRAY_INDEX] = _cut(idx, v, xf)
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
		# lossless: every texture exactly as the web game made it
		pt.create_from_image(img, PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS)
		it = pt
	else:
		it = ImageTexture.create_from_image(img)
	textures[k] = it
	return it


func tex_image(id: String) -> Image:
	var img := Image.new()
	for t in data.textures:
		if t.id == id:
			img.load_png_from_buffer(FileAccess.get_file_as_bytes(DIR + t.file))
	return img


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
		m.set_shader_parameter("color", Vector3(c[0], c[1], c[2]))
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
	# (what the storm's air needs: the heads' pattern and each flood's shadow ceilings, raw)
	var air := []
	for k in ["tMastCookie", "tCeil0", "tCeil1", "tCeil2"]:
		air.append(ImageTexture.create_from_image(tex_image(data.patches["tt-steel"].uniforms[k].tex)))
	set_meta("air", air)
	var i := 0
	for l in data.list:
		var s := SpotLight3D.new()
		var pos := Vector3(l.pos[0], l.pos[1], l.pos[2])
		var aim := Vector3(l.aim[0], l.aim[1], l.aim[2])
		var col := Color(l.color[0], l.color[1], l.color[2])
		s.light_color = col.linear_to_srgb()
		# three.js candela over d^2 -> Godot energy, by eye against the web frames
		s.light_energy = float(l.cd) / LIGHT_DIV
		s.spot_angle = rad_to_deg(float(l.angle))
		s.spot_angle_attenuation = 0.9
		s.spot_range = 90.0
		s.spot_attenuation = 2.0
		s.light_volumetric_fog_energy = 0.0 # (the air knows the floods itself: air.gd)
		s.shadow_enabled = true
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
		hm.set_shader_parameter("color", Vector3(col.r, col.g, col.b))
		hm.set_shader_parameter("cd", float(l.cd) * PI / LIGHT_DIV)
		hm.set_shader_parameter("mast", l.kind != "halide")
		if cookie:
			hm.set_shader_parameter("cookie", cookie)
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
## the builder comes back from the node's metadata.
func adopt_baked() -> void:
	spawn = get_meta("spawn")
	solids = get_meta("solids")
	loose = get_meta("loose")
	lamp_list = get_meta("lamp_list")
	ground_mat = get_meta("ground_mat")

const QUAY := -70.0

## What moves is taken out of the still yard (props.gd and doors.gd put it back alive), and
## the yard's solid body is made again with what a round needs to know of each piece.
func prepare() -> void:
	for c in get_children():
		if c is MeshInstance3D and c.position.y > 0.1 and c.position.y < 0.6:
			for s in Props.SPOTS:
				if absf(c.position.x - float(s[1])) < 0.02 and absf(c.position.z - float(s[2])) < 0.02:
					c.queue_free()
		elif c is OmniLight3D:
			c.queue_free() # (the lamp in the open container: it hangs and swings, doors.gd)
		elif c is StaticBody3D:
			remove_child(c)
			c.free()
	var keep := []
	for s in solids:
		var leaf := false
		for a in Doors.AT:
			var dx: float = s.cx - (a.x - Doors.L / 2)
			if s.y0 == 0 and absf(float(s.cz) - a.z) < 1.4 and dx > -0.7 and dx < 0.06 and float(s.hx) < 0.7 and float(s.hz) < 1.3:
				leaf = true
		if not leaf:
			keep.append(s)
	solids = keep
	var body := StaticBody3D.new()
	body.name = "Static"
	body.collision_layer = Phys.WORLD
	body.collision_mask = 0
	body.set_meta("yard", true)
	var pm := PhysicsMaterial.new()
	pm.friction = 0.7
	pm.bounce = 0.1
	body.physics_material_override = pm
	add_child(body)
	for s in solids:
		var h := float(s.h) - float(s.y0)
		if h > 0.0:
			_solid(body, Vector3(float(s.hx) * 2.0, h, float(s.hz) * 2.0), Vector3(float(s.cx), float(s.y0) + h / 2.0, float(s.cz)), float(s.ry), s.get("pen", false))
	for a in Doors.AT: # the open containers' roofs
		_solid(body, Vector3(Doors.L, 0.06, Doors.W), a + Vector3(0, Doors.H - 0.03, 0), 0.0, true)
	# the ground ends at the quay: past it is the sea
	_solid(body, Vector3(800, 4, 400), Vector3(0, -2, QUAY + 200), 0.0, false)
	var lim := StaticBody3D.new()
	lim.name = "Limit"
	lim.collision_layer = Phys.LIMIT
	lim.collision_mask = 0
	add_child(lim)
	for w in [[Vector3(1, 12, 160), Vector3(-190.5, 6, 0)], [Vector3(1, 12, 160), Vector3(190.5, 6, 0)], [Vector3(400, 12, 1), Vector3(0, 6, -69.4)], [Vector3(400, 12, 1), Vector3(0, 6, 70.5)]]:
		_solid(lim, w[0], w[1], 0.0, false)

func _solid(body: StaticBody3D, size: Vector3, at: Vector3, ry: float, pen: bool) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = at
	cs.rotation.y = ry
	if pen:
		cs.set_meta("pen", true)
	body.add_child(cs)

const COVER := Rect2(-128, -71, 256, 128) # what the rain map covers
const COVER_PX := 0.125 # metres a pixel

## How high the first thing the rain meets stands, all over the yard, for the rain's shaders:
## (height in metres) of the highest solid at each spot.
func cover_map() -> ImageTexture:
	var img := Image.create(int(COVER.size.x / COVER_PX), int(COVER.size.y / COVER_PX), false, Image.FORMAT_RH)
	var list := solids.duplicate()
	for a in Doors.AT:
		list.append({"cx": a.x, "cz": a.z, "hx": Doors.L / 2, "hz": Doors.W / 2, "h": Doors.H, "ry": 0.0})
	list.sort_custom(func(a, b): return a.h < b.h)
	for s in list:
		if float(s.h) < 0.25:
			continue
		var c := absf(cos(float(s.ry)))
		var n := absf(sin(float(s.ry)))
		var ex: float = c * s.hx + n * s.hz
		var ez: float = n * s.hx + c * s.hz
		if n > 0.1 and c > 0.1: # (a turned one: the square that fits inside it)
			ex *= 0.7
			ez *= 0.7
		var r := Rect2i(Rect2((float(s.cx) - ex - COVER.position.x) / COVER_PX, (float(s.cz) - ez - COVER.position.y) / COVER_PX, 2.0 * ex / COVER_PX, 2.0 * ez / COVER_PX))
		img.fill_rect(r.intersection(Rect2i(0, 0, img.get_width(), img.get_height())), Color(float(s.h), 0, 0))
	return ImageTexture.create_from_image(img)

## Where the stacks shed their water: the corners of the top boxes that hang over open ground.
func spouts() -> Array:
	var out := []
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for s in solids:
		if not s.get("pen", false) or float(s.hx) < 6.0 or float(s.h) < 2.0:
			continue
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var x: float = float(s.cx) + sx * 6.10
				var z: float = float(s.cz) + sz * 1.22
				var open := true
				for o in solids:
					if o != s and float(o.h) > float(s.h) - 0.5 and absf(x + sx * 0.3 - float(o.cx)) < float(o.hx) and absf(z + sz * 0.3 - float(o.cz)) < float(o.hz):
						open = false
						break
				if open and rng.randf() < 0.7:
					out.append(Vector4(x, float(s.h), z, rng.randf()))
	return out
