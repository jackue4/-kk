extends Node3D
## 联机里别的玩家在自己这边的木偶（net.gd 创建）：方块小人 + 名牌 + 血条，按对方发来的状态插值移动、播同一套动作。
## 对各套战斗来说它就是一个普通的目标（和 air_foe.gd / raid_mob.gd 同一套接口），区别在于：
##   · 队友：不进索敌分组（锁不到），打在身上也不算（air_hit / receive_hit 返回 -1）；名牌是青色
##   · 别队的：进索敌分组，能打；打中后把这一下发给对方，由对方那边按正常受击结算，这里只管表现；名牌是红色
## 血量显示的是对方同步过来的值。
## 故意不写 class_name：用 preload 引用。

const VoxelHero := preload("res://scripts/voxel_hero.gd")
const SlimBar3D := preload("res://scripts/vivid/slim_bar_3d.gd")      # 2026-12-17 头顶小血条：圆润描边细条（同屏幕上的 slim_bar）
const HeroSkin := preload("res://scripts/hero_skin.gd")
const Rig := preload("res://scripts/fighter_rig.gd")
const Poses := preload("res://scripts/combat_poses.gd")
const UiStyle := preload("res://scripts/ui_style.gd")
const AwakenFx := preload("res://scripts/awaken_fx.gd")
const FlTune := preload("res://scripts/flight/fl_tune.gd")      # 2026-12-14 超能飞行（FL-01）：别人飞起来也趴平、烧起来
const FlFx := preload("res://scripts/flight/fl_fx.gd")
const FlImpactFx := preload("res://scripts/flight/fl_impact_fx.gd")
const HeroDefs := preload("res://scripts/hero_defs.gd")      # 2026-11-24 英雄系统：按对方的英雄建模型和兵器

const PerfFlags := preload("res://scripts/perf_flags.gd")
const Quality := preload("res://scripts/quality.gd")
const Beat := preload("res://scripts/perf_kit/pk_beat.gd")
const Truce := preload("res://scripts/boss_aid/ba_truce.gd")      # 2026-12-15 BA-01 Boss 战里玩家之间休战
const BODY_Y := 0.95

# 和斗法场用同样的分档。用距离平方判断，省去每个木偶每帧开方。
const LITE_POSE_DIST_SQ := [144.0, 900.0, 4225.0]          # 12 / 30 / 65 米
const LITE_POSE_EVERY := [1, 2, 4, 8]
const DESKTOP_POSE_DIST_SQ := [4900.0, 25600.0, 102400.0]   # 70 / 160 / 320 米
const DESKTOP_POSE_EVERY := [1, 1, 2, 3]

var net: Node
# SDK 复用外观与骨架，禁止加入旧联机目标组，不能触发抓取或伤害回调。
var room_mirror := false
# NET-01 房间版联机（net_v2/room_net.gd）建的木偶。和局域网的一样能打，只是插值、休战和死活按房间来的数据走。
var room_peer := false
var peer_id := 0
var player: Player            # 本机的主角
var display_name := "道友"
var mate := false
var hp := 100.0
var lv := 1
var realm_idx := 0
var st := 0
var flags := 0                # 位 0 正在连发飞剑 · 位 1 对波相持中 · 位 2 空着（原来是渡劫中，2026-12-10 删了）
var qi := Color(0.9, 0.95, 1.0)   # 气劲颜色（= 他那个境界的丝线色），对波特效用
var clash_their := 0.0        # 对波：对方累计顶了多少（他那边发来的）
var _push_t := 0.0
var hero_id := ""             # 对方的英雄（握手时报的，net.players[id]["hero"]；空 = 老规矩 / 御剑）
var _sword: Node3D = null     # 持剑的英雄（苍鸿）手里那把剑
var _down_k := 0.0            # 重伤倒地：趴下的程度（状态包位 4）
## 2026-11-26 化龙果实（状态包位 6 = 化龙中、位 7 = 神龙终结技）：半龙外形挂在 hero 上、整条神龙跟着木偶飞
const DRAGON_BODY := "res://scripts/heroes/dragon_body.gd"
## 2026-11-26 晚 上古传承（scripts/fruit_layer.gd 的 net_bits）：第 8 位（256）起 6 位 = 名录下标（哪一枚，外形脚本按它 def 的 look 找），
## 第 14 位 = 外形转觉醒配色（按槽觉醒：有技能觉醒了才转；新版本才发）。老版本只发 64 / 128 / 32 → 下标 0 → 当化龙、配色看 32
const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const INH_IDX := 63 << 8
const INH_AW := 1 << 14
## 2026-11-27 化龙二期 C 觉醒驭龙（dragon_rider.gd 的 net_bits）：128 + 第 15 位 = 驭龙中（22 米神龙），128 + 第 16 位 = 缩回人形中；只有 128 = 神龙降世
const RIDE_BIT := 1 << 15
const SHRINK_BIT := 1 << 16
## 2026-11-30 金刚佛掌：第 17 位（kit_fozhang.FORM_BIT）：def.look 的 set_form 在他身后立起法相。12-01 第三版起 = 神识压制的法相虚影在场（只画，不再放大受击框）
const FORM_BIT := 1 << 17
## 2026-12-02 凡阶 3C 接口（.claude/skills/inherit-forge/references/framework.md 第十一节）：第 18 位 = 隐身（传承 kit 的 net_bits 带上，白幽遁形）。
## 收到后木偶按离本机主角的距离淡掉：STEALTH_R 米外完全看不见、以内是 STEALTH_NEAR_A 的幽影；名牌 / 血条藏起；
## stealthed()（= 远处那种完全看不见）给 Proj.pick_target / 空战镜头锁定 / 小地图跳过他用（范围招照样打得中）。队友照样看得见（幽影）。
## 老版本不认这一位 = 照常画（不报错）
const STEALTH_BIT := 1 << 18
const STEALTH_R := 4.5
const STEALTH_NEAR_A := 0.3
const STEALTH_MATE_A := 0.45
var _st_a := 1.0              # 现在木偶画多实（1 = 原样）
var _st_far := false          # 隐身中而且在 STEALTH_R 外
const RIDE_LEN := 22.0
const FIN_LEN := 16.0         # = kit_dragon.SL_LEN
## 2026-12-17 VH-01 载具：第 19 位 = 开着车（20~26 位 = 哪辆 / 涂装 / 氮气 / 漂移，vehicle/vh_ctl.gd 的 BIT）
const VEH_BIT := 1 << 19
var _veh: Node3D = null
var _dr_bits := 0             # 上一包的 64 / 128 / 32 / 下标 / 觉醒配色 / 驭龙那几位（边沿检测）
var _dr_serp: Node3D = null
var _dr_shrink := false       # 神龙正在缩回人形（缩完再放出人身）
var _dr_yaw := 99.0           # 神龙：上一帧速度的偏航（99 = 没在动）
var _dr_yr := 0.0             # 　　　偏航速度（转弯侧倾用）

