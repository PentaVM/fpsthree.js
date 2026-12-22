extends CharacterBody3D
## A hostile soldier: soldier.glb on the clips baked from the web game's rig
## (tools/bake-soldier.cjs -> anims/soldier.json, baked to anims/soldier.res),
## hit zones on his bones (hitzones.js: head, neck, chest, belly, pelvis, arms,
## legs), and the web game's fighting (game.js): he hunts the player through
## the yard, stops where he sees him, fires bursts that hit by chance (farther,
## moving, crouched: less), limps on a hurt leg, goes down instead of dying
## now and then and fights on from the ground, and falls when killed.

const SCALE := 1.03
const LIB_RES := "res://anims/soldier.res"
const META_RES := "res://anims/soldier_meta.tres"
const HIT_LAYER := 16 # the hit zones (Area3D); the player's rounds look for them
const BODY_LAYER := 4
# hitzones.js: [zone, bone, to bone (or null: a sphere), radius, damage of [torso, head, limb], k]
const ZONES := [
	["head", "CC_Base_Head", null, 0.125, 1, 1.0],
	["neck", "CC_Base_NeckTwist01", "CC_Base_Head", 0.065, 1, 0.8],
	["chest", "CC_Base_Spine02", "CC_Base_NeckTwist01", 0.17, 0, 1.08],
	["belly", "CC_Base_Spine01", "CC_Base_Spine02", 0.15, 0, 0.95],
	["pelvis", "CC_Base_Pelvis", null, 0.16, 0, 0.9],
	["thighL", "CC_Base_L_Thigh", "CC_Base_L_Calf", 0.085, 2, 1.05],
	["thighR", "CC_Base_R_Thigh", "CC_Base_R_Calf", 0.085, 2, 1.05],
	["shinL", "CC_Base_L_Calf", "CC_Base_L_Foot", 0.065, 2, 0.85],
	["shinR", "CC_Base_R_Calf", "CC_Base_R_Foot", 0.065, 2, 0.85],
	["armL", "CC_Base_L_Upperarm", "CC_Base_L_Forearm", 0.055, 2, 0.9],
	["armR", "CC_Base_R_Upperarm", "CC_Base_R_Forearm", 0.055, 2, 0.9],
	["forearmL", "CC_Base_L_Forearm", "CC_Base_L_Hand", 0.045, 2, 0.75],
	["forearmR", "CC_Base_R_Forearm", "CC_Base_R_Hand", 0.045, 2, 0.75],
]
const GUN_DMG := [34.0, 100.0, 20.0] # the AR-15 (weapons.js): torso, head, limb

static var _lib: AnimationLibrary
static var _meta: Dictionary
static var bake := false # (main.gd --bakeanims): build from the JSON
static var baked_library: AnimationLibrary
static var baked_meta: Dictionary

var game: Node # game.gd: the player, the grid, the wave
var skel: Skeleton3D
var tree: AnimationTree
var tilt: Node3D
var rifle: Node3D
var muzzle: Node3D
var _hand: BoneAttachment3D
var _zones := [] # [Area3D, bone, to bone, radius]
var _flash: OmniLight3D
var _flash_t := 0.0
var _flash_mesh: MeshInstance3D
var _skel_path := ""
var _names := {}

# the fight
var hp := 100.0
var alive := true
var downed := false
var wound := {"legL": 0.0, "legR": 0.0, "armL": 0.0, "armR": 0.0}
var yaw := 0.0
var skill := 0.8
var role := "cover"
var sees := false
var see_t := 0.0
var aim_k := 0.0
var aim_t := 0.0
var burst := 0
var burst_gap := 0.5
var fire_t := 0.0
var path: PackedVector2Array
var path_i := 0
var repath := 0.0
var last_seen := Vector3.ZERO
var strafe := 1.0
var strafe_t := 0.0
var look_t := 0.0
var bleed := 0.0
var dead_t := 0.0
var speed_now := 0.0

