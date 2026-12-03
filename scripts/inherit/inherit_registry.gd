extends RefCounted
## 上古传承的自动登记（2026-12-02，批量做传承：.claude/skills/inherit-forge）。
## 按约定放在 scripts/inherit/<id>/ 下的传承（名录 ROSTER 里 def 留空、文件夹名 = id）不用再改任何共用文件：
##   def_<id>.gd   技能表 + 招式表（inherit_defs.get_def 按约定路径找到它 → 能装配）
##   kit_<id>.gd   技能脚本（extends kit_inherit.gd）；有 remote_fx / warm / warm_nodes 的话，hero_fx.gd 按号段自动转发 / 预热
##   poses_<id>.gd 姿势包（DEF / SEQ 两张表）；combat_poses.gd 查不到的姿势名到这里找
##   walk_<id>.gd  走查（TAGS + run(tsb_show)）；tsb_show.gd 的 --tsb-only 认它的标签
## 联机画面号段 = inherit_defs.fx_range(id)（名录下标定死，不会撞）。
## 化龙（scripts/heroes/）/ 金刚佛掌（scripts/inherit/fozhang/）是手写登记的老两枚，不走这里。
## 全部用 load()（不 preload）：combat_poses / hero_fx 被到处 preload，这里不能把传承脚本拖进它们的依赖里。故意不写 class_name。

const Defs := preload("res://scripts/inherit/inherit_defs.gd")

static var _ids: Array = []
static var _scanned := false


## 按约定放好的传承 id（有 def_<id>.gd 的）
static func ids() -> Array:
	if not _scanned:
		_scanned = true
		for e: Dictionary in Defs.ROSTER:
			var id := str(e["id"])
			if str(e.get("def", "")) == "" and ResourceLoader.exists(Defs.conv_path(id, "def")):
				_ids.append(id)
	return _ids


static func _script(id: String, kind: String) -> GDScript:
	var p := Defs.conv_path(id, kind)
	if ResourceLoader.exists(p):
		var s: Variant = load(p)
		if s is GDScript:
			return s
	return null


## hero_fx.KITS 的补充：[[lo, hi, kit 路径], ...]
static func kits() -> Array:
	var out: Array = []
	for id: String in ids():
		var p := Defs.conv_path(id, "kit")
		if ResourceLoader.exists(p):
			var r: Array = Defs.fx_range(id)
			out.append([int(r[0]), int(r[1]), p])
	return out


## combat_poses.PACKS 的补充：姿势包脚本（有 DEF / SEQ 常量）
static func packs() -> Array:
	var out: Array = []
	for id: String in ids():
		var s := _script(id, "poses")
		if s != null:
			out.append(s)
	return out


## tsb_show 的走查：[[walk 脚本, TAGS], ...]
static func walks() -> Array:
	var out: Array = []
	for id: String in ids():
		var s := _script(id, "walk")
		if s != null:
			var t: Variant = s.get_script_constant_map().get("TAGS")
			out.append([s, t if t is Array else []])
	return out


static func walk_tags() -> Array:
	var out: Array = []
	for w: Array in walks():
		out.append_array(w[1])
	return out
