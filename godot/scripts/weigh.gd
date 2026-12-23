class_name Weigh
## The lighter renderer keeps its picture in ten bits, too coarse for a night's light as it is:
## there every light is multiplied by the camera's exposure before it is written (main.gd
## _expose), and the shaders that write light of their own by g_pre. It goes in the lamps'
## colours: what each has to say of its energy stays true for whoever reads it.

static var k := 1.0
static var _all: Array = [] # [the light, its own colour (linear), what it burns (a flood of the yard)]

## That renderer also works the light out in sixteen bits: a colour times its strength over 65504 is
## endless there (one channel first: a blue wall turned red, what the water gave back of it cyan),
## and a fall below 1/16384 is none. A flood is thousands at one metre and lights things at thirty to
## eighty: it is told a weaker one that falls a little slower, the same light to a few parts in a
## hundred at all the distances there are. The more it is weighed, the slower.
const FROM := 41.0 # metres at which the two are one
const EASE := 0.3
const REACH := 87.5 # for ninety: the best fit with that
const MOST := 45000.0

## `from`: for a lamp that lights things nearer than a flood does.
static func add(l: Light3D, from := FROM) -> void:
	var burns := 0.0
	if l is SpotLight3D and RenderingServer.get_current_rendering_method() == "mobile":
		burns = l.light_energy * PI
		if from == FROM:
			l.spot_range *= REACH / 90.0
	_all.append([l, l.light_color.srgb_to_linear(), burns, from])
	_put(_all[-1])
	if l is OmniLight3D: # (not the maps made for the floods and the sun: tools/shade.gd)
		l.shadow_caster_mask = Weather.CASTERS

static func drop() -> void:
	_all.clear()
	k = 1.0

static func own(l: Light3D) -> Color:
	for e: Array in _all:
		if is_same(e[0], l):
			return e[1]
	return l.light_color.srgb_to_linear()

static func _put(e: Array) -> void:
	var c: Color = e[1]
	var w := k
	if e[2] > 0.0:
		var from: float = e[3]
		var ease := clampf(log(maxf(c.r, maxf(c.g, c.b)) * float(e[2]) * k / MOST) / log(from), EASE if from == FROM else 0.0, 1.2)
		(e[0] as SpotLight3D).spot_attenuation = 2.0 - ease
		w *= pow(from, -ease)
	e[0].light_color = Color(c.r * w, c.g * w, c.b * w).linear_to_srgb()

static func by(to: float) -> void:
	k = to
	for i in range(_all.size() - 1, -1, -1):
		if is_instance_valid(_all[i][0]):
			_put(_all[i])
		else:
			_all.remove_at(i)