var visual: Node3D
var hero: VoxelHero
var rig: Rig
var _tag: Label3D
var _bar: MeshInstance3D
var _to := Vector3.ZERO
var _yaw := 0.0
var _vel := Vector3.ZERO
var _got := false
var _pose_n := -1
var _flash := 0.0
var _phase := 0.0
var _pose_lod_phase := -1    # 斗法场 AI 自己初始化并由导演分档，保留 -1 以免再降一次。
var _pose_dt := 0.0
var _rig_dt := 0.0
var _blade_e := -1.0         # 已经写进剑身的亮度
var _stale := 0.0
var _awake_fx: AwakenFx
## 2026-11-21 PvP 锁定描边：本机主角当前锁定的是我（别队的真人、活着、在场）时，身上一圈红色轮廓（VoxelHero.set_lock_outline）。
## 「锁定」和游戏里已有的几种锁一致（current_lock）：镜头锁定 > 空战交战目标 > 空战准星自动锁到的（HUD 准星变暖色那个）> 地面近战交战目标。
## 队友不进索敌分组、永远不描；自己、AI、怪不是这个脚本，碰不到。换目标 / 解锁淡出 LOCK_OUT 秒；倒下 / 掉线 / 换成队友当帧清掉；离场随节点一起释放
const LOCK_IN := 0.1
const LOCK_OUT := 0.08
static var outline_off := false   # 自检截「改之前」的对照图用：true = 不描
static var pvp_rules := true      # 真人对打的规则（2026-11-23）；自检的旧规则对照把它关掉（和 air_melee.gd 的 pvp_legacy 一起）
var _lock_k := 0.0
static var _lk_frame := -1
static var _lk_node: Node3D = null


func _ready() -> void:
	# 散列实例 ID 后取各档周期的公倍数，避免成批建木偶时相近的 ID 挤在同一帧。
	_pose_lod_phase = posmod(hash(get_instance_id()), 24)
	if not room_mirror:
		add_to_group("remote_players")      # 2026-12-01 法诀斗法：飞来的法术画面按最近的木偶分敌友（fj_cast.ghost_team）
	visual = Node3D.new()
	add_child(visual)
	# 2026-11-24：按对方的英雄建模型（握手时报过，net.players[对方]["hero"]）；没报的（老包 / 英雄系统关着）还是主角默认那个
	var hid := ""
	if net != null:
		var pl: Variant = net.get("players")
		if pl is Dictionary and (pl as Dictionary).has(peer_id):
			hid = str(((pl as Dictionary)[peer_id] as Dictionary).get("hero", ""))
	var hd := HeroDefs.def_of(hid)
	hero = VoxelHero.new({}, true, false, realm_idx, HeroSkin.hero_key(str(hd.get("skin", ""))) if not hd.is_empty() else HeroSkin.player_key())
	visual.add_child(hero)
	rig = Rig.new(hero, Node3D.new(), 1.0, 0.0, 0.5)
	rig.cur = Poses.get_pose("f_idle")
	# 联机木偶由同步层更新，没有旧网络身份，省去重复的换装、血条和字体初始化。
	if room_mirror:
		_room_tune()
		return
	_apply_hero(hid)
	if room_peer:
		_room_tune()
	_bar = SlimBar3D.make(1.1, 0.085, Color("39c27a"), Color("9be36b"))
	_bar.position.y = 2.3
	add_child(_bar)
	_tag = Label3D.new()
	_tag.font = (load("res://scripts/vivid/vk.gd") as GDScript).call("title")      # 2026-12-08 晴空漫画风：得意黑 + 粗墨边
	_tag.font_size = 40
	_tag.pixel_size = 0.006
	_tag.outline_size = 13
	_tag.outline_modulate = Color("161a26")
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.no_depth_test = true
	_tag.position.y = 2.6
	add_child(_tag)
	visible = false
	_refresh()
	# 描边 / 觉醒用的几个着色器：手机 / 网页那套渲染第一次画到才现编（一个要一秒上下），
	# 低境界没在载入时预热过的话，趁对方刚进场先编好，别等锁上他的那一下才卡
	AwakenFx.prime(self)


## 他那边暴气觉醒了（net.gd 收到 air_awaken 时调）：这边也给他描边，元婴以上加身周的空间波动，持续 secs 秒
func awaken_fx(secs: float) -> void:
	if hero == null:
		return
	if _awake_fx == null:
		_awake_fx = AwakenFx.new()
		_awake_fx.hero = hero
		_awake_fx.body = hero
		_awake_fx.hidden_fn = func() -> bool: return not is_visible_in_tree()
		add_child(_awake_fx)
	_awake_fx.start(secs, realm_idx, qi)
	if is_visible_in_tree():
		(load("res://scripts/qi_fx.gd") as GDScript).call("burst", global_position + Vector3(0.0, 0.95, 0.0), qi, 0.8)      # 他那边灵气爆开


## 2026-11-24 REG（F_mgr 请求）：他那边觉醒提前结束了（net.gd 看到状态包位 5 从有到无）——描边 / 空间波动按原来的渐隐收掉
func awaken_stop() -> void:
	if _awake_fx != null and is_instance_valid(_awake_fx):
		_awake_fx.left = 0.0


## 名字 / 队伍变了：队友退出索敌分组，别队的加进去
func set_info(info: Dictionary, is_mate: bool) -> void:
	display_name = str(info.get("name", "道友"))
	mate = is_mate
	if hero != null:
		_apply_hero(str(info.get("hero", "")))
	if room_peer:
		_truce = Truce.blocks(peer_id) or bool(net.call("truced", peer_id))      # 刚进场就要对，晚一帧准星就咬上去了
	_foe_groups()
	_refresh()


## 在不在「能打的目标」那两个组里：同队的、正在休战的（2026-12-15 BA-01：Boss 战里 / 打完 10 秒内）都不在 —— 招不会锁到他、也不会被他挡走
var _truce := false
var _truce_t := 0.0

func _foe_groups() -> void:
	var off := mate or _truce
	for g: String in ["air_foes", "swordsmen"]:
		if off and is_in_group(g):
			remove_from_group(g)
		elif not off and not is_in_group(g):
			add_to_group(g)


func _tick_truce(dt: float) -> void:
	_truce_t -= dt
	if _truce_t > 0.0 or peer_id == 0:
		return
	_truce_t = 0.2
	var on := Truce.blocks(peer_id) or room_peer and bool(net.call("truced", peer_id))
	if on != _truce:
		_truce = on
		_foe_groups()


## 2026-11-24 英雄系统：换成对方英雄的模型、兵器（持剑的英雄手里一直拿着剑）
func _apply_hero(id: String) -> void:
	if id == hero_id and (id != "" or _sword == null):
		return
	hero_id = id
	_blade_e = -1.0
	var d := HeroDefs.def_of(id)
	var key := HeroSkin.hero_key(str(d.get("skin", ""))) if not d.is_empty() else HeroSkin.player_key()
	if hero.set_skin(key):
		rig.refit()
		_dr_bits = 0      # 换了皮：半龙外形下一包重新挂
		if room_peer and _bar != null:
			_room_tune()      # 皮肤那份换新了，逐帧跟随的开关要重设
	if bool(d.get("blade_always", false)):
		if _sword == null:
			_sword = preload("res://scripts/blade_flow.gd").make(d.get("sword_glow", Color(0.45, 0.85, 1.0)) as Color, realm_idx)      # 2026-12-04 剑 = 时空裂隙刀 + 流光
			var bm := _sword.get_meta("blade_mat") as StandardMaterial3D
			bm.albedo_color = d.get("sword_col", Color(0.86, 0.9, 0.95)) as Color
			bm.emission_energy_multiplier = 0.9
			rig.set_weapon(_sword, 1.0, -0.375, preload("res://scripts/blade_flow.gd").tip_of(_sword))      # 和 player_melee.gd 的剑一个握法
			if _sword.has_method("set_float"):
				_sword.call("set_float", self)      # 刀悬在身边
	elif _sword != null:
		rig.set_weapon(Node3D.new(), 1.0, 0.0, 0.5)
		_sword = null


