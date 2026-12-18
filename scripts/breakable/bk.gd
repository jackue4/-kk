extends RefCounted
## 可破坏建筑 · 通用接口（2026-12-14 FL-01 超能飞行）。以后所有「能被打坏 / 撞穿的房子」都从这里进。
## 用户原话：「达到一定段位飞行时，会撞破关卡中的房子，这块要做出通用的接口，未来所有可被破坏的房子都需要加入」。
##
## 一栋房子怎么加入（两条路，任选）：
##   A. 整关体素化的城市（涩谷 / 纽约这种）：关卡照 scripts/destruct_kit/dk_level.gd 接好 DK，再 Destruct.attach(关卡) ——
##      什么都不用再写，这里会向 Destruct 问现在接着的关卡（voxel_level），飞行撞楼、技能炸楼都走同一套。
##   B. 单独摆的房子 / 墙 / 塔（主城、教学场、以后的副本）：
##      · 现成组件：scripts/breakable/bk_house.gd（方块搭的空心房子，自带碰撞、碎块、塌楼、复原），new 出来 setup() 一下就行；
##      · 自己的模型：节点实现下面三个方法，进场景树后 Bk.add(self)，离开时 Bk.remove(self)：
##          bk_hit(a: Vector3, b: Vector3, body_r: float) -> Vector3   线段 a→b（粗 body_r）最先碰到你实心部分的哪一点；没碰到返回 Vector3.INF
##          bk_smash(pos: Vector3, r: float, power: float, dir: Vector3, opts: Dictionary) -> bool
##                                                                    在 pos 挨了一下（半径 r、力度 power、去向 dir）；打坏了东西返回 true。
##                                                                    力度不够自己返回 false（调用方会按「撞上了没撞穿」处理）。opts.quiet = 只改不放特效
##          bk_alive() -> bool                                         可选：false = 已经塌光了，查询跳过
##
## 谁来打（战斗 / 移动脚本只调这几个）：
##   Bk.probe(a, b, body_r)            这一段路上最先碰到哪栋能拆的：{} 或 {"pos", "house"（null = 关卡体素）}
##   Bk.ram(a, b, body_r, r, power)    飞行撞击：探到就在接触点开一个洞。返回 {} 或 {"pos", "house", "broke"}
##   Bk.smash(hit, r, power, dir)      对 probe 的结果下手
##   Destruct.blast(...)               所有技能本来就调它；它会顺手调 on_blast，登记在册的独栋房子一起挨炸（联机也跟着 Destruct 同步）
## 故意不写 class_name：用 preload 引用。不 preload destruct.gd（它 preload 这里，别绕成环）：用到时 load。

static var _houses: Array = []          # 登记在册的独栋（节点）
static var _dx_script: GDScript = null  # scripts/destruct.gd（第一次用到才 load）
static var stat := {"rams": 0, "broke": 0, "blocked": 0, "blasts": 0}


static func _dx() -> GDScript:
	if _dx_script == null:
		_dx_script = load("res://scripts/destruct.gd") as GDScript
	return _dx_script


## 整关体素化的关卡（Destruct 现在接着的那一关，有 solid_at / ground / dx_city_blast）；不是这种关卡 = null
static func _lv() -> Node:
	var l: Variant = _dx().call("voxel_level")
	if l == null or not is_instance_valid(l) or not (l as Node).is_inside_tree():
		return null
	return l as Node


# ---------- 登记 ----------

static func add(h: Node) -> void:
	if h != null and not _houses.has(h):
		_houses.append(h)


static func remove(h: Node) -> void:
	_houses.erase(h)


## 现在在册的独栋房子（顺手把已经释放的清掉）
static func houses() -> Array:
	for i in range(_houses.size() - 1, -1, -1):
		var h: Variant = _houses[i]
		if h == null or not is_instance_valid(h) or not (h as Node).is_inside_tree():
			_houses.remove_at(i)
	return _houses


## 有没有能拆的东西（没有的关卡里飞行那边整段跳过）
static func any() -> bool:
	return not _houses.is_empty() or _lv() != null


static func _alive(h: Node) -> bool:
	return not h.has_method("bk_alive") or bool(h.call("bk_alive"))


# ---------- 查询 ----------

## 线段 a→b 上最先碰到的能拆的东西。关卡体素每 step 米探一下（地形本身不算房子：离地面 0.4 米以内不认）
static func probe(a: Vector3, b: Vector3, body_r := 0.5, step := 0.5) -> Dictionary:
	var d := b - a
	var ln := d.length()
	if ln < 1e-4:
		return {}
	var dn := d / ln
	var best := {}
	var best_d := INF
	var lv := _lv()
	if lv != null and lv.has_method("solid_at"):
		var has_ground := lv.has_method("ground")
		var s := 0.0
		while s <= ln + 0.001:
			var q := a + dn * s
			if bool(lv.call("solid_at", q)) and (not has_ground or q.y > float(lv.call("ground", q.x, q.z)) + 0.4):
				best = {"pos": q, "house": null}
				best_d = s
				break
			s += step
	for h: Node in houses():
		if not _alive(h):
			continue
		var p: Vector3 = h.call("bk_hit", a, b, body_r)
		if p.x == INF:
			continue
		var dd := (p - a).dot(dn)
		if dd < best_d:
			best_d = dd
			best = {"pos": p, "house": h}
	return best


# ---------- 下手 ----------

## 对 probe 的结果下手：以 at 为心、r 为半径砸一下。返回打没打坏东西
static func smash(hit: Dictionary, at: Vector3, r: float, power: float, dir: Vector3, opts := {}) -> bool:
	if hit.is_empty():
		return false
	# 走 Destruct.blast：关卡体素 / 独栋房子（经 on_blast）一起处理，联机同步、碎块、扬尘也都在那边
	var o := opts.duplicate()
	o["depth_k"] = 0.3      # 撞墙：主要打墙，地上的坑浅一点
	var did := bool(_dx().call("blast", at, r, power, dir, o))
	stat["broke" if did else "blocked"] = int(stat["broke" if did else "blocked"]) + 1
	return did


## 飞行撞击：a→b 这一段（身体半径 body_r）撞上能拆的就开一个半径 r 的洞。
## 返回 {} = 路上没有能拆的；否则 {"pos": 接触点, "house": 节点或 null, "broke": 打没打坏}
static func ram(a: Vector3, b: Vector3, body_r: float, r: float, power: float) -> Dictionary:
	var hit := probe(a, b, body_r)
	if hit.is_empty():
		return hit
	stat["rams"] = int(stat["rams"]) + 1
	var d := b - a
	var dn := d.normalized() if d.length_squared() > 1e-8 else Vector3.FORWARD
	var pos: Vector3 = hit["pos"]
	hit["broke"] = smash(hit, pos + dn * (r * 0.45), r, power, dn)
	return hit


## Destruct.blast 里调：登记在册的独栋房子挨这一炸（各自看够不够得着、力度够不够）。返回有没有哪栋坏了
static func on_blast(pos: Vector3, r: float, power: float, dir: Vector3, quiet: bool) -> bool:
	if _houses.is_empty():
		return false
	var did := false
	for h: Node in houses():
		if _alive(h) and bool(h.call("bk_smash", pos, r, power, dir, {"quiet": quiet})):
			did = true
	if did:
		stat["blasts"] = int(stat["blasts"]) + 1
	return did
