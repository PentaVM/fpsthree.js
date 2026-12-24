class_name Packs
extends RefCounted
## Maps and guns in files of their own, in as many parts as it takes: laid beside the game, or added
## from its menu, which keeps a copy. What the game has of its own always counts first.
## Each part says which it is by an empty file, "packs/<what>.<part>of<parts>.json" (tools/packs.py).

const HEAD := "operacion-tifon-"
const GUNS := "armas"
const CALLED := {"forest": "Casa del bosque", "hospital": "Hospital Old Wenderley", GUNS: "Armas y accesorios de los mods"}
const THEIRS := ["ak105", "l119a2", "p2011", "urgi"]
const DATA := HEAD + "datos-%d.pck"
static var _in := false

static func gather() -> void:
	if _in:
		return
	_in = true
	var at := [OS.get_executable_path().get_base_dir(), "user://"]
	if OS.has_feature("android"): # (the one a computer reaches by the cable)
		at.append(_outside())
		DirAccess.make_dir_recursive_absolute(at[2])
	# (a build of the whole game wants its own heavy part and no other: the packs of before it, left in the same folder,
	# would put their older maps in the way of its own)
	var own := DATA % int(data()["n"]) if data().has("n") else ""
	for d: String in at:
		for f in DirAccess.get_files_at(d):
			if f == own or (own == "" and f.begins_with(HEAD) and f.ends_with(".pck")):
				print("pack ", f, " ", ProjectSettings.load_resource_pack(d.path_join(f), false))
	if data().has("needs") and not bare(): # (what every shader reads was asked for before there was where to read it from)
		for p in ProjectSettings.get_property_list():
			var g: Variant = ProjectSettings.get_setting(p["name"]) if String(p["name"]).begins_with("shader_globals/") else null
			if g is Dictionary and g.get("value") is String and String(g["value"]).begins_with("res://"):
				RenderingServer.global_shader_parameter_set(String(p["name"]).trim_prefix("shader_globals/"), load(g["value"]))

# ---- what is heavy in the game and seldom changes, in a file of its own that outlives the updates (tools/update.py)

## What this build says of it: {} (nothing), {"n", "keep": files} (it has it all) or {"n", "needs"} (it comes without).
static func data() -> Dictionary:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://packs/datos.json")) if FileAccess.file_exists("res://packs/datos.json") else null
	return d if d is Dictionary else {}

## Whether this build comes without what it needs and that is not here either.
static func bare() -> bool:
	var d := data()
	return d.has("needs") and not FileAccess.file_exists("res://packs/datos.%d.json" % int(d["n"]))

## Why it cannot be kept, or nothing. (a phone's: a computer has it beside the game)
static func to_keep() -> bool:
	var d := data()
	return d.has("keep") and (OS.has_feature("android") or OS.get_cmdline_user_args().has("--keep")) and not FileAccess.file_exists("user://" + DATA % int(d["n"]))

## The heavy part of a whole game copied to where the next updates, that come without it, will find it.
static func keep(tree: SceneTree, told: Callable) -> bool:
	var d := data()
	var n := int(d["n"])
	var here := DirAccess.open("user://")
	for f in here.get_files(): # (that of an older game is of no more use)
		if f.begins_with(HEAD + "datos-") and f != DATA % n:
			here.remove(f)
	var files: Array = d["keep"]
	var all := 0
	for f: String in files:
		var a := FileAccess.open("res://" + f, FileAccess.READ)
		if a == null:
			push_warning("not to be read: " + f)
			return false
		all += a.get_length()
	if here.get_space_left() < all + (600 << 20):
		return false
	var part := "user://" + HEAD + "datos.part"
	var job := {"at": 0, "ok": false}
	var t := Thread.new()
	t.start(func() -> void:
		var p := PCKPacker.new()
		var e := p.pck_start(part)
		for f: String in files:
			if e == OK:
				e = p.add_file("res://" + f, "res://" + f)
				job["at"] += 1
		var mark := FileAccess.open("user://datos.mark", FileAccess.WRITE)
		mark.store_string("{}")
		mark.close()
		if e == OK:
			e = p.add_file("res://packs/datos.%d.json" % n, "user://datos.mark")
		job["ok"] = e == OK and p.flush() == OK)
	while t.is_alive():
		var b := FileAccess.open(part, FileAccess.READ)
		told.call(0.4 * job["at"] / files.size() + 0.6 * clampf(float(b.get_length()) / all, 0.0, 1.0) if b else 0.0)
		b = null
		for i in 6:
			await tree.process_frame
	t.wait_to_finish()
	here.remove("datos.mark")
	if not job["ok"]:
		here.remove(part.get_file())
		return false
	return here.rename(part.get_file(), DATA % n) == OK

