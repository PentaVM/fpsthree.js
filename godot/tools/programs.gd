extends SceneTree
## Every program that the game asks of the card, on a material each, in data/programs.res: the export translates for the
## phone those of the materials it packs, and no others. What is only put on by a script (a gun's, the hands', the dead's,
## the picture's own finish), or made as a place opens (scripts/own_light.gd lit, scripts/site.gd _twice), was not among
## them, and the phone translated it itself at its first start, with the curtain down. Run in the project to be exported,
## once for each place, before that: each adds its own to what is there.
##   godot --path . --rendering-method mobile -s tools/programs.gd -- --set=map:forest,hour:noche

const TO := "res://data/programs.res"

var _code := {} # what is written -> the material
var _plain := {} # the engine's own kinds

func _initialize() -> void:
	change_scene_to_file.call_deferred("res://main.tscn")
	_go()

func _go() -> void:
	for i in 12:
		await process_frame
	var had: Resource = load(TO) if ResourceLoader.exists(TO) else null
	if had:
		for m: Material in had.get_meta("all"):
			_add(m)
	for d in ["res://shaders", "res://shaders/map"]:
		for f in DirAccess.get_files_at(d):
			if f.ends_with(".gdshader"):
				_shader(load(d.path_join(f)))
	if OwnLight.on:
		for f in ["crowd", "crowd_hair", "gear", "gear_both", "gear_clear", "worn", "worn_both", "worn_clear"]:
			_shader(OwnLight.lit(load("res://shaders/%s.gdshader" % f)))
	for f in [false, true]:
		_add(Meld.shade_material(f))
	_under(root)
	var all: Array[Material] = []
	all.assign(_code.values() + _plain.values())
	var o := Resource.new()
	o.set_meta("all", all)
	print("programs: ", _code.size(), " written, ", _plain.size(), " of the engine's: ", error_string(ResourceSaver.save(o, TO)))
	OS.kill(OS.get_process_id())

func _shader(s: Shader) -> void:
	if s and not _code.has(s.code):
		var m := ShaderMaterial.new()
		m.shader = s
		if s.resource_path == "": # (one made here: its text goes with it)
			m.shader = Shader.new()
			m.shader.code = s.code
		_code[s.code] = m

func _add(m: Material) -> void:
	if m == null:
		return
	if m is ShaderMaterial:
		_shader(m.shader)
	else: # (its pictures are only asked for, not kept: whether there is one is what tells two kinds apart)
		var key := m.get_class()
		for p in m.get_property_list():
			if p.usage & PROPERTY_USAGE_STORAGE and p.type in [TYPE_BOOL, TYPE_INT]:
				key += "|%s" % m.get(p.name)
			elif p.usage & PROPERTY_USAGE_STORAGE and p.type == TYPE_OBJECT:
				key += "|%s" % (m.get(p.name) != null)
		if not _plain.has(key):
			var n: Material = m.duplicate()
			for p in n.get_property_list():
				if p.type == TYPE_OBJECT and p.usage & PROPERTY_USAGE_STORAGE and n.get(p.name) is Texture2D:
					n.set(p.name, PlaceholderTexture2D.new())
			n.next_pass = null
			_plain[key] = n
	_add(m.next_pass)
	if m.has_meta("once"):
		_add(m.get_meta("once"))

func _under(n: Node) -> void:
	if n is GeometryInstance3D:
		_add(n.material_override)
		_add(n.material_overlay)
		var me: Mesh = n.mesh if n is MeshInstance3D else (n.multimesh.mesh if n is MultiMeshInstance3D and n.multimesh else null)
		for i in me.get_surface_count() if me else 0:
			_add(n.get_active_material(i) if n is MeshInstance3D else me.surface_get_material(i))
		if n is GPUParticles3D:
			_add(n.process_material)
			for i in n.draw_passes:
				var dm: Mesh = n.get_draw_pass_mesh(i)
				for k in dm.get_surface_count() if dm else 0:
					_add(dm.surface_get_material(k))
	elif n is CanvasItem:
		_add(n.material)
	elif n is WorldEnvironment and n.environment and n.environment.sky:
		_add(n.environment.sky.sky_material)
	for c in n.get_children(true):
		_under(c)
