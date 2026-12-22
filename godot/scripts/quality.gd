class_name Quality
extends RefCounted
## Which of Godot's renderers draws the game, chosen before the engine starts: a file of
## overrides (project.godot: config/project_settings_override) that the next start reads.
## Ultra is Forward+, everywhere: the phone gets the PC's fog, reflections and shadows. A phone
## whose driver cannot open it would never start again, so while the game has not yet run well
## the file holds the lighter renderer, and Forward+ is written once this start has proved itself.

const PATH := "user://override.cfg"
const MARK := "user://arranque.json"

static func write(q: String) -> void:
	if not OS.has_feature("mobile"):
		if q == "ultra":
			DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
			return
	var c := ConfigFile.new()
	var m := "forward_plus" if q == "ultra" else "mobile"
	c.set_value("rendering", "renderer/rendering_method", m)
	c.set_value("rendering", "renderer/rendering_method.mobile", m)
	c.save(PATH)

## At the start. Returns true when the last start with Forward+ never finished.
static func begin() -> bool:
	if not OS.has_feature("mobile"):
		return false
	var fp := RenderingServer.get_current_rendering_method() == "forward_plus"
	var d: Variant = Settings.read_json(MARK)
	var failed: bool = d is Dictionary and d.get("trying", false)
	if fp:
		Settings.write_json(MARK, {"trying": true})
		write("alta")
	elif failed:
		Settings.write_json(MARK, {"trying": false})
	return failed and not fp

## It has run well for a while: the next start uses what the player chose.
static func proven() -> void:
	if not OS.has_feature("mobile"):
		return
	Settings.write_json(MARK, {"trying": false})
	write(Settings.v["quality"])