## 他现在是不是重伤倒地（英雄档的重伤，状态包位 4）——不是空战里被砸进地里那种（那个是 is_downed，坠地追击用）
## 状态包里那 6 位 code = 名录下标 + 1（fruit_layer.net_bits）那枚传承的外形脚本（def 的 look；不认识 / 未开放 / 老版本没发的 0 → 化龙的 dragon_body.gd）
static func _dbody(code := 0) -> GDScript:
	var path := DRAGON_BODY
	var idx := code - 1
	if idx >= 0 and idx < InhDefs.ROSTER.size():
		var lk := str(InhDefs.get_def(str(InhDefs.ROSTER[idx]["id"])).get("look", ""))
		if lk != "":
			path = lk
	if ResourceLoader.exists(path):
		var s: Variant = load(path)
		if s is GDScript:
			return s as GDScript
	return null


## 外形转不转觉醒配色：新版本（下标位非 0）看第 14 位，老版本看觉醒位 32
static func _look_aw(b: int) -> bool:
	return (b & INH_AW) != 0 if (b & INH_IDX) != 0 else (b & 32) != 0


## 状态包里传承那几位的边沿：位 6 起 = 挂外形（化龙 = 半龙），落 = 摘；觉醒配色跟着换；位 7 起 = 人身藏起来换终结形态（整条神龙），落 = 还原；
## 下标变了（换了一枚传承，正常不会在传承中发生）= 摘掉旧的、挂上新的
func _dragon_sync() -> void:
	if hero == null:
		return
	var b := flags & (32 | 64 | 128 | INH_IDX | INH_AW | RIDE_BIT | SHRINK_BIT | FORM_BIT)
	if b == _dr_bits:
		return
	var was := _dr_bits
	_dr_bits = b
	var db := _dbody((b & INH_IDX) >> 8)
	var aw := _look_aw(b)
	var half := (b & 64) != 0
	var swap := half and (was & 64) != 0 and (b & INH_IDX) != (was & INH_IDX)
	if swap:
		var db0 := _dbody((was & INH_IDX) >> 8)
		if db0 != null and db0.has_method("detach_half"):
			db0.call("detach_half", hero, 0.0)
	if half and ((was & 64) == 0 or swap):
		if db != null and db.has_method("attach_half"):
			db.call("attach_half", hero, aw)
	elif not half and (was & 64) != 0:
		var db1 := _dbody((was & INH_IDX) >> 8)
		if db1 != null and db1.has_method("detach_half"):
			db1.call("detach_half", hero, 0.25)
	elif half and aw != _look_aw(was):
		if db != null and db.has_method("set_half_aw"):
			db.call("set_half_aw", hero, aw)
	# 金刚佛掌的法相（传承中才认；传承收了 detach_half 会把法相一起散掉）
	var form := half and (b & FORM_BIT) != 0
	if form != (((was & 64) != 0) and (was & FORM_BIT) != 0) or (form and aw != _look_aw(was)):
		if db != null and db.has_method("set_form"):
			db.call("set_form", hero, form, aw)
	var full := (b & 128) != 0
	var ride := (b & (RIDE_BIT | SHRINK_BIT)) != 0
	if full and (was & 128) == 0:
		hero.visible = false
		_dr_shrink = false
		if db != null and db.has_method("make_serpent") and Vfx.root != null and is_instance_valid(Vfx.root):
			# 2026-11-27：驭龙 22 米 / 神龙降世 16 米（原来一律 10 米）；身子沿速度方向（带俯仰）排开，没在动就按朝向
			var s: Variant = db.call("make_serpent", RIDE_LEN * 0.2 if ride else FIN_LEN)
			if s is Node3D:
				_dr_serp = s as Node3D
				Vfx.root.add_child(_dr_serp)
				if _dr_serp.has_method("set_saddle"):
					_dr_serp.call("set_saddle", false)
				if _dr_serp.has_method("set_look"):
					_dr_serp.call("set_look", true, 0.0)
				if _dr_serp.has_method("reset"):
					var f := _vel.normalized() if _vel.length() > 3.0 else Basis(Vector3.UP, visual.rotation.y) * Vector3.FORWARD
					_dr_serp.call("reset", center(), f)
				if ride:
					_dr_serp.create_tween().tween_property(_dr_serp, "length_m", RIDE_LEN, 0.8).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)      # 从人身上长出来
	elif full and _dr_serp != null and is_instance_valid(_dr_serp):
		if (b & SHRINK_BIT) != 0 and (was & SHRINK_BIT) == 0:
			# 驭龙结束：盘着缩回人形（0.8 秒；本机那边缩完才清 128）
			_dr_shrink = true
			var sn := _dr_serp
			var tw := sn.create_tween()
			tw.tween_property(sn, "length_m", 1.0, 0.75).set_ease(Tween.EASE_IN)
			if sn.has_method("fade"):
				var t2 := sn.create_tween()
				t2.tween_interval(0.5)
				t2.tween_callback(func() -> void:
					if is_instance_valid(sn):
						sn.call("fade", 0.05, 0.25, false))
		elif (b & RIDE_BIT) != 0 and (was & (RIDE_BIT | 128)) == 128:
			_dr_serp.set("length_m", RIDE_LEN)      # 神龙形态里转成驭龙（少见）：换成驭龙的长度
	elif not full and (was & 128) != 0:
		hero.visible = true
		if _dr_serp != null and is_instance_valid(_dr_serp):
			if _dr_shrink:
				_dr_serp.queue_free()      # 已经缩成一点了
			elif _dr_serp.has_method("fade"):
				_dr_serp.call("fade", 0.0, 0.3)
			else:
				_dr_serp.queue_free()
		_dr_serp = null
		_dr_shrink = false


func _exit_tree() -> void:
	if _dr_serp != null and is_instance_valid(_dr_serp):
		_dr_serp.queue_free()
	_dr_serp = null


# ---------- 2026-11-30 化龙三期 §五（工作者 G）：神龙降世的索敌吞咬 ----------
## 本机的驭龙把他叼在嘴里（kit_dragon.gulp_hold_tick 每帧给龙嘴的位置）：画面上贴在龙嘴上，放开后照常追他那边发来的位置
var _pin_on := false
var _pin := Vector3.ZERO


func dragon_pin(center_pos: Vector3) -> void:
	_pin_on = true
	_pin = center_pos
	global_position = center_pos - Vector3(0.0, BODY_Y, 0.0)


func dragon_unpin() -> void:
	_pin_on = false
	_to = global_position
	_vel = Vector3.ZERO


func dragon_pinned() -> bool:
	return _pin_on


## 他（化成神龙的那个人）的龙嘴在哪：我被他叼住时（air_melee.dragon_hold）每帧把自己贴到这里。和 dragon_rider.hold_pos 同一个式子；
## 他这边没有神龙（状态包里 128 掉了 / 还没建出来）就退回他身前
func dragon_mouth() -> Vector3:
	if _dr_serp != null and is_instance_valid(_dr_serp) and _dr_serp.has_method("head_xf"):
		var xf := _dr_serp.call("head_xf") as Transform3D
		return xf.origin - xf.basis.z * 0.5 - xf.basis.y * 0.35
	return center() + Basis(Vector3.UP, visual.rotation.y) * Vector3(0.0, 0.0, -2.0)


