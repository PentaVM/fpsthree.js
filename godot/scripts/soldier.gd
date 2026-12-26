class_name Soldier
extends Node3D
## An enemy as he is seen (soldiermodel.js): motion-capture legs, the trunk on springs that
## each hit kicks, the rifle in both hands, wounds that limp, hang and shake, the wounded
## man sat on the ground, his hit zones, his helmet and plates, and the fall, which the
## physics takes from the pose he was in. Its root stands at his feet, facing -z.

const SCALE := 1.03
const RIFLE_SCALE := 0.94
# zone: [dmg index (0 torso, 1 head, 2 limb), share]
const ZONES := {"head": [1, 1.0], "neck": [1, 0.8], "chest": [0, 1.08], "belly": [0, 0.95], "pelvis": [0, 0.9],
	"arm": [2, 0.9], "forearm": [2, 0.75], "thigh": [2, 1.05], "shin": [2, 0.85], "foot": [2, 0.6]}
const AXX := Vector3.RIGHT
const AXY := Vector3.UP
const AXZ := Vector3.BACK

class Spring:
	var x := 0.0
	var v := 0.0
	var to := 0.0
	var hold := 0.0
	var K := 80.0
	var C := 12.0
	func _init(k: float, c: float) -> void:
		K = k
		C = c

class Cap:
	var zone: String
	var part: String
	var side := 0.0
	var ba := 0
	var bb := 0
	var la: Vector3
	var lb: Vector3
	var r := 0.1
	var A: Vector3
	var B: Vector3

var wrapper: Node3D
var model: Node3D
var skel: Skeleton3D
var rig: Rig
var legs: Legs
var arm_l: Rig.Arm
var arm_r: Rig.Arm
var ragdoll: Ragdoll
var armor := Armor.new()
var rifle: Node3D # its holder (scaled)
var muzzle: Node3D
var flash: MuzzleFlash
var caps: Array[Cap] = []
var dead := false
var W := {"legL": 0.0, "legR": 0.0, "armL": 0.0, "armR": 0.0, "low": 0.0, "unarmed": false, "down": false}
var SP := {"pitch": Spring.new(95, 13), "twist": Spring.new(80, 11), "roll": Spring.new(90, 13), "nod": Spring.new(120, 12), "turn": Spring.new(100, 12),
	"knee": Spring.new(45, 11), "kneeL": Spring.new(45, 11), "kneeR": Spring.new(45, 11), "dip": Spring.new(40, 10)}
# (the same, at hand: they are asked at every frame by every man)
var _sp: Array[Spring] = []
var _k_pitch: Spring = SP["pitch"]
var _k_twist: Spring = SP["twist"]
var _k_roll: Spring = SP["roll"]
var _k_nod: Spring = SP["nod"]
var _k_turn: Spring = SP["turn"]
var _k_knee: Spring = SP["knee"]
var _k_knee_l: Spring = SP["kneeL"]
var _k_knee_r: Spring = SP["kneeR"]
var _k_dip: Spring = SP["dip"]
var _b_hip := 0
var _b_sp2 := 0
var _b_neck := 0
var _b_head := 0
var _b_clav_l := 0
var _b_clav_r := 0
var _head_up := 0 # what the head hangs on

var _s_aim := 0.0
var _s_flash := 0.0
var _s_recoil := 0.0
var _s_hurt := 0.0
var _s_hurt_dir := 0.0
var _s_breath := 0.0
var _s_down := 0.0
var _s_scoot := 0.0
var _s_twist := 0.0
var _s_turning := false
var _s_last_yaw := INF
var _posed := -1
var _helmets: Array[MeshInstance3D] = []
var _flying: RigidBody3D
var _loose_gun := false
var _pose_r := Rig.CURL_R
var _pose_l := Rig.CURL_L
# how he carries himself, as the player's own body does (hero.gd)
const POCKET := Vector3(-0.09, 0.01, -0.01) # the shoulder's pocket, from the right shoulder joint
const EYE := Vector3(-0.032, 0.085, 0.095) # the right eye from the head bone (m)
const BLADE := 0.34
const BLADE_READY := 0.16
const LOW_READY := 0.42
static var Q_LOW := Rig.eul(-LOW_READY, 0.06, 0.04)
static var Q_PORT := Rig.eul(-PORT_ANG.x, PORT_ANG.y, PORT_ANG.z)
static var Q_RELOAD := Rig.eul(-0.28, 0.25, 0.55)
static var Q_HIT := Rig.eul(0.6, 1.5, 0.35)
static var Q_BACK := Quaternion(Vector3.UP, PI) # (the model faces the other way)
static var Q_BACK_INV := Q_BACK.inverse()
const HUNCH := 0.16
const HEAD_DOWN := 0.34
const HEAD_TILT := 0.3
const PORT := Vector3(0.0, -0.16, -0.34)
const PORT_ANG := Vector3(0.5, 0.8, 0.55)
const RELOAD := Vector3(0.07, -0.1, -0.33)
var _s_run := 0.0
var _s_crouch := 0.0
var _s_slide := 0.0
var _s_tuck := 0.0
var _s_lean := 0.0
var _s_port := 0.0
var _s_ready := 0.0
var _slide: Gait.Pose
var _tuck: Gait.Pose
var _mag: Node3D # the one in the rifle
var _spare: Node3D # and the one in his hand while he changes it
var _mag_at: Vector3
var _mag_hold: Transform3D # his left hand round it
var _spine := PackedInt32Array() # the bones of his back, and how far each goes from the hips' turn to the chest's
const SPINE_K: Array[float] = [0.3, 0.62, 1.0]

