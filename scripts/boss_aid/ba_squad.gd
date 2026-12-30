extends "res://scripts/brawl/brawl_director.gd"
## Boss 助战（BA-01，2026-12-15）：一支来帮忙的队伍（电脑 12 人、手机 / 网页 10 人）。由 ba_aid.gd 建，一场 Boss 战一支。
## · 进场：从 240~330 米外、40~90 米高、各个方向一个接一个飞来，Boss 登场演出放完时陆续到齐；每人的传承都不一样（也不和主角重）；
## · 打 Boss：走 spec.hit，按 Boss 总血算 —— 全队光靠自己打死一只要约 AID_TTK 秒（Boss 露破绽时快一半），不抢主角的输出；
## · 挨打：Boss 的预警圈（ba_threat）到点时还站在里面的就挨；剑冢的弹幕按格子抽样；
## · 仇恨：隔一阵 Boss 会盯上某个 AI 几秒（spec.taunt），主角快倒了会有人上来顶；
## · 打完：赢了欢呼一下再飞走；脱战就撤。
## 联机：spec.auth() 为真的那台机器算（和 Boss 的权威同一台），别人那边放镜像。消息（net.send_ext）：
##   baq [key] 要名单 · bar [key, 名单] · bas [key, 字节] 状态每秒 10 次 · bac [key, 序号, 片段 id, 招名, 位置, 朝向, 目标序号] 出招 ·
##   bat [key, 序号, 字] 说话 · ba_tr [剩几秒] 我在休战
## spec 见 ba_aid.gd 头上的表。故意不写 class_name。

const AidFighter := preload("res://scripts/boss_aid/ba_fighter.gd")
const Threat := preload("res://scripts/boss_aid/ba_threat.gd")
const Truce := preload("res://scripts/boss_aid/ba_truce.gd")
const UiStyle := preload("res://scripts/ui_style.gd")

static var _lean: bool = OS.has_feature("web") or OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--web-tier")

const N_PC := Vector2i(10, 13)      # 来几个：每场在这里头掷（负责人定的下限 10；别每次都是整 12 个）
const N_MOBILE := Vector2i(10, 10)
## NET-01（2026-12-30）：联机和手机上十个助战合用 KINDS 枚传承。原来十枚各不相同，手机要在预警那一分钟里现编十来套
## 招式脚本，停二十多次。按「哪只首领、哪一天」掷，每台机器掷出来都一样，天天换一批；单机电脑照旧十枚不重样。
const KINDS := 5
const AID_TTK := 240.0           # 全队不靠主角打死一只 Boss 要多少秒
const POOL_SECS := 6.0           # 输出额度最多攒几秒
const UNIT := 1.0 / 2100.0       # 一个招式单位打掉 Boss 总血的几分之几（额度够的时候）
const SEND_HZ := 10.0
const POSES := ["f_idle", "f_rush", "f_blown", "f_hurt", "f_hurt2", "f_rest"]
## 网名：看着像同服的真人玩家
const NAMES := ["橘子味汽水", "阿泽zz", "今晚不加班", "打不过就跑", "北巷听风", "小熊软糖", "llll77", "摸鱼大队长", "Echo丶", "三分糖",
		"老王不姓王", "我真没挂", "凌晨四点半", "柚子茶", "星野", "咸鱼翻身中", "Kaze", "一拳一个小Boss", "雾岛", "番茄炒蛋", "别抢我怪",
		"浅夏", "阿狸不吃鱼", "夜航船", "Momo酱", "只会平A", "猫薄荷", "山今", "奶盖乌龙", "赶作业中", "南风知意", "快乐小狗", "Rin07", "吃我一剑", "隔壁阿强"]
const LINES := {
	"come": ["带我一个", "开打开打", "这Boss好大", "蹭一个", "人挺多啊"],      # 别说「我到了」「集合」：没人叫他们来
	"fin": ["看我大招！", "吃我一招！", "全交了！", "接我这个！"],
	"awaken": ["觉醒了，跟我上！", "开了开了", "爆发！"],
	"close": ["好险…", "差一点", "红圈快躲！", "这都能躲？"],
	"hurt": ["好痛！", "我残了", "奶我一口", "这伤害…"],
	"rest": ["残了先撤", "回口血，马上来", "帮我顶一下"],
	"back": ["满血回来了", "继续继续", "我又行了"],
	"again": ["我回来了", "刚刚大意了", "再来！"],
	"open": ["破绽！全力输出！", "快快快，集火！", "它倒了，上！"],
	"taunt": ["它盯上我了！", "我来拉住它", "别打我啊！"],
	"cover": ["你先撤，我顶着！", "往后退，我来！"],
	"win": ["漂亮！", "打赢了！", "GG", "辛苦辛苦", "太强了兄弟", "溜了溜了", "爆了啥"]}

var spec := {}
var key := ""
var puppet := false
var ended := false
var won := false
var ready_all := false
var spawned := 0
var dealt := 0.0                 # 全队打掉的比例（自检看）
var boss_hits := 0               # 挨了 Boss 几下
var net: Node = null

