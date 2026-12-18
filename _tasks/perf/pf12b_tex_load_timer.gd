extends SceneTree
## PF-12b：第一批贴图的加载耗时（WebP 解码 / Basis 转码 + 上传）和贴图显存读数（窗口跑，主控执行；_tasks/ 不进导出包）。
##
## 改 .import 前后各跑一次（改后先 --import），对比同一张图的 load_ms 和 tex_mem_delta_mb：
##   PF12B TEX path=<res 路径> load_ms=<…> w=<…> h=<…> tex_mem_delta_mb=<…>
##   PF12B RESULT n=<张数> total_load_ms=<…> total_tex_mem_mb=<…> renderer=<…> bptc=<bool> s3tc=<bool> etc2=<bool> astc=<bool>
## 说明：
##   · 每张图用 CACHE_MODE_IGNORE 读 REPEAT 次取中位数（第一次含磁盘读，后面的含解码 + 上传）；
##   · 显存读 RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED，加载前后各等两帧再读，差值归这张图；
##   · 这是桌面原生的耗时，网页（wasm 单线程）一般更慢，只用来比 A/B 的相对变化；网页读数用 web_probe/mem_probe.py。
## 例：Godot_console.exe --path 游戏源码 --rendering-method gl_compatibility -s res://_tasks/perf/pf12b_tex_load_timer.gd
## 故意不写 class_name。

const REPEAT := 5
const PATHS: Array[String] = [
	"res://assets/inherit/draw_scene.jpg",
	"res://assets/inherit/card_back.png",
	"res://assets/inherit/icons_hd/hualong.png",
	"res://assets/inherit/icons_hd/leishen_zeus.png",
	"res://fx/pixelfx/fire_burst.png",
	"res://fx/pixelfx/plasma_explosion.png",
	"res://fx/pixelfx/implosion.png",
	"res://fx/pixelfx/crit_hit.png",
	"res://fx/pixelfx/fireball.png",
	"res://fx/pixelfx/parry.png",
	"res://fx/pixelfx/hit_spark.png",
	"res://assets/sky/hub_pano.jpg",
	"res://assets/sky/space_pano.jpg",
]
# 第二批单独抽样，避免把第一批 Basis 转码混进 WebP 对照；带上入口和单色卡背作无损对照。
const PATHS_BATCH2: Array[String] = [
	"res://assets/inherit/icons/hualong.png",
	"res://assets/inherit/icons/leishen_zeus.png",
	"res://assets/ui/meta_icon_draw.png",
	"res://assets/ui/paper.png",
	"res://assets/ui/level_mulan.png",
	"res://assets/ui/icon_ex_jade.png",
	"res://assets/inherit/mats/shard_5.png",
	"res://assets/inherit/reel_icons.png",
	"res://assets/ui/hub_icons/hub_draw.png",
	"res://assets/inherit/card_back_mono.png",
]

var _keep: Array[Texture2D] = []


func _initialize() -> void:
	_run.call_deferred()


func _mem_mb() -> float:
	return float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)) / 1048576.0


func _run() -> void:
	await process_frame
	await process_frame
	var total_ms := 0.0
	var total_mem := 0.0
	var paths: Array[String] = PATHS_BATCH2 if OS.get_cmdline_user_args().has("--pf12b-batch2") else PATHS
	for p: String in paths:
		if not ResourceLoader.exists(p):
			print("PF12B TEX path=%s missing=true" % p)
			continue
		var times: Array[float] = []
		for _i: int in REPEAT:
			var t0 := Time.get_ticks_usec()
			ResourceLoader.load(p, "", ResourceLoader.CACHE_MODE_IGNORE)
			times.append(float(Time.get_ticks_usec() - t0) / 1000.0)
		times.sort()
		var med: float = times[int(times.size() / 2.0)]
		await process_frame
		await process_frame
		var m0 := _mem_mb()
		var keep := ResourceLoader.load(p, "", ResourceLoader.CACHE_MODE_IGNORE) as Texture2D
		_keep.append(keep)
		await process_frame
		await process_frame
		var dm := _mem_mb() - m0
		total_ms += med
		total_mem += dm
		print("PF12B TEX path=%s load_ms=%.2f w=%d h=%d tex_mem_delta_mb=%.2f" % [p, med, keep.get_width(), keep.get_height(), dm])
	print("PF12B RESULT n=%d total_load_ms=%.1f total_tex_mem_mb=%.2f renderer=%s bptc=%s s3tc=%s etc2=%s astc=%s" % [
		paths.size(), total_ms, total_mem, str(ProjectSettings.get_setting("rendering/renderer/rendering_method")),
		str(RenderingServer.has_os_feature("bptc")), str(RenderingServer.has_os_feature("s3tc")),
		str(RenderingServer.has_os_feature("etc2")), str(RenderingServer.has_os_feature("astc"))])
	_keep.clear()
	quit(0)
