class_name Hero
extends Node3D
## The player's own character, posed every frame as the web game does (character.js):
## motion-capture legs through a two-bone IK (gait.gd, legs.gd); the spine bent to the
## look and bladed behind a shouldered gun, the head down on the stock; the gun in the
## shoulder's pocket pointed at what the crosshair is on, at a low ready walking, across
## the chest running; the arms solved to the gun's grips; the reload, the grenade's throw,
## the slide and the lean. Its root stands at the player's feet, facing -z.

const SCALE := 0.0254 * 1.03 # metres per model unit
const FILL := 0.4 / Air.UNIT # how much light the operator's bounce card gives him (character.js)
const FILL_LAYER := 8 # lit by the camera's fill (character.js withFill), nothing else is

const POCKET := Vector3(-0.09, 0.01, -0.01) # the shoulder's pocket, from the right shoulder joint
const BLADE := 0.34
const BLADE_READY := 0.16
const LOW_READY := 0.42
static var Q_LOW := Rig.eul(-LOW_READY, 0.06, 0.04)
static var Q_PORT := Rig.eul(-PORT_ANG.x, PORT_ANG.y, PORT_ANG.z)
static var Q_BACK := Quaternion(Vector3.UP, PI) # (the model faces the other way)
static var Q_BACK_INV := Q_BACK.inverse()
const HUNCH := 0.18
const HEAD_DOWN := 0.45
const HEAD_TILT := 0.4
const EYE := Vector3(-1.25, 3.1, 3.25) # the right eye from the head bone (model units)
const RELIEF := 0.075
const KNUCKLE := 0.0915 # from the wrist to the middle knuckle, in the first person's hands
const CLAV := {"protR": 0.07, "protL": 0.16, "liftR": 0.2, "liftL": 0.04}
const ONE_HAND := Vector3(-0.3, -0.36, -0.16)
const PORT := Vector3(0.0, -0.16, -0.36)
const PORT_ANG := Vector3(0.5, 0.8, 0.55)
const RELOAD := Vector3(0.07, -0.1, -0.34)
const WELD := 0.75
const RELEASE := 0.56 # the grenade leaves the hand (of the throw)

# the right hand through a throw: [t, fingers' way, palm's normal, place], in the chest's frame
const THROW := [
	[0.0], [0.17, Vector3(0.1, -0.9, -0.3), Vector3(-0.9, 0, -0.3), Vector3(0.12, -0.26, -0.15)],
	[0.3, Vector3(-0.2, 0.6, -0.8), Vector3(-0.8, -0.2, 0.3), Vector3(0.02, -0.06, -0.3)],
	[0.47, Vector3(0.15, 0.85, 0.5), Vector3(0.1, -0.4, -1), Vector3(0.24, 0.24, 0.22)],
	[0.56, Vector3(0, 0.75, -0.65), Vector3(0, -0.6, -0.8), Vector3(0.15, 0.32, -0.32)],
	[0.7, Vector3(-0.3, -0.7, -0.6), Vector3(-0.6, 0.3, -0.6), Vector3(-0.12, -0.12, -0.5)],
	[0.86, Vector3(0.1, -0.6, -0.8), Vector3(-0.9, 0, -0.2), Vector3(0.1, -0.2, -0.32)],
	[1.0],
]

var wrapper: Node3D
var model: Node3D
var skel: Skeleton3D
var rig: Rig
var legs: Legs
var arm_l: Rig.Arm
var arm_r: Rig.Arm
var ragdoll: Ragdoll
var guns := {}
var held := {}
var gun := {} # the one carried: { root (holder), parts, magC, def, flash }
var _knife: Node3D
var _plate: Node3D
var loose: Node3D # the magazine in the left hand during a reload
var nades := {}
const MIRROR_LAYER := 1 << 10
var layers_mask: int = (OwnLight.MINE if OwnLight.on else 1) | FILL_LAYER
var rifle: Node3D:
	get:
		return gun["holder"]
var muzzle: Node3D:
	get:
		return gun["parts"]["muzzle"]
var eject: Node3D:
	get:
		return gun["parts"]["eject"]
var hand_w := Vector3.ZERO # the throwing hand, the root's frame
var dead := false

var _grip_ar: Vector3
var _butt: Vector3
var _ocular: Vector3
var _slide: Gait.Pose
var _tuck: Gait.Pose # knees up, over a wall
var _twist_bones := []
var _spine := []

