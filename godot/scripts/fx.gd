class_name Fx
extends Node3D
## What a shot leaves behind (the web game's effects.js, redrawn): smoke lit through by the
## lamps, sparks that bounce, water and grit off the soaked apron, blood that falls and
## stains, holes in the steel, streaks of rounds in flight. Every kind is one draw call.

static var I: Fx

const QUAY_Z := -70.0
const PUFFS := 420
const DROPS := 700
const SPARKS := 500
const STREAKS := 64
const DECALS := 512
const K_METAL := 0.0
const K_GROUND := 1.0
const K_BLOOD := 2.0
const K_SCORCH := 3.0
const K_POOL := 4.0

class Puff:
	var p: Vector3
	var v: Vector3
	var age := 0.0
	var life := 1.0
	var s0 := 0.1
	var s1 := 1.0
	var grow := 0.0 # seconds to full size (0: over its life)
	var hold := 0.0 # share of its life at full
	var c: Vector3
	var a := 0.5
	var rot := 0.0
	var spin := 0.0
	var drag := 3.0
	var rise := 0.0
	var heat := 0.0
	var cool := 6.0
	var seed := 0.0
	var fade := 0.03 # seconds to come in

class Bit:
	var p: Vector3
	var v: Vector3
	var age := 0.0
	var life := 1.0
	var size := 0.01
	var c: Vector3
	var a := 1.0
	var stretch := 0.02
	var water := 0.0
	var blood := 0.0 # the stain it leaves where it lands (m)

class Spark:
	var p: Vector3
	var v: Vector3
	var age := 0.0
	var life := 0.4
	var hot := 1.0
	var size := 0.012

var puffs: Array[Puff] = []
var bits: Array[Bit] = []
var sparks: Array[Spark] = []
var streaks: Array = [] # [head, tail vector, width, colour, gain], set anew every frame
var _puff_mm: MultiMesh
var _bit_mm: MultiMesh
var _spark_mm: MultiMesh
var _streak_mm: MultiMesh
var _decal_mm: MultiMesh
var _decal_mat: ShaderMaterial
var _decal_n := 0
var _t := 0.0
var wind := Vector3(0.483, 0, 1.335) * 0.35
var _flash_light: OmniLight3D
var _flash_k := 0.0
var _fogs := [] # [Air.Blob, age, life, density, radius]

func _ready() -> void:
	I = self
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/smoke6.gdshader")
	sm.set_shader_parameter("ta", load("res://textures/smoke_a.png"))
	sm.set_shader_parameter("tb", load("res://textures/smoke_b.png"))
	_puff_mm = _layer(PUFFS, sm, 2)
	var dm := ShaderMaterial.new()
	dm.shader = load("res://shaders/drop.gdshader")
	_bit_mm = _layer(DROPS, dm, 1)
	var km := ShaderMaterial.new()
	km.shader = load("res://shaders/streak.gdshader")
	_spark_mm = _layer(SPARKS, km, 3)
	_streak_mm = _layer(STREAKS, km, 3)
	_decal_mat = ShaderMaterial.new()
	_decal_mat.shader = load("res://shaders/decal.gdshader")
	_decal_mm = _layer(DECALS, _decal_mat, 0)
	_flash_light = OmniLight3D.new()
	_flash_light.light_color = Color(1.0, 0.62, 0.32)
	Weigh.add(_flash_light)
	_flash_light.omni_range = 45.0
	_flash_light.omni_attenuation = 1.4
	_flash_light.shadow_enabled = true
	_flash_light.light_volumetric_fog_energy = 0.8
	_flash_light.visible = false
	add_child(_flash_light)
	Rain.sparks.append(_flash_light)

func _layer(n: int, mat: ShaderMaterial, prio: int) -> MultiMesh:
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = q
	mm.instance_count = n
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mat.render_priority = prio
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-400, -20, -400), Vector3(800, 120, 800))
	add_child(mi)
	return mm

static func rv(a: float, b: float) -> Vector3:
	return Vector3(randf_range(a, b), randf_range(a, b), randf_range(a, b))

static func ground_at(z: float) -> float:
	return -3.0 if z < QUAY_Z else 0.0

