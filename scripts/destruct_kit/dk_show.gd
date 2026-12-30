extends Node
## DK 通用场景破坏 · 坍塌演出（2026-12-11 PK-01，从涩谷的 city_dk.gd 抽出来，任何关卡 DkLevel.attach 的 show 一项就能开）：
##   shake  开塌 / 落地各震一下镜头（离得越远越轻、楼越高越重）
##   wave   落地那一下一圈尘浪（DK 的烟池，不新建节点）
##   chain  倒下去扫到邻楼：在邻楼身上砸坑（0.25 秒一次、最多 6 下）
##   near   (点, 镜头位置) -> 离镜头最近的那份（循环世界才要）   wrap  (点) -> 折回主格
##   ground (x, z) -> 地面高（不给 = 断口高）
## 故意不写 class_name：用 preload 引用。

const DkWorld := preload("res://scripts/destruct_kit/dk_world.gd")

var dk: DkWorld
var o := {}
var stats := {"chain": 0}
var _live := {}


func _init() -> void:
	name = "DkShow"


func bind(w: DkWorld, opts: Dictionary) -> void:
	dk = w
	o = opts
	w.collapse_begin.connect(_on_begin)
	w.collapse_end.connect(_on_end)


func _on_begin(b: int, cut: float, anim: bool) -> void:
	if not anim:
		return
	var rc := dk.g.b_rect
	var x0 := float(rc[b * 4])
	var z0 := float(rc[b * 4 + 1])
	var x1 := float(rc[b * 4 + 2]) + 1.0
	var z1 := float(rc[b * 4 + 3]) + 1.0
	var top := minf(dk.g.b_top[b], dk.g.b_cut[b])
	var s := {"ctr": Vector2((x0 + x1) * 0.5, (z0 + z1) * 0.5), "ext": Vector2(x1 - x0, z1 - z0) * 0.5, "top": top, "h": maxf(top - cut, 1.0), "hit_t": 0.0, "hits": 0}
	_live[b] = s
	if bool(o.get("shake", true)):
		shake(Vector3((s["ctr"] as Vector2).x, cut, (s["ctr"] as Vector2).y), float(s["h"]), 0.35)


func _on_end(b: int, cut: float) -> void:
	var v: Variant = _live.get(b)
	if v == null:
		return
	_live.erase(b)
	var s: Dictionary = v
	var ctr: Vector2 = s["ctr"]
	if bool(o.get("wave", true)):
		var ext: Vector2 = s["ext"]
		var n := maxi(4, int(clampf((ext.x + ext.y) * 0.5, 8.0, 40.0) * dk.load_k) / (1 if dk.tier == 0 else 2))
		# 低档落地这一圈每团都有十来米，太多会在镜头前叠好几层。
		if dk.ledger and dk.compact:
			n = mini(n, 10)
		var gy := cut
		var gf: Callable = o.get("ground", Callable())
		if gf.is_valid():
			gy = float(gf.call(ctr.x, ctr.y))
		for i in n:
			var a := TAU * float(i) / float(n)
			var dir := Vector3(cos(a), 0.0, sin(a))
			var p := Vector3(ctr.x, cut + 1.0, ctr.y) + dir * ext.length() * 0.6
			dk.debris.puff(p, dir * randf_range(8.0, 16.0) + Vector3(0, 0.6, 0), randf_range(7.0, 12.0), randf_range(2.0, 3.2), gy, dk.dust_col)
	if bool(o.get("shake", true)):
		shake(Vector3(ctr.x, cut, ctr.y), float(s["h"]), 0.25)


func _process(dt: float) -> void:
	if _live.is_empty() or not bool(o.get("chain", true)):
		return
	var g := dk.g
	var wrap: Callable = o.get("wrap", Callable())
	for b: int in _live:
		var s: Dictionary = _live[b]
		s["hit_t"] = float(s["hit_t"]) - dt
		if float(s["hit_t"]) > 0.0 or int(s["hits"]) >= 6:
			continue
		var fs := dk.fall_state(b)
		if fs.is_empty():
			continue
		var xf: Transform3D = fs["xf"]
		if acos(clampf(xf.basis.y.normalized().dot(Vector3.UP), -1.0, 1.0)) <= deg_to_rad(6.0):
			continue
		s["hit_t"] = 0.25
		var ctr: Vector2 = s["ctr"]
		var ext: Vector2 = s["ext"]
		var top := float(s["top"])
		var tip := xf * Vector3(ctr.x, top, ctr.y)
		for off: Vector3 in [Vector3.ZERO, Vector3(ext.x, 0, 0), Vector3(-ext.x, 0, 0), Vector3(0, 0, ext.y), Vector3(0, 0, -ext.y)]:
			var p := xf * (Vector3(ctr.x, top - 4.0, ctr.y) + off)
			var q: Vector3 = wrap.call(p) if wrap.is_valid() else p
			var pt := g.part_at(q.x, q.z)
			if pt <= 0 or g.p_bld[pt] == b or q.y > minf(g.p_top[pt], g.b_cut[g.p_bld[pt]]) or q.y < g.p_base[pt]:
				continue
			dk.blast(q, 6.5, 1.2, (p - tip).normalized(), false)
			s["hits"] = int(s["hits"]) + 1
			stats["chain"] = int(stats["chain"]) + 1
			break


func shake(at: Vector3, h: float, k: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var rig := cam.get_parent()
	var nf: Callable = o.get("near", Callable())
	var pt: Vector3 = nf.call(at, cam.global_position) if nf.is_valid() else at
	var f := clampf(1.0 - cam.global_position.distance_to(pt) / 400.0, 0.0, 1.0) * clampf(h / 60.0, 0.4, 1.5)
	if rig != null and rig.has_method("add_trauma") and f > 0.02:
		rig.call("add_trauma", k * f)
