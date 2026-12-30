extends SceneTree
## PF-51b 涩谷 Boss 着色器审计（可 headless，不加载场景、不画东西）。
## 运行：Godot_console --headless --path 游戏源码 --script res://_tasks/perf/pf51b_boss_shader_audit.gd
## 做什么：
##   1 Boss 全集 = shaders/boss_kit/、shaders/city_boss/ 下全部 .gdshader
##               ∪ scripts/boss_kit/、scripts/city_boss/ 里字面引用的 .gdshader（preload / load）
##               ∪ 它们 preload 的特效脚本（comic_hit.gd、comic_sfx.gd 这类，非 boss 目录）里字面引用的 .gdshader
##               ∪ 它们调用的 Vfx.xxx() 里用到的着色器（只认 VFX_SHADER 表里登记的；没登记的函数要在 warmup.gd 第 3 步里被调过）
##   2 预热名单 = warmup.gd 的 CITY_BOSS_SHADERS ∪ CITY_BOSS_SHARED_FX ∪（EX_SHADERS − CITY_SKIP_SHADERS，涩谷走 "ex" 档，creature_overlay 在这里）
##   3 差集逐个列出；另查 cb_director.gd 的样本分支是否认得 CITY_BOSS_SHADERS 每一项（认不得就画不出来）
## 末行：PF51B RESULT missing=<n>（n = 差集 + 导演认不得的 + 没预热的 Vfx 调用）。

const Warm := preload("res://scripts/warmup.gd")

const SCRIPT_DIRS: Array[String] = ["res://scripts/boss_kit", "res://scripts/city_boss"]
const SHADER_DIRS: Array[String] = ["res://shaders/boss_kit", "res://shaders/city_boss"]
const DIRECTOR := "res://scripts/city_boss/cb_director.gd"
const WARMUP := "res://scripts/warmup.gd"
## Vfx 里自带新着色器的函数（vfx.gd 是全局大文件，不整份扫，只登记 Boss 会调到的）
const VFX_SHADER: Dictionary = {"space_ring": "res://shaders/aura_warp.gdshader"}


func _initialize() -> void:
	var full: Dictionary = {}      # 着色器路径 -> 来源说明
	for d: String in SHADER_DIRS:
		for f: String in DirAccess.get_files_at(d):
			if f.ends_with(".gdshader"):
				full[d + "/" + f] = "目录"

	var re_sh := RegEx.create_from_string("res://[A-Za-z0-9_/\\.]+\\.gdshader\\b")
	var re_pre := RegEx.create_from_string("preload\\(\"(res://[A-Za-z0-9_/\\.]+\\.gd)\"\\)")
	var re_vfx := RegEx.create_from_string("\\bVfx\\.([a-z_]+)\\(")
	var scripts: Array[String] = []
	for d: String in SCRIPT_DIRS:
		for f: String in DirAccess.get_files_at(d):
			if f.ends_with(".gd"):
				scripts.append(d + "/" + f)
	var extra_scripts: Dictionary = {}
	var vfx_calls: Dictionary = {}
	for p: String in scripts:
		var src := FileAccess.get_file_as_string(p)
		for m: RegExMatch in re_sh.search_all(src):
			full[m.get_string()] = p.get_file()
		for m: RegExMatch in re_pre.search_all(src):
			var dep := m.get_string(1)
			var in_boss := false
			for d: String in SCRIPT_DIRS:
				if dep.begins_with(d + "/"):
					in_boss = true
			# warmup.gd 是预热名单本身（导演 preload 它取名单），不算 Boss 用到的特效
			if not in_boss and dep != WARMUP:
				extra_scripts[dep] = p.get_file()
		for m: RegExMatch in re_vfx.search_all(src):
			vfx_calls[m.get_string(1)] = p.get_file()
	# 被 Boss 脚本 preload 的特效脚本：只扫一层（comic_hit / comic_sfx 等），战斗数值脚本里没有着色器，扫了也无妨
	for dep: String in extra_scripts:
		var src := FileAccess.get_file_as_string(dep)
		for m: RegExMatch in re_sh.search_all(src):
			full[m.get_string()] = "%s（经 %s）" % [dep.get_file(), extra_scripts[dep]]

	var warm_src := FileAccess.get_file_as_string(WARMUP)
	var vfx_unwarmed: Array[String] = []
	for fn: String in vfx_calls:
		if VFX_SHADER.has(fn):
			full[VFX_SHADER[fn]] = "Vfx.%s（经 %s）" % [fn, vfx_calls[fn]]
		elif not warm_src.contains("Vfx.%s(" % fn):
			vfx_unwarmed.append(fn)

	# 晶脉不再落在主包的两处目录。独立加入实战全集，不能拿预热名单反推而漏检。
	full["res://content/map_shibuya/shaders/cb_veins.gdshader"] = "晶石巨像"
	var warm: Dictionary = {}
	# 导演已单列本关特效的预热，按程序路径匹配，额外实例样本仍由导演实画。
	var own: Array = (load(DIRECTOR) as GDScript).get_script_constant_map()["OWN_SHADERS"]
	for path: String in own:
		warm[path.get_slice("#", 0)] = "OWN_SHADERS"
	for p: String in Warm.CITY_BOSS_SHADERS:
		warm[p] = "CITY_BOSS_SHADERS"
	for p: String in Warm.CITY_BOSS_SHARED_FX:
		warm[p] = "CITY_BOSS_SHARED_FX"
	for p: Variant in Warm.EX_SHADERS:
		if not Warm.CITY_SKIP_SHADERS.has(str(p)):
			warm[str(p)] = "EX_SHADERS（通用 ex 档）"

	var keys: Array = full.keys()
	keys.sort()
	print("PF51B 全集 %d 个：" % keys.size())
	var missing: Array[String] = []
	for p: String in keys:
		var by: String = warm.get(p, "")
		print("  %s  来源=%s  预热=%s" % [p, full[p], by if by != "" else "缺"])
		if by == "":
			missing.append(p)

	var dir_src := FileAccess.get_file_as_string(DIRECTOR)
	var unhandled: Array[String] = []
	for p: String in Warm.CITY_BOSS_SHADERS:
		if not dir_src.contains("\"%s\"" % p.get_file()):
			unhandled.append(p)
	for p: String in Warm.CITY_BOSS_SHARED_FX:
		if not dir_src.contains("\"%s\"" % p.get_file()):
			unhandled.append(p)

	var vk: Array = vfx_calls.keys()
	vk.sort()
	print("PF51B Boss 调用的 Vfx 函数：%s" % ", ".join(PackedStringArray(vk)))
	print("PF51B 差集（全集 − 预热名单）%d：%s" % [missing.size(), ", ".join(PackedStringArray(missing))])
	print("PF51B 导演样本分支认不得 %d：%s" % [unhandled.size(), ", ".join(PackedStringArray(unhandled))])
	print("PF51B Vfx 调用未登记也未在 warmup 调过 %d：%s" % [vfx_unwarmed.size(), ", ".join(PackedStringArray(vfx_unwarmed))])
	print("PF51B 说明：bk_hull 只在桌面档用，手机 / 网页档导演跳过（_warm_skipped）；creature_overlay 另在晶脉样本里作叠加第一遍画过")
	print("PF51B RESULT missing=%d" % (missing.size() + unhandled.size() + vfx_unwarmed.size()))
	quit(0)
