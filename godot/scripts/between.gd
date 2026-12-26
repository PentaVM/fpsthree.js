class_name Between
extends Node
## Pictures made between two drawn ones (ZeroFG 1.3's dense flow, carried to the engine's own compute programs:
## shaders/between, where its licence is named). The eye draws one picture for every two or three that the screen shows.
## The one it has just drawn waits its turn: first comes what lies between it and the one before, each point brought
## along its motion from both, then itself. What is written on the screen is drawn anew over every one of them.
## Only where the card is what does not keep up with the screen: else all of them are drawn.

static var I: Between

var ways := 0 # how many are shown for one that is drawn: as chosen in the menu (0: none is made)
var on := false # (now)
var always := false # (checks: whatever the card says, and however long it takes)
var drawn := 0 # how many the eye has drawn, and how many were made: for who counts them
var made := 0

var _eye: Eye
var _post: ShaderMaterial
var _view: SubViewport # nothing is seen in it: it is drawn after the eye and before the window, and that is when the work is done
var _works: Works
var _step := 0 # which of those shown for one drawn comes now
var _joined := false
var _size := Vector2i.ZERO
var _was_cam: Camera3D
var _was := Transform3D()
var _was_tan := Vector2.ONE
var _t0 := 0
var _pair := 50.0 # (thousandths of a second from one drawn to the next)
var _n := 0
var _since := 0
var _mean := 0.0
var _calm := 0
var _asked := 0
var _open := false

func setup(eye: Eye, post: ShaderMaterial) -> void:
	I = self
	name = "Between"
	_eye = eye
	_post = post
	if RenderingServer.get_rendering_device() == null:
		return
	_view = SubViewport.new()
	_view.name = "Between"
	_view.size = Vector2i(16, 16)
	_view.own_world_3d = true
	_view.world_3d = World3D.new()
	_view.msaa_3d = Viewport.MSAA_DISABLED
	_view.positional_shadow_atlas_size = 0
	_view.gui_disable_input = true
	_view.audio_listener_enable_3d = false
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var cam := Camera3D.new()
	var comp := Compositor.new()
	_works = Works.new()
	comp.compositor_effects = [_works]
	cam.compositor = comp
	_view.add_child(cam)
	add_child(_view)
	RenderingServer.frame_pre_draw.connect(_turn)

func _exit_tree() -> void:
	if I == self:
		I = null
	if _works:
		RenderingServer.frame_pre_draw.disconnect(_turn)
		_post.set_shader_parameter("screen", _eye.get_texture() if is_instance_valid(_eye) else null)
		_post.set_shader_parameter("unsure", null)
		_works.clear()

func choose(n: int) -> void:
	_asked = n
	if _works and _open and n > 0:
		while not _works.make():
			pass
	ways = n if _works and _works.ready() else 0

## The start is over: from here on it may be used.
func open(frame: Callable) -> void:
	if _works and _asked > 0:
		while not _works.make():
			await frame.call()
	_open = true
	choose(_asked)

## Whether the card is what holds the screen up: looked at once a second.
func _late() -> bool:
	if always:
		return true
	var now := Time.get_ticks_usec()
	_n += 1
	if now - _since < 1000000:
		return on
	_mean = (now - _since) / 1000.0 / _n
	_n = 0
	_since = now
	var hz := DisplayServer.screen_get_refresh_rate()
	var beat := 1000.0 / (hz if hz > 20.0 else 60.0)
	if Engine.max_fps > 0:
		beat = maxf(beat, 1000.0 / Engine.max_fps)
	var card := 0.0
	for v in _eye.all():
		RenderingServer.viewport_set_measure_render_time(v, true)
		card += RenderingServer.viewport_get_measured_render_time_gpu(v)
	if not on:
		_calm = 0
		# (what is made between spares the drawing alone, on the card and on the processor: not what the game itself takes)
		var draws := card + RenderingServer.viewport_get_measured_render_time_cpu(_eye.get_viewport_rid()) + RenderingServer.get_frame_setup_time_cpu()
		return _mean > beat * 1.15 and _mean < 400.0 and (card < 1.0 or draws > _mean * 0.4)
	_calm = _calm + 1 if card >= 1.0 and card < beat * 0.7 else 0
	return _calm < 3