var s_crouch := 0.0
var s_ready := 0.0
var s_port := 0.0
var s_aim := 0.0
var s_run := 0.0
var s_lean := 0.0
var s_slide := 0.0
var s_tuck := 0.0
var s_twist := 0.0
var s_turning := false
var s_last_yaw := INF
var s_recoil := 0.0
var s_flash := 0.0
var s_hurt := 0.0
var s_hurt_dir := 0.0
var s_breath := 0.0
var s_last_fire := 9.0
var s_throw := 0.0

static func _ease(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)

static func _smooth(a: float, b: float, x: float) -> float:
	return _ease(clampf((x - a) / (b - a), 0.0, 1.0))

static func _qx(a: float) -> Quaternion:
	return Quaternion(Vector3.RIGHT, a)

static func _qy(a: float) -> Quaternion:
	return Quaternion(Vector3.UP, a)

static func _qz(a: float) -> Quaternion:
	return Quaternion(Vector3.BACK, a)

func _ready() -> void:
	Weapons.boot()
	_grip_ar = Weapons.RIFLE["grip"]
	_butt = Weapons.RIFLE["butt"]
	_ocular = Weapons.RIFLE["ocular"]
	wrapper = Node3D.new()
	wrapper.rotation.y = PI # the model faces +z; the body faces -z
	wrapper.scale = Vector3.ONE * SCALE
	add_child(wrapper)
	model = Skins.model("res://assets/character.glb").instantiate()
	wrapper.add_child(model)
	rig = Rig.new(model, wrapper, Rig.VALVE)
	skel = rig.skel
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		Looks.body(mi as MeshInstance3D)
		(mi as MeshInstance3D).layers = layers_mask
		# (what throws his shadow is a plain mesh within six millimetres of him, on the same bones)
		var s := Meld.shade(Meld.SHADES.get_meta("character"), true)
		mi.get_parent().add_child(s)
		s.transform = mi.transform
		s.skin = mi.skin
		s.skeleton = mi.skeleton
		s.custom_aabb = mi.custom_aabb
		s.layers = layers_mask
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(mi as MeshInstance3D).set_instance_shader_parameter("fill", FILL)
		# (the engine weighs what a lighter level of him loses by how his normals turn as well, and kept all his 141 000
		# triangles, most of them smaller than a pixel, from ten metres off. Measured, the first of them is within 1.3 mm
		# of him nearly everywhere and 2.3 mm at the worst hundredth, which is a pixel from over his shoulder; so it is the
		# most that is ever drawn of him, however near the eye is)
		(mi as MeshInstance3D).mesh = Lods.from((mi as MeshInstance3D).mesh, 1)
		(mi as MeshInstance3D).lod_bias = 0.15
	legs = Legs.new(rig)
	arm_l = rig.use_hinge(rig.make_arm(Rig.VALVE, "L"))
	arm_r = rig.use_hinge(rig.make_arm(Rig.VALVE, "R"))
	for e in [["waist", 0.22], ["sp1", 0.45], ["sp1b", 0.7], ["sp2", 1.0]]:
		if rig.B[e[0]] >= 0:
			_spine.append([rig.B[e[0]], e[1]])
	for e in [["wristL", arm_l, 0.75], ["ulnaL", arm_l, 0.4], ["wristR", arm_r, 0.75], ["ulnaR", arm_r, 0.4]]:
		if rig.B[e[0]] >= 0:
			var arm: Rig.Arm = e[1]
			var ax := (rig.rest_w[arm.E].inverse() * (rig.rest_p[arm.H] - rig.rest_p[arm.E])).normalized()
			_twist_bones.append([rig.B[e[0]], arm, e[2], ax])
	_slide = Gait.sliding()
	_tuck = Gait.tucked()

	for k in ["frag", "smoke"]:
		var g := Grenades.model(k)
		g.visible = false
		add_child(g)
		nades[k] = g
		OwnLight.casts(g)
		_layer(g)
	set_weapon("ar15")

func _layer(n: Node) -> void:
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).layers = layers_mask
		(mi as MeshInstance3D).set_instance_shader_parameter("fill", FILL)

## Another set of render layers for the whole of him (the first person hides him from the eye, not from the lamps).
var _hidden := false
func shadow_only(on: bool) -> void:
	if _hidden != on:
		_hidden = on
		_cast(self)

func _cast(root: Node) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if not mi.has_meta("cast"):
			mi.set_meta("cast", mi.cast_shadow)
		# (layer 11: the wet ground still mirrors him, and the lamps still cast his shadow)
		mi.layers = MIRROR_LAYER if _hidden else layers_mask