# ---------------------------------------------------------------- the pieces
func puff(p: Vector3, v: Vector3, s0: float, s1: float, c: Vector3, a: float, life: float, drag := 3.0, heat := 0.0) -> Puff:
	if puffs.size() >= PUFFS:
		puffs.remove_at(0)
	var o := Puff.new()
	o.p = p
	o.v = v
	o.s0 = s0
	o.s1 = s1
	o.c = c
	o.a = a
	o.life = life
	o.drag = drag
	o.heat = heat
	o.rot = randf() * TAU
	o.spin = randf_range(-0.6, 0.6)
	o.seed = randf()
	puffs.append(o)
	return o

func bit(p: Vector3, v: Vector3, size: float, c: Vector3, a: float, life: float, water := 0.0, blood := 0.0) -> void:
	if bits.size() >= DROPS:
		bits.remove_at(0)
	var o := Bit.new()
	o.p = p
	o.v = v
	o.size = size
	o.c = c
	o.a = a
	o.life = life
	o.water = water
	o.blood = blood
	bits.append(o)

func spark(p: Vector3, v: Vector3, life: float, hot := 1.0, size := 0.006) -> void:
	if sparks.size() >= SPARKS:
		sparks.remove_at(0)
	var o := Spark.new()
	o.p = p
	o.v = v
	o.life = life
	o.hot = hot
	o.size = size
	sparks.append(o)

func decal(kind: float, p: Vector3, n: Vector3, size: float) -> void:
	var i := _decal_n % DECALS
	_decal_n += 1
	var b := Basis(Rig.arc(Vector3.BACK, n)) * Basis(Vector3.BACK, 0.0 if kind == K_METAL and absf(n.y) < 0.5 else randf() * TAU)
	if kind == K_METAL and absf(n.y) < 0.5: # (upright, so the rust runs down)
		var x := Vector3.UP.cross(n).normalized()
		b = Basis(x, n.cross(x), n)
	_decal_mm.set_instance_transform(i, Transform3D(b.scaled_local(Vector3(size, size, 1)), p + n * 0.004))
	_decal_mm.set_instance_custom_data(i, Color(kind, randf() * 10.0, _t, 0))
	_decal_mm.set_instance_color(i, Color.WHITE)
	_decal_mm.visible_instance_count = mini(DECALS, _decal_n)

func clear() -> void:
	puffs.clear()
	bits.clear()
	sparks.clear()
	_decal_n = 0
	_decal_mm.visible_instance_count = 0
	for f in _fogs:
		Air.gone(f[0])
	_fogs.clear()

## Smoke in the air itself that swells and thins (only where the renderer has volumetric fog).
func fog(p: Vector3, radius: float, density: float, life: float, grey := 0.8, h := 0.75, v := Vector3(0, 0.12, 0)) -> void:
	var b := Air.blob(grey, h)
	if b:
		b.p = p
		_fogs.append([b, 0.0, life, density, radius, v])

# ---------------------------------------------------------------- events
static func blood_c() -> Vector3:
	return Vector3(randf_range(0.26, 0.4), 0.012, 0.01)

