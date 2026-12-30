extends "res://_tasks/metro/ui_case.gd"
## 性能自检要的数：每一屏打开那一下最长一帧、停着时一帧几次绘制、开页前后和关页以后的内存。
## 用法：python -I _tasks/metro/run.py _tasks/metro/perf_probe.gd --web --size 844x390 -- --pf182-lite
## 读的是本机 PC 的数，只用来比前后和看有没有漏；手机的数要在真机上量。

const PAGES := [["lo", "hub"], ["lo", "gear"], ["lo", "pack"], ["lo", "arms:sword"], ["lo", "grow:hualong"], ["lo", "grow:hualong:skills"], ["lo", "grow:hualong:wake"], ["lo", "rank"],
		["sh", "shop"], ["sh", "shop:gear"], ["sh", "shop:order"], ["sh", "shop:blade"]]
const PATHS := {"lo": "res://scripts/loadout/lo_page.gd", "sh": "res://scripts/shop/sh_page.gd"}


func _mem() -> Array:
	return [float(Performance.get_monitor(Performance.MEMORY_STATIC)) / 1048576.0, float(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)) / 1048576.0]


func cases() -> void:
	name_ = "perf"
	f.rich()
	need(f.bind(), "假账号没被收下")
	await secs(0.6)
	var zero := _mem()
	print("[perf] 开页前 静态 %.1f MB 贴图 %.1f MB" % zero)
	for e: Array in PAGES:
		var t0 := Time.get_ticks_usec()
		open(str(PATHS[e[0]]), str(e[1]))
		var build := float(Time.get_ticks_usec() - t0) / 1000.0
		var worst := 0.0
		var at := Time.get_ticks_usec()
		for i in 90:
			await process_frame
			var now := Time.get_ticks_usec()
			worst = maxf(worst, float(now - at) / 1000.0)
			at = now
		await secs(1.0)
		var n := K.Cell.draws
		var sum := 0.0
		for i in 60:
			await process_frame
			sum += float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000.0
		var m := _mem()
		print("[perf] %-22s 建页 %5.1f ms  最长一帧 %5.1f ms  停着：每帧 %.2f ms（含等垂直同步），重画 %d 块，绘制 %d 次  静态 +%.1f MB 贴图 +%.1f MB" % [e[1], build, worst, sum / 60.0,
				K.Cell.draws - n, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), m[0] - zero[0], m[1] - zero[1]])
		await shut_page()
		await secs(0.4)
	# 再来回开关五遍：漏不漏
	var a := _mem()
	for i in 5:
		for e: Array in [PAGES[0], PAGES[4], PAGES[7]]:
			open(str(PATHS[e[0]]), str(e[1]))
			await secs(0.8)
			await shut_page()
	await secs(0.5)
	var b := _mem()
	print("[perf] 都关掉以后 静态 +%.1f MB 贴图 +%.1f MB；再开关 15 次 静态 %+.2f MB 贴图 %+.2f MB" % [a[0] - zero[0], a[1] - zero[1], b[0] - a[0], b[1] - a[1]])
	need(b[0] - a[0] < 3.0 and b[1] - a[1] < 3.0, "反复开关内存还在涨")
	need(((load("res://scripts/vivid/vk.gd") as GDScript).get("_menu") as Array).is_empty(), "关了页那份大字没撤")
	f.unbind()
