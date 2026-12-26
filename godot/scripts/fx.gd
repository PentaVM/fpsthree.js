class_name Fx
extends Node3D
## What a shot leaves behind (the web game's effects.js, redrawn): smoke lit through by the
## lamps, sparks that bounce, water and grit off the soaked apron, blood that falls and
## stains, holes in the steel, streaks of rounds in flight. Every kind is one draw call.

static var I: Fx

const QUAY_Z := -70.0
const PUFFS := 420
const DROPS := 1400
const SPARKS := 800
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
	var by: PackedFloat32Array # what it stands against: _by()

## What is thrown and then only falls: told to the shader once, as it is thrown (twenty numbers:
## fly.gdshaderinc), and never touched again.
class Thrown:
	var mm: MultiMesh
	var mat: ShaderMaterial
	var most := 0
	var buf := PackedFloat32Array()
	var n := 0
	var till := 0.0 # when the last of them is gone
	var fresh := false
	func _init(m: MultiMesh, mt: ShaderMaterial, k: int) -> void:
		mm = m
		mat = mt
		most = k
		buf.resize(k * 20)
	func put(p: Vector3, v: Vector3, a: float, b: float, life: float, c: Color, now: float, low := 0.0) -> void:
		var i := (n % most) * 20
		n += 1
		buf[i] = v.x
		buf[i + 1] = a
		buf[i + 3] = p.x
		buf[i + 4] = v.y
		buf[i + 5] = b
		buf[i + 7] = p.y
		buf[i + 8] = v.z
		buf[i + 9] = life
		buf[i + 11] = p.z
		buf[i + 12] = c.r
		buf[i + 13] = c.g
		buf[i + 14] = c.b
		buf[i + 15] = c.a
		buf[i + 16] = now
		buf[i + 17] = randf()
		buf[i + 18] = low
		till = maxf(till, now + life)
		fresh = true
	func step(now: float) -> void:
		if n == 0:
			return
		if now > till:
			clear()
			return
		mat.set_shader_parameter("now", now)
		if fresh:
			mm.buffer = buf
			mm.visible_instance_count = mini(n, most)
			fresh = false
	func clear() -> void:
		n = 0
		mm.visible_instance_count = 0
	func size() -> int:
		return mini(n, most)

var puffs: Array[Puff] = []
var bits: Thrown
var sparks: Thrown
var _stains := [] # [when, where, how wide]: the blood still in the air
var streaks: Array = [] # [head, tail vector, width, colour, gain], set anew every frame
var _puff_mm: MultiMesh
var _streak_mm: MultiMesh
var _decal_mm: MultiMesh
var _decal_mat: ShaderMaterial
var _decal_n := 0
var _all: Array[MultiMeshInstance3D] = []
var _t := 0.0
var wind := Vector3(0.483, 0, 1.335) * 0.35
var _flash_light: OmniLight3D # (a blast is rare, and the shadows it throws are half of it)
var _flash_k := 0.0
var _fogs := [] # [Air.Blob, age, life, density, radius]

func _ready() -> void:
	I = self
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/smoke6.gdshader")
	sm.set_shader_parameter("ta", load("res://textures/smoke_a.png"))
	sm.set_shader_parameter("tb", load("res://textures/smoke_b.png"))
	_puff_mm = _layer(PUFFS, sm, 2, Floods.PLAIN) # (the floods it reckons itself)
	Lit.feed(sm)
	var dm := ShaderMaterial.new()
	dm.shader = load("res://shaders/drop.gdshader")
	bits = Thrown.new(_layer(DROPS, dm, 1), dm, DROPS)
	var pm := ShaderMaterial.new()
	pm.shader = load("res://shaders/spark.gdshader")
	sparks = Thrown.new(_layer(SPARKS, pm, 3), pm, SPARKS)
	var km := ShaderMaterial.new()
	km.shader = load("res://shaders/streak.gdshader")
	_streak_mm = _layer(STREAKS, km, 3)
	_decal_mat = ShaderMaterial.new()
	_decal_mat.shader = load("res://shaders/decal.gdshader")
	_decal_mm = _layer(DECALS, _decal_mat, 0, Floods.PLAIN)
	_tables()
	Lit.feed(_decal_mat)
	_flash_light = OmniLight3D.new()
	_flash_light.light_color = Color(1.0, 0.62, 0.32)
	Weigh.add(_flash_light)
	_flash_light.omni_range = 45.0
	_flash_light.omni_attenuation = 1.4
	_flash_light.shadow_enabled = true
	_flash_light.visible = false
	add_child(_flash_light)
	Lit.sparks.append(_flash_light)