func _switch(to: bool) -> void:
	on = to
	_step = 0
	_was_cam = null
	_n = 0
	_since = Time.get_ticks_usec()
	_calm = 0
	if not on:
		_others(true)
		_eye.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_show(false)

## The other pictures (the wet ground's mirror, the haze, those out of focus) belong to the one that is drawn.
func _others(live: bool) -> void:
	for v: SubViewport in get_tree().get_nodes_in_group(Eye.PICTURES):
		if v.render_target_update_mode == SubViewport.UPDATE_ALWAYS:
			RenderingServer.viewport_set_update_mode(v.get_viewport_rid(), RenderingServer.VIEWPORT_UPDATE_ALWAYS if live else RenderingServer.VIEWPORT_UPDATE_DISABLED)

func _show(between: bool) -> void:
	_post.set_shader_parameter("screen", _works.seen if between else _eye.get_texture())
	_post.set_shader_parameter("made", between)

func _turn() -> void:
	var b: Bench = get_parent().bench # (what is being measured is what is drawn)
	var want := ways > 1 and not get_tree().paused and not (b and b.on) and _late()
	if want != on:
		_switch(want)
	if not on:
		return
	if _eye.size != _size: # (what it had drawn is gone)
		_step = 0
	if _step == 0:
		_draw_one()
		return
	_others(false)
	var more := _joined and _step < ways - 1
	if more:
		_works.job = Works.AGAIN
		_works.when = _phase(_step)
		_view.render_target_update_mode = SubViewport.UPDATE_ONCE
		made += 1
	_show(more)
	_step = (_step + 1) % ways

## When the i-th of those made is: they are shown one a beat of the screen, the drawn one after them, and that one stays
## until the next are there.
func _phase(i: int) -> float:
	var hz := DisplayServer.screen_get_refresh_rate()
	var beat := 1000.0 / (hz if hz > 20.0 else 60.0)
	return clampf(1.0 - (ways - 1 - i) * beat / maxf(_pair, beat * ways), (i + 1.0) / ways, 0.9)

func _draw_one() -> void:
	var now := Time.get_ticks_usec()
	var took := (now - _t0) / 1000.0
	_t0 = now
	if took < 400.0:
		_pair = lerpf(_pair, took, 0.2)
	_others(true)
	_eye.render_target_update_mode = SubViewport.UPDATE_ONCE
	drawn += 1
	var cam := _eye._cam
	var from := RenderingServer.texture_get_rd_texture(RenderingServer.viewport_get_texture(_eye.get_viewport_rid()))
	if cam == null or not from.is_valid():
		_was_cam = null
		_step = 0
		_show(false)
		return
	var fresh := _works.fit(from, _eye.size)
	_size = _eye.size
	var at := cam.get_camera_transform()
	var pr := cam.get_camera_projection()
	var tans := Vector2(1.0 / pr.x.x, 1.0 / pr.y.y)
	# (nothing lies between two that have nothing to do with each other)
	_joined = not fresh and cam == _was_cam and (took < 400.0 or always) and at.origin.distance_to(_was.origin) < 3.0 \
		and at.basis.get_rotation_quaternion().angle_to(_was.basis.get_rotation_quaternion()) < 0.9 and absf(log(tans.y / _was_tan.y)) < 0.3
	if _joined:
		_works.far = _turned(_was.basis, _was_tan, at.basis, tans)
		_works.back = _turned(at.basis, tans, _was.basis, _was_tan)
		_works.when = _phase(0)
		made += 1
	_works.job = Works.WHOLE if _joined else Works.ALONE
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	_was_cam = cam
	_was = at
	_was_tan = tans
	_show(_joined)
	_step = 1 if _joined else 0

## Where a far point goes, in shares of the picture, from one camera's to another's.
static func _turned(a: Basis, ta: Vector2, b: Basis, tb: Vector2) -> Basis:
	var out := Basis(Vector3(2.0 * ta.x, 0, 0), Vector3(0, -2.0 * ta.y, 0), Vector3(-ta.x, ta.y, -1.0))
	var into := Basis(Vector3(0.5 / tb.x, 0, 0), Vector3(0, -0.5 / tb.y, 0), Vector3(-0.5, -0.5, -1.0))
	return into * (b.orthonormalized().transposed() * a.orthonormalized()) * out


