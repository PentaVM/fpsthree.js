class_name OwnBody
extends Node3D
## The player's own body as his eyes see it, looking down: the character again, in the hero's
## pose, without the head and the arms (those are the viewmodel's), a step behind the eyes.

var hero: Hero
var model: Node3D
var skel: Skeleton3D
var _off: Array[int] = []
var _back: Array[int] = []

func setup(h: Hero) -> void:
	hero = h
	model = load("res://assets/character.glb").instantiate()
	var w := Node3D.new()
	w.rotation.y = PI
	w.scale = Vector3.ONE * Hero.SCALE
	add_child(w)
	w.add_child(model)
	skel = model.find_children("*", "Skeleton3D", true, false)[0]
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		Looks.body(mi)
		mi.layers = ViewModel.VM_LAYERS # (not in the ground's mirror, where the hero himself stands)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for k in ["neck", "upL", "upR"]:
		_off.append(hero.rig.B[k])
	for k in ["waist", "sp1", "sp1b", "sp2", "neck"]:
		if hero.rig.B.has(k):
			_back.append(hero.rig.B[k])
	visible = false

func update(on: bool, yaw: float, at: Vector3, eye: Vector3) -> void:
	visible = on
	if not on:
		return
	var b := Basis(Vector3.UP, yaw)
	global_transform = Transform3D(b, at + b.z * 0.2)
	for i in skel.get_bone_count():
		skel.set_bone_pose_position(i, hero.skel.get_bone_pose_position(i))
		skel.set_bone_pose_rotation(i, hero.skel.get_bone_pose_rotation(i))
	for i in _off:
		skel.set_bone_pose_scale(i, Vector3.ONE * 0.001)
	# the eyes of the game sit at the chest (1.42 m): what the neck would put in front of them is
	# folded down under them, however he leans or crouches, and the hips stay under the head
	var place := func(k: String) -> Vector3: return skel.global_transform * skel.get_bone_global_pose(hero.rig.B[k]).origin
	var hip: Vector3 = place.call("hip")
	var n: Vector3 = place.call("neck")
	var k := clampf((eye.y - 0.26 - hip.y) / maxf(n.y - hip.y, 0.05), 0.15, 1.0)
	for i in _back:
		skel.set_bone_pose_position(i, skel.get_bone_pose_position(i) * k)
	n = place.call("neck")
	var want := eye + b.z * 0.13
	global_position += Vector3(want.x - n.x, 0, want.z - n.z)
