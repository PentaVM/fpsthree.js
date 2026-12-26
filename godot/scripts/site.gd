class_name Site
extends Node3D
## A migrated map (tools/bake_map.gd), as the game asks things of the ground it is on. What stands still
## has its light baked on it, that of its lamps too; what moves takes it from the air (its LightmapGI); and
## whoever walks goes by its mesh of ways, floors and stairs and all.

## least: the light there is where none was baked, so that the dark is dark and not a hole
## ev: its middle, how far it may open and close from there, the light (log2) at which it does neither, how
## much of a difference it follows, and (the lighter renderer) how far above it the light is written
## night: how bright its sky is, of what it was made with
## day: what is otherwise by day (tools/unreal/day.py), where a map is open to the sky
## rooms, dim: boxes lit by lamps (x z, half sizes, top) and how many stops less they are shown at
const KINDS := {
	"hospital": {"name": "Hospital Old Wenderley", "what": "Un psiquiátrico abandonado de dos plantas, casi a oscuras", "file": "res://maps/hospital/map.scn", "ev": [-2.6, 0.8, 1.6, -4.2], "sky": Color(0, 0, 0), "least": Color(0.01, 0.012, 0.014), "sound": "in"},
	"forest": {"name": "Casa del bosque", "what": "Una casa de dos plantas entre abetos, de noche, con luz en las ventanas", "file": "res://maps/forest/map.scn", "ev": [-5.0, 0.5, 2.2, -1.0, 0.35, 1.6], "dim": 3.6,
		"rooms": [[-92.8, -0.07, 6.0, 9.03, 15.75], [-89.83, -12.05, 6.08, 3.03, 15.75], [-100.35, -0.05, 1.6, 3.0, 12.75]], "sky": Color(0, 0, 0), "least": Color(0.002, 0.0026, 0.0032), "sound": "out", "night": 0.16, "fog": [Color(0.0017, 0.0024, 0.0032), 0.012],
		"day": {"what": "Una casa de dos plantas entre abetos, una mañana de sol, con las lámparas de dentro encendidas", "ev": [-6.75, 1.3, 1.2, 3.2, 0.5, 1.6], "dim": 0.0, "least": Color(0.02, 0.022, 0.024), "sun": 1.0, "fog": [Color(0.5, 0.62, 0.76), 0.6]}},
}

## The map as it is at the hour chosen.
static func at_hour(id: String) -> Dictionary:
	var k: Dictionary = KINDS[id].duplicate()
	if by_day(id):
		k.merge(k["day"], true)
		k.erase("night")
	k.erase("day")
	return k

static func by_day(id: String) -> bool:
	return KINDS.has(id) and KINDS[id].has("day") and Settings.v.get("hour", "noche") == "dia" and ResourceLoader.exists("res://maps/%s/day.res" % id)

## The files its light is in (boot.gd reads them with the rest).
static func sheets(id: String) -> Array[String]:
	var o: Array[String] = []
	if not KINDS.has(id):
		return o
	if by_day(id):
		o.append("res://maps/%s/day.res" % id)
	for k in ["rgb", "lean"]:
		var i := 0
		while ResourceLoader.exists("res://maps/%s/%s_%s_%d.res" % [id, "day" if by_day(id) else "light", k, i]):
			o.append("res://maps/%s/%s_%s_%d.res" % [id, "day" if by_day(id) else "light", k, i])
			i += 1
	return o

static func file_of(place: String) -> String:
	return KINDS[place]["file"] if KINDS.has(place) else "res://world/world.scn"

static func called(place: String) -> String:
	return KINDS[place]["name"] if KINDS.has(place) else "Puerto de contenedores"

var kind := {}
var spawn := {"pos": Vector3.ZERO, "yaw": 0.0}
var solids: Array = []
var loose: Array = []
var lamp_list: Array = []
var box := AABB()
var foes: Array = []
var spots := PackedVector3Array() # places one can stand at and walk to
var _map: RID
var _leaves := {} # the half metres of air that have leaves in them
var _ax: Array = [] # the places along each way at which the air's light is known
var _air := PackedVector3Array()

