extends "res://scripts/kit_base.gd"
## 上古传承（2026-11-26，通用果实框架；设计 / 接口 _tasks/inherit/DESIGN.md §四 / 五 / 六 / 九）：所有传承技能脚本的公共底子。
## fruit_layer.gd 化龙（用本命传承）时把 player.kit 指到这个脚本的子类（化龙 = scripts/heroes/kit_dragon.gd），结束时还给英雄 kit。
## 这一层只管「框架」的事，招式内容在子类：
##   · 技能表从 def 读（self.def = 传承的 DEF：skills / touch / touch_awake / palette …，fruit_layer 吃之前设好），不再写死
##   · 熟练门控：熟练等级没到的技能（fruit.slot_unlocked(i) = false）按下去 = 拒：灰闪 + 头顶「熟练 LvN 解锁」，不出招、不记缓冲；
##     界面拿 skill_info 的 locked / unlock_lv 画锁、写「LvN」、压暗
##   · 按槽觉醒：英雄觉醒中，只有已觉醒的槽（fruit.slot_awakened(i)，顺序 E → Z → Q → R）换成觉醒版（名字 / 冷却 / 招式 / 按键字）；
##     其余照旧普通版（冷却也照旧记在 cds 上）。R 没觉醒 = 没有终结技，觉醒按时间正常收
##   · 伤害：kit 自己判的伤害全走 _hit_one → 乘 fruit.dmg_k（熟练倍率，PvP 封顶 +30%）；招式表的近身伤害由 air_melee._layer_dk 乘
##   · 转发：不是本传承招式的回调（英雄 M1 的画面标签、换形那一下还在飞的英雄招、苍鸿的蓄力光刀……）原样转给 hero_kit
##   · 终结收尾：finish_all() = end_awaken + _fin_pending（fruit_layer 等觉醒真的收掉再 end("finisher")）
## 子类要写的（都有空的缺省）：_cast(i, aw)、_layer_fx(tag, phase, id, data)、_layer_proj(kind, move_id, t)、_layer_awaken()、_layer_awake_end()、
##   on_fruit_begin()、on_fruit_end()、_tick(dt)；联机画面 static remote_fx / 预热 static warm_nodes 照旧各写各的。
## 故意不写 class_name：用 extends 路径引用。

const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")

var hero_kit: Node = null     # 吃之前的英雄 kit（fruit_layer 设；仍挂在 player 下、仍每帧 tick）
var inh_id := ""              # 哪一枚传承（inherit_defs 的 id）
var def: Dictionary = {}      # 它的 DEF（只读：const 字典）
var _fin_pending := false     # 终结技放完了、等觉醒真的收掉再结束（fruit_layer 看）
var _gen := 0                 # 每次吃 / 结束 +1：延时回调认这个，过期的不再判伤害
var _lock_t := 0.0            # 「熟练 LvN 解锁」的提示节流
var locked_presses := 0       # 自检：按到没解锁的技能几回


func _fr() -> Node:
	return player.fruit if player != null else null


func _fruit_on() -> bool:
	var f := _fr()
	return f != null and bool(f.get("active"))


## 整个人化成终结形态（化龙的神龙降世）的那几秒：技能键一律不接、不记缓冲
func _locked() -> bool:
	var f := _fr()
	return f != null and bool(f.get("full_dragon"))


func _is_layer(id: String) -> bool:
	return player != null and player.air != null and (player.air._layer_moves as Dictionary).has(id)


func _hero_ok() -> bool:
	return hero_kit != null and is_instance_valid(hero_kit)


# ---------- 熟练门控 / 按槽觉醒 ----------

## 2026-12-02 按等级开放只管英雄自己的四招；传承的四招按熟练门控（下面的 slot_locked）
func lv_locked(_i: int) -> bool:
	return false


## 2026-12-17 武器等级的成长（冷却 / 伤害 / 觉醒时长，kit_base.gd）只给拳 / 剑自己的四招：传承有自己的熟练，不吃
func wpn_grow() -> bool:
	return false