func hero_downed() -> bool:
	return (flags & 16) != 0


## 我（本机主角）招架了他这一下（air_melee._parry_counter 调）：告诉他，他那边自己硬直 0.5 秒（net.gd 的 _hit_res）
func notify_parried() -> void:
	if net != null and not mate and net.has_method("send_hit_res"):
		net.call("send_hit_res", peer_id, 3, center())


## 「元婴期 第2层」：境界 + 这个境界里的第几层（修为等级 lv 减去前面境界的 LV_PER_REALM 级；lan_presence 的名单也用）
static func realm_tag(realm: int, level: int) -> String:
	var r := clampi(realm, 0, Realm.count() - 1)
	return "%s %d 级" % [Realm.LIST[r]["name"], maxi(level - r * LV_PER_REALM, 1)]


const LV_PER_REALM := 10     # 2026-12-10 LV-90：3 → 10；= progression.gd / raid_data.gd 的 LV_PER_REALM（不 preload，免得木偶脚本拖上数值表）


func _refresh() -> void:
	if _tag == null:
		return
	# 2026-11-25 主干解耦：英雄的数值跟境界走了，名牌照老规矩写境界和层（有英雄再带上英雄名）
	var who := display_name if hero_id == "" else "%s · %s" % [display_name, HeroDefs.hero_name(hero_id)]
	_tag.text = "%s%s · %s" % ["【队友】" if mate else "", who, realm_tag(realm_idx, lv)]
	_tag.modulate = UiStyle.JADE.lightened(0.2) if mate else Color(1.0, 0.45, 0.4)
	_bar.layers = 1 if mate else 0      # 2026-12-08 敌对玩家的血改挂目标牌（scripts/vivid/target_tag.gd），头顶红条不画；队友的照旧


func push_state(pos: Vector3, yaw: float, state: int, realm: int, hp_v: float, pose: String, pose_n: int, level: int, vel: Vector3,
		flag_bits: int) -> void:
	flags = flag_bits
	_dragon_sync()
	if room_peer:
		_room_push(pos, state, hp_v, vel)
	_to = pos
	_yaw = yaw
	_vel = vel
	st = state
	hp = hp_v
	_stale = 0.0
	if level != lv or realm != realm_idx:
		lv = level
		realm_idx = realm
		qi = Realm.line_color(Realm.LIST[clampi(realm, 0, Realm.count() - 1)])
		hero.set_look(realm)
		if _sword != null and _sword.has_method("set_tier"):
			_sword.call("set_tier", preload("res://scripts/blade_flow.gd").tier_of(realm))
		_refresh()
	if not _got:
		_got = true
		global_position = pos
		visible = true
	if pose_n != _pose_n:
		_pose_n = pose_n
		if pose != "" and Poses.has_seq(pose):
			rig.play(pose)
			# 先前隔帧攒的时间属于上一招，新收到的动作从这一包开始计时。
			_rig_dt = 0.0
			rig.w_up = 1.0
			rig.w_leg = 1.0
			rig.w_up_target = 1.0
			rig.w_leg_target = 1.0


## 2026-12-14 超能飞行（FL-01，本机那套见 scripts/flight/fl_ctl.gd）：别人在飞（st == 2）而且有速度 → 超人式趴平、一拳在前；
## 速度够了身前烧起来（同一个 fl_fx.gd，热度按他的段位和同步来的速度现算，不另发包）
var _fl_k := 0.0
var _fl_heat := 0.0
var _fl_dir := Vector3.FORWARD
var _fl_fx: Node3D
var _fl_st := -1      # 上一帧他的状态（-1 = 还没看过）：起飞蹬地 / 砸地 / 落地那一下的画面按状态变化放（2026-12-14 FL-02，不另发包）


func _fly_show(dt: float) -> void:
	var spd := _vel.length()
	if st != _fl_st:
		if _fl_st >= 0 and visible and visual.visible:
			if _fl_st == 0 and (st == 1 or st == 2):
				FlImpactFx.takeoff(global_position, realm_idx, true)
			elif _fl_st == 4 and st == 0:
				FlImpactFx.slam(global_position, realm_idx, FlTune.punch(realm_idx))
			elif _fl_st == 2 and st == 0:
				FlImpactFx.land(global_position, realm_idx, 0.4)
		_fl_st = st
	var on := (st == 2 or st == 4) and visible and hero.visible and _down_k <= 0.0
	if spd > 4.0:
		# 几乎同向或正好反向时求不出转轴，slerp 会一直报错
		var to := _vel / spd
		var turn := _fl_dir.dot(to)
		if turn > 0.9995 or turn < -0.9995:
			_fl_dir = to
		else:
			_fl_dir = _fl_dir.slerp(to, 1.0 - exp(-10.0 * dt)).normalized()
	_fl_k = move_toward(_fl_k, 1.0 if on and spd > 6.0 else 0.0, dt * 3.2)
	var want := 0.0
	if on:
		var r: Dictionary = Realm.LIST[clampi(realm_idx, 0, Realm.count() - 1)]
		want = FlTune.heat_for(realm_idx, spd / maxf(float(r["speed"]), 28.0), float(r["boost"]))
		if st == 4:
			want = float(FlTune.tier(realm_idx)["heat"]) * 0.7      # 俯冲砸地：烧着下去（同本机）
	_fl_heat = move_toward(_fl_heat, want, (FlTune.HEAT_UP if want > _fl_heat else FlTune.HEAT_DOWN) * dt)
	if _fl_k > 0.0 and _down_k <= 0.0:
		var k := _fl_k * _fl_k * (3.0 - 2.0 * _fl_k)
		hero.rotation.x = -(PI * 0.5 - asin(clampf(_fl_dir.y, -1.0, 1.0))) * 0.94 * k
		hero.position.y += 0.45 * k
		hero.arm_r.rotation.x = lerpf(hero.arm_r.rotation.x, 3.0, k)
		hero.arm_l.rotation.x = lerpf(hero.arm_l.rotation.x, -0.3, k)
		hero.leg_l.rotation.x = lerpf(hero.leg_l.rotation.x, -0.06, k)
		hero.leg_r.rotation.x = lerpf(hero.leg_r.rotation.x, -0.2, k)
		hero.head.rotation.x = lerpf(hero.head.rotation.x, 0.9, k)
	if _fl_heat > 0.02 and _fl_fx == null:
		_fl_fx = FlFx.new()
		add_child(_fl_fx)
	if _fl_fx != null:
		_fl_fx.call("drive", dt, center(), _fl_dir, _fl_heat, realm_idx, spd, on)
	if hero.has_method("set_fly_outline"):
		hero.set_fly_outline(_fl_k, (FlTune.pal(realm_idx)[2] as Color).lerp(FlTune.pal(realm_idx)[1] as Color, 0.25), 0.026)      # FL-04：细亮边（同 fl_ctl.gd）


