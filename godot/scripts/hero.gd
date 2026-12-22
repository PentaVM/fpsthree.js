extends Node3D
## The player's third-person body: character.glb on the clips baked from the web
## game's procedural rig (tools/bake-anims.cjs -> anims/hero.json), blended by an
## AnimationTree: walking about the plane (standing, aiming, crouched), the look's
## pitch on the upper body, and the reload over it. The rifle rides the right hand.

const SCALE := 0.0254 * 1.03 # metres per model unit (character.js CHARACTER.scale)
const WALK := 2.6
const RUN := 5.0
const CW := 1.25
const FILL_LAYER := 8 # lit by the camera's fill (character.js withFill), nothing else is

var skel: Skeleton3D
var tree: AnimationTree
var rifle: Node3D
var muzzle: Node3D
var reload_len := 2.4
var _reload_t := -1.0
var _skel_path := ""
const LIB_RES := "res://anims/hero.res"
const META_RES := "res://anims/hero_meta.tres"
var rebuild := OS.get_cmdline_user_args().has("--bakeanims") # build from the JSON and keep it (main.gd saves it)
var library: AnimationLibrary
var meta: Dictionary

func _ready() -> void:
	var wrapper := Node3D.new()
	wrapper.rotation.y = PI # the model faces +z; the body faces -z
	wrapper.scale = Vector3.ONE * SCALE
	add_child(wrapper)
	var model: Node3D = load("res://assets/character.glb").instantiate()
	wrapper.add_child(model)
	skel = _find_skeleton(model)
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		(mi as MeshInstance3D).layers = 1 | FILL_LAYER
	_skel_path = str(model.get_path_to(skel))
	# the clips: baked to anims/hero.res (tools/bake_anims.gd), else read from the JSON
	var data: Dictionary
	var lib: AnimationLibrary
	if ResourceLoader.exists(LIB_RES) and not rebuild:
		lib = load(LIB_RES)
		data = load(META_RES).data
	else:
		data = JSON.parse_string(FileAccess.get_file_as_string("res://anims/hero.json"))
		lib = _library(data)
		library = lib
		meta = {"rifle": data["rifle"], "gun": data["clips"]["idle"]["frames"][0]["gun"], "reload_len": data["clips"]["reload"]["len"]}
		data = meta
	var player := AnimationPlayer.new()
	player.name = "Anim"
	model.add_child(player)
	player.root_node = NodePath("..")
	player.add_animation_library("", lib)
	_build_tree(model, player, data)
	# the rifle, in the right hand as the web rig holds it
	var hand := BoneAttachment3D.new()
	skel.add_child(hand)
	hand.bone_name = _gbone("ValveBipedBip01_R_Hand_011")
	var gun_m: Array = data["gun"]
	rifle = load("res://assets/hero_rifle.glb").instantiate()
	hand.add_child(rifle)
	rifle.transform = _m4(gun_m)
	for mi in rifle.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		(mi as MeshInstance3D).layers = 1 | FILL_LAYER
	muzzle = Node3D.new()
	rifle.add_child(muzzle)
	var mz: Array = data["rifle"]["muzzle"]
	muzzle.position = Vector3(mz[0], mz[1], mz[2])
	reload_len = float(data["reload_len"])

func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var s := _find_skeleton(c)
		if s:
			return s
	return null

# three.js drops the dots from node names: map the clip's names to the skeleton's
var _names := {}
func _gbone(web_name: String) -> String:
	if _names.is_empty():
		for i in skel.get_bone_count():
			_names[skel.get_bone_name(i).replace(".", "")] = skel.get_bone_name(i)
	return _names.get(web_name, web_name)

static func _m4(e: Array) -> Transform3D:
	# three's column-major elements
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
		for bi in bones.size():
			var bn: String = bones[bi]
			if bn.contains("_end_"):
				continue
			var path := NodePath(_skel_path + ":" + _gbone(bn))
			var rt := a.add_track(Animation.TYPE_ROTATION_3D)
			a.track_set_path(rt, path)
			# offsets: only where they move (the pelvis), the rest stay at rest
			var p0 := Vector3(frames[0]["p"][bi * 3], frames[0]["p"][bi * 3 + 1], frames[0]["p"][bi * 3 + 2])
			var moves := false
			for f in frames:
				var p := Vector3(f["p"][bi * 3], f["p"][bi * 3 + 1], f["p"][bi * 3 + 2])
				if p.distance_to(p0) > 0.01:
					moves = true
					break
			var pt := -1
			if moves or bi <= 1:
				pt = a.add_track(Animation.TYPE_POSITION_3D)
				a.track_set_path(pt, path)
			for fi in frames.size():
				var f: Dictionary = frames[fi]
				var q: Array = f["q"]
				var t := fi / fps
				a.rotation_track_insert_key(rt, t, Quaternion(q[bi * 4], q[bi * 4 + 1], q[bi * 4 + 2], q[bi * 4 + 3]))
				if pt >= 0:
					var p: Array = f["p"]
					a.position_track_insert_key(pt, t, Vector3(p[bi * 3], p[bi * 3 + 1], p[bi * 3 + 2]))
		lib.add_animation(cname, a)
	return lib

func _clip(n: String) -> AnimationNodeAnimation:
	var a := AnimationNodeAnimation.new()
	a.animation = n
	return a