## 第 i 个技能熟练够不够（没装 Fruit 节点的老场景当全开）
func slot_locked(i: int) -> bool:
	var f := _fr()
	return f != null and not bool(f.call("slot_unlocked", i))


func unlock_lv(i: int) -> int:
	var f := _fr()
	return int(f.call("unlock_lv", i)) if f != null else 1


## 这一槽现在用不用觉醒版：英雄觉醒中、这一槽已觉醒、而且解锁了
func _aw(i: int) -> bool:
	if not _awake():
		return false
	var f := _fr()
	return f != null and bool(f.call("slot_awakened", i)) and not slot_locked(i)


## 外形（半龙 / 龙魂 / 手上的焰）换不换觉醒配色：觉醒中、至少有一个技能觉醒了
func _look_aw() -> bool:
	if not _awake():
		return false
	var f := _fr()
	return f != null and bool(f.call("any_awakened"))


## 招式表里标了 "aw" 的是觉醒版（画面按它挑配色：觉醒中放的普通招照旧普通配色）
func move_aw(id: String) -> bool:
	return bool(player.air._mv(id).get("aw", false))


## 配色：def.palette 的 base / aw（没有就退回境界色）
func pal_col(aw: bool) -> Color:
	var p: Variant = def.get("palette")
	if p is Dictionary:
		var c: Variant = (p as Dictionary).get("aw" if aw else "base")
		if c is Color:
			return c
	return Realm.line_color(player.realm)


func _col() -> Color:
	return pal_col(_look_aw())


# ---------- 技能表（从 def 读）----------

func _def(i: int) -> Dictionary:
	var sk: Variant = def.get("skills")
	if sk is Array and i >= 0 and i < (sk as Array).size() and (sk as Array)[i] is Dictionary:
		return (sk as Array)[i]
	return {}


func skill_name(i: int) -> String:
	var d := _def(i)
	if _aw(i) and d.has("awake_name"):
		return str(d["awake_name"])
	return str(d.get("name", ""))


func touch_text(i: int) -> String:
	var t: Variant = def.get("touch_awake" if _aw(i) and def.has("touch_awake") else "touch")
	return str((t as Array)[i]) if t is Array and i >= 0 and i < (t as Array).size() else ""


func cd_ratio(i: int) -> float:
	var aw := _aw(i)
	return clampf(_cd_left(i, aw) / maxf(_cd_full(i, aw), 0.01), 0.0, 1.0)


func skill_ready(i: int) -> bool:
	if slot_locked(i) or _locked():
		return false
	return _cd_left(i, _aw(i)) <= 0.0 and player.mp >= float(_def(i).get("mp", 0.0))


## 给界面：在 kit_base 那份上加 dragon / layer（键字换传承色）、aw（这一槽用的是觉醒版）、locked / unlock_lv（画锁、写 LvN）、layer_col
func skill_info(i: int) -> Dictionary:
	var d := _def(i).duplicate()
	var aw := _aw(i)
	d["name"] = skill_name(i)
	d["cd_ratio"] = cd_ratio(i)
	d["ready"] = skill_ready(i)
	d["dragon"] = true
	d["layer"] = true
	d["aw"] = aw
	d["locked"] = slot_locked(i)
	d["unlock_lv"] = unlock_lv(i)
	d["layer_col"] = pal_col(aw)
	if not aw:
		d.erase("awake_name")      # hud 按有没有 awake_name 判「这一格换成觉醒版了」：没觉醒的槽别让它误判
	return d


# ---------- 出招（照 kit_base，觉醒按槽）----------

func _pay(i: int) -> bool:
	if _cd_left(i, _aw(i)) > 0.0 or player.mp < float(_def(i).get("mp", 0.0)):
		_deny()
		return false
	return true


func _commit(i: int, aw: bool) -> void:
	var mp := float(_def(i).get("mp", 0.0))
	if mp > 0.0:
		player.mp = maxf(player.mp - mp, 0.0)
		player.caster.hold_regen()
	if aw:
		cds_aw[i] = _cd_full(i, true)
	else:
		cds[i] = _cd_full(i, false)
	_log(i)
	player.melee.combat_event.emit("air_skill", {"idx": i, "name": skill_name(i), "pos": player.center(), "aw": aw, "layer": true, "id": inh_id})