func setup(seed := 0) -> void:
	Weapons.boot()
	_s_breath = seed * 3.1
	wrapper = Node3D.new()
	wrapper.rotation.y = PI
	wrapper.scale = Vector3.ONE * SCALE
	add_child(wrapper)
	model = Skins.model("res://assets/soldier.glb").instantiate()
	wrapper.add_child(model)
	rig = Rig.new(model, wrapper, Rig.CC)
	skel = rig.skel
	legs = Legs.new(rig)
	arm_l = rig.make_arm(Rig.CC, "L")
	arm_r = rig.make_arm(Rig.CC, "R")
	for k in ["waist", "sp1", "sp2"]:
		_spine.append(rig.B[k])
	for k: String in SP:
		_sp.append(SP[k])
	_b_hip = rig.B["hip"]
	_b_sp2 = rig.B["sp2"]
	_b_neck = rig.B["neck"]
	_b_head = rig.B["head"]
	_b_clav_l = rig.B["clavL"]
	_b_clav_r = rig.B["clavR"]
	_head_up = rig.parent[_b_head]
	_slide = Gait.sliding()
	_tuck = Gait.tucked()
	var shades := {}
	var box := AABB(Vector3(-1.6, -0.6, -1.6), Vector3(3.2, 3.2, 3.2))
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var m := n as MeshInstance3D
		var t := Transform3D.IDENTITY
		var k: Node = m
		while k != self:
			t = (k as Node3D).transform * t
			k = k.get_parent()
		m.custom_aabb = t.affine_inverse() * box
		if m.name.begins_with("LOD_"):
			# (the light model only casts his shadow: the same outline, a tenth of the work, and of
			# its eight pieces two are made: tools/bake_shade.gd)
			var part := "soldier_helmet" if m.get_active_material(0).resource_name == "Mark_Helmet1" else "soldier"
			m.visible = false
			m.queue_free()
			if shades.has(part):
				continue
			var s := Meld.shade(Meld.SHADES.get_meta(part), true)
			s.name = "Shade_" + part
			m.get_parent().add_child(s)
			s.transform = m.transform
			s.skin = m.skin
			s.skeleton = m.skeleton
			s.custom_aabb = m.custom_aabb
			shades[part] = s
			if part == "soldier_helmet":
				_helmets.append(s)
			continue
		else:
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			Looks.body(m)
		for i in m.mesh.get_surface_count():
			var mat := m.get_active_material(i)
			if mat and mat.resource_name == "Mark_Helmet1":
				_helmets.append(m)
				break
	var g := Weapons.make("ar15")
	for n in ["scope", "suppressor"]:
		if g[n]:
			g[n].get_parent().remove_child(g[n])
			g[n].queue_free()
	g["on"] = {}
	Mounts._add(g, "sight", "holo", Mounts._rail("ar15", -0.055).scaled_local(Vector3.ONE * Mounts.HOLO_SIZE))
	_mag_at = Weapons.data["ar15"]["magCenter0"]
	var kit: Dictionary = Weapons.data["ar15"]
	var grip: Transform3D = kit["grip"]["mag"]
	var turned := grip.basis.orthonormalized()
	_mag_hold = Transform3D(turned, grip.origin / float(kit["scale"]) + turned.y * (Hero.KNUCKLE - (rig.rest_p[arm_l.fingers[1][0]] - rig.rest_p[arm_l.H]).length() * rig.unit))
	_mag = Node3D.new()
	var mag: Node3D = g["mag"]
	mag.get_parent().remove_child(mag)
	_mag.add_child(mag)
	mag.position = Vector3.ZERO
	_mag.position = _mag_at
	Meld.fuse(_mag, "ar15's magazine")
	_spare = _mag.duplicate()
	_spare.visible = false
	add_child(_spare)
	Meld.fuse(g["root"], "ar15 of a soldier") # (nothing else on it moves in his hands)
	rifle = Node3D.new()
	rifle.name = "Rifle"
	rifle.scale = Vector3.ONE * RIFLE_SCALE
	rifle.add_child(g["root"])
	rifle.add_child(_mag)
	add_child(rifle)
	muzzle = Node3D.new()
	muzzle.position = Weapons.RIFLE["barrel"]
	rifle.add_child(muzzle)
	flash = MuzzleFlash.new()
	flash.size = 2.1 # (seen from afar: who shoots at you has to be seen)
	flash.power = 0.8
	muzzle.add_child(flash)
	_make_zones()