func prepare() -> void:
	kind = at_hour(get_meta("id"))
	var day: Resource = load("res://maps/%s/day.res" % get_meta("id")) if by_day(get_meta("id")) else null
	set_meta("day", day != null)
	get_tree().node_added.connect(_joins) # (whatever comes to be here takes its light from the air)
	box = get_meta("box")
	for f in get_meta("foes"):
		foes.append(Vector3(f[0], f[1], f[2]))
	var a: Dictionary = get_meta("air")
	_ax = a["ax"]
	_air = day.get_meta("air") if day else a["l"]
	if day:
		_dawn(day)
	var dim: Color = kind["least"]
	_sh(func(sh: PackedColorArray) -> void:
		for i in range(0, sh.size(), 9):
			sh[i] += dim / 0.282095)
	_map = get_world_3d().navigation_map
	var few := "res://maps/%s/ways.res" % get_meta("id")
	if ResourceLoader.exists(few): # (the same ground in fewer pieces: tools/ways.gd)
		(get_node("Ways") as NavigationRegion3D).navigation_mesh = load(few)
	_patch((get_node("Ways") as NavigationRegion3D).navigation_mesh)
	print("map: air ", Time.get_ticks_msec())
	NavigationServer3D.map_set_cell_size(_map, 0.1)
	NavigationServer3D.map_set_cell_height(_map, 0.05)
	var s: Array = get_meta("start")[0]
	spawn = {"pos": floor_at(Vector3(s[0], s[1], s[2])), "yaw": float(s[3])}
	var maps := {}
	var sheets_of: Dictionary = day.get_meta("light") if day else get_meta("light")
	for k: String in sheets_of:
		var im: Array[Image] = []
		im.assign((sheets_of[k] as Array).map(func(i: Variant) -> Image: return i if i is Image else load(i)))
		if not im.is_empty():
			maps[k] = Texture2DArray.new()
			(maps[k] as Texture2DArray).create_from_images(im)
	set_meta("light", {})
	for v in get_meta("leaves", PackedVector3Array()):
		_leaves[Vector3i(v)] = true
	set_meta("leaves", null)
	var done := {}
	for g: GeometryInstance3D in find_children("*", "GeometryInstance3D", true, false):
		OwnLight.mine(g)
		var mi := g as MeshInstance3D
		var me: Mesh = mi.mesh if mi else (g as MultiMeshInstance3D).multimesh.mesh
		for i in me.get_surface_count():
			var m := (mi.get_active_material(i) if mi else me.surface_get_material(i)) as ShaderMaterial
			if m and not done.has(m):
				done[m] = true
				_twice(m)
				m.set_shader_parameter("l_least", Vector3(dim.r, dim.g, dim.b))
				if day:
					m.set_shader_parameter("l_moon", day.get_meta("sun"))
				if kind.has("dim"):
					m.set_shader_parameter("l_dim", kind["dim"])
					m.set_shader_parameter("l_box", kind["rooms"].map(func(b: Array) -> Vector4: return Vector4(b[0], b[1], b[2], b[3])))
					m.set_shader_parameter("l_top", Vector3(kind["rooms"][0][4], kind["rooms"][1][4], kind["rooms"][2][4]))
				for k: String in maps:
					m.set_shader_parameter("l_" + k, maps[k])
	for n in get_node("Still").get_children():
		OwnLight.casts(n)
	_shades()
	_mirrors()

## Leaves, wire and cloth are drawn twice where they light themselves: how near they are, by their one picture alone, and
## then their light, of the nearest of them only (shaders/map/map.gdshaderinc).
static var _first := {} # their shader -> that of how near
func _twice(m: ShaderMaterial) -> void:
	if not OwnLight.on or not m.shader.code.contains("#define CUT") or m.next_pass:
		return
	if not _first.has(m.shader.code):
		var s := Shader.new()
		s.code = m.shader.code.replace("#define CUT", "#define CUT\n#define FIRST")
		_first[m.shader.code] = s
	var f := ShaderMaterial.new()
	f.shader = _first[m.shader.code]
	f.set_shader_parameter("t_b", m.get_shader_parameter("t_b"))
	f.render_priority = 10 # (after what is solid, that hides them)
	m.next_pass = f
	m.render_priority = -100 # (and before all else that is seen through)

## Back to the engine's light, all of them (scripts/own_light.gd).
func engine_lit() -> void:
	if is_instance_valid(Herds.I):
		Herds.I.plain()
	var to := {}
	for n in find_children("*", "GeometryInstance3D", true, false):
		var mi := n as MeshInstance3D
		if (n as GeometryInstance3D).layers & OwnLight.MINE:
			(n as GeometryInstance3D).layers = (n as GeometryInstance3D).layers & ~OwnLight.MINE | 1
		var me: Mesh = mi.mesh if mi else ((n as MultiMeshInstance3D).multimesh.mesh if n is MultiMeshInstance3D else null)
		for i in me.get_surface_count() if me else 0:
			var m := (mi.get_active_material(i) if mi else me.surface_get_material(i)) as ShaderMaterial
			if m == null or not m.shader.code.contains("shaders/map/") or m.shader.code.contains("ENGINE_LIT"):
				continue
			var c := m.shader.code
			if not to.has(c):
				to[c] = Shader.new()
				to[c].code = c.replace("shader_type spatial;", "shader_type spatial;\n#define ENGINE_LIT")
			m.next_pass = null
			m.render_priority = 0
			m.shader = to[c]

