extends SceneTree
## Packs what tools/bake_skylight.py worked out (world/sky_<hour>_<weather>.res). The skies it takes are the engine's own,
## asked of the game as it runs, for each hour and weather (tools/live.gd takes this as it is):
##     var im := RenderingServer.environment_bake_panorama(main.env.get_rid(), false, Vector2i(512, 256))
##     im.convert(Image.FORMAT_RGBF)
##     FileAccess.open("<folder>/<hour>_<weather>.raw", FileAccess.WRITE).store_buffer(im.get_data())
## and the same with true and Vector2i(64, 32) for <hour>_<weather>_i.raw, all of them divided by main.pre (the engine
## gives a sky back at the strength it is shown with). By day the clouds go over and with them a fifth of the light, more or
## less: those kept are at the middle of it.
##   godot --headless --path godot -s tools/bake_skylight.gd -- <folder>

func _init() -> void:
	var from := OS.get_cmdline_user_args()[0]
	for f in DirAccess.get_files_at(from):
		if f.get_extension() != "mips":
			continue
		var b := FileAccess.get_file_as_bytes(from + "/" + f)
		var im := Image.create_from_data(128, 128, true, Image.FORMAT_RGBAH, b)
		im.convert(Image.FORMAT_RGBE9995)
		print(f, " ", im.get_size(), " ", im.get_mipmap_count(), " ", ResourceSaver.save(ImageTexture.create_from_image(im), "res://world/sky_%s.res" % f.get_basename(), ResourceSaver.FLAG_COMPRESS))
	quit()