func _make_zones() -> void:
	var B := rig.B
	var u := rig.unit
	var P := rig.rest_p
	var off := func(p: Vector3, up: float, f: float) -> Vector3: return p + Vector3(0, up / u, f / u)
	var cap := func(zone: String, side: float, ba: int, pa: Vector3, bb: int, pb: Vector3, r: float, part := "") -> void:
		var c := Cap.new()
		c.zone = zone
		c.part = part if part != "" else zone
		c.side = side
		c.ba = ba
		c.bb = bb
		c.la = skel.get_bone_global_rest(ba).affine_inverse() * (rig.K.affine_inverse() * pa)
		c.lb = skel.get_bone_global_rest(bb).affine_inverse() * (rig.K.affine_inverse() * pb)
		c.r = r
		caps.append(c)
	var hip := P[B["hip"]]
	var waist := P[B["waist"]]
	var sp2 := P[B["sp2"]]
	var head := P[B["head"]]
	var s_l := P[arm_l.S]
	var s_r := P[arm_r.S]
	var nb := (s_l + s_r) * 0.5
	cap.call("head", 0.0, B["head"], off.call(head, 0.1, 0.02), B["head"], off.call(head, 0.1, 0.02), 0.118)
	cap.call("neck", 0.0, B["sp2"], off.call(nb, 0.02, 0.0), B["head"], off.call(head, 0.03, 0.0), 0.062)
	cap.call("chest", 0.0, B["sp2"], off.call(sp2, 0.0, 0.02), B["sp2"], off.call(nb, -0.01, 0.01), 0.165)
	cap.call("chest", 0.0, B["sp2"], off.call(s_l, 0.01, 0.0), B["sp2"], off.call(s_r, 0.01, 0.0), 0.09, "shoulders")
	cap.call("belly", 0.0, B["waist"], off.call(waist, 0.0, 0.02), B["sp2"], off.call(sp2, -0.02, 0.02), 0.15)
	cap.call("pelvis", 0.0, B["hip"], hip, B["waist"], waist, 0.14)
	cap.call("pelvis", 0.0, B["hip"], off.call(P[B["thighL"]], 0.02, 0.0), B["hip"], off.call(P[B["thighR"]], 0.02, 0.0), 0.115)
	for e in [[1.0, arm_l, "L"], [-1.0, arm_r, "R"]]:
		var arm: Rig.Arm = e[1]
		var S := P[arm.S]
		var E := P[arm.E]
		var H := P[arm.H]
		cap.call("arm", e[0], arm.S, S, arm.E, E, 0.056)
		cap.call("forearm", e[0], arm.E, E, arm.H, H + (H - E) * 0.4, 0.046)
		var bt: int = B["thigh" + e[2]]
		var bc: int = B["calf" + e[2]]
		var bf: int = B["foot" + e[2]]
		cap.call("thigh", e[0], bt, P[bt], bc, P[bc], 0.088)
		cap.call("shin", e[0], bc, P[bc], bf, P[bf], 0.064)
		cap.call("foot", e[0], bf, off.call(P[bf], -0.05, -0.02), bf, off.call(P[bf], -0.07, 0.13), 0.05)

static func ray_capsule(o: Vector3, d: Vector3, a: Vector3, b: Vector3, r: float) -> float:
	var ba := b - a
	var oa := o - a
	var baba := ba.dot(ba)
	var bard := ba.dot(d)
	var baoa := ba.dot(oa)
	var rdoa := d.dot(oa)
	var oaoa := oa.dot(oa)
	var A := baba - bard * bard
	var B := baba * rdoa - baoa * bard
	var C := baba * oaoa - baoa * baoa - r * r * baba
	var h := B * B - A * C
	if h < 0.0 and A > 1e-9:
		return -1.0
	var y: float
	if A > 1e-9:
		var t := (-B - sqrt(h)) / A
		y = baoa + t * bard
		if y > 0.0 and y < baba:
			return t
	else:
		y = 0.0 if bard > 0.0 else baba
	var c := o - (a if y <= 0.0 else b)
	B = d.dot(c)
	C = c.dot(c) - r * r
	h = B * B - C
	return -B - sqrt(h) if h > 0.0 else -1.0

## The first of his zones along a ray nearer than max_t: { t, zone, part, side, point, normal } or {}.
func hit_test(o: Vector3, d: Vector3, max_t: float) -> Dictionary:
	var fr := Engine.get_process_frames()
	if fr != _posed:
		_posed = fr
		var G := skel.global_transform
		for c in caps:
			c.A = G * (skel.get_bone_global_pose(c.ba) * c.la)
			c.B = G * (skel.get_bone_global_pose(c.bb) * c.lb)
	var best := max_t
	var found: Cap = null
	for c in caps:
		var t := ray_capsule(o, d, c.A, c.B, c.r)
		if t >= 0.0 and t < best:
			best = t
			found = c
	if found == null:
		return {}
	var p := o + d * best
	var ab := found.B - found.A
	var L := ab.length_squared()
	var u := clampf((p - found.A).dot(ab) / L, 0.0, 1.0) if L > 1e-9 else 0.0
	return {"t": best, "zone": found.zone, "part": found.part, "side": found.side, "point": p, "normal": (p - (found.A + ab * u)).normalized()}

func _springs(dt: float) -> void:
	for p in _sp:
		if p.hold <= 0.0 and absf(p.x) < 1e-7 and absf(p.v) < 1e-6: # (at rest: most of them, most of the time)
			p.x = 0.0
			p.v = 0.0
			continue
		p.hold = maxf(0.0, p.hold - dt)
		var to := p.to if p.hold > 0.0 else 0.0
		for i in 2:
			p.v += (p.K * (to - p.x) - p.C * p.v) * dt * 0.5
			p.x += p.v * dt * 0.5

func _kick(k: String, v: float, to := 0.0, hold := 0.0) -> void:
	var p: Spring = SP[k]
	p.v += v
	if hold > 0.0:
		p.to = maxf(p.to if p.hold > 0.0 else 0.0, to)
		p.hold = maxf(p.hold, hold)

static func _ease(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)

static func _leg_drop(c: float) -> float:
	return 0.45 * (1.0 - cos(0.75 * c)) + 0.43 * (1.0 - cos(0.35 * c))

static func _kneel_drop(g: float) -> float:
	return 0.88 - 0.5 * (0.45 * cos(0.1 * g) + 0.43 * cos(1.55 * g) + 0.45 * cos(1.35 * g) + 0.43 * cos(0.1 * g))

