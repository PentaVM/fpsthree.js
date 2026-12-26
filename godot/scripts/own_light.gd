class_name OwnLight
extends Node
## What the materials of a migrated map are told of the lamps that move or flare, where they light themselves
## (shaders/map/own.gdshaderinc: the lighter renderer's, a phone's): the torch with its shadow, a blast with its own, the
## lamps over what is for sale, and the rooms as what shines sees them. The lamps are still the engine's: they draw the
## shadows and light all the rest.

const BOOM := Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_16 # (eight halves to the quarter's side of 2048: 512 each)
const NEAR := 0.025 # (metres: from where the engine draws a lamp's shadow)
const SOFT := 2.0 # (how much softer than its picture the engine takes a shadow to be, at this quality)

## What lights itself is in this render layer in place of the first: the engine's lamps pass it by, and what each of them
## falls on has not to be found again and again (what he holds has one of its own already).
const MINE := 1 << 9

static var I: OwnLight
static var on := false # the place shown is one of these
static var _site_lit := {} # a shader -> the same, that sums the lamps itself (shaders/map/lamps.gdshaderinc)
static var bulbs: Array[SpotLight3D] = [] # the lamps over what is for sale (barrier.gd): whoever makes one tells it here

var beam: Beam
var _eye: Eye
var _shade: Texture2DRD # the engine's picture of the shadows
var _asked := false
var _site: Site
var _booms := true
var _told := {} # what the materials know, so as not to say it again

static func wanted() -> bool:
	return Trail.has("luz") and RenderingServer.get_current_rendering_method() == "mobile" and RenderingServer.get_rendering_device() != null

## Before anything of the place is made: whether it is one whose things light themselves.
static func begin(site: Site) -> void:
	on = site != null and wanted()

## The render layers that a lamp of the engine's own falls on.
static func falls(mask: int) -> int:
	return mask & ~(MINE | ViewModel.VM_LAYERS) if on else mask

static func lit(s: Shader) -> Shader:
	if not on:
		return s
	if not _site_lit.has(s):
		var n := Shader.new()
		n.code = s.code.replace("shader_type spatial;", "shader_type spatial;\n#define SITE")
		_site_lit[s] = n
	return _site_lit[s]

## A thing whose materials are all of these.
static func mine(g: GeometryInstance3D) -> void:
	if on and g.layers & 1:
		g.layers = g.layers & ~1 | MINE

## What is drawn into the shadows' picture must not hold it, and what is seen from both sides, or in part, is drawn there
## with its own material (the rest with one of the engine's, the same for all). Such a thing has its shadow thrown by
## another of the same shape, that is not seen. (of all that is under n, once dressed)
static func casts(n: Node) -> void:
	if not on:
		return
	var all := n.find_children("*", "GeometryInstance3D", true, false)
	if n is GeometryInstance3D:
		all.append(n)
	for g: GeometryInstance3D in all:
		if g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON or g.has_node("Shade"):
			continue
		var mi := g as MeshInstance3D
		var many := g as MultiMeshInstance3D
		var me: Mesh = mi.mesh if mi else (many.multimesh.mesh if many and many.multimesh else null)
		var holds := false
		for i in me.get_surface_count() if me else 0:
			var m := (g.material_override if g.material_override else (mi.get_active_material(i) if mi else me.surface_get_material(i))) as ShaderMaterial
			holds = holds or m != null and _holds(m.shader.code)
		if not holds:
			continue
		var s: GeometryInstance3D
		if mi:
			s = Meld.shade(me, true)
			(s as MeshInstance3D).skin = mi.skin
			(s as MeshInstance3D).skeleton = mi.skeleton
		else:
			s = MultiMeshInstance3D.new()
			(s as MultiMeshInstance3D).multimesh = many.multimesh
			s.material_override = Meld.shade_material(true)
			s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		s.name = "Shade"
		s.set_meta("made", true) # (it is none of the pieces that the map was kept with: seen.gd)
		s.layers = g.layers
		s.custom_aabb = g.custom_aabb
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.add_child(s)

static func _holds(c: String) -> bool:
	if not c.contains("#define SITE") and not c.contains("shaders/map/") or c.contains("#define CUT") or c.contains("depth_draw_never"):
		return false
	return c.contains("cull_disabled") or c.contains("#define HELD") or c.contains("#define SWAY")

func setup(eye: Eye, b: Beam, site: Site) -> void:
	I = self
	name = "OwnLight"
	process_priority = 90 # (after the torch, the fires and all that is lit has moved)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_eye = eye
	beam = b
	_site = site
	for i in [2, 3]: # (no other light throws one here: where each is has to be known)
		eye.set_positional_shadow_atlas_quadrant_subdiv(i, Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_DISABLED)
	RenderingServer.global_shader_parameter_set(&"g_lens", b._light.light_projector)
	for l in bulbs:
		l.light_cull_mask = falls(l.light_cull_mask)
	if Fx.I:
		Fx.I._flash_light.light_cull_mask = falls(Fx.I._flash_light.light_cull_mask)
		Fx.I._flash_light.shadow_caster_mask |= MINE
	b._light.shadow_caster_mask |= MINE

