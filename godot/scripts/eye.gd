class_name Eye
extends SubViewport
## What the player's eye sees, drawn as a picture of its own; the window itself draws nothing but the finish over it
## (post.gdshader) and what is written on the screen. The finish read the window's own picture before, and for that
## the engine copied all of it aside and made seven smaller ones of it, every frame. This one is read as it lies.
## Whatever camera is the current one of the window is this one's: nobody else needs to know.

static var I: Eye

var soft: Array[SubViewport] = [] # the picture out of focus: a quarter, a sixteenth and a sixty-fourth of its size
var _soft_on := -1
var _cam: Camera3D
var _k := 1.0 # its size, of the window's
var _root: Viewport
const PICTURES := &"pictures" # (the group of every other one that is drawn for a frame)

func setup(root: Viewport) -> void:
	I = self
	name = "Eye"
	_root = root
	root.disable_3d = true
	root.physics_object_picking = false
	var own := func(k: String) -> Variant: return ProjectSettings.get_setting_with_override("rendering/" + k)
	# (a viewport that is not the window asks the project nothing by itself)
	positional_shadow_atlas_size = own.call("lights_and_shadows/positional_shadow/atlas_size")
	positional_shadow_atlas_16_bits = own.call("lights_and_shadows/positional_shadow/atlas_16_bits")
	for i in 4:
		set_positional_shadow_atlas_quadrant_subdiv(i, root.get_positional_shadow_atlas_quadrant_subdiv(i))
	root.positional_shadow_atlas_size = 0
	screen_space_aa = own.call("anti_aliasing/quality/screen_space_aa")
	mesh_lod_threshold = own.call("mesh_lod/lod_change/threshold_pixels")
	msaa_3d = Viewport.MSAA_4X
	gui_disable_input = true
	handle_input_locally = false
	audio_listener_enable_3d = false
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.size_changed.connect(_sized)
	RenderingServer.frame_pre_draw.connect(_see)
	_sized()

## On a map lit beforehand one light alone throws shadows, the torch, and for an instant that of a blast: a quarter of
## the ground that the yard's floods need, of which the torch has as much as it had.
func one_lamp() -> void:
	positional_shadow_atlas_size = 4096
	set_positional_shadow_atlas_quadrant_subdiv(0, Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_1)

func _exit_tree() -> void:
	if I == self:
		I = null

## The small ones, for the water on the lens and what is round a riflescope. Each is made of the one before it.
func blurs(m: ShaderMaterial, over: Node) -> void:
	for i in 3:
		var v := SubViewport.new()
		v.name = "Soft%d" % i
		v.add_to_group(PICTURES)
		v.disable_3d = true
		v.render_target_update_mode = SubViewport.UPDATE_DISABLED
		var r := ColorRect.new()
		r.set_anchors_preset(Control.PRESET_FULL_RECT)
		var sm := ShaderMaterial.new()
		sm.shader = preload("res://shaders/soft.gdshader")
		sm.set_shader_parameter("from", get_texture() if i == 0 else soft[i - 1].get_texture())
		r.material = sm
		v.add_child(r)
		over.add_child(v)
		soft.append(v)
		m.set_shader_parameter("soft%d" % i, v.get_texture())
	_sized()

## How many of them are needed now: none, the first (a riflescope) or all three (a wet lens).
func soften(n: int) -> void:
	if n == _soft_on:
		return
	_soft_on = n
	for i in soft.size():
		soft[i].render_target_update_mode = SubViewport.UPDATE_ALWAYS if i < n else SubViewport.UPDATE_DISABLED

func sized(k: float) -> void:
	_k = k
	_sized()

## Whether the window shows it larger than it is drawn.
func grown() -> bool:
	return _k < 0.995

func _sized() -> void:
	var w := _root.get_visible_rect().size
	if _root is Window:
		w = Vector2((_root as Window).size)
	var s := Vector2i(maxi(16, roundi(w.x * _k)), maxi(16, roundi(w.y * _k)))
	if s != size:
		size = s
	for i in soft.size():
		var q := Vector2i(maxi(4, int(w.x) >> (2 + i * 2)), maxi(4, int(w.y) >> (2 + i * 2)))
		if soft[i].size != q:
			soft[i].size = q
			(soft[i].get_child(0) as Control).size = q

func _see() -> void:
	var c := _root.get_camera_3d()
	if c != _cam:
		_cam = c
		RenderingServer.viewport_attach_camera(get_viewport_rid(), c.get_camera_rid() if c else RID())

## Every picture that is drawn for a frame, the window's too: what a frame costs is the sum of them.
func all() -> Array[RID]:
	var o: Array[RID] = [_root.get_viewport_rid(), get_viewport_rid()]
	for v: SubViewport in get_tree().get_nodes_in_group(PICTURES): # (each says so where it is made: to go through every node there is took seven thousandths of a phone's second)
		if v.render_target_update_mode != SubViewport.UPDATE_DISABLED:
			o.append(v.get_viewport_rid())
	return o
