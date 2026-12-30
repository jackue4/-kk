extends Node
## 搜打撤：野外精英 / 巢穴首领的屏幕顶部血条（2026-12-16 用户：「跟打boss一样的血条」）。样子直接用 boss_kit 的 bk_hud.gd（和涩谷 Boss 战同一条）。
## 每 0.15 秒从 raid_manager._bosses 里挑最近的一只：它盯上人 / 已经掉血时 SHOW_FIGHT 米内、没打起来时 SHOW_NEAR 米内显示；走远、倒下就收。
## 大 Boss 战开着（关卡 meta boss_hot）时让位。只读状态、只管显示，木偶（别人名下的）一样能挂。故意不写 class_name。

const BkHud := preload("res://scripts/boss_kit/bk_hud.gd")
const TICK := 0.15
const SHOW_FIGHT := 80.0
const SHOW_NEAR := 42.0
const HIDE_PAD := 12.0       # 已经亮着的多留这么远，免得在边上一闪一闪
const DEAD_HOLD := 0.7       # 倒下后空条多留一会儿


## bk_hud 要的 Boss 接口（怪本身是 raid_mob，没有阶段 / 弱点）
class Proxy extends Node3D:
	var mob: Node3D = null
	var boss_name := ""
	var eng_tag := "ELITE"
	var phase_at: Array[float] = []
	var col_main := Color(1.0, 0.55, 0.2)
	var kind := ""

	func hp_ratio() -> float:
		if mob == null or not is_instance_valid(mob) or not bool(mob.call("is_alive")):
			return 0.0
		return clampf(float(mob.call("hp_ratio")), 0.0, 1.0)

	func hud_info() -> Dictionary:
		return {"phase": 1, "phase_name": kind, "pips": 0, "pips_left": 0, "countdown": -1.0, "counter": ""}

	func hud_text(_ev: String, _arg: Variant) -> Array:
		return []


var mgr: Node = null
var level: Node = null
var mob: Node3D = null        # 现在挂着的那只
var on := false
var _hud: CanvasLayer = null
var _px: Proxy = null
var _t := 0.0
var _dead_t := 0.0


func setup(manager: Node, lv: Node) -> void:
	mgr = manager
	level = lv
	name = "EliteBar"


func _ready() -> void:
	_px = Proxy.new()
	add_child(_px)
	_hud = BkHud.new()
	_hud.set("_primed", true)      # 这条血条从不出大字题名，别让它一亮就去拆「Lv.29 某某」的字形：一个字五六毫秒，连着卡五六帧（PF-185）
	add_child(_hud)


func _process(dt: float) -> void:
	_t -= dt
	if _t > 0.0:
		return
	_t = TICK
	if mgr == null or not is_instance_valid(mgr):
		return
	var pl := mgr.get("player") as Node3D
	var hot := level != null and is_instance_valid(level) and bool(level.get_meta("boss_hot", false))
	if pl == null or hot or not bool(mgr.get("running")):
		_off()
		return
	var best: Node3D = null
	var row := {}
	var bd := INF
	for b: Dictionary in mgr.get("_bosses"):
		if int(b["state"]) != 1:
			continue
		for k: String in ["node", "node2"]:
			var v: Variant = b.get(k)
			if v == null or not is_instance_valid(v) or not bool((v as Node3D).call("is_alive")):
				continue
			var n := v as Node3D
			var d := n.global_position.distance_to(pl.global_position)
			var fight := bool(n.call("is_hostile")) or float(n.call("hp_ratio")) < 0.999
			var r := (SHOW_FIGHT if fight else SHOW_NEAR) + (HIDE_PAD if on and n == mob else 0.0)
			if d < r and d < bd:
				bd = d
				best = n
				row = b
	if best == null:
		if on and (not is_instance_valid(mob) or not bool(mob.call("is_alive"))):
			_dead_t += TICK
			if _dead_t < DEAD_HOLD:
				return      # 刚倒下：让条掉到底再收
		_off()
		return
	_dead_t = 0.0
	if on and best == mob:
		return
	_off()
	on = true
	mob = best
	mob.set_meta("top_bar", true)
	_px.mob = best
	_px.boss_name = "Lv.%d  %s" % [int(best.get("lv")), str(best.get("display_name"))]
	_px.kind = "野外精英" if bool(row.get("field", false)) else "巢穴首领"
	_hud.call("attach", _px)
	_hud.call("intro")


func _off() -> void:
	if not on:
		return
	on = false
	_dead_t = 0.0
	if mob != null and is_instance_valid(mob):
		mob.remove_meta("top_bar")
	mob = null
	_hud.call("detach", "gone")