static func _outside() -> String:
	for part in OS.get_user_data_dir().split("/"): # (/data/user/0/<the app's own name>/files)
		if part.begins_with("com.pentavm."):
			return "/storage/emulated/0/Android/data/%s/files" % part
	return "/storage/emulated/0/Android/data/com.pentavm.operaciontifon.godot/files"

## The parts of it that are still to come, when some are here: [2, 3].
static func missing(what: String) -> Array:
	for n in range(1, 10):
		var far := range(1, n + 1).filter(func(i: int) -> bool: return not FileAccess.file_exists("res://packs/%s.%dof%d.json" % [what, i, n]))
		if far.size() < n:
			return far
	return []

static func has(place: String) -> bool:
	return ResourceLoader.exists(Site.file_of(place)) and missing(place).is_empty()

## Whether the guns and what goes on them came whole, or not at all.
static func guns() -> bool:
	return missing(GUNS).is_empty()

static func armed() -> bool:
	return guns() and ResourceLoader.exists("res://assets/guns/urgi.glb")

## Asks for the files, copies them into the game's own folder and opens them. told(text, done).
static func ask(tree: SceneTree, told: Callable) -> void:
	var by_hand := "Deja los archivos «%s….pck» en esta carpeta y vuelve a abrir el juego: %s" % [HEAD, _outside() if OS.has_feature("android") else OS.get_user_data_dir()]
	if not DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		told.call(by_hand, false)
		return
	var e := DisplayServer.file_dialog_show("Elige los paquetes (puedes marcar varios)", "", "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_FILES, PackedStringArray(["*.pck"] if OS.has_feature("windows") else []), func(ok: bool, files: PackedStringArray, _i: int) -> void:
		if ok and not files.is_empty():
			take(files, tree, told))
	if e != OK:
		told.call(by_hand, false)

static func take(files: PackedStringArray, tree: SceneTree, told: Callable) -> void:
	var before := CALLED.keys().filter(_whole)
	for i in files.size():
		var bad: String = await _copy(files[i], tree, func(k: int) -> void: told.call("Copiando %d de %d: %d %%" % [i + 1, files.size(), k], false))
		if bad:
			told.call(bad, false)
			return
	var said := PackedStringArray()
	for what: String in CALLED:
		if not missing(what).is_empty():
			said.append("A «%s» le falta la parte %s." % [CALLED[what], " y la ".join(missing(what).map(func(n: int) -> String: return str(n)))])
		elif _whole(what) and not what in before:
			said.append("«%s»: listo%s." % [CALLED[what], ". Cierra el juego y vuelve a abrirlo para verlas" if what == GUNS else ""])
	told.call(" ".join(said) if said else "Esos paquetes ya estaban.", true)

static func _whole(what: String) -> bool:
	return armed() if what == GUNS else has(what)

## What went wrong, or nothing.
static func _copy(from: String, tree: SceneTree, at: Callable) -> String:
	var a := FileAccess.open(from, FileAccess.READ)
	if a == null:
		return "No se pudo abrir el archivo (error %d)." % FileAccess.get_open_error()
	if a.get_buffer(4).get_string_from_ascii() != "GDPC":
		return "Uno de los archivos no es un paquete del juego: elige los «%s….pck»." % HEAD
	a.seek(0)
	var all := maxi(1, a.get_length())
	var part := "user://" + HEAD + "copia.part"
	var b := FileAccess.open(part, FileAccess.WRITE)
	if b == null:
		return "No hay dónde guardarlo (error %d)." % FileAccess.get_open_error()
	var h := HashingContext.new() # (a phone may not tell the file's name: it is called after what it holds)
	h.start(HashingContext.HASH_MD5)
	var n := 0
	var t0 := Time.get_ticks_msec()
	while true:
		var q := a.get_buffer(1 << 22)
		if q.is_empty():
			break
		h.update(q)
		if not b.store_buffer(q):
			b.close()
			DirAccess.remove_absolute(ProjectSettings.globalize_path(part))
			return "No queda sitio para copiarlo: hacen falta %d MB libres." % (all / 1048576)
		n += q.size()
		if Time.get_ticks_msec() - t0 > 60:
			at.call(n * 100 / all)
			await tree.process_frame
			t0 = Time.get_ticks_msec()
	b.close()
	var to := "user://" + HEAD + h.finish().hex_encode().left(12) + ".pck"
	if n < all or FileAccess.file_exists(to):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(part))
		return "El archivo está incompleto: vuelve a descargarlo." if n < all else ""
	DirAccess.rename_absolute(ProjectSettings.globalize_path(part), ProjectSettings.globalize_path(to))
	return "" if ProjectSettings.load_resource_pack(to, false) else "Ese paquete no se puede abrir con esta versión del juego."