## By day: the light that what moves takes from the air, that of the plants, and that of the doors (as bake_map.gd has it).
func _dawn(day: Resource) -> void:
	var g: LightmapGIData = (get_node("Air") as LightmapGI).light_data
	var d: Dictionary = g.get("probe_data")
	d["sh"] = day.get_meta("sh")
	g.set("probe_data", d)
	var hs: Array = day.get_meta("herds")
	var k := 0
	for n in get_node("Still").get_children():
		var mi := n as MultiMeshInstance3D
		if mi == null or k >= hs.size():
			continue
		var b := mi.multimesh.buffer
		var foot: PackedFloat32Array = hs[k][0]
		var top: PackedFloat32Array = hs[k][1]
		k += 1
		if foot.size() != mi.multimesh.instance_count * 4:
			push_error("the day's plants are not these")
			break
		for i in mi.multimesh.instance_count:
			for j in 4:
				b[i * 20 + 12 + j] = top[i * 4 + j]
				b[i * 20 + 16 + j] = foot[i * 4 + j]
		mi.multimesh.buffer = b
	if not has_node("Doors"):
		return
	k = 0
	for q in get_node("Doors").get_children():
		_door(q.get_node("Leaf"), q.get_meta("lo"), q.get_meta("hi"), day.get_meta("doors")[k])
		k += 1

func _door(leaf: MeshInstance3D, lo: Vector3, hi: Vector3, side: Array) -> void:
	var thin := 0 if hi.x - lo.x < hi.z - lo.z else 2
	var wide := 2 - thin
	var mid := (lo[thin] + hi[thin]) * 0.5
	var v := func(a: Array) -> Vector3: return Vector3(a[0], a[1], a[2])
	var m := ArrayMesh.new()
	for s in leaf.mesh.get_surface_count():
		var a := leaf.mesh.surface_get_arrays(s)
		var no: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var at: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var cu: PackedByteArray = a[Mesh.ARRAY_CUSTOM0]
		for i in at.size():
			var n := no[i]
			var f: Array = side[1 if (n[thin] if absf(n[thin]) > 0.2 else at[i][thin] - mid) > 0.0 else 0]
			var hand: float = n[wide] * (1.0 if f == side[1] else -1.0)
			var l: Vector3 = v.call(f[0]) * n[thin] * n[thin] + v.call(f[1 if n.y > 0.0 else 2]) * n.y * n.y + v.call(f[3 if hand > 0.0 else 4]) * hand * hand
			cu.encode_half(i * 8, l.x)
			cu.encode_half(i * 8 + 2, l.y)
			cu.encode_half(i * 8 + 6, l.z)
		a[Mesh.ARRAY_CUSTOM0] = cu
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES | (Mesh.ARRAY_CUSTOM_RGBA_HALF << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT))
		m.surface_set_material(s, leaf.mesh.surface_get_material(s))
	leaf.mesh = m

## What throws a shadow, near enough for it to be seen: the light that throws them is by the eye, and what is far
## hides its own from it. Of what is of leaves the engine draws each again with its picture: those nearer still.
const SHADES := 36.0
const LEAVES := 20.0
var _cast := [] # [who, its box, how near, whether it throws now]
var _turn := 0

func _shades() -> void:
	if not has_node("Shades"):
		return
	for g: GeometryInstance3D in get_node("Shades").get_children():
		_cast.append([g, g.global_transform * g.get_aabb(), SHADES, true])
	for n: GeometryInstance3D in get_node("Still").get_children():
		var g: GeometryInstance3D = n.get_node("Shade") if n.has_node("Shade") else n
		if g != n or g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
			_cast.append([g, g.global_transform * g.get_aabb(), LEAVES, true])

## By day whoever moves stands in the way of a sun that is baked: the eight nearest, told to the ground.
func _men(p: Vector3) -> void:
	var g := (get_parent().get("game") as Game) if get_parent() else null
	if g == null:
		return
	var who: Array[Node3D] = []
	for e: Node3D in g.enemies:
		if is_instance_valid(e) and e.is_inside_tree() and e.global_position.distance_squared_to(p) < 1600.0:
			who.append(e)
	who.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(p) < b.global_position.distance_squared_to(p))
	who.push_front(g.player)
	for k in 2:
		var x := Vector4.ZERO
		var y := Vector4.ONE * -1e6
		var z := Vector4.ZERO
		var h := Vector4.ONE
		for i in 4:
			var j := k * 4 + i
			if j < who.size():
				var at := who[j].get_global_transform_interpolated().origin
				var low: bool = who[j].get("dead") == true
				x[i] = at.x
				y[i] = at.y
				z[i] = at.z
				h[i] = 0.35 if low else 1.8 - 0.6 * float(who[j].get("crouch") if who[j].get("crouch") != null else 0.0)
		RenderingServer.global_shader_parameter_set("g_men" if k == 0 else "g_men_too", Projection(x, y, z, h))