## What the stains are drawn by chance from: decal.gdshader.
func _tables() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 11
	var im := Image.create(256, 256, false, Image.FORMAT_RF)
	for y in 256:
		for x in 256:
			im.set_pixel(x, y, Color(r.randf(), 0, 0))
	im.convert(Image.FORMAT_RH)
	_decal_mat.set_shader_parameter("chance", ImageTexture.create_from_image(im))
	im = Image.create(11, 64, false, Image.FORMAT_RGBAF)
	for y in 64:
		for x in 11:
			var a := r.randf() * TAU
			var l := 0.25 + 0.68 * r.randf() * r.randf()
			im.set_pixel(x, y, Color(cos(a) * l, sin(a) * l, (0.05 + 0.12 * r.randf()) * (1.1 - l * 0.7)))
	_decal_mat.set_shader_parameter("arms_of", ImageTexture.create_from_image(im))

func _layer(n: int, mat: ShaderMaterial, prio: int, layers := 1) -> MultiMesh:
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
	mi.layers = layers
	mat.render_priority = prio
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-400, -20, -400), Vector3(800, 120, 800))
	add_child(mi)
	_all.append(mi)
	return mm

static func rv(a: float, b: float) -> Vector3:
	return Vector3(randf_range(a, b), randf_range(a, b), randf_range(a, b))

static var site: Site = null # (not the yard: it has floors)

static func ground_at(p: Vector3) -> float:
	if site:
		return site.floor_at(p).y - 0.02
	return -3.0 if p.z < QUAY_Z else 0.0

## The floor under p in a migrated map (never quite 0, which is the yard's), looked for once for all that is thrown from there.
var _under := Vector3.INF
var _under_y := 0.0
func _low(p: Vector3) -> float:
	if not site:
		return 0.0
	if p.distance_squared_to(_under) > 0.04:
		_under = p
		_under_y = ground_at(p) + 0.0001
	return _under_y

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
	o.by = _by(p)
	puffs.append(o)
	return o

## What smoke let go at p will lie against: the floor's height, and the two nearest walls (each the
## angle of its face and how far along that it stands). The smoke thins where it meets them, and reckons it from
## these (smoke6.gdshader): it asked the picture how deep it was before, which a phone pays dearly for.
const ROUND := 6
const FAR_OFF := 5.0
var _bys := [] # [where, when, what], the last few places
func _by(p: Vector3) -> PackedFloat32Array:
	for e: Array in _bys:
		if p.distance_squared_to(e[0]) < 0.12 and _t - float(e[1]) < 2.0:
			return e[2]
	var got := []
	for i in ROUND:
		var a := i * TAU / ROUND + 0.26
		var h := Phys.ray(self, p, p + Vector3(cos(a), 0, sin(a)) * FAR_OFF, Phys.SOLID)
		if h and absf(h["normal"].y) < 0.6:
			var n := Vector3(h["normal"].x, 0, h["normal"].z).normalized()
			var c: float = n.dot(h["position"])
			if not got.any(func(g: Array) -> bool: return absf(g[2] - c) < 0.05 and n.dot(Vector3(cos(g[1]), 0, sin(g[1]))) > 0.98):
				got.append([n.dot(p) - c, atan2(n.z, n.x), c, h["position"], n])
	got.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var o := PackedFloat32Array([_low(p), 0.0, -1e4, 0.0, -1e4])
	var k := 0
	for g: Array in got:
		# (a post or the end of a beam is no wall: it goes on to both sides)
		var side := Vector3(-g[4].z, 0, g[4].x) * 0.9
		if [side, -side].all(func(d: Vector3) -> bool:
				var h := Phys.ray(self, p, p + (g[3] + d - p) * 1.05, Phys.SOLID)
				return h and absf(g[4].dot(h["position"]) - g[2]) < 0.15):
			o[1 + k * 2] = g[1]
			o[2 + k * 2] = g[2]
			k += 1
			if k == 2:
				break
	_bys.push_front([p, _t, o])
	if _bys.size() > 12:
		_bys.resize(12)
	return o

## blood: the stain it leaves where it lands (m).
func bit(p: Vector3, v: Vector3, size: float, c: Vector3, a: float, life: float, water := 0.0, blood := 0.0) -> void:
	var low := _low(p)
	bits.put(p, v, size, water, life, Color(c.x, c.y, c.z, a), _t, low)
	p.y -= low
	if blood > 0.0 and p.y > 0.0:
		# (as fly.gdshaderinc has it)
		var k := 0.6
		var t := (v.y + sqrt(v.y * v.y + 19.62 * p.y)) / 9.81
		for i in 3:
			var e := exp(-k * t)
			t = maxf(0.0, t - (p.y + (v.y + 9.81 / k) * (1.0 - e) / k - 9.81 * t / k) / minf((v.y + 9.81 / k) * e - 9.81 / k, -1e-3))
		var far := (1.0 - exp(-k * t)) / k
		var z := p.z + v.z * far
		var q := Vector3(p.x + v.x * far, low, z)
		if t < life and (absf(_low(q + Vector3(0, 0.3, 0)) - low) < 0.05 if site else ground_at(q) > -1.0):
			_stains.append([_t + t, q, blood])