var _t := 0.0
var _tick := 0
var _pool := 0.0
var _targets: Array = []
var _tg_t := 0.0
var _vel := {}                   # 部位的 instance id → [位置, 速度]
var _open := false
var _open_was := false
var _arrive_at: Array = []       # 每个人几时出发
var _roster: Array = []
var _building := false
var _taunt_t := 12.0
var _taunter: Node3D = null
var _send_t := 0.0
var _req_t := 0.0
var _auth_was := false
var _says: Array = []            # [Label3D, 谁, 剩几秒]
var _say_cd := 0.0
var _end_t := 0.0
var _bul_i := 0
var _acc_hit := {}
var _acc_t := 0.0
var _tr_on := false
var _tr_t := 0.0


func begin(s: Dictionary) -> void:
	spec = s
	key = str(s["key"])
	level = null                    # 基类把 level 当「万仙乱斗」的关卡用（dormant / hold），这里不给
	player = s["player"]
	cam = s["cam"]
	mobile = bool(s.get("mobile", false))
	_rng.randomize()
	if mobile:
		_lod_far = [14.0, 32.0, 70.0]
		_lod_every = [1, 2, 3, 6]
		_fx_cap = 4
		_fx_far = 90.0
		_fx_live_cap_m = 220
	else:
		hq = true
		_lod_far = [32.0, 80.0, 200.0]
		_lod_every = [1, 2, 3, 4]
		_fx_cap = 14                # 给 Boss 的预警留清楚：全队特效一帧最多起这么多
		_fx_far = 260.0
		_fx_live_cap = 700
	_streak_mesh = QuadMesh.new()
	_streak_mesh.size = Vector2.ONE
	for i in 4:
		var lb := Label3D.new()
		lb.font = (load("res://scripts/vivid/vk.gd") as GDScript).call("body")
		lb.font_size = 40
		lb.pixel_size = 0.0058
		lb.outline_size = 14
		lb.outline_modulate = Color("161a26")
		lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lb.no_depth_test = true
		lb.visible = false
		add_child(lb)
		_says.append([lb, null, 0.0])
	puppet = not _auth()
	_auth_was = not puppet
	net = spec.get("net")
	if net != null and is_instance_valid(net) and net.has_signal("ext_msg"):
		net.connect("ext_msg", _on_msg)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--aid-probe"):
			var p: Node = (load("res://scripts/boss_aid/ba_probe.gd") as GDScript).new()
			p.set("squad", self)
			add_child(p)
			break
	if count() <= 0:
		return                      # 只管休战，不来人
	Threat.start()
	ResourceLoader.load_threaded_request(CLIPS)
	_build()


func _exit_tree() -> void:
	if _taunter != null:
		_release_taunt()
	_truce(false)
	if not ended:
		Threat.stop()


## 我在不在这场 Boss 战里 → 玩家之间休战（ba_truce）；变了 / 每 2 秒告诉别人一次
func _truce(on: bool) -> void:
	if on:
		Truce.hold(key)
	elif _tr_on:
		Truce.release(key)
	if on != _tr_on or (on and _tr_t <= 0.0):
		_tr_t = 2.0
		_send("ba_tr", [Truce.left()])
	_tr_on = on


## 这场打得怎么样了：1 还在打 · 2 赢了 · 0 没了（脱战 / 倒下 / 关卡没了）
func _host_state() -> int:
	var c: Callable = spec["state"]
	return int(c.call()) if c.is_valid() else 0


func _auth() -> bool:
	var c: Callable = spec.get("auth", Callable())
	return bool(c.call()) if c.is_valid() else true


func _online() -> bool:
	return net != null and is_instance_valid(net) and bool(net.get("active")) and (net.get("players") as Dictionary).size() > 1


func _send(tag: String, data: Array, reliable := true, to_id := 0) -> void:
	if _online():
		net.call("send_ext", tag, data, reliable, to_id)


# ====================================================================
# 建人
# ====================================================================

var _n := -1

func count() -> int:
	if _n < 0:
		var r := N_MOBILE if mobile else N_PC
		_n = int(spec.get("n", _rng.randi_range(r.x, r.y)))
	return _n


func _build() -> void:
	_building = true
	while ResourceLoader.load_threaded_get_status(CLIPS) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	_load_clips()
	if puppet:
		_building = false
		_send("baq", [key])
		return
	_roll_roster()
	await _make_all()


