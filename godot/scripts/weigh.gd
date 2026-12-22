class_name Weigh
## The lighter renderer keeps its picture in ten bits, too coarse for a night's light as it is:
## there every light is multiplied by the camera's exposure before it is written (main.gd
## _expose), and the shaders that write light of their own by g_pre. It goes in the lamps'
## colours: what each has to say of its energy stays true for whoever reads it.

static var k := 1.0
static var _all: Array = [] # [the light, its own colour (linear)]

static func add(l: Light3D) -> void:
	_all.append([l, l.light_color.srgb_to_linear()])
	_put(l, _all[-1][1])
	if l is OmniLight3D: # (not the maps made for the floods and the sun: tools/shade.gd)
		l.shadow_caster_mask = Weather.CASTERS

static func own(l: Light3D) -> Color:
	for e: Array in _all:
		if is_same(e[0], l):
			return e[1]
	return l.light_color.srgb_to_linear()

static func _put(l: Light3D, c: Color) -> void:
	l.light_color = Color(c.r * k, c.g * k, c.b * k).linear_to_srgb()

static func by(to: float) -> void:
	k = to
	for i in range(_all.size() - 1, -1, -1):
		if is_instance_valid(_all[i][0]):
			_put(_all[i][0], _all[i][1])
		else:
			_all.remove_at(i)
