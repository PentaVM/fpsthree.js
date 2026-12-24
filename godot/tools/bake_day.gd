extends SceneTree
## The day of a migrated map (tools/unreal/day.py) as the game reads it, in files beside the map's own:
##   godot --path godot --headless -s tools/bake_day.gd -- <folder of day.json> <id>
## And, once, the map told where its sheets of light are instead of having them with it (so that by day the night's are
## not read for nothing):   … -- names <id>      (not --headless: the renderer keeps the air's light)

const K := 80.0 # (bake_map.gd)

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var dir := "res://maps/%s/" % a[1]
	if a[0] == "names":
		var w: Node = (load(dir + "map.scn") as PackedScene).instantiate()
		var l: Dictionary = w.get_meta("light")
		if l.is_empty() or not (l.values()[0] as Array)[0] is Image:
			print("they are names already")
			quit()
			return
		for k: String in l:
			l[k] = (l[k] as Array).map(func(i: Image) -> String: return i.resource_path)
		w.set_meta("light", l)
		print(l, " sh ", ((w.get_node("Air") as LightmapGI).light_data.get("probe_data")["sh"] as PackedColorArray).size())
		var p := PackedScene.new()
		p.pack(w)
		print("saved: ", ResourceSaver.save(p, dir + "map.scn", ResourceSaver.FLAG_COMPRESS))
		quit()
		return
	var J: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(a[0] + "/day.json"))
	var B := FileAccess.get_file_as_bytes(a[0] + "/day.bin")
	var f32 := func(at: int, n: int) -> PackedFloat32Array: return B.slice(at, at + n * 4).to_float32_array()
	var o := Resource.new()
	var names := {"rgb": [], "lean": []}
	for k: Array in [["rgb", Image.FORMAT_RGBE9995], ["lean", Image.FORMAT_RGBA8]]:
		for at: int in J[k[0]]:
			var im := Image.create_from_data(J["w"], J["h"], false, k[1], B.slice(at, at + int(J["w"] * J["h"]) * 4))
			var f := "%sday_%s_%d.res" % [dir, k[0], names[k[0]].size()]
			ResourceSaver.save(im, f, ResourceSaver.FLAG_COMPRESS)
			names[k[0]].append(f)
	o.set_meta("light", names)
	o.set_meta("sun", Vector3(J["sun"][0], J["sun"][1], J["sun"][2]))
	# the air, as bake_map.gd air() has it
	var N := int((B.size() if J["doors"].is_empty() else int(J["herds"][0][1])) - int(J["air"])) / (27 * 4)
	var raw: PackedFloat32Array = f32.call(int(J["air"]), N * 27)
	var sh := PackedColorArray()
	var amb := PackedVector3Array()
	var soft := [0.0, 0.9, 0.9, 0.9, 0.55, 0.55, 0.55, 0.55, 0.55]
	for i in N:
		var q := i * 27
		amb.append(Vector3(raw[q], raw[q + 1], raw[q + 2]) * (0.282095 * K))
		var c := Color(maxf(raw[q], 0.0), maxf(raw[q + 1], 0.0), maxf(raw[q + 2], 0.0)) * K
		var l := c.get_luminance() / K
		sh.append(c)
		for h in range(1, 9):
			var u := q + h * 3
			sh.append(c * ((raw[u] * 0.2126 + raw[u + 1] * 0.7152 + raw[u + 2] * 0.0722) * float(soft[h]) / maxf(l, 1e-9)))
	o.set_meta("sh", sh)
	o.set_meta("air", amb)
	o.set_meta("doors", J["doors"])
	var hs := []
	for h: Array in J["herds"]:
		hs.append([f32.call(int(h[1]), int(h[0]) * 4), f32.call(int(h[2]), int(h[0]) * 4)])
	o.set_meta("herds", hs)
	print("places in the air ", N, " saved: ", ResourceSaver.save(o, dir + "day.res", ResourceSaver.FLAG_COMPRESS))
	quit()
