extends SceneTree
## 2026-12-02 大世界地形重构的离线量具：整张图的俯视图 + 「坑洼度」各项数字（按区域分开），不进游戏。
## 用法（Git Bash）：
##   /d/ugc-ai/tools/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://_tasks/terrain_v2/terrain_map.gd -- <输出前缀，绝对路径不带扩展名> [--script=res://scripts/block_world.gd] [--metric=2] [--map=4]
## 出：<前缀>_map.jpg（整张图俯视，4 米一像素）、<前缀>_mid.jpg（中间 1200 米，2 米一像素）、<前缀>.txt（数字）
## 数字的意思（都只算陆地圈 r < PLAY_R 以内、按 2 米一格的取整高度，也就是人实际踩的那一层）：
##   低于水面：这一格是水 / 云海 / 魔雾（陆地上的「洞」）
##   平：四邻都一样高 | 单格坑 / 单格包：比四邻都低 / 都高（最直接的「坑坑洼洼」）
##   台阶分布：和右邻、下邻的高差 0 / 1 / 2 / 3-5 / 6-11 / 12+ 米的占比（> 2 米走不上去，要跳或飞）
const Data := preload("res://scripts/raid_data.gd")
const NAMES := ["木兰草原", "黄枫谷", "血色禁地", "云梦山", "坠魔谷"]


func _init() -> void:
	var prefix := ""
	var spath := "res://scripts/block_world.gd"
	var mres := 2.0
	var map_res := 4.0
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--script="):
			spath = a.substr(9)
		elif a.begins_with("--metric="):
			mres = float(a.substr(9))
		elif a.begins_with("--map="):
			map_res = float(a.substr(6))
		elif not a.begins_with("--"):
			prefix = a
	if prefix == "":
		push_error("要给输出前缀")
		quit(1)
		return
	var t0 := Time.get_ticks_usec()
	var W: GDScript = load(spath)
	var w: Object = W.new()
	var init_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	var lines: PackedStringArray = []
	lines.append("脚本 %s  初始化 %.0f ms" % [spath, init_ms])
	# ---- 取样速度 ----
	var tb := Time.get_ticks_usec()
	var cnt := 0
	for j in 60:
		for i in 60:
			w._shaped(-900.0 + float(i) * 31.0, -900.0 + float(j) * 29.0)
			cnt += 1
	var us_shaped := float(Time.get_ticks_usec() - tb) / float(cnt)
	tb = Time.get_ticks_usec()
	for j in 60:
		for i in 60:
			w._cell(-450 + i * 15, -450 + j * 14, 2.0, {})
	var us_cell := float(Time.get_ticks_usec() - tb) / 3600.0
	lines.append("_shaped 平均 %.1f µs/次，_cell 平均 %.1f µs/次" % [us_shaped, us_cell])
	# ---- 俯视图 ----
	_map(w, map_res, Data.LOOP, prefix + "_map.jpg")
	_map(w, 2.0, 1200.0, prefix + "_mid.jpg")
	# ---- 坑洼度 ----
	tb = Time.get_ticks_usec()
	var n := int(Data.PLAY_R * 2.0 / mres)
	var q := PackedFloat32Array()
	q.resize(n * n)
	var rg := PackedByteArray()
	rg.resize(n * n)
	var inside := PackedByteArray()
	inside.resize(n * n)
	var x0 := -Data.PLAY_R
	for j in n:
		var z := x0 + (float(j) + 0.5) * mres
		for i in n:
			var x := x0 + (float(i) + 0.5) * mres
			var k := j * n + i
			var r := sqrt(x * x + z * z)
			if r > Data.PLAY_R:
				q[k] = -999.0
				continue
			inside[k] = 1
			q[k] = floorf(w._shaped(x, z))
			rg[k] = int(w._region(x, z, 0.5))
	var stats: Array = []
	for ri in 6:
		stats.append({"n": 0, "wet": 0, "flat": 0, "pit": 0, "bump": 0, "steps": [0, 0, 0, 0, 0, 0], "pairs": 0, "sum": 0.0, "hmax": -999.0, "hmin": 999.0})
	for j in range(1, n - 1):
		for i in range(1, n - 1):
			var k := j * n + i
			if inside[k] == 0:
				continue
			var h := q[k]
			for si: int in [int(rg[k]), 5]:
				var s: Dictionary = stats[si]
				s["n"] += 1
				if h < 0.0:
					s["wet"] += 1
					continue
				s["hmax"] = maxf(s["hmax"], h)
				s["hmin"] = minf(s["hmin"], h)
				var a := q[k - 1]
				var b := q[k + 1]
				var c := q[k - n]
				var d := q[k + n]
				if a == h and b == h and c == h and d == h:
					s["flat"] += 1
				if a > h and b > h and c > h and d > h and a > -900.0 and b > -900.0 and c > -900.0 and d > -900.0:
					s["pit"] += 1
				if a < h and b < h and c < h and d < h and a >= 0.0 and b >= 0.0 and c >= 0.0 and d >= 0.0:
					s["bump"] += 1
				for o: float in [b, d]:
					if o < 0.0:
						continue
					var dh := absf(o - h)
					var bi := 0 if dh == 0.0 else (1 if dh <= 1.0 else (2 if dh <= 2.0 else (3 if dh <= 5.0 else (4 if dh <= 11.0 else 5))))
					s["steps"][bi] += 1
					s["pairs"] += 1
					s["sum"] += dh
	lines.append("取样 %d×%d（%.0f 米一格）用了 %.1f 秒" % [n, n, mres, float(Time.get_ticks_usec() - tb) / 1e6])
	# 诊断图：按高度分色（每 6 米一档）+ 明暗，单格坑标红、单格包标蓝，水是深蓝
	var dimg := Image.create(n, n, false, Image.FORMAT_RGB8)
	for j in range(1, n - 1):
		for i in range(1, n - 1):
			var k := j * n + i
			if inside[k] == 0:
				continue
			var h := q[k]
			var col: Color
			if h < 0.0:
				col = Color(0.1, 0.2, 0.45)
			else:
				var band := floorf(h / 6.0)
				col = Color.from_hsv(fposmod(0.33 - band * 0.045, 1.0), 0.45, 0.55 + 0.25 * fposmod(band, 2.0))
				var sh2 := clampf(1.0 + ((q[k - 1] - q[k + 1]) + (q[k - n] - q[k + n])) * 0.06, 0.5, 1.5)
				col = col * sh2
				var a := q[k - 1]
				var b := q[k + 1]
				var c := q[k - n]
				var d := q[k + n]
				if a > h and b > h and c > h and d > h:
					col = Color(1.0, 0.0, 0.0)
				elif a < h and b < h and c < h and d < h and minf(minf(a, b), minf(c, d)) >= 0.0:
					col = Color(0.0, 0.3, 1.0)
			dimg.set_pixel(i, j, Color(clampf(col.r, 0.0, 1.0), clampf(col.g, 0.0, 1.0), clampf(col.b, 0.0, 1.0)))
	dimg.save_png(prefix + "_diag.png")
	lines.append("区域        | 低于水面 | 平    | 单格坑/km² | 单格包/km² | 平均高差 | 台阶 0 / 1 / 2 / 3-5 / 6-11 / 12+ 米 | 高度范围")
	var km2 := mres * mres / 1.0e6
	for si in 6:
		var s: Dictionary = stats[si]
		if int(s["n"]) == 0:
			continue
		var land := maxf(float(int(s["n"]) - int(s["wet"])), 1.0)
		var st: Array = s["steps"]
		var pr := maxf(float(s["pairs"]), 1.0)
		lines.append("%-8s | %5.1f%% | %5.1f%% | %8.0f | %8.0f | %5.2f m | %4.1f / %4.1f / %4.1f / %4.1f / %4.1f / %4.1f %% | %.0f ~ %.0f" % [
				"全部" if si == 5 else NAMES[si], 100.0 * float(s["wet"]) / float(s["n"]), 100.0 * float(s["flat"]) / land,
				float(s["pit"]) / (land * km2), float(s["bump"]) / (land * km2), float(s["sum"]) / pr,
				100.0 * st[0] / pr, 100.0 * st[1] / pr, 100.0 * st[2] / pr, 100.0 * st[3] / pr, 100.0 * st[4] / pr, 100.0 * st[5] / pr,
				s["hmin"], s["hmax"]])
	var txt := "\n".join(lines)
	print(txt)
	var f := FileAccess.open(prefix + ".txt", FileAccess.WRITE)
	f.store_string(txt + "\n")
	f.close()
	quit(0)