## A round arriving at p, on a face whose normal is n. kind: metal, ground, body, head, wood, plastic.
func impact(p: Vector3, n: Vector3, kind: String, dir: Vector3, k := 1.0, mark := true) -> void:
	var refl := dir.bounce(n)
	match kind:
		"metal":
			for i in int(randi_range(14, 26) * k):
				var v := (rv(-0.6, 0.6) + refl + n * 0.4).normalized() * randf_range(4, 17)
				spark(p, v, randf_range(0.12, 0.65), randf_range(1.2, 3.0), randf_range(0.0025, 0.006))
			spark(p + n * 0.01, n * 0.01, 0.05, 9.0, 0.07)
			puff(p + n * 0.05, n * randf_range(0.6, 1.2), 0.1, randf_range(0.7, 1.0), Vector3(0.5, 0.45, 0.4), 0.55, randf_range(0.8, 1.4))
			puff(p + n * 0.03, n * randf_range(1.5, 2.5) + refl, 0.05, 0.35, Vector3(0.6, 0.5, 0.4), 0.8, 0.35, 3.0, 1.0)
			for i in 6: # flakes of paint
				bit(p, (rv(-1, 1) + Vector3(0, 0.75, 0) + n) * randf_range(1, 3), randf_range(0.003, 0.007), Vector3(0.3, 0.28, 0.25), 1.0, 1.2)
			for i in 10: # the water on it, shaken off
				bit(p + n * 0.02, (rv(-1, 1) + n * 1.2) * randf_range(0.8, 2.6), randf_range(0.003, 0.008), Vector3(0.6, 0.65, 0.7), 0.7, 0.9, 1.0)
			if mark:
				decal(K_METAL, p, n, randf_range(0.075, 0.11))
		"ground":
			for i in 34: # the soaked apron thrown up in a crown
				var a := randf() * TAU
				var out := randf_range(0.4, 1.7)
				bit(p, Vector3(cos(a) * out, randf_range(2.0, 6.0), sin(a) * out) + refl * 1.2, randf_range(0.004, 0.012), Vector3(0.55, 0.6, 0.64), 0.8, 1.3, 1.0)
			for i in 9:
				bit(p, rv(-1, 1) + Vector3(0, randf_range(1.5, 4.0), 0) + refl * randf_range(0, 3), randf_range(0.004, 0.01), Vector3(0.22, 0.21, 0.2), 1.0, 1.4)
			puff(p + Vector3(0, 0.08, 0), Vector3(refl.x * 0.6, randf_range(0.8, 1.4), refl.z * 0.6), 0.1, randf_range(0.6, 1.0), Vector3(0.5, 0.52, 0.54), 0.5, randf_range(0.6, 1.1))
			puff(p + Vector3(0, 0.04, 0), Vector3(0, 0.4, 0), 0.06, 0.45, Vector3(0.32, 0.3, 0.28), 0.6, 1.6)
			if randf() < 0.3:
				for i in 5:
					spark(p, (refl + rv(-0.3, 0.3)).normalized() * randf_range(5, 12), randf_range(0.1, 0.3), 1.2, 0.003)
			if mark:
				decal(K_GROUND, p, n, randf_range(0.1, 0.17))
		"wood":
			for i in 14:
				bit(p, (rv(-1, 1) + n * 1.3) * randf_range(1, 4), randf_range(0.004, 0.012), Vector3(0.42, 0.3, 0.18), 1.0, 1.5)
			puff(p + n * 0.04, n, 0.08, 0.6, Vector3(0.45, 0.38, 0.3), 0.5, 0.9)
		"plastic":
			for i in 9:
				bit(p, (rv(-1, 1) + n) * randf_range(1, 3.5), randf_range(0.004, 0.01), Vector3(0.8, 0.25, 0.06), 1.0, 1.4)
			puff(p + n * 0.03, n * 0.6, 0.05, 0.35, Vector3(0.5, 0.45, 0.42), 0.35, 0.6)
		_:
			# flesh: a red mist that hangs a moment, drops thrown on through and back
			var head := kind == "head"
			var s := 1.6 if head else 1.0
			puff(p, dir * randf_range(0.6, 1.4), 0.1 * s, randf_range(0.5, 0.8) * s, blood_c(), 0.75, randf_range(0.35, 0.65), 5.0)
			puff(p, -dir * 0.5, 0.06, 0.28 * s, blood_c(), 0.55, 0.3, 6.0)
			for i in (36 if head else 22):
				var thru := randf() < 0.7
				var v := (rv(-0.5, 0.5) + Vector3(0, 0.2, 0) + dir * (1.0 if thru else -0.6)).normalized() * randf_range(1.5, 6.0) * (1.2 if thru else 0.6)
				bit(p, v, randf_range(0.004, 0.012), blood_c(), 0.95, 2.0, 0.6, randf_range(0.1, 0.28) if randf() < 0.4 else 0.0)