func _gun_for(id: String) -> Dictionary:
	if guns.has(id):
		return guns[id]
	var parts := Weapons.make(id, true)
	var kit: Dictionary = Weapons.data[id]
	var holder := Node3D.new()
	holder.name = id
	var off: Vector3 = Vector3.ZERO if kit["ar"] else _grip_ar - kit["P0"]["grip"]
	holder.add_child(parts["root"])
	parts["root"].position = off
	add_child(holder)
	holder.visible = false
	Skins.belt(holder)
	var kind: String = kit["kind"]
	var flash := MuzzleFlash.new()
	flash.power = MuzzleFlash.of(kit["def"])
	parts["muzzle"].add_child(flash)
	var g := {"holder": holder, "parts": parts, "magC": kit["magCenter0"] + off, "def": kit["def"], "flash": flash, "id": id, "off": off}
	_dress(g)
	OwnLight.casts(parts["root"])
	_layer(parts["root"])
	guns[id] = g
	_cast(holder)
	return g

## What this gun is to wear (mounts.gd), and the left hand where that leaves it.
func _dress(g: Dictionary) -> void:
	var had: String = g["parts"].get("fit", {}).get("mag", "own")
	if not Mounts.dress(g["parts"], func(n: Node3D) -> void:
		_layer(n)
		_cast(n)):
		return
	if g["parts"]["fit"]["mag"] != had and is_same(g, gun):
		_spare(g)
	var kit: Dictionary = Weapons.data[g["id"]].duplicate()
	var h := Mounts.hold(g["id"], g["parts"]["fit"])
	kit["grip"] = kit["grip"].duplicate()
	kit["poses"] = kit["poses"].duplicate()
	kit["grip"]["L"] = h["L"]
	kit["poses"]["L"] = h["pose"]
	g["hands"] = _hands_on(kit, g["off"])
	(g["flash"] as MuzzleFlash).hush(Mounts.quiet(g["id"]))

func refit() -> void:
	for g: Dictionary in guns.values():
		_dress(g)

## Those he carries stay, and that in his hands; the rest is let go.
func keep(ids: Array) -> void:
	for id: String in guns.keys():
		if id in ids or is_same(guns[id], gun):
			continue
		(guns[id]["holder"] as Node).queue_free()
		guns.erase(id)

## Where his hands hold this gun: as the first person's do (weapons.json), knuckles on knuckles,
## on a gun of its own size and with hands of his.
func _hands_on(kit: Dictionary, off: Vector3) -> Dictionary:
	var k: float = kit["scale"]
	var z := Vector3.ZERO if kit["ar"] else Vector3(0, 0, kit["def"].get("carryZ", 0.0))
	var o := {}
	for s in ["R", "L", "mag"]:
		var arm := arm_r if s == "R" else arm_l
		var x: Transform3D = kit["grip"][s]
		var mine := (rig.rest_p[arm.fingers[1][0]] - rig.rest_p[arm.H]).length() * rig.unit
		var at := (x.origin - (z if s != "mag" else Vector3.ZERO)) / k + (off if s != "mag" else Vector3.ZERO)
		o[s] = Transform3D(x.basis.orthonormalized(), at + x.basis.orthonormalized().y * (KNUCKLE - mine))
	for s in ["R", "Rfire", "L", "Lmag"]:
		var p: PackedFloat32Array = kit["poses"][s].duplicate()
		var th: PackedFloat32Array = {"R": Rig.CURL_R, "Rfire": Rig.CURL_RFIRE, "L": Rig.CURL_L, "Lmag": Rig.CURL_LMAG}[s]
		for i in [12, 13, 14]: # (their thumbs do not turn about the same axis)
			p[i] = th[i]
		p[19] = th[19]
		if s == "L" and p[3] + p[4] + p[5] > 1.9: # closed round a grip or the other hand: along it, not through
			p[12] = -0.42
			p[13] = -0.1
			p[14] = 0.0
		o["p" + s] = p
	return o

func set_weapon(id: String) -> void:
	var g := _gun_for(id)
	if gun.size() > 0:
		if gun["id"] == id:
			return
		g["holder"].transform = gun["holder"].transform
		gun["holder"].visible = false
		gun["flash"].show_for(0.0)
	gun = g
	g["holder"].visible = true
	_spare(g)

## The magazine in his hand while he changes it: another of the one in the gun.
func _spare(g: Dictionary) -> void:
	if loose:
		loose.queue_free()
		loose = null
	if g["parts"]["mag"] and g["def"]["kind"] != "shotgun":
		loose = Node3D.new()
		var m: Node3D = (g["parts"]["mag"] as Node3D).duplicate()
		loose.add_child(m)
		m.position = Vector3.ZERO
		loose.visible = false
		add_child(loose)
		_layer(loose)
		_cast(loose)

