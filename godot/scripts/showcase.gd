class_name Showcase
extends TextureRect
## A gun of the arsenal on a turntable of its own, lit like a studio: a drag turns it.

var U := 1.0
var _vp: SubViewport
var _turn: Node3D
var _cam: Camera3D
var _yaw := -0.5
var _tilt := 0.12
var _idle := 0.0
var _r := 0.4
var _r_to := 0.4
var _c := Vector3.ZERO # the middle of it
var _c_to := Vector3.ZERO
var _g := {}

func _init(unit: float) -> void:
	U = unit
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mouse_filter = Control.MOUSE_FILTER_STOP
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.size = Vector2i(64, 64)
	_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_vp)
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0, 0, 0, 0)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.62, 0.7, 0.8)
	e.ambient_light_energy = 1.1
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_white = 3.0
	var sky := Sky.new()
	var g := GradientTexture2D.new()
	g.width = 64
	g.height = 32
	g.fill_from = Vector2(0, 0)
	g.fill_to = Vector2(0, 1)
	var gr := Gradient.new()
	gr.colors = PackedColorArray([Color(0.95, 0.97, 1), Color(0.35, 0.38, 0.42), Color(0.06, 0.06, 0.07)])
	gr.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	g.gradient = gr
	var pm := PanoramaSkyMaterial.new()
	pm.panorama = g
	sky.sky_material = pm
	e.sky = sky
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	we.environment = e
	_vp.add_child(we)
	for l in [[Vector3(-50, 35, 0), Color(1, 0.93, 0.84), 2.6], [Vector3(-20, -150, 0), Color(0.6, 0.78, 1), 2.2], [Vector3(-5, 100, 0), Color(1, 0.7, 0.42), 0.9]]:
		var d := DirectionalLight3D.new()
		d.rotation_degrees = l[0]
		d.light_color = l[1]
		d.light_energy = l[2]
		_vp.add_child(d)
	_turn = Node3D.new()
	_vp.add_child(_turn)
	_cam = Camera3D.new()
	_cam.fov = 24.0
	_cam.near = 0.02
	_cam.cull_mask &= ~(1 << 11) # (another place than the one played in: shaders/map/lamps.gdshaderinc)
	_vp.add_child(_cam)
	texture = _vp.get_texture()

func _exit_tree() -> void:
	_g = {}
	Looks.tidy()

func show_gun(id: String) -> void:
	for c in _turn.get_children():
		c.queue_free()
		Looks.tidy()
	_g = Weapons.make(id, Settings.v["camo"] != "none")
	Mounts.dress(_g)
	_turn.add_child(_g["root"])
	_studio()
	_r = _r_to
	_c = _c_to

## What it wears has changed: only that is changed.
func refit() -> void:
	if not _g.is_empty() and Mounts.dress(_g):
		_studio()
		Looks.tidy()

## Its lit parts by this light, and how much room it takes.
func _studio() -> void:
	var root: Node3D = _g["root"]
	var box := AABB()
	var first := true
	for m in root.find_children("*", "MeshInstance3D", true, false):
		var sm := (m as MeshInstance3D).material_override as ShaderMaterial
		if sm and sm.shader == Optics.SHADER and sm.get_shader_parameter("studio") != 1.0:
			sm = sm.duplicate()
			sm.set_shader_parameter("studio", 1.0)
			m.material_override = sm
		for i in (m as MeshInstance3D).mesh.get_surface_count():
			var lit := (m as MeshInstance3D).get_active_material(i) as ShaderMaterial
			if lit and lit.get_shader_parameter("studio") != 1.0 and lit.get_shader_parameter("emission") is Vector3 and lit.get_shader_parameter("emission") != Vector3.ZERO:
				lit = lit.duplicate()
				lit.set_shader_parameter("studio", 1.0)
				m.set_surface_override_material(i, lit)
		var t := Transform3D.IDENTITY
		var k: Node = m
		while k != null and k is Node3D:
			t = (k as Node3D).transform * t
			if k == root:
				break
			k = k.get_parent()
		if not (m as MeshInstance3D).is_visible_in_tree():
			continue
		var b: AABB = t * (m as MeshInstance3D).mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	_c_to = box.get_center() - root.position
	_r_to = maxf(Vector2(box.size.x, box.size.z).length(), box.size.y * 1.6) * 0.5

func _process(dt: float) -> void:
	var s := Vector2i((size * U).max(Vector2(16, 16)))
	if _vp.size != s:
		_vp.size = s
	_idle += dt
	_r = lerpf(_r, _r_to, 1.0 - exp(-dt * 9.0))
	_c = _c.lerp(_c_to, 1.0 - exp(-dt * 9.0))
	if not _g.is_empty():
		(_g["root"] as Node3D).position = -_c
	if _idle > 1.5:
		_yaw += dt * 0.35
	_turn.basis = Basis(Vector3.UP, _yaw - PI * 0.5)
	var asp := float(s.x) / s.y
	var half := tan(deg_to_rad(_cam.fov) * 0.5)
	var dist := _r * 1.02 / (half * asp) + _r * 0.25
	dist = maxf(dist, _r * 0.62 / half)
	_cam.look_at_from_position(Vector3(0, sin(_tilt), cos(_tilt)) * dist, Vector3.ZERO)

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_yaw += e.relative.x * 0.01
		_tilt = clampf(_tilt + e.relative.y * 0.006, -0.7, 1.0)
		_idle = 0.0
		accept_event()