func press(i: int) -> void:
	if player.dead or player.is_downed() or player.ult.active or _locked():
		return
	if slot_locked(i):
		_deny_locked(i)
		return
	if not _pay(i) or not _air():
		return
	var aw := _aw(i)
	if _cast(i, aw):
		_commit(i, aw)
		_buf_i = -1
	else:
		_buf_i = i
		_buf_t = BUFFER


## 按到没解锁的技能：灰闪 + 闷响 + 头顶一行「熟练 LvN 解锁」（0.7 秒内只冒一次）
func _deny_locked(i: int) -> void:
	locked_presses += 1
	_deny()
	var now := Time.get_ticks_msec() * 0.001
	if now - _lock_t < 0.7:
		return
	_lock_t = now
	_lock_pop("熟练 Lv%d 解锁" % unlock_lv(i))


## 头顶冒一行灰字（和 raid_manager._float_text 一套字号 / 描边：字形缓存共用）
func _lock_pop(text: String) -> void:
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return
	var l := Label3D.new()
	l.text = text
	l.font = Vfx.font
	l.font_size = 46
	l.pixel_size = 0.0075
	l.outline_size = 12
	l.modulate = Color(0.86, 0.88, 0.92)
	l.outline_modulate = Color(0.06, 0.06, 0.08, 0.9)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.render_priority = 2
	Vfx.root.add_child(l)
	# 头顶偏右（正上方有龙魂 / 招名飘字），按下去那一下左右一抖（「放不出来」的手感），再慢慢往上淡掉
	var side := Vector3.RIGHT
	if player.cam != null and player.cam.has_method("view_basis"):
		side = (player.cam.call("view_basis") as Basis).x
	var p0 := player.center() + Vector3.UP * 1.05 + side * 1.3
	l.global_position = p0
	l.scale = Vector3.ONE * 0.6
	var tw := l.create_tween()
	tw.tween_property(l, "scale", Vector3.ONE * 1.15, 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for k in 4:
		tw.tween_property(l, "global_position", p0 + side * (0.09 if k % 2 == 0 else -0.09) * (1.0 - 0.22 * float(k)), 0.035)
	tw.tween_property(l, "global_position", p0, 0.035)
	var tw2 := l.create_tween()
	tw2.set_parallel(true)
	tw2.tween_property(l, "global_position:y", p0.y + 0.7, 0.8).set_delay(0.35)
	tw2.tween_property(l, "modulate:a", 0.0, 0.35).set_delay(0.8)
	tw2.tween_property(l, "outline_modulate:a", 0.0, 0.35).set_delay(0.8)
	tw2.chain().tween_callback(l.queue_free)


func tick(dt: float) -> void:
	for i in 4:
		cds[i] = maxf(cds[i] - dt, 0.0)
		cds_aw[i] = maxf(cds_aw[i] - dt, 0.0)
	if _buf_i >= 0:
		_buf_t -= dt
		var aw := _aw(_buf_i)
		if _buf_t <= 0.0 or player.dead or player.is_downed() or _locked() or slot_locked(_buf_i):
			_buf_i = -1
			_deny()
		elif player.st == Player.St.AIR and _cd_left(_buf_i, aw) <= 0.0 and _cast(_buf_i, aw):
			_commit(_buf_i, aw)
			_buf_i = -1
	_tick(dt)


## 伤害：熟练倍率（PvP 加成封顶）乘在每一下上。kit 里所有判定（hit_area / hit_line / 子类直接调的）都走这里
func _hit_one(e: Node3D, info: Dictionary) -> int:
	info["inh"] = true      # 2026-12-03 传承打的：对方被打飞砸地 / 撞墙只算 air_melee.CRASH_INH（联机走命中包的 inh）
	var f := _fr()
	if f == null:
		return super._hit_one(e, info)
	# 擂台的 AI 陪练顶替真人对手（arena_duel 给它挂 inh_pvp_cap）：熟练加成也按斗法封顶
	var k := float(f.call("dmg_k", bool(player.air._pvp(e)) or (is_instance_valid(e) and e.has_meta("inh_pvp_cap"))))
	if absf(k - 1.0) < 1e-4:
		return super._hit_one(e, info)
	var one := info.duplicate()
	one["dmg"] = float(one.get("dmg", 0.0)) * k
	return super._hit_one(e, one)


# ---------- 终结收尾 ----------

## 终结技放完：觉醒和传承一起结束（fruit_layer 等觉醒真的收掉 —— air.tick 走过「觉醒 → 平时」、on_awake_end 发过 —— 再 end("finisher")）
func finish_all() -> void:
	player.air.end_awaken()
	_fin_pending = true


# ---------- 转发给英雄 kit（不是本传承招式的那些回调）----------

func on_move_fx(tag: String, phase: String, id: String, data: Dictionary) -> void:
	if not _is_layer(id):
		if _hero_ok() and hero_kit.has_method("on_move_fx"):
			hero_kit.call("on_move_fx", tag, phase, id, data)
		return
	_layer_fx(tag, phase, id, data)


func on_proj(kind: String, move_id: String, t: Node3D) -> void:
	if not _is_layer(move_id):
		if _hero_ok() and hero_kit.has_method("on_proj"):
			hero_kit.call("on_proj", kind, move_id, t)
		return
	_layer_proj(kind, move_id, t)


func on_charge_release(k: float, kind: String) -> bool:
	if _hero_ok() and hero_kit.has_method("on_charge_release"):
		return bool(hero_kit.call("on_charge_release", k, kind))
	return false


func on_parried(src: Node3D) -> void:
	if _hero_ok() and hero_kit.has_method("on_parried"):
		hero_kit.call("on_parried", src)


## 传承中觉醒：已觉醒的槽冷却清零（kit_base）、转给英雄 kit（它的世界里的账照记），再交给子类换外形
func on_awaken() -> void:
	super.on_awaken()
	if _hero_ok() and hero_kit.has_method("on_awaken"):
		hero_kit.call("on_awaken")
	_layer_awaken()


func on_awake_end() -> void:
	if _hero_ok() and hero_kit.has_method("on_awake_end"):
		hero_kit.call("on_awake_end")
	_layer_awake_end()


## 2026-11-30 化龙三期 §五（工作者 G）：英雄觉醒中用传承 —— fruit_layer.eat 在 on_fruit_begin 之后调：直接进传承的觉醒状态。
## 同 on_awaken，但不再转给英雄 kit（它觉醒的那一下早就收到过 on_awaken；觉醒结束照旧经 on_awake_end 转过去）。
## awake_join：fruit_layer 在 on_fruit_begin 之前设好（子类的变身演出按它换：化龙 = 不缩成龙魂、直接接驭龙）
var awake_join := false


func on_awake_join() -> void:
	super.on_awaken()
	_layer_awaken()


# ---------- 子类覆盖 ----------

func _layer_fx(_tag: String, _phase: String, _id: String, _data: Dictionary) -> void:
	pass


func _layer_proj(_kind: String, _move_id: String, _t: Node3D) -> void:
	pass


func _layer_awaken() -> void:
	pass


func _layer_awake_end() -> void:
	pass


# ---------- 3C 小工具（2026-12-02 凡阶批量；接口说明 .claude/skills/inherit-forge/references/framework.md 第十一节）----------
# 子类可选写的 3C 钩子（都不写 = 和原来一样）：
#   drive_move(dt, want) -> Variant   player._air / _ground：返回 Vector3 = 这一帧的速度（接管移动），null = 照常
#   jump_press() -> bool              按跳的那一下：true = 归我
#   blink_press() -> bool             闪现：true = 我自己做了（次数 player.dash_n / 冷却 player._blink_cd 自己扣）
#   cam_req() -> Dictionary           软镜头请求（camera_rig.REQ_ZERO 那几个键 + focus / follow / rate）
#   btn_text(id) / btn_act(id) -> String   触屏 攻 / 御 / 闪 / 飞 换字 / 换动作（id = attack / guard / dash / move）
#   net_bits() 带 STEALTH_FLAG = 隐身（远端淡没、自动索敌 / 锁定 / 小地图跳过）；带 FORM_FLAG = 形态（远端 look.set_form）

const FORM_FLAG := 1 << 17      # = remote_player.FORM_BIT（佛掌 / 熔岩那几枚自己也定义了 FORM_BIT，这里换个名字免得撞父类常量）
const STEALTH_FLAG := 1 << 18   # = remote_player.STEALTH_BIT


## 摇杆原始输入（键盘 WASD / 触屏左半屏摇杆都走这几个动作）：x 右为正、y 往后为正（同 Input.get_vector）
func stick() -> Vector2:
	return Input.get_vector("move_left", "move_right", "move_forward", "move_back")


## 摇杆换成世界方向（长度 0~1）：flat = 只按镜头偏航（地面 / 贴地载具）；false = 同空战（带镜头俯仰）
func stick_dir(flat := true) -> Vector3:
	var iv := stick()
	var b: Basis = Basis(Vector3.UP, player.cam.yaw) if flat else (player.call("_fly_basis") as Basis)
	return (b * Vector3(iv.x, 0.0, iv.y)).limit_length(1.0)


## drive_move 接管空战移动时框架不自动落地：贴着地面 / 平台顶面了就落地（force = 不管贴没贴都转地面状态）。返回落没落
func land_now(force := false) -> bool:
	if player.st != Player.St.AIR:
		return false
	if not force and not bool(player.call("_touching_floor")):
		return false
	player.call("_land")
	return true


## 整棵节点半透明（a = 1 原样、0 看不见）：GeometryInstance3D.transparency。隐身时给自己的身体用（player.visual），出来记得还原 1.0
static func ghost_alpha(root: Node, a: float) -> void:
	if root is GeometryInstance3D:
		(root as GeometryInstance3D).transparency = clampf(1.0 - a, 0.0, 1.0)
	for c in root.get_children():
		ghost_alpha(c, a)


# ---------- 换 M1（2026-12-02 灵阶批量；接口说明 framework.md 第十二节）----------
# 子类可选写的（都不写 = M1 还是英雄的，和原来一模一样）：
#   m1_chain() -> Array      招式 id（def.moves 里的）：顶替英雄的 M1 连段；觉醒 / 状态不同就返回另一张；返回 [] = 用英雄的
#   m1_press() -> bool       按下「攻」：true = 我自己做了（喷火 / 射击……，不出连段、不缓冲、按住不转蓄力）；false = 照常
#   m1_release()             松开「攻」
#   on_charge_release(k, kind) -> bool   长按蓄力松手（本类缺省转给英雄 kit；子类覆盖 = 换掉蓄力重击）
# 没换 M1 的传承想知道英雄的 M1 打中了谁：连 player.melee.combat_event，"air_hit" 的 info 里有 t（目标）/ id（招式）/ dmg / layer（false = 英雄的招）

## 「攻」这会儿是不是按着（键盘 / 触屏都走 attack 动作；按住喷火、蓄射这类自己轮询）
func m1_held() -> bool:
	return Input.is_action_pressed("attack")


## 2026-12-07 攻键摇杆（触屏）：按住「攻」的那根手指从按下处拖了多少（长度 0~1，x 右为正、y 往下为正，同 stick()）；没在拖 / 桌面 = ZERO。
## touch_controls 每帧写进 player 的 meta ATK_STICK_META。想让玩家拖攻键调方向的 kit 再写 atk_stick_on() -> bool（true 时触屏在攻键外画轮盘 + 小圆钮）
const ATK_STICK_META := "atk_stick"
func atk_stick() -> Vector2:
	if player == null or not is_instance_valid(player):
		return Vector2.ZERO
	return player.get_meta(ATK_STICK_META, Vector2.ZERO)


## 吃下去那一下（fruit_layer.eat 设好 def / hero_kit / 冷却之后调）
func on_fruit_begin() -> void:
	_gen += 1
	_fin_pending = false


## 散去（fruit_layer.end 调，player.kit 还回去之前）
func on_fruit_end() -> void:
	_gen += 1
