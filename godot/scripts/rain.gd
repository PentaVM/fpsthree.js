class_name Rain
extends Node3D
## The rain: in the air a fine deck about the lens and a wide one out to the end of its reach, the
## crowns where it lands on the ground and the roofs, and the ropes of water off the stacks' corners.
## The same everywhere, phone or PC.
##
## The air is parted in cells that stay where they are, each with its drops in it, and only the cells
## in the picture are there at all: nine drops in ten of a box about the eye are behind it, beside it
## or too far to show. Each cell knows which floods reach it, and one that none does, unless something
## else shines, is not drawn: a drop is seen by the light behind it.

class Deck:
	var mm: MultiMesh
	var step: Vector3 # a cell
	var far: float
	var top: float # as high as they are wanted, over the eye's own height for the crowns
	var pad: Vector3 # how far out of its cell a drop hangs
	var buf := PackedFloat32Array()
	var reach := {} # cell -> the floods that light it

const MOST := 160
var decks: Array[Deck] = []
var shown := 0 # (checks: how many drops)
var _mats: Array[ShaderMaterial] = []
var _eye := Transform3D()
var _fov := 0.0
var _all := false

func setup(world: Node3D) -> void:
	process_priority = 100
	var cover: Texture2D = world.cover_map()
	var c: Rect2 = world.COVER
	var at := Vector4(c.position.x, c.position.y, c.size.x, c.size.y)
	# (how many hang in the air and land: what the storm has always had of them, in the part that shows)
	for d in [[Vector3(1.5, 1.5, 1.5), 4.5, 131, 1e3], [Vector3(5, 5, 5), 17.0, 90, 23.0]]:
		var m := _mat(preload("res://shaders/rain.gdshader"), 0.9, cover, at)
		m.set_shader_parameter("cell", d[0])
		m.set_shader_parameter("far", d[1])
		_deck(d[0], d[1], d[3], Vector3(0.3, 0.45, 0.45), _swarm(d[2], 2 if d[1] < 5.0 else 0), m)
	var s := _mat(preload("res://shaders/splash.gdshader"), 1.1, cover, at)
	s.set_shader_parameter("cell", Vector3(2, 0, 2))
	s.set_shader_parameter("crowns", preload("res://world/crowns.res"))
	_deck(Vector3(2, 0, 2), 9.5, 0.4, Vector3(0.1, 0.1, 0.1), _swarm(54, 0), s)
	# the ropes
	var spots: Array = world.spouts()
	var rope := QuadMesh.new()
	rope.subdivide_depth = 6
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = rope
	mm.instance_count = spots.size()
	for i in spots.size():
		var q: Vector4 = spots[i]
		mm.set_instance_custom_data(i, Color(q.x, q.y, q.z, q.w))
	_show(mm, _mat(preload("res://shaders/stream.gdshader"), 0.35, cover, at))
	for m in _mats:
		Lit.feed(m)

func _mat(sh: Shader, gain: float, cover: Texture2D, at: Vector4) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("gain", gain)
	m.set_shader_parameter("least", 2.6) # (nothing smooths it over time)
	m.set_shader_parameter("cover", cover)
	m.set_shader_parameter("cover_at", at)
	_mats.append(m)
	return m

## A cell's drops, all in one piece: a quad each, that knows by itself where in the cell it starts.
## cuts: into how many it is parted along (a streak by the lens is as long as a lamp's glint is wide).
func _swarm(n: int, cuts: int) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = n
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var ix := PackedInt32Array()
	for i in n:
		var p := Vector3(r.randf(), r.randf(), r.randf())
		var q := Vector2(r.randf(), r.randf())
		for y in cuts + 2:
			for x in 2:
				v.append(p)
				uv.append(Vector2(x, float(y) / (cuts + 1)))
				uv2.append(q)
		for y in cuts + 1:
			var a := i * (cuts + 2) * 2 + y * 2
			ix.append_array([a, a + 1, a + 2, a + 1, a + 3, a + 2])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.set_meta("drops", n)
	return m

func _deck(step: Vector3, far: float, top: float, pad: Vector3, mesh: Mesh, mat: Material) -> void:
	var d := Deck.new()
	d.step = step
	d.far = far
	d.top = top
	d.pad = pad
	d.mm = MultiMesh.new()
	d.mm.transform_format = MultiMesh.TRANSFORM_3D
	d.mm.use_custom_data = true
	d.mm.mesh = mesh
	d.mm.instance_count = MOST
	d.mm.visible_instance_count = 0
	d.buf.resize(MOST * 16)
	for i in MOST:
		for k in 3:
			d.buf[i * 16 + k * 5] = 1.0
	decks.append(d)
	_show(d.mm, mat)

