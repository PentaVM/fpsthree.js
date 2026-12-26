class_name Herds
extends Node
## A forest's trees are drawn by the group, some of them at once: far away that is what costs least. But a group is drawn
## whole, those of it behind one's back too, and all with as many triangles as the nearest corner of the box about them
## asks for: among them, thirteen bushes were 270 000 corners of which not one was in the picture. So those that stand near
## are drawn a few at a time, or one by one if each is large, and the engine leaves out what is not in sight of these and
## gives each the triangles that its own distance asks for.
## And leaves are drawn twice (scripts/site.gd _twice), which saves lighting those that others hide: worth it where they
## fill the picture, not where each is a few points and has as many corners as ever. There they are drawn once.

const NEAR := 36.0 # m, to the box about the group
const AWAY := 42.0
const SOME := 5000 # triangles to a part, whole

class Group:
	var g: MultiMeshInstance3D
	var i: int # which of the map's pieces it is
	var box: AABB
	var parts: Array[RID] = []
	var near := false
	var once: Material # of leaves
	var leaves: Array[Bit] = [] # its parts, or itself

class Bit:
	var g: GeometryInstance3D
	var box: AABB
	var once := false

var _all: Array[Group] = []
var _seen: Seen
var _k := 0
var twice := 10.0 # m, from where leaves are drawn once (and then throw no shadow: scripts/main.gd has it further by night)
var _wait := 90 # (frames: the place is dressed first)
var off := false
static var I: Herds
static var _once := {} # a shader of leaves -> that which does it in one go

func setup(world: Node3D, seen: Seen) -> bool:
	_seen = seen
	I = self
	if not world.has_node("Still"):
		return false
	var all := Seen.pieces(world)
	for i in all.size():
		var once := _leaves(all[i])
		if once:
			var q := Group.new()
			q.i = -1
			q.box = Seen.whole(all[i], world) * Seen.box(all[i])
			q.once = once
			q.leaves = [_bit(all[i], q.box)]
			_all.append(q)
		var g := all[i] as MultiMeshInstance3D
		if g == null or g.multimesh == null or not g.multimesh.mesh is ArrayMesh or not g.visible:
			continue
		var many := 0
		for s in g.multimesh.mesh.get_surface_count():
			many += (g.multimesh.mesh as ArrayMesh).surface_get_array_index_len(s) / 3
		var each := maxi(1, roundi(SOME / float(maxi(many, 1))))
		if many < 400 or g.multimesh.instance_count <= each:
			continue
		var q := Group.new()
		q.g = g
		q.i = i
		q.box = Seen.whole(g, world) * Seen.box(g)
		q.once = once
		_split(q, each)
		_all.append(q)
	return not _all.is_empty()

## What a thing of leaves is drawn with from afar (null: it is not one).
static func _leaves(g: GeometryInstance3D) -> Material:
	var me: Mesh = g.mesh if g is MeshInstance3D else (g.multimesh.mesh if g is MultiMeshInstance3D and g.multimesh else null)
	if me == null or me.get_surface_count() != 1 or g.material_override or not g.visible:
		return null
	var m := (g.get_active_material(0) if g is MeshInstance3D else me.surface_get_material(0)) as ShaderMaterial
	if m == null or m.shader == null or m.next_pass == null or not m.shader.code.contains("#define CUT"):
		return null
	if not m.has_meta("once"):
		if not _once.has(m.shader.code):
			var s := Shader.new()
			s.code = m.shader.code.replace("#define CUT", "#define CUT\n#define ONCE")
			_once[m.shader.code] = s
		var o: ShaderMaterial = m.duplicate()
		o.next_pass = null
		o.shader = _once[m.shader.code]
		m.set_meta("once", o) # (scripts/near.gd changes its pictures with the other's)
	return m.get_meta("once")

static func _bit(g: GeometryInstance3D, box: AABB) -> Bit:
	var b := Bit.new()
	b.g = g
	b.box = box
	return b

## Back to how they were (the engine's light: scripts/site.gd).
func plain() -> void:
	for q in _all:
		for b in q.leaves:
			b.g.material_override = null
		q.leaves = []

func _split(q: Group, each: int) -> void:
	var m := q.g.multimesh
	var b := m.buffer
	var wide := b.size() / m.instance_count
	var at := range(m.instance_count)
	for some: Array in _halves(at, m, each):
		var n := MultiMesh.new()
		n.transform_format = m.transform_format
		n.use_colors = m.use_colors
		n.use_custom_data = m.use_custom_data
		n.mesh = m.mesh
		n.instance_count = some.size()
		var o := PackedFloat32Array()
		for i: int in some:
			o.append_array(b.slice(i * wide, (i + 1) * wide))
		n.buffer = o
		var g := MultiMeshInstance3D.new()
		g.multimesh = n
		g.material_override = q.g.material_override
		g.layers = q.g.layers
		g.cast_shadow = q.g.cast_shadow
		g.lod_bias = q.g.lod_bias
		g.gi_mode = q.g.gi_mode
		g.extra_cull_margin = q.g.extra_cull_margin
		g.sorting_offset = q.g.sorting_offset
		g.set_meta("made", true)
		add_child(g)
		g.global_transform = q.g.global_transform
		RenderingServer.instance_set_visible(g.get_instance(), false)
		q.parts.append(g.get_instance())
		if q.once:
			q.leaves.append(_bit(g, g.global_transform * g.multimesh.get_aabb()))

## Halved across the longer way until no part has more than so many.
static func _halves(at: Array, m: MultiMesh, each: int) -> Array:
	if at.size() <= each:
		return [at]
	var box := AABB(m.get_instance_transform(at[0]).origin, Vector3.ZERO)
	for i: int in at:
		box = box.expand(m.get_instance_transform(i).origin)
	var way := 0 if box.size.x > box.size.z else 2
	at.sort_custom(func(a: int, b: int) -> bool: return m.get_instance_transform(a).origin[way] < m.get_instance_transform(b).origin[way])
	return _halves(at.slice(0, at.size() / 2), m, each) + _halves(at.slice(at.size() / 2), m, each)

## All of them at once (behind the loading screen).
func now() -> void:
	_wait = 0
	for q in _all:
		_look(q)

func _process(_dt: float) -> void:
	if _wait > 0:
		_wait -= 1
		return
	for k in mini(12, _all.size()):
		_k = (_k + 1) % _all.size()
		_look(_all[_k])

func _look(q: Group) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye := cam.global_position
	if q.near or q.i < 0:
		for b in q.leaves:
			var far := not off and eye.distance_to(eye.clamp(b.box.position, b.box.end)) > (twice if b.once else twice + 2.0)
			if far != b.once:
				b.once = far
				b.g.material_override = q.once if far else null
	if q.i < 0:
		return
	var near := not off and eye.distance_to(eye.clamp(q.box.position, q.box.end)) < (AWAY if q.near else NEAR)
	if near == q.near:
		return
	q.near = near
	var on := true
	if _seen:
		on = _seen.shown(q.i)
		_seen.stands_for(q.i, q.parts if near else ([q.g.get_instance()] as Array[RID]))
	RenderingServer.instance_set_visible(q.g.get_instance(), on and not near)
	for r in q.parts:
		RenderingServer.instance_set_visible(r, on and near)