static func order_of(boss: String, ids: Array) -> Array:
	var out := ids.duplicate()
	out.sort()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s|%d" % [boss, int(Time.get_unix_time_from_system() / 86400.0)])
	for i in range(out.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t: Variant = out[i]
		out[i] = out[j]
		out[j] = t
	return out


## 掷名单：[名字, 传承, 段位, 等级, 英雄, 皮肤, 打法]。传承不重样（主角绑定的那枚也让开）
func _roll_roster() -> void:
	_roster.clear()
	var bag: Array = lib_ids.duplicate()
	bag.shuffle()
	var few := str(spec.get("few", ""))
	if few != "":
		bag = order_of(few, lib_ids)      # 手机 / 网页已经照着这个顺序读好了
	var mine := str((load("res://scripts/inherit/inherit_store.gd") as GDScript).call("bound_id"))
	if bag.has(mine) and bag.size() > count():
		bag.erase(mine)
	if few != "":
		bag = bag.slice(0, KINDS)
	var names: Array = NAMES.duplicate()
	names.shuffle()
	var styles := [0, 1, 0, 2, 3, 1, 0, 2, 1, 0, 3, 1]
	# 模样轮着发（"" = 方块小人，衣色随段位）：别一眼望去全是一张脸
	var looks: Array = ["moyan", "evelyn", "canghong", "bage", "", "aladeng"]
	looks.shuffle()
	var base := int(player.realm_idx)
	for i in count():
		var realm := clampi(base + [-1, 0, 0, 0, 1][_rng.randi() % 5], 0, Realm.count() - 1)
		var hid := str(hero_ids[i % hero_ids.size()]) if not hero_ids.is_empty() else ""
		var skin := str(looks[i % looks.size()])
		_roster.append([names[i % names.size()], str(bag[i % bag.size()]), realm, realm * Prog.LV_PER_REALM + _rng.randi_range(1, Prog.LV_PER_REALM),
				hid, skin, styles[i % styles.size()]])


## 备料的那位（ba_aid.Stock；电脑端没有）
func _stock() -> Node:
	var v: Variant = spec.get("stock")
	return v as Node if v != null and is_instance_valid(v) else null


func _make_all() -> void:
	_building = true
	var st := _stock()
	if st != null:
		st.call("want", _roster)
	var t0 := Time.get_ticks_usec()
	_arrive_at.clear()
	var fly := 3.4                  # 路上大概飞多久
	var first := maxf(float(spec.get("eta", 0.0)) - fly, 0.0) + _t
	# 三三两两地来：一个两个结伴，中间隔得有长有短（别像节拍器一样一个接一个），二十秒左右到齐
	var at := first
	var left := 0
	for i in _roster.size():
		if left <= 0:
			left = [1, 1, 2, 2, 3][_rng.randi() % 5]
			if i > 0:
				at += _rng.randf_range(0.7, 3.4)
		else:
			at += _rng.randf_range(0.15, 0.7)
		left -= 1
		_arrive_at.append(at)
	await get_tree().process_frame      # Boss 建身子、开演出已经占满这一帧
	if not is_inside_tree():
		return
	for i in _roster.size():
		var us := Time.get_ticks_usec()
		_make_one(i, _roster[i])
		slice_max_us = maxi(slice_max_us, Time.get_ticks_usec() - us)
		for _k in 3:
			await get_tree().process_frame
			if not is_inside_tree():
				return
	build_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	_building = false
	if not puppet:
		_send("bar", [key, _roster])


func _make_one(i: int, r: Array) -> void:
	var f: Node3D = AidFighter.new()
	f.set("director", self)
	f.set("player", player)
	f.set("bid", i)
	f.set("team", i % SECTS.size())
	f.set("team_col", UiStyle.JADE)
	f.set("display_name", str(r[0]))
	f.set("realm_idx", int(r[2]))
	f.set("lv", int(r[3]))
	f.set("flyer", true)
	var skin := str(r[5])
	f.set("skin_key", HeroSkin.hero_key(skin) if skin != "" and (not mobile or i % 2 == 0) else "")
	_assign_inherit(f, str(r[1]))
	f.set("style", int(r[6]))
	f.set("skill", _rng.randf_range(0.8, 0.94))
	f.set("greed", _rng.randf_range(0.1, 0.85))
	f.set("react", _rng.randf_range(0.18, 0.42))
	f.set("flank", _rng.randf_range(-1.0, 1.0))
	f.set("_orbit", 1.0 if _rng.randf() < 0.5 else -1.0)
	f.set("puppet", puppet)
	f.name = "Aid_%d" % i
	add_child(f)
	if str(r[4]) != "":
		f.call("equip_hero", str(r[4]))
	f.call("_set_mode", AidFighter.M.GONE)
	f.set("_respawn", INF)
	fighters.append(f)


func _clear_fighters() -> void:
	for f: Node3D in fighters:
		f.queue_free()
	fighters.clear()
	_release_taunt()


# ====================================================================
# 地形 / 目标（ba_fighter 问这里）
# ====================================================================

## p 下面站得住的高度（p.y = INF：从天上往下找）
func floor_y(p: Vector3) -> float:
	var c: Callable = spec.get("ground", Callable())
	return float(c.call(p.x, p.z, p.y)) if c.is_valid() else 0.0


func boss_pos() -> Vector3:
	var b: Variant = spec.get("boss")
	return (b as Node3D).global_position if b != null and is_instance_valid(b) else (_targets[0] as Node3D).global_position if not _targets.is_empty() and is_instance_valid(_targets[0]) else player.global_position


func boss_yaw() -> float:
	var c: Callable = spec.get("yaw", Callable())
	return float(c.call()) if c.is_valid() else 0.0


## 从 Boss 看向镜头的水平方向
func view_side() -> Vector3:
	var v := _cam_pos - boss_pos()
	v.y = 0.0
	return v.normalized() if v.length_squared() > 1.0 else Vector3.BACK


## 一帧里助战的特效最多花这么久（有几枚传承起一下要四五毫秒）：超了的这一帧先不放
const FX_US := 4000
var _fx_us0 := 0
var _fx_fr := -1

func fx_ok(pos: Vector3, l: int) -> bool:
	var fr := Engine.get_process_frames()
	var us := int(stat.get("us_fx", 0))
	if fr != _fx_fr:
		_fx_fr = fr
		_fx_us0 = us
	if us - _fx_us0 > FX_US:
		stat["fx_skip"] = int(stat["fx_skip"]) + 1
		return false
	return super(pos, l)


func boss_open() -> bool:
	return _open


## 还能打吗（部位 / 怪有 is_alive()，剑冢的 Boss 是木人桩那一类，看 alive）
static func ok(n: Node3D) -> bool:
	if n == null or not is_instance_valid(n):
		return false
	return bool(n.call("is_alive")) if n.has_method("is_alive") else bool(n.get("alive"))


static func part_r(n: Node3D) -> float:
	if n == null or not is_instance_valid(n):
		return 0.0
	var v: Variant = n.get("body_r")
	if v is float:
		return v
	return float(n.call("hit_radius")) if n.has_method("hit_radius") else 0.0


static func _c(n: Node3D) -> Vector3:
	return n.call("aim_point") if n.has_method("aim_point") else n.call("center")


## 部位朝着 from 那一侧的表面
func surface(n: Node3D, from: Vector3) -> Vector3:
	if _tc_f == Engine.get_process_frames():
		var e: Variant = _tc.get(n)
		if e != null:
			var c0: Vector3 = (e as Array)[0]
			return c0 + (from - c0).normalized() * float((e as Array)[1])
	var c := _c(n)
	var d := from - c
	# 巨像 / 龙的部位是方块身子，球面要比半径再大一圈才不陷进去
	return c + d.normalized() * part_r(n) * (1.12 if n.get("body_r") is float else 0.9)


## 部位这一帧的中心 / 表面半径 / 顶开半径：_tick_targets 算一次，紧跟着处理的十来个人都用它（各问一遍要重算一遍骨骼位置）
var _tc := {}
var _tc_f := -1


func foe_vel(n: Node3D) -> Vector3:
	var e: Variant = _vel.get(n.get_instance_id())
	return (e as Array)[1] if e != null else Vector3.ZERO


func _tick_targets(dt: float) -> void:
	_tg_t -= dt
	if _tg_t <= 0.0:
		_tg_t = 0.2
		_targets.clear()
		var c: Callable = spec["targets"]
		if c.is_valid():
			for n: Variant in c.call():
				if n != null and is_instance_valid(n) and (n as Node).is_inside_tree() and ok(n as Node3D):
					_targets.append(n)
		var live := {}
		for n: Node3D in _targets:
			live[n.get_instance_id()] = true
		for k: int in _vel.keys():
			if not live.has(k):
				_vel.erase(k)
		var oc: Callable = spec.get("open", Callable())
		_open = bool(oc.call()) if oc.is_valid() else false
		if _open and not _open_was and not fighters.is_empty():
			_shout("open")
		_open_was = _open
	_tc.clear()
	_tc_f = Engine.get_process_frames()
	for n: Variant in _targets:
		if not is_instance_valid(n):
			continue
		var id := (n as Node3D).get_instance_id()
		var p := _c(n)
		var r := part_r(n)
		var box: bool = (n as Node3D).get("body_r") is float
		_tc[n] = [p, r * (1.12 if box else 0.9), r * (1.08 if box else 0.75)]
		var e: Variant = _vel.get(id)
		if e == null:
			_vel[id] = [p, Vector3.ZERO]
			continue
		var v := (p - ((e as Array)[0] as Vector3)) / maxf(dt, 1e-3)
		if v.length() > 160.0:
			v = Vector3.ZERO
		(e as Array)[0] = p
		(e as Array)[1] = ((e as Array)[1] as Vector3).lerp(v, 1.0 - exp(-9.0 * dt))


## 挑打哪：离得近的、没什么人打的、要紧的（弱点 / 召唤物）
func pick_foe(f: Node3D) -> Node3D:
	var best: Node3D = null
	var bs := -1.0
	for v: Variant in _targets:
		if not is_instance_valid(v):
			continue
		var n := v as Node3D
		if not ok(n):
			continue
		var crowd := 0
		for g: Node3D in fighters:
			if g != f and g.get("foe") == n:
				crowd += 1
		var w := 1.0
		var m: Variant = n.get("mult")
		if m is float:
			w = 0.5 + (m as float) * 0.5
		if float(n.get("own_max") if n.get("own_max") != null else 0.0) > 0.0:
			w *= 1.8
		if n.has_meta("detached"):
			w *= 2.4
		w /= 1.0 + 0.45 * float(crowd)
		w /= 1.0 + _c(n).distance_to(f.get("sp")) / 45.0
		w *= _rng.randf_range(0.5, 1.5)
		if w > bs:
			bs = w
			best = n
	return best


## 别陷进楼里：人在实心里就往上顶；也别钻进 Boss 身子正中
func unstick(p: Vector3, dt: float, f: Node3D = null) -> Vector3:
	# 手机：没陷进去的三帧查一次，陷着的每次都往上顶
	var fr := Engine.get_process_frames()
	if not _lean or f == null or bool(f.get("in_wall")) or fr - int(f.get("wall_f")) >= 3:
		var sc: Callable = spec.get("solid", Callable())
		var hit := sc.is_valid() and bool(sc.call(p + Vector3(0.0, 1.0, 0.0)))
		if hit:
			p.y += 45.0 * dt
		if f != null:
			f.set("in_wall", hit)
			f.set("wall_f", fr)
	if _tc_f == Engine.get_process_frames():
		var up := Vector3(0.0, 1.0, 0.0)
		for e: Array in _tc.values():
			var rr: float = e[2]
			var dd := p + up - (e[0] as Vector3)
			var ll := dd.length_squared()
			if ll < rr * rr:
				var l := sqrt(ll)
				p += (dd / l if l > 0.05 else Vector3.UP) * minf(rr - l, 40.0 * dt)
		return p
	for v: Variant in _targets:
		if not is_instance_valid(v):
			continue
		var n := v as Node3D
		var c := _c(n)
		var r := part_r(n) * (1.08 if n.get("body_r") is float else 0.75)
		var d := p + Vector3(0.0, 1.0, 0.0) - c
		var dl := d.length()
		if dl < r:
			p += (d / dl if dl > 0.05 else Vector3.UP) * minf(r - dl, 40.0 * dt)
	return p


# ====================================================================
# 结算
# ====================================================================

## f 打中了 n：units = 片段里录到的份量
func deal(f: Node3D, n: Node3D, units: float, dir: Vector3, fin: bool) -> void:
	if puppet or ended or n == null or not is_instance_valid(n):
		return
	var want := units * UNIT
	if fin:
		want = minf(want, 0.006)
	var frac := minf(want, _pool)
	if frac <= 0.0:
		return
	_pool -= frac
	dealt += frac
	var id := n.get_instance_id()
	var e: Variant = _acc_hit.get(id)
	if e == null:
		_acc_hit[id] = [n, frac, dir, f]
	else:
		(e as Array)[1] = float((e as Array)[1]) + frac
		(e as Array)[2] = dir
		(e as Array)[3] = f


## 攒 0.3 秒一起交给 Boss：十几个人一起打，不刷一屏小数字
func _flush_hits(dt: float) -> void:
	_acc_t -= dt
	if _acc_t > 0.0:
		return
	_acc_t = 0.3
	var h: Callable = spec["hit"]
	var all: Array = _acc_hit.values()
	_acc_hit.clear()
	for e: Array in all:
		if h.is_valid() and is_instance_valid(e[0]) and ok(e[0]):
			h.call(e[0], float(e[1]), e[2], e[3])


func _tick_threats(dt: float) -> void:
	var fire := Threat.step(dt)
	if puppet or ended:
		return
	for z: Dictionary in fire:
		var c: Vector3 = z["c"]
		for f: Node3D in fighters:
			if bool(f.call("is_alive")) and Threat.inside(z, f.call("_me"), 0.2):
				var heavy := str(z["k"]) != "wave" or _rng.randf() < 0.5
				boss_hits += 1
				f.call("boss_hit", _rng.randf_range(20.0, 38.0), c, heavy)
	# 弹幕（剑冢）：一帧看一个人，隔三颗抽一颗
	var b: Variant = spec.get("bullets")
	if b == null or not is_instance_valid(b) or fighters.is_empty():
		return
	_bul_i = (_bul_i + 1) % fighters.size()
	var g: Node3D = fighters[_bul_i]
	if not bool(g.call("is_alive")):
		return
	var me: Vector3 = g.call("_me")
	var P: PackedVector3Array = b.get("_pos")
	var V: PackedVector3Array = b.get("_vel")
	var H: Variant = b.get("_harm")
	var push := Vector3.ZERO
	var i := _tick % 3
	while i < P.size():
		var d := me - P[i]
		if absf(d.x) < 9.0 and absf(d.z) < 9.0 and absf(d.y) < 9.0 and int(H[i]) != 0:
			var dl := d.length()
			if dl < 1.5:
				boss_hits += 1
				g.call("boss_hit", 9.0, P[i], false)
				break
			if d.dot(V[i]) > 0.0:
				var side := d - V[i].normalized() * d.dot(V[i].normalized())
				push += side.normalized() * (9.0 - dl)
		i += 3
	g.set("_bul", push.limit_length(7.0))


# ====================================================================
# 仇恨
# ====================================================================

## force = false：Boss 正出招就先不放（免得一招半路换人）
func _release_taunt(force := true) -> bool:
	if _taunter == null:
		return true
	var c: Callable = spec.get("taunt", Callable())
	if c.is_valid() and not bool(c.call(null, force)) and not force:
		return false
	_taunter = null
	return true


func _tick_taunt(dt: float) -> void:
	var c: Callable = spec.get("taunt", Callable())
	if not c.is_valid() or fighters.is_empty():
		return
	_taunt_t -= dt
	if _taunter != null and (not is_instance_valid(_taunter) or not bool(_taunter.call("is_alive"))):
		_release_taunt()
		_taunt_t = minf(_taunt_t, _rng.randf_range(2.0, 5.0))
	var low: bool = player != null and not player.dead and float(player.melee.hp) < 30.0
	if _taunter == null and low and _taunt_t > 1.0:
		_taunt_t = 1.0
	if _taunt_t > 0.0:
		return
	if _taunter != null:
		_taunt_t = _rng.randf_range(7.0, 13.0) if _release_taunt(false) else 0.4
		return
	var best: Node3D = null
	var bd := INF
	var bp := boss_pos()
	for f: Node3D in fighters:
		if not bool(f.call("is_alive")) or float(f.get("hp")) < 45.0:
			continue
		var d := (f.get("sp") as Vector3).distance_to(bp) * _rng.randf_range(0.6, 1.4)
		if int(f.get("style")) == AidFighter.Style.GUARD:
			d *= 0.5
		if d < bd:
			bd = d
			best = f
	if best == null or not bool(c.call(best, false)):
		_taunt_t = 0.5
		return
	_taunter = best
	_taunt_t = _rng.randf_range(4.5, 8.0)
	best.set("say_cd", 0.0)
	best.call("_say", "cover" if low else "taunt")


## 镜像那边按编号找 AI（Boss 的 target_id 是 -(序号 + 2)）
func node_of(id: int) -> Node3D:
	var i := -id - 2
	return fighters[i] if i >= 0 and i < fighters.size() else null


# ====================================================================
# 每帧
# ====================================================================

func _process(dt: float) -> void:
	dt = minf(dt, 0.1)
	_t += dt
	_tick += 1
	super(dt)
	if hq:
		for f: Node3D in fighters:
			f.set("fx_d", float(f.get("cam_d")) / 1.7)      # 基类除 3.5（乱斗场几十米外也全细节）：这里隔着 Boss 几十米，外形细节按近一点算
	elif _lean:
		for f: Node3D in fighters:
			var off := HeroSkin.off_view(f, 5.0)
			f.set("off_view", off)
			if off and int(f.get("lod")) < 2:
				f.set("lod", 2)      # 整个人在画面外：姿势三帧摆一次，转进画面当帧恢复
	_tick_says(dt)
	_tick_tags(dt)
	_tr_t -= dt
	if not ended:
		var hs := _host_state()
		if hs != 1:
			finish(hs == 2)
		else:
			var jc: Callable = spec.get("joined", Callable())
			_truce(bool(jc.call()) if jc.is_valid() else true)
	if ended:
		_end_t -= dt
		var gone := true
		for f: Node3D in fighters:
			gone = gone and int(f.get("mode")) == AidFighter.M.GONE
		if (gone and not _building) or _end_t <= 0.0:
			queue_free()
		return
	var auth := _auth()
	if auth != _auth_was:
		_auth_was = auth
		_switch_role(auth)
	_tick_targets(dt)
	_tick_threats(dt)
	if puppet:
		_take_roster()
		if (fighters.is_empty() or fighters.size() != _bas_n) and not _building:
			_req_t -= dt
			if _req_t <= 0.0:
				_req_t = 2.0
				_send("baq", [key])
		return
	_pool = minf(_pool + dt / AID_TTK * (1.6 if _open else 1.0), POOL_SECS / AID_TTK)
	for i in fighters.size():
		if i < _arrive_at.size() and _t >= float(_arrive_at[i]) and float(_arrive_at[i]) >= 0.0:
			_arrive_at[i] = -1.0
			spawned += 1
			_launch(fighters[i], true)
	_flush_hits(dt)
	_tick_taunt(dt)
	_send_t -= dt
	if _send_t <= 0.0:
		_send_t = 1.0 / SEND_HZ
		if _online() and not fighters.is_empty():
			_send("bas", [key, _pack()], false)


## 名牌别叠成一团：按离镜头近的先占位，屏幕上挨着的远处那几个先不写名字（一秒八次，十二个人两两比一遍）
var _tag_t := 0.0

func _tick_tags(dt: float) -> void:
	_tag_t -= dt
	if _tag_t > 0.0:
		return
	_tag_t = 0.125
	var cam3 := get_viewport().get_camera_3d()
	if cam3 == null:
		return
	var h := float(get_viewport().get_visible_rect().size.y)
	var order: Array = fighters.filter(func(f: Node3D) -> bool: return ok(f))
	order.sort_custom(func(a: Node3D, b: Node3D) -> bool: return float(a.get("cam_d")) < float(b.get("cam_d")))
	var kept: Array[Vector2] = []
	for f: Node3D in order:
		var p := f.global_position + Vector3.UP * 3.0
		if cam3.is_position_behind(p):
			f.set("tag_clear", false)
			continue
		var q := cam3.unproject_position(p) / h
		var free := q.y > 0.15      # 上面一条是 Boss 名字和血条
		for k: Vector2 in kept:
			if absf(k.x - q.x) < 0.13 and absf(k.y - q.y) < 0.05:
				free = false
				break
		f.set("tag_clear", free)
		if free:
			kept.append(q)


## 从远处飞来：六成从镜头前方两侧飞进画面，其余从背后掠过头顶
func _launch(f: Node3D, first: bool) -> void:
	var bp := boss_pos()
	var base := atan2(_cam_fwd.z, _cam_fwd.x)
	var a := base + (_rng.randf_range(-1.1, 1.1) if _rng.randf() < 0.6 else PI + _rng.randf_range(-1.2, 1.2))
	var r := _rng.randf_range(240.0, 330.0) if first else _rng.randf_range(170.0, 230.0)
	var from := bp + Vector3(cos(a) * r, 0.0, sin(a) * r)
	from.y = maxf(bp.y, floor_y(Vector3(from.x, INF, from.z))) + _rng.randf_range(40.0, 90.0)
	var back := view_side().rotated(Vector3.UP, _rng.randf_range(-1.2, 1.2))
	var rr := 0.0
	for v: Variant in _targets:
		if is_instance_valid(v):
			rr = maxf(rr, part_r(v))
	var to := bp + back * (rr + _rng.randf_range(12.0, 24.0))
	to.y = maxf(bp.y + _rng.randf_range(2.0, 18.0), floor_y(to) + 1.0)
	f.call("enter", from, to)


func respawn(f: Node3D) -> void:
	if ended or puppet:
		f.set("_respawn", INF)
		return
	_launch(f, false)
	f.set("say_cd", 3.0)


func on_death(_f: Node3D, _src: Node3D) -> void:
	stat["deaths"] = int(stat["deaths"]) + 1


## 散场：赢了在附近晃一会儿，零零散散地走（早的三四秒、晚的二十来秒）；脱战的也是先后散掉
func finish(is_win: bool) -> void:
	if ended:
		return
	ended = true
	won = is_win
	_truce(false)
	_end_t = 34.0
	_release_taunt()
	Threat.stop()
	for f: Node3D in fighters:
		f.call("set_puppet", false)
		f.set("_respawn", INF)
		f.call("leave", 3.0 + 20.0 * pow(_rng.randf(), 1.4) if is_win else _rng.randf_range(0.6, 7.0))
	if is_win:
		_shout("win")
		for k in 2:
			get_tree().create_timer(1.6 + 2.6 * float(k)).timeout.connect(func() -> void:
				if is_inside_tree():
					_shout("win"))


## 又开一场了：上一场还没走的这两秒里陆续走掉
func hurry() -> void:
	for f: Node3D in fighters:
		f.set("_rest_t", minf(float(f.get("_rest_t")), _rng.randf_range(0.1, 2.0)))


func shift(off: Vector3) -> void:
	for f: Node3D in fighters:
		f.call("shift", off)
	for e: Array in _vel.values():
		e[0] = (e[0] as Vector3) + off
	Threat.shift(off)


# ====================================================================
# 说话（头顶一行小字）
# ====================================================================

func say(f: Node3D, kind: String) -> bool:
	if _say_cd > 0.0 or float(f.get("cam_d")) > 55.0 or not LINES.has(kind):
		return false
	_say_cd = _rng.randf_range(5.0, 12.0)
	var arr: Array = LINES[kind]
	var s := str(arr[_rng.randi() % arr.size()])
	_show_say(f, s)
	if not puppet:
		_send("bat", [key, int(f.get("bid")), s])
	return true


func _show_say(f: Node3D, s: String) -> void:
	var pick: Array = _says[0]
	for e: Array in _says:
		if float(e[2]) < float(pick[2]):
			pick = e
	var lb: Label3D = pick[0]
	lb.text = s
	lb.modulate = Color.WHITE
	lb.visible = true
	pick[1] = f
	pick[2] = 2.2
	lb.global_position = f.global_position + Vector3(0.0, 3.6, 0.0)


## 随便哪个在近处的人喊一句
func _shout(kind: String) -> void:
	var near: Array = []
	for f: Node3D in fighters:
		if int(f.get("mode")) != AidFighter.M.GONE and float(f.get("cam_d")) < 55.0:
			near.append(f)
	if not near.is_empty():
		_say_cd = 0.0
		say(near[_rng.randi() % near.size()], kind)


func _tick_says(dt: float) -> void:
	_say_cd -= dt
	for e: Array in _says:
		if float(e[2]) <= 0.0:
			continue
		e[2] = float(e[2]) - dt
		var lb: Label3D = e[0]
		var f: Variant = e[1]
		if float(e[2]) <= 0.0 or f == null or not is_instance_valid(f):
			e[2] = 0.0
			lb.visible = false
			continue
		lb.global_position = (f as Node3D).global_position + Vector3(0.0, 3.6, 0.0)
		lb.modulate.a = clampf(float(e[2]) / 0.3, 0.0, 1.0)


# ====================================================================
# 联机
# ====================================================================

func _switch_role(auth: bool) -> void:
	puppet = not auth
	_roster_in = []
	_bas_n = fighters.size()
	print("[boss-aid] %s" % ("我来算助战的 AI" if auth else "助战的 AI 交给别人算"))
	for f: Node3D in fighters:
		f.call("set_puppet", puppet)
	if auth:
		_taunt_t = 6.0
		if fighters.is_empty() and not _building:
			_roll_roster()
			_make_all()
		elif not _building:      # 还在建的：入场表留着，建完照样一个个飞进来，名单由 _make_all 末尾发
			_arrive_at.clear()
			_send("bar", [key, _roster])
	else:
		_taunter = null
		_send("baq", [key])


func net_cast(f: Node3D, c: Dictionary) -> void:
	if not _online():
		return
	_send("bac", [key, int(f.get("bid")), str(c["id"]), str(c["act"]), f.get("sp"), float(f.get("syaw")), _targets.find(f.get("foe"))])


func _pack() -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.put_u8(fighters.size())
	for f: Node3D in fighters:
		var sp: Vector3 = f.get("sp")
		var sv := (f.get("sv") as Vector3).limit_length(300.0)
		b.put_float(sp.x)
		b.put_float(sp.y)
		b.put_float(sp.z)
		b.put_16(int(sv.x * 100.0))
		b.put_16(int(sv.y * 100.0))
		b.put_16(int(sv.z * 100.0))
		b.put_16(int(wrapf(float(f.get("syaw")), -PI, PI) * 10000.0))
		b.put_u8(int(f.get("_st")))
		b.put_u32(int(f.get("_fl")))
		b.put_u8(int(clampf(float(f.get("hp")), 0.0, 100.0)))
		b.put_u8(maxi(POSES.find(str(f.get("_praw"))), 0))
		b.put_u8(int(f.get("_pn")) & 255)
		var m := int(f.get("mode"))
		b.put_u8((1 if m == AidFighter.M.CAST else 0) | (2 if m == AidFighter.M.GONE or m == AidFighter.M.DEAD else 0))
	return b.data_array


func _near(p: Vector3) -> Vector3:
	var c: Callable = spec.get("near", Callable())
	return c.call(p, player.global_position) if c.is_valid() else p


var _roster_in: Array = []

func _roster_ok(v: Variant) -> bool:
	if not (v is Array) or (v as Array).is_empty() or (v as Array).size() > 16:
		return false
	for r: Variant in (v as Array):
		if not (r is Array) or (r as Array).size() < 7:
			return false
	return true


func _take_roster() -> void:
	if _roster_in.is_empty() or _building or lib_ids.is_empty():
		return
	var r := _roster_in
	_roster_in = []
	if r == _roster and fighters.size() == r.size():
		return
	_clear_fighters()
	_roster = r
	_make_all()


func _from_auth(from: int) -> bool:
	var c: Callable = spec.get("auth_id", Callable())
	return not c.is_valid() or int(c.call()) == from


func _on_msg(from: int, tag: String, d: Array) -> void:
	if not tag.begins_with("ba") or d.is_empty() or not (d[0] is String) or str(d[0]) != key or ended:
		return
	if tag == "baq":
		if not puppet and not _building and not _roster.is_empty():
			_send("bar", [key, _roster], true, from)
		return
	if not puppet or not _from_auth(from) or d.size() < 2:
		return
	match tag:
		"bar":
			if _roster_ok(d[1]):
				_roster_in = d[1]      # 正在一个个建人 / 招式库还没读完时先记着，_process 里腾出手再换（直接丢掉的话就一直对不上了）
		"bas":
			if d[1] is PackedByteArray and not _building:
				_unpack(d[1])
		"bac":
			if d.size() < 7 or _building:
				return
			var i := int(d[1])
			var id := str(d[2])
			var c := hclip(id.substr(5), str(d[3])) if id.begins_with("hero:") else clip(id, str(d[3]))
			if i < 0 or i >= fighters.size() or c.is_empty():
				return
			var ti := int(d[6])
			fighters[i].call("net_clip", c, _near(d[4]), float(d[5]), _targets[ti] if ti >= 0 and ti < _targets.size() and is_instance_valid(_targets[ti]) else null)
		"bat":
			var j := int(d[1])
			if d.size() > 2 and j >= 0 and j < fighters.size():
				_show_say(fighters[j], str(d[2]).left(24))


var _bas_n := 0

func _unpack(a: PackedByteArray) -> void:
	var b := StreamPeerBuffer.new()
	b.data_array = a
	if b.get_available_bytes() < 1:
		return
	var n := b.get_u8()
	_bas_n = n      # 和手里的人数不一样：_process 里再要一次名单
	if n != fighters.size() or b.get_available_bytes() < n * 29:
		return
	for i in n:
		var p := Vector3(b.get_float(), b.get_float(), b.get_float())
		var v := Vector3(b.get_16(), b.get_16(), b.get_16()) * 0.01
		var yw := float(b.get_16()) * 0.0001
		var st := b.get_u8()
		var fl := b.get_u32()
		var hpv := float(b.get_u8())
		var ps := b.get_u8()
		var pn := b.get_u8()
		var bits := b.get_u8()
		fighters[i].call("net_state", _near(p), v, yw, st, fl, hpv, str(POSES[mini(ps, POSES.size() - 1)]), pn, (bits & 1) != 0, (bits & 2) != 0)