func _process(_dt: float) -> void:
	if not _coming.is_empty():
		_patched()
	var cam := get_viewport().get_camera_3d()
	if cam and get_meta("day", false):
		_men(cam.global_position)
	if cam == null or _cast.is_empty():
		return
	var p := cam.global_position
	var n := _cast.size() if _turn == 0 else ceili(_cast.size() / 12.0) # (a few each time)
	for k in n:
		_turn = _turn % _cast.size() + 1
		var c: Array = _cast[_turn - 1]
		var b: AABB = c[1]
		var near: bool = p.distance_squared_to(p.clamp(b.position, b.end)) < c[2] * c[2]
		if near == c[3]:
			continue
		c[3] = near
		if (c[0] as GeometryInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			(c[0] as Node3D).visible = near
		else:
			(c[0] as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if near else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## The rooms as polished things see them, each drawn once.
var mirrors: Array[ReflectionProbe] = []

## All of them now, behind the curtain (boot.gd). The engine draws each when it first comes into view: all round, in one
## frame, and then seven more to blur it, with all that the walls hide (seen.gd) drawn for the eye too until the last was
## done. In a house of twenty-three rooms that was the first four hundred frames, and those first in view while the
## place was still being dressed were left dark.
func reflect(eye: SubViewport, beam: Node3D, frame: Callable) -> void:
	if mirrors.is_empty():
		return
	var lit := beam != null and beam.visible
	if lit:
		beam.visible = false
	for p in mirrors:
		p.visible = true
		RenderingServer.instance_set_ignore_culling(p.get_instance(), true)
	await frame.call()
	for p in mirrors:
		RenderingServer.instance_set_ignore_culling(p.get_instance(), false)
	eye.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var left := mirrors.size() * 9 + 2
	while left > 0:
		var t0 := Time.get_ticks_msec()
		while left > 0 and Time.get_ticks_msec() - t0 < 40: # (then one that is shown, for the bar to move)
			RenderingServer.force_draw(false)
			left -= 1
		await frame.call()
		left -= 1
	eye.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	if lit:
		beam.visible = true

func _mirrors() -> void:
	if OS.get_cmdline_user_args().has("--noprobes"):
		return
	if OwnLight.rooms(self): # (drawn beforehand: tools/rooms.gd)
		return
	for m in get_meta("mirrors"):
		var p := ReflectionProbe.new()
		var at := Vector3(m["at"][0], m["at"][1], m["at"][2])
		p.size = Vector3(9, 4.4, 9)
		p.max_distance = 30.0
		p.interior = true
		p.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
		p.box_projection = true
		p.update_mode = ReflectionProbe.UPDATE_ONCE
		p.cull_mask = 1 | OwnLight.MINE
		p.blend_distance = 1.0
		# (as wide as its room, as far as the walls let one see from there)
		var lo := at
		var hi := at
		for w: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]:
			var h := Phys.ray(self, at, at + w * 9.0, Phys.WORLD)
			var e: Vector3 = h["position"] if not h.is_empty() else at + w * 9.0
			lo = lo.min(e)
			hi = hi.max(e)
		p.size = (hi - lo).max(Vector3.ONE) + Vector3.ONE * 0.3
		p.position = (lo + hi) * 0.5
		p.origin_offset = at - p.position
		add_child(p)
		mirrors.append(p)

func _joins(n: Node) -> void:
	if n is MeshInstance3D:
		n.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC

## The light in the air by the lighter renderer's weight (main.gd _expose), as its lamps have it.
func weigh(k: float) -> void:
	_sh(func(sh: PackedColorArray) -> void:
		for i in sh.size():
			sh[i] *= k)

func _sh(what: Callable) -> void:
	var g: LightmapGIData = (get_node("Air") as LightmapGI).light_data
	var d: Dictionary = g.get("probe_data")
	var sh: PackedColorArray = d["sh"]
	what.call(sh)
	d["sh"] = sh
	g.set("probe_data", d)

func floor_at(p: Vector3) -> Vector3:
	var h := Phys.ray(self, p + Vector3(0, 0.4, 0), p - Vector3(0, 4, 0), Phys.HULL)
	return (h["position"] as Vector3) + Vector3(0, 0.02, 0) if not h.is_empty() else p

## What the floor at p is made of.
func under(p: Vector3) -> String:
	return made(Phys.ray(self, p + Vector3(0, 0.3, 0), p - Vector3(0, 0.6, 0), Phys.WORLD))

## What a ray met is made of ("" if nothing says).
static func made(h: Dictionary) -> String:
	var b := h.get("collider") as CollisionObject3D
	if b == null or not h.has("shape") or h["shape"] < 0:
		return ""
	var o: Object = b.shape_owner_get_owner(b.shape_find_owner(h["shape"]))
	return String(o.get_meta("of", "")) if o else ""

## How far a light goes from here before it is among leaves (which stop nothing else).
func leaves(from: Vector3, way: Vector3, most: float) -> float:
	if not _leaves.is_empty():
		var d := 0.75
		while d < most:
			if _leaves.has(Vector3i(((from + way * d) / 0.5).floor())):
				return d
			d += 0.5
	return most

## Is there a roof over p?
func roofed(p: Vector3) -> bool:
	return not Phys.ray(self, p, p + Vector3(0, 9, 0), Phys.WORLD).is_empty()

var _ready_ways := false
func ready_ways() -> bool: # (they are put together on another thread)
	if not _ready_ways and NavigationServer3D.map_get_iteration_id(_map) > 0:
		_ready_ways = near(spawn["pos"]).distance_to(spawn["pos"]) < 4.0
	return _ready_ways

## The nearest place to p that can be walked on. The engine looks at every piece of the ground there is, and who looks
## for cover asks forty times in a row: it is asked for each patch of it apart, with what lies BESIDE metres round it.
func near(p: Vector3) -> Vector3:
	var m: Variant = _patches.get(Vector2i(floori(p.x / PATCH), floori(p.z / PATCH)))
	if m != null:
		var q := NavigationServer3D.map_get_closest_point(m, p)
		if q.distance_squared_to(p) < BESIDE * BESIDE: # (nothing outside the patch is nearer)
			return q
	return NavigationServer3D.map_get_closest_point(_map, p)

const PATCH := 12.0
const BESIDE := 4.0
var _patches := {} # each -> its own map of ways
var _coming := {} # -> those that the engine is putting together, and a corner of each
var _patch_of: Array[RID] = [] # what there is to give back
func _patch(nm: NavigationMesh) -> void:
	_unpatch()
	var v := nm.vertices
	var by := {}
	for i in nm.get_polygon_count():
		var q := nm.get_polygon(i)
		var lo := Vector2.INF
		var hi := -Vector2.INF
		for k in q:
			lo = lo.min(Vector2(v[k].x, v[k].z))
			hi = hi.max(Vector2(v[k].x, v[k].z))
		for x in range(floori((lo.x - BESIDE) / PATCH), floori((hi.x + BESIDE) / PATCH) + 1):
			for z in range(floori((lo.y - BESIDE) / PATCH), floori((hi.y + BESIDE) / PATCH) + 1):
				by.get_or_add(Vector2i(x, z), []).append(q)
	for at: Vector2i in by:
		var m := NavigationMesh.new()
		m.cell_size = nm.cell_size
		m.cell_height = nm.cell_height
		var to := {}
		var c := PackedVector3Array()
		for q: PackedInt32Array in by[at]:
			for k in q:
				if not to.has(k):
					to[k] = c.size()
					c.append(v[k])
		m.vertices = c
		for q: PackedInt32Array in by[at]:
			var o := PackedInt32Array()
			for k in q:
				o.append(to[k])
			m.add_polygon(o)
		var map := NavigationServer3D.map_create()
		NavigationServer3D.map_set_cell_size(map, 0.1)
		NavigationServer3D.map_set_cell_height(map, 0.05)
		NavigationServer3D.map_set_use_edge_connections(map, false)
		NavigationServer3D.map_set_active(map, true)
		var r := NavigationServer3D.region_create()
		NavigationServer3D.region_set_map(r, map)
		NavigationServer3D.region_set_navigation_mesh(r, m)
		_coming[at] = [map, c[0]]
		_patch_of.append_array([r, map])

func _patched() -> void:
	for at: Vector2i in _coming.keys():
		var m: RID = _coming[at][0]
		# (it says that it is ready before its ground is in it)
		if NavigationServer3D.map_get_iteration_id(m) > 0 and NavigationServer3D.map_get_closest_point(m, _coming[at][1]).distance_squared_to(_coming[at][1]) < 0.01:
			NavigationServer3D.map_set_active(m, false) # (it does not change: the engine need not look at it again)
			_patches[at] = m
			_coming.erase(at)

func _unpatch() -> void:
	_patches = {}
	_coming = {}
	for r in _patch_of:
		NavigationServer3D.free_rid(r)
	_patch_of.clear()

func free_at(p: Vector3) -> bool:
	var q := near(p)
	return Vector2(q.x - p.x, q.z - p.z).length() < 0.35 and absf(q.y - p.y) < 1.2

## A way from one place to another, or empty if there is none.
var _ask := NavigationPathQueryParameters3D.new()
var _told := NavigationPathQueryResult3D.new()
func path(from: Vector3, to: Vector3) -> PackedVector3Array:
	_ask.map = _map
	_ask.start_position = from # (the engine itself goes from the nearest place to it, and to the nearest)
	_ask.target_position = to
	_ask.path_search_max_polygons = 0 # (a long way through a wood goes over thousands of them)
	NavigationServer3D.query_path(_ask, _told)
	var w := _told.path
	if w.size() < 2 or w[w.size() - 1].distance_to(to) > 0.4 and w[w.size() - 1].distance_to(near(to)) > 0.8:
		return PackedVector3Array()
	return w

## The same, asked now and told some frames later, for who can wait: it is worked out on another thread (each took up to
## seven thousandths of the game's, and ten of them walk at once).
var _seeking := {} # who asked -> [the task, [what it finds]]
func seek(who: Variant, from: Vector3, to: Vector3) -> void:
	if _seeking.has(who):
		return
	var out := []
	_seeking[who] = [WorkerThreadPool.add_task(func() -> void: out.append(_way(from, to)), true, "way"), out]

## What was found for him, once; null until then.
func found(who: Variant) -> Variant:
	var q: Variant = _seeking.get(who)
	if q == null or not WorkerThreadPool.is_task_completed(q[0]):
		return null
	WorkerThreadPool.wait_for_task_completion(q[0])
	_seeking.erase(who)
	return q[1][0]

func _way(from: Vector3, to: Vector3) -> PackedVector3Array:
	var ask := NavigationPathQueryParameters3D.new()
	var told := NavigationPathQueryResult3D.new()
	ask.map = _map
	ask.start_position = from
	ask.target_position = to
	ask.path_search_max_polygons = 0
	NavigationServer3D.query_path(ask, told)
	var w := told.path
	if w.size() < 2 or w[w.size() - 1].distance_to(to) > 0.4 and w[w.size() - 1].distance_to(NavigationServer3D.map_get_closest_point(_map, to)) > 0.8:
		return PackedVector3Array()
	return w

## Of these places, the one from which the way to `to` is nearest to `far` metres long (INF: from none is there one).
func seek_best(who: Variant, all: PackedVector3Array, to: Vector3, far: float) -> void:
	if _seeking.has(who):
		return
	var out := []
	_seeking[who] = [WorkerThreadPool.add_task(func() -> void:
		var best := Vector3.INF
		var bs := INF
		for p in all:
			var w := _way(p, to)
			if w.is_empty():
				continue
			var s := absf(length(w) - far) + randf() * 8.0
			if s < bs:
				bs = s
				best = p
		out.append(best), true, "way"), out]

## Doorways that can be shut to whoever goes by the ways: each a strip cut out of them, a region of its own that is
## there or not. gates: [middle of its foot, the way through it, half its width]
func gates(list: Array) -> Array[NavigationRegion3D]:
	var ways := get_node("Ways") as NavigationRegion3D
	var nm := ways.navigation_mesh
	var v := Array(nm.vertices)
	var at := {}
	for i in v.size():
		at[Vector3i((v[i] as Vector3) * 1000.0)] = i
	var add := func(p: Vector3) -> int:
		var k := Vector3i(p * 1000.0)
		if not at.has(k):
			at[k] = v.size()
			v.append(p)
		return at[k]
	var polys := []
	for i in nm.get_polygon_count():
		polys.append(Array(nm.get_polygon(i)))
	const H := 0.13
	var strips := []
	for g: Array in list:
		var o: Vector3 = ways.global_transform.affine_inverse() * (g[0] as Vector3)
		var n: Vector3 = g[1]
		var sd := Vector3(-n.z, 0, n.x)
		for off: float in [-H, H]:
			var out := []
			for q: Array in polys:
				# where its outline goes over the line
				var a := []
				var b := []
				var cross := []
				for i in q.size():
					var p: Vector3 = v[q[i]]
					var r: Vector3 = v[q[(i + 1) % q.size()]]
					var sp := (p - o).dot(n) - off
					var sr := (r - o).dot(n) - off
					if absf(sp) < 1e-4:
						a.append(q[i])
						b.append(q[i])
						cross.append(p)
						continue
					(a if sp < 0.0 else b).append(q[i])
					if sp * sr < 0.0 and absf(sr) >= 1e-4:
						# (the same point from either side of the edge)
						var x: Vector3 = p.lerp(r, sp / (sp - sr)) if q[i] < q[(i + 1) % q.size()] else r.lerp(p, sr / (sr - sp))
						var k: int = add.call(x)
						a.append(k)
						b.append(k)
						cross.append(x)
				if cross.size() < 2 or a.size() < 3 or b.size() < 3 or cross.all(func(c: Vector3) -> bool: return absf((c - o).dot(sd)) > float(g[2]) + 0.15) or absf((cross[0] as Vector3).y - o.y) > 1.2:
					out.append(q)
				else:
					out.append(a)
					out.append(b)
			polys = out
		var strip := []
		polys = polys.filter(func(q: Array) -> bool:
			var c := Vector3.ZERO
			for i: int in q:
				c += v[i] / q.size()
			if absf((c - o).dot(n)) < H and absf((c - o).dot(sd)) < float(g[2]) + 0.15 and absf(c.y - o.y) < 1.2:
				strip.append(q)
				return false
			return true)
		strips.append(strip)
	var make := func(ps: Array) -> NavigationMesh:
		var m := NavigationMesh.new()
		m.cell_size = nm.cell_size
		m.cell_height = nm.cell_height
		m.vertices = PackedVector3Array(v)
		for q: Array in ps:
			m.add_polygon(PackedInt32Array(q))
		return m
	set_meta("ways", nm) # (the radar's plan is drawn from the whole)
	ways.navigation_mesh = make.call(polys)
	_patch(ways.navigation_mesh)
	var o: Array[NavigationRegion3D] = []
	for s: Array in strips:
		var r := NavigationRegion3D.new()
		r.navigation_mesh = make.call(s)
		add_child(r)
		r.global_transform = ways.global_transform
		o.append(r)
	return o

## A window broken in: the glass, the bars and the blinds that stand within `b` are taken out, of what is seen and of what
## stops anything. (Walls, their mouldings and the curtains stay.)
func open_up(b: AABB) -> void:
	var out := func(t: Transform3D, p: Vector3, q: Vector3, r: Vector3) -> bool:
		return b.has_point(t * ((p + q + r) / 3.0))
	for n: MeshInstance3D in get_node("Still").find_children("*", "MeshInstance3D", true, false):
		if not n.has_meta("opens") or n.mesh == null or not (n.global_transform * n.mesh.get_aabb()).intersects(b):
			continue
		var m := ArrayMesh.new()
		var cut := false
		for s in n.mesh.get_surface_count():
			var a := n.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var i: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			var keep := PackedInt32Array()
			for k in range(0, i.size(), 3):
				if not out.call(n.global_transform, v[i[k]], v[i[k + 1]], v[i[k + 2]]):
					keep.append_array([i[k], i[k + 1], i[k + 2]])
			cut = cut or keep.size() < i.size()
			if keep.is_empty():
				continue
			a[Mesh.ARRAY_INDEX] = keep
			var f := (n.mesh as ArrayMesh).surface_get_format(s) if n.mesh is ArrayMesh else 0
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, f & ~((1 << Mesh.ARRAY_FORMAT_CUSTOM_BASE) - 1) | (f & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES))
			m.surface_set_material(m.get_surface_count() - 1, n.mesh.surface_get_material(s))
		if cut:
			m.lightmap_size_hint = n.mesh.lightmap_size_hint
			n.mesh = m
	for cs: CollisionShape3D in find_children("*", "CollisionShape3D", true, false):
		if cs.shape is ConcavePolygonShape3D:
			var of := String(cs.get_meta("of", ""))
			if of != "" and of != "glass" and of != "wood" and of != "plastic" and of != "metal":
				continue
			var f := (cs.shape as ConcavePolygonShape3D).get_faces()
			var keep := PackedVector3Array()
			for k in range(0, f.size(), 3):
				if not out.call(cs.global_transform, f[k], f[k + 1], f[k + 2]):
					keep.append_array([f[k], f[k + 1], f[k + 2]])
			if keep.size() < f.size():
				var c := ConcavePolygonShape3D.new()
				c.backface_collision = (cs.shape as ConcavePolygonShape3D).backface_collision
				c.set_faces(keep)
				cs.shape = c
		elif cs.shape is ConvexPolygonShape3D:
			var pts := (cs.shape as ConvexPolygonShape3D).points
			if pts.is_empty():
				continue
			var box := AABB(cs.global_transform * pts[0], Vector3.ZERO)
			for p in pts:
				box = box.expand(cs.global_transform * p)
			if b.has_point(box.get_center()) and b.grow(0.12).encloses(box):
				cs.disabled = true