static func _q(axis: Vector3, a: float) -> Quaternion:
	return Quaternion(axis, a)

## vf, vs: his speed ahead and to his right (m/s); aim 0..1; pitch up/down (radians). o, as the
## player's body takes it: run, crouch, slide, tuck 0..1, lean -1..1 (+1 his right), reload 0..1
## (or less than 0), aim_at (world), climb (the edge his hand is on).
func update(dt: float, vf: float, vs: float, aim: float, pitch: float, o := {}) -> void:
	_s_flash = maxf(0.0, _s_flash - dt)
	flash.show_for(_s_flash)
	_s_recoil = maxf(0.0, _s_recoil - dt * 8.0)
	_s_hurt = maxf(0.0, _s_hurt - dt * 3.0)
	if dead:
		if ragdoll:
			ragdoll.pose()
		return
	var down: bool = W["down"]
	_s_down = minf(1.0, _s_down + dt * 2.2) if down else maxf(0.0, _s_down - dt * 1.5)
	var D := _ease(_s_down)
	var speed := Vector2(vf, vs).length()
	_s_scoot += dt * minf(1.0, (speed if down else 0.0) / 0.3) * 7.0
	var ru: float = o.get("reload", -1.0) if D < 0.01 and not W["unarmed"] else -1.0
	var reloading := ru >= 0.0
	if D > 0.0:
		aim = maxf(aim, D)
	_s_aim += (aim - _s_aim) * (1.0 - exp(-dt / 0.12))
	_s_run += (float(o.get("run", 0.0)) - _s_run) * (1.0 - exp(-dt / 0.15))
	_s_crouch += (float(o.get("crouch", 0.0)) - _s_crouch) * (1.0 - exp(-dt / 0.13))
	_s_slide += (float(o.get("slide", 0.0)) - _s_slide) * (1.0 - exp(-dt / 0.08))
	_s_tuck += (float(o.get("tuck", 0.0)) - _s_tuck) * (1.0 - exp(-dt / 0.06))
	_s_lean += (float(o.get("lean", 0.0)) - _s_lean) * (1.0 - exp(-dt / 0.14))
	var ready_to := 0.0 if reloading else _s_aim
	_s_ready += (ready_to - _s_ready) * (1.0 - exp(-dt / (0.08 if ready_to > _s_ready else 0.16)))
	var port_to := _s_run if not reloading and _s_aim < 0.4 else 0.0
	_s_port += (port_to - _s_port) * (1.0 - exp(-dt / 0.12))
	_s_breath += dt
	_springs(dt)
	var a := _ease(_s_ready)
	# turning on the spot: the feet follow in steps
	var yaw := global_rotation.y
	if _s_last_yaw == INF:
		_s_last_yaw = yaw
	var dy := wrapf(yaw - _s_last_yaw, -PI, PI)
	_s_last_yaw = yaw
	if speed > 0.3 or D > 0.1 or _s_slide > 0.05:
		_s_twist *= exp(-dt / 0.12)
		_s_turning = false
	else:
		_s_twist = clampf(_s_twist - dy, -1.2, 1.2)
		if absf(_s_twist) > 0.6:
			_s_turning = true
		if _s_turning:
			_s_twist *= exp(-dt / 0.13)
			if absf(_s_twist) < 0.06:
				_s_turning = false
	var step := clampf(absf(_s_twist) * 1.4, 0.0, 1.0) if _s_turning else 0.0
	# the hit that folds him, the knee he goes down on, the wound that keeps him low
	var fold := maxf(0.0, _k_knee.x)
	var bend_l := maxf(0.0, _k_knee_l.x)
	var bend_r := maxf(0.0, _k_knee_r.x)
	var kneel := minf(1.0, maxf(bend_l, bend_r))
	var leg_l: float = W["legL"]
	var leg_r: float = W["legR"]
	var low: float = W["low"]
	var crouch := clampf(maxf(_s_crouch, low * 0.9), 0.0, 1.0)
	var P := legs.gait.update(dt, -vs * (1.0 - D), (vf + step * 0.5) * (1.0 - D), crouch)
	Gait.turn(P, _s_twist)
	# a hurt leg: its stance hurried, its swing short and stiff, the hips dropping onto it
	var ph := P.phase * TAU
	var st_l := maxf(0.0, sin(ph))
	var st_r := maxf(0.0, -sin(ph))
	var hobble := (leg_l * st_l + leg_r * st_r) * P.move
	if leg_l + leg_r > 0.0:
		P.hip.y -= 0.085 * hobble
		P.hip.x += (0.05 * leg_l * st_l - 0.05 * leg_r * st_r) * P.move
		P.L.a.z *= 1.0 - 0.35 * leg_l
		P.R.a.z *= 1.0 - 0.35 * leg_r
	if _s_slide > 0.01:
		Legs.blend(P, _slide, _ease(_s_slide))
	if _s_tuck > 0.01:
		Legs.blend(P, _tuck, _s_tuck)
	P.hip.x -= _s_lean * 0.08 * (1.0 - D) # (his weight over the foot he leans on)
	legs.apply(P)
	var pelvis_q := legs.hq
	var pelvis_w := legs.hw
	var over := clampf(maxf(fold * 1.8, kneel * 1.6), 0.0, 1.0)
	if over > 0.01 or D > 0.01:
		_fold(over, crouch * 0.5 + fold * 0.62 * (1.0 - kneel), kneel, bend_l >= bend_r, D)
		pelvis_w = rig.world_q(_b_hip)
		pelvis_q = (pelvis_w * rig.rest_w[_b_hip].inverse()).normalized()
	# ---- the trunk: bladed behind the rifle, square at a run, over the clip's own chest; the hits on top
	var A := P.move
	var up := 1.0 - D
	var blade: float = (-(BLADE_READY + (BLADE - BLADE_READY) * a) * (1.0 - _s_port) - _s_port * 0.12) * up - 0.15 * D + _s_hurt * _s_hurt_dir * 0.3 + _k_twist.x
	var share := 0.55 + 0.2 * a
	var lean: float = (_s_run * 0.1 * (1.0 - a) + crouch * 0.16 + HUNCH * a + _s_hurt * 0.3 - _s_slide * 0.25 + _s_tuck * 0.3 + fold * 0.25 + kneel * 0.15 + low * 0.22 + (0.15 if W["unarmed"] else 0.0)) * up + _k_pitch.x - 0.8 * D
	var roll: float = -_s_lean * 0.38 * up + _k_roll.x + 0.3 * (leg_l * st_l - leg_r * st_r) * A + 0.18 * D
	var br := sin(_s_breath * 1.7) * 0.012 * (1.0 - 0.5 * a)
	var sway := (0.6 - 0.35 * a) * up * (1.0 - over)
	var chest := (_q(AXY, blade) * _q(AXX, -pitch * share * up + lean + br) * _q(AXZ, -roll) * Quaternion.IDENTITY.slerp(P.cq, sway)).normalized()
	var pb := pelvis_w
	for i in _spine.size():
		var b := _spine[i]
		var w := pelvis_q.slerp(chest, SPINE_K[i]) * rig.rest_w[b]
		rig.set_w(b, w, pb)
		pb = w
	var chest_w := pb
	# the head keeps the eyes level through the trunk's lean and down behind the sight, then takes its own snap
	var look := _q(AXY, -blade * 0.85 + _k_turn.x) * _q(AXX, -pitch * (1.0 - share) * up - lean * 0.6 + HEAD_DOWN * a * up + _k_nod.x) * _q(AXZ, roll * 0.6 + HEAD_TILT * a * up)
	var hd := (chest * look * Quaternion.IDENTITY.slerp(P.dq, 0.3 * (1.0 - a) * up)).normalized()
	var nq := chest.slerp(hd, 0.45) * rig.rest_w[_b_neck]
	rig.set_w(_b_neck, nq, chest_w)
	rig.set_w(_b_head, hd * rig.rest_w[_b_head], rig.world_q(_head_up))
	rig.set_w(_b_clav_r, chest * _q(AXY, 0.07 * a + 0.03) * _q(AXZ, -0.2 * a) * rig.rest_w[_b_clav_r], chest_w)
	rig.set_w(_b_clav_l, chest * _q(AXY, -(0.16 * a + 0.03)) * _q(AXZ, 0.04 * a) * rig.rest_w[_b_clav_l], chest_w)

	var chest_q := (Q_BACK * chest * Q_BACK_INV).normalized()
	var chest_p := rig.where(_b_sp2)
	var to_model := wrapper.transform.affine_inverse()
	if W["unarmed"]:
		# no rifle: the right arm hangs, the left hand holds the wound
		_hang(arm_r, -1.0, to_model)
		var at := rig.where(arm_r.S).lerp(rig.where(arm_r.E), 0.5) + Vector3(-0.02, 0, -0.07)
		rig.solve(arm_l, to_model, rig.where(arm_l.S), Rig.hand_frame(Vector3(1, -0.25, 0.2), Vector3(0.1, 0, 1), at), Vector3(-0.3, -1, -0.5), _pose_l)
		return
	# ---- the rifle: its butt in the shoulder's pocket and his eye behind the sight; under that at the low
	# ready, across the chest at a run, turned up to his hand for the magazine
	var butt: Vector3 = Weapons.RIFLE["butt"] * RIFLE_SCALE
	var ocular: Vector3 = (Weapons.RIFLE["ocular"] as Vector3) * RIFLE_SCALE
	var pocket := chest_q * POCKET + rig.where(arm_r.S)
	var aim_l: Vector3 = global_transform.affine_inverse() * (o["aim_at"] as Vector3) if o.get("aim_at") != null else Vector3(0, 1.4 + sin(pitch) * 10.0, -cos(pitch) * 10.0)
	var way := aim_l - pocket
	way.z = minf(way.z, -1.0)
	way.x = clampf(way.x, way.z * 0.9, -way.z * 0.9)
	var q_aim := Basis.looking_at(way, Vector3.UP).get_rotation_quaternion()
	way = way.normalized()
	var eye := wrapper.transform * (hd * (EYE / rig.unit) + rig.frame(_b_head).origin)
	var gp := pocket - q_aim * butt
	gp += (eye + way * 0.07 - (q_aim * ocular + gp)).limit_length(0.09) * 0.75
	gp += way * (-_s_recoil * 0.03)
	var q_low := q_aim * Q_LOW
	var pos := (pocket + chest_q * Vector3(0.01, -0.03, 0.02) - q_low * butt).lerp(gp, a)
	var gq := q_low.slerp(q_aim * Rig.eul(_s_recoil * 0.06, 0, 0), a)
	if _s_port > 1e-3:
		var k := _ease(_s_port)
		pos = pos.lerp(chest_q * PORT + chest_p, k)
		gq = gq.normalized().slerp((chest_q * Q_PORT).normalized(), k)
	if reloading:
		var k := sin(PI * clampf(ru * 1.15, 0.0, 1.0))
		pos = pos.lerp(chest_q * RELOAD + chest_p, k)
		gq = gq.normalized().slerp((chest_q * Q_RELOAD).normalized(), k)
	var hu: float = o.get("hit", -1.0)
	if hu >= 0.0 and D < 0.01: # (round with the hips, the butt first)
		var hk := _ease(minf(1.0, hu / 0.2)) * (1.0 - _ease(maxf(0.0, (hu - 0.45) / 0.55)))
		pos = pos.lerp(chest_q * Vector3(-0.02, 0.06, -0.3 - 0.26 * sin(PI * clampf((hu - 0.12) / 0.4, 0.0, 1.0))) + chest_p, hk)
		gq = gq.normalized().slerp((chest_q * Q_HIT).normalized(), hk)
	if D > 1e-3: # (sat on the ground, held in one hand)
		pos = pos.lerp(chest_q * Vector3(0.09, 0.14, -0.2) + chest_p, D)
		gq = gq.normalized().slerp((chest_q * Rig.eul(pitch * 0.6 - 0.8, -0.22, 0.0)).normalized(), D)
	var dip := maxf(0.0, _k_dip.x)
	if dip > 0.0:
		pos += chest_q * Vector3(0, -dip * 0.14, dip * 0.04)
		gq = gq.normalized() * Rig.eul(-dip * 0.7, dip * 0.25, 0.0)
	pos.y += sin(P.phase * TAU * 2.0) * 0.006 * A * (1.0 - a)
	var one: bool = W["armL"] >= 0.5 or D > 0.5
	if one and D < 0.5:
		pos += chest_q * Vector3(0.03, -0.05, 0)
	var shake: float = W["armR"] * 0.006 + (0.004 if one else 0.0)
	pos.x += sin(_s_breath * 23.0) * shake
	pos.y += sin(_s_breath * 31.0 + 1.0) * shake
	rifle.transform = Transform3D(Basis(gq.normalized()).scaled(Vector3.ONE * RIFLE_SCALE), pos)
	# ---- the hands
	var rm := rifle.transform
	var pole_r: Vector3 = chest_q * Vector3(0.55 + 0.2 * a, -0.75 + 0.3 * a, 0.3 - 0.2 * a)
	rig.solve(arm_r, to_model, rig.where(arm_r.S), rm * Rig.GRIP_R, pole_r if D < 0.5 else Vector3(0.4, -1, 0.15), Rig.CURL_RFIRE if _s_flash > 0.0 else _pose_r)
	var out := reloading and ru >= 0.12 and ru < 0.8
	_mag.visible = not out
	_spare.visible = out
	if D > 0.5:
		# the left hand flat on the ground behind him, the arm propping him up
		var s0 := rig.where(arm_l.S)
		rig.solve(arm_l, to_model, s0, Rig.hand_frame(Vector3(-0.35, 0, 1), Vector3(0, -1, 0), Vector3(s0.x - 0.16, 0.035, s0.z + 0.18)), Vector3(s0.x - 0.6, s0.y + 0.1, s0.z + 0.5), Rig.CURL_OPEN)
	elif W["armL"] >= 0.5:
		_hang(arm_l, 1.0, to_model)
		_mag.visible = true
		_spare.visible = false
	else:
		var hl := rm * Rig.GRIP_LNEAR
		var pose := _pose_l
		if reloading:
			var x := _change(ru, rm, chest_p, chest_q)
			_spare.transform = x[0]
			hl = Rig.mix_x(hl, (x[0] as Transform3D) * _mag_hold, x[1])
			if x[1] > 0.5:
				pose = Rig.CURL_LMAG
		elif _s_tuck > 0.3 and o.get("climb") != null: # (his hand on its edge)
			var e_l: Vector3 = global_transform.affine_inverse() * (o["climb"] as Vector3)
			hl = Rig.mix_x(hl, Rig.hand_frame(Vector3(0, -0.1, -1), Vector3(0, -1, -0.05), e_l + Vector3(-0.05, 0.03, 0.06)), _ease(clampf((_s_tuck - 0.3) / 0.3, 0.0, 1.0)))
			pose = Rig.CURL_OPEN
		elif _s_slide > 0.3 and a < 0.5: # (off the rifle, for the ground behind him)
			var s0 := rig.where(arm_l.S)
			hl = Rig.mix_x(hl, Rig.hand_frame(Vector3(-0.6, -0.2, 0.5), Vector3(0, -1, 0), Vector3(s0.x - 0.3, 0.1, s0.z + 0.2)), _ease(clampf((_s_slide - 0.3) / 0.4, 0.0, 1.0)))
			pose = Rig.CURL_OPEN
		rig.solve(arm_l, to_model, rig.where(arm_l.S), hl, chest_q * Vector3(-0.55 - 0.1 * a, -0.75, -0.15 - 0.15 * a), pose)