func _exit_tree() -> void:
	if I == self:
		I = null
		on = false
		bulbs.clear()
	for k: StringName in [&"g_lamp_at", &"g_boom_at", &"g_room_n"]:
		RenderingServer.global_shader_parameter_set(k, Vector4.ZERO)
	RenderingServer.global_shader_parameter_set(&"g_bulbs", 0.0)
	for k: StringName in [&"g_shade", &"g_lens", &"g_bulb", &"g_room_of", &"g_room", &"g_room_seen"]:
		RenderingServer.global_shader_parameter_set(k, null)
	_seen = null
	if _shade:
		_shade.texture_rd_rid = RID()

## The picture of the shadows, found where the engine keeps it: it gives it no name, but whatever it makes takes the last
## place that was left. So a few small things are made and given back, and then it is told to make that picture again.
## Done as soon as the eye draws, behind the curtain (boot.gd). Were it ever not to be found, the engine lights the map.
func find() -> void:
	if _asked:
		return
	_asked = true
	var t := Time.get_ticks_msec()
	var rd := RenderingServer.get_rendering_device()
	var wide := _eye.positional_shadow_atlas_size
	var f := RDTextureFormat.new()
	f.width = 4
	f.height = 4
	f.format = RenderingDevice.DATA_FORMAT_R8_UNORM
	f.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
	var c := get_viewport().get_camera_3d()
	var l := SpotLight3D.new() # (one that throws a shadow has to be there for it to be made)
	l.light_energy = 0.001
	l.spot_range = 3.0
	l.shadow_enabled = true
	add_child(l)
	if c:
		l.global_transform = c.global_transform
	for go in 4:
		_eye.positional_shadow_atlas_size = 0 # (what there was is given back)
		await RenderingServer.frame_post_draw
		var had: Array[RID] = []
		for i in 64: # (others are made meanwhile, on other threads: there are places left)
			had.append(rd.texture_create(f, RDTextureView.new()))
		for r in had:
			rd.free_rid(r)
		_eye.positional_shadow_atlas_size = wide
		for i in 3:
			await RenderingServer.frame_post_draw
			var got := _seek(rd, had, wide)
			if got.is_valid():
				_shade = Texture2DRD.new()
				_shade.texture_rd_rid = got
				RenderingServer.global_shader_parameter_set(&"g_shade", _shade)
				break
		if _shade:
			break
	l.queue_free()
	print("the shadows' picture: ", _shade != null, " in ", Time.get_ticks_msec() - t, " ms")
	if _shade == null: # (all of them light all then, and what lights itself has the air's light and the rooms' alone)
		_site.engine_lit()
		on = false
		for all: Light3D in bulbs + [beam._light, Fx.I._flash_light]:
			all.light_cull_mask = 0xFFFFFFFF
		for k: StringName in [&"g_lamp_at", &"g_boom_at"]:
			_say(k, Vector4.ZERO)
		_say(&"g_bulbs", 0.0)
		set_process(false)

func _seek(rd: RenderingDevice, had: Array[RID], wide: int) -> RID:
	var from := had[-1].get_id() >> 32
	for i in range(had.size() - 1, -1, -1):
		var place := had[i].get_id() & 0xFFFFFFFF
		for k in range(1, 3000):
			var r := rid_from_int64((from + k) << 32 | place)
			if not rd.texture_is_valid(r):
				continue
			var f := rd.texture_get_format(r)
			if f.width == wide and f.height == wide and f.usage_bits & RenderingDevice.TEXTURE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT:
				return r
			break
	return RID()

func _say(k: StringName, v: Variant) -> void:
	if _told.get(k) != v:
		_told[k] = v
		RenderingServer.global_shader_parameter_set(k, v)

static func _hue(l: Light3D) -> Vector4:
	var c := l.light_color.srgb_to_linear() * l.light_energy * PI
	return Vector4(c.r, c.g, c.b, (l as SpotLight3D).spot_attenuation if l is SpotLight3D else (l as OmniLight3D).omni_attenuation)

func _process(_dt: float) -> void:
	if not _asked and _eye.render_target_update_mode == SubViewport.UPDATE_ALWAYS:
		find()
	_torch(beam._light)
	_boom(Fx.I._flash_light if Fx.I else null)
	_bulbs()

## A lamp's shadows are drawn again when it moves, or when what it falls on does: and it falls on none of these, for the
## engine. So it is told of it as moved, by a hundredth of a millimetre.
var _odd := false
func _again(l: Light3D) -> void:
	_odd = not _odd
	var x := l.global_transform
	x.origin.y += 1e-5 if _odd else 0.0
	RenderingServer.instance_set_transform(l.get_instance(), x)