static func length(w: PackedVector3Array) -> float:
	var s := 0.0
	for i in range(1, w.size()):
		s += w[i].distance_to(w[i - 1])
	return s

## Somewhere one can walk to: found once, all through the map.
func places() -> PackedVector3Array:
	if spots.is_empty() and ready_ways():
		var tries := 0
		while spots.size() < 260 and tries < 1600:
			tries += 1
			var p := NavigationServer3D.map_get_random_point(_map, 1, true)
			var far := true
			for q in spots:
				if q.distance_squared_to(p) < 1.7:
					far = false
					break
			if far and not path(spawn["pos"], p).is_empty():
				spots.append(p)
	return spots

## The light in the air at p (linear, before the camera's weight).
func light_at(p: Vector3) -> Color:
	var i := Vector3i.ZERO
	var f := Vector3.ZERO
	for w in 3:
		var g: PackedFloat32Array = _ax[w]
		i[w] = clampi(g.bsearch(p[w], false) - 1, 0, g.size() - 2)
		f[w] = clampf((p[w] - g[i[w]]) / (g[i[w] + 1] - g[i[w]]), 0.0, 1.0)
	var n := Vector3i(_ax[0].size(), _ax[1].size(), _ax[2].size())
	var s := Vector3.ZERO
	for c in 8:
		var o := Vector3i(c & 1, c >> 1 & 1, c >> 2)
		var j := i + o
		var w := (f.x if o.x else 1.0 - f.x) * (f.y if o.y else 1.0 - f.y) * (f.z if o.z else 1.0 - f.z)
		s += _air[(j.x * n.y + j.y) * n.z + j.z] * w
	return Color(s.x, s.y, s.z) + (kind["least"] as Color)

