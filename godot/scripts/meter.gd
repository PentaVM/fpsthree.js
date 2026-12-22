class_name Meter
extends CompositorEffect
## The camera's light meter (post.js): reads the scene's light before the exposure, on the GPU,
## every few frames, and says it back a frame or two later: `log2 of the light` in `value`.
## The exposure itself (its lag, its target) is stepped by the game, once a frame.

const EVERY := 4

var value := INF ## the metered log2 luminance; INF until there is one
var pre := 1.0 ## what the light in the picture has been multiplied by
var _pre := 1.0
var _rd: RenderingDevice
var _shader: RID
var _pipe: RID
var _buf: RID
var _samp: RID
var _n := 0
var _wait := false

func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	access_resolved_color = true
	RenderingServer.call_on_render_thread(_boot)

func _boot() -> void:
	_rd = RenderingServer.get_rendering_device()
	if _rd == null:
		return
	var f: RDShaderFile = load("res://shaders/meter.glsl")
	_shader = _rd.shader_create_from_spirv(f.get_spirv())
	if not _shader.is_valid():
		return
	_pipe = _rd.compute_pipeline_create(_shader)
	_buf = _rd.storage_buffer_create(16, PackedFloat32Array([0, 0, 0, 0]).to_byte_array())
	_samp = _rd.sampler_create(RDSamplerState.new())

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _rd:
		for r: RID in [_shader, _buf, _samp]: # (the pipeline goes with its shader)
			if r.is_valid():
				_rd.free_rid(r)

func _render_callback(_type: int, data: RenderData) -> void:
	_n += 1
	if _rd == null or not _pipe.is_valid() or _wait or (_n % EVERY != 0 and value != INF):
		return
	var rb := data.get_render_scene_buffers() as RenderSceneBuffersRD
	if rb == null:
		return
	var size := rb.get_internal_size()
	if size.x < 16 or size.y < 16:
		return
	var tex := rb.get_color_layer(0)
	if not tex.is_valid():
		return
	# (the lighter renderer keeps half the light in its smaller pixels)
	var unit := 1.0
	if _rd.texture_get_format(tex).format == RenderingDevice.DATA_FORMAT_A2B10G10R10_UNORM_PACK32:
		unit = 2.0
	var us := RDUniform.new()
	us.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	us.binding = 0
	us.add_id(_samp)
	us.add_id(tex)
	var ub := RDUniform.new()
	ub.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	ub.binding = 1
	ub.add_id(_buf)
	var set0 := UniformSetCacheRD.get_cache(_shader, 0, [us, ub])
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipe)
	_rd.compute_list_bind_uniform_set(list, set0, 0)
	_rd.compute_list_set_push_constant(list, PackedFloat32Array([size.x, size.y, unit, 0]).to_byte_array(), 16)
	_rd.compute_list_dispatch(list, 1, 1, 1)
	_rd.compute_list_end()
	_wait = true
	_pre = pre
	if _rd.buffer_get_data_async(_buf, _read) != OK:
		_wait = false

func _read(b: PackedByteArray) -> void:
	_wait = false
	var v := b.decode_float(0)
	if is_finite(v):
		value = v - log(_pre) / log(2.0)
