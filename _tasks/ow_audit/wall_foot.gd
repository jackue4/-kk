extends SceneTree
## SCN-11 量具：道玄坂和神社的挡土墙里侧，紧贴墙面往里 0.05 ~ 0.5 米的落脚高度，和往里 1.2 米处比。差超过 0.35 米就是看不见的沟或台子。
## godot --headless --path . -s res://_tasks/ow_audit/wall_foot.gd
const Effective := preload("res://_tasks/net_shared/city_effective.gd")
## [起点, 沿墙方向, 米数, 往里的方向]，起点贴着墙的里皮
const RUNS := [["道玄坂西", Vector2(-828, 498), Vector2(0, 1), 204, Vector2(1, 0)], ["道玄坂北", Vector2(-827, 497), Vector2(1, 0), 202, Vector2(0, 1)],
	["道玄坂南", Vector2(-827, 703), Vector2(1, 0), 202, Vector2(0, -1)], ["神社西", Vector2(-801, -827), Vector2(0, 1), 59, Vector2(1, 0)],
	["神社东", Vector2(-639, -827), Vector2(0, 1), 59, Vector2(-1, 0)], ["神社后", Vector2(-800, -828), Vector2(1, 0), 160, Vector2(0, 1)]]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var env := await Effective.offline_geo(self)
	var lv: Node = env.level
	var d: Object = lv.get("data")
	var w: Object = lv.get("world")
	var foot := func(p: Vector2) -> float: return maxf(d.call("height", p.x, p.y), w.call("solid_h", p.x, p.y, 1.0e9))
	var bad := 0
	for r: Array in RUNS:
		var n := 0
		var roofs := 0
		var deep := 0.0
		var high := 0.0
		var at := Vector2.ZERO
		for i in int(r[3]) * 2:
			var p: Vector2 = r[1] + r[2] * (float(i) * 0.5 + 0.25)
			if str(r[0]).begins_with("道玄坂") and absf(p.x + 668.0) < 2.5:
				continue      # 上半坡横街的石阶口
			var ref: float = foot.call(p + r[4] * 1.2)
			if absf(ref - float(foot.call(p + r[4] * 1.6))) > 0.35:
				continue      # 往里就是房子、花坛或台阶
			if ref - float(d.call("height", (p + r[4] * 1.2).x, (p + r[4] * 1.2).y)) > 2.5:
				roofs += 1
				continue      # 往里 1.2 米是楼顶：墙和楼之间的缝另外看缝底
			for q: float in [0.05, 0.15, 0.3, 0.5]:
				var y: float = float(foot.call(p + r[4] * q)) - ref
				if absf(y) > 0.35:
					n += 1
					if absf(y) > maxf(-deep, high):
						at = p + r[4] * q
				deep = minf(deep, y)
				high = maxf(high, y)
		bad += n
		print("[wall-foot] %s 最深 %.2f 最高 %.2f 超差 %d 点 %s（贴楼跳过 %d）" % [r[0], deep, high, n, at if n else "", roofs])
	print("[wall-foot] ", "PASS" if bad == 0 else "FAIL %d" % bad)
	(lv as Node).free()
	quit(0 if bad == 0 else 1)
