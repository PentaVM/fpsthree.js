class_name Beam
extends Node3D
## What the thing on the gun's side sends out (mounts.gd "side"): the laser's spot where the gun
## points, with the thread of it that the rain shows, or the light's cone. It comes from the gun as
## it is seen, in either view, and goes where the gun goes: down in a reload, aside in a run.

const CANDELA := 30000.0
const REACH := 120.0 # m
const EVERYTHING := 0x1FFFFF # the render layers it lights (the yard's still pieces too, the last: tools/lit.gd)

var game: Game
var player: Player
var on := true
var only := "" # of one that has both: "" both, or which
var wet := true # it rains (weather.gd)
var spot := Vector3.ZERO # where the laser ends
var _light: SpotLight3D
var _back: Spark # what the thing it shines on gives back to the room, and to the gun
var _full := CANDELA / 60.0 # (world.gd LIGHT_DIV)
var _met := 4.0 # how far off what it shines on is
var _dot: MeshInstance3D
var _ray: MeshInstance3D
var _mats: Array[ShaderMaterial] = []
var _t := 0.0
var _worn := Quaternion.IDENTITY

func _ready() -> void:
	process_priority = 50 # (after the gun and the eye have moved)
	_light = SpotLight3D.new()
	_light.light_color = Color(0.93, 0.97, 1.0)
	var inside: Dictionary = Site.KINDS.get(Settings.place(), {})
	if not inside.is_empty(): # (in the measure of that map's light: a wall ten metres off well lit, one at thirty hardly)
		_full = 130.0 / pow(2.0, float(inside["ev"][0]))
	_light.light_energy = _full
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
	_back = Spark.new()
	_back.light_color = Color(0.96, 0.96, 0.93)
	_back.light_energy = _full * 0.03
	_back.held = -1.0
	_back.omni_range = 13.0
	_back.visible = false
	add_child(_back)
	Lit.sparks.append(_back)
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

## Has the gun in the hands one of the two, and which. Within dark walls who has none lights a lamp
## on his helmet.
## Whether what it lights throws a shadow (Ajustes, Rendimiento).
func shades(yes: bool) -> void:
	_light.shadow_enabled = yes

func kind() -> String:
	var k := Mounts.shines(Mounts.build(game.gun["id"])) if not game.gun.is_empty() else ""
	return "light" if k == "" and game.site else k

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
	_shine(dt)
	_give_back(dt)

func _give_back(dt: float) -> void:
	_back.visible = _light.visible
	if not _light.visible:
		return
	var o := _light.global_position
	var d := -_light.global_basis.z
	var h := Phys.ray(self, o, o + d * 24.0, Phys.WORLD | Phys.DOOR)
	var far := 24.0 if h.is_empty() else o.distance_to(h["position"])
	for e in game.enemies:
		if e.alive:
			var to: Vector3 = e.global_position + Vector3(0, 1.1, 0) - o
			var a := to.dot(d)
			if a > 0.3 and a < far and (to - d * a).length_squared() < 0.16:
				far = a
	if game.site: # (leaves in the way: they get as much of it as a wall there would)
		far = lerpf(far, game.site.leaves(o, d, far), 0.7)
	_met += (far - _met) * (1.0 - exp(-dt * (9.0 if far < _met else 4.0)))
	# (an eye closes before a near wall and opens to a far one: the camera's own does so only by a little)
	_light.light_energy = _full * (clampf(pow(_met / 7.0, 1.7), 0.005, 1.8) if game.site else clampf(pow(_met / 13.0, 1.7), 0.002, 1.0))
	var n: Vector3 = h["normal"] if not h.is_empty() else -d
	n = (n - d * 0.6).normalized()
	_back.visible = not h.is_empty()
	_back.light_energy = _light.light_energy * 0.05 / maxf(1.0, _met / 6.0)
	var at := o + d * maxf(0.2, _met - 0.12)
	_back.global_position = at
	_back.set_meta("cut", Vector4(-n.x, -n.y, -n.z, -n.dot(at)))

## (said again, the engine looks anew at all that it lights)
var on_held := true # whether it falls on his gun and hands too
func _only(mask: int) -> void:
	on_held = mask == EVERYTHING
	mask = OwnLight.falls(mask)
	if _light.light_cull_mask != mask:
		_light.light_cull_mask = mask

func _shine(dt: float) -> void:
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
	var worn := from == null and game.site != null
	if worn and k == "light":
		_light.visible = true
		_dot.visible = false
		_ray.visible = false
		var h := player.cam.global_transform
		if third:
			var e := player.eye()
			_light.global_transform = Transform3D(player.hero.rifle.global_basis.orthonormalized(), e + Vector3(0, 0.12, 0) - player.hero.rifle.global_basis.z.normalized() * 0.22)
		else: # (it follows the head a little behind)
			var at0 := h * Vector3(0.1, 0.1, 0.0)
			_worn = _worn.slerp(h.basis.get_rotation_quaternion(), 1.0 - exp(-dt * 16.0)) if not on_held else h.basis.get_rotation_quaternion()
			_light.global_transform = Transform3D(Basis(_worn), at0)
		_only(EVERYTHING & ~ViewModel.VM_LAYERS) # (not on his own gun and hands, right under it)
		return
	_only(EVERYTHING)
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
		var wall := Phys.ray(self, eye if not third else m - way * 0.9, m + way * 0.25, Phys.WORLD | Phys.DOOR) # (its muzzle against a wall: the light stays on this side of it)
		if not wall.is_empty():
			m = (wall["position"] as Vector3) - way * 0.25
		_light.look_at_from_position(m, m + way, Vector3.UP if absf(way.y) < 0.98 else Vector3.RIGHT)
	if k == "light":
		return
	var hit := Phys.ray(self, eye, eye + way * REACH, Phys.SOLID)
	var far := REACH if hit.is_empty() else eye.distance_to(hit["position"])
	for e in game.enemies:
		if e.alive or e.dying:
			var to: Vector3 = e.global_position + Vector3(0, 1.0, 0) - eye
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