func _process(dt: float) -> void:
	# 同步层已经算好本帧位移，动画只消费累计路程，不重复预测或写入角色坐标。
	if room_mirror:
		if is_visible_in_tree() and _stride_time > 0.0:
			_room_pose(_stride_time, _stride_length)
			_stride_time = 0.0
			_stride_length = 0.0
		return
	if not _got:
		return
	_stale += dt
	_tick_truce(dt)
	visible = _stale < 3.0   # 三秒没消息（掉线前的空档）：先藏起来
	_tick_stealth(dt)
	# 朝同步来的位置追，带一点速度外推，动作不发涩
	var want := _to + _vel * minf(_stale, 0.15)
	if _pin_on:
		want = _pin - Vector3(0.0, BODY_Y, 0.0)      # 三期 §五：被本机的驭龙叼在嘴里（他那边发来的位置先不理）
		global_position = want
		_stale = minf(_stale, 1.0)
	elif room_peer:
		_room_follow(dt)
	else:
		global_position = global_position.lerp(want, 1.0 - exp(-14.0 * dt)) if global_position.distance_to(want) < 30.0 else want
	var yaw0 := visual.rotation.y
	if absf(angle_difference(yaw0, _yaw)) > 0.0002:
		visual.rotation.y = lerp_angle(yaw0, _yaw, 1.0 - exp(-12.0 * dt))
	if _lod:
		_tick_lock(dt)
		return
	var flat := Vector2(_vel.x, _vel.z).length()
	# 步态相位随实际速度积分；只跳过摆姿势，不能连位置、朝向和战斗反馈也跳过。
	_phase += dt * flat * 1.4
	_pose_dt += dt
	_rig_dt += dt
	var every := _pose_every()
	if _room_lite and every < 4 and _fl_heat <= 0.02 and HeroSkin.off_view(self, 4.0) and Time.get_ticks_msec() >= room_focus_until:
		every = 4      # 在画面外：四帧摆一次，转进画面马上恢复。身上烧着火的照旧（火尾可能还在画面里）
	if every == 1 or (Engine.get_process_frames() + _pose_lod_phase) % every == 0:
		_apply_pose(_pose_dt, _rig_dt, flat)
		if _room_lite:
			hero.stream_step(_pose_dt)
			hero.skin.tick(_pose_dt, every >= 4)
		_pose_dt = 0.0
		_rig_dt = 0.0
	if _sword != null:
		var be := 4.0 if (flags & 32) != 0 else 0.9      # 觉醒（剑心通明）：剑身发光
		if be != _blade_e:
			_blade_e = be
			(_sword.get_meta("blade_mat") as StandardMaterial3D).emission_energy_multiplier = be
	_flash = maxf(_flash - dt * 7.0, 0.0)
	hero.set_flash(maxf(_flash, 0.2 + 0.14 * sin(_clk() * 24.0)) if protected() else _flash)
	if not _open_cued and _open_hit - _clk() <= 0.16:
		_open_cued = true
		if not mate and _open_hit - _clk() > -0.1:
			Vfx.glint(center() + Basis(Vector3.UP, visual.rotation.y) * Vector3(0.25, 0.25, -0.7), Color.WHITE.lerp(qi, 0.4), 1.1)
	SlimBar3D.set_k(_bar, hp / 100.0)      # 斗法场 AI（brawl_fighter）不挂头顶条：_bar 为空，set_k 自己判空
	if _dr_serp != null and is_instance_valid(_dr_serp) and _dr_serp.has_method("drive"):
		# 神龙（终结技 / 驭龙）：龙头跟着他飞，身子沿走过的轨迹（朝向 / 俯仰自然跟速度走）；
		# 2026-11-27：龙头往速度方向领先一点（网络包之间插值时头不发涩），转弯时按偏航速度往弯里侧倾（同本机的驭龙）
		var hv := Vector3(_vel.x, 0.0, _vel.z)
		var bank := 0.0
		if hv.length() > 2.0:
			var yaw := atan2(-hv.x, -hv.z)
			if _dr_yaw < 90.0:
				_dr_yr = lerpf(_dr_yr, wrapf(yaw - _dr_yaw, -PI, PI) / maxf(dt, 1e-3), 1.0 - exp(-6.0 * dt))
			_dr_yaw = yaw
			bank = clampf(-_dr_yr * 0.28, -0.55, 0.55)
		else:
			_dr_yaw = 99.0
			_dr_yr = 0.0
		var up := Vector3.UP.rotated(hv.normalized(), bank) if hv.length() > 2.0 else Vector3.UP
		_dr_serp.call("drive", center() + _vel.limit_length(60.0) * 0.05, up)
		# 三期 §五：我（本机主角）正被他叼着 —— 他的龙这一帧刚摆好，同一帧把我贴到龙嘴上（不然俯冲那段快，差一帧就是好几米）
		if player != null and is_instance_valid(player) and player.air != null and player.air.has_method("dragon_held_by") 				and bool(player.air.call("dragon_held_by", self)):
			player.air.call("grab_hold", dragon_mouth())
	if (flags & VEH_BIT) != 0 or _veh != null:
		_veh = (load("res://scripts/vehicle/vh_ghost.gd") as GDScript).call("tick", self, _veh, dt)
	_tick_lock(dt)


func _pose_every() -> int:
	if _pose_lod_phase < 0:
		return 1
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return 1
	var d2 := camera.global_position.distance_squared_to(global_position)
	var edges := LITE_POSE_DIST_SQ if Vfx.lite else DESKTOP_POSE_DIST_SQ
	var intervals := LITE_POSE_EVERY if Vfx.lite else DESKTOP_POSE_EVERY
	for i in edges.size():
		if d2 < edges[i]:
			return intervals[i]
	return intervals[3]


func _apply_pose(dt: float, rig_dt: float, flat: float) -> void:
	var grounded := st == 0
	var flying := st == 2 or st == 3 or st == 1
	var downed := (flags & 16) != 0
	if grounded and rig.time() > 0.6 and not downed:
		# 地面上没在出招：收回站姿，让走路循环接管
		rig.w_up_target = 0.0
		rig.w_leg_target = 0.0
	if downed:
		rig.w_up_target = 1.0      # 重伤倒地：趴着（姿势 hd_down 由状态包的姿势名带过来）
		rig.w_leg_target = 1.0
	hero.animate(dt, _phase, clampf(flat / 6.0, 0.0, 1.0), false, flying)
	rig.update(rig_dt)
	rig.apply(rig_dt)
	_down_k = move_toward(_down_k, 1.0 if downed else 0.0, dt * 4.0)
	if _down_k > 0.0:
		# 重伤趴下（叠在 rig.apply 摆好的姿势上：它刚写过 hero.position = 跳跃抬高 / 跨步下沉，这里只加不覆盖）
		var dk := _down_k * _down_k * (3.0 - 2.0 * _down_k)
		hero.rotation.x = -1.42 * dk
		hero.position.y += 0.28 * dk
	elif hero.rotation.x != 0.0 and _fl_k <= 0.0:
		hero.rotation.x = 0.0      # 刚起身：趴下的转角归零（之后这里不再碰 hero 的变换 —— 2026-11-24 修复核 combat-10：不倒地时别覆盖姿势的抬高 / 下沉）
	_fly_show(dt)


# ---------- 隐身（第 18 位，2026-12-02 凡阶 3C）----------

## 隐身中、而且离本机主角 STEALTH_R 米外：自动瞄准 / 镜头锁定 / 小地图都当他不在
func stealthed() -> bool:
	return _st_far