func _ready() -> void:
	collision_layer = BODY_LAYER
	collision_mask = 1
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.75
	cs.shape = cap
	cs.position.y = 0.875
	add_child(cs)
	tilt = Node3D.new()
	tilt.name = "Tilt"
	add_child(tilt)
	var wrapper := Node3D.new()
	wrapper.name = "Wrapper"
	wrapper.rotation.y = PI
	wrapper.scale = Vector3.ONE * SCALE
	tilt.add_child(wrapper)
	var model: Node3D = load("res://assets/soldier.glb").instantiate()
	model.name = "Model"
	wrapper.add_child(model)
	skel = _find_skeleton(model)
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		# the near and the far model (soldiermodel.js isLod): Godot's own visibility ranges
		if m.name.begins_with("LOD_"):
			m.visibility_range_begin = 28.0
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			m.visibility_range_end = 28.0
	_skel_path = "Tilt/Wrapper/Model/" + str(model.get_path_to(skel))
	if _lib == null:
		if ResourceLoader.exists(LIB_RES) and not bake:
			_lib = load(LIB_RES)
			_meta = load(META_RES).data
		else:
			var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://anims/soldier.json"))
			_lib = _library(data)
			_meta = {"gun": data["clips"]["idle"]["frames"][0]["gun"], "muzzle": data["rifle"]["muzzle"]}
			baked_library = _lib
			baked_meta = _meta
	var player := AnimationPlayer.new()
	player.name = "Anim"
	add_child(player)
	player.root_node = NodePath("..")
	player.add_animation_library("", _lib)
	_build_tree(player)
	# his rifle in the right hand (no riflescope, no suppressor)
	_hand = BoneAttachment3D.new()
	skel.add_child(_hand)
	_hand.bone_name = _gbone("CC_Base_R_Hand_081")
	rifle = load("res://assets/soldier_rifle.glb").instantiate()
	_hand.add_child(rifle)
	rifle.transform = _m4(_meta["gun"])
	muzzle = Node3D.new()
	rifle.add_child(muzzle)
	var mz: Array = _meta["muzzle"]
	muzzle.position = Vector3(mz[0], mz[1], mz[2])
	_flash = OmniLight3D.new()
	_flash.light_color = Color(1.0, 0.7, 0.35)
	_flash.omni_range = 9.0
	_flash.light_energy = 0.0
	_flash.top_level = true
	add_child(_flash)
	_flash_mesh = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.4, 0.4)
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fm.albedo_color = Color(1.0, 0.72, 0.38)
	fm.albedo_texture = preload("res://scripts/player.gd")._radial_tex()
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	q.material = fm
	_flash_mesh.mesh = q
	_flash_mesh.top_level = true
	_flash_mesh.visible = false
	_flash_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_flash_mesh)
	_make_zones()
	# the skinned meshes' own boxes sit far off (the model's units): one about his
	# body (and a fall's reach) in their space, so they are culled where he is
	var root_box := AABB(Vector3(-1.4, -0.3, -1.4), Vector3(2.8, 2.5, 2.8))
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var to_local: Transform3D = (mi as MeshInstance3D).global_transform.affine_inverse() * global_transform
		(mi as MeshInstance3D).custom_aabb = to_local * root_box

func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var s := _find_skeleton(c)
		if s:
			return s
	return null

func _gbone(web_name: String) -> String:
	if _names.is_empty():
		for i in skel.get_bone_count():
			_names[skel.get_bone_name(i).replace(".", "")] = skel.get_bone_name(i)
	return _names.get(web_name, web_name)

## A zone's bone by the rig's name without its index (CC_Base_Head for CC_Base_Head_038).
func _bone_like(stem: String) -> int:
	for i in skel.get_bone_count():
		var n := skel.get_bone_name(i)
		if n.begins_with(stem + "_") and n.substr(stem.length() + 1).is_valid_int():
			return i
	return -1

static func _m4(e: Array) -> Transform3D:
	var b := Basis(Vector3(e[0], e[1], e[2]), Vector3(e[4], e[5], e[6]), Vector3(e[8], e[9], e[10]))
	return Transform3D(b, Vector3(e[12], e[13], e[14]))