## The plan of the floor at height y, for the radar: [picture, x0 z0 width depth]. Drawn once from the ways.
const PX := 0.2
var _plans := {} # for each metre and a half of height
var _drawing := {} # -> the task that is drawing it
var _band := 0
## (On another thread: where the ground rises and falls there is another at every metre and a half, and each stopped
## the game for a quarter of a second or more. That above and that below are drawn before they are needed.)
func plan(y: float) -> Array:
	var k := roundi(y / 1.5)
	for q: int in _drawing.keys():
		if WorkerThreadPool.is_task_completed(_drawing[q][0]):
			WorkerThreadPool.wait_for_task_completion(_drawing[q][0])
			_plans[q] = [_drawing[q][1][0], Vector4(box.position.x, box.position.z, ceili(box.size.x / PX) * PX, ceili(box.size.z / PX) * PX)]
			_drawing.erase(q)
	if _plans.has(k) and k != _band:
		_band = k
		for q: int in _plans.keys():
			if absi(q - k) > 2:
				_plans.erase(q)
	if _drawing.is_empty():
		for q: int in [k, k + 1, k - 1]:
			if not _plans.has(q):
				var nm: NavigationMesh = get_meta("ways", (get_node("Ways") as NavigationRegion3D).navigation_mesh)
				var out := []
				_drawing[q] = [WorkerThreadPool.add_task(_plan.bind(nm, q * 1.5, out), false, "plan"), out]
				break
	return _plans.get(k, _plans.get(_band, []))

