extends Node3D
## 万仙乱斗（2026-12-03）：场上 30~40 位 AI 修士的总导演。
##   · 编排：开场摆成几处群战（门派对门派，空中 / 地面 / 空地混战）、几对散修单挑、几位猎妖的；开场就都打着
##   · 找对手（pick_foe）：离得近的别派 / 散修优先，群战允许围攻、单挑尽量一对一；偶尔盯上主角（同时最多两位）；猎妖的去打野兽
##   · 片段库：brawl_clips.res（_tasks/brawl/brawl_rec.gd 录的真实出招），clip(传承, 招式名)
##   · 性能：按离镜头远近分档（lod_every：近处每帧、远处隔几帧才摆骨骼 / 姿势），特效预算（fx_ok：每帧上限、太远 / 身后不放），
##     互相挤开（每 0.1 秒一趟），死了的过几秒从场外飞遁回来（换个人的概率三成：新名字 / 新传承 / 新境界）
## 故意不写 class_name。

signal feed(text: String, col: Color)

const Fighter := preload("res://scripts/brawl/brawl_fighter.gd")
const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const HeroSkin := preload("res://scripts/hero_skin.gd")
const HeroFxS := preload("res://scripts/hero_fx.gd")
const HeroDefs := preload("res://scripts/hero_defs.gd")
const Prog := preload("res://scripts/progression.gd")      # 2026-12-10 LV-90：段位内等级数
const CLIPS := "res://scripts/brawl/brawl_clips.res"
const STREAK_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 col : source_color = vec4(1.0);
void fragment() {
	float a = 1.0 - UV.y;
	a *= a;
	float w = 1.0 - abs(UV.x * 2.0 - 1.0);
	w = smoothstep(0.0, 1.0, w);
	ALBEDO = col.rgb * (0.5 + 1.6 * w * a);
	ALPHA = a * w;
}
"""

const SECTS := [
	{"name": "青云门", "col": Color(0.32, 0.88, 1.0)},
	{"name": "天剑宗", "col": Color(1.0, 0.8, 0.32)},
	{"name": "血煞殿", "col": Color(1.0, 0.34, 0.3)},
	{"name": "万妖谷", "col": Color(0.78, 0.46, 1.0)},
	{"name": "百草堂", "col": Color(0.46, 1.0, 0.52)},
]
const LONER := {"name": "散修", "col": Color(0.9, 0.9, 0.86)}
const SURNAMES := ["林", "萧", "叶", "楚", "沈", "顾", "陆", "苏", "韩", "秦", "白", "云", "墨", "冷", "江", "柳", "谢", "温",
		"慕容", "上官", "南宫", "独孤", "司徒", "欧阳", "东方", "令狐"]
const GIVEN := ["惊鸿", "无涯", "长风", "青玄", "子墨", "凌霄", "飞羽", "寒川", "若尘", "星河", "清歌", "问天", "明月", "紫烟",
		"玄霜", "九歌", "千山", "听雪", "弈秋", "剑心", "不凡", "逍遥", "苍澜", "落英", "昭阳", "沧溟", "孤鸿", "流云", "望舒", "惊蛰"]
const SKIN_POOL := ["aladeng", "moyan", "bage", "evelyn", ""]

## 开场的几处战团（相对场心；主角落在 (0, *, 62) 朝 -Z 看过来，所以大部分摆在他前方 15~100 米）
## 第一版摆在 30~130 米外，截图里人都只有指甲盖大、散得开（不像乱战）：收拢到这一圈，睁眼就是满眼的人
## kind：group = 两派群战（n 每边几人，air 0 地面 / 1 空中 / 2 一边空一边地），duel = 散修单挑，hunt = 猎妖
const LAYOUT := [
	{"kind": "group", "at": Vector3(0.0, 20.0, 36.0), "n": 4, "air": 1},      # 主角一睁眼（26 米高）正前方二十几米的空战
	{"kind": "group", "at": Vector3(-34.0, 0.0, 28.0), "n": 3, "air": 0},
	{"kind": "group", "at": Vector3(38.0, 7.0, 10.0), "n": 3, "air": 2},
	{"kind": "duel", "at": Vector3(-16.0, 8.0, 44.0), "air": 1},
	{"kind": "duel", "at": Vector3(18.0, 0.0, 40.0), "air": 0},
	{"kind": "duel", "at": Vector3(-56.0, 18.0, -8.0), "air": 1},
	{"kind": "duel", "at": Vector3(58.0, 13.0, -20.0), "air": 1},
	{"kind": "duel", "at": Vector3(4.0, 26.0, -30.0), "air": 1},
	{"kind": "duel", "at": Vector3(-10.0, 0.0, 2.0), "air": 0},
	{"kind": "hunt", "at": Vector3(-46.0, 0.0, 50.0), "n": 2},
	{"kind": "hunt", "at": Vector3(48.0, 0.0, 46.0), "n": 2},
]

var level: Node3D
var player: Player
var cam: CameraRig
var mobs: Node                   # brawl_mobs.gd
var mobile := false
var fighters: Array = []
var lib := {}                    # 传承 id → {招式名: 片段}
var lib_ids: Array = []
var hlib := {}                   # 英雄 id → {招式名: 片段}（2026-12-03 第二轮：英雄本身的招）
var hero_ids: Array = []
var stat :={"fx": 0, "fx_skip": 0, "kills": 0, "deaths": 0, "casts": 0}
var kit_t := {}                  # 自检用：远处接管的传承外形，按脚本记耗时（微秒）

var _cam_pos := Vector3.ZERO
var _cam_fwd := Vector3.FORWARD
var _fx_frame := -1
var _fx_n := 0
var _sep_t := 0.0
var _streak_mesh: QuadMesh
var _streak_mats := {}
var _streak_shader: Shader
var _pops: Array = []
var _pop_i := 0
var _rng := RandomNumberGenerator.new()
var _inh_bag: Array = []
var _name_used := {}
## 远近分档：近处每帧摆姿势 / 骨骼，往外隔 2 / 3 / 5 帧。第一版 45 / 90 / 160 米：镜头附近常有十几个在每帧档，
## 1050 Ti 上整场 21~24 ms；收到 22 / 50 / 100 米（50 米外 20 帧一摆看不出来，快速飞过的位置照样每帧走）
var _lod_far := [22.0, 50.0, 100.0]
var _lod_every := [1, 2, 3, 5]
var _fx_cap := 10
var _fx_far := 170.0
var _fx_live_cap := 380          # Vfx.root 底下活着的节点超过这么多，26 米外的新特效先不放（见 fx_ok）
var _fx_live_cap_m := 260
## 2026-12-03 第三轮（用户：「pc端我希望不要做限制，性能全开，lod拉远点，我希望看到高品质的对战效果，所有特效都要还原原来的表现，
## 现在离远点的ai技能都看不到」）：电脑档（不是手机 / 网页）= hq：远近分档拉远、特效不按远近 / 每帧个数砍，修士的特效距离门槛放大 FX_DK 倍
var hq := false
const FX_DK := 3.5


var slice_us := 14000            # 建修士时一帧最多花多久（2026-12-03 第三轮起在主城里后台建，brawl_level.build 给的很小）
var build_ms := 0.0
var slice_max_us := 0           # 分帧建的时候最长的一片（自检看后台建场会不会卡一下）
var _slice_t0 := 0


## 分帧：这一帧花得够多了就让一帧
func _slice() -> void:
	if Time.get_ticks_usec() - _slice_t0 > slice_us:
		slice_max_us = maxi(slice_max_us, Time.get_ticks_usec() - _slice_t0)
		await get_tree().process_frame
		# 2026-12-03 第三轮：后台建场时主角离开了主城（进了别的关卡）就先停着，别和那边的载入抢
		while level != null and is_instance_valid(level) and bool(level.get("hold")):
			await get_tree().process_frame
		_slice_t0 = Time.get_ticks_usec()


## 协程（brawl_level.prewarm 里 await）：读片段库、建 n 个修士摆进各处战团
func setup(n_fighters: int) -> void:
	var t0 := Time.get_ticks_usec()
	_slice_t0 = t0
	_rng.randomize()
	if mobile:
		# 网页 / 手机：骨骼蒙皮每更新一次渲染那头都要传一遍骨骼矩阵（浏览器里量到 30 个皮肤占 ~10 ms），远处的少摆几次
		_lod_far = [12.0, 30.0, 65.0]
		_lod_every = [1, 2, 4, 8]
		_fx_cap = 5
		_fx_far = 110.0
	else:
		hq = true
		_lod_far = [70.0, 160.0, 320.0]
		_lod_every = [1, 1, 2, 3]
		_fx_cap = 64
		_fx_far = 2000.0
		_fx_live_cap = 2400
	_load_clips()
	_streak_mesh = QuadMesh.new()
	_streak_mesh.size = Vector2.ONE
	for i in 6:
		var lb := Label3D.new()
		lb.font = Vfx.font
		lb.font_size = 44
		lb.pixel_size = 0.007
		lb.outline_size = 10
		lb.outline_modulate = Color(0.05, 0.04, 0.1, 0.9)
		lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lb.no_depth_test = true
		lb.visible = false
		add_child(lb)
		_pops.append(lb)
	await _spawn_layout(n_fighters)
	build_ms = float(Time.get_ticks_usec() - t0) / 1000.0


func _load_clips() -> void:
	if not ResourceLoader.exists(CLIPS):
		push_error("[brawl] 没有片段库 %s（跑 _tasks/brawl/run_rec.py）" % CLIPS)
		return
	var r: Resource = load(CLIPS)
	if r == null or not r.has_meta("clips"):
		return
	for c: Dictionary in r.get_meta("clips"):
		var id := str(c["id"])
		if id.begins_with("hero:"):
			# 2026-12-03 第二轮：英雄本身的招（拳脚 / 蓄力 / 飞剑 / 四技能 / 觉醒）
			var hid := id.substr(5)
			if not HeroDefs.has(hid):
				continue
			if not hlib.has(hid):
				hlib[hid] = {}
				hero_ids.append(hid)
			(hlib[hid] as Dictionary)[str(c["act"])] = c
			continue
		if not InhDefs.has(id) or not InhDefs.playable(id):
			continue      # 名录改过 / 这一版没这枚：不用它的片段
		if not lib.has(id):
			lib[id] = {}
			lib_ids.append(id)
		(lib[id] as Dictionary)[str(c["act"])] = c


func clip(id: String, act: String) -> Dictionary:
	var d: Variant = lib.get(id)
	if d is Dictionary:
		var c: Variant = (d as Dictionary).get(act)
		if c is Dictionary:
			return c
	return {}


func hclip(hid: String, act: String) -> Dictionary:
	var d: Variant = hlib.get(hid)
	if d is Dictionary:
		var c: Variant = (d as Dictionary).get(act)
		if c is Dictionary:
			return c
	return {}


## 两个修士拼招（a 出手、b 迎上去）：近身拳剑相交 / 远处飞剑对波；胜负按境界带运气，a 结算
func start_clash(a: Node3D, b: Node3D, kind: int) -> void:
	if a == null or b == null or not is_instance_valid(a) or not is_instance_valid(b):
		return
	var pa := 1.0 + 0.18 * float(a.get("realm_idx")) + _rng.randf() * 0.9
	var pb := 1.0 + 0.18 * float(b.get("realm_idx")) + _rng.randf() * 0.9
	var a_wins := _rng.randf() < pa / (pa + pb)
	var dur := _rng.randf_range(0.8, 1.25) if kind == 0 else _rng.randf_range(2.0, 3.0)
	a.call("clash_with", b, kind, true, dur, a_wins)
	b.call("clash_with", a, kind, false, dur, not a_wins)


# ====================================================================
# 出场
# ====================================================================

func _next_inherit() -> String:
	if _inh_bag.is_empty():
		_inh_bag = lib_ids.duplicate()
		_inh_bag.shuffle()
	return str(_inh_bag.pop_back()) if not _inh_bag.is_empty() else ""


func _new_name() -> String:
	for _k in 30:
		var nm := str(SURNAMES[_rng.randi() % SURNAMES.size()]) + str(GIVEN[_rng.randi() % GIVEN.size()])
		if not _name_used.has(nm):
			_name_used[nm] = true
			return nm
	return "无名修士%d" % _rng.randi_range(10, 99)


## 境界：中间几档多，两头少（炼气 … 大乘）
func _roll_realm() -> int:
	var w := [6.0, 10.0, 14.0, 16.0, 16.0, 14.0, 10.0, 6.0]
	var tot := 0.0
	for x: float in w:
		tot += x
	var r := _rng.randf() * tot
	for i in w.size():
		r -= float(w[i])
		if r <= 0.0:
			return mini(i, Realm.count() - 1)
	return 3


func _make(team: int, sect: Dictionary, flyer: bool) -> Node3D:
	var f: Node3D = Fighter.new()
	var nm := _new_name()
	var realm := _roll_realm()
	f.set("director", self)
	f.set("player", player)
	f.set("bid", fighters.size())
	f.set("team", team)
	f.set("team_col", sect["col"])
	f.set("sect", sect["name"])
	f.set("display_name", ("%s·%s" % [sect["name"], nm]) if str(sect["name"]) != "散修" else nm)
	f.set("realm_idx", realm)
	f.set("lv", realm * Prog.LV_PER_REALM + _rng.randi_range(1, Prog.LV_PER_REALM))
	f.set("flyer", flyer)
	# 英雄（招式跟英雄走）：一半人穿这位英雄本来的模型，一半随机（场上不至于全是三张脸）
	var hid := str(hero_ids[_rng.randi() % hero_ids.size()]) if not hero_ids.is_empty() else ""
	var skin := str(SKIN_POOL[_rng.randi() % SKIN_POOL.size()])
	if hid != "" and _rng.randf() < 0.5:
		skin = str(HeroDefs.def_of(hid).get("skin", skin))
	f.set("skin_key", HeroSkin.hero_key(skin) if not mobile or _rng.randf() < 0.6 else "")
	_assign_inherit(f, _next_inherit())
	f.set("_alt", _rng.randf_range(8.0, 26.0))
	f.name = "Brawler_%d" % fighters.size()
	add_child(f)
	if hid != "":
		f.call("equip_hero", hid)
	fighters.append(f)
	if level != null and bool(level.get("dormant")):
		level.call("stash_node", f, true)      # 后台建的时候：先不进任何组（主城里的主角会按组找目标）
	return f


func _assign_inherit(f: Node3D, id: String) -> void:
	f.set("inh", id)
	f.set("inh_code", InhDefs.index_of(id) + 1)
	f.set("inh_name", InhDefs.name_of(id) if id != "" else "")


func _spawn_layout(n: int) -> void:
	var sect_i := 0
	var team_i := 0
	for z: Dictionary in LAYOUT:
		if fighters.size() >= n:
			break
		var at: Vector3 = z["at"]
		match str(z["kind"]):
			"group":
				var sa: Dictionary = SECTS[sect_i % SECTS.size()]
				var sb: Dictionary = SECTS[(sect_i + 1) % SECTS.size()]
				var ta := sect_i % SECTS.size()
				var tb := (sect_i + 1) % SECTS.size()
				sect_i += 2
				var side_a: Array = []
				var side_b: Array = []
				var air := int(z.get("air", 1))
				for k in int(z.get("n", 3)):
					if fighters.size() + 2 > n:
						break
					var fa := _make(ta, sa, air != 0)
					await _slice()      # 一个一个建：后台建场时一帧最多多出一个人的耗时
					var fb := _make(tb, sb, air == 1)
					_put(fa, at + Vector3(-7.0, 0.0, float(k) * 4.5 - 6.0) + _jit(air != 0))
					_put(fb, at + Vector3(7.0, 0.0, float(k) * 4.5 - 6.0) + _jit(air == 1))
					side_a.append(fa)
					side_b.append(fb)
					await _slice()
				for k in side_a.size():
					side_a[k].set("foe", side_b[(k + 1) % side_b.size()] if k % 2 == 1 else side_b[k])
					side_b[k].set("foe", side_a[k])
			"duel":
				if fighters.size() + 2 > n:
					continue
				var air2 := int(z.get("air", 1)) == 1
				var a := _make(100 + team_i, LONER, air2)
				await _slice()
				var b := _make(101 + team_i, LONER, air2)
				team_i += 2
				_put(a, at + Vector3(-5.0, 0.0, 0.0) + _jit(air2))
				_put(b, at + Vector3(5.0, 0.0, 0.0) + _jit(air2))
				a.set("foe", b)
				b.set("foe", a)
				a.set("pref", b)
				b.set("pref", a)
				await _slice()
			"hunt":
				for k in int(z.get("n", 2)):
					if fighters.size() >= n:
						break
					var h := _make(100 + team_i, LONER, _rng.randf() < 0.5)
					team_i += 1
					h.set("hunter", true)
					_put(h, at + Vector3(float(k) * 6.0, 0.0, 0.0) + _jit(false))
					await _slice()
	# 还有名额：散在场上各处（有的找人打、有的猎妖）
	while fighters.size() < n:
		var air3 := _rng.randf() < 0.6
		var w := _make(100 + team_i, LONER, air3)
		team_i += 1
		w.set("hunter", _rng.randf() < 0.4)
		var ang := _rng.randf() * TAU
		_put(w, Vector3(cos(ang), 0.0, sin(ang)) * _rng.randf_range(25.0, 95.0) + Vector3(0.0, _rng.randf_range(6.0, 24.0) if air3 else 0.0, 0.0))
		await _slice()
	for f: Node3D in fighters:
		if f.get("foe") != null:
			f.set("mode", Fighter.M.CHASE)


func _jit(air: bool) -> Vector3:
	return Vector3(_rng.randf_range(-2.0, 2.0), _rng.randf_range(-2.0, 3.0) if air else 0.0, _rng.randf_range(-2.0, 2.0))


func _put(f: Node3D, at: Vector3) -> void:
	if not bool(f.get("flyer")):
		at.y = 0.0
	else:
		at.y = maxf(at.y, 4.0)
	f.call("place_now", at)


## 死了：过一阵从场外飞遁回来（三成换个人）
func respawn(f: Node3D) -> void:
	if _rng.randf() < 0.3:
		_name_used.erase(str(f.get("display_name")))
		var sect: String = str(f.get("sect"))
		var nm := _new_name()
		f.set("display_name", ("%s·%s" % [sect, nm]) if sect != "散修" else nm)
		_assign_inherit(f, _next_inherit())
		var realm := _roll_realm()
		f.set("realm_idx", realm)
		f.set("lv", realm * Prog.LV_PER_REALM + _rng.randi_range(1, Prog.LV_PER_REALM))
		f.set("qi", Realm.line_color(Realm.LIST[realm]))
		(f.get("hero") as Node).call("set_look", realm)
		f.call("_refresh")
	f.set("hunter", _rng.randf() < 0.4)      # 回来的人四成去猎妖（场上一直有人在杀怪升级）
	var ang := _rng.randf() * TAU
	var from := Vector3(cos(ang), 0.0, sin(ang)) * 170.0 + Vector3(0.0, 38.0, 0.0)
	var z: Dictionary = LAYOUT[_rng.randi() % LAYOUT.size()]
	var to: Vector3 = (z["at"] as Vector3) + Vector3(_rng.randf_range(-15.0, 15.0), 0.0, _rng.randf_range(-15.0, 15.0))
	if not bool(f.get("flyer")):
		to.y = 0.0
	else:
		to.y = maxf(to.y, 5.0) + _rng.randf_range(0.0, 6.0)
	f.call("enter", from, to)


# ====================================================================
# 找对手
# ====================================================================

## 有几个人正盯着 c 打。一帧只数一遍（pick_foe 对每个候选都要问，逐个去数是 36×36）
var _att := {}
var _att_frame := -1

func _attackers(c: Node3D) -> int:
	var fr := Engine.get_process_frames()
	if fr != _att_frame:
		_att_frame = fr
		_att.clear()
		for f: Node3D in fighters:
			var m := int(f.get("mode"))
			if m == Fighter.M.GONE or m == Fighter.M.DEAD:
				continue
			var fo: Variant = f.get("foe")
			if fo != null and is_instance_valid(fo):
				_att[fo] = int(_att.get(fo, 0)) + 1
	return int(_att.get(c, 0))


func pick_foe(f: Node3D) -> Node3D:
	var pref: Variant = f.get("pref")
	var fp: Vector3 = f.get("sp")
	if pref is Node3D and is_instance_valid(pref) and bool((pref as Node3D).call("is_alive")) and (pref as Node3D).global_position.distance_to(fp) < 90.0:
		return pref
	var team := int(f.get("team"))
	var loner := team >= 100
	var best: Node3D = null
	var bs := INF
	for c: Node3D in fighters:
		if c == f or int(c.get("team")) == team or not bool(c.call("is_alive")):
			continue
		var d: float = (c.get("sp") as Vector3).distance_to(fp)
		if d > 95.0:
			continue
		var s := d + float(_attackers(c)) * (14.0 if loner else 6.0)
		if bool(c.get("hunter")):
			s += 45.0      # 正在猎妖的少去打扰（场上要一直看得到有人在杀怪）
		if s < bs:
			bs = s
			best = c
	# 主角：离得近就有可能被盯上（同时最多两位）
	if player != null and not player.dead and player.process_mode != Node.PROCESS_MODE_DISABLED:
		var dp := player.global_position.distance_to(fp)
		if dp < 34.0 and _attackers(player) < 2 and _rng.randf() < 0.3:
			var s2 := dp - 6.0
			if s2 < bs:
				bs = s2
				best = player
	# 猎妖的 / 附近没人可打的：打野兽
	if mobs != null and (bool(f.get("hunter")) or best == null or bs > 70.0):
		var m: Node3D = mobs.call("nearest", fp, 130.0 if bool(f.get("hunter")) else 80.0)      # 猎妖的飞遁快，找得远些
		if m != null:
			var s3 := fp.distance_to(m.global_position) + (-60.0 if bool(f.get("hunter")) else 30.0)      # 猎妖的：野兽在 80 米内就先打野兽
			if s3 < bs:
				best = m
				stat["pick_mob"] = int(stat.get("pick_mob", 0)) + 1
	return best


func note_player_hit(_f: Node3D) -> void:
	pass


# ====================================================================
# 每帧：远近分档、互相挤开
# ====================================================================

func _process(dt: float) -> void:
	var c3 := get_viewport().get_camera_3d()
	if c3 != null:
		_cam_pos = c3.global_position
		_cam_fwd = -c3.global_basis.z
	for f: Node3D in fighters:
		var d: float = (f.get("sp") as Vector3).distance_to(_cam_pos)
		var l := 3
		for i in 3:
			if d < float(_lod_far[i]):
				l = i
				break
		f.set("cam_d", d)
		f.set("fx_d", d / FX_DK if hq else d)
		f.set("lod", l)
	_sep_t -= dt
	if _sep_t <= 0.0:
		_sep_t = 0.1
		_separate()
	_tick_pops(dt)


func lod_every(l: int) -> int:
	return int(_lod_every[clampi(l, 0, 3)])


## 特效预算：这一帧还能不能放（太远 / 在身后 / 超了每帧上限都不放）
func fx_ok(pos: Vector3, l: int) -> bool:
	if l >= 3 and not hq:
		stat["fx_skip"] = int(stat["fx_skip"]) + 1
		return false
	var to := pos - _cam_pos
	var d := to.length()
	if d > _fx_far or (d > 28.0 and to.dot(_cam_fwd) < -0.2 * d):
		stat["fx_skip"] = int(stat["fx_skip"]) + 1
		return false
	var fr := Engine.get_process_frames()
	if fr != _fx_frame:
		_fx_frame = fr
		_fx_n = 0
	if _fx_n >= _fx_cap:
		stat["fx_skip"] = int(stat["fx_skip"]) + 1
		return false
	# 场上还活着的特效节点太多（化龙龙息一类自己逐团模拟火焰的，十来条同时喷就要 2 ms）：只放近处的，远处的先不放，
	# 等前面的收掉再说 —— 每帧开销稳住，不会因为一阵群战突然掉帧
	if Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.get_child_count() > (_fx_live_cap_m if mobile else _fx_live_cap) and d > 26.0:
		stat["fx_skip"] = int(stat["fx_skip"]) + 1
		return false
	_fx_n += 1
	stat["fx"] = int(stat["fx"]) + 1
	return true


func _separate() -> void:
	var n := fighters.size()
	for i in n:
		var a: Node3D = fighters[i]
		var am := int(a.get("mode"))
		if am == Fighter.M.GONE or am == Fighter.M.CAST:
			continue
		var pa: Vector3 = a.get("sp")
		for j in range(i + 1, n):
			var b: Node3D = fighters[j]
			var bm := int(b.get("mode"))
			if bm == Fighter.M.GONE:
				continue
			var pb: Vector3 = b.get("sp")
			var dv := pa - pb
			var d2 := dv.length_squared()
			if d2 < 4.4 and d2 > 1e-4:
				var d := sqrt(d2)
				var push := dv / d * (2.1 - d) * 0.5
				pa += push
				if bm != Fighter.M.CAST:
					b.set("sp", pb - push)
		a.set("sp", pa)


# ====================================================================
# 结算 / 飘字
# ====================================================================

func on_death(f: Node3D, src: Node3D) -> void:
	stat["deaths"] = int(stat["deaths"]) + 1
	var col: Color = f.get("team_col")
	if src == player:
		# 主角自己斩落的不进左边的场内播报：关卡右上角的「击败」队列报（2026-12-09）
		if level != null and level.has_method("on_player_kill"):
			level.call("on_player_kill", "fighter", f)
	elif src != null and is_instance_valid(src) and src.get("display_name") != null:
		feed.emit("%s 以「%s」斩落 %s" % [str(src.get("display_name")), str(src.get("inh_name")), str(f.get("display_name"))], col.lerp(Color.WHITE, 0.5))
		stat["kills"] = int(stat["kills"]) + 1


func pop_text(f: Node3D, text: String, col: Color) -> void:
	if float(f.get("cam_d")) > 60.0:
		return
	var lb: Label3D = _pops[_pop_i % _pops.size()]
	_pop_i += 1
	lb.text = text
	lb.modulate = col
	lb.global_position = (f as Node3D).global_position + Vector3(0.0, 3.2, 0.0)
	lb.visible = true
	lb.set_meta("t", 1.6)
	lb.set_meta("y0", lb.global_position.y)


func _tick_pops(dt: float) -> void:
	for lb: Label3D in _pops:
		if not lb.visible:
			continue
		var t := float(lb.get_meta("t", 0.0)) - dt
		lb.set_meta("t", t)
		lb.global_position.y += dt * 1.1
		lb.modulate.a = clampf(t / 0.5, 0.0, 1.0)
		if t <= 0.0:
			lb.visible = false


func mob_area(pos: Vector3, r: float, units: float, dir: Vector3, src: Node3D, skip: Node3D = null) -> void:
	if mobs != null:
		mobs.call("area_hit", pos, r, units, dir, src, skip)


func streak_mesh() -> Mesh:
	return _streak_mesh


func streak_mat(team: int) -> Material:
	if team < 0 or team >= SECTS.size():
		team = -1      # 散修共用一份
	if _streak_mats.has(team):
		return _streak_mats[team]
	var col := LONER["col"] as Color
	if team >= 0:
		col = SECTS[team]["col"]
	if _streak_shader == null:
		_streak_shader = Shader.new()
		_streak_shader.code = STREAK_SHADER
	var m := ShaderMaterial.new()
	m.shader = _streak_shader
	m.set_shader_parameter("col", col.lerp(Color.WHITE, 0.25))
	_streak_mats[team] = m
	return m


func alive_count() -> int:
	var n := 0
	for f: Node3D in fighters:
		if bool(f.call("is_alive")):
			n += 1
	return n
