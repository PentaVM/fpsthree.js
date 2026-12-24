class_name Weather
extends Node3D
## The hour and the weather: the storm's night the game was made in, a dry night, a clear day and
## the storm by day. Everything that hangs on them is told from here, and can be while playing.
## The light is in the yard's own units; the camera's exposure follows it by itself.

const MOVERS := 1 | 2 | Floods.PLAIN | Floods.MIRRORED | 1 << 10 # what moves and throws a shadow
const CASTERS := MOVERS | 1 << 8 # and all the yard (tools/shade.gd), for a light from anywhere
const TO_SUN := Vector3(0.52, 0.60, -0.61)

## haze: the light of the air by day; sun: its strength; air: how much of the storm's haze hangs in it;
## grey: what the camera makes of the light it meters; lum: what it first takes that to be
const KINDS := {
	"noche lluvia": {"haze": Vector3.ZERO, "sun": 0.0, "wet": 0.955, "air": 1.0, "curtain": 1.0, "gaps": 0.0, "grey": 0.0165, "lum": -8.8},
	"noche seco": {"haze": Vector3.ZERO, "sun": 0.0, "wet": 0.0, "air": 0.42, "curtain": 0.0, "gaps": 1.0, "grey": 0.018, "lum": -9.0},
	"dia lluvia": {"haze": Vector3(0.056, 0.062, 0.067), "sun": 0.0, "wet": 0.955, "air": 1.15, "curtain": 1.0, "gaps": 0.0, "grey": 0.11, "lum": -7.0},
	"dia seco": {"haze": Vector3(0.085, 0.1, 0.115), "sun": 1.0, "wet": 0.0, "air": 0.14, "curtain": 0.0, "gaps": 0.0, "grey": 0.115, "lum": -6.3},
}

static var I: Weather
var main: Node3D
var now := {}
var day := false
var wet := true
var _sun: DirectionalLight3D

func setup(m: Node3D) -> void:
	I = self
	main = m
	_sun = DirectionalLight3D.new()
	_sun.light_color = Color(1.0, 0.95, 0.86)
	Weigh.add(_sun)
	_sun.light_energy = 0.75
	_sun.light_angular_distance = 0.5
	_sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	_sun.shadow_enabled = true
	_sun.shadow_caster_mask = MOVERS | 1 << 2 # (and what the sun finds of the yard: tools/shade.gd)
	_sun.shadow_bias = 0.05
	_sun.shadow_normal_bias = 1.2
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	_sun.directional_shadow_max_distance = 130.0
	_sun.directional_shadow_split_1 = 0.06
	_sun.directional_shadow_split_2 = 0.17
	_sun.directional_shadow_split_3 = 0.42
	_sun.directional_shadow_blend_splits = RenderingServer.get_current_rendering_method() == "forward_plus" # (on a phone a third of what the sun costs, for a seam nobody finds)
	_sun.directional_shadow_fade_start = 0.9
	_sun.visible = false
	add_child(_sun)
	_sun.look_at_from_position(Vector3.ZERO, -TO_SUN)

func apply() -> void:
	if main.site: # (it has its own light and no rain gets in)
		now = {"grey": 0.03, "lum": -6.0}
		day = false
		wet = false
		main.storm.wet = false
		main.game.beam.wet = false
		Sfx.I.rain = false
		RenderingServer.global_shader_parameter_set("g_wet", 0.0)
		RenderingServer.global_shader_parameter_set("g_skylight", Vector4.ZERO)
		if not main.site.get_meta("day", false):
			RenderingServer.global_shader_parameter_set("g_sun", Vector4(0, 1, 0, 0))
		main.wet_lens()
		return
	day = Settings.v["hour"] == "dia"
	wet = Settings.v["weather"] == "lluvia"
	now = KINDS["%s %s" % ["dia" if day else "noche", "lluvia" if wet else "seco"]]
	var h: Vector3 = now["haze"]
	var s := TO_SUN.normalized()
	RenderingServer.global_shader_parameter_set("g_day", Vector4(h.x, h.y, h.z, float(day)))
	RenderingServer.global_shader_parameter_set("g_sun", Vector4(s.x, s.y, s.z, now["sun"]))
	RenderingServer.global_shader_parameter_set("g_wet", now["wet"])
	_sun.visible = now["sun"] > 0.0 and not main.args.has("nosun")
	main.game.lamps.burn(not day)
	RenderingServer.global_shader_parameter_set("g_sky", load("res://world/sky_%s_%s.res" % ["dia" if day else "noche", "lluvia" if wet else "seco"]))
	main.storm.wet = wet
	main.storm.sky = 1.12 if day and RenderingServer.get_current_rendering_method() != "mobile" else 1.0
	main.storm.from_sky() # (the sky's light for the materials: where nothing is weighed, no one else tells it)
	main.game.beam.wet = wet
	Sfx.I.rain = wet
	for e: Environment in [main.env, main.mirror_env]:
		var m := e.sky.sky_material as ShaderMaterial
		m.set_shader_parameter("gaps", now["gaps"])
		m.set_shader_parameter("kind", (2 if now["sun"] > 0.0 else 1) if day else 0)
	main.mirror_env.fog_light_color = Color(h.x, h.y, h.z).linear_to_srgb() if day else Color(0.012, 0.0095, 0.0075)
	if main.air:
		main.air.part = now["air"]
		main.air.m.set_shader_parameter("curtain", now["curtain"])
	# the wet ground's mirror and the rain: only where there is water
	var mirror: SubViewport = main.mirror
	mirror.on(wet and Settings.v["wetMirror"] and not main.args.has("nomirror"))
	var rain := main.get_node_or_null("Rain") as Rain
	if rain:
		rain.visible = wet
		rain.process_mode = Node.PROCESS_MODE_INHERIT if wet else Node.PROCESS_MODE_DISABLED
	main.wet_lens()
	main.lum(now["lum"])