func _library(data: Dictionary) -> AnimationLibrary:
	var lib := AnimationLibrary.new()
	var bones: Array = data["bones"]
	var fps := float(data["fps"])
	for cname in data["clips"]:
		var c: Dictionary = data["clips"][cname]
		var frames: Array = c["frames"]
		var a := Animation.new()
		a.length = float(c["len"])
		a.loop_mode = Animation.LOOP_LINEAR if c["loop"] else Animation.LOOP_NONE
		# the fall turns the whole of him about his feet
		var tr := a.add_track(Animation.TYPE_ROTATION_3D)
		a.track_set_path(tr, NodePath("Tilt"))
		var tp := a.add_track(Animation.TYPE_POSITION_3D)
		a.track_set_path(tp, NodePath("Tilt"))
		for fi in frames.size():
			var f: Dictionary = frames[fi]
			a.rotation_track_insert_key(tr, fi / fps, Quaternion(f["tq"][0], f["tq"][1], f["tq"][2], f["tq"][3]))
			a.position_track_insert_key(tp, fi / fps, Vector3(f["tp"][0], f["tp"][1], f["tp"][2]))
		for bi in bones.size():
			var bn: String = bones[bi]
			if bn.contains("_end_"):
				continue
			var path_b := NodePath(_skel_path + ":" + _gbone(bn))
			var rt := a.add_track(Animation.TYPE_ROTATION_3D)
			a.track_set_path(rt, path_b)
			var p0 := Vector3(frames[0]["p"][bi * 3], frames[0]["p"][bi * 3 + 1], frames[0]["p"][bi * 3 + 2])
			var moves := false
			for f in frames:
				if Vector3(f["p"][bi * 3], f["p"][bi * 3 + 1], f["p"][bi * 3 + 2]).distance_to(p0) > 0.01:
					moves = true
					break
			var pt := -1
			if moves or bi <= 3:
				pt = a.add_track(Animation.TYPE_POSITION_3D)
				a.track_set_path(pt, path_b)
			for fi in frames.size():
				var f: Dictionary = frames[fi]
				var q: Array = f["q"]
				a.rotation_track_insert_key(rt, fi / fps, Quaternion(q[bi * 4], q[bi * 4 + 1], q[bi * 4 + 2], q[bi * 4 + 3]))
				if pt >= 0:
					var p: Array = f["p"]
					a.position_track_insert_key(pt, fi / fps, Vector3(p[bi * 3], p[bi * 3 + 1], p[bi * 3 + 2]))
		lib.add_animation(cname, a)
	return lib

func _clip(n: String) -> AnimationNodeAnimation:
	var a := AnimationNodeAnimation.new()
	a.animation = n
	return a

func _upper_filter(node: AnimationNode) -> void:
	node.filter_enabled = true
	for i in skel.get_bone_count():
		var n := skel.get_bone_name(i)
		if n.contains("Thigh") or n.contains("Calf") or n.contains("Foot") or n.contains("Toe") or n.contains("Pelvis") or n.contains("Hip") or n.contains("Root") or n == "_rootJoint":
			continue
		node.set_filter_path(NodePath(_skel_path + ":" + n), true)

func _build_tree(player: AnimationPlayer) -> void:
	var bt := AnimationNodeBlendTree.new()
	var loco := AnimationNodeBlendSpace1D.new()
	loco.min_space = 0.0
	loco.max_space = 3.4
	loco.add_blend_point(_clip("idle"), 0.0, -1, "idle")
	loco.add_blend_point(_clip("walk"), 1.7, -1, "walk")
	loco.add_blend_point(_clip("run"), 3.4, -1, "run")
	bt.add_node("loco", loco)
	var loco_a := AnimationNodeBlendSpace1D.new()
	loco_a.min_space = 0.0
	loco_a.max_space = 3.4
	loco_a.add_blend_point(_clip("idle_aim"), 0.0, -1, "idle_aim")
	loco_a.add_blend_point(_clip("walk_aim"), 1.7, -1, "walk_aim")
	loco_a.add_blend_point(_clip("run"), 3.4, -1, "run")
	bt.add_node("loco_aim", loco_a)
	bt.add_node("aim", AnimationNodeBlend2.new())
	bt.connect_node("aim", 0, "loco")
	bt.connect_node("aim", 1, "loco_aim")
	bt.add_node("limp_clip", _clip("limp"))
	bt.add_node("limp", AnimationNodeBlend2.new())
	bt.connect_node("limp", 0, "aim")
	bt.connect_node("limp", 1, "limp_clip")
	bt.add_node("up", _clip("pitch_up"))
	bt.add_node("dn", _clip("pitch_down"))
	var p3 := AnimationNodeBlend3.new()
	_upper_filter(p3)
	bt.add_node("pitch", p3)
	bt.connect_node("pitch", 0, "dn")
	bt.connect_node("pitch", 1, "limp")
	bt.connect_node("pitch", 2, "up")
	var down := AnimationNodeBlendSpace1D.new()
	down.min_space = 0.0
	down.max_space = 0.3
	down.add_blend_point(_clip("down"), 0.0, -1, "down")
	down.add_blend_point(_clip("crawl"), 0.3, -1, "crawl")
	bt.add_node("down", down)
	bt.add_node("die_back", _clip("die_back"))
	bt.add_node("die_front", _clip("die_front"))
	var st := AnimationNodeTransition.new()
	for n in ["alive", "down", "die_back", "die_front"]:
		st.add_input(n)
	st.xfade_time = 0.25
	bt.add_node("state", st)
	bt.connect_node("state", 0, "pitch")
	bt.connect_node("state", 1, "down")
	bt.connect_node("state", 2, "die_back")
	bt.connect_node("state", 3, "die_front")
	bt.connect_node("output", 0, "state")
	tree = AnimationTree.new()
	add_child(tree)
	tree.anim_player = tree.get_path_to(player)
	tree.root_node = NodePath("..")
	tree.tree_root = bt
	tree.active = true