func _tick_stealth(dt: float) -> void:
	if _gone or _lod:
		return
	var on := (flags & STEALTH_BIT) != 0
	if not on and _st_a >= 1.0:
		_st_far = false
		return      # 平时：什么都不做
	var d := 0.0
	if player != null and is_instance_valid(player):
		d = player.center().distance_to(center())
	_st_far = on and not mate and d > STEALTH_R
	var want := 1.0
	if on:
		want = STEALTH_MATE_A if mate else (STEALTH_NEAR_A if d <= STEALTH_R else 0.0)
	_st_a = move_toward(_st_a, want, dt * 4.0)
	visual.visible = _st_a > 0.01
	_tag.visible = _st_a >= 0.999 or mate
	if _bar != null:
		_bar.visible = _st_a >= 0.999 or mate
	if visual.visible:
		_ghost_alpha(visual, _st_a)      # 每帧重刷：隐身中才挂上来的外形件也跟着淡


static func _ghost_alpha(root: Node, a: float) -> void:
	if root is GeometryInstance3D:
		(root as GeometryInstance3D).transparency = clampf(1.0 - a, 0.0, 1.0)
	for c in root.get_children():
		_ghost_alpha(c, a)


# ---------- PvP 锁定描边 ----------

## 本机主角此刻锁定的目标（同一帧里所有远程玩家共用一次结果）
static func current_lock(p: Player) -> Node3D:
	var f := Engine.get_process_frames()
	if f != _lk_frame:
		_lk_frame = f
		_lk_node = _find_lock(p)
	return _lk_node if is_instance_valid(_lk_node) else null


static func _usable(n: Variant) -> bool:
	# 先判有效：锁着的人掉线 / 离场后，镜头锁定、交战目标会指着已经释放的对象（对它用 is 会报错）
	if n == null or not is_instance_valid(n) or not (n is Node3D):
		return false
	var n3 := n as Node3D
	return n3.is_inside_tree() and (not n3.has_method("is_alive") or bool(n3.call("is_alive")))


static func _find_lock(p: Player) -> Node3D:
	if p == null or not is_instance_valid(p) or not p.is_inside_tree():
		return null
	var cam := p.cam
	if cam != null and _usable(cam.lock):
		return cam.lock
	if p.st == Player.St.AIR:
		if p.air != null and p.air.engaged() and _usable(p.air.target):
			return p.air.target
		if p.caster != null:
			var t: Node3D = p.caster.aim_target()
			if _usable(t):
				return t
	elif cam != null and _usable(cam.focus):
		return cam.focus
	return null


func _tick_lock(dt: float) -> void:
	var live := not mate and is_alive() and not outline_off
	var want := 1.0 if live and player != null and current_lock(player) == self else 0.0
	var k := 0.0 if not live else move_toward(_lock_k, want, dt / (LOCK_IN if want > _lock_k else LOCK_OUT))
	if k != _lock_k:
		_lock_k = k
		hero.set_lock_outline(k)


func lock_outline_k() -> float:
	return _lock_k


# ---------- 被怪打 ----------

## 别人名下的怪追着这个玩家打中了（raid_mob.gd 调，怪在我这边模拟）：发给他本人结算
func mob_hit(dmg: float, dir: Vector3, mob: Node3D = null, heavy := false) -> void:
	_flash = 0.7
	if net != null and mob != null:
		net.send_mob_attack(peer_id, int(mob.get("net_id")), dmg, heavy, dir)


# ---------- 飞剑对波（和 air_foe.gd 同一套接口，结果靠网络对账） ----------

func is_volleying() -> bool:
	return not mate and (flags & 1) != 0


func volley_active() -> bool:
	return is_volleying()


## 我朝他连发飞剑：告诉他一声（他那边会亮预警，可以接波）
func on_volley_incoming(_p: Node3D) -> void:
	# 2026-11-23 修：连发期间这个函数每秒被调一次（air_caster.gd 的 _tick_channel），以前每次都发一遍预警 ——
	# 对面每秒被时停一回、预警窗口不断续上（窗口里我的飞剑不算伤害），连发一整轮他几乎不掉血，屏幕还一直卡。
	# 现在一轮连发只在起手时预警一次；窗口过了飞剑照常打，他只要我还在连发随时能点「剑」接波
	var now := _clk()
	var fresh := now - _volley_seen > 1.6 or not pvp_rules
	_volley_seen = now
	if not mate and net != null and fresh:
		net.send_clash(peer_id, 3, 0.0)


func clash_origin() -> Vector3:
	return center() + Basis(Vector3.UP, visual.rotation.y) * Vector3(0.0, 0.2, -0.95)


func clash_power() -> float:
	return 0.0


## 我这边进了对波：叫他也进
func clash_begin() -> void:
	clash_their = 0.0
	if net != null:
		net.send_clash(peer_id, 0, 0.0)


func clash_end(_player_won: bool) -> void:
	pass


## 我累计顶了多少（每秒发十来次）
func net_clash_push(v: float) -> void:
	var now := Time.get_ticks_msec() * 0.001
	if now - _push_t >= 0.08 and net != null:
		_push_t = now
		net.send_clash(peer_id, 1, v)


## 我这边判了胜负（只有做主的一方判）
func net_clash_end(i_won: bool) -> void:
	if net != null:
		net.send_clash(peer_id, 2, 1.0 if i_won else 0.0)


# ---------- 目标接口（三套战斗共用） ----------

## 是玩家：飞剑打过来不追踪
func is_player() -> bool:
	return true


func is_alive() -> bool:
	return _got and hp > 0.0 and visible


func is_hostile() -> bool:
	return not mate and not _truce


func is_broken() -> bool:
	return false


func is_airborne() -> bool:
	return st != 0


func is_downed() -> bool:
	return false


func is_launched() -> bool:
	# 2026-11-23 真人对打：他那边正被打飞（状态包的位 3），或者我刚把他打飞、状态还没同步过来。
	# 有了这个，打真人也走「追击」那套规矩（耗灵力、一套最多三次），不再是免费冲过去接着打
	return pvp_rules and not mate and not protected() and ((flags & 8) != 0 or _clk() < _launch_until)


func velocity() -> Vector3:
	return _vel


func center() -> Vector3:
	return global_position + Vector3(0.0, BODY_Y, 0.0)


func aim_point() -> Vector3:
	return center()


func hit_radius() -> float:
	return 0.0      # 2026-12-01 佛掌第三版：第 17 位改成「法相虚影在场」（只是画面），不再放大受击框


func blade_hand() -> Vector3:
	return center()


func blade_tip() -> Vector3:
	return center() + Basis(Vector3.UP, visual.rotation.y) * Vector3(0.0, 0.0, -1.0)


func chip_colors() -> Array:
	return [VoxelHero.W, VoxelHero.W2, VoxelHero.T, VoxelHero.S]


func hp_ratio() -> float:
	return hp / 100.0


func posture_ratio() -> float:
	return 0.0


func state_name() -> String:
	return "队友" if mate else ("腾空" if st != 0 else "对峙")


func begin_deathblow() -> void:
	pass


func deathblow_hit(_dir: Vector3) -> void:
	pass


