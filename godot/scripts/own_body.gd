class_name OwnBody
extends Node3D
## The player's own body as his eyes see it, looking down: the character again, in the hero's
## pose, without the head and the arms (those are the viewmodel's), a step behind the eyes.

var hero: Hero
var model: Node3D
var skel: Skeleton3D
var _off := PackedInt32Array()
var _back := PackedInt32Array()
var _seen := PackedInt32Array() # the bones that matter: all but those of the head and the arms, which are folded away
var _hip := 0
var _neck := 0

func setup(h: Hero) -> void:
	hero = h
	model = Skins.model("res://assets/character.glb").instantiate()
	var w := Node3D.new()
	w.rotation.y = PI
	w.scale = Vector3.ONE * Hero.SCALE
	add_child(w)
	w.add_child(model)
	skel = model.find_children("*", "Skeleton3D", true, false)[0]
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		mi.mesh = Lods.from(mi.mesh, 1) # (as the hero's: hero.gd)
		Looks.body(mi)
		mi.layers = ViewModel.VM_LAYERS # (not in the ground's mirror, where the hero himself stands)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for k in ["neck", "upL", "upR"]:
		_off.append(hero.rig.B[k])
	for k in ["waist", "sp1", "sp1b", "sp2", "neck"]:
		if hero.rig.B.has(k):
			_back.append(hero.rig.B[k])
	_hip = hero.rig.B["hip"]
	_neck = hero.rig.B["neck"]
	for i in skel.get_bone_count():
		var up := skel.get_bone_parent(i)
		while up >= 0 and not _off.has(up):
			up = skel.get_bone_parent(up)
		if up < 0:
			_seen.append(i)
	for i in _off:
		skel.set_bone_pose_scale(i, Vector3.ONE * 0.001)
	visible = false

const ROUND := {"neck": 0.22, "sp2": 0.27, "sp1": 0.3, "hip": 0.32, "thigh": 0.28, "calf": 0.24, "foot": 0.36} # what there is of him about each
var _marks := {} # bone -> that
var _was_on := false

## Whether any of him is before the eyes. Looking ahead none of it is, and the card worked out all of his triangles to
## find that out.
func _before(cam: Camera3D) -> bool:
	if _marks.is_empty():
		for k: String in ROUND:
			for q in [k, k + "L", k + "R"]:
				if hero.rig.B.has(q) and hero.rig.B[q] >= 0:
					_marks[hero.rig.B[q]] = ROUND[k]
	var sides := cam.get_frustum()
	var G := skel.global_transform
	for b: int in _marks:
		var p := G * skel.get_bone_global_pose(b).origin
		var r: float = _marks[b]
		if not sides.any(func(q: Plane) -> bool: return q.distance_to(p) > r):
			return true
	return false

func update(on: bool, yaw: float, at: Vector3, eye: Vector3, cam: Camera3D) -> void:
	var anew := on and not _was_on
	_was_on = on
	if not on:
		visible = false
		return
	var his := hero.skel
	if anew: # (the rest of them stay where they are on their parents while he lives)
		for i in _seen:
			skel.set_bone_pose_position(i, his.get_bone_pose_position(i))
	var b := Basis(Vector3.UP, yaw)
	global_transform = Transform3D(b, at + b.z * 0.2)
	for i in _seen:
		skel.set_bone_pose_rotation(i, his.get_bone_pose_rotation(i))
	skel.set_bone_pose_position(_hip, his.get_bone_pose_position(_hip))
	for i in _back:
		skel.set_bone_pose_position(i, his.get_bone_pose_position(i))
	# the eyes of the game sit at the chest (1.42 m): what the neck would put in front of them is
	# folded down under them, however he leans or crouches, and the hips stay under the head
	var G := skel.global_transform
	var hip := G * skel.get_bone_global_pose(_hip).origin
	var n := G * skel.get_bone_global_pose(_neck).origin
	var k := clampf((eye.y - 0.26 - hip.y) / maxf(n.y - hip.y, 0.05), 0.15, 1.0)
	for i in _back:
		skel.set_bone_pose_position(i, skel.get_bone_pose_position(i) * k)
	n = G * skel.get_bone_global_pose(_neck).origin
	var want := eye + b.z * 0.13
	global_position += Vector3(want.x - n.x, 0, want.z - n.z)
	visible = _before(cam)