func _show(mm: MultiMesh, mat: Material) -> void:
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.layers = 16
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# (placed by the shader about the camera: never culled)
	mi.custom_aabb = AABB(Vector3(-300, -10, -300), Vector3(600, 80, 600))
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mi)

## Which cells there are now. After all else has moved (the eye too).
func _process(_dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	# (something shines that is no flood: every cell may show)
	var all: bool = Lit.flares() or Weather.I.day or (Weather.I.main.storm and Weather.I.main.storm.power > 0.0)
	var t := cam.get_camera_transform()
	# still, or as good as: what is in the picture is so with some to spare
	if all == _all and absf(cam.fov - _fov) < 0.5 and t.origin.distance_squared_to(_eye.origin) < 0.01 and t.basis.z.dot(_eye.basis.z) > 0.99985 and t.basis.x.dot(_eye.basis.x) > 0.99985:
		return
	_all = all
	_eye = t
	_fov = cam.fov
	var vs := get_viewport().get_visible_rect().size
	var ty := tan(deg_to_rad(cam.fov * 0.5)) * 1.03
	var tx := ty * vs.x / vs.y
	var b := t.basis
	var ways: Array[Vector3] = [-b.z] # (what looks into the picture from its sides)
	for s: float in [-1.0, 1.0]:
		ways.append((b.x * s - b.z * tx).normalized())
		ways.append((b.y * s - b.z * ty).normalized())
	shown = 0
	for d in decks:
		_fill(d, t.origin, ways, all)

func _fill(d: Deck, eye: Vector3, ways: Array[Vector3], all: bool) -> void:
	var st := d.step
	var flat := st.y == 0.0
	var hy := (eye.y + d.top) * 0.5 if flat else st.y * 0.5
	var half := Vector3(st.x * 0.5, hy, st.z * 0.5)
	var ext := half + d.pad + Vector3.ONE * (0.1 + d.far * 0.012)
	var out: Array[float] = []
	for w in ways:
		out.append(absf(w.x) * ext.x + absf(w.y) * ext.y + absf(w.z) * ext.z)
	var y0 := 0
	var y1 := 0
	if not flat:
		y0 = maxi(floori((eye.y - d.far) / st.y), 0)
		y1 = mini(floori((eye.y + d.far) / st.y), int(d.top / st.y))
	var n := 0
	var buf := d.buf
	var reach := d.reach
	for iy in range(y0, y1 + 1):
		var cy := hy if flat else (iy + 0.5) * st.y
		var dy := cy - eye.y
		var ay := 0.0 if flat else maxf(absf(dy) - ext.y, 0.0)
		for iz in range(floori((eye.z - d.far) / st.z), floori((eye.z + d.far) / st.z) + 1):
			var dz := (iz + 0.5) * st.z - eye.z
			var az := maxf(absf(dz) - ext.z, 0.0)
			var rr := d.far * d.far - ay * ay - az * az
			if rr <= 0.0:
				continue
			# a row of cells: from where to where along x it is within reach and in the picture
			var hi := sqrt(rr) + ext.x
			var lo := -hi
			for k in 5:
				var w := ways[k]
				var c := -out[k] - w.y * dy - w.z * dz # (w.x * x must not be under it)
				if w.x > 1e-4:
					lo = maxf(lo, c / w.x)
				elif w.x < -1e-4:
					hi = minf(hi, c / w.x)
				elif c > 0.0:
					hi = lo - 1.0
			for ix in range(ceili((eye.x + lo) / st.x - 0.5), floori((eye.x + hi) / st.x - 0.5) + 1):
				var id := Vector3i(ix, iy, iz)
				var who: int = reach.get(id, -1)
				if who < 0:
					who = Lit.reach(Vector3((ix + 0.5) * st.x, cy, (iz + 0.5) * st.z), ext.length())
					if reach.size() > 3000:
						reach.clear()
					reach[id] = who
				if (who == 0 and not all) or n >= MOST:
					continue
				var o := n * 16
				buf[o + 3] = ix * st.x
				buf[o + 7] = iy * st.y
				buf[o + 11] = iz * st.z
				buf[o + 12] = who
				buf[o + 13] = fposmod(sin(ix * 12.9898 + iz * 78.233) * 43758.5453, 1.0)
				n += 1
	if n > 0:
		d.mm.buffer = buf
	d.mm.visible_instance_count = n
	shown += n * int(d.mm.mesh.get_meta("drops"))