func _send(info: Dictionary) -> int:
	if mate or not is_alive() or net == null or net.raid == null or Truce.blocks(peer_id):
		return -1
	if room_peer and bool(net.call("truced", peer_id)):
		return -1
	if protected():
		return -1       # 真人对打：他在起身 / 受身 / 脱身后的保护里，打不到（air_melee.gd 那边算打空）
	if float(info.get("sup", 0.0)) > 0.0 and float(info.get("dmg", 0.0)) <= 0.0:
		# 2026-12-01 神识压制（佛掌 R）：只压制、没有伤害 —— 不过关卡的伤害换算 / 封顶 / 跳字，直接发给他（命中包的附加表带秒数）
		if net.has_method("send_hit"):
			net.send_hit(peer_id, info)
		return 0
	# 2026-11-23 修：飞剑 / 法术的命中包里 launch 是个数（spell_projectile.gd 的 hurt 填的 0.0），原样发过去会被当成「击飞」——
	# 对面每挨一柄飞剑都被打飞 0.75 秒（护体也按重击算、单手拨不开），连发一轮人就一直在翻滚，对波的预警一过就再也接不了波。
	# 只有拳脚的 fwd / up / down 才是击飞
	var lk: Variant = info.get("launch", "")
	if not (lk is String) or not ["fwd", "up", "down"].has(lk):
		if pvp_rules:      # （自检的旧规则对照里不修，照原样发）
			info = info.duplicate()
			info["launch"] = ""
	elif pvp_rules:
		_launch_until = _clk() + 0.3
	_flash = 1.0
	net.raid.net_deal_hit(self, peer_id, info)
	return 0


## 空战拳脚
func air_hit(_attacker: Node3D, info: Dictionary) -> int:
	return _send(info)


## 地面近战 / 飞剑 / 法术
func receive_hit(_attacker: Node3D, info: Dictionary) -> int:
	var i := info.duplicate()
	i["ranged"] = true
	if player != null and player.hero_id != "":
		i["heavy"] = false      # 2026-11-24 英雄档：飞剑 / 剑气 / 点射打真人只给轻硬直（不把人打飞、护体按轻击扣）
	return _send(i)


# ---------- 真人对打：保护 / 起手预告（2026-11-23，规则见 air_moves.gd 的「真人对打」） ----------

var _prot_until := 0.0        # 他的起身保护到什么时候（本机时钟，秒）
var _launch_until := 0.0      # 我刚把他打飞：他那边的状态同步过来之前，先当他在飞
var _open_hit := -10.0        # 他正从远处朝我近身出手：这一下预计什么时候判定（本机时钟）
var _open_cued := true
var _volley_seen := -10.0     # 上一次我朝他连发（on_volley_incoming）是什么时候
var _open_mute := 0.0         # 刚瞬身躲开了他这一下：这之前他再报的起手预告都不理


static func _clk() -> float:
	return Time.get_ticks_msec() * 0.001


## 真人玩家的木偶（air_melee.gd 据此套用真人对打的规则）
func pvp_peer() -> int:
	return peer_id


## 他在起身 / 受身 / 脱身后的保护里（或刚瞬身）：打不到，打上去算打空
func protected() -> bool:
	return not mate and _clk() < _prot_until


## 他那边进了保护（sec 秒；0 = 他出手了，保护结束）。net.gd 的 _pvp 转过来
func net_protect(sec: float) -> void:
	_prot_until = _clk() + sec if sec > 0.0 else 0.0
	if sec > 0.0:
		_launch_until = 0.0


## 他朝我近身出手了：lead 秒后判定。判定前拳上闪一下（_process）；主角的瞬身窗口照 time_to_hit 走。
## 2026-12-11 真人斗法没有瞬移了，木偶不再硬挪到 _pos（他动身时的位置），照位置同步走
func net_opener(lead: float, _pos: Vector3) -> void:
	if _clk() < _open_mute:
		return
	_open_hit = _clk() + lead
	_open_cued = false
	if player != null and not mate:
		player.air.note_threat(self)      # 主角进入交战（架势、镜头、触屏按钮的提示都看这个）


## 本机主角刚瞬身躲开了他这一下（air_melee.gd 的 _vanish_counter 调）：这一下到此为止，别再按又瞬一次
func on_vanished() -> void:
	_open_hit = -10.0
	_open_cued = true
	_open_mute = _clk() + 0.7      # 冲过来的一下会报两回（动身时估一个、到位时报准的）：后一回别再把圈点亮


## 他这一下起手还有多久打到我（和 air_foe.gd 的同名接口一个意思）；没在起手、离得远、主角不在空战时为 INF
func time_to_hit() -> float:
	if mate or player == null or player.st != Player.St.AIR or player.dead:
		return INF
	var left := _open_hit - _clk()
	if left < -0.08 or left > 1.5 or center().distance_to(player.center()) > 14.0:
		return INF
	return maxf(left, 0.0)


# ---------- NET-01 房间版联机 ----------

## 房间里的包近处每秒 15 次、远处 4 次，路上还有抖动。做法：按最后一包的位置和速度往前推，
## 新包到时把「屏幕上的位置和新推算差多少」记成 _err，再慢慢收到 0。这样包距多长都不会一顿一顿，也不会一直落后。
const LEAD_MAX := 0.6
var _err := Vector3.ZERO
var _since := 0.0          # 最近一次真有新位置到现在多久
var _gap := 1.0 / 15.0     # 他的包平均隔多久
var _gone := false         # 他倒下了，身子收着，等复活
var _lod := false          # 太远：身子由合批低模画，这里只留位置和受击


func _room_spot() -> Vector3:
	var v := _vel
	if st == 0:
		v.y = 0.0      # 在地上走，别把台阶那一下外推成飞起来
	return _to + v * minf(_since, clampf(_gap * 1.6, 0.15, LEAD_MAX))


## push_state 换掉 _to / _vel 之前调
func _room_push(pos: Vector3, state: int, hp_v: float, vel: Vector3) -> void:
	if not _got:
		_since = 0.0
		if hp_v <= 0.0:
			_room_gone(true, false)
	else:
		# 他还没报新位置，房间把上一份又发了一遍：接着往前推，不当新包
		var again := pos.is_equal_approx(_to) and vel.is_equal_approx(_vel) and vel.length_squared() > 0.25
		if not again:
			var shown := global_position
			_gap = lerpf(_gap, clampf(_since, 0.03, 0.5), 0.25)
			_since = 0.0
			_to = pos
			_vel = vel
			st = state
			_err = shown - _room_spot()
			if _err.length() > maxf(30.0, vel.length() * 0.6) or not visible:
				_err = Vector3.ZERO      # 传送、复活、断了一阵再出现：直接到位
		if (hp_v <= 0.0) != _gone:
			_room_gone(hp_v <= 0.0, true)


func _room_follow(dt: float) -> void:
	_since += dt
	_err *= exp(-dt / clampf(_gap, 0.07, 0.25))
	var at := _room_spot() + _err
	if at.distance_squared_to(global_position) > 1.0e-6:      # 站着不动的不重写
		global_position = at


func _room_gone(on: bool, show_fx: bool) -> void:
	_gone = on
	if on:
		if show_fx and visible and visual.visible and not _lod:
			Vfx.glitch_death(visual)      # 和本机主角陨落同一套画面
		visual.visible = false
	else:
		visual.visible = not _lod
		_st_a = 1.0
		if show_fx and visible and not _lod:
			Vfx.reappear(_to + Vector3(0.0, BODY_Y, 0.0), qi)
	if _tag != null:
		_tag.visible = not on
	if _bar != null:
		_bar.visible = not on