## The magazine in his hand at u of the change, and how far the hand has left the rifle for it.
func _change(ru: float, rm: Transform3D, chest_p: Vector3, chest_q: Quaternion) -> Array:
	var home := rm * Transform3D(Basis.IDENTITY, _mag_at)
	var low := rm * Transform3D(Basis.IDENTITY, _mag_at + Vector3(0, -0.15, 0.02))
	var pouch := Transform3D(Basis((chest_q * Rig.eul(0.35, 0.2, 0.3)).normalized()).scaled(Vector3.ONE * RIFLE_SCALE), chest_q * Vector3(-0.13, 0, 0) + chest_p + Vector3(0, -0.34, -0.14))
	var seg := func(p: float, q: float) -> float: return _ease(clampf((ru - p) / (q - p), 0.0, 1.0))
	if ru < 0.12:
		return [home, seg.call(0.0, 0.12)]
	if ru < 0.22:
		return [_mix(home, low, seg.call(0.12, 0.22)), 1.0]
	if ru < 0.4:
		return [_mix(low, pouch, seg.call(0.22, 0.4)), 1.0]
	if ru < 0.5:
		return [pouch, 1.0]
	if ru < 0.72:
		return [_mix(pouch, low, seg.call(0.5, 0.72)), 1.0]
	if ru < 0.8:
		return [_mix(low, home, seg.call(0.72, 0.8)), 1.0]
	return [home, 1.0 - seg.call(0.8, 1.0)]

