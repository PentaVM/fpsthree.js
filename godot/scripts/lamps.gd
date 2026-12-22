class_name Lamps
extends Node3D
## Floodheads that can be shot out (the web game's lamps.js): three rounds in a head and it
## dies with a burst: its spot, its halo, its glow in the rain. The yard there goes dark,
## and a soldier looking into the dark sees less far.

const HITS := 3
const MAST_H := 35.0

class Head:
	var i := 0
	var pos: Vector3
	var cd := 1.0
	var hp := HITS
	var out := false
	var flicker := 0.0
	var light: SpotLight3D
	var halo: MeshInstance3D
	var energy := 1.0
	var glass: MeshInstance3D

var heads: Array[Head] = []
var halide: Array[Node3D] = []
static var _dead: Material
var on := true # (by day they are out: weather.gd)

## world: the yard (world.gd), its spots and halos in the lamp list's order.
func setup(world: Node3D) -> void:
	var spots := []
	var halos := []
	for c in world.get_children():
		if c is SpotLight3D:
			spots.append(c)
		elif c is MeshInstance3D and c.material_override is ShaderMaterial and c.material_override.shader == world.SH_HALO:
			halos.append(c)
	for i in world.lamp_list.size():
		var l: Dictionary = world.lamp_list[i]
		if l["kind"] == "halide":
			halide.append(spots[i]) # (the crane's own)
			if i < halos.size():
				halide.append(halos[i])
			continue
		var h := Head.new()
		h.i = i
		h.pos = Vector3(l["pos"][0], l["pos"][1], l["pos"][2])
		h.cd = float(l["cd"])
		h.light = spots[i]
		h.halo = halos[i] if i < halos.size() else null
		h.energy = h.light.light_energy
		heads.append(h)

func _power(h: Head, k: float) -> void:
	if not on:
		k = 0.0
	h.light.light_energy = h.energy * k
	h.light.visible = k > 0.001
	if h.halo:
		h.halo.visible = k > 0.001
		(h.halo.material_override as ShaderMaterial).set_shader_parameter("gain", k)

## The head a round from o along d (unit) meets before max_t: [head, t] or [].
func raycast(o: Vector3, d: Vector3, max_t: float) -> Array:
	var best: Head = null
	var bt := max_t
	for h in heads:
		if h.out:
			continue
		var b := AABB(Vector3(h.pos.x - 2.1, MAST_H - 1.6, h.pos.z - 2.6), Vector3(4.2, 1.9, 5.2))
		var hit: Variant = b.intersects_segment(o, o + d * bt)
		if hit != null:
			bt = o.distance_to(hit)
			best = h
	return [best, bt] if best else []

## A round into head h at p. True when it puts it out.
func shoot(h: Head, p: Vector3) -> bool:
	if h.out:
		return false
	h.hp -= 1
	Fx.I.impact(p, Vector3.DOWN, "metal", Vector3.UP, 1.0, false)
	Sfx.at("lamp_out", p, 4.0, randf_range(0.9, 1.1), 16.0)
	if h.hp > 0:
		h.flicker = 0.25
		_power(h, 0.55 + float(h.hp) / HITS * 0.45)
		return false
	h.out = true
	h.flicker = 0.6
	Fx.I.lamp_burst(Vector3(h.pos.x, MAST_H - 0.6, h.pos.z))
	h.glass = _dead_glass(h)
	add_child(h.glass)
	return true

## The dead glass: dark panels just over the lit ones.
func _dead_glass(h: Head) -> MeshInstance3D:
	if _dead == null:
		_dead = Props.paint(Color(0.08, 0.09, 0.1), 0.2, 0.2, 0.0, 0.3)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var box := Props.bbox(Vector3(0.83, 0.57, 0.034))
	for a in [0.0, PI]:
		for row in 2:
			for col in range(-2, 3):
				var at := Vector3(h.pos.x + cos(a) * (1.59 + row * 0.25), MAST_H - 0.36 - row * 0.8, h.pos.z + col * 0.95)
				st.append_from(box, 0, Transform3D(Basis(Vector3.UP, -a + PI / 2) * Basis(Vector3.RIGHT, -0.95), at))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _dead
	return mi

## How much of its floodlight the apron at p still has, 0..1.
func light_at(p: Vector3) -> float:
	if not on:
		return 1.0
	var now := 0.0
	var full := 0.0
	for h in heads:
		var d2 := Vector2(p.x - h.pos.x, p.z - h.pos.z).length_squared()
		var w := (h.cd / 90000.0) * (900.0 / (d2 + 900.0))
		full += w
		if not h.out:
			now += w
	return now / full if full > 0.0 else 1.0

func _process(dt: float) -> void:
	for h in heads:
		if h.flicker <= 0.0:
			continue
		h.flicker -= dt
		if h.out:
			_power(h, 0.6 * randf() if h.flicker > 0.0 and randf() < 0.35 else 0.0)
			if h.flicker <= 0.0:
				_power(h, 0.0)
		else:
			_power(h, (0.55 + float(h.hp) / HITS * 0.45) * (0.3 if h.flicker > 0.0 and randf() < 0.4 else 1.0))

func reset() -> void:
	for h in heads:
		h.out = false
		h.hp = HITS
		h.flicker = 0.0
		if h.glass:
			h.glass.queue_free()
			h.glass = null
		_power(h, 1.0)

## All of them lit, or none; those shot out stay out.
func burn(lit: bool) -> void:
	on = lit
	for h in heads:
		if not h.out:
			_power(h, 0.55 + float(h.hp) / HITS * 0.45)
	for l in halide:
		l.visible = lit

func dark() -> int:
	return heads.filter(func(h: Head) -> bool: return h.out).size()