## A frag going off at p: the flash, the fireball, the fragments, the dust and the scorch.
func explosion(p: Vector3) -> void:
	var ground := p.y < 0.7
	_flash_light.position = p + Vector3(0, 0.7, 0)
	_flash_k = 60.0
	_flash_light.visible = true
	for i in 3:
		var f := puff(p + Vector3(0, 0.35, 0) + rv(-0.15, 0.15), Vector3(0, 0.5, 0), 1.0, 3.2, Vector3(0.5, 0.4, 0.3), 1.6, 0.16, 1.0, 34.0)
		f.cool = 9.0
	for i in 110:
		var v := Vector3(randf_range(-1, 1), randf_range(0.03 if ground else -1.0, 1), randf_range(-1, 1)).normalized() * randf_range(9, 48)
		spark(p + v * 0.004, v, randf_range(0.15, 0.95), randf_range(2, 5), randf_range(0.004, 0.012))
	for i in 12: # the fireball
		var f := puff(p + Vector3(randf_range(-0.4, 0.4), randf_range(0.1, 0.8), randf_range(-0.4, 0.4)), Vector3(randf_range(-3, 3), randf_range(1.5, 5), randf_range(-3, 3)), 0.5, randf_range(1.6, 2.8), Vector3(0.16, 0.14, 0.13), 1.6, randf_range(0.7, 1.3), 5.0, randf_range(9, 16))
		f.cool = randf_range(3.5, 6.0)
	for i in 22: # dust and black smoke, hanging a while
		var a := randf() * TAU
		var out := randf_range(1, 6)
		var f := puff(p + Vector3(randf_range(-0.3, 0.3), randf_range(0.2, 1.2), randf_range(-0.3, 0.3)), Vector3(cos(a) * out, randf_range(0.8, 4.0), sin(a) * out), 0.6, randf_range(2.4, 4.2), Vector3(0.3, 0.28, 0.26) if i % 2 else Vector3(0.1, 0.095, 0.09), 0.95, randf_range(4, 8), 2.6)
		f.grow = 1.2
		f.hold = 0.25
		f.rise = 0.25
	if ground:
		for i in 18: # the ring of spray the blast drives along the ground
			var a := (i + randf()) / 18.0 * TAU
			var f := puff(p + Vector3(cos(a), 0.12, sin(a)) * 0.4, Vector3(cos(a), 0.05, sin(a)) * randf_range(9, 13), 0.3, 1.7, Vector3(0.5, 0.52, 0.55), 0.6, randf_range(0.8, 1.4), 3.4)
			f.grow = 0.7
	for i in 120:
		var a := randf() * TAU
		var out := randf_range(1.5, 9)
		var wet := randf() < 0.6
		bit(p, Vector3(cos(a) * out, randf_range(2, 11), sin(a) * out), randf_range(0.006, 0.02), Vector3(0.55, 0.6, 0.64) if wet else Vector3(0.2, 0.19, 0.18), 0.9, randf_range(1.2, 2.4), 1.0 if wet else 0.0)
	if ground:
		decal(K_SCORCH, Vector3(p.x, ground_at(p.z), p.z), Vector3.UP, randf_range(2.2, 2.9))
	# what hangs after it: a column that climbs, and lobes thrown out of it, each coming apart in its own time
	fog(p + Vector3(0, 0.8, 0), randf_range(2.3, 2.9), 0.75, randf_range(6.5, 9.0), 0.3, 1.15, Vector3(0, 0.55, 0))
	var a0 := randf() * TAU
	for i in 3:
		var a := a0 + i * TAU / 3 + randf_range(-0.6, 0.6)
		var out := Vector3(cos(a), 0, sin(a))
		fog(p + out * randf_range(0.8, 1.7) + Vector3(0, randf_range(0.3, 1.5), 0), randf_range(1.5, 2.7), randf_range(0.35, 0.65), randf_range(4.0, 9.5), randf_range(0.3, 0.5), randf_range(0.55, 0.9), out * randf_range(0.2, 0.7) + Vector3(0, randf_range(0.05, 0.5), 0))

## A floodhead shot out at p: a blue-white arc, sparks and hot glass raining down.
func lamp_burst(p: Vector3) -> void:
	var f := puff(p, Vector3.ZERO, 1.0, 2.4, Vector3(0.45, 0.5, 0.6), 1.2, 0.14, 1.0, 40.0)
	f.cool = 8.0
	for i in 90:
		spark(p, Vector3(randf_range(-1, 1), randf_range(-0.8, 0.6), randf_range(-1, 1)).normalized() * randf_range(2, 11), randf_range(0.8, 2.6), randf_range(1.5, 4), randf_range(0.004, 0.012))
	for i in 40:
		bit(p, Vector3(randf_range(-3, 3), randf_range(-1, 2), randf_range(-3, 3)), randf_range(0.006, 0.02), Vector3(0.7, 0.75, 0.8), 0.9, 3.4, 1.0)
	puff(p, Vector3(randf_range(-0.5, 0.5), 0.3, randf_range(-0.5, 0.5)), 0.4, 2.4, Vector3(0.35, 0.34, 0.33), 0.6, 3.0, 1.0)