static func _mix(a: Transform3D, b: Transform3D, k: float) -> Transform3D:
	var x := Rig.mix_x(a.orthonormalized(), b.orthonormalized(), k)
	return Transform3D(x.basis.scaled(Vector3.ONE * RIFLE_SCALE), x.origin)

func _hang(arm: Rig.Arm, side: float, to_model: Transform3D) -> void:
	var s0 := rig.where(arm.S)
	rig.solve(arm, to_model, s0, Rig.hand_frame(Vector3(0, -1, -0.05), Vector3(side, 0, 0), s0 + Vector3(-side * 0.07, -0.57, -0.04)), Vector3(-side * 0.3, 0, 0.7), Rig.CURL_OPEN)

## Legs folded (crouch), down on a knee, or sat on the ground (D), over what the clip made of them.
func _fold(over: float, crouch: float, g: float, left: bool, D: float) -> void:
	var B := rig.B
	var knee := 0.06 + crouch * 1.1 + g * 1.45
	var th := {"L": -0.05 - crouch * 0.75 + g * (0.1 if left else -1.35), "R": -0.05 - crouch * 0.75 + g * (-1.35 if left else 0.1)}
	var ft := {"L": -knee * 0.25 + crouch * 0.3 + g * (0.9 if left else 0.35), "R": -knee * 0.25 + crouch * 0.3 + g * (0.35 if left else 0.9)}
	var hb: int = B["hip"]
	var k := maxf(over, D)
	skel.set_bone_pose_rotation(hb, skel.get_bone_pose_rotation(hb).slerp(rig.rest_l[hb], k))
	var drop := (_leg_drop(crouch) + _kneel_drop(g)) * (1.0 - D) + 0.76 * D
	skel.set_bone_pose_position(hb, skel.get_bone_pose_position(hb).lerp(rig.rest_pos[hb] + rig._hip_up * (-drop / rig.unit), k))
	var sl := maxf(0.0, sin(_s_scoot))
	var sr := maxf(0.0, -sin(_s_scoot))
	# (the left knee up with its sole on the ground, the right leg out ahead; he shoves with them)
	var sit := {"thighL": [-2.15 - 0.12 * sl, 0.16], "thighR": [-1.55 - 0.25 * sr, -0.14], "calfL": [1.44 + 0.35 * sl, 0.0], "calfR": [0.1 + 0.5 * sr, 0.0], "footL": [0.71 - 0.23 * sl, 0.0], "footR": [0.25, 0.0]}
	for s in ["L", "R"]:
		for e in [["thigh" + s, th[s]], ["calf" + s, knee], ["foot" + s, ft[s]]]:
			var b: int = B[e[0]]
			var q := rig.rot_q(b, AXX, e[1])
			if D > 0.0:
				q = q.slerp(rig.rot_q(b, AXX, sit[e[0]][0], AXZ, sit[e[0]][1]), D)
			skel.set_bone_pose_rotation(b, skel.get_bone_pose_rotation(b).slerp(q, k))

