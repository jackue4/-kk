extends RefCounted
## PF-104（2026-12-11）：回大厅时清掉字库的字形缓存。
## PF-10e 实验：进过几个关卡回城后，各字体 / 字号的字形贴图一直留着，清掉后静态内存 −65 MB、贴图显存 −47 MB（桌面 --web-tier）。
## 时机：关卡已经放掉、黑幕还盖着的那一帧（main._return_to_hall / _goto_hub），字形在之后淡入时按需重画。
## --pf104-baseline 不清。网页上 --pf125-baseline 恢复全清；Windows 原生客户端（PF-184）留住距离场大字，上限 64 MiB / 64 页，
## --perf-baseline=PF-184 恢复全清；其余平台一直全清。

# 共享参数解析结果，避免各入口在组合对照时选到不同路径。
const PerfFlags := preload("res://scripts/perf_flags.gd")
const PcKeep := preload("res://scripts/pc/pc_keep.gd")
const FONT_STATICS := [
	["res://scripts/vivid/vk.gd", "_title"], ["res://scripts/vivid/vk.gd", "_body"],
	["res://scripts/ui_style.gd", "_kai"], ["res://scripts/ui_style.gd", "_brush"],
	["res://scripts/vfx.gd", "font"], ["res://scripts/dmg_pop.gd", "_font"], ["res://scripts/comic_sfx.gd", "_font"],
	["res://scripts/combat_word.gd", "_font"], ["res://scripts/skill_calligraphy.gd", "_font"],
	# 斜体在同一个字体文件里另占一套字形，拿正体清不到它
	["res://scripts/vivid/cap.gd", "_slant"], ["res://scripts/vivid/slim_bar.gd", "_num_font"],
]
const FONT_DIR := "res://assets/fonts/"
# 大厅、三页重开、斗法样本的距离场字形占 11、12、15 页，每页图像 1 MiB。
# 限额针对本次回城留下的图像，不把显存副本、位图或历史回城量混入预算。
const KEEP_BYTES := 16 * 1024 * 1024
const KEEP_PAGES := 16
# PF-184：Windows 原生客户端也留，一个大字的距离场现算要 4 到 12 毫秒，清掉以后再开界面就是一顿。内存宽裕，限额放宽
const PC_KEEP_BYTES := 64 * 1024 * 1024
const PC_KEEP_PAGES := 64
# 清图集后，常驻自绘控件仍会引用失效的字形纹理。用树分组随节点进出自动登记，不持有界面引用。
const REDRAW_GROUP := &"pf104_cached_text"

# 回城才执行清理，按调用时取值，面板切换无需重新加载脚本。
static var baseline: bool:
	get:
		return PerfFlags.baseline("PF-104")
static var last: Dictionary = {}  # 只留本轮计数，不持有字库、图像或 RID。


## 正式入口只读平台标记，自检用相同流程覆盖网页和原生分支。
static func clear(main: Node) -> int:
	return _clear_for_platform(main, OS.has_feature("web"))


