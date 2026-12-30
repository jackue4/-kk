extends SceneTree
## 单进程用真实文字服务装入已知大小的空页，只测清理边界，不打开界面、读取用户设置或改字体资源。
## godot --headless --path 游戏源码 -s res://_tasks/perf/pf125_return.gd

const Cache := preload("res://scripts/pf104_font_cache.gd")
const Flags := preload("res://scripts/perf_flags.gd")
const MIB := 1024 * 1024


class Host extends Node:
	var font: Font


var errors: Array[String] = []
var checks := 0
var host := Host.new()
var ts := TextServerManager.get_primary_interface()


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		errors.append(why)
		push_error("PF125 " + why)


func _font(msdf: bool) -> FontFile:
	# 只复用字体源字节，每个样本独立 RID，避免给随包字体本身添页。
	var copy := FontFile.new()
	copy.data = (load("res://assets/fonts/SmileySans-Oblique.subset.ttf") as FontFile).data
	copy.multichannel_signed_distance_field = msdf
	copy.msdf_size = 48
	return copy


func _fill(f: FontFile, count: int, side: int) -> void:
	# 同一张空图就能枚举多个页，节省探针分配量，计数仍取引擎公开的缓存元数据。
	var image := Image.create(side, side, false, Image.FORMAT_RGBA8)
	for i in count:
		f.set_texture_image(0, Vector2i(48, 0), i, image)


func _pages(f: FontFile) -> int:
	var total := 0
	for row: Dictionary in ts.font_get_size_cache_info(f.get_rids()[0]):
		total += int(row["textures"])
	return total


func _run() -> void:
	var a := _font(true)
	var b := _font(true)
	var bitmap := _font(false)
	var chain: Array[Font] = [b, bitmap]
	a.fallbacks = chain
	host.font = a
	_check(Flags.parse(PackedStringArray(["--pf125-baseline"])).has("PF-125"), "独立回退参数")
	_check(Flags.parse(PackedStringArray(["--perf-baseline=PF-125"])).has("PF-125"), "组合回退参数")
	Flags.choose("PF-104", false)
	Flags.choose("PF-125", false)
	_fill(a, 2, 512)
	_fill(b, 1, 512)
	_fill(bitmap, 1, 64)
	_check(_pages(a) == 2 and _pages(b) == 1 and _pages(bitmap) == 1, "测试前确有三组字形页")
	var cleared := Cache._clear_for_platform(host, true)
	_check(_pages(a) == 2 and _pages(b) == 1 and _pages(bitmap) == 0, "网页保留距离场并回收位图")
	_check(cleared > 0 and cleared == Cache.last.rids and Cache.last.skipped == 2, "实际清理与跳过数量")
	_check(Cache.last.bytes == 3 * MIB and Cache.last.pages == 3, "按图像而非双份字节计量")
	Cache._clear_for_platform(host, true)
	_check(Cache.last.bytes == 3 * MIB, "跨次回城不累加")
	Cache._clear_for_platform(host, false)
	_check(_pages(a) == 0 and _pages(b) == 0 and Cache.last.skipped == 0, "原生仍全清")

	# 页数和字节分别越界，后续字体不能把已占预算再用一次。
	_fill(a, 16, 64)
	_fill(b, 1, 64)
	Cache._clear_for_platform(host, true)
	_check(_pages(a) == 16 and _pages(b) == 0 and Cache.last.pages == 16, "总页数上限")
	Cache._clear_for_platform(host, false)
	_fill(a, 4, 1024)
	_fill(b, 1, 64)
	Cache._clear_for_platform(host, true)
	_check(_pages(a) == 4 and _pages(b) == 0 and Cache.last.bytes == 16 * MIB, "总图像上限")
	_fill(a, 5, 1024)
	_fill(b, 1, 64)
	Cache._clear_for_platform(host, true)
	_check(_pages(a) == 0 and _pages(b) == 1 and Cache.last.pages == 1, "单组超限仍允许后续小组")

	_fill(bitmap, 1, 64)
	Flags.choose("PF-104", true)
	Flags.choose("PF-125", true)
	_check(Cache._clear_for_platform(host, true) == 0 and Cache.last.disabled, "不清优先")
	_check(_pages(b) == 1 and _pages(bitmap) == 1, "不清时两类均保留")
	Flags.choose("PF-104", false)
	Cache._clear_for_platform(host, true)
	_check(_pages(b) == 0 and _pages(bitmap) == 0 and Cache.last.skipped == 0, "单独回退为原全清")
	host.free()
	print("PF125 RETURN ", JSON.stringify({"checks": checks, "errors": errors, "ok": errors.is_empty()}))
	quit(0 if errors.is_empty() else 1)
