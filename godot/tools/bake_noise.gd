extends SceneTree
## Packs what tools/bake_noise.py worked out as the engine's own textures (world/noise_*.res).

func _init() -> void:
	var from := "/tmp/noise"
	for a in OS.get_cmdline_user_args():
		from = a
	for d: Array in [["noise_fbm", 2048, Image.FORMAT_RH], ["noise_fbm3", 1024, Image.FORMAT_RH], ["noise_cells", 256, Image.FORMAT_RG8]]:
		var i := Image.create_from_data(d[1], d[1], false, d[2], FileAccess.get_file_as_bytes(from + "/" + d[0] + ".raw"))
		if d[2] == Image.FORMAT_RH:
			i.generate_mipmaps()
		print(d[0], " ", ResourceSaver.save(ImageTexture.create_from_image(i), "res://world/%s.res" % d[0], ResourceSaver.FLAG_COMPRESS))
	quit()
