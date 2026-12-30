extends Node3D
## 按住「攻」蓄力时脚下升起来的气旋（2026-12-28 用户给的三套，本体在 fx/confluence）：
##   拳 = 金色烬潮，剑 = 青绿灵涡，觉醒的剑 = 赤红灵涡（剑尖的血瞳照旧，由 cg_yin.gd 画）。
## 三级跟着真正的蓄力走：按上起一级，蓄到一半（破防线）二级，蓄满三级，之后一直转到松手。连段里按住转进来的从三成半接着长。
## 松手收束，被打断或换武器立刻收掉。谁在蓄、蓄了几成由调用方每帧喂进来（step）：
## 单机是两把武器的技能脚本，联机房间是 main.gd。只画，不碰蓄力时长、伤害和判定。故意不写 class_name。

const Spiral := preload("res://fx/confluence/SpiralCharge.tscn")
const Ember := preload("res://fx/confluence/EmberCharge.tscn")
const HeroFx := preload("res://scripts/hero_fx.gd")

enum Kind { FIST, SWORD, SWORD_AW }

## 蓄满要多久、破防线在几成：和 air_melee.gd 的 CHARGE_FULL、CHARGE_BRK 是一对
const FULL := 0.7
const BREAK := 0.5
const LOST := 0.3             # 这么久没人来喂：技能脚本已经换掉了，自己收
const NEAR := 0.6             # 脚离地这么近才画贴地的光
## 手机不画的层：大片半透明，叠起来最费
const LITE_OFF := ["Scatter", "HeatWave", "Updraft", "Veils"]

var kind := Kind.FIST
var _fx: Node3D
var _who: Node3D
var _beat := 0.0
var _want := 0.0              # 蓄力走到哪了（秒），气旋不许跑到它前面


## 每帧喂一次。cur = 上一帧拿到的那个（没有就是 null），返回这一帧还在用的。
## on = 正在蓄，k = 蓄了几成，broke = 没在蓄是因为被打断（而不是松手）
static func step(cur: Node3D, player: Node3D, want: int, on: bool, k: float, broke: bool) -> Node3D:
	if not is_instance_valid(cur):
		cur = null
	if not on:
		if cur != null:
			cur.call("_stop" if broke else "_release")
		return null
	if cur == null:
		if not HeroFx.ok() or Vfx.mute >= 1:
			return null
		cur = _borrow(want)
		cur.call("_start", player)
	cur.call("_feed", k)
	return cur


## 单机：没在蓄是不是因为被打断（挨打、倒下、被抓、闪走），而不是松手打出去了
static func lost(st: int, a: Dictionary) -> bool:
	return st == a.HURT or st == a.BLOWN or st == a.GRABBED or st == a.DEAD or st == a.DOWN or st == a.DASH or st == a.PARRY


## 联机：换图、离席时当场收掉
static func drop(cur: Node3D) -> void:
	if is_instance_valid(cur):
		cur.call("_stop")


## 三种各留一个，来回用。节点跟着 Vfx.root 走，换图重建
static func _borrow(want: int) -> Node3D:
	var key := "ws_charge_%d" % want
	var old: Variant = Vfx.root.get_meta(key) if Vfx.root.has_meta(key) else null
	if is_instance_valid(old):
		return old
	var n: Node3D = (load("res://scripts/weapon_skin/charge_fx.gd") as GDScript).new()
	n.set("kind", want)
	n.name = "ChargeFx%d" % want
	Vfx.root.add_child(n)
	Vfx.root.set_meta(key, n)
	return n


func _ready() -> void:
	top_level = true
	_fx = (Ember if kind == Kind.FIST else Spiral).instantiate()
	_fx.set("auto_play", false)
	_fx.set("first_seconds", FULL * BREAK)
	_fx.set("second_seconds", FULL * (1.0 - BREAK))
	_fx.set("radius_scale", 1.12)      # 主角头大，收得太紧会全藏在身子后面
	_fx.set("height_scale", 0.95)
	_fx.set("energy", 1.0 if kind == Kind.FIST else 1.35)
	_fx.set("local_light", Vfx.lights and not Vfx.lite)
	add_child(_fx)
	if kind == Kind.SWORD_AW:
		_fx.call("set_red")
	_trim(_fx)
	# 自己掐时间：气旋的钟跟着蓄力走，不各走各的
	_fx.set_process(false)
	set_process(false)


## 手机档拿掉不画的层。预热的样本也走这里，不然白编几个手机用不到的着色器
static func _trim(fx: Node) -> void:
	if not Vfx.lite:
		return
	fx.set("show_motes", false)
	for c: Node in (fx.get("_layers") as Node).get_children():
		if String(c.name) in LITE_OFF:
			c.queue_free()


func _start(player: Node3D) -> void:
	_who = player
	_want = 0.0
	_fx.call("start_charge")
	_fx.set_process(false)
	_follow()
	set_process(true)


func _feed(k: float) -> void:
	_beat = 0.0
	# 连段里转进来的、房间回执说已经蓄了更多的：补到那一刻
	_want = minf(k, 1.0) * FULL
	var behind := _want - float(_fx.get("age"))
	if behind > 0.03:
		_fx.call("advance", behind)


func _release() -> void:
	_who = null
	_fx.call("release")


func _stop() -> void:
	_who = null
	_fx.call("stop")
	set_process(false)


func _follow() -> void:
	if not is_instance_valid(_who) or not _who.is_inside_tree():
		return
	global_position = _who.global_position
	var low := _who.global_position.y - HeroFx.floor_y(_who, _who.global_position) < NEAR
	if bool(_fx.get("show_ground")) != low:
		_fx.set("show_ground", low)


func _process(dt: float) -> void:
	if _who != null:
		_beat += dt
		if _beat > LOST or not is_instance_valid(_who):
			_stop()
			return
		_follow()
		# 掉帧时蓄力没走那么多，气旋也只走到蓄力那里；蓄满以后自己转
		if _want < FULL:
			dt = clampf(_want + 0.02 - float(_fx.get("age")), 0.0, dt)
	_fx.call("advance", dt)
	if not bool(_fx.get("playing")):
		set_process(false)


func showing() -> bool:
	return is_processing()


## 三种各建好一个放着；样本交给入场预热画一遍
static func warm_nodes(kinds: Array = [Kind.SWORD, Kind.SWORD_AW]) -> Array:
	var out: Array = []
	if not HeroFx.ok():
		return out
	for k: int in kinds:
		_borrow(k)
	var one := (Ember if kinds.has(Kind.FIST) else Spiral).instantiate() as Node3D
	one.set("auto_play", false)
	one.ready.connect(func() -> void:
		_trim(one)
		one.call("start_charge", 3)
		one.call("advance", 0.4)
		one.set_process(false)
		(one.get("_finish") as Node3D).visible = true)
	out.append(one)
	return out