func fire(lit := true) -> void:
	s_flash = MuzzleFlash.LIFE
	s_recoil = 1.0
	s_last_fire = 0.0
	gun["flash"].shot(lit)

func flinch(side := 0.0) -> void:
	s_hurt = 1.0
	s_hurt_dir = side

func hand_r() -> Vector3:
	return global_transform * hand_w

func head_y() -> float:
	return rig.rest_p[rig.B["head"]].y * SCALE

static func _throw_twist(u: float) -> Vector2: # (yaw, pitch)
	var wind := _smooth(0.25, 0.47, u) * (1.0 - _smooth(0.5, 0.6, u))
	var over := _smooth(0.5, 0.62, u) * (1.0 - _smooth(0.72, 0.95, u))
	return Vector2(-0.5 * wind + 0.42 * over, -0.18 * wind + 0.22 * over)

## o: fwd, side (m/s, the body's frame), aim, pitch, crouch, run, lean (-1..1), slide, aim_at (world point or null),
## reload (-1, or 0..1 of a reload), throw (-1, or 0..1 of a throw), throw_kind
func update(dt: float, o: Dictionary) -> void:
	dt = minf(dt, 0.05)
	s_flash = maxf(0.0, s_flash - dt)
	gun["flash"].show_for(s_flash)
	s_recoil = maxf(0.0, s_recoil - dt * 9.0)
	s_hurt = maxf(0.0, s_hurt - dt * 3.0)
	s_last_fire += dt
	if dead:
		if ragdoll:
			ragdoll.pose()
		return
	var fwd: float = o.get("fwd", 0.0)
	var side: float = o.get("side", 0.0)
	s_crouch += (o.get("crouch", 0.0) - s_crouch) * (1.0 - exp(-dt / 0.1))
	s_run += (o.get("run", 0.0) - s_run) * (1.0 - exp(-dt / 0.15))
	s_lean += (o.get("lean", 0.0) - s_lean) * (1.0 - exp(-dt / 0.1))
	s_slide += (o.get("slide", 0.0) - s_slide) * (1.0 - exp(-dt / 0.08))
	s_aim += (o.get("aim", 0.0) - s_aim) * (1.0 - exp(-dt / 0.08))
	s_breath += dt
	var fired := s_last_fire < 0.9
	var ru: float = o.get("reload", -1.0)
	var tu: float = o.get("throw", -1.0)
	var reloading := ru >= 0.0
	var throwing := tu >= 0.0
	# shouldered: aiming or firing; otherwise at the low ready; across the chest running
	# (and with its laser or its light on he keeps it up: they shine where he looks)
	var ready_to := 0.0 if throwing or reloading else maxf(s_aim, 1.0 if fired or bool(o.get("lit", false)) and s_run < 0.3 else 0.0)
	s_ready += (ready_to - s_ready) * (1.0 - exp(-dt / (0.07 if ready_to > s_ready else 0.16)))
	var port_to := s_run if not throwing and not reloading and not fired and s_aim < 0.3 else 0.0
	s_port += (port_to - s_port) * (1.0 - exp(-dt / 0.12))
	s_throw = _smooth(0.0, 0.16, tu) * (1.0 - _smooth(0.8, 1.0, tu)) if throwing else 0.0
	var sh1 := _ease(s_ready)

	# ---- standing, a turn of the view twists the body over planted feet
	var yaw := global_rotation.y
	if s_last_yaw == INF:
		s_last_yaw = yaw
	var dyaw := wrapf(yaw - s_last_yaw, -PI, PI)
	s_last_yaw = yaw
	if Vector2(fwd, side).length() > 0.3 or s_slide > 0.05:
		s_twist *= exp(-dt / 0.12)
		s_turning = false
	else:
		s_twist = clampf(s_twist - dyaw, -1.3, 1.3)
		if absf(s_twist) > 0.75:
			s_turning = true
		if s_turning:
			s_twist *= exp(-dt / 0.14)
			if absf(s_twist) < 0.06:
				s_turning = false
	var step := clampf(absf(s_twist) * 1.4, 0.0, 1.0) if s_turning else 0.0

	# ---- the legs (the model's frame: x the left, z ahead)
	var P := legs.gait.update(dt, -side, fwd + step * 0.55, s_crouch)
	Gait.turn(P, s_twist)
	if s_slide > 0.01:
		Legs.blend(P, _slide, _ease(s_slide))
	s_tuck += (float(o.get("tuck", 0.0)) - s_tuck) * (1.0 - exp(-dt / 0.06))
	if s_tuck > 0.01:
		Legs.blend(P, _tuck, s_tuck)
	P.hip.x += s_lean * 0.07
	legs.apply(P)
	var pelvis_q := legs.hq
	var pelvis_w := legs.hw

	# ---- the torso: the aim layer over the clip's chest
	var pitch: float = o.get("pitch", 0.0)
	var tw := _throw_twist(tu) if throwing else Vector2.ZERO
	var blade := -(BLADE_READY + (BLADE - BLADE_READY) * sh1) * (1.0 - s_port) * (1.0 - s_throw) - s_port * 0.12 + tw.x
	var look_share := 0.55 + 0.2 * sh1
	var fwd_lean := s_run * 0.08 * (1.0 - s_aim) + s_crouch * 0.16 + HUNCH * sh1 + s_hurt * 0.25 - s_slide * 0.25 + tw.y
	var roll := s_lean * 0.4 + s_hurt * s_hurt_dir * 0.12
	var br := sin(s_breath * 1.6) * 0.012 * (1.0 - 0.6 * sh1)
	var sway := 0.6 - 0.35 * sh1
	var chest := (_qy(blade) * _qx(-pitch * look_share + fwd_lean + br) * _qz(roll) * Quaternion.IDENTITY.slerp(P.cq, sway)).normalized()
	var parent_q := pelvis_w
	for e in _spine:
		var q: Quaternion = pelvis_q.normalized().slerp(chest, e[1]) * rig.rest_w[e[0]]
		rig.set_w(e[0], q, parent_q)
		parent_q = q
	var chest_w := parent_q
	var head := _qy(-blade * 0.85 * (1.0 - s_throw * 0.6)) * _qx(-pitch * (1.0 - look_share) - fwd_lean * 0.6 + HEAD_DOWN * sh1) * _qz(-roll * 0.6 + HEAD_TILT * sh1) * Quaternion.IDENTITY.slerp(P.dq, 0.3 * (1.0 - sh1))
	var head_d := (chest * head).normalized()
	var B := rig.B
	var nq := chest.slerp(head_d, 0.45) * rig.rest_w[B["neck"]]
	rig.set_w(B["neck"], nq, chest_w)
	rig.set_w(B["head"], head_d * rig.rest_w[B["head"]], nq)
	var clav_r: int = B["clavR"]
	if clav_r >= 0:
		rig.set_w(clav_r, chest * _qy(CLAV["protR"] * sh1 + 0.03) * _qz(-CLAV["liftR"] * sh1) * rig.rest_w[clav_r], chest_w)
	var clav_l: int = B["clavL"]
	if clav_l >= 0:
		rig.set_w(clav_l, chest * _qy(-(CLAV["protL"] * sh1 + 0.03)) * _qz(CLAV["liftL"] * sh1) * rig.rest_w[clav_l], chest_w)

	# the chest as it is now, in the root's frame (x the right, -z ahead)
	var chest_q := Q_BACK * chest * Q_BACK_INV
	var chest_p := rig.where(B["sp2"])
	var shoulder_r := rig.where(arm_r.S)
	var eye_p := wrapper.transform * (head_d * EYE + rig.frame(B["head"]).origin)

	# ---- the gun
	var aim_l: Vector3 = global_transform.affine_inverse() * (o["aim_at"] as Vector3) if o.get("aim_at") != null else Vector3(0, 1.5 + sin(pitch) * 10.0, -cos(pitch) * 10.0)
	var pocket := chest_q * POCKET + shoulder_r
	var way := aim_l - pocket
	if way.z > -1.5:
		way.z = -1.5
	var q_aim := Basis.looking_at(way, Vector3.UP).get_rotation_quaternion()
	way = way.normalized()
	var pos_aim := pocket - q_aim * _butt
	var d := eye_p + way * RELIEF - (q_aim * _ocular + pos_aim)
	pos_aim += d.limit_length(0.08) * WELD
	pos_aim += way * (-s_recoil * 0.03)
	var q_shot := q_aim * Rig.eul(s_recoil * 0.06, 0, 0)
	var q_low := q_aim * Q_LOW
	var pos_low := pocket + chest_q * Vector3(0.01, -0.03, 0.02) - q_low * _butt
	var kind: String = gun["def"]["kind"]
	var pistol := kind == "pistol"
	if pistol:
		pos_aim = eye_p + way * 0.5 + chest_q * Vector3(0, -0.075, 0) - q_aim * _grip_ar - way * s_recoil * 0.02
		pos_low = (chest_q * Vector3(0.03, -0.12, -0.3) + chest_p) - q_low * _grip_ar
	var gpos := pos_low.lerp(pos_aim, sh1)
	var gq := q_low.slerp(q_shot, sh1)
	if s_port > 1e-3:
		var k := _ease(s_port)
		gpos = gpos.lerp((chest_q * PORT + chest_p), k)
		gq = gq.slerp(chest_q * Q_PORT, k)
	var rk := sin(PI * clampf(ru * 1.15, 0.0, 1.0)) if reloading else 0.0
	if rk > 0.0:
		gpos = gpos.lerp((chest_q * RELOAD + chest_p), rk)
		gq = gq.normalized().slerp((chest_q * Rig.eul(-0.28, 0.25, 0.55)).normalized(), rk)
	var hu: float = o.get("hit", -1.0)
	if hu >= 0.0:
		var hk := _ease(minf(1.0, hu / 0.2)) * (1.0 - _ease(maxf(0.0, (hu - 0.45) / 0.55)))
		var drive := sin(PI * clampf((hu - 0.12) / 0.4, 0.0, 1.0))
		if o.get("hit_kind", "butt") == "butt": # (round with the hips, the butt first)
			gpos = gpos.lerp((chest_q * Vector3(-0.02, 0.06, -0.3 - 0.26 * drive) + chest_p), hk)
			gq = gq.normalized().slerp((chest_q * Rig.eul(0.6, 1.5, 0.35)).normalized(), hk)
		else:
			gpos = gpos.lerp((chest_q * Vector3(0.16, -0.14, -0.22) + chest_p), hk)
			gq = gq.normalized().slerp((chest_q * Rig.eul(0.55, -0.2, -0.3)).normalized(), hk)
	var pu: float = o.get("plate", -1.0)
	if pu >= 0.0: # (the gun down along his side while the other hand fits a plate)
		var k := _ease(minf(1.0, pu / 0.16)) * (1.0 - _ease(clampf((pu - 0.78) / 0.22, 0.0, 1.0)))
		gpos = gpos.lerp((chest_q * Vector3(0.14, -0.2, -0.2) + chest_p), k)
		gq = gq.normalized().slerp((chest_q * Rig.eul(-0.75, 0.25, 0.25)).normalized(), k)
	if s_throw > 0.0:
		var q_one := (chest_q * Rig.eul(-1.15, 0.15, 0.4)).normalized()
		gpos = gpos.lerp((chest_q * ONE_HAND + chest_p) - q_one * Rig.GRIP_LNEAR.origin, s_throw)
		gq = gq.normalized().slerp(q_one, s_throw)
	gpos.y += sin(P.phase * PI * 4.0) * 0.006 * P.move * (1.0 - sh1)
	var rm := Transform3D(Basis(gq.normalized()), gpos)
	rifle.transform = rm

	# ---- the hands
	var hands: Dictionary = gun["hands"]
	var hm_r: Transform3D = rm * hands["R"]
	var hm_l: Transform3D = rm * hands["L"]
	var left_pose: PackedFloat32Array = hands["pL"]
	var right_pose: PackedFloat32Array = hands["pRfire"] if s_last_fire < 0.12 else hands["pR"]
	var on_mag: Transform3D = hands["mag"]
	var mag_out := false
	if reloading:
		var c: Vector3 = gun["magC"]
		var home := rm * Transform3D(Basis.IDENTITY, c)
		var low := rm * Transform3D(Basis.IDENTITY, c + Vector3(0, -0.14, 0.02))
		var pouch := Transform3D(Basis((chest_q * Rig.eul(0.35, 0.2, 0.3)).normalized()), (chest_q * Vector3(-0.11, 0, 0) + chest_p) + Vector3(0, -0.36, -0.12))
		var seg := func(a: float, b: float) -> float: return _ease(clampf((ru - a) / (b - a), 0.0, 1.0))
		if ru < 0.12:
			hm_l = Rig.mix_x(hm_l, home * on_mag, seg.call(0.0, 0.12))
		elif ru < 0.8:
			var mg: Transform3D
			if ru < 0.22:
				mg = Rig.mix_x(home, low, seg.call(0.12, 0.22))
			elif ru < 0.4:
				mg = Rig.mix_x(low, pouch, seg.call(0.22, 0.4))
			elif ru < 0.5:
				mg = pouch * Transform3D(Basis.IDENTITY, Vector3(0, sin(clampf((ru - 0.4) / 0.1, 0.0, 1.0) * PI) * -0.03, 0))
			elif ru < 0.72:
				mg = Rig.mix_x(pouch, low, seg.call(0.5, 0.72))
			else:
				mg = Rig.mix_x(low, home, seg.call(0.72, 0.8))
			hm_l = mg * on_mag
			mag_out = true
			left_pose = hands["pLmag"]
			if loose:
				loose.transform = mg
		else:
			hm_l = Rig.mix_x(home * on_mag, hm_l, seg.call(0.8, 1.0))
	if hu >= 0.0 and o.get("hit_kind", "") == "stab":
		var a := Rig.hand_frame(chest_q * Vector3(0.2, 0.9, -0.3), chest_q * Vector3(0.9, -0.1, 0.3), (chest_q * Vector3(-0.28, 0.24, -0.22) + chest_p))
		var b := Rig.hand_frame(chest_q * Vector3(0.3, -0.25, -0.9), chest_q * Vector3(0.9, 0.0, 0.3), (chest_q * Vector3(-0.04, 0.02, -0.62) + chest_p))
		var up := _ease(clampf(hu / 0.24, 0.0, 1.0))
		var down := _ease(clampf((hu - 0.24) / 0.14, 0.0, 1.0))
		var back := _ease(clampf((hu - 0.55) / 0.45, 0.0, 1.0))
		hm_l = Rig.mix_x(Rig.mix_x(Rig.mix_x(hm_l, a, up), b, down), hm_l, back)
		left_pose = Rig.mix_pose(Rig.CURL_LMAG, hands["pL"], back)
		if _knife == null:
			at_hand()
		_knife.visible = hu > 0.1 and hu < 0.8
		_knife.transform = hm_l * Transform3D(Basis.IDENTITY, Vector3(0, 0.086, 0.03))
	elif _knife:
		_knife.visible = false
	if pu >= 0.0 and not throwing:
		var keys := [[0.18, Vector3(-0.2, -0.42, -0.1)], [0.4, Vector3(-0.16, -0.02, -0.42)], [0.62, Vector3(-0.1, 0.06, -0.26)], [0.72, Vector3(-0.08, -0.1, -0.2)], [0.78, Vector3(-0.08, -0.1, -0.2)]]
		var i := 0
		while i < keys.size() - 2 and pu > keys[i + 1][0]:
			i += 1
		var at: Vector3 = (keys[i][1] as Vector3).lerp(keys[i + 1][1], _ease(clampf((pu - keys[i][0]) / (keys[i + 1][0] - keys[i][0]), 0.0, 1.0)))
		var hold := Rig.hand_frame(chest_q * Vector3(0.95, 0.3, -0.1), chest_q * Vector3(0.0, 0.1, 1.0), (chest_q * at + chest_p))
		var k := _ease(minf(1.0, pu / 0.18)) * (1.0 - _ease(clampf((pu - 0.78) / 0.22, 0.0, 1.0)))
		hm_l = Rig.mix_x(hm_l, hold, k)
		left_pose = Rig.mix_pose(hands["pL"], Rig.CURL_OPEN, k)
		if _plate == null:
			at_hand()
		_plate.visible = pu > 0.18 and pu < 0.73
		_plate.transform = Transform3D(Basis((chest_q * Rig.eul(0, PI, 0)).normalized()), hold.origin + chest_q * Vector3(0.13, 0.03, 0.04))
	elif _plate:
		_plate.visible = false
	nades["frag"].visible = false
	nades["smoke"].visible = false
	var pole_r: Vector3 = (chest_q * Vector3(0.55 + 0.25 * sh1, -0.55 + 0.3 * sh1, 0.3 - 0.2 * sh1) + chest_p)
	if throwing:
		var keys: Array[Transform3D] = []
		for e in THROW:
			keys.append(hm_r if e.size() == 1 else Rig.hand_frame(chest_q * e[1], chest_q * e[2], (chest_q * e[3] + chest_p)))
		var i := 0
		while i < THROW.size() - 2 and tu > THROW[i + 1][0]:
			i += 1
		var t := _ease(clampf((tu - THROW[i][0]) / (THROW[i + 1][0] - THROW[i][0]), 0.0, 1.0))
		var p0 := keys[maxi(i - 1, 0)].origin
		var p3 := keys[mini(i + 2, keys.size() - 1)].origin
		var at := keys[i].origin.cubic_interpolate(keys[i + 1].origin, p0, p3, t)
		hm_r = Transform3D(Basis(keys[i].basis.orthonormalized().get_rotation_quaternion().slerp(keys[i + 1].basis.orthonormalized().get_rotation_quaternion(), t)), at)
		var w_draw := _smooth(0.25, 0.42, tu) * (1.0 - _smooth(0.5, 0.58, tu))
		var w_over := _smooth(0.5, 0.56, tu) * (1.0 - _smooth(0.6, 0.7, tu))
		var w_down := _smooth(0.6, 0.7, tu) * (1.0 - _smooth(0.85, 1.0, tu))
		pole_r = pole_r * (1.0 - w_draw - w_over - w_down) + (chest_q * Vector3(0.6, 0.25, 0.35) + chest_p) * w_draw + (chest_q * Vector3(0.55, 0.3, -0.15) + chest_p) * w_over + (chest_q * Vector3(0.3, -0.7, -0.1) + chest_p) * w_down
		var in_hand := tu > 0.16 and tu < RELEASE
		right_pose = Rig.CURL_LMAG if in_hand else (Rig.CURL_OPEN if tu > 0.06 and tu < 0.9 else hands["pR"])
		if in_hand:
			var g: Node3D = nades[o.get("throw_kind", "frag")]
			g.visible = true
			g.transform = Transform3D(hm_r.basis, hm_r * Vector3(0, 0.07, 0.04))
		left_pose = Rig.CURL_LMAG
	hand_w = hm_r.origin
	if loose:
		loose.visible = mag_out
	if gun["parts"]["mag"]:
		gun["parts"]["mag"].visible = not mag_out
	var to_model := wrapper.transform.affine_inverse()
	if s_tuck > 0.3 and hu < 0.0 and o.get("climb") != null: # (the hand on its edge)
		var e_l: Vector3 = global_transform.affine_inverse() * (o["climb"] as Vector3)
		hm_l = Rig.mix_x(hm_l, Rig.hand_frame(Vector3(0, -0.1, -1), Vector3(0, -1, -0.05), e_l + Vector3(-0.05, 0.03, 0.06)), _ease(clampf((s_tuck - 0.3) / 0.3, 0.0, 1.0)))
		left_pose = Rig.CURL_OPEN
	var pole_l: Vector3 = (chest_q * Vector3(-0.5 - 0.1 * sh1, -0.75, -0.15 - 0.15 * sh1 - 0.1 * s_throw) + chest_p)
	rig.solve(arm_r, to_model, rig.where(arm_r.S), hm_r, pole_r, right_pose)
	rig.solve(arm_l, to_model, rig.where(arm_l.S), hm_l, pole_l, left_pose)
	# the forearm's twist bones share the hand's roll about the forearm: no candy-wrapper wrists
	for e in _twist_bones:
		var arm: Rig.Arm = e[1]
		var ax: Vector3 = e[3]
		var dq := skel.get_bone_pose_rotation(arm.H) * rig.rest_l[arm.H].inverse()
		var th := 2.0 * atan2(dq.x * ax.x + dq.y * ax.y + dq.z * ax.z, dq.w)
		skel.set_bone_pose_rotation(e[0], Quaternion(ax, wrapf(th, -PI, PI) * e[2]) * rig.rest_l[e[0]])

