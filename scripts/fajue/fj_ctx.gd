extends RefCounted
## 法诀 · 世界适配：飞行物 / 画面不直接碰主角和关卡，都问这一个对象 —— 同一套法术代码能跑在三处：
##   本机主角（for_player）：真结算、真镜头、真灵力；
##   试诀台（for_stage）：法诀界面里那座台子上循环预演，目标只有台上的木人，镜头 / 飘字归台子自己；
##   别人放的（for_ghost）：只画不结算。
## 故意不写 class_name。

const Proj := preload("res://scripts/spell_projectile.gd")
const DmgPop := preload("res://scripts/dmg_pop.gd")
const Combat := preload("res://scripts/combat.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const Sfx := preload("res://scripts/sfx.gd")
const CS := preload("res://scripts/combat_stats.gd")

var player: Player           # 本机主角（试诀台上用它的境界算伤害底数；ghost 时为 null）
var who: Node3D              # 放法术的人：主角 / 台上的小人（ghost 时为 null）
var ghost := false
var stage: Node3D            # 试诀台（非空 = 预演）
var quiet := false           # 不出声（远端画面）
var anchor := Vector3.ZERO   # ghost：出手的人大概在哪
var rules: RefCounted        # 规则引擎（fj_rules.gd）：飞行物有事告诉它（回旋接住了）
var last_proj: WeakRef       # 上一道放出去的法术（牵丝要和它连）
## 阵营（法术对撞只撞不同阵营的）：0 = 本机主角和队友，1 = 敌方（AI 陪练 / 敌对真人那边飞来的画面），−1 = 不参与（试诀台）
var team := 0
## AI 修士（air_foe）放的：foe = 它；打的是本机主角（经 foe._hit_player 走主角的受击结算）。player 仍是本机主角（借它查地面 / 墙）
var foe: Node3D


static func for_player(p: Player) -> RefCounted:
	var c: RefCounted = (load("res://scripts/fajue/fj_ctx.gd") as GDScript).new()
	c.set("player", p)
	c.set("who", p)
	return c


static func for_stage(st: Node3D, p: Player, doll: Node3D) -> RefCounted:
	var c: RefCounted = (load("res://scripts/fajue/fj_ctx.gd") as GDScript).new()
	c.set("player", p)
	c.set("who", doll)
	c.set("stage", st)
	c.set("team", -1)
	return c


static func for_foe(f: Node3D, p: Player) -> RefCounted:
	var c: RefCounted = (load("res://scripts/fajue/fj_ctx.gd") as GDScript).new()
	c.set("foe", f)
	c.set("who", f)
	c.set("player", p)
	c.set("team", 1)
	return c


static func for_ghost(at: Vector3, team_id := 1) -> RefCounted:
	var c: RefCounted = (load("res://scripts/fajue/fj_ctx.gd") as GDScript).new()
	c.set("ghost", true)
	c.set("anchor", at)
	c.set("team", team_id)
	return c


func ok() -> bool:
	return HeroFx.ok()


func lite() -> bool:
	return Vfx.lite


func live() -> bool:
	return who != null and is_instance_valid(who)


## 放法术的人的胸口
func center() -> Vector3:
	if not live():
		return anchor
	if stage != null:
		return who.global_position + Vector3(0.0, 0.95, 0.0)
	if foe != null:
		return foe.call("center")
	return (who as Player).center()


func tree() -> SceneTree:
	return Vfx.root.get_tree()


## 这一下打得到谁
func targets() -> Array:
	if stage != null and is_instance_valid(stage):
		return stage.call("targets")
	var out: Array = []
	if not ok():
		return out
	if foe != null:
		if player != null and is_instance_valid(player) and not player.dead:
			out.append(player)
		return out
	for e: Node3D in Proj.targets(tree()):
		out.append(e)
	if ghost:
		# 别人放的：本机主角也算（只是画面上撞到他身上）
		for n: Node in tree().get_nodes_in_group("player"):
			if n is Node3D:
				out.append(n)
	return out


func aim_of(e: Node3D) -> Vector3:
	if e is Player:
		return (e as Player).center()
	return Proj.aim_of(e)


func body_r(e: Node3D) -> float:
	return Proj.body_r(e)


func alive(e: Variant) -> bool:
	if not is_instance_valid(e):
		return false
	if e is Player:
		return not (e as Player).dead
	return Proj.alive(e)


## 脚下地面多高（和 HeroFx.floor_y 同一个口径：关卡没给地形函数 = 平地 0）
func floor_y(p: Vector3) -> float:
	if stage != null and is_instance_valid(stage):
		return float(stage.call("floor_y", p))
	var pl := _any_player()
	if pl == null:
		return -1e6
	return HeroFx.floor_y(pl, p)


## 从 a 到 b 有没有墙（新图没有物理碰撞体，问 player.solid_hit）：没有 = Vector3.INF
func wall(a: Vector3, b: Vector3) -> Vector3:
	if stage != null:
		return Vector3.INF
	var pl := _any_player()
	if pl == null:
		return Vector3.INF
	return pl.solid_hit(a, b, 0.5)


func _any_player() -> Player:
	if player != null and is_instance_valid(player):
		return player
	if not ok():
		return null
	return tree().get_first_node_in_group("player") as Player


## 一个招式单位折多少原始伤害
func base() -> float:
	if foe != null:
		return CS.ARENA_UNIT      # AI 打主角：一个招式单位 = 气血条上 2.4 点（和擂台的口径一样；foe._hit_player 再乘它的 dmg_mul）
	if ghost or player == null or not is_instance_valid(player):
		return 0.0
	return float(player.air.call("_base"))


## 结算一下。返回 0 命中 / 1 格挡 / 2 弹开 / −1 无效；ghost 一律当命中（只为了让画面停在人身上）
func hit(e: Node3D, info: Dictionary) -> int:
	if ghost:
		return 0
	if not info.has("stun"):
		info["stun"] = 0.3
	if not info.has("kb"):
		info["kb"] = 3.0
	if not info.has("heavy"):
		info["heavy"] = false
	if not info.has("launch"):
		info["launch"] = ""
	info["ranged"] = true
	var res := 0
	if foe != null:
		if not (e is Player) or not is_instance_valid(foe):
			return -1
		return int(foe.call("_hit_player", info))
	# 这一下本身带元素（落雷 = 紫、碎冰 = 冰蓝）：飘字直接用那个颜色；别的按目标身上的状态上色（DmgPop.tint_at）
	var el := str(info.get("elem", ""))
	if el != "":
		var ep: Array = (load("res://scripts/fajue/fj_elem.gd") as GDScript).call("pal", el)
		DmgPop.push_tint(ep[0], ep[1])
	if e.has_method("air_hit"):
		res = int(e.call("air_hit", player, info))
	else:
		res = Proj.hurt(player, e, float(info.get("dmg", 0.0)), info["dir"] as Vector3, info.get("col", Color.WHITE) as Color, bool(info["heavy"]))
	if el != "":
		DmgPop.pop_tint()
	if stage != null and is_instance_valid(stage):
		stage.call("on_hit", e, info, res)
	elif res == 0 and player != null and is_instance_valid(player) and player.st == Player.St.AIR:
		player.air.call("_add_combo", float(info.get("dmg", 0.0)))
	return res


# ---------- 手感（镜头 / 顿帧 / 声音）----------

func trauma(v: float) -> void:
	if foe != null or ghost:
		return
	if stage != null and is_instance_valid(stage):
		stage.call("add_trauma", v)
	elif player != null and is_instance_valid(player) and is_instance_valid(player.cam):
		player.cam.add_trauma(v)


func punch(deg: float) -> void:
	if foe != null or ghost or stage != null:
		return
	if player != null and is_instance_valid(player) and is_instance_valid(player.cam):
		player.cam.fov_punch(deg)


func hitstop(sec: float) -> void:
	if foe != null or ghost or stage != null:
		return
	Combat.hitstop(sec, 0.05)


func warp(pos: Vector3, k: float) -> void:
	if foe != null or ghost or stage != null:
		return
	if player != null and is_instance_valid(player):
		player.air.call("_warp", pos, k)


func sfx(name: String, vol := 0.0, pitch := 1.0) -> void:
	if quiet:
		return
	Sfx.play(name, vol - (4.0 if ghost else 0.0), pitch)


## 落地砸坑（只有本机主角放的才真动场景；台子上 / 别人放的只有画面）
func blast(pos: Vector3, radius: float, power: float) -> void:
	if foe != null or ghost or stage != null or player == null or not is_instance_valid(player):
		return
	if ResourceLoader.exists("res://scripts/destruct.gd"):
		var d := load("res://scripts/destruct.gd") as GDScript
		if d != null and d.has_method("blast"):
			d.call("blast", pos, radius, power, Vector3.ZERO, {"depth_k": 0.35})
			return
	Vfx.quake(pos, radius)


## 返还灵力（回旋接住）
func refund(mp: float) -> void:
	if foe != null or ghost or stage != null or player == null or not is_instance_valid(player):
		return
	player.mp = minf(player.mp + mp, player.mp_max())


## 飞行物报个信（"caught" = 回旋接住了）
func note(what: String) -> void:
	if rules != null and rules.has_method(what):
		rules.call(what)


## 移形：把放法术的人闪到法术结束的地方（落点前一步）。隔着墙不过去；试诀台上 / 别人放的只有一道残痕
func blink_to(at: Vector3, dir: Vector3) -> void:
	if ghost or not live() or not ok():
		return
	var from := center()
	var d := Vector3(dir.x, 0.0, dir.z)
	d = d.normalized() if d.length_squared() > 1e-4 else Vector3.FORWARD
	var dest := at - d * 1.6
	var col := Color(0.8, 0.72, 1.0)
	if stage != null or player == null or not is_instance_valid(player) or player != who:
		Vfx.warp_line(from, dest, col)
		return
	if player.dead or player.is_downed() or from.distance_to(dest) < 2.0:
		return
	var gy := floor_y(dest)
	if player.st == Player.St.GROUND:
		if gy < -1e5:
			return
		dest.y = gy + 0.05
	else:
		dest.y = maxf(dest.y - 0.95, gy + 0.3)
	if wall(from, dest + Vector3(0.0, 0.95, 0.0)) != Vector3.INF:
		return
	Vfx.vanish(from, col)
	Vfx.warp_line(from, dest + Vector3(0.0, 0.95, 0.0), col)
	player.global_position = dest
	player.velocity = Vector3.ZERO
	Vfx.reappear(dest + Vector3(0.0, 0.95, 0.0), col)
	Sfx.play("warp", -6.0, 1.15)
