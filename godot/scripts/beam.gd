class_name Beam
extends Node3D
## What the thing on the gun's side sends out (mounts.gd "side"): the laser's spot where the gun
## points, with the thread of it that the rain shows, or the light's cone. It comes from the gun as
## it is seen, in either view, and goes where the gun goes: down in a reload, aside in a run.

const CANDELA := 17000.0
const REACH := 60.0 # m

var game: Game
var player: Player
var on := true
var only := "" # of one that has both: "" both, or which
var wet := true # it rains (weather.gd)
var spot := Vector3.ZERO # where the laser ends
var _light: SpotLight3D
var _dot: MeshInstance3D
var _ray: MeshInstance3D
var _mats: Array[ShaderMaterial] = []
var _t := 0.0

func _ready() -> void:
	process_priority = 50 # (after the gun and the eye have moved)
	_light = SpotLight3D.new()
	_light.light_color = Color(0.93, 0.97, 1.0)
	_light.light_energy = CANDELA / 60.0 # (world.gd LIGHT_DIV)
	_light.spot_angle = 27.0
	_light.spot_angle_attenuation = 0.5
	_light.spot_range = 55.0
	_light.spot_attenuation = 2.0
	_light.shadow_enabled = true
	_light.shadow_bias = 0.04
	_light.shadow_normal_bias = 1.2
	_light.shadow_caster_mask = Weather.CASTERS
	# a hot middle, its spill, and the ring of the lamp's edge
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.16, 0.30, 0.46, 0.80, 0.86, 0.94, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1), Color(0.93, 0.93, 0.93), Color(0.5, 0.5, 0.52), Color(0.34, 0.34, 0.36), Color(0.26, 0.26, 0.28), Color(0.30, 0.30, 0.33), Color(0.10, 0.10, 0.12), Color(0, 0, 0)])
	var x := GradientTexture2D.new()
	x.width = 256
	x.height = 256
	x.fill = GradientTexture2D.FILL_RADIAL
	x.fill_from = Vector2(0.5, 0.5)
	x.fill_to = Vector2(1.0, 0.5)
	x.gradient = g
	_light.light_projector = x
	_light.visible = false
	add_child(_light)
	Weigh.add(_light, 7.0)
	for thread in [false, true]:
		var q := QuadMesh.new()
		q.size = Vector2.ONE
		var mi := MeshInstance3D.new()
		mi.mesh = q
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/laser.gdshader")
		m.set_shader_parameter("thread", thread)
		m.render_priority = 2
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3.ONE * -200.0, Vector3.ONE * 400.0) # (its shader places it)
		mi.visible = false
		add_child(mi)
		_mats.append(m)
		if thread:
			_ray = mi
		else:
			_dot = mi

## Has the gun in the hands one of the two, and which.
func kind() -> String:
	return Mounts.shines(Mounts.build(game.gun["id"])) if not game.gun.is_empty() else ""

## On and off; one that has both goes from both to its laser, its light and neither.
func flip() -> void:
	var k := kind()
	if k == "":
		return
	if k != "both":
		on = not on
	elif not on:
		on = true
		only = ""
	elif only == "light":
		on = false
	else:
		only = "laser" if only == "" else "light"
	Sfx.ui("empty", -10.0, 1.7)

func shining() -> bool:
	return on and kind() != ""

## Does it give the player away?
func shows() -> bool:
	return _light.visible

## Both, once, before the player's eye (game.gd rehearse).
var trial := false

func _process(dt: float) -> void:
	_t += dt
	if trial:
		var c := player.cam.global_transform
		for n: Node3D in [_light, _dot, _ray]:
			n.visible = true
		_light.global_transform = c
		for m in _mats:
			m.set_shader_parameter("from", c * Vector3(0.1, -0.1, -0.5))
			m.set_shader_parameter("to", c * Vector3(0, 0, -3.0))
		return
	var k := kind() if on and not game.dead else ""
	if k == "both" and only != "":
		k = only
	var third := player.third > 0.5
	var vm := player.vm
	var p: Dictionary = player.hero.gun["parts"] if third else vm.parts
	var from: Node3D = p.get("lamp")
	if from == null or not third and not vm.visible:
		k = ""
	_light.visible = k == "light" or k == "both"
	_dot.visible = k == "laser" or k == "both"
	_ray.visible = _dot.visible
	if k == "":
		return
	if k != "light" and p.get("ray"):
		from = p["ray"]
	var cam := player.cam
	var at: Vector3
	var way: Vector3
	var eye := cam.global_position
	if third:
		at = from.global_position
		way = -player.hero.rifle.global_basis.z.normalized()
		eye = at
	else:
		at = vm.to_world(from, cam).origin
		# (the gun is drawn through a lens of its own: so much more, or less, does it turn)
		var k0 := tan(deg_to_rad(cam.fov / 2.0)) / tan(deg_to_rad(vm.fov / 2.0))
		way = (cam.global_basis * Basis.from_euler(Vector3(vm.stray.x, vm.stray.y, 0.0) * k0, EULER_ORDER_YXZ) * Vector3.FORWARD).normalized()
	if k != "laser":
		# (from ahead of the gun: its own barrel and hands do not stand in the light)
		var m: Vector3 = player.hero.muzzle.global_position if third else vm.to_world(vm.parts["muzzle"], cam).origin
		m += way * 0.06
		_light.look_at_from_position(m, m + way, Vector3.UP if absf(way.y) < 0.98 else Vector3.RIGHT)
	if k == "light":
		return
	var hit := Phys.ray(self, eye, eye + way * REACH, Phys.SOLID)
	var far := REACH if hit.is_empty() else eye.distance_to(hit["position"])
	for e: Enemy in game.enemies:
		if e.alive or e.dying:
			var to := e.global_position + Vector3(0, 1.0, 0) - eye
			var d := to.dot(way)
			if d > 0.3 and d < far + 1.0 and (to - way * d).length_squared() < 2.0:
				var h: Dictionary = e.body.hit_test(eye, way, far)
				if not h.is_empty():
					far = float(h["t"])
	spot = eye + way * far
	_dot.visible = far < REACH - 0.1
	for m in _mats:
		m.set_shader_parameter("from", at)
		m.set_shader_parameter("to", spot)
		m.set_shader_parameter("t", fposmod(_t, 64.0))
	_mats[1].set_shader_parameter("air", lerpf(0.10, 1.0, 1.0 if wet else 0.0))