func _make_zones() -> void:
	for z in ZONES:
		var b := _bone_like(z[1])
		if b < 0:
			continue
		var b2: int = _bone_like(z[2]) if z[2] != null else -1
		var a := Area3D.new()
		a.collision_layer = HIT_LAYER
		a.collision_mask = 0
		a.monitoring = false
		a.monitorable = true
		var cs := CollisionShape3D.new()
		if b2 >= 0:
			var c := CapsuleShape3D.new()
			c.radius = z[3]
			c.height = 0.3
			cs.shape = c
		else:
			var s := SphereShape3D.new()
			s.radius = z[3]
			cs.shape = s
		a.add_child(cs)
		a.set_meta("zone", z[0])
		a.set_meta("of", z[4])
		a.set_meta("k", z[5])
		a.set_meta("enemy", self)
		a.top_level = true
		add_child(a)
		_zones.append([a, b, b2, z[3], cs])

## The zones follow his bones: a capsule from a bone to the next, a sphere on one.
func _place_zones() -> void:
	var g := skel.global_transform
	for z in _zones:
		var a: Area3D = z[0]
		var p: Vector3 = g * skel.get_bone_global_pose(z[1]).origin
		if z[2] >= 0:
			var q: Vector3 = g * skel.get_bone_global_pose(z[2]).origin
			var d := q - p
			var l := d.length()
			var y := d / maxf(l, 1e-4)
			var x := y.cross(Vector3.UP if absf(y.y) < 0.9 else Vector3.RIGHT).normalized()
			a.global_transform = Transform3D(Basis(x, y, x.cross(y)), (p + q) * 0.5)
			(z[4].shape as CapsuleShape3D).height = maxf(l + 2.0 * z[3], 2.0 * z[3] + 0.01)
		else:
			# the head's sphere sits up over the neck joint
			# (the head's sphere a little over the joint, toward his crown: up his body)
			var up := tilt.global_basis.y
			a.global_transform = Transform3D(Basis(), p + (up * 0.07 if a.get_meta("zone") == "head" else Vector3.ZERO))

# ------------------------------------------------------------------- the fight

func spawn_at(p: Vector3, wave: int) -> void:
	global_position = p
	hp = 100.0
	alive = true
	downed = false
	wound = {"legL": 0.0, "legR": 0.0, "armL": 0.0, "armR": 0.0}
	skill = clampf(0.75 + wave * 0.07, 0.75, 1.5)
	var r := randf()
	role = "rush" if wave >= 3 and r < 0.15 else ("flank" if wave >= 2 and r < 0.45 else "cover")
	burst = 0
	burst_gap = randf_range(0.2, 1.0)
	sees = false
	see_t = 0.0
	strafe = -1.0 if randf() < 0.5 else 1.0
	repath = 0.0
	path = PackedVector2Array()
	visible = true
	collision_layer = BODY_LAYER
	for z in _zones:
		z[0].collision_layer = HIT_LAYER
	tree.set("parameters/state/transition_request", "alive")

func take_hit(zone: String, of: int, k: float, dir: Vector3, point: Vector3) -> void:
	if not alive:
		return
	var dmg: float = GUN_DMG[of] * k
	last_seen = game.player.global_position
	sees = true
	see_t = 3.0
	if zone.begins_with("thigh") or zone.begins_with("shin"):
		var side := "legL" if zone.ends_with("L") else "legR"
		wound[side] = minf(1.0, wound[side] + 0.5)
	elif zone.begins_with("arm") or zone.begins_with("forearm"):
		var side2 := "armL" if zone.ends_with("L") else "armR"
		wound[side2] = minf(1.0, wound[side2] + 0.5)
	hp -= dmg
	game.on_hit(self, zone, point)
	if hp <= 0.0:
		# a round that would kill him (not in the head) puts him on the ground now and then
		if not downed and zone != "head" and zone != "neck" and randf() < 0.3:
			hp = 25.0
			downed = true
			bleed = 0.0
			tree.set("parameters/state/transition_request", "down")
			return
		die(dir, zone == "head")

