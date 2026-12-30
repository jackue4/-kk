extends SceneTree
## SF-02 战损大桥的模型道具烘焙（2026-12-14）。负责人：「H:\游戏资源\miniw_assets ……模型精度不够，你看一下这里面资源有没有适配，
## 拿来用一下，资源要压缩一下，没用的东西不要带进来」。
##
## 只取下面 MODELS 表里点名的 GLB（别的一概不进工程），每个模型：
##   · 摆到指定动作的指定时刻（残骸用倒地 / 待机的姿势），把蒙皮算进顶点 —— 骨骼、动画全部丢掉，只剩一个静态网格；
##   · 贴图缩到表里给的边长，全部拼进一张图集（WebP）；UV 改写到图集上；
##   · 脚底对齐 y = 0、水平居中，按表里的 k / len / h 定大小；
##   · 顶点吸附到 2 毫米、法线 1/64、UV 1/4096 再 gzip（照样是 float32，运行时一行原生解出来，不用脚本循环）。
## 输出（旧金山内容包）：content/map_sfgate/data/props.json（模型表）、props_geo.bin.gz（几何）、textures/props_atlas.webp（图集，导入后随 PCK 挂载）。
## 运行时：scripts/sfgate/sf_models.gd 读。
##
## 用法（要真渲染器取贴图，别 --headless）：
##   python -I _tasks/trailer/run_hidden.py . _shots/sfbake --resolution 640x360 -s res://_tasks/sfgate/bake_props.gd
##   加 `-- --stats` 只打印每个模型的面数 / 贴图 / 动作表，不写文件。
## 源文件是 Git LFS 的：工作区里没检出的，按指针到 H:/游戏资源/.git/lfs/objects 里取（只读，不联网、不动资源库）。

const LIB := "H:/游戏资源/miniw_assets/"
const REPO := "H:/游戏资源"
const ContentPack := preload("res://scripts/content/content_pack.gd")
const PAD := 8
const ATLAS_W := 1024
const B := "07_方块模型/"
const C := "05_生物动画/"
# [名字, 源, 贴图最长边, 选项]
#   k = 等比缩放；len = 水平最长边缩到这么多米；h = 高缩到这么多米；anim = 动作 ID 结尾、at = 取动作的哪一段（0~1）；
#   yaw = 先绕 y 转这么多（让车头朝 -z）；keep = 只留这些名字的网格节点；drop = 丢掉这些
const MODELS: Array = [
	# —— 车 / 机甲（05：带骨骼动画的，烘成静态）——
	["car", C + "小汽车0级_110094/小汽车0级_第三人称主体_OMOD_body.glb", 256, {}],
	["buggy", C + "狂野四驱0级_110179/狂野四驱0级_第三人称主体_OMOD_body.glb", 256, {}],
	["cabrio", C + "喵萌敞篷车_110117/喵萌敞篷车_第三人称主体_PREFAB_body.glb", 192, {}],
	["mech", C + "机甲坐骑0级_110203/机甲坐骑0级_第三人称主体_PREFAB_body.glb", 256, {}],
	["breaker", C + "X-破城者_110204/X-破城者_第三人称主体_PREFAB_body.glb", 256, {}],
	["drill", C + "铁穹裂地战车_100208/铁穹裂地战车_第三人称主体_PREFAB_body.glb", 256, {}],
	["titan", C + "铁穹巨像_100133/铁穹巨像_第三人称主体_PREFAB_body.glb", 384, {}],
	["jet", C + "末日战机0级_110175/末日战机0级_第三人称主体_OMOD_body.glb", 256, {}],
	# 铁穹的小兵只要「被打倒」的样子：取倒地动作（100106）的六成处，已经躺平、零件还没飞散
	["claw", C + "铁穹钳击兵_100134/铁穹钳击兵_第三人称主体_PREFAB_body.glb", 192, {"anim": "100106", "at": 0.6}],
	["gunner", C + "铁穹炮击兵_100135/铁穹炮击兵_第三人称主体_PREFAB_body.glb", 192, {"anim": "100106", "at": 0.6}],
	# —— 方块模型（07：静态的）——
	["column", B + "石柱_1755/石柱_方块模型.glb", 128, {}],
	["capital", B + "柱顶_1756/柱顶_方块模型.glb", 128, {}],
	["rocks", B + "散落的石块_110/散落的石块_方块模型.glb", 96, {}],
	["cone", B + "路障雪糕筒_390111/路障雪糕筒_方块模型.glb", 96, {}],
	["barrel", B + "炸药桶_834/炸药桶_方块模型.glb", 128, {}],
	["bin", B + "垃圾桶_390114/垃圾桶_方块模型.glb", 96, {}],
	["mesh", B + "铁丝网_1112/铁丝网_方块模型.glb", 128, {}],
	["truss", B + "钢桁架_181/钢桁架_方块模型.glb", 96, {}],
	["hazard", B + "警示散热铁块_150915/警示散热铁块_方块模型.glb", 128, {}],
	["warn", B + "警示铁块_150917/警示铁块_方块模型.glb", 128, {}],
	["wheel", B + "标准车轮_150923/标准车轮_方块模型.glb", 96, {}],
	["crate", B + "囤积箱_200221/囤积箱_方块模型.glb", 128, {}],
	["tent", B + "帐篷_484/帐篷_方块模型.glb", 192, {}],
	["concrete", B + "混凝土_99/混凝土_方块模型.glb", 128, {}],
	["cracked", B + "裂纹石砖_502/裂纹石砖_方块模型.glb", 128, {}],
	["rust", B + "条纹锈铁板_1115/条纹锈铁板_方块模型.glb", 128, {}],
	["plate", B + "修补铁板_390113/修补铁板_方块模型.glb", 96, {}],
]