func _exit_tree() -> void:
	for q: Array in _seeking.values():
		WorkerThreadPool.wait_for_task_completion(q[0])
	_seeking.clear()
	for q: int in _drawing:
		WorkerThreadPool.wait_for_task_completion(_drawing[q][0])
	_drawing.clear()
	_unpatch()

func _plan(nm: NavigationMesh, y: float, out: Array) -> void:
	var v := nm.vertices
	var w := ceili(box.size.x / PX)
	var h := ceili(box.size.z / PX)
	var on := PackedByteArray()
	on.resize(w * h)
	for i in nm.get_polygon_count():
		var q := nm.get_polygon(i)
		for t in range(1, q.size() - 1):
			var a := v[q[0]]
			var b := v[q[t]]
			var c := v[q[t + 1]]
			if absf(minf(a.y, minf(b.y, c.y)) - y) > 1.6 and absf(maxf(a.y, maxf(b.y, c.y)) - y) > 1.6:
				continue
			var A := Vector2(a.x - box.position.x, a.z - box.position.z) / PX
			var B := Vector2(b.x - box.position.x, b.z - box.position.z) / PX
			var C := Vector2(c.x - box.position.x, c.z - box.position.z) / PX
			for j in range(maxi(0, floori(minf(A.y, minf(B.y, C.y)))), mini(h - 1, ceili(maxf(A.y, maxf(B.y, C.y)))) + 1):
				var x0 := INF
				var x1 := -INF
				for e: Array in [[A, B], [B, C], [C, A]]:
					var p: Vector2 = e[0]
					var r: Vector2 = e[1]
					if absf(r.y - p.y) < 1e-6:
						continue
					var f := (j + 0.5 - p.y) / (r.y - p.y)
					if f >= 0.0 and f <= 1.0:
						x0 = minf(x0, lerpf(p.x, r.x, f))
						x1 = maxf(x1, lerpf(p.x, r.x, f))
				for x in range(maxi(0, floori(x0)) if x0 < INF else 1, (mini(w - 1, floori(x1)) + 1) if x0 < INF else 1):
					on[j * w + x] = 1
	var img := Image.create(w, h, true, Image.FORMAT_RGBA8)
	img.fill(Color8(120, 128, 124, 0))
	for j in range(1, h - 1): # (what cannot be walked on, near what can: the walls)
		for i in range(1, w - 1):
			if on[j * w + i]:
				continue
			var by := false
			var close := false
			for d in range(1, 4):
				var got := on[maxi(j - d, 0) * w + i] + on[mini(j + d, h - 1) * w + i] + on[j * w + maxi(i - d, 0)] + on[j * w + mini(i + d, w - 1)] > 0
				close = close or got
				if d == 1:
					by = got
			if close:
				img.set_pixel(i, j, Color8(196, 204, 196, 235) if by else Color8(120, 128, 124, 150))
	img.generate_mipmaps()
	out.append(ImageTexture.create_from_image(img)) # (sent to the card from here too: it was twenty thousandths of the game's)