func die(dir: Vector3, _head: bool) -> void:
	alive = false
	dead_t = 0.0
	# pushed along the round: forward onto his face if it came from behind
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var front := dir.dot(fwd) > 0.0
	tree.set("parameters/state/transition_request", "die_front" if front else "die_back")
	collision_layer = 0
	for z in _zones:
		z[0].collision_layer = 0
	_drop_rifle(dir)
	game.on_kill(self, _head)

func _drop_rifle(dir: Vector3) -> void:
	var xf := rifle.global_transform
	var rb := RigidBody3D.new()
	rb.collision_layer = 0
	rb.collision_mask = 1
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(0.06, 0.2, 0.85)
	cs.shape = bx
	cs.position = Vector3(0, -0.05, -0.15)
	rb.add_child(cs)
	rb.mass = 3.5
	game.add_child(rb)
	rb.global_transform = Transform3D(xf.basis.orthonormalized(), xf.origin)
	rifle.get_parent().remove_child(rifle)
	rb.add_child(rifle)
	rifle.transform = Transform3D(Basis().scaled(xf.basis.get_scale()), Vector3.ZERO)
	rb.linear_velocity = dir * 1.2 + Vector3(randf_range(-0.5, 0.5), 1.2, randf_range(-0.5, 0.5))
	rb.angular_velocity = Vector3(randf_range(-4, 4), randf_range(-3, 3), randf_range(-5, 5))
	set_meta("dropped", rb)

func reset_rifle() -> void:
	if has_meta("dropped"):
		var rb: RigidBody3D = get_meta("dropped")
		rifle.get_parent().remove_child(rifle)
		_hand.add_child(rifle)
		rifle.transform = _m4(_meta["gun"])
		rb.queue_free()
		remove_meta("dropped")