var stats_only := false
var tiles: Array = []          # {img: Image, x, y}
var tile_of := {}
var bad_uv := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	stats_only = OS.get_cmdline_user_args().has("--stats")
	var world := Node3D.new()
	root.add_child(world)
	var out: Array = []
	for e: Array in MODELS:
		var path := _resolve(str(e[1]))
		if path == "":
			print("[bake] 缺源文件 %s（%s）" % [e[0], e[1]])
			continue
		var m := _load(path)
		if m == null:
			print("[bake] 读不了 %s" % e[0])
			continue
		world.add_child(m)
		await process_frame
		var opts: Dictionary = e[3]
		var ap := _player(m)
		var note := ""
		if ap != null:
			var names: PackedStringArray = []
			var pick := ""
			for an in ap.get_animation_list():
				names.append("%s(%.1f)" % [str(an).right(6), ap.get_animation(an).length])
				if str(an).ends_with(str(opts.get("anim", "100100"))):
					pick = an
			if pick != "":
				ap.play(pick)
				ap.seek(ap.get_animation(pick).length * float(opts.get("at", 0.0)), true)
				ap.advance(0.0)
			note = "动作 %s → 用 %s" % [" ".join(names), pick.right(6)]
		await process_frame
		await process_frame
		var g := _collect(m, opts, int(e[2]))
		_fit(g, opts)
		g["n"] = e[0]
		out.append(g)
		var sz: Vector3 = g["size"]
		print("[bake] %-9s 顶点 %6d 三角 %6d 面组 %d 贴图 %s%s 尺寸 %.2f × %.2f × %.2f  %s" % [e[0], (g["v"] as PackedVector3Array).size(),
				(g["i"] as PackedInt32Array).size() / 3, int(g["surf"]), g["texs"], " 蒙皮" if bool(g["skinned"]) else "", sz.x, sz.y, sz.z, note])
		m.queue_free()
		await process_frame
	if bad_uv > 0:
		print("[bake] UV 超出 0~1 夹回去的三角形 %d 个（平铺贴图进不了图集）" % bad_uv)
	if stats_only:
		quit()
		return
	# 图集
	var atlas := _pack()
	var webp := atlas.save_webp_to_buffer(true, 0.9)
	# 几何
	var meta := {"atlas": [atlas.get_width(), atlas.get_height()], "models": {}}
	var buf := PackedByteArray()
	var tv := 0
	var tt := 0
	for g: Dictionary in out:
		var vs: PackedVector3Array = g["v"]
		var ns: PackedVector3Array = g["nm"]
		var uv: PackedVector2Array = g["uv"]
		var tl: PackedInt32Array = g["tile"]
		var ix: PackedInt32Array = g["i"]
		for k in vs.size():
			var t: Dictionary = tiles[tl[k]]
			var im: Image = t["img"]
			var u := (float(t["x"]) + 0.5 + clampf(uv[k].x, 0.0, 1.0) * float(im.get_width() - 1)) / float(atlas.get_width())
			var v := (float(t["y"]) + 0.5 + clampf(uv[k].y, 0.0, 1.0) * float(im.get_height() - 1)) / float(atlas.get_height())
			uv[k] = Vector2(snappedf(u, 1.0 / 4096.0), snappedf(v, 1.0 / 4096.0))
			vs[k] = vs[k].snappedf(1.0 / 512.0)
			ns[k] = ns[k].snappedf(1.0 / 64.0)
		var sz: Vector3 = g["size"]
		meta["models"][g["n"]] = {"off": buf.size(), "v": vs.size(), "i": ix.size(), "size": [snappedf(sz.x, 0.001), snappedf(sz.y, 0.001), snappedf(sz.z, 0.001)]}
		buf.append_array(vs.to_byte_array())
		buf.append_array(ns.to_byte_array())
		buf.append_array(uv.to_byte_array())
		buf.append_array(ix.to_byte_array())
		tv += vs.size()
		tt += ix.size() / 3
	var gz := buf.compress(FileAccess.COMPRESSION_GZIP)
	var out_dir := ContentPack.pack_dir("map_sfgate").path_join("data/")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	var f := FileAccess.open(out_dir + "props_geo.bin.gz", FileAccess.WRITE)
	f.store_buffer(gz)
	f.close()
	# PF-155：图集要走普通纹理导入才能离线压缩并生成多级纹理，不能再按原始数据外置一份。
	var texture_dir := ContentPack.pack_dir("map_sfgate").path_join("textures/")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(texture_dir))
	f = FileAccess.open(texture_dir + "props_atlas.webp", FileAccess.WRITE)
	f.store_buffer(webp)
	f.close()
	f = FileAccess.open(out_dir + "props.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(meta))
	f.close()
	atlas.save_jpg("res://_shots/preview/sfbake_atlas.jpg", 0.9)
	print("[bake] 共 %d 个模型、顶点 %d、三角 %d；几何 %.0f KB（压缩前 %.0f KB）、图集 %d × %d = %.0f KB" % [out.size(), tv, tt,
			gz.size() / 1024.0, buf.size() / 1024.0, atlas.get_width(), atlas.get_height(), webp.size() / 1024.0])
	quit()


## 工作区里有就直接用；没有（LFS 没检出）就按指针到本机 LFS 缓存里取
func _resolve(rel: String) -> String:
	if FileAccess.file_exists(LIB + rel):
		var head := FileAccess.open(LIB + rel, FileAccess.READ)
		var magic := head.get_buffer(4).get_string_from_ascii()
		head.close()
		if magic == "glTF":
			return LIB + rel
	var res: Array = []
	if OS.execute("git", ["-C", REPO, "show", "HEAD:miniw_assets/" + rel], res) != 0 or res.is_empty():
		return ""
	var txt := str(res[0])
	var at := txt.find("oid sha256:")
	if at < 0:
		return ""
	var oid := txt.substr(at + 11, 64)
	var p := "%s/.git/lfs/objects/%s/%s/%s" % [REPO, oid.substr(0, 2), oid.substr(2, 2), oid]
	return p if FileAccess.file_exists(p) else ""


func _load(path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_buffer(FileAccess.get_file_as_bytes(path), "", st) != OK:
		return null
	return doc.generate_scene(st) as Node3D


func _player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n as AnimationPlayer
	for c in n.get_children():
		var p := _player(c)
		if p != null:
			return p
	return null


## 把模型所有看得见的三角面收成一份：顶点（蒙皮算进去，模型根坐标）、法线、UV（0~1）、每个顶点用哪块贴图、索引
func _collect(m: Node3D, opts: Dictionary, px: int) -> Dictionary:
	var V := PackedVector3Array()
	var N := PackedVector3Array()
	var U := PackedVector2Array()
	var T := PackedInt32Array()
	var I := PackedInt32Array()
	var inv := m.global_transform.affine_inverse()
	var surf := 0
	var skinned := false
	var texs: PackedStringArray = []
	var keep: Array = opts.get("keep", [])
	var drop: Array = opts.get("drop", [])
	for node in m.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		if (not keep.is_empty() and not keep.has(str(mi.name))) or drop.has(str(mi.name)):
			continue
		var skel: Skeleton3D = null
		if mi.skin != null:
			skel = mi.get_node_or_null(mi.skeleton) as Skeleton3D
		var mats: Array[Transform3D] = []
		var base := inv * mi.global_transform
		if skel != null:
			skinned = true
			base = inv * skel.global_transform
			for b in mi.skin.get_bind_count():
				var bi := mi.skin.get_bind_bone(b)
				if bi < 0:
					bi = skel.find_bone(mi.skin.get_bind_name(b))
				mats.append((skel.get_bone_global_pose(bi) if bi >= 0 else Transform3D.IDENTITY) * mi.skin.get_bind_pose(b))
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			if arr.is_empty() or arr[Mesh.ARRAY_VERTEX] == null:
				continue
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var ns := PackedVector3Array()
			if arr[Mesh.ARRAY_NORMAL] != null:
				ns = arr[Mesh.ARRAY_NORMAL]
			var uv := PackedVector2Array()
			if arr[Mesh.ARRAY_TEX_UV] != null:
				uv = arr[Mesh.ARRAY_TEX_UV]
			var ix := PackedInt32Array()
			if arr[Mesh.ARRAY_INDEX] != null:
				ix = arr[Mesh.ARRAY_INDEX]
			else:
				ix.resize(vs.size())
				for k in vs.size():
					ix[k] = k
			var mat := mi.get_active_material(s)
			var tex: Texture2D = null
			var col := Color.WHITE
			if mat is BaseMaterial3D:
				tex = (mat as BaseMaterial3D).albedo_texture
				col = (mat as BaseMaterial3D).albedo_color
			# 不透明材质的贴图，alpha 通道存的不是透明度（车身那几张是别的遮罩）：一律当 1，不然运行时按 alpha 镂空会把车身镂没
			var opaque := not (mat is BaseMaterial3D) or (mat as BaseMaterial3D).transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
			var ti := _tile(tex, col, px, opaque)
			var im: Image = tiles[ti]["img"]
			texs.append("%d×%d" % [im.get_width(), im.get_height()])
			var bones := PackedInt32Array()
			var wts := PackedFloat32Array()
			var per := 0
			if skel != null and arr[Mesh.ARRAY_BONES] != null:
				bones = arr[Mesh.ARRAY_BONES]
				wts = arr[Mesh.ARRAY_WEIGHTS]
				per = bones.size() / vs.size()
			# UV 超出 0~1 的：整个三角形平移回来；平移后还超的（真平铺）夹住
			var wrap := false
			for q: Vector2 in uv:
				if q.x < -0.002 or q.x > 1.002 or q.y < -0.002 or q.y > 1.002:
					wrap = true
					break
			var v0 := V.size()
			var pv := PackedVector3Array()
			var pn := PackedVector3Array()
			pv.resize(vs.size())
			pn.resize(vs.size())
			for k in vs.size():
				var p := vs[k]
				var n := ns[k] if k < ns.size() else Vector3.UP
				if per > 0:
					var ap := Vector3.ZERO
					var an := Vector3.ZERO
					for j in per:
						var w := wts[k * per + j]
						if w > 0.0:
							var bm: Transform3D = mats[bones[k * per + j]]
							ap += (bm * p) * w
							an += (bm.basis * n) * w
					p = ap
					n = an
				pv[k] = base * p
				pn[k] = (base.basis * n).normalized()
			if not wrap:
				V.append_array(pv)
				N.append_array(pn)
				for k in vs.size():
					U.append(uv[k] if k < uv.size() else Vector2(0.5, 0.5))
					T.append(ti)
				for k in ix:
					I.append(v0 + k)
			else:
				var t := 0
				while t + 2 < ix.size():
					var a := uv[ix[t]]
					var b := uv[ix[t + 1]]
					var c := uv[ix[t + 2]]
					var sh := Vector2(floorf(minf(a.x, minf(b.x, c.x)) + 0.002), floorf(minf(a.y, minf(b.y, c.y)) + 0.002))
					var mx := Vector2(maxf(a.x, maxf(b.x, c.x)), maxf(a.y, maxf(b.y, c.y))) - sh
					if mx.x > 1.002 or mx.y > 1.002:
						bad_uv += 1
					for j in 3:
						var k2 := ix[t + j]
						I.append(V.size())
						V.append(pv[k2])
						N.append(pn[k2])
						U.append(uv[k2] - sh)
						T.append(ti)
					t += 3
			surf += 1
	return {"v": V, "nm": N, "uv": U, "tile": T, "i": I, "surf": surf, "skinned": skinned, "texs": ",".join(texs)}


## 一张贴图 → 图集里的一块（同一张贴图只进一次）；没贴图的材质给一小块纯色
func _tile(tex: Texture2D, col: Color, px: int, opaque: bool) -> int:
	var key := "c" + col.to_html()
	if tex != null:
		key = "t%d_%s_%d_%s" % [tex.get_rid().get_id(), col.to_html(), px, opaque]
	if tile_of.has(key):
		return tile_of[key]
	var im: Image
	if tex == null or tex.get_image() == null:
		im = Image.create(8, 8, false, Image.FORMAT_RGBA8)
		im.fill(col)
	else:
		im = tex.get_image()
		if im.is_compressed():
			im.decompress()
		im.convert(Image.FORMAT_RGB8 if opaque else Image.FORMAT_RGBA8)
		im.convert(Image.FORMAT_RGBA8)
		var k := minf(1.0, float(px) / float(maxi(im.get_width(), im.get_height())))
		if k < 1.0:
			im.resize(maxi(4, int(roundf(im.get_width() * k))), maxi(4, int(roundf(im.get_height() * k))), Image.INTERPOLATE_LANCZOS)
		if not col.is_equal_approx(Color.WHITE):
			for y in im.get_height():
				for x in im.get_width():
					im.set_pixel(x, y, im.get_pixel(x, y) * col)
	# 内容一样的贴图（方块六个面各挂一份同样的图）只留一块
	var ck := "h%d_%d_%d" % [im.get_width(), im.get_height(), hash(im.get_data())]
	if tile_of.has(ck):
		tile_of[key] = tile_of[ck]
		return tile_of[ck]
	tiles.append({"img": im, "x": 0, "y": 0})
	tile_of[key] = tiles.size() - 1
	tile_of[ck] = tiles.size() - 1
	return tiles.size() - 1


## 摆正：转向 → 定大小 → 脚底 y = 0、水平居中
func _fit(g: Dictionary, opts: Dictionary) -> void:
	var vs: PackedVector3Array = g["v"]
	var ns: PackedVector3Array = g["nm"]
	var rot := Basis(Vector3.UP, float(opts.get("yaw", 0.0)))
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for k in vs.size():
		vs[k] = rot * vs[k]
		ns[k] = rot * ns[k]
		lo = lo.min(vs[k])
		hi = hi.max(vs[k])
	var sz := hi - lo
	var s := float(opts.get("k", 1.0))
	if opts.has("len"):
		s = float(opts["len"]) / maxf(maxf(sz.x, sz.z), 0.001)
	if opts.has("h"):
		s = float(opts["h"]) / maxf(sz.y, 0.001)
	var off := Vector3((lo.x + hi.x) * 0.5, lo.y, (lo.z + hi.z) * 0.5)
	for k in vs.size():
		vs[k] = (vs[k] - off) * s
	g["v"] = vs
	g["nm"] = ns
	g["size"] = sz * s


## 货架式装箱：高的先放，一排排往下；每块四周留 PAD 像素并把边缘往外抹开（远处用小一级的贴图时不串色）
func _pack() -> Image:
	var order: Array = []
	for k in tiles.size():
		order.append(k)
	order.sort_custom(func(a: int, b: int) -> bool:
		return (tiles[a]["img"] as Image).get_height() > (tiles[b]["img"] as Image).get_height())
	var x := 0
	var y := 0
	var row := 0
	for k: int in order:
		var im: Image = tiles[k]["img"]
		var w := im.get_width() + PAD * 2
		var h := im.get_height() + PAD * 2
		if x + w > ATLAS_W:
			x = 0
			y += row
			row = 0
		tiles[k]["x"] = x + PAD
		tiles[k]["y"] = y + PAD
		x += w
		row = maxi(row, h)
	var need := y + row
	var H := int(ceilf(float(need) / 64.0)) * 64
	var at := Image.create(ATLAS_W, H, false, Image.FORMAT_RGBA8)
	at.fill(Color(0.5, 0.5, 0.5, 1.0))
	for t: Dictionary in tiles:
		var im: Image = t["img"]
		var w := im.get_width()
		var h := im.get_height()
		var tx := int(t["x"])
		var ty := int(t["y"])
		at.blit_rect(im, Rect2i(0, 0, w, h), Vector2i(tx, ty))
		for i in range(1, PAD + 1):
			at.blit_rect(im, Rect2i(0, 0, 1, h), Vector2i(tx - i, ty))
			at.blit_rect(im, Rect2i(w - 1, 0, 1, h), Vector2i(tx + w - 1 + i, ty))
		var top := at.get_region(Rect2i(tx - PAD, ty, w + PAD * 2, 1))
		var bot := at.get_region(Rect2i(tx - PAD, ty + h - 1, w + PAD * 2, 1))
		for i in range(1, PAD + 1):
			at.blit_rect(top, Rect2i(0, 0, w + PAD * 2, 1), Vector2i(tx - PAD, ty - i))
			at.blit_rect(bot, Rect2i(0, 0, w + PAD * 2, 1), Vector2i(tx - PAD, ty + h - 1 + i))
	return at