static func _clear_for_platform(main: Node, web: bool) -> int:
	var t0 := Time.get_ticks_usec()
	# PF-104 总回退优先，避免连字库枚举也带进“不清理”的对照。
	if baseline:
		last = {"rids": 0, "skipped": 0, "bytes": 0, "pages": 0, "disabled": true, "ms": 0.0}
		return 0
	var pc := not web and PcKeep.on()
	var retain := pc or web and not PerfFlags.baseline("PF-125")
	var max_bytes := PC_KEEP_BYTES if pc else KEEP_BYTES
	var max_pages := PC_KEEP_PAGES if pc else KEEP_PAGES
	var ts := TextServerManager.get_primary_interface()
	var seen := {}
	var skipped := 0
	var bytes := 0
	var pages := 0
	for f: Font in _fonts(main):
		for r: RID in f.get_rids():
			if not r.is_valid() or seen.has(r.get_id()):
				continue
			seen[r.get_id()] = true
			# 公告在回城数秒后才翻页，全清会使大标题重新生成距离场。位图仍按原策略回收。
			if retain and ts.font_is_multichannel_signed_distance_field(r):
				var cost := _msdf_cost(ts, r, max_bytes, max_pages)
				if cost.x > 0 and bytes + cost.x <= max_bytes and pages + cost.y <= max_pages:
					bytes += cost.x
					pages += cost.y
					skipped += 1
					continue
			ts.font_clear_size_cache(r)
	var cleared := seen.size() - skipped
	# 联机回厅先激活大厅再清理，固定时刻或等级不变时不会自行重画。在黑幕内只通知相关画布一次。
	if cleared > 0 and is_instance_valid(main) and main.is_inside_tree():
		main.get_tree().call_group(REDRAW_GROUP, &"queue_redraw")
	last = {"rids": cleared, "skipped": skipped, "bytes": bytes, "pages": pages, "disabled": false,
			"ms": float(Time.get_ticks_usec() - t0) / 1000.0}
	print("[pf104] 回城清字形缓存：清 %d、保留 %d 个字体 RID，%d 页 %d B，用时 %.2f ms" % [cleared, skipped, pages, bytes, float(last["ms"])])
	return cleared


static func _msdf_cost(ts: TextServer, rid: RID, max_bytes := KEEP_BYTES, max_pages := KEEP_PAGES) -> Vector2i:
	# 4.7.2 两套文字服务的 textures_size 都是图像字节数 ×2，只读元数据，不取回像素。
	# 不按字体名合并不同 RID，宁可保守多计。空缓存、缺少统计或整组超限时仍走原清理。
	var bytes := 0
	var pages := 0
	for item: Dictionary in ts.font_get_size_cache_info(rid):
		var size := int(item.get("textures_size", -1))
		var count := int(item.get("textures", -1))
		if size < 0 or count < 0 or (size == 0) != (count == 0):
			return Vector2i.ZERO
		bytes += size >> 1
		pages += count
		if bytes > max_bytes or pages > max_pages:
			return Vector2i.ZERO
	return Vector2i(bytes, pages)


static func _fonts(main: Node) -> Array:
	var fonts := {}
	for e: Array in FONT_STATICS:
		var path := str(e[0])
		if not ResourceLoader.has_cached(path):
			continue
		var s: Script = load(path) as Script
		if s == null:
			continue
		var v: Variant = s.get(str(e[1]))
		if v is Font:
			fonts[v] = true
	# PF-10d 的 MSDF 孪生体存在 vk.gd 的 _msdf 字典里
	if ResourceLoader.has_cached("res://scripts/vivid/vk.gd"):
		var vk: Script = load("res://scripts/vivid/vk.gd") as Script
		var tw: Variant = vk.get("_msdf") if vk != null else null
		if tw is Dictionary:
			# 总量逼近上限时先照顾学院轮播标题。只查已创建的孪生体，不额外加载字库。
			var title: Variant = vk.get("_title")
			if title is Font and (tw as Dictionary).get(title) is Font:
				fonts[tw[title]] = true
			for k: Variant in (tw as Dictionary).keys():
				if (tw as Dictionary)[k] is Font:
					fonts[(tw as Dictionary)[k]] = true
	if ThemeDB.fallback_font != null:
		fonts[ThemeDB.fallback_font] = true
	var pt := ThemeDB.get_project_theme()
	if pt != null and pt.default_font != null:
		fonts[pt.default_font] = true
	if main != null and main.get("font") is Font:
		fonts[main.get("font")] = true
	# 字体文件：只拿已经读进来的，不为了清缓存去读新的
	var dir := DirAccess.open(FONT_DIR)
	if dir != null:
		for name: String in dir.get_files():
			var p := FONT_DIR + name.trim_suffix(".import").trim_suffix(".remap")
			if p.get_extension().to_lower() in ["ttf", "otf", "woff", "woff2", "fnt"] and ResourceLoader.has_cached(p):
				var r: Resource = ResourceLoader.get_cached_ref(p)
				if r is Font:
					fonts[r] = true
	return fonts.keys()