func _physics_process(dt: float) -> void:
	_flash_t -= dt
	_flash.light_energy = 5.0 if _flash_t > 0.0 else 0.0
	_flash_mesh.visible = _flash_t > 0.0
	if not visible:
		return
	if not alive:
		dead_t += dt
		return
	if has_meta("frozen"):
		_place_zones()
		return
	var pl: Node3D = game.player
	var me := global_position
	var to := pl.global_position - me
	var dist := Vector2(to.x, to.z).length()
	# sight: now and then, a look from his eyes to the player's chest
	look_t -= dt
	if look_t <= 0.0:
		look_t = 0.2
		var can: bool = dist < 90.0 and game.line_clear(me + Vector3(0, 1.5 if not downed else 0.5, 0), pl.global_position + Vector3(0, 1.2 - 0.4 * pl.crouch, 0))
		if can:
			var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
			var facing := fwd.dot(Vector3(to.x, 0, to.z).normalized())
			if facing > -0.2 or dist < 8.0 or sees or pl.firing and dist < 40.0:
				if not sees and game.audio and randf() < 0.6:
					game.audio.play_at("callout", me + Vector3(0, 1.6, 0), clampf(-dist * 0.25, -14.0, 0.0))
				sees = true
				see_t = 3.0
				last_seen = pl.global_position
		else:
			see_t -= 0.2
			if see_t <= 0.0:
				sees = false
	var move := Vector2.ZERO
	var spd := 0.0
	var want_yaw := yaw
	var firing := false
	if downed:
		# from the ground: one-handed bursts at him, and he bleeds out
		bleed += dt
		if bleed > 25.0:
			die(Vector3(sin(yaw), 0, cos(yaw)), false)
			return
		want_yaw = atan2(-to.x, -to.z)
		if sees:
			firing = _fight(dt, dist, pl)
	elif sees and dist < 70.0:
		want_yaw = atan2(-to.x, -to.z)
		firing = _fight(dt, dist, pl)
		var far := 26.0 if role != "rush" else 8.0
		var close := 9.0 if role != "rush" else 3.0
		var d2 := Vector2(to.x, to.z) / maxf(dist, 0.01)
		strafe_t -= dt
		if strafe_t <= 0.0:
			strafe_t = randf_range(1.5, 3.5)
			if randf() < 0.4:
				strafe = -strafe
		if dist > far:
			move = d2
			spd = 2.6 if role == "rush" else 1.7
		elif dist < close:
			move = -d2
			spd = 1.3
		elif not firing:
			move = Vector2(-d2.y, d2.x) * strafe
			spd = 2.0 if role == "rush" else 1.1
	else:
		# hunting: along the grid to where he last knew the player was
		var goal := last_seen if last_seen != Vector3.ZERO else pl.global_position
		repath -= dt
		if repath <= 0.0 or path_i >= path.size():
			repath = randf_range(1.0, 2.0)
			path = game.find_path(Vector2(me.x, me.z), Vector2(goal.x, goal.z))
			path_i = 1
		if path_i < path.size():
			var wp := path[path_i]
			var d := wp - Vector2(me.x, me.z)
			if d.length() < 0.7:
				path_i += 1
			else:
				move = d.normalized()
				spd = 3.3 if dist > 20.0 or role == "flank" else 2.2
				want_yaw = atan2(-move.x, -move.y)
		elif Vector2(goal.x - me.x, goal.z - me.z).length() < 2.0:
			last_seen = Vector3.ZERO
	# a hurt leg slows him; a downed man crawls if at all
	var leg: float = maxf(wound.legL, wound.legR)
	if leg > 0.0:
		spd = minf(spd, 3.4 - 2.2 * leg) * (1.0 - 0.3 * leg)
	if downed:
		spd = 0.0
	yaw = lerp_angle(yaw, want_yaw, 1.0 - exp(-dt * 8.0))
	rotation.y = yaw
	var v := Vector3(move.x, 0, move.y) * spd
	speed_now = lerpf(speed_now, v.length(), 1.0 - exp(-dt * 6.0))
	velocity.x = v.x
	velocity.z = v.z
	velocity.y = -0.5 if is_on_floor() else velocity.y - 9.8 * dt
	move_and_slide()
	# the pose
	aim_k = move_toward(aim_k, 1.0 if sees else 0.0, dt * 4.0)
	tree.set("parameters/loco/blend_position", speed_now)
	tree.set("parameters/loco_aim/blend_position", speed_now)
	tree.set("parameters/aim/blend_amount", aim_k)
	tree.set("parameters/limp/blend_amount", leg * minf(1.0, speed_now))
	tree.set("parameters/down/blend_position", 0.0)
	var pitch := atan2(to.y + (1.2 - 0.4 * pl.crouch) - 1.4, maxf(dist, 0.5)) if sees else 0.0
	tree.set("parameters/pitch/blend_amount", clampf(pitch / 0.6, -1.0, 1.0) * aim_k)
	_place_zones()

## Aim, then fire bursts; true while a burst is on.
func _fight(dt: float, dist: float, pl: Node3D) -> bool:
	if aim_k < 0.8:
		return false
	if burst > 0:
		fire_t -= dt
		if fire_t <= 0.0:
			fire_t = 0.1
			_shoot(dist, pl)
			burst -= 1
			if burst == 0:
				burst_gap = randf_range(0.7, 1.6) / skill
		return true
	burst_gap -= dt
	if burst_gap <= 0.0:
		burst = (1 + randi() % 2) if downed else (3 + randi() % 3)
		fire_t = 0.0
	return false

func _shoot(dist: float, pl: Node3D) -> void:
	var m := muzzle.global_position
	var aim_at: Vector3 = pl.global_position + Vector3(0, 1.3 - 0.45 * pl.crouch, 0)
	var dir := (aim_at - m).normalized()
	_flash_t = 0.05
	_flash.global_position = m
	_flash_mesh.global_position = m + dir * 0.05
	var p := clampf(0.8 - dist * 0.0105, 0.1, 0.72) * (0.78 if Vector2(pl.velocity.x, pl.velocity.z).length() > 1.6 else 1.0) * skill * (0.92 if pl.aiming else 1.0)
	p *= 1.0 - 0.32 * pl.crouch
	p *= 0.6 if burst == 1 else 1.0
	p *= (0.5 if wound.armL >= 0.5 else 1.0) * (1.0 - 0.45 * wound.armR)
	p *= 0.5 if downed else 1.0
	var hit: bool = randf() < p and game.line_clear(m, aim_at)
	game.enemy_shot(self, m, aim_at, hit, dist)