func _torch(l: SpotLight3D) -> void:
	if not l.is_visible_in_tree() or l.light_energy <= 0.0:
		_say(&"g_lamp_at", Vector4.ZERO)
		return
	_again(l)
	_say(&"g_lamp_held", float(beam.on_held))
	var x := l.global_transform.orthonormalized()
	var o := x.origin
	var w := -x.basis.z
	_say(&"g_lamp_at", Vector4(o.x, o.y, o.z, 1.0 / l.spot_range))
	_say(&"g_lamp_hue", _hue(l))
	_say(&"g_lamp_way", Vector4(w.x, w.y, w.z, cos(deg_to_rad(l.spot_angle))))
	# (as the engine has them for a shadow half as wide as its whole picture: light_storage.cpp)
	_say(&"g_lamp_is", Vector4(1.0 / l.spot_angle_attenuation, l.shadow_normal_bias * 10.0 / 2048.0, l.shadow_bias / 100.0 * SOFT, 1.0 if l.shadow_enabled and _shade else 0.0))
	# near is one and far nothing; the first quarter of the picture is its own (eye.gd one_lamp)
	var half := Projection(Vector4(0.25, 0, 0, 0), Vector4(0, 0.25, 0, 0), Vector4(0, 0, -0.5, 0), Vector4(0.25, 0.25, 0.5, 1))
	_say(&"g_lamp_in", half * Projection.create_perspective(l.spot_angle * 2.0, 1.0, NEAR, l.spot_range) * Projection(x.affine_inverse()))

func _boom(l: OmniLight3D) -> void:
	var on := l != null and l.visible and l.light_energy > 0.0
	if on != _booms: # (a place for its shadow only while there is one: the torch keeps to its own)
		_booms = on
		_eye.set_positional_shadow_atlas_quadrant_subdiv(1, BOOM if on else Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_DISABLED)
	if not on:
		_say(&"g_boom_at", Vector4.ZERO)
		return
	_again(l)
	var o := l.global_position
	_say(&"g_boom_at", Vector4(o.x, o.y, o.z, 1.0 / l.omni_range))
	_say(&"g_boom_hue", _hue(l))
	_say(&"g_boom_is", Vector4(l.shadow_normal_bias * 10.0 / 512.0, l.shadow_bias, 1.0 if l.shadow_enabled and _shade else 0.0, 0.0))

var _bulb: ImageTexture # a line for each: where, its light, where it looks
var _lines := PackedFloat32Array()
func _bulbs() -> void:
	if bulbs.is_empty():
		_say(&"g_bulbs", 0.0)
		return
	var on: Array[SpotLight3D] = []
	for i in range(bulbs.size() - 1, -1, -1):
		if not is_instance_valid(bulbs[i]):
			bulbs.remove_at(i)
		elif bulbs[i].is_visible_in_tree():
			on.append(bulbs[i])
	if on.size() > 8:
		var c := get_viewport().get_camera_3d()
		var eye := c.global_position if c else Vector3.ZERO
		on.sort_custom(func(a: SpotLight3D, b: SpotLight3D) -> bool: return a.global_position.distance_squared_to(eye) < b.global_position.distance_squared_to(eye))
		on.resize(8)
	_say(&"g_bulbs", float(on.size()))
	var all := PackedFloat32Array()
	all.resize(3 * 8 * 4)
	for i in on.size():
		var l := on[i]
		var o := l.global_position
		var h := _hue(l)
		var w := -l.global_basis.z.normalized()
		var j := 0
		for x: float in [o.x, o.y, o.z, 1.0 / l.spot_range, h.x, h.y, h.z, h.w, w.x, w.y, w.z, cos(deg_to_rad(l.spot_angle))]:
			all[i * 12 + j] = x
			j += 1
	if all == _lines:
		return
	_lines = all
	var im := Image.create_from_data(3, 8, false, Image.FORMAT_RGBAF, all.to_byte_array())
	if _bulb:
		_bulb.update(im)
	else:
		_bulb = ImageTexture.create_from_image(im)
		RenderingServer.global_shader_parameter_set(&"g_bulb", _bulb)

## The rooms as polished things see them, drawn beforehand (tools/rooms.gd).
static func rooms_of(site: Site) -> String:
	return "res://maps/%s/rooms_%s.res" % [site.get_meta("id"), "day" if site.get_meta("day", false) else "night"]

## Told to the materials; false where there are none: the engine then draws them as the place opens (site.gd _mirrors).
static var _seen: Resource
static func rooms(site: Site) -> bool:
	var f := rooms_of(site)
	if not on or not ResourceLoader.exists(f):
		return false
	var d: Resource = load(f)
	_seen = d
	RenderingServer.global_shader_parameter_set(&"g_room_seen", d.get_meta("seen"))
	RenderingServer.global_shader_parameter_set(&"g_room_of", d.get_meta("of"))
	RenderingServer.global_shader_parameter_set(&"g_room", d.get_meta("rooms"))
	for k: String in ["lo", "edge", "n"]:
		RenderingServer.global_shader_parameter_set("g_room_" + k, d.get_meta(k))
	return true