## Smoke curling from the muzzle after shots; heavier after a long burst.
func muzzle_smoke(p: Vector3, dir: Vector3, heat := 0.0) -> void:
	# (seen once the flash is over, not as a ball before it)
	puff(p, dir * randf_range(0.8, 2.2) + Vector3(0, 0.15, 0), 0.03, 0.28 + heat * 0.3, Vector3(0.62, 0.62, 0.64), 0.055 + heat * 0.08, randf_range(0.6, 1.0) + heat, 2.4).fade = 0.14

func enemy_muzzle(p: Vector3, dir: Vector3) -> void:
	puff(p, dir * 1.5 + Vector3(0, 0.2, 0), 0.08, 0.6, Vector3(0.55, 0.55, 0.56), 0.13, 0.9).fade = 0.12

func pool(p: Vector3) -> void:
	decal(K_POOL, Vector3(p.x, ground_at(p.z), p.z), Vector3.UP, randf_range(0.9, 1.5))

## The streak of a round in flight (called every frame it flies).
func streak(head: Vector3, tail: Vector3, width: float, c: Vector3, gain: float) -> void:
	if streaks.size() < STREAKS:
		streaks.append([head, tail, width, c, gain])

# ---------------------------------------------------------------- every frame
func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	_t += dt
	_decal_mat.set_shader_parameter("now", _t)
	if _flash_k > 0.0:
		_flash_k *= exp(-dt / 0.07)
		_flash_light.light_energy = _flash_k
		if _flash_k < 0.05:
			_flash_k = 0.0
			_flash_light.visible = false
	_do_puffs(dt)
	_do_bits(dt)
	_do_sparks(dt)
	var n := streaks.size()
	if n > 0 or _streak_mm.visible_instance_count > 0:
		for i in n:
			var s: Array = streaks[i]
			var t: Vector3 = s[1]
			_streak_mm.set_instance_transform(i, Transform3D(Basis(t, Vector3(s[2], s[4], 0), Vector3.ZERO), s[0]))
			var c: Vector3 = s[3]
			_streak_mm.set_instance_color(i, Color(c.x, c.y, c.z))
		_streak_mm.visible_instance_count = n
		streaks.clear()
	for i in range(_fogs.size() - 1, -1, -1):
		var f: Array = _fogs[i]
		f[1] += dt
		var u: float = f[1] / f[2]
		if u >= 1.0:
			Air.gone(f[0])
			_fogs.remove_at(i)
			continue
		var g := 1.0 - exp(-f[1] * 1.4)
		f[0].r = f[4] * (0.2 + 0.8 * g)
		f[0].p += wind * dt * 0.25 + f[5] * dt
		f[0].d = f[3] * minf(1.0, f[1] * 4.0) * pow(1.0 - u, 1.3)

func _do_puffs(dt: float) -> void:
	var n := puffs.size()
	if n == 0:
		if _puff_mm.visible_instance_count != 0:
			_puff_mm.visible_instance_count = 0
		return
	var cam := get_viewport().get_camera_3d()
	var eye := cam.global_position if cam else Vector3.ZERO
	var keep: Array[Puff] = []
	var keys := PackedInt64Array()
	for o in puffs:
		o.age += dt
		if o.age >= o.life:
			continue
		var w := wind * minf(1.0, o.age * 0.5)
		o.v = w + (o.v - w) * exp(-o.drag * dt)
		o.v.y += o.rise * dt
		o.p += o.v * dt
		if o.heat > 0.0:
			o.heat *= exp(-o.cool * dt)
		keys.append(int(minf(eye.distance_squared_to(o.p), 4e5) * 1000.0) << 12 | keep.size())
		keep.append(o)
	puffs = keep
	n = keep.size()
	keys.sort()
	var buf := PackedFloat32Array()
	buf.resize(PUFFS * 20)
	var at := 0
	for j in range(n - 1, -1, -1): # the farthest first
		var o: Puff = keep[keys[j] & 4095]
		var u := o.age / o.life
		var g := 1.0 - exp(-3.0 * (o.age / o.grow if o.grow > 0.0 else u * 1.6))
		var s := (o.s0 + (o.s1 - o.s0) * g) * 1.5
		var a := o.a * smoothstep(0.0, o.fade, o.age)
		if o.hold > 0.0:
			a *= 1.0 - smoothstep(o.hold, 1.0, u)
		else:
			a *= (1.0 - u) * (1.0 - u) * 1.2
		# (3x4, row by row, then the colour and the custom data)
		buf[at] = s
		buf[at + 3] = o.p.x
		buf[at + 4] = o.rot + o.spin * o.age
		buf[at + 7] = maxf(o.p.y, 0.02)
		buf[at + 11] = o.p.z
		buf[at + 12] = o.c.x
		buf[at + 13] = o.c.y
		buf[at + 14] = o.c.z
		buf[at + 15] = 1.0
		buf[at + 16] = minf(0.999, 0.05 + u * 0.9)
		buf[at + 17] = a
		buf[at + 18] = o.heat
		buf[at + 19] = o.seed
		at += 20
	_puff_mm.buffer = buf
	_puff_mm.visible_instance_count = n