## The work itself, on the card, between the eye's picture and the window's.
class Works:
	extends CompositorEffect
	enum {NONE, ALONE, WHOLE, AGAIN}
	const NAMES := ["down", "slope", "patch", "dense", "final"]
	const PROGRAMS: Array[RDShaderSPIRV] = [preload("res://shaders/between/down.res"), preload("res://shaders/between/slope.res"),
		preload("res://shaders/between/patch.res"), preload("res://shaders/between/dense.res"), preload("res://shaders/between/final.res")]
	var job := NONE
	var when := 0.5
	var far := Basis()
	var back := Basis()
	var seen: Texture2DRD
	var unsure: Texture2DRD
	var rd: RenderingDevice
	var _sh := {}
	var _pipe := {}
	var _smp: RID
	var _size := Vector2i.ZERO
	var _from := RID()
	var _grid: Array[Vector2i] = []
	var _all: Array[RID] = [] # what is made anew with the picture's size
	var _keep: Array[RID] = [] # the picture before, and room for this one
	var _light: Array[RID] = []
	var _slope: Array = [[], []]
	var _patch: Array[RID] = []
	var _dense: Array[RID] = []
	var _out := RID()
	var _doubt := RID()
	var _sets := {}
	var _r := 0 # which of the two is the later

	func _init() -> void:
		effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
		rd = RenderingServer.get_rendering_device()

	## One more of its programs asked of the card's driver: whether it was the last, or it would not have it. (Not while the
	## game puts itself together, with hundreds of others being made: once all those are there, or when it is first asked for.)
	func make() -> bool:
		var i := _pipe.size()
		if rd == null or i == NAMES.size() or _sh.size() > i:
			return true
		var s := rd.shader_create_from_spirv(PROGRAMS[i], "between_" + NAMES[i])
		if not s.is_valid():
			return true
		_sh[NAMES[i]] = s
		var p := rd.compute_pipeline_create(s)
		if not p.is_valid():
			return true
		_pipe[NAMES[i]] = p
		if _smp.is_valid():
			return _pipe.size() == NAMES.size()
		var ss := RDSamplerState.new()
		ss.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
		ss.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
		_smp = rd.sampler_create(ss)
		return false

	## Whether the card took all five of them: else every picture is drawn, as without this.
	func ready() -> bool:
		return _smp.is_valid() and _pipe.size() == NAMES.size() and _pipe.values().all(func(p: RID) -> bool: return p.is_valid())

	func _tex(s: Vector2i, f: RenderingDevice.DataFormat, use: int) -> RID:
		var t := RDTextureFormat.new()
		t.width = s.x
		t.height = s.y
		t.format = f
		t.usage_bits = use
		if f == RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM: # (the engine reads such a one in both ways, and the card is to know)
			t.add_shareable_format(f)
			t.add_shareable_format(RenderingDevice.DATA_FORMAT_R8G8B8A8_SRGB)
		var o := rd.texture_create(t, RDTextureView.new())
		_all.append(o)
		return o

	## Everything it works with, for a picture of this size (whether it had to be made anew).
	func fit(from: RID, size: Vector2i) -> bool:
		if from == _from and size == _size:
			return false
		var old := _all
		_all = []
		_sets = {}
		_from = from
		_size = size
		const S := RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
		const W := RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
		const F := RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
		var same := rd.texture_get_format(from).format
		_keep.assign([_tex(size, same, S | RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT), _tex(size, same, S | RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT)])
		_grid.clear()
		var g := Vector2i(mini(256, size.x / 2), 0)
		g.y = maxi(8, roundi(g.x * float(size.y) / size.x))
		while true:
			_grid.append(g)
			if mini(g.x, g.y) <= 24 or _grid.size() > 5:
				break
			g = Vector2i(maxi(8, (g.x + 1) / 2), maxi(8, (g.y + 1) / 2))
		_light.clear()
		_patch.clear()
		_dense.clear()
		_slope = [[], []]
		for q in _grid:
			_light.append(_tex(q, F, S | W))
			_slope[0].append(_tex(q, F, S | W))
			_slope[1].append(_tex(q, F, S | W))
			_patch.append(_tex(_patches(q) * Vector2i(2, 1), F, S | W))
			_dense.append(_tex(q, F, S | W))
		_out = _tex(size, RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM, S | W)
		_doubt = _tex((size + Vector2i(7, 7)) / 8, RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM, S | W)
		seen = Texture2DRD.new()
		seen.texture_rd_rid = _out
		unsure = Texture2DRD.new()
		unsure.texture_rd_rid = _doubt
		if Between.I:
			Between.I._post.set_shader_parameter("unsure", unsure)
		for t in old:
			if rd.texture_is_valid(t):
				rd.free_rid(t)
		return true

	static func _patches(g: Vector2i) -> Vector2i:
		return Vector2i((g.x - 5) / 4 + 1, (g.y - 5) / 4 + 1)

	func clear() -> void:
		seen = null
		unsure = null
		for t in _all:
			if rd.texture_is_valid(t):
				rd.free_rid(t)
		_all = []
		_from = RID()
		for k in _sh:
			rd.free_rid(_sh[k])
		_sh = {}
		_pipe = {}
		if _smp.is_valid():
			rd.free_rid(_smp)
		_smp = RID()

	func _bind(who: String, key: String, read: Array, write: Array) -> RID:
		var id := who + key
		if _sets.has(id):
			return _sets[id]
		var u: Array[RDUniform] = []
		for t: RID in read:
			var x := RDUniform.new()
			x.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
			x.binding = u.size()
			x.add_id(_smp)
			x.add_id(t)
			u.append(x)
		for t: RID in write:
			var x := RDUniform.new()
			x.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
			x.binding = u.size()
			x.add_id(t)
			u.append(x)
		_sets[id] = rd.uniform_set_create(u, _sh[who], 0)
		return _sets[id]

	func _do(cl: int, who: String, s: RID, a: Array, b: float, over: Vector2i, deep := 1) -> void:
		var f := PackedFloat32Array([b, 0, 0, 0])
		for m: Basis in [far, back]:
			for c in [m.x, m.y, m.z]:
				f.append_array([c.x, c.y, c.z, 0.0])
		var p := PackedInt32Array(a).to_byte_array()
		p.append_array(f.to_byte_array())
		rd.compute_list_bind_compute_pipeline(cl, _pipe[who])
		rd.compute_list_bind_uniform_set(cl, s, 0)
		rd.compute_list_set_push_constant(cl, p, p.size())
		rd.compute_list_dispatch(cl, (over.x + 7) / 8, (over.y + 7) / 8, deep)

	func _render_callback(_type: int, _data: RenderData) -> void:
		var what := job
		job = NONE
		if what == NONE or _sh.is_empty() or not rd.texture_is_valid(_from):
			return
		if what != AGAIN:
			_r = 1 - _r
		var r := _r
		var e := 1 - r
		var k := str(r)
		var cl := rd.compute_list_begin()
		if what != AGAIN:
			for i in _grid.size():
				_do(cl, "down", _bind("down", str(i), [_from if i == 0 else _light[i - 1]], [_light[i]]), [_grid[i].x, _grid[i].y, mini(i, 1), 0], 0.0, _grid[i])
				rd.compute_list_add_barrier(cl)
			for i in _grid.size():
				_do(cl, "slope", _bind("slope", k + str(i), [_light[i]], [_slope[r][i]]), [_grid[i].x, _grid[i].y, 0, 0], 0.0, _grid[i])
			rd.compute_list_add_barrier(cl)
		if what == WHOLE:
			var top := _grid.size() - 1
			for i in range(top, -1, -1):
				var n := _patches(_grid[i])
				var a := [_grid[i].x, _grid[i].y, n.x, n.y]
				_do(cl, "patch", _bind("patch", k + str(i), [_slope[e][i], _slope[r][i], _dense[i + 1] if i < top else _light[i]], [_patch[i]]), a, 1.0 if i < top else 0.0, n, 2)
				rd.compute_list_add_barrier(cl)
				_do(cl, "dense", _bind("dense", k + str(i), [_slope[e][i], _slope[r][i], _patch[i]], [_dense[i]]), a, 0.0, _grid[i])
				rd.compute_list_add_barrier(cl)
		if what != ALONE:
			_do(cl, "final", _bind("final", k, [_keep[e], _from, _dense[0], _slope[e][0], _slope[r][0]], [_out, _doubt]), [_size.x, _size.y, _grid[0].x, _grid[0].y], when, _size)
		rd.compute_list_end()
		if what != AGAIN:
			rd.texture_copy(_from, _keep[r], Vector3.ZERO, Vector3.ZERO, Vector3(_size.x, _size.y, 1), 0, 0, 0, 0)
