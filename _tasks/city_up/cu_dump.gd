extends RefCounted
## CU-01 · 把整张图（±2048 m，4 m 一格）的地面高和顶面高（楼顶 / 高架 / 街区实心）导出成 _tasks/city_up/out/hmap.bin：
## 头 16 字节（"CUH1", 格数 n, 格距, 起点），后面 n² 个 float32 地面高、n² 个 float32 顶面高。离线布置新场地时用（找平地、避开楼和路）。
## 用法：bash _tasks/city_machi/shot.sh dump x --cu-dump

static func run(lv: Node, m: Node) -> void:
	await m.get_tree().process_frame
	var step := 4.0
	var o := -2048.0
	var n := 1024
	var g := PackedFloat32Array()
	var t := PackedFloat32Array()
	g.resize(n * n)
	t.resize(n * n)
	var t0 := Time.get_ticks_msec()
	for j in n:
		var z := o + (float(j) + 0.5) * step
		for i in n:
			var x := o + (float(i) + 0.5) * step
			var gy := float(lv.call("ground", x, z))
			g[j * n + i] = gy
			t[j * n + i] = float(lv.call("floor_at", x, z))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_tasks/city_up/out"))
	var f := FileAccess.open("res://_tasks/city_up/out/hmap.bin", FileAccess.WRITE)
	f.store_buffer("CUH1".to_ascii_buffer())
	f.store_32(n)
	f.store_float(step)
	f.store_float(o)
	f.store_buffer(g.to_byte_array())
	f.store_buffer(t.to_byte_array())
	f.close()
	print("[cu-dump] %d² 格，%d ms" % [n, Time.get_ticks_msec() - t0])
	m.get_tree().quit()