func _do_bits(dt: float) -> void:
	if bits.is_empty():
		if _bit_mm.visible_instance_count != 0:
			_bit_mm.visible_instance_count = 0
		return
	var keep: Array[Bit] = []
	var buf := PackedFloat32Array()
	buf.resize(DROPS * 20)
	var at := 0
	for o in bits:
		o.age += dt
		if o.age >= o.life:
			continue
		o.v.y -= 9.81 * dt
		o.v *= 1.0 - 0.6 * dt
		o.p += o.v * dt
		var gy := ground_at(o.p.z)
		if o.p.y < gy:
			if o.blood > 0.0 and gy > -1.0:
				decal(K_BLOOD, Vector3(o.p.x, 0, o.p.z), Vector3.UP, o.blood)
			if o.water > 0.0 or o.v.y > -1.2:
				continue
			o.p.y = gy + 0.003
			o.v = Vector3(o.v.x * 0.5, -o.v.y * 0.3, o.v.z * 0.5)
		keep.append(o)
		var st := o.v * 0.012
		buf[at] = st.x
		buf[at + 1] = o.size
		buf[at + 3] = o.p.x
		buf[at + 4] = st.y
		buf[at + 5] = o.water
		buf[at + 7] = o.p.y
		buf[at + 8] = st.z
		buf[at + 11] = o.p.z
		buf[at + 12] = o.c.x
		buf[at + 13] = o.c.y
		buf[at + 14] = o.c.z
		buf[at + 15] = o.a * minf(1.0, (o.life - o.age) * 5.0)
		at += 20
	bits = keep
	_bit_mm.buffer = buf
	_bit_mm.visible_instance_count = keep.size()

func _do_sparks(dt: float) -> void:
	if sparks.is_empty():
		if _spark_mm.visible_instance_count != 0:
			_spark_mm.visible_instance_count = 0
		return
	var keep: Array[Spark] = []
	var buf := PackedFloat32Array()
	buf.resize(SPARKS * 20)
	var at := 0
	for o in sparks:
		o.age += dt
		if o.age >= o.life:
			continue
		o.v.y -= 9.81 * dt
		o.v *= exp(-1.6 * dt)
		o.p += o.v * dt
		if o.p.y < 0.004 and o.v.y < 0.0 and o.p.z > QUAY_Z:
			o.p.y = 0.004
			o.v = Vector3(o.v.x * 0.6, -o.v.y * randf_range(0.25, 0.5), o.v.z * 0.6)
			o.life -= 0.08
		keep.append(o)
		var u := 1.0 - o.age / o.life
		var tail := o.v * minf(0.02, o.age + 0.004)
		buf[at] = tail.x
		buf[at + 1] = o.size
		buf[at + 3] = o.p.x
		buf[at + 4] = tail.y
		buf[at + 5] = o.hot * 5.0 * u
		buf[at + 7] = o.p.y
		buf[at + 8] = tail.z
		buf[at + 11] = o.p.z
		# white-hot, then yellow, orange, a dull red
		buf[at + 12] = 1.0
		buf[at + 13] = 0.25 + 0.5 * u
		buf[at + 14] = 0.05 + 0.4 * u * u
		buf[at + 15] = 1.0
		at += 20
	sparks = keep
	_spark_mm.buffer = buf
	_spark_mm.visible_instance_count = keep.size()
