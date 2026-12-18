extends "res://scripts/nyc/ny_boot.gd"
## 葬神剑主的试玩入口：scripts/sword_god/sword_god_test.tscn = 主场景 + 这个节点。进纽约（沿用 ny_boot 的进图流程）→ 第五大道 → 几秒后登场。
##   Godot --path . res://scripts/sword_god/sword_god_test.tscn
##   -- --sg-phase=1|2     直接从第几阶段开打（跳过登场）   -- --sg-ult   直接放大招
##   -- --sg-move=<招>     它只用这一招（名字见 DESIGN.md 招式表）   -- --sg-skip  跳过登场
##   -- --sg-god           主角不掉血   -- --sg-realm=0~8  主角段位（默认 8 = 神格者）
##   -- --sg=<模式>        自检（_tasks/sword_god/sg_selftest.gd）
## 故意不写 class_name。

const DIRECTOR := "res://scripts/sword_god/sg_director.gd"


func _enter(scr: GDScript) -> Node:
	var lv: Node = await super(scr)
	if lv == null:
		return lv
	var realm := 8
	var weapon := ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--sg-realm="):
			realm = clampi(int(a.get_slice("=", 1)), 0, 8)
		elif a.begins_with("--sg-weapon="):
			weapon = a.get_slice("=", 1)
	var pl: Player = lv.get("player")
	pl.set_realm(realm, false)
	if weapon != "" and pl.has_method("init_weapon"):
		pl.call("init_weapon", weapon)
	pl.melee.hp = pl.melee.HP_MAX
	pl.mp = pl.mp_max()
	var d: Node = (load(DIRECTOR) as GDScript).new()
	d.name = "SgDirector"
	d.set("level", lv)
	d.set("main", m)
	lv.add_child(d)
	return lv