## The fall: the physics takes him from the pose he was in. dir (world) and k: the last hit's push.
func die(dir := Vector3.ZERO, vel := Vector3.ZERO, k := 1.0) -> void:
	if dead:
		return
	dead = true
	nades["frag"].visible = false
	nades["smoke"].visible = false
	gun["flash"].show_for(0.0)
	if loose:
		loose.visible = false
	if gun["parts"]["mag"]:
		gun["parts"]["mag"].visible = true
	for arm in [arm_l, arm_r]:
		rig.curl(arm, Rig.CURL_OPEN)
	ragdoll = Ragdoll.new(rig, arm_l, arm_r, get_tree().current_scene, vel)
	if dir.length_squared() > 1e-6:
		ragdoll.push("chest", dir.normalized() * 30.0 * k)
	Debris.drop_gun(rifle, vel, get_tree().current_scene, self)

func reset() -> void:
	if ragdoll:
		ragdoll.dispose()
		ragdoll = null
	Debris.pick_up(rifle, self)
	dead = false
	s_recoil = 0.0
	s_hurt = 0.0
	s_last_fire = 9.0
	s_twist = 0.0
	s_turning = false
	s_last_yaw = INF
	rig.to_rest()

## What he takes up only now and then, made before he does (game.gd rehearse).
func at_hand() -> void:
	if _knife == null:
		_knife = _new(Knife.model())
	if _plate == null:
		_plate = _new(Plate.model())

func _new(n: Node3D) -> Node3D:
	add_child(n)
	_layer(n)
	_cast(n)
	n.visible = false
	return n
