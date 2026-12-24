extends SceneTree
## Packs what tools/bake_wear.py worked out as the engine's own textures (world/wear_*.res, world/ribs.res).

func _init() -> void:
	var from := OS.get_cmdline_user_args()[0]
	for n in ["wear_a", "wear_b"]:
		var i := Image.create_from_data(2048, 512, true, Image.FORMAT_RGBA8, FileAccess.get_file_as_bytes(from + "/%s.raw" % n))
		print(n, " ", ResourceSaver.save(ImageTexture.create_from_image(i), "res://world/%s.res" % n, ResourceSaver.FLAG_COMPRESS))
	var all := FileAccess.get_file_as_bytes(from + "/ribs.raw")
	var each := 128 * 17 * 2
	var im: Array[Image] = []
	for k in all.size() / each:
		im.append(Image.create_from_data(128, 17, false, Image.FORMAT_RH, all.slice(k * each, (k + 1) * each)))
	var t := ImageTexture3D.new()
	t.create(Image.FORMAT_RH, 128, 17, im.size(), false, im)
	print("ribs ", ResourceSaver.save(t, "res://world/ribs.res", ResourceSaver.FLAG_COMPRESS))
	quit()