func room_gone() -> bool:
	return _gone


## 换成远处低模 / 换回来（net_v2/room_crowd.gd）
func room_lod(on: bool) -> void:
	if on == _lod:
		return
	_lod = on
	visual.visible = not on and not _gone
	if on:
		if _fl_fx != null:
			_fl_fx.queue_free()
			_fl_fx = null
		_fl_heat = 0.0
		_fl_st = -1
	else:
		_pose_dt = 0.0
		_rig_dt = 0.0


func room_tag(on: bool) -> void:
	if _tag != null and _st_a >= 1.0 and not _gone:
		_tag.visible = on


## 觉醒那一下的画面是会丢的，中途进图的人也没赶上：状态里还写着觉醒中就补上，时间到了还没收就续着
func room_awake() -> void:
	if _lod or _gone:
		return
	if _awake_fx == null or _awake_fx.left <= 0.0:
		awaken_fx(3.0)
	elif _awake_fx.left < 1.0:
		_awake_fx.left = 1.0


# 旧式联机有玩家、装备、飞行、计时器等外部状态。仅复用房间单一皮肤的空手镜像；
# 红线等画面会跨帧保存对象引用，哪怕效果现在不可见，借出去过的对象也不能变成另一个人。
var room_fx_borrowed := false


func room_park() -> bool:
	if not room_mirror or room_fx_borrowed or net != null or peer_id != 0 or player != null \
			or hero_id != "" or _sword != null or _awake_fx != null or _fl_fx != null \
			or get_child_count() != 1 or visual.get_child_count() != 1 or not hero.visible \
			or hero.skin == null or hero.skin_key() != HeroSkin.player_key() or hero.look != 0 \
			or rig.holder.get_child_count() != 1 or rig.weapon.get_child_count() != 0 \
			or not rig.remap.is_empty() or not get_incoming_connections().is_empty() \
			or tree_exiting.has_connections() or tree_exited.has_connections():
		return false
	# 远处骨骼仍有独立处理，单纯隐藏会让空闲池继续计算姿势。
	hide()
	process_mode = Node.PROCESS_MODE_DISABLED
	return true


func room_reuse() -> void:
	# 每帧至多复用一个。重置放在取出时，避免整批离场的同步步重算所有骨骼。
	transform = Transform3D.IDENTITY
	visual.transform = Transform3D.IDENTITY
	visual.show()
	if _st_a < 1.0:
		_ghost_alpha(visual, 1.0)
	_st_a = 1.0
	_st_far = false
	_stride_time = 0.0
	_stride_length = 0.0
	_pose_dt = 0.0
	_phase = 0.0
	_fl_st = -1
	rig.last_name = ""
	rig.play_n = 0
	rig.w_up_target = 0.0
	rig.w_leg_target = 0.0
	rig.w_up = 0.0
	rig.w_leg = 0.0
	rig.snap(Poses.get_pose("f_idle"))
	hero.transform = Transform3D.IDENTITY
	hero._t = 0.0
	hero._move = 0.0
	hero._stream = 0.0
	hero.animate(0.0, 0.0, 0.0, false, false)
	hero.skin.reset_room_pose()
	_pose_at = 0
	room_focus_until = 0
	process_mode = Node.PROCESS_MODE_INHERIT
	show()


var _room_lite := false       # 手机档的镜像：骨骼只在关节重摆的那一帧跟一次
var _pose_near := 1           # 近处、没在跟本人交手的人隔几帧摆一次
var _pose_at := 0             # 下一次该摆姿势的帧号
var room_focus_until := 0     # 正在跟本人交手 / 被本人锁定：到这个时刻（毫秒）为止每帧都摆。main 写


# 骨骼原来自己每帧走一遍，关节没重摆的帧全是白算。原生包（桌面渲染）照旧，--pf182-baseline 退回原样。
func _room_tune() -> void:
	if hero.skin == null or PerfFlags.baseline("PF-182", OS.get_cmdline_user_args()):
		return
	if not bool(Quality.value("peer_shadow", not Vfx.lite)):
		hero.skin.set_cast(false)
	if not Vfx.lite:
		return
	_room_lite = true
	_pose_near = maxi(int(Quality.value("peer_pose_near", 1)), 1)
	hero.skin.manual = true
	hero.skin.set_process(false)
	hero.set_process(false)


# PF-182 这一帧有几个镜像要摆姿势、自己排第几。上一帧的人数定这一帧隔多久摆，座位错开，免得挤在同一帧
static var _seat_frame := -1
static var _seat_n := 0
static var _crowded := 0
var _seat := 0


func _count_seat() -> void:
	var f := Engine.get_process_frames()
	if f != _seat_frame:
		_crowded = _seat_n if f - _seat_frame == 1 else 0
		_seat_frame = f
		_seat_n = 0
	_seat = _seat_n
	_seat_n += 1


var _stride_time := 0.0
var _stride_length := 0.0


# 只消费镜像位移以驱动步态，远处沿用现成的姿势分档。
## 正式房的隐身。是否隐身由房间公布，淡多少只看离本机主角多远，和 _tick_stealth 同一组数。
func room_veil(on: bool, distance: float, delta: float) -> void:
	if not on and _st_a >= 1.0:
		_st_far = false
		return
	_st_far = on and distance > STEALTH_R
	_st_a = move_toward(_st_a, (0.0 if _st_far else STEALTH_NEAR_A) if on else 1.0, delta * 4.0)
	visual.visible = _st_a > 0.01
	if visual.visible:
		_ghost_alpha(visual, _st_a)


func room_stride(delta: float, distance: float) -> void:
	if not room_mirror or rig == null:
		return
	_stride_time += delta
	_stride_length += distance


func _room_pose(delta: float, distance: float) -> void:
	_phase += distance * 1.4
	_pose_dt += delta
	var every := _pose_every()
	if _room_lite:
		var slot := _pose_lod_phase
		if Beat.slow():
			_count_seat()
		if Time.get_ticks_msec() < room_focus_until:
			every = 1
		else:
			if every == 1:
				every = _pose_near
			# 慢机：身边人一多就轮着摆，一帧摆五个上下。位置照样每帧走，只是手脚换得慢一点；近处最多隔三帧
			if _crowded > 5:
				every = mini(every + ceili(_crowded / 5.0) - 1, every * 3)
				slot = _seat
			if every < 4 and _fl_heat <= 0.02 and HeroSkin.off_view(self, 4.0):
				every = 4      # 在画面外：四帧一次，转进画面马上恢复
		# 远处站着的人隔帧才有步幅，按帧号整除会一直错开、再也摆不到，所以记「下一次到期」
		var now := Engine.get_process_frames()
		if every > 1 and now < _pose_at and _pose_at - now <= every:
			return
		_pose_at = now + every - (now + slot) % every
		_apply_pose(_pose_dt, _pose_dt, distance / maxf(delta, 0.001))
		hero.stream_step(_pose_dt)
		hero.skin.tick(_pose_dt, every >= 4)
		_pose_dt = 0.0
		return
	if every == 1 or (Engine.get_process_frames() + _pose_lod_phase) % every == 0:
		_apply_pose(_pose_dt, _pose_dt, distance / maxf(delta, 0.001))
		_pose_dt = 0.0