func spark(p: Vector3, v: Vector3, life: float, hot := 1.0, size := 0.006) -> void:
	sparks.put(p, v, size, hot, life, Color.WHITE, _t, _low(p))

func decal(kind: float, p: Vector3, n: Vector3, size: float) -> void:
	if _decal_n == 0:
		_decal_mat.set_shader_parameter("now", _t)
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
	_stains.clear()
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

## A round arriving at p, on a face whose normal is n. kind: metal, armor, ground, body, head, wood, plastic.
func impact(p: Vector3, n: Vector3, kind: String, dir: Vector3, k := 1.0, mark := true) -> void:
	var refl := dir.bounce(n)
	match kind:
		"metal":
			for i in int(randi_range(14, 26) * k):
				var v := (rv(-0.6, 0.6) + refl + n * 0.4).normalized() * randf_range(4, 17)
				spark(p, v, randf_range(0.12, 0.65), randf_range(1.2, 3.0), randf_range(0.0025, 0.006))
			spark(p + n * 0.01, n * 0.01, 0.05, 9.0, 0.07)
			puff(p + n * 0.05, n * randf_range(0.6, 1.2), 0.08, randf_range(0.5, 0.75), Vector3(0.5, 0.45, 0.4), 0.42, randf_range(0.55, 0.95))
			puff(p + n * 0.03, n * randf_range(1.5, 2.5) + refl, 0.04, 0.22, Vector3(0.6, 0.5, 0.4), 0.7, 0.25, 3.0, 1.0)
			for i in 6: # flakes of paint
				bit(p, (rv(-1, 1) + Vector3(0, 0.75, 0) + n) * randf_range(1, 3), randf_range(0.003, 0.007), Vector3(0.3, 0.28, 0.25), 1.0, 1.2)
			for i in (0 if site else 10): # the water on it, shaken off
				bit(p + n * 0.02, (rv(-1, 1) + n * 1.2) * randf_range(0.8, 2.6), randf_range(0.003, 0.008), Vector3(0.6, 0.65, 0.7), 0.7, 0.9, 1.0)
			if mark:
				decal(K_METAL, p, n, randf_range(0.075, 0.11))
		"armor":
			# a plate or a helmet takes it: a few sparks, a breath of cloth and dust, the rain shaken
			# off him; nothing that hides him from who is shooting
			for i in int(randi_range(3, 6) * k):
				spark(p, (rv(-0.7, 0.7) + refl * 0.6 + n * 0.6).normalized() * randf_range(3, 9), randf_range(0.06, 0.2), randf_range(1.0, 2.2), randf_range(0.002, 0.004))
			puff(p + n * 0.04, n * randf_range(0.5, 1.0), 0.04, randf_range(0.2, 0.3), Vector3(0.42, 0.4, 0.36), 0.34, randf_range(0.25, 0.4), 4.0)
			for i in (0 if site else 8):
				bit(p + n * 0.02, (rv(-1, 1) + n * 1.2) * randf_range(0.8, 2.6), randf_range(0.003, 0.007), Vector3(0.6, 0.65, 0.7), 0.7, 0.8, 1.0)
		"glass":
			for i in int(26 * k): # shards, that go on with the round and some back
				var on := randf() < 0.65
				bit(p, (rv(-0.6, 0.6) + (dir if on else -dir) * 1.2 + Vector3(0, 0.25, 0)) * randf_range(0.8, 4.5), randf_range(0.002, 0.008), Vector3(0.62, 0.74, 0.72), 0.75, 1.8, 0.8)
			for i in 7:
				spark(p, (rv(-0.7, 0.7) - dir).normalized() * randf_range(1.5, 5.0), randf_range(0.04, 0.1), 0.6, 0.002)
			puff(p, dir * randf_range(0.5, 1.2), 0.04, randf_range(0.2, 0.35), Vector3(0.66, 0.7, 0.7), 0.4, randf_range(0.3, 0.5), 4.0)
		"ground" when site != null: # plaster and brick, dry: it bursts out and hangs as dust
			for i in 26:
				bit(p + n * 0.01, (rv(-0.8, 0.8) + n * 1.1 + refl * 0.4) * randf_range(0.8, 5.0), randf_range(0.002, 0.009), Vector3(0.42, 0.4, 0.37) * randf_range(0.6, 1.2), 1.0, 1.7)
			puff(p + n * 0.05, n * randf_range(1.2, 2.4), 0.06, randf_range(0.5, 0.8), Vector3(0.5, 0.48, 0.45), 0.6, randf_range(0.7, 1.2), 4.0)
			puff(p + n * 0.1, n * 0.5 + rv(-0.3, 0.3), 0.12, randf_range(0.9, 1.4), Vector3(0.46, 0.44, 0.42), 0.3, randf_range(1.8, 3.0), 2.0)
			if randf() < 0.35:
				for i in 5:
					spark(p, (refl + rv(-0.3, 0.3)).normalized() * randf_range(5, 12), randf_range(0.1, 0.3), 1.2, 0.003)
			if mark:
				decal(K_GROUND, p, n, randf_range(0.07, 0.12))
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
	var ground := p.y - ground_at(p) < 0.7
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
		decal(K_SCORCH, Vector3(p.x, ground_at(p + Vector3(0, 0.3, 0)), p.z), Vector3.UP, randf_range(2.2, 2.9))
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

