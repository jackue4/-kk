extends SceneTree
## 离线材质构建。原画留在美术目录。每层单独环绕和建 mip，避免图集边缘串色。
const ART := "../美术资源/03_场景与植物/樱丘春日/"
const N := 512
const ROUGH := [0.81, 0.78, 0.51, 0.72]
const POWER := [0.78, 0.95, 0.88, 1.25]

func _initialize() -> void:
	var root := ProjectSettings.globalize_path("res://").path_join(ART).simplify_path()
	var src := Image.load_from_file(root.path_join("Haru_Samples.png"))
	var sky := Image.load_from_file(root.path_join("Haru_Cumulus.png"))
	var f := FileAccess.open(root.path_join("haru_finish.bin"), FileAccess.WRITE)
	if not f or src == null or sky == null:
		quit(1)
		return
	f.store_buffer("HAR2".to_ascii_buffer())
	sky.resize(2048, 682, Image.INTERPOLATE_LANCZOS)
	sky.convert(Image.FORMAT_RGB8)
	_tile(sky, true)
	_put(f, sky, 0.947)
	var s := src.get_width() / 2
	for i in 4:
		var rect := Rect2i((i % 2) * s + 6, (i / 2) * s + 6, s - 12, s - 12)
		if i == 3:
			rect = Rect2i(677, 681, 530, 554)
		var col := src.get_region(rect)
		col.convert(Image.FORMAT_RGB8)
		col.resize(N, N, Image.INTERPOLATE_LANCZOS)
		_tile(col, false)
		var mat := Image.create(N, N, false, Image.FORMAT_RGB8)
		for y in N:
			for x in N:
				var l := col.get_pixel((x + N - 1) % N, y).get_luminance()
				var r := col.get_pixel((x + 1) % N, y).get_luminance()
				var u := col.get_pixel(x, (y + N - 1) % N).get_luminance()
				var d := col.get_pixel(x, (y + 1) % N).get_luminance()
				var h := col.get_pixel(x, y).get_luminance()
				var n := Vector3((l - r) * POWER[i], (u - d) * POWER[i], 1.0).normalized()
				var rough := float(ROUGH[i]) + ((l+r+u+d)*0.25 - h) * 1.1 + (0.52 - h) * 0.16
				mat.set_pixel(x, y, Color(0.5 + n.x*0.5, 0.5 + n.y*0.5, clampf(rough, 0.28, 0.97)))
		_put(f, col, 0.94)
		_put(f, mat, -1.0)
	_put(f, _street(), -1.0)
	print("[haru] bake ", f.get_position(), " bytes")
	f.close()
	quit()

func _put(f: FileAccess, im: Image, quality: float) -> void:
	var data := im.save_webp_to_buffer(quality > 0.0, absf(quality))
	f.store_32(data.size())
	f.store_buffer(data)

# 只取 MC 固定街具和地面的接触范围，不把楼、车辆、树影或日照方向画进底图。
# 1 格 = 12.5 cm。R 接触，G 局部补路，B 最近的树种锚点。
func _street() -> Image:
	var im := Image.create(1024, 1664, false, Image.FORMAT_RGB8)
	im.fill(Color(0,0.5,1.0))
	var m := preload("res://scripts/city_machi/mc_data.gd").new()
	assert(m.open("res://content/map_shibuya/data/machi.bin"))
	var inst := m.block("inst").to_float32_array()
	var depth := PackedFloat32Array()
	depth.resize(1024*1664)
	depth.fill(1.0e4)
	for group: Array in m.head.groups:
		var tree: bool = group[6]=="tree0" and str(group[0]).begins_with("sakura_") and not "branch" in str(group[0])
		if not tree and (group[6]!="prop" or group[0]=="manhole"):
			continue
		var extent := 1.0
		if group[0] in ["streetlamp","epole","epole_b","cone","hydrant","sign_pole_50"]:
			extent = 0.50
		if str(group[0]).begins_with("guard_"):
			continue
		for k in range(int(group[1]),int(group[1])+int(group[2])):
			var p := Vector2(inst[16*k+3],inst[16*k+11])
			if p.y<256 or p.y>464 or p.x< -32 or p.x>96:
				continue
			var seed_val := fposmod(p.floor().dot(Vector2(0.34123,0.151)),1.0)
			var center := (p-Vector2(-32,256))*8.0
			var r := 50 if tree else 11
			for y in range(maxi(0,int(center.y)-r),mini(1664,int(center.y)+r+1)):
				for x in range(maxi(0,int(center.x)-r),mini(1024,int(center.x)+r+1)):
					var d := Vector2(x+0.5,y+0.5).distance_to(center)*0.125
					var col := im.get_pixel(x,y)
					if tree and d < depth[y*1024+x]:
						depth[y*1024+x] = d
						col.b = seed_val
					var contact := 0.52*exp(-pow(d/extent,2.0)*1.9)
					if tree:
						contact += 0.28*exp(-d*d*0.156)
					col.r = maxf(col.r,contact)
					im.set_pixel(x,y,col)
	m.close()
	# 维修切缝随真实坡向旋转，井盖周围的补丁小、车道横缝细。
	for a: Array in [[50,288,-0.34,1.18,2.35],[40.8,301,-0.51,2.95,0.27],[34.2,308.6,-0.52,1.0,1.1],[27.9,328,-0.63,0.73,1.59],[19.8,340,-0.54,2.37,0.47],[5.9,368,-0.22,1.3,2.17],[2.4,388,-0.04,2.7,0.14],[5.2,407,0,0.81,1.25],[0.3,423,0,1.61,0.86]]:
		var center := (Vector2(a[0],a[1])-Vector2(-32,256))*8.0
		for y in range(int(center.y)-32,int(center.y)+32):
			for x in range(int(center.x)-32,int(center.x)+32):
				var uv := ((Vector2(x+0.5,y+0.5)-center)*0.125).rotated(a[2]).abs()-Vector2(a[3],a[4])
				var d := maxf(uv.x,uv.y)+0.036*sin(1.7*x+0.39*y)
				var col := im.get_pixel(x,y)
				col.g = 0.50 - 0.21*(1.0-smoothstep(-0.15,0.1,d))-0.28*exp(-d*d*55.0)
				im.set_pixel(x,y,col)
	return im

func _tile(im: Image, sky: bool) -> void:
	var w := im.get_width()
	var h := im.get_height()
	for i in (56 if sky else 15):
		var t := 0.5 * (1.0 - smoothstep(0.0, 56.0 if sky else 15.0, float(i)))
		for j in h:
			var a := im.get_pixel(i,j)
			var b := im.get_pixel(w-1-i,j)
			im.set_pixel(i,j,a.lerp(b,t))
			im.set_pixel(w-1-i,j,b.lerp(a,t))
			if not sky:
				a = im.get_pixel(j,i)
				b = im.get_pixel(j,h-1-i)
				im.set_pixel(j,i,a.lerp(b,t))
				im.set_pixel(j,h-1-i,b.lerp(a,t))
