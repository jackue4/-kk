extends SceneTree
## 在项目根运行 --headless -s res://_tasks/city_walk/bake.gd。源图与招牌、模型先入美术目录。
## RGB 数据图只控制铺面和店灯，路网、地面高度、破坏、车道都不依赖它。
const ART := "../美术资源/03_场景与植物/涩谷星灯街/"
const PACK := "res://content/map_shibuya/"
const SPINE := [Vector2(8.3, 96.4), Vector2(16.7, 96.4), Vector2(30.4, 96.1),
	Vector2(40.4, 97.8), Vector2(51.4, 100.8), Vector2(60.8, 104.1)]
const WINDOWS := [Vector2(90.88, 19.58), Vector2(90.88, 23.95), Vector2(90.88, 28.32),
	Vector2(90.88, 32.69), Vector2(101.76, 20.2), Vector2(101.56, 24.27),
	Vector2(101.34, 28.35), Vector2(102.56, 32.1)]


func _lane() -> void:
	# x = 86..114, -z = 6..62。R 路面有符号距离 0.5 表示边沟，G 暖橱窗，B 水族冷光。
	var img := Image.create_empty(256, 512, false, Image.FORMAT_RGB8)
	for j in 512:
		var d := 6.0 + (j + 0.5) * 56.0 / 512.0
		var center := SPINE[0].y
		for k in range(1, SPINE.size()):
			var a: Vector2 = SPINE[k - 1]
			var b: Vector2 = SPINE[k]
			center += (b.y - a.y) * clampf((d - a.x) / (b.x - a.x), 0.0, 1.0)
		for i in 256:
			var x := 86.0 + (i + 0.5) * 28.0 / 256.0
			var side := 3.16 - absf(center - x)
			var edge := minf(side, minf(d - 16.7, 60.8 - d))
			var warm := 0.0
			var cold := 0.0
			for k in WINDOWS.size():
				var w: Vector2 = WINDOWS[k]
				var t := Vector2((x - w.x) * 0.26, maxf(absf(d - w.y) - 0.95, 0.0) * 0.44)
				var l := pow(1.0 - smoothstep(0.0, 1.0, t.length()), 1.6)
				if k == 5:
					cold = l
				else:
					warm = maxf(warm, l * (1.0 if k == 1 or k == 3 else 0.55))
			img.set_pixel(i, j, Color(clampf(0.5 + edge * 0.32, 0, 1), warm, cold))
	var path := ART + "walk_lane.png"
	assert(img.save_png(path) == OK)
	assert(DirAccess.copy_absolute(path, PACK + "textures/walk_lane.png") == OK)


func _initialize() -> void:
	for n: String in ["shop", "poster", "asphalt", "sign"]:
		var key := "walk_" + n
		var img := Image.load_from_file(ART + ("market/" if n == "sign" else "") + key + ".png")
		assert(img != null and img.get_width() == img.get_height())
		var size := 512 if n == "asphalt" else 1024
		img.convert(Image.FORMAT_RGB8)
		if img.get_width() != size:
			img.resize(size, size, Image.INTERPOLATE_LANCZOS)
		var out := PACK + "textures/" + key + ".webp"
		assert(img.save_webp(out, true, 0.96 if n == "sign" else 0.92) == OK)
		print("[street] ", key, " ", size, " ", FileAccess.get_size(out))
	_lane()
	var models := ART + "market/walk.bin"
	if FileAccess.file_exists(models):
		assert(DirAccess.copy_absolute(models, PACK + "data/walk.bin") == OK)
	quit()