## The gas a round leaves, thrown ahead and gone at once (seen once the flash is over, not as a
## ball before it). thick: 1 for a rifle's.
func muzzle_gas(p: Vector3, dir: Vector3, thick: float) -> void:
	var o := puff(p + dir * 0.12, dir * randf_range(3.0, 5.0) + Vector3(0, 0.25, 0), 0.03, 0.12 + 0.14 * thick, Vector3(0.6, 0.6, 0.62), 0.045 * thick, randf_range(0.24, 0.36), 6.0)
	o.fade = 0.07

## The thread that climbs from a hot muzzle once the string is over. heat: 0..1.
func muzzle_smoke(p: Vector3, heat: float) -> void:
	var a := _t * 5.0
	var o := puff(p, Vector3(sin(a) * 0.035, randf_range(0.2, 0.28), cos(a * 0.8) * 0.035), 0.007, 0.05 + 0.05 * heat, Vector3(0.6, 0.6, 0.62), 0.05 + 0.09 * heat, randf_range(0.8, 1.2), 1.2)
	o.rise = 0.12
	o.fade = 0.05

func enemy_muzzle(p: Vector3, dir: Vector3) -> void:
	puff(p, dir * 2.5 + Vector3(0, 0.2, 0), 0.06, 0.38, Vector3(0.55, 0.55, 0.56), 0.07, 0.5, 4.0).fade = 0.08

func pool(p: Vector3) -> void:
	decal(K_POOL, Vector3(p.x, ground_at(p + Vector3(0, 0.3, 0)), p.z), Vector3.UP, randf_range(0.9, 1.5))

## The streak of a round in flight (called every frame it flies).
func streak(head: Vector3, tail: Vector3, width: float, c: Vector3, gain: float) -> void:
	if streaks.size() < STREAKS:
		streaks.append([head, tail, width, c, gain])

# ---------------------------------------------------------------- every frame
func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	_t += dt
	if _decal_n > 0:
		_decal_mat.set_shader_parameter("now", _t)
	if _flash_k > 0.0:
		_flash_k *= exp(-dt / 0.07)
		_flash_light.light_energy = _flash_k
		if _flash_k < 0.05:
			_flash_k = 0.0
			_flash_light.visible = false
	_do_puffs(dt)
	bits.step(_t)
	sparks.step(_t)
	for i in range(_stains.size() - 1, -1, -1):
		var s: Array = _stains[i]
		if _t >= s[0]:
			_stains.remove_at(i)
			decal(K_BLOOD, s[1], Vector3.UP, s[2])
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
	for mi in _all: # (with nothing in the air there is nothing to draw)
		var some := mi.multimesh.visible_instance_count > 0
		if mi.visible != some:
			mi.visible = some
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
	var keys := PackedInt64Array()
	keys.resize(n)
	var left := 0
	for i in n:
		var o := puffs[i]
		var age := o.age + dt
		o.age = age
		if age >= o.life:
			continue
		var w := wind * minf(1.0, age * 0.5)
		var v := w + (o.v - w) * exp(-o.drag * dt)
		v.y += o.rise * dt
		o.v = v
		var p := o.p + v * dt
		o.p = p
		if o.heat > 0.0:
			o.heat *= exp(-o.cool * dt)
		keys[left] = int(minf(eye.distance_squared_to(p), 4e5) * 1000.0) << 12 | left
		puffs[left] = o # (the gone let go of their places, the rest in the order they came)
		left += 1
	if left < n:
		puffs.resize(left)
		keys.resize(left)
		n = left
	keys.sort()
	var buf := PackedFloat32Array()
	buf.resize(PUFFS * 20)
	var at := 0
	for j in range(n - 1, -1, -1): # the farthest first
		var o := puffs[keys[j] & 4095]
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
		buf[at + 8] = o.by[0]
		buf[at + 1] = o.by[1]
		buf[at + 5] = o.by[2]
		buf[at + 9] = o.by[3]
		buf[at + 2] = o.by[4]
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