func fire() -> void:
	_s_flash = MuzzleFlash.LIFE
	_s_recoil = 1.0
	flash.shot(true)

## Wounds that stay. vel: his velocity, for the rifle he lets go of the first time he is unarmed.
func wounds(vel := Vector3.ZERO) -> void:
	W["low"] = clampf(W["low"], 0.0, 1.0)
	if W["unarmed"] and not _loose_gun and not dead:
		_drop_rifle(vel)

func _drop_rifle(vel: Vector3) -> void:
	if _loose_gun:
		return
	_loose_gun = true
	flash.show_for(0.0)
	Debris.drop_gun(rifle, vel, get_tree().current_scene, self)

## A round that did not kill him (soldiermodel.js react): returns how long it puts him off his aim (s).
## dir: the round's way in the root's frame; side +1 his left; k how hard it hits.
func react(zone: String, side: float, dir: Vector3, k := 1.0) -> float:
	if dead:
		return 0.0
	k = clampf(k, 0.2, 3.0)
	var back := maxf(-0.3, dir.z)
	var across := -dir.x
	var r := randf_range(0.8, 1.2)
	match zone:
		"head":
			_kick("nod", -back * 13 * k * r)
			_kick("turn", (side if side != 0.0 else across) * 5 * k * r)
			_kick("pitch", -back * 3 * k)
			_kick("knee", 1.5 * k, 0.35, 0.5)
			_kick("dip", 3, 0.8, 0.7)
			return 0.9
		"neck":
			_kick("nod", 4 * k * r)
			_kick("pitch", 2.5 * k)
			_kick("knee", 2 * k, 0.3, 0.6)
			_kick("dip", 3, 0.7, 0.8)
			return 1.0
		"chest":
			_kick("pitch", -back * 5.2 * k * r)
			_kick("twist", (side * back + across * 0.4) * 5 * k * r)
			_kick("roll", across * 1.4 * k)
			if k > 1.6:
				_kick("knee", 2 * k, 0.55, 0.8)
				_kick("dip", 3, 0.6, 0.6)
			return 0.35 + 0.15 * k
		"belly", "pelvis":
			_kick("pitch", (6.5 if zone == "belly" else 4.5) * k * r)
			_kick("knee", 2.4 * k, 0.25 + 0.2 * clampf(k - 0.5, 0.0, 1.0), 0.55)
			_kick("twist", side * 1.5 * k)
			_kick("dip", 2, 0.45, 0.5)
			return 0.55 + 0.15 * k
		"arm", "forearm":
			_kick("twist", (side * maxf(0.3, back) + across * 0.3) * 6 * k * r)
			_kick("roll", side * 1.2 * k)
			_kick("dip", 5 * k, 0.9, 0.9 if zone == "arm" else 0.7)
			return 0.8 + 0.2 * k
	var dn := 0.5 if zone == "foot" else 0.75 + 0.25 * clampf(k - 0.6, 0.0, 1.0)
	_kick("kneeL" if side >= 0.0 else "kneeR", 6 * k, dn, 0.7 + 0.35 * k)
	_kick("knee", 2 * k, 0.3, 0.6 + 0.3 * k)
	_kick("roll", side * 2.2 * k * r)
	_kick("pitch", 1.8 * k)
	_kick("dip", 2.5, 0.5, 0.6)
	return 0.9 + 0.3 * k