func _space(pts: Array) -> AnimationNodeBlendSpace2D:
	var s := AnimationNodeBlendSpace2D.new()
	s.min_space = Vector2(-2.2, -2.2)
	s.max_space = Vector2(2.2, 2.2)
	for p in pts:
		s.add_blend_point(_clip(p[0]), p[1], -1, p[0])
	return s

func _upper_filter(node: AnimationNode) -> void:
	node.filter_enabled = true
	for i in skel.get_bone_count():
		var n := skel.get_bone_name(i)
		if n.contains("Thigh") or n.contains("Calf") or n.contains("Foot") or n.contains("Toe") or n.contains("Pelvis") or n == "_rootJoint":
			continue
		node.set_filter_path(NodePath(_skel_path + ":" + n), true)

func _build_tree(model: Node, player: AnimationPlayer, _data: Dictionary) -> void:
	var bt := AnimationNodeBlendTree.new()
	bt.add_node("stand", _space([["idle", Vector2.ZERO], ["walk_f", Vector2(0, 1)], ["walk_b", Vector2(0, -1)], ["walk_l", Vector2(-1, 0)], ["walk_r", Vector2(1, 0)], ["run_f", Vector2(0, RUN / WALK)]]))
	bt.add_node("stand_aim", _space([["idle_aim", Vector2.ZERO], ["awalk_f", Vector2(0, 0.7)], ["awalk_b", Vector2(0, -0.7)], ["awalk_l", Vector2(-0.7, 0)], ["awalk_r", Vector2(0.7, 0)]]))
	var k := CW / WALK
	bt.add_node("crouch", _space([["cidle", Vector2.ZERO], ["cwalk_f", Vector2(0, k)], ["cwalk_b", Vector2(0, -k)], ["cwalk_l", Vector2(-k, 0)], ["cwalk_r", Vector2(k, 0)]]))
	bt.add_node("crouch_aim", _space([["cidle_aim", Vector2.ZERO], ["cwalk_f", Vector2(0, k)], ["cwalk_b", Vector2(0, -k)], ["cwalk_l", Vector2(-k, 0)], ["cwalk_r", Vector2(k, 0)]]))
	bt.add_node("aim_s", AnimationNodeBlend2.new())
	bt.add_node("aim_c", AnimationNodeBlend2.new())
	bt.add_node("crouch_b", AnimationNodeBlend2.new())
	bt.connect_node("aim_s", 0, "stand")
	bt.connect_node("aim_s", 1, "stand_aim")
	bt.connect_node("aim_c", 0, "crouch")
	bt.connect_node("aim_c", 1, "crouch_aim")
	bt.connect_node("crouch_b", 0, "aim_s")
	bt.connect_node("crouch_b", 1, "aim_c")
	# the look's pitch: the upper body toward the poses at +-0.75 rad
	bt.add_node("up_h", _clip("hpitch_up"))
	bt.add_node("up_a", _clip("pitch_up"))
	bt.add_node("dn_h", _clip("hpitch_down"))
	bt.add_node("dn_a", _clip("pitch_down"))
	bt.add_node("up", AnimationNodeBlend2.new())
	bt.add_node("dn", AnimationNodeBlend2.new())
	bt.connect_node("up", 0, "up_h")
	bt.connect_node("up", 1, "up_a")
	bt.connect_node("dn", 0, "dn_h")
	bt.connect_node("dn", 1, "dn_a")
	var p3 := AnimationNodeBlend3.new()
	_upper_filter(p3)
	bt.add_node("pitch", p3)
	bt.connect_node("pitch", 0, "dn")
	bt.connect_node("pitch", 1, "crouch_b")
	bt.connect_node("pitch", 2, "up")
	var shot := AnimationNodeOneShot.new()
	shot.fadein_time = 0.12
	shot.fadeout_time = 0.2
	_upper_filter(shot)
	bt.add_node("reload", shot)
	bt.add_node("reload_clip", _clip("reload"))
	bt.connect_node("reload", 0, "pitch")
	bt.connect_node("reload", 1, "reload_clip")
	bt.connect_node("output", 0, "reload")
	tree = AnimationTree.new()
	model.add_child(tree)
	tree.anim_player = tree.get_path_to(player)
	tree.root_node = NodePath("..")
	tree.tree_root = bt
	tree.active = true

## The state, as the web's character.update takes it: fwd/side in m/s in the
## body's frame, aim and crouch 0..1, pitch in radians.
func drive(fwd: float, side: float, aim: float, crouch: float, pitch: float) -> void:
	var v := Vector2(side / WALK, fwd / WALK)
	tree.set("parameters/stand/blend_position", v)
	tree.set("parameters/stand_aim/blend_position", v)
	tree.set("parameters/crouch/blend_position", v)
	tree.set("parameters/crouch_aim/blend_position", v)
	tree.set("parameters/aim_s/blend_amount", aim)
	tree.set("parameters/aim_c/blend_amount", aim)
	tree.set("parameters/crouch_b/blend_amount", crouch)
	tree.set("parameters/up/blend_amount", aim)
	tree.set("parameters/dn/blend_amount", aim)
	tree.set("parameters/pitch/blend_amount", clampf(pitch / 0.75, -1.0, 1.0))

func start_reload() -> void:
	tree.set("parameters/reload/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)

func muzzle_xform() -> Transform3D:
	return muzzle.global_transform
