extends SceneTree
## Read back the imported array from the actual rendering device. Preserve raw
## sRGB and alpha. The Python verifier compares all four channels and all mips.
func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var book := load("res://content/map_shibuya/textures/hb_swatches.png") as TextureLayered
	if book == null or book.get_layers()!=128 or book.get_width()!=256 or not book.has_mipmaps():
		printerr("ERROR: wrong surface array layout")
		quit(1)
		return
	var f := FileAccess.open("res://_shots/page.raw",FileAccess.WRITE)
	for i in book.get_layers():
		var img := book.get_layer_data(i)
		if img == null or img.is_empty() or not img.has_mipmaps():
			printerr("ERROR: layer readback ",i)
			quit(2)
			return
		if img.is_compressed() and img.decompress()!=OK:
			printerr("ERROR: compressed texture ",img.get_format())
			quit(3)
			return
		img.convert(Image.FORMAT_RGBA8)
		f.store_buffer(img.get_data().slice(0,256*256*4))
	print("[survey] book ",book.get_layers()," x ",book.get_width()," format ",book.get_format()," bytes ",f.get_position())
	f.close()
	quit()