## 俯视图：顶面色（和游戏里同一套 _top_color / _cloud_color）+ 按取整高度打的山体明暗（光从西北来）+ 高差大的崖边压暗
func _map(w: Object, res: float, span: float, path: String) -> void:
	var n := int(span / res)
	var per := int(Data.LOOP / res)
	var i0 := -n / 2
	var qs := PackedFloat32Array()
	qs.resize((n + 2) * (n + 2))
	var info: Array = []
	info.resize((n + 2) * (n + 2))
	for j in n + 2:
		for i in n + 2:
			var ix := i0 + i - 1
			var iz := i0 + j - 1
			var c: Array = w._cell(ix, iz, res, {})
			qs[j * (n + 2) + i] = float(c[0])
			info[j * (n + 2) + i] = c
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	for j in n:
		for i in n:
			var k := (j + 1) * (n + 2) + i + 1
			var c: Array = info[k]
			var h := qs[k]
			var hw := qs[k - 1]
			var he := qs[k + 1]
			var hn := qs[k - (n + 2)]
			var hs := qs[k + (n + 2)]
			var hi := maxf(maxf(h - hw, h - he), maxf(h - hn, h - hs))
			var x := (float(i0 + i) + 0.5) * res
			var z := (float(i0 + j) + 0.5) * res
			var hsh: float = w._hash(i0 + i, i0 + j)
			var ri := int(c[1])
			var st: float = w._storm(x, z) if ri == 4 else 0.0
			var col: Color
			if bool(c[2]):
				col = w._cloud_color(ri, h, hsh, st)
			else:
				col = w._top_color(ri, int(c[4]), x, z, h, hi, hsh, st)
			var sh := clampf(1.0 + ((hw - he) + (hn - hs)) * 0.045, 0.55, 1.45)
			if hi >= 3.0:
				sh *= 0.8
			col = Color(clampf(col.r * sh, 0.0, 1.0), clampf(col.g * sh, 0.0, 1.0), clampf(col.b * sh, 0.0, 1.0))
			img.set_pixel(i, j, col)
	img.save_jpg(path, 0.9)
	var _u := per