## A blast he lived through.
func stun(dir: Vector3, k := 1.0) -> void:
	if dead:
		return
	_kick("pitch", (-3.0 if dir.z > 0.0 else 3.0) * k)
	_kick("roll", -dir.x * 3 * k)
	_kick("knee", 3 * k, 0.6, 0.9 * k)
	_kick("dip", 3, 0.9, 1.0)
	_kick("nod", randf_range(-2, 2) * k)

func die(vel: Vector3, point := Vector3.INF, j := Vector3.ZERO) -> void:
	if dead:
		return
	dead = true
	_mag.visible = true
	_spare.visible = false
	flash.show_for(0.0)
	rig.curl(arm_r, Rig.CURL_OPEN)
	rig.curl(arm_l, Rig.CURL_OPEN)
	var host := get_tree().current_scene
	ragdoll = Ragdoll.new(rig, arm_l, arm_r, host, vel)
	if point != Vector3.INF:
		ragdoll.hit(point, j)
	_drop_rifle(vel)

func body_pos() -> Vector3:
	return ragdoll.where() if ragdoll else global_position

## The helmet leaves his head: the skin's shape in the head's own frame, thrown by the round.
func knock_helmet(dir: Vector3) -> void:
	armor.helmet = false
	var hb: int = rig.B["head"]
	var parts := []
	for m in _helmets:
		m.visible = false
		if m.has_meta("shade") or m.skin == null:
			continue
		var bind := Transform3D.IDENTITY
		for i in m.skin.get_bind_count():
			var b := m.skin.get_bind_bone(i)
			if b < 0:
				b = skel.find_bone(m.skin.get_bind_name(i))
			if b == hb:
				bind = m.skin.get_bind_pose(i)
				break
		var out := ArrayMesh.new()
		for s in m.mesh.get_surface_count():
			var arr := m.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			for i in v.size():
				v[i] = bind * v[i]
				n[i] = (bind.basis * n[i]).normalized()
			var o := []
			o.resize(Mesh.ARRAY_MAX)
			o[Mesh.ARRAY_VERTEX] = v
			o[Mesh.ARRAY_NORMAL] = n
			o[Mesh.ARRAY_TEX_UV] = arr[Mesh.ARRAY_TEX_UV]
			o[Mesh.ARRAY_INDEX] = arr[Mesh.ARRAY_INDEX]
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, o)
			out.surface_set_material(out.get_surface_count() - 1, m.get_active_material(s))
		parts.append(out)
	if parts.size() > 0:
		_flying = Debris.I.helmet(parts, skel.global_transform * skel.get_bone_global_pose(hb), dir * 3.5 + Vector3(randf_range(-0.5, 0.5), randf_range(1.6, 2.8), randf_range(-0.5, 0.5)))

func reset() -> void:
	if ragdoll:
		ragdoll.dispose()
		ragdoll = null
	if _loose_gun:
		Debris.pick_up(rifle, self)
		_loose_gun = false
	if is_instance_valid(_flying):
		_flying.queue_free()
	_flying = null
	_s_flash = 0.0
	flash.show_for(0.0)
	dead = false
	armor = Armor.new()
	for m in _helmets:
		m.visible = true
	for k in W:
		W[k] = false if W[k] is bool else 0.0
	for k in SP:
		SP[k].x = 0.0
		SP[k].v = 0.0
		SP[k].hold = 0.0
	_s_down = 0.0
	_s_aim = 0.0
	_s_ready = 0.0
	_s_run = 0.0
	_s_port = 0.0
	_s_slide = 0.0
	_s_tuck = 0.0
	_s_lean = 0.0
	_s_crouch = 0.0
	_mag.visible = true
	_spare.visible = false
	_s_twist = 0.0
	_s_last_yaw = INF
	rig.to_rest()
