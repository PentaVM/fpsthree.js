class_name Packs
extends RefCounted
## Maps in a file of their own (where the game is kept no file may be over two gigabytes): laid beside
## the game, or added from its menu, which keeps a copy. What the game has of its own always counts first.

const OF := {"forest": "operacion-tifon-casa-del-bosque.pck"}
const HEAD := "operacion-tifon-"
static var _in := false

static func gather() -> void:
	if _in:
		return
	_in = true
	for d: String in [OS.get_executable_path().get_base_dir(), "user://"]:
		for f in DirAccess.get_files_at(d):
			if f.begins_with(HEAD) and f.ends_with(".pck"):
				print("pack ", f, " ", ProjectSettings.load_resource_pack(d.path_join(f), false))

static func has(place: String) -> bool:
	return ResourceLoader.exists(Site.file_of(place))

## Asks for the file, copies it into the game's own folder and opens it. told(text, done).
static func ask(place: String, tree: SceneTree, told: Callable) -> void:
	if not DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		told.call("Deja «%s» en esta carpeta y reinicia: %s" % [OF[place], OS.get_user_data_dir()], false)
		return
	DisplayServer.file_dialog_show("Elige %s" % OF[place], "", OF[place], false, DisplayServer.FILE_DIALOG_MODE_OPEN_FILE, PackedStringArray(["*.pck", "*"] if OS.has_feature("windows") else []), func(ok: bool, files: PackedStringArray, _i: int) -> void:
		if ok and not files.is_empty():
			take(files[0], place, tree, told))

static func take(from: String, place: String, tree: SceneTree, told: Callable) -> void:
	var a := FileAccess.open(from, FileAccess.READ)
	if a == null:
		told.call("No se pudo abrir el archivo (error %d)." % FileAccess.get_open_error(), false)
		return
	if a.get_buffer(4).get_string_from_ascii() != "GDPC":
		told.call("Ese archivo no es un paquete del juego: elige «%s»." % OF[place], false)
		return
	a.seek(0)
	var all := maxi(1, a.get_length())
	var to: String = "user://" + String(OF[place])
	var part := to + ".part"
	var b := FileAccess.open(part, FileAccess.WRITE)
	if b == null:
		told.call("No hay dónde guardarlo (error %d)." % FileAccess.get_open_error(), false)
		return
	var n := 0
	var t0 := Time.get_ticks_msec()
	while true:
		var q := a.get_buffer(1 << 22)
		if q.is_empty():
			break
		if not b.store_buffer(q):
			b.close()
			DirAccess.remove_absolute(ProjectSettings.globalize_path(part))
			told.call("No queda sitio para copiar el mapa: hacen falta %d MB libres." % (all / 1048576), false)
			return
		n += q.size()
		if Time.get_ticks_msec() - t0 > 60:
			told.call("Copiando el mapa: %d %%" % (n * 100 / all), false)
			await tree.process_frame
			t0 = Time.get_ticks_msec()
	b.close()
	if n < all:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(part))
		told.call("El archivo está incompleto: vuelve a descargarlo.", false)
		return
	DirAccess.rename_absolute(ProjectSettings.globalize_path(part), ProjectSettings.globalize_path(to))
	ProjectSettings.load_resource_pack(to, false)
	var good := has(place)
	told.call("Listo: ya puedes jugar en «%s»." % Site.called(place) if good else "El paquete no trae ese mapa.", good)
