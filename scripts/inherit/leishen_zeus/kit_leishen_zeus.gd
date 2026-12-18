extends "res://scripts/inherit/kit_inherit.gd"
## 上古传承「雷神宙斯」的技能脚本（2026-12-07，帝阶；设计 _tasks/inherit/leishen_zeus/DESIGN.md v2 第十二节）。
## fruit_layer 吃下去时把 player.kit 换成它（节点名 LeishenZeusKit），air_melee._layer_moves = def_leishen_zeus.DEF.moves。
##
## 这个文件是「通用分发器 + 核心状态」，招式内容全在模块里（lz_m1 / lz_charge / lz_blink / lz_anchor / lz_skills / lz_sky / lz_final，
## 都是 RefCounted、_init(kit, player)）。**模块作者不用改这个文件**：框架的每个钩子都按固定顺序转给模块的同名函数（有就调）。
## 只 preload 叶子 lz_ids.gd；模块和画面脚本一律 load()（别人正在改的文件一时编译不过不连累这里）；lz_final / lz_cine 用到才读。
##
## 一、每帧（_tick）固定顺序：延时队列 → ledger → 闪现回充 → blink.tick → 主矛状态机 → m1 → charge → skills → sky → final → anchor → 外形的 FORM 同步。
##     模块的 tick(dt, rdt)：dt = 这一帧（招式时间轴 / 位移再过一遍 kit.cdt()），rdt = 真实秒（按键时机 / 档位 / 寿命）。
## 二、钩子 → 模块函数（顺序见 lz_ids 的 ORDER_*；「第一个」= 按顺序问、第一个给出有效结果的算数）：
##     _cast(i, aw)            → skills.cast(i, aw) -> bool；觉醒 R → final.cast(i, aw) -> bool
##     press(i) / release(i)   → 模块 press(i) -> bool（true = 吞掉这一下：终结操控中再按 R = 提前掷）/ release(i)
##     _layer_fx               → on_fx(tag, phase, id, data)（招式归属的模块先收，其余模块也收）
##     _layer_proj             → on_proj(kind, id, t) -> bool（归属模块先，true = 接了）
##     m1_press / m1_release / m1_chain / on_charge_release(k, kind) → 同名（lz_m1 一写上 m1_press，kit 的 m1_press 就一律返回 true、
##                               m1_chain 兜底 ["lz48_m1a"]、on_charge_release 一律 true；别的模块的 m1_press 返回 true = 吞掉这一下，如终结操控中按攻 = 掷）
##     blink_press / jump_press → 同名 -> bool（第一个 true）
##     drive_move(dt, want)    → drive(dt, want) -> Variant（第一个 Vector3）
##     cam_req()               → cam() -> Dictionary（final > m1 > charge > skills > blink > sky 第一个非空）
##     hurt_hook(src, info)    → hurt(src, info) -> Variant（第一个非空 Dictionary：{"res": n} / {"info": {...}}）
##     btn_text / btn_act / btn_ring / touch_text → 同名（第一个非空；缺省：「飞」= 跳、「攻」按主矛状态出字）
##     attack_locked / blink_locked → locked_attack() / locked_blink()（任何一个 true）
##     move_k()                → 同名（取最小）
##     觉醒开 / 关              → awaken(on: bool)
##     吃 / 结束                → begin() / clear()（clear 必须幂等：自己的节点、镜头、计时全收）
##     被外部打断（挨打 / 被抓 / 倒地 / 死的那一帧，kit 统一看 air.state）→ cancel()；慢动作 kit 同时替你放掉
##     主矛状态变了 / 模块之间的广播 → on_event(ev, data)（"spear" = {from, to, why, host, pos}）
##     static remote_fx(off, pos, dir, roll, col) -> bool（按 lz_ids.FX_OWNER 分发，off = 偏移）· static warm_nodes() -> Array
## 三、公开函数（模块只许调这些 + kit_base / kit_inherit 现成的 units / blast / trench / floor_y / alt / stick / stick_dir / m1_held / finish_all）：
##     主矛：spear_state() · spear_set(state, host, pos, opts) · spear_node() · spear_pos() · spear_info() · spear_keep(sec) · hand_pos()
##     场上：anchors() · shades() · volley(target, point) · add_rod(pos, size, life) · hold_life(on) / life_held()
##     目标：target_or_aim(opts) · is_real(e) · reals_near(r) · foes() · seg_targets(a, b, r, skip) · area_targets(c, r, skip)
##     命中：hit(e, info) · sweep(a, b, r, info, skip, first_only) · area(c, r, info, skip) · para(e, sec_pve, sec_pvp, kind)
##     时间：after(sec, fn, real) · rdt() · cdt() · now() · slowmo(low, hold, ramp) / slowmo_end(ramp)
##     其它：fx_send(off, pos, dir, roll) · aw() · fx_root() · vfx(fn, args) / post(fn, args) / node_script(name) ·
##          ask(mod, fn, args) / emit(ev, data) · cam_dist(米) · cam_locked() · dash_total()
## 四、发布版碰已释放对象整页崩：存下来的敌人 / 节点一律 WeakRef，用前 IDS.ok(x)；延时只走 after()（带 _gen，传承结束全作废）。
## 号段 2440~2469（lz_ids.FX_*）。故意不写 class_name。

const IDS := preload("res://scripts/inherit/leishen_zeus/lz_ids.gd")

var ledger: RefCounted = null     # lz_ledger（走查可以直接读）
var sent := {}                    # 自检：发过哪些画面号 {偏移: 次数}
var last_hit := {}                # 自检：上一次 hit() 的明细 {res, u, u2, k, para, para_k, real} / {res: -1, why: "chip"}
var eats := 0                     # 这一局吃了几次（第二轮运镜 ×0.6、头三次提示这类按它算）

var _mods := {}                   # 模块名 -> RefCounted（载不进来的记 null）
var _m1_has := false              # lz_m1 写了 m1_press（= M1 归传承了）
var _evs: Array = []              # 延时队列 [剩几秒, _gen, Callable, 是不是真实时间]
var _rdt := 0.0
var _cdt := 0.0
var _now := 0.0                   # 吃下去以来的真实秒
var _fx_root: Node3D = null
var _slow_mine := false
var _life_hold := false
var _dash_bonus := 0.0            # 觉醒多出来的那一格闪现
var _hop_t := -1.0                # 空战按跳的短升：升了多久（按 drive_move 的 dt 走，和位移同一个步长；-1 = 没在升）
var _hop_age := 0.0               # 这一跳按下多久了（真实秒；招式接管了位移、drive_move 没被问到时靠它收掉）
var _form_sent := false
var _hand_own := false            # 外形脚本不管背后那把矛：kit 自己养一个悬着的节点
var _was_down := false            # 上一帧是不是在挨打 / 倒地（进这个状态的那一帧给各模块发 cancel()）

# 主矛
var _sp := 0                      # IDS.SP_*
var _sp_t := 0.0                  # 进这个状态多久了（真实秒）
var _sp_away := 0.0               # 离手多久了（真实秒；hold_life 时不走）
var _sp_keep := 0.0               # 这么久内不自动回手（S2 冲的路上）
var _sp_idle := 0.0               # FLYING：多久没人更新位置了
var _sp_host: WeakRef = null
var _sp_pos := Vector3.ZERO
var _sp_dir := Vector3.DOWN
var _sp_hang := false
var _sp_serial := 0               # 第几次插到敌人身上（lz_m1 靠它管「一次插矛只能袭一次」）
var _sp_para := 0.0
var _sp_node: WeakRef = null      # 世界里的矛节点（画面；不在手时才有，或 _hand_own）
var _sp_tear: WeakRef = null      # 悬空时钉着的那道小裂隙
var _pend := {}                   # PENDING：{hp, n, para}
var _hp_mark: Array = []          # hit() 出手前记一笔 [目标 id, 当时的血, 第几帧]：同一帧里「先 hit 再 spear_set」时 PENDING 拿它当血量基线
var _ret := {}                    # RETURNING：{from, t, dur, kind, u, seen, last, vis}


# ================================================================ 模块

func _mod(n: String) -> RefCounted:
	return _mods.get(n) as RefCounted


## 要用这个模块（没读过就现在读、建出来）；载不进来返回 null
func _need(n: String) -> RefCounted:
	if _mods.has(n):
		return _mods[n] as RefCounted
	var m: RefCounted = null
	var gs := IDS.scr(n)
	if gs != null:
		var o: Variant = gs.new(self, player)
		if o is RefCounted:
			m = o
	_mods[n] = m
	if n == "m1" and m != null and m.has_method("m1_press"):
		_m1_has = true
	return m


func _mcall(n: String, fn: String, args: Array = []) -> Variant:
	var m := _mod(n)
	if m == null or not m.has_method(fn):
		return null
	return m.callv(fn, args)


func _each(order: Array, fn: String, args: Array = []) -> void:
	for n: String in order:
		_mcall(n, fn, args)


## 按顺序问，第一个返回 true 的算数
func _any(order: Array, fn: String, args: Array = []) -> bool:
	for n: String in order:
		var r: Variant = _mcall(n, fn, args)
		if r is bool and bool(r):
			return true
	return false


## 叫某个模块的函数（模块之间说话走这里；懒加载的模块会被读进来）。模块不在 / 函数没写 = null
func ask(mod: String, fn: String, args: Array = []) -> Variant:
	if _need(mod) == null:
		return null
	return _mcall(mod, fn, args)


## 广播给所有模块的 on_event(ev, data)
func emit(ev: String, data: Dictionary = {}) -> void:
	_each(IDS.ORDER_ALL, "on_event", [ev, data])


# ================================================================ 软调用口（画面）

func vfx(fn: String, args: Array = []) -> Variant:
	return IDS.soft("vfx", fn, args)


func post(fn: String, args: Array = []) -> Variant:
	return IDS.soft("post", fn, args)


## 画面 / 模块脚本（"spear" "shade" "tear" "rod" "look" "cine" …，名字见 lz_ids.SCRIPTS）；载不进来 = null
func node_script(n: String) -> GDScript:
	return IDS.scr(n)


## 挂特效的节点：传承结束半秒后整根释放。传承没开时退回 Vfx.root（特效自带寿命）
func fx_root() -> Node:
	if _fx_root != null and is_instance_valid(_fx_root) and not _fx_root.is_queued_for_deletion():
		return _fx_root
	if not HeroFx.ok():
		return null
	if not _fruit_on():
		return Vfx.root
	var r := Node3D.new()
	r.name = "Lz48Fx"
	Vfx.root.add_child(r)
	_fx_root = r
	return r


func _drop_root() -> void:
	var r := _fx_root
	_fx_root = null
	if r == null or not is_instance_valid(r) or r.is_queued_for_deletion():
		return
	r.name = "Lz48FxOut"
	var tw := r.create_tween()
	tw.tween_interval(0.5)
	tw.tween_callback(r.queue_free)


# ================================================================ 时间

## 真实秒（按键时机 / 蓄力档位 / 寿命 / S5 凝矛用它；慢动作里照走）
func rdt() -> float:
	return _rdt


## 战斗时钟（招式时间轴 / 位移；顿帧时为 0）
func cdt() -> float:
	return _cdt


## 吃下去以来的真实秒
func now() -> float:
	return _now


## 延时：sec 秒后调 fn（real = 按真实时间，缺省按战斗时钟）。带 _gen：传承结束 / 重新吃都作废。lambda 里只攥 WeakRef
func after(sec: float, fn: Callable, real := false) -> void:
	_evs.append([maxf(sec, 0.0), _gen, fn, real])


func _run_after() -> void:
	if _evs.is_empty():
		return
	var due: Array = []
	var k := 0
	while k < _evs.size():
		var ev: Array = _evs[k]
		ev[0] = float(ev[0]) - (_rdt if bool(ev[3]) else _cdt)
		if float(ev[0]) <= 0.0:
			due.append(ev)
			_evs.remove_at(k)
		else:
			k += 1
	for ev: Array in due:
		if int(ev[1]) != _gen:
			continue
		var fn: Callable = ev[2]
		if fn.is_valid():
			fn.call()


## 子弹时间（经这里调：被打断 / 传承结束时 kit 会替你收掉）
func slowmo(low: float, hold_sec: float, ramp: float) -> void:
	Combat.slowmo(low, hold_sec, ramp)
	_slow_mine = true


func slowmo_end(ramp := 0.07) -> void:
	if _slow_mine:
		Combat.slowmo_release(ramp)
	_slow_mine = false


## 冻结锚点 / 雷影的寿命、挂起主矛的自动回手（终结升空那一刻开，结束时关）
func hold_life(on: bool) -> void:
	_life_hold = on


func life_held() -> bool:
	return _life_hold


# ================================================================ 生命周期

func on_fruit_begin() -> void:
	super.on_fruit_begin()
	_clear_all()
	_now = 0.0
	eats += 1
	if ledger == null:
		var ls := IDS.scr("ledger")
		if ls != null:
			ledger = ls.new() as RefCounted
	for n: String in IDS.MODS:
		if not IDS.MODS_LAZY.has(n):
			_need(n)
	var aw_now := _look_aw()
	IDS.soft("look", "attach_half", [player, aw_now])
	var lk := IDS.scr("look")
	_hand_own = lk == null or not lk.has_method("spear_of")
	if _hand_own:
		_sp_make()
		IDS.call_on(_sp_ref(), "hover", [player, IDS.SPEAR_HOVER_OFF])
	_form_sent = false
	_each(IDS.ORDER_ALL, "begin")
	fx_send(IDS.FX_EAT, player.global_position, Vector3.UP, IDS.roll(IDS.EAT_BEGIN, 0, aw_now))
	player.air.kit_move(IDS.MV_EAT, null, false, false)
	after(0.5, _warm_lazy, true)


func on_fruit_end() -> void:
	var c := player.global_position
	var aw_now := _look_aw()
	super.on_fruit_end()
	_clear_all()
	IDS.soft("look", "detach_half", [player, 0.25])
	fx_send(IDS.FX_EAT, c, Vector3.UP, IDS.roll(IDS.EAT_END, 0, aw_now))


## 换英雄 / 换装配：kit 要被释放了
func detach() -> void:
	_gen += 1
	_clear_all()
	if player != null and is_instance_valid(player):
		IDS.soft("look", "detach_half", [player, 0.0])


func _layer_awaken() -> void:
	if not _fruit_on():
		return
	var aw_now := _look_aw()
	IDS.soft("look", "set_half_aw", [player, aw_now])
	IDS.call_on(spear_node(), "set_aw", [aw_now])
	if aw_now:
		_need("sky")
		_mcall("sky", "awaken", [true])
		for n: String in IDS.ORDER_ALL:
			if n != "sky":
				_mcall(n, "awaken", [true])


func _layer_awake_end() -> void:
	_dash_bonus = 0.0
	if not _fruit_on():
		return
	IDS.soft("look", "set_half_aw", [player, false])
	IDS.call_on(spear_node(), "set_aw", [false])
	_each(IDS.ORDER_ALL, "awaken", [false])


## 全清（幂等）：各模块 clear、延时队列、主矛、慢动作、后处理、账本、特效根
func _clear_all() -> void:
	_each(IDS.ORDER_ALL, "clear")
	_evs.clear()
	_sp_reset()
	slowmo_end(0.05)
	IDS.soft("post", "clear", [])
	if IDS.peek("cine") != null:
		IDS.soft("cine", "clear", [])
	if ledger != null:
		ledger.call("clear")
	_drop_root()
	_life_hold = false
	_dash_bonus = 0.0
	_hop_t = -1.0
	_form_sent = false
	_was_down = false


## 登场演出期间把懒加载的模块 / 画面读进来（终结那一下不卡）
func _warm_lazy() -> void:
	for n: String in IDS.MODS_LAZY:
		_need(n)
	for n: String in IDS.WARM_LAZY:
		IDS.scr(n)


## 登场演出的自定义画面（def.cine_fx 指到这里；InheritCine 只在 kit 上找）
func cine_fx(cine: Variant) -> void:
	ask("final", "cine_fx", [cine])


# ================================================================ 每帧

func _tick(dt: float) -> void:
	if not _fruit_on():
		return
	_cdt = Combat.cdt(dt)
	_rdt = minf(dt / maxf(Engine.time_scale, 0.05), IDS.RDT_MAX)
	_now += _rdt
	_run_after()
	if ledger != null:
		ledger.call("tick", _rdt)
	_tick_dash(dt)
	var down := _down_now()
	if down and not _was_down:
		# 被外部打断（挨打 / 被抓 / 倒地 / 死）：各模块把手上的事收掉；慢动作 kit 替你放
		_each(IDS.ORDER_ALL, "cancel")
		slowmo_end(0.07)
		_hop_t = -1.0
	_was_down = down
	if _hop_t >= 0.0:
		_hop_age += _rdt
		if _hop_age >= IDS.JUMP_T + 0.35:
			_hop_t = -1.0
	for n: String in IDS.TICK_HEAD:
		_mcall(n, "tick", [dt, _rdt])
	_tick_spear()
	for n: String in IDS.TICK_TAIL:
		_mcall(n, "tick", [dt, _rdt])
	_sync_form()


## 这一帧是不是在挨打 / 被抓 / 倒地 / 死（= 手上的招肯定断了）
func _down_now() -> bool:
	if player.dead or player.is_downed():
		return true
	var a: Node = player.air
	var st: int = a.state
	return st == a.A.HURT or st == a.A.BLOWN or st == a.A.CRUSH or st == a.A.DOWN or st == a.A.GRABBED or st == a.A.DEAD


## 闪现回充 ×DASH_REGEN_K（player.gd 每帧 dash_n += dt / DASH_REGEN、封顶 DASH_MAX：这里补差额）；
## 觉醒 3 次上限：player.dash_n 满了以后回充流进 _dash_bonus（最多一格），player.dash_n 一有空位就倒回去 —— 合起来就是一个 3 格的池子
func _tick_dash(dt: float) -> void:
	var rate := dt / Player.DASH_REGEN
	var cap_extra := (IDS.DASH_CAP_AW - IDS.DASH_CAP) if aw() else 0.0
	if player.dash_n >= Player.DASH_MAX - 0.0001:
		_dash_bonus += rate * IDS.DASH_REGEN_K      # player 自己那份回充被封顶吃掉了：这里给全额
	else:
		player.dash_n = minf(player.dash_n + rate * (IDS.DASH_REGEN_K - 1.0), Player.DASH_MAX)
	_dash_bonus = clampf(_dash_bonus, 0.0, cap_extra)
	if _dash_bonus > 0.0 and player.dash_n < Player.DASH_MAX:
		var m := minf(_dash_bonus, Player.DASH_MAX - player.dash_n)
		player.dash_n += m
		_dash_bonus -= m


## 现在一共攒着几次闪现（含觉醒多出来的那格）
func dash_total() -> float:
	return player.dash_n + _dash_bonus


# ================================================================ 主矛状态机（DESIGN 第二节的转移表；只有 spear_set 能改）

func spear_state() -> int:
	return _sp


## 主矛现在在哪（在手 = 背后的悬停位；插在敌人身上 = 他的瞄准点）
func spear_pos() -> Vector3:
	if _sp == IDS.SP_HAND:
		return hand_pos()
	if _sp == IDS.SP_PENDING or _sp == IDS.SP_IN_FOE:
		var h := _sp_host_ref()
		if h != null:
			_sp_pos = Proj.aim_of(h)
	return _sp_pos


## 背后悬停位（矛的中点）
func hand_pos() -> Vector3:
	return player.center() - player.air._fwd() * IDS.SPEAR_BACK + Vector3.UP * IDS.SPEAR_UP


## 世界里的矛节点（画面用；可能是 null：判定和状态别依赖它）
func spear_node() -> Variant:
	var n := _sp_ref()
	if n != null:
		return n
	if _sp == IDS.SP_HAND:
		var ln: Variant = IDS.soft("look", "spear_of", [player])
		if IDS.ok(ln):
			return ln
	return null


## {state, name, pos, host, t, away, hang, serial, para, dir}（host 可能是 null）
func spear_info() -> Dictionary:
	return {"state": _sp, "name": str(IDS.SP_NAMES[_sp]), "pos": spear_pos(), "host": _sp_host_ref(), "t": _sp_t, "away": _sp_away,
		"hang": _sp_hang, "serial": _sp_serial, "para": _sp_para, "dir": _sp_dir}


## 这么久内（真实秒）不触发自动回手 / 超时（S2 起手时调：别在冲的路上矛自己飞走）
func spear_keep(sec: float) -> void:
	_sp_keep = maxf(_sp_keep, sec)


## 改主矛状态。state = IDS.SP_*；host = 插在谁身上（Variant，可空）；pos = 矛的位置（Vector3.INF = 不动）。返回改没改成。
##   · 同一个状态再 set = 只更新位置 / 宿主（lz_m1 的 FLYING 每帧这么报位置；opts.to 给了就让画面矛改飞向它）
##   · SP_IN_FOE + 真人宿主 = 自动先进 SP_PENDING，kit 等到正证据才转 IN_FOE、发 STICK；反证据 / 超时 → 掉在他脚下 IN_GROUND（opts.force = 跳过）
##   · SP_IN_GROUND：离地 ≤ SPEAR_HANG_H 自动贴到地面，否则钉在小裂隙上悬着（opts.hang 给了就按它、位置不动）
##   · SP_RETURNING：飞行记账归 kit。opts.kind = IDS.THROW_LINE / THROW_ARC / THROW_AUTO，opts.u = 路上的轻击底数（0 = 不判），opts.delay = 先原地抖多久
##   · opts 通用：dir 矛的朝向 · para 麻痹秒（写进 STICK）· to / from / speed（FLYING 的画面）· why（事件里带给模块）· quiet = 不发联机画面
## 表外的转移返回 false（lz_ids.SP_OK）。
func spear_set(state: int, host: Variant = null, pos: Vector3 = Vector3.INF, opts: Dictionary = {}) -> bool:
	if not _fruit_on() or state < 0 or state > IDS.SP_RETURNING:
		return false
	var h: Variant = host if IDS.ok(host) else null
	if state == IDS.SP_IN_FOE and h != null and is_real(h) and _sp != IDS.SP_PENDING and not bool(opts.get("force", false)):
		state = IDS.SP_PENDING
	if state == _sp:
		if pos.is_finite():
			_sp_pos = pos
		if h != null:
			_sp_host = weakref(h)
		if state == IDS.SP_FLYING:
			_sp_idle = 0.0
			if opts.has("to"):
				IDS.call_on(_sp_ref(), "retarget", [opts["to"]])
		return true
	if not (IDS.SP_OK[_sp] as Array).has(state):
		_st("sp_bad")
		return false
	if (state == IDS.SP_PENDING or state == IDS.SP_IN_FOE) and h == null and _sp_host_ref() == null:
		_st("sp_bad")
		return false
	_sp_apply(state, h, pos, opts)
	return true


func _sp_host_ref() -> Node3D:
	var h: Variant = _sp_host.get_ref() if _sp_host != null else null
	return h as Node3D if IDS.ok(h) and h is Node3D else null


func _sp_ref() -> Node3D:
	var n: Variant = _sp_node.get_ref() if _sp_node != null else null
	return n as Node3D if IDS.ok(n) and n is Node3D else null


func spear_len() -> float:
	return IDS.SPEAR_LEN_AW if aw() else IDS.SPEAR_LEN


func _sp_make() -> void:
	var n: Variant = IDS.soft("spear", "make", [fx_root(), spear_len(), aw()])
	if IDS.ok(n) and n is Node3D:
		(n as Node3D).global_position = hand_pos()
		_sp_node = weakref(n)
	else:
		_sp_node = null


## 离手：让世界里有一把矛节点（外形肯交就把背后那把直接接过来，否则新建一把）
func _sp_take() -> void:
	if _sp_ref() != null:
		return
	var n: Variant = IDS.soft("look", "take_spear", [player])
	if IDS.ok(n) and n is Node3D:
		_sp_node = weakref(n)
	else:
		_sp_make()


## 回手：矛节点交还给外形（或自己接着悬）
func _sp_give() -> void:
	var n := _sp_ref()
	if _hand_own:
		if n == null:
			_sp_make()
			n = _sp_ref()
		IDS.call_on(n, "hover", [player, IDS.SPEAR_HOVER_OFF])
		return
	_sp_node = null
	if n == null:
		return
	var lk := IDS.scr("look")
	if lk != null and lk.has_method("adopt_spear"):
		lk.call("adopt_spear", player, n)
	else:
		n.queue_free()


func _tear_close() -> void:
	var t: Variant = _sp_tear.get_ref() if _sp_tear != null else null
	_sp_tear = null
	if IDS.ok(t):
		if (t as Object).has_method("close_seq"):
			(t as Object).call("close_seq", 0.0)
		else:
			(t as Node).queue_free()


func _sp_apply(state: int, h: Variant, pos: Vector3, opts: Dictionary) -> void:
	var old := _sp
	var was := spear_pos()
	var quiet := bool(opts.get("quiet", false))
	var aw_now := aw()
	if old == IDS.SP_IN_GROUND:
		_tear_close()
	if old == IDS.SP_HAND:
		_sp_away = 0.0
		_sp_keep = 0.0
		_sp_take()
	_sp = state
	_sp_t = 0.0
	_sp_pos = pos if pos.is_finite() else was
	if opts.get("dir") is Vector3 and (opts["dir"] as Vector3).length_squared() > 0.0001:
		_sp_dir = (opts["dir"] as Vector3).normalized()
	var node := _sp_ref()
	match state:
		IDS.SP_HAND:
			_sp_host = null
			_sp_hang = false
			_pend = {}
			_ret = {}
			_sp_keep = 0.0
			_sp_give()
			if not quiet:
				fx_send(IDS.FX_STICK, was, _sp_dir, IDS.roll(IDS.STICK_HAND, 0, aw_now))
		IDS.SP_FLYING:
			_sp_host = null
			_sp_idle = 0.0
			if opts.get("to") is Vector3:
				var from: Vector3 = opts["from"] if opts.get("from") is Vector3 else _sp_pos
				IDS.call_on(node, "fly", [from, opts["to"], float(opts.get("speed", IDS.S1_SPEED)), Callable()])
		IDS.SP_PENDING:
			_sp_host = weakref(h)
			_sp_serial += 1
			_sp_para = float(opts.get("para", 0.0))
			var hp0 := _hp_of(h)
			if _hp_mark.size() == 3 and int(_hp_mark[0]) == (h as Object).get_instance_id() and int(_hp_mark[2]) == Engine.get_process_frames():
				hp0 = maxf(hp0, float(_hp_mark[1]))
			_pend = {"hp": hp0, "n": _play_n(h), "para": _sp_para}
			IDS.call_on(node, "stick_to", [h, _sp_pos, IDS.SPEAR_REAL_MAX])
		IDS.SP_IN_FOE:
			if h != null:
				_sp_host = weakref(h)
			var host := _sp_host_ref()
			if old != IDS.SP_PENDING:
				_sp_serial += 1
				_sp_para = float(opts.get("para", 0.0))
				IDS.call_on(node, "stick_to", [host, _sp_pos, IDS.SPEAR_REAL_MAX if is_real(host) else IDS.SPEAR_AWAY_MAX])
			_pend = {}
			if not quiet:
				fx_send(IDS.FX_STICK, _sp_pos, _sp_dir, IDS.roll(IDS.STICK_FOE, int(round(_sp_para * 10.0)), aw_now))
		IDS.SP_IN_GROUND:
			_sp_host = null
			_pend = {}
			var fy := floor_y(_sp_pos)
			if opts.has("hang"):
				_sp_hang = bool(opts["hang"])
			else:
				_sp_hang = _sp_pos.y - fy > IDS.SPEAR_HANG_H
				if not _sp_hang:
					_sp_pos.y = fy
			IDS.call_on(node, "stick_ground", [_sp_pos, _sp_dir, IDS.SPEAR_AWAY_MAX + 1.0])
			if _sp_hang:
				var half := _sp_dir * 0.8
				var tr: Variant = IDS.soft("tear", "make", [fx_root(), _sp_pos - half, _sp_pos + half, aw_now, {"small": true}])
				_sp_tear = weakref(tr) if IDS.ok(tr) else null
				IDS.call_on(tr, "open_seq", [90.0])
			if not quiet:
				var sub := IDS.STICK_DROP if bool(opts.get("drop", false)) else (IDS.STICK_HANG if _sp_hang else IDS.STICK_GROUND)
				fx_send(IDS.FX_STICK, _sp_pos, _sp_dir, IDS.roll(sub, 0, aw_now))
		IDS.SP_RETURNING:
			_sp_host = null
			_pend = {}
			_sp_hang = false
			var kind := clampi(int(opts.get("kind", IDS.THROW_AUTO)), IDS.THROW_LINE, IDS.THROW_AUTO)
			var to := hand_pos()
			var dist := was.distance_to(to)
			var dur := clampf(dist / IDS.RET_SPEED, IDS.RET_MIN, IDS.RET_AUTO_MAX if kind == IDS.THROW_AUTO else IDS.RET_MAX)
			if opts.has("dur"):
				dur = maxf(float(opts["dur"]), 0.02)
			var delay := float(opts.get("delay", IDS.RET_SHAKE if kind == IDS.THROW_ARC else 0.0))
			_sp_pos = was
			_ret = {"from": was, "t": -delay, "dur": dur, "kind": kind, "u": float(opts.get("u", 0.0)), "seen": {}, "last": was, "vis": false}
			if not quiet:
				fx_send(IDS.FX_THROW, was, to - was, IDS.roll(kind, int(IDS.RET_SPEED * 0.5), aw_now))
	_st("sp_%d" % state)
	emit("spear", {"from": old, "to": state, "why": str(opts.get("why", "")), "host": _sp_host_ref(), "pos": _sp_pos})


func _sp_reset() -> void:
	_tear_close()
	var n := _sp_ref()
	if n != null and (_sp != IDS.SP_HAND or _hand_own):
		n.queue_free()
	_sp_node = null
	_sp = IDS.SP_HAND
	_sp_t = 0.0
	_sp_away = 0.0
	_sp_keep = 0.0
	_sp_idle = 0.0
	_sp_host = null
	_sp_hang = false
	_sp_para = 0.0
	_pend = {}
	_ret = {}
	_hp_mark = []


static func _num(v: Variant, fb: float) -> float:
	return float(v) if (v is float or v is int) else fb


func _hp_of(h: Variant) -> float:
	return _num((h as Object).get("hp"), 0.0) if IDS.ok(h) else 0.0


func _play_n(h: Variant) -> int:
	if not IDS.ok(h):
		return -1
	var rig: Variant = (h as Object).get("rig")
	if rig == null or not is_instance_valid(rig):
		return -1
	return int(_num((rig as Object).get("play_n"), -1.0))


## 真人到底中没中：1 = 中了（血掉了 / 新播了受击姿势）· -1 = 没中（进了保护 / 新播了护体、拨开）· 0 = 还不知道
func _evidence(h: Variant) -> int:
	if not IDS.ok(h):
		return -1
	if (h as Object).has_method("protected") and bool((h as Object).call("protected")):
		return -1
	if _hp_of(h) < float(_pend.get("hp", 0.0)) - 0.01:
		return 1
	var n := _play_n(h)
	if n >= 0 and n != int(_pend.get("n", -1)):
		var rig: Variant = (h as Object).get("rig")
		var nm := str((rig as Object).get("last_name"))
		for p: String in IDS.EVID_NO:
			if nm.begins_with(p):
				return -1
		for p: String in IDS.EVID_YES:
			if nm.begins_with(p):
				return 1
	return 0


func _sp_return(why: String) -> void:
	_sp_apply(IDS.SP_RETURNING, null, Vector3.INF, {"kind": IDS.THROW_AUTO, "why": why})


func _tick_spear() -> void:
	if _sp == IDS.SP_HAND:
		return
	_sp_t += _rdt
	_sp_keep = maxf(_sp_keep - _rdt, 0.0)
	if not _life_hold:
		_sp_away += _rdt
	var free := _sp_keep <= 0.0 and not _life_hold      # 现在许不许自动回手
	match _sp:
		IDS.SP_FLYING:
			_sp_idle += _rdt
			if _sp_idle >= IDS.SPEAR_FLY_MAX:
				_sp_return("lost")
		IDS.SP_PENDING:
			var h := _sp_host_ref()
			var ev := _evidence(h)
			if ev > 0:
				_sp_apply(IDS.SP_IN_FOE, h, Proj.aim_of(h), {"why": "confirm"})
			elif ev < 0 or _sp_t >= IDS.PENDING_MAX:
				var p := Proj.aim_of(h) if h != null else _sp_pos
				p.y = floor_y(p)
				_sp_apply(IDS.SP_IN_GROUND, null, p, {"hang": false, "drop": true, "dir": Vector3.DOWN, "why": "deny" if ev < 0 else "timeout"})
		IDS.SP_IN_FOE:
			var h := _sp_host_ref()
			if h == null or not Proj.alive(h):
				_sp_return("host")
			else:
				_sp_pos = Proj.aim_of(h)
				if free:
					var real := is_real(h)
					if real and h.has_method("protected") and bool(h.call("protected")):
						_sp_return("protect")
					elif real and _sp_t >= IDS.SPEAR_REAL_MAX:
						_sp_return("real_max")
					elif _sp_away >= IDS.SPEAR_AWAY_MAX:
						_sp_return("away")
		IDS.SP_IN_GROUND:
			if free:
				if _sp_away >= IDS.SPEAR_AWAY_MAX:
					_sp_return("away")
				elif _sp_pos.distance_to(player.center()) > IDS.SPEAR_FAR:
					_sp_return("far")
		IDS.SP_RETURNING:
			_tick_return()


func _tick_return() -> void:
	var t := float(_ret.get("t", 0.0)) + _cdt
	_ret["t"] = t
	if t < 0.0:
		return
	var to := hand_pos()
	var from: Vector3 = _ret["from"]
	var dur := float(_ret["dur"])
	if not bool(_ret["vis"]):
		_ret["vis"] = true
		if _sp_ref() == null:
			_sp_make()      # 画面矛自己到寿命散了：补一把从原处飞回来
			if _sp_ref() != null:
				_sp_ref().global_position = from
		IDS.call_on(_sp_ref(), "recall", [player, from.distance_to(to) / maxf(dur, 0.02), Callable()])
	var k := clampf(t / dur, 0.0, 1.0)
	var p := from.lerp(to, k * k)
	if int(_ret["kind"]) == IDS.THROW_ARC:
		p += Vector3.UP * sin(PI * k) * minf(from.distance_to(to) * IDS.RET_ARC, IDS.RET_ARC_MAX)
	var u := float(_ret["u"])
	if u > 0.0:
		var last: Vector3 = _ret["last"]
		var seen: Dictionary = _ret["seen"]
		for e: Node3D in seg_targets(last, p, IDS.RET_HIT_R):
			var id := e.get_instance_id()
			if seen.has(id):
				continue
			seen[id] = true
			var info: Dictionary = (IDS.HIT["recall"] as Dictionary).duplicate()
			info["u"] = u
			info["dir"] = (p - last).normalized() if p.distance_squared_to(last) > 0.0001 else Vector3.UP
			hit(e, info)
		if _sp != IDS.SP_RETURNING:
			return      # 命中回调里有人把状态改了
	_ret["last"] = p
	_sp_pos = p
	if k >= 1.0:
		_sp_apply(IDS.SP_HAND, null, Vector3.INF, {"why": "return"})


## 外形的「主矛不在手」（第 17 位 = 远端 look.set_form）：本机在 tick 末尾统一同步
func _sync_form() -> void:
	var on := _sp != IDS.SP_HAND
	if on == _form_sent:
		return
	_form_sent = on
	IDS.soft("look", "set_form", [player, on, aw()])


# ================================================================ 场上的东西（雷桩归 lz_anchor、雷影归 lz_blink；这里只是口）

## 锚点 = 不在手的主矛（确认插上的 / 插地的）+ 所有雷桩：[{pos, kind: "spear" / "rod", ref, foe, id}]
##   spear：ref = 宿主节点（插地 = null）、foe = 是不是插在敌人身上；rod：ref / id / left 由 lz_anchor.list() 给
func anchors() -> Array:
	var out: Array = []
	if _sp == IDS.SP_IN_FOE or _sp == IDS.SP_IN_GROUND:
		out.append({"pos": spear_pos(), "kind": "spear", "ref": _sp_host_ref(), "foe": _sp == IDS.SP_IN_FOE, "id": 0})
	var rs: Variant = _mcall("anchor", "list")
	if rs is Array:
		out.append_array(rs)
	return out


## 场上的雷影（lz_blink.list()）：[{pos, ref, left, id}]
func shades() -> Array:
	var rs: Variant = _mcall("blink", "list")
	return rs if rs is Array else []


## 让每个雷影朝同一目标（没有就朝同一落点）掷一道影矛（lz_blink.volley）。返回掷了几道
func volley(target: Variant, point: Vector3) -> int:
	var r: Variant = _mcall("blink", "volley", [target if IDS.ok(target) else null, point])
	return int(r) if r is int else 0


## 立一根雷桩（lz_anchor.add）。返回桩的 id（-1 = 没立成）
func add_rod(pos: Vector3, size := IDS.ROD_SIZE, life := IDS.ROD_LIFE) -> int:
	var r: Variant = _mcall("anchor", "add", [pos, size, life])
	return int(r) if r is int else -1


# ================================================================ 目标 / 准星

func aw() -> bool:
	return _look_aw()


## 对方是真人（联机木偶；走查里挂了 meta "as_player" 的木桩也算）
func is_real(e: Variant) -> bool:
	if not IDS.ok(e):
		return false
	return bool(player.air._pvp(e)) or (e as Object).has_meta("as_player")


## r 米内的敌方真人
func reals_near(r: float) -> Array:
	var out: Array = []
	var c := player.center()
	for n: Node in player.get_tree().get_nodes_in_group("remote_players"):
		if n is Node3D and not bool(n.get("mate")) and Proj.alive(n) and Proj.aim_of(n as Node3D).distance_to(c) <= r:
			out.append(n)
	for e: Node3D in Proj.targets(player.get_tree()):
		if e.has_meta("as_player") and not out.has(e) and Proj.aim_of(e).distance_to(c) <= r:
			out.append(e)
	return out


## 真人现在是不是地面状态（地面那条命中路不认 chip：每跳都是硬直，所以要限流）
func _grounded(e: Variant) -> bool:
	var st: Variant = (e as Object).get("st")
	if st is int:
		return int(st) == Player.St.GROUND
	return bool((e as Object).get_meta("lz48_ground", false))      # 走查：扮真人的木桩挂这个 meta = 当它站在地上


## 活着的敌方（每次现查；别存）
func foes() -> Array:
	var out: Array = []
	for e: Node3D in Proj.targets(player.get_tree()):
		if Proj.alive(e):
			out.append(e)
	return out


## 线段 a→b 周围 radius 米内的敌方，按沿线远近排好（只找人不判定；飞行物每帧拿「上一帧位置 → 这一帧位置」来问）
func seg_targets(a: Vector3, b: Vector3, radius: float, skip: Array = []) -> Array:
	var ab := b - a
	var ln := ab.length()
	var d := ab / ln if ln > 0.0001 else Vector3.ZERO
	var tmp: Array = []
	for e: Node3D in Proj.targets(player.get_tree()):
		if skip.has(e) or not Proj.alive(e):
			continue
		var v := Proj.aim_of(e) - a
		var along := clampf(v.dot(d), 0.0, ln)
		if (v - d * along).length() <= radius + Proj.body_r(e):
			tmp.append([along, e])
	tmp.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	var out: Array = []
	for it: Array in tmp:
		out.append(it[1])
	return out


## center 周围 radius 米内的敌方（由近到远）
func area_targets(center: Vector3, radius: float, skip: Array = []) -> Array:
	return seg_targets(center, center, radius, skip)


## 镜头过屏幕正中的那条视线 [起点, 方向]；off = 瞄准偏移（弧度：x 往右、y 往上）
func _aim_ray(off: Vector2) -> Array:
	var o := player.center()
	var d: Vector3 = player.air._fwd()
	var right := Vector3.UP.cross(-d).normalized() * -1.0
	var vp := player.get_viewport()
	var c3 := vp.get_camera_3d() if vp != null else null
	if c3 != null:
		var sc := vp.get_visible_rect().size * 0.5
		o = c3.project_ray_origin(sc)
		d = c3.project_ray_normal(sc)
		right = c3.global_basis.x
		if player.cam != null and player.cam.has_method("unyaw_ray"):
			# 12-08 蓄力镜头绕到斜侧面（cam_req 的 yaw 只转视角）：瞄准照旧按没转之前的那条视线算，镜头转过去出手方向不跟着偏
			var ur: Array = player.cam.unyaw_ray(o, d)
			o = ur[0]
			d = ur[1]
			right = Basis(Vector3.UP, -float(player.cam.req["yaw"])) * right
	if off != Vector2.ZERO:
		d = d.rotated(Vector3.UP, -off.x)
		right = right.rotated(Vector3.UP, -off.x)
		if right.length_squared() > 0.0001:
			d = d.rotated(right.normalized(), off.y)
	return [o, d.normalized()]


## 视线打到哪：先碰到的实心 / 地面，没有就 rng 米外
func _ray_point(o: Vector3, d: Vector3, rng: float) -> Vector3:
	# 12-17 涩谷的镜头会退到楼里（楼变网点，city_life/cl_wall.gd）：主角身后的墙不算，从主角这么远开始查
	var s := maxf(2.0, (player.center() - o).dot(d))
	var prev := o + d * (s - 2.0) if s <= 2.0 else o + d * s
	while s <= rng:
		var q := o + d * s
		var hit_p: Vector3 = player.solid_hit(prev, q, 0.5)
		if hit_p.is_finite():
			return hit_p
		if q.y <= floor_y(q):
			q.y = floor_y(q)
			return q
		prev = q
		s += 2.0
	return o + d * rng


## 朝谁 / 朝哪打：{target: Node3D 或 null, point: Vector3, dir: Vector3（从 from 指向 point）}。
##   目标：air.target 有效时无条件取它 → 镜头锁着的 → 准星吸附锥里离视线最近的（触屏 32°、桌面 12°）；都没有 = 准星落点（地面 / 墙 / AIM_RANGE 米外）
##   opts：from 出手点（缺省身体中心）· range · cone 吸附锥（度）· lock = false 不取 air.target / 镜头锁（纯准星）·
##         cone_real 打真人的收窄锥（度；真人目标偏出这么多就不吸附）· off Vector2 瞄准偏移（弧度，蓄力时左摇杆）· no_snap = true 完全不吸附
func target_or_aim(opts: Dictionary = {}) -> Dictionary:
	var from: Vector3 = opts["from"] if opts.get("from") is Vector3 else player.center()
	var rng := float(opts.get("range", IDS.AIM_RANGE))
	var off: Vector2 = opts["off"] if opts.get("off") is Vector2 else Vector2.ZERO
	var ray := _aim_ray(off)
	var o: Vector3 = ray[0]
	var d: Vector3 = ray[1]
	var t: Node3D = null
	var snap := not bool(opts.get("no_snap", false))
	if snap and bool(opts.get("lock", true)):
		var at: Variant = player.air.get("target")
		if IDS.ok(at) and at is Node3D and Proj.alive(at) and Proj.aim_of(at as Node3D).distance_to(from) <= rng:
			t = at
		if t == null and player.cam != null:
			var lk: Variant = player.cam.get("lock")
			if IDS.ok(lk) and lk is Node3D and Proj.alive(lk) and Proj.aim_of(lk as Node3D).distance_to(from) <= rng:
				t = lk
	if snap and t == null:
		var touch: bool = player.cam != null and bool(player.cam.get("touch_mode"))
		var best := deg_to_rad(float(opts.get("cone", IDS.AIM_CONE_TOUCH_DEG if touch else IDS.AIM_CONE_DESK_DEG)))
		for e: Node3D in Proj.targets(player.get_tree()):
			if not Proj.alive(e) or Proj.hidden(e):
				continue
			var v := Proj.aim_of(e) - o
			if v.dot(d) < 2.0 or Proj.aim_of(e).distance_to(from) > rng:
				continue
			var a := v.angle_to(d)
			if a < best:
				best = a
				t = e
	if t != null and opts.has("cone_real") and is_real(t):
		if (Proj.aim_of(t) - o).angle_to(d) > deg_to_rad(float(opts["cone_real"])):
			t = null
	var point := Proj.aim_of(t) if t != null else _ray_point(o, d, rng)
	var dir := point - from
	dir = dir.normalized() if dir.length_squared() > 0.01 else d
	return {"target": t, "point": point, "dir": dir}


# ================================================================ 命中（都过两本账）

## 麻痹过账：返回该填进命中包的秒数（真人填 pstun、怪填 stun；0 = 这一次不给），并在目标身上画麻痹电丝。
## 一般不用直接调：kit.hit 的 info 里写 "para": [怪秒, 真人秒] 会在命中确认后自动过账。
func para(e: Variant, sec_pve: float, sec_pvp: float, kind := "") -> float:
	if not IDS.ok(e) or ledger == null:
		return 0.0
	var k := float(ledger.call("para_take", (e as Object).get_instance_id()))
	var sec := (sec_pvp if is_real(e) else sec_pve) * k
	if sec > 0.0:
		vfx("para", [e, sec, aw()])
	_st("para_" + kind if kind != "" else "para")
	return sec


## 打 e 一下（过伤害账本 / 麻痹账本 / chip 限流后走 _hit_one；熟练倍率在 _hit_one 里乘）。返回同 _hit_one：≥ 0 = 打中（真人 0 = 包发出去了）、-1 = 没打
##   info：u 底数（必填；kit 换成 dmg）· heavy · kb · launch · ranged · brk · pstun · stun · dir（缺省 = 我 → 他）· contact ·
##        chip = true（只扣血不硬直；地面状态的真人每 CHIP_GAP 秒合计一跳）· para = [怪秒, 真人秒]（过麻痹账本后填进 stun / pstun）
##   可以直接传 IDS.HIT 里的条目（这里会 duplicate）。打完 last_hit 里有这一下的明细（走查读）。
func hit(e: Variant, info: Dictionary) -> int:
	if not IDS.ok(e) or not (e is Node3D) or not Proj.alive(e):
		return -1
	var t := e as Node3D
	var one := info.duplicate()
	var real := is_real(t)
	var id := t.get_instance_id()
	var u := float(one["u"]) if one.has("u") else float(one.get("dmg", 0.0)) / maxf(player.air._base(), 0.001)
	var chip := bool(one.get("chip", false))
	var limited := chip and real and _grounded(t)
	if limited and ledger != null and not bool(ledger.call("chip_ok", id)):
		last_hit = {"res": -1, "why": "chip"}
		return -1
	var k := 1.0
	if real and ledger != null:
		k = float(ledger.call("dmg_k", id))
	var u2 := u * k
	if real and u > 0.0:
		u2 = maxf(u2, IDS.REAL_MIN_U)
	one["dmg"] = units(u2)
	var pk := 0.0
	var psec := 0.0
	if one.get("para") is Array and (one["para"] as Array).size() >= 2 and ledger != null:
		pk = float(ledger.call("para_k", id))
		psec = float((one["para"] as Array)[1 if real else 0]) * pk
		if psec > 0.0:
			var key := "pstun" if real else "stun"
			one[key] = maxf(float(one.get(key, 0.0)), psec)
	one.erase("u")
	one.erase("para")
	var ec := Proj.aim_of(t)
	if not (one.get("dir") is Vector3) or (one["dir"] as Vector3).length_squared() < 0.0001:
		var dv := ec - player.center()
		one["dir"] = dv.normalized() if dv.length_squared() > 0.01 else Vector3.UP
	if not one.has("contact"):
		one["contact"] = ec - (one["dir"] as Vector3) * minf(Proj.body_r(t), 0.8)
	_hp_mark = [id, _hp_of(t), Engine.get_process_frames()]
	var res := _hit_one(t, one)
	if res >= 0 and ledger != null:
		if real:
			ledger.call("dmg_add", id, u)
			if k < 1.0:
				ledger.call("dmg_half_note")
		if info.get("para") is Array:
			ledger.call("para_take", id)
			if psec > 0.0:
				vfx("para", [t, psec, aw()])
		if limited:
			ledger.call("chip_mark", id)
	if res >= 0:
		_st("hit")
	last_hit = {"res": res, "u": u, "u2": u2, "k": k, "para": psec, "para_k": pk, "real": real}
	return res


## 线段 a→b 周围 radius 米内的敌方各打一下（飞行物逐帧判定；first_only = 只打最近的那个）。返回打中的节点
func sweep(a: Vector3, b: Vector3, radius: float, info: Dictionary, skip: Array = [], first_only := false) -> Array:
	var out: Array = []
	var d := b - a
	for e: Node3D in seg_targets(a, b, radius, skip):
		var one := info.duplicate()
		if not (one.get("dir") is Vector3) and d.length_squared() > 0.0001:
			one["dir"] = d.normalized()
		if hit(e, one) >= 0:
			out.append(e)
			if first_only:
				break
	return out


## center 周围 radius 米内的敌方各打一下（dir 缺省 = 从圈心往外）。返回打中的节点
func area(center: Vector3, radius: float, info: Dictionary, skip: Array = []) -> Array:
	var out: Array = []
	for e: Node3D in seg_targets(center, center, radius, skip):
		var one := info.duplicate()
		if not (one.get("dir") is Vector3):
			var dv := Proj.aim_of(e) - center
			one["dir"] = dv.normalized() if dv.length_squared() > 0.01 else Vector3.UP
		if hit(e, one) >= 0:
			out.append(e)
	return out


func _st(k: String) -> void:
	stat[k] = int(stat.get(k, 0)) + 1


# ================================================================ 联机画面

## 发一个画面号（off = lz_ids.FX_* 偏移）
func fx_send(off: int, pos: Vector3, dir: Vector3, roll := 0.0) -> void:
	sent[off] = int(sent.get(off, 0)) + 1
	HeroFx.send(player, IDS.FX0 + off, pos, dir, roll)


## 联机状态位：第 17 位 = 主矛不在手（远端 look.set_form）
func net_bits() -> int:
	return FORM_FLAG if _fruit_on() and _sp != IDS.SP_HAND else 0


static func remote_fx(kind: int, pos: Vector3, dir: Vector3, roll: float, col: Color) -> void:
	var off := kind - IDS.FX0
	if off < 0 or off >= IDS.FX_N or not HeroFx.ok():
		return
	if off == IDS.FX_EAT and int(IDS.unroll(roll)["sub"]) == IDS.EAT_END:
		_remote_sweep(pos)
	var owners: Array = IDS.FX_OWNER.get(off, [])
	for n: String in owners:
		var r: Variant = IDS.soft(n, "remote_fx", [off, pos, dir, roll, col])
		if r is bool and bool(r):
			return
	_remote_default(off, pos, dir, roll)


## 传承结束：发送者附近的远端常驻物件（主矛 / 雷桩 / 雷影 / 裂隙，都在 IDS.REMOTE_GROUP 里）全收掉
static func _remote_sweep(pos: Vector3) -> void:
	for n: Node in Vfx.root.get_tree().get_nodes_in_group(IDS.REMOTE_GROUP):
		if n is Node3D and not n.is_queued_for_deletion() and (n as Node3D).global_position.distance_to(pos) <= IDS.REMOTE_SWEEP_R:
			if n.has_method("pop"):
				n.call("pop")
			else:
				n.queue_free()


## 远端世界里的主矛（STICK 立的；没有发送者编号：按位置找最近的）
static func _remote_spear_near(pos: Vector3, r: float) -> Node3D:
	var best: Node3D = null
	var bd := r
	for n: Node in Vfx.root.get_tree().get_nodes_in_group(IDS.REMOTE_SPEAR_GROUP):
		if n is Node3D and not n.is_queued_for_deletion():
			var d := (n as Node3D).global_position.distance_to(pos)
			if d <= bd:
				bd = d
				best = n
	return best


## 没有模块认领的号：kit 自己发的那几个（STICK / 回手的 THROW / EAT）在这里画，其余只亮一下（模块写了 remote_fx 就轮不到这里）
static func _remote_default(off: int, pos: Vector3, dir: Vector3, roll: float) -> void:
	var r := IDS.unroll(roll)
	var aw_on := bool(r["aw"])
	var sub := int(r["sub"])
	match off:
		IDS.FX_STICK:
			var old := _remote_spear_near(pos, 3.5)
			if sub == IDS.STICK_HAND:
				if old != null:
					old.queue_free()
				IDS.soft("vfx", "flare", [pos, 0.5, aw_on, 0.1])
				return
			if old != null:
				old.queue_free()
			var sp: Variant = IDS.soft("spear", "make", [Vfx.root, IDS.SPEAR_LEN_AW if aw_on else IDS.SPEAR_LEN, aw_on])
			if IDS.ok(sp) and sp is Node3D:
				var n := sp as Node3D
				n.add_to_group(IDS.REMOTE_SPEAR_GROUP)
				n.add_to_group(IDS.REMOTE_GROUP)
				n.global_position = pos
				IDS.call_on(n, "stick_ground", [pos, dir if dir.length_squared() > 0.0001 else Vector3.DOWN, IDS.REMOTE_SPEAR_LIFE])
				var tw := n.create_tween()
				tw.tween_interval(IDS.REMOTE_SPEAR_LIFE)
				tw.tween_callback(n.queue_free)
			IDS.soft("vfx", "impact", [Vfx.root, pos, -dir, 0.6, aw_on])
			if sub == IDS.STICK_FOE and int(r["val"]) > 0:
				IDS.soft("vfx", "sparks", [Vfx.root, pos, -dir, 6, aw_on])
		IDS.FX_THROW:
			var old2 := _remote_spear_near(pos, 3.5)
			if old2 != null:
				old2.queue_free()
			IDS.soft("vfx", "afterglow", [Vfx.root, pos, pos + dir, aw_on, 0.3])
		IDS.FX_EAT:
			if sub != IDS.EAT_END:
				IDS.soft("vfx", "strike", [Vfx.root, pos, 3.0, aw_on])
		_:
			IDS.soft("vfx", "flare", [pos, 0.5, aw_on, 0.1])


## 预热（hero_fx.warm 开机调）：汇总画面脚本和各模块的 warm_nodes；lz_final / lz_cine 不在这（登场演出里才读）
static func warm_nodes() -> Array:
	var out: Array = []
	for n: String in IDS.WARM_BOOT:
		var r: Variant = IDS.soft(n, "warm_nodes", [])
		if r is Array:
			out.append_array(r)
	return out


# ================================================================ 框架钩子 → 模块

func _cast(i: int, aw_on: bool) -> bool:
	if _locked() or i < 0 or i > 3:
		return false
	var r: Variant = ask("final" if (i == 3 and aw_on) else "skills", "cast", [i, aw_on])
	return r is bool and bool(r)


func press(i: int) -> void:
	if _fruit_on() and _any(IDS.ORDER_INPUT, "press", [i]):
		return
	super.press(i)


func release(i: int) -> void:
	_each(IDS.ORDER_INPUT, "release", [i])


func touch_text(i: int) -> String:
	for n: String in IDS.ORDER_INPUT:
		var r: Variant = _mcall(n, "touch_text", [i])
		if r is String and str(r) != "":
			return r
	return super.touch_text(i)


func _owner_first(id: String) -> Array:
	var owner := str(IDS.MOVE_OWNER.get(id, ""))
	if owner == "":
		return IDS.ORDER_ALL
	_need(owner)
	var out: Array = [owner]
	for n: String in IDS.ORDER_ALL:
		if n != owner:
			out.append(n)
	return out


func _layer_fx(tag: String, phase: String, id: String, data: Dictionary) -> void:
	_each(_owner_first(id), "on_fx", [tag, phase, id, data])


func _layer_proj(kind: String, move_id: String, t: Node3D) -> void:
	_any(_owner_first(move_id), "on_proj", [kind, move_id, t])


# ---- 换 M1（三层保险：m1_press 一律 true、m1_chain 兜底表、on_charge_release 一律 true）

func m1_press() -> bool:
	if not _fruit_on() or _locked():
		return false
	if _any(IDS.ORDER_INPUT, "m1_press"):
		return true
	return _m1_has      # lz_m1 写了 m1_press = M1 归传承：没人接也返回 true（别漏出英雄的拳脚）


func m1_release() -> void:
	if _fruit_on():
		_each(IDS.ORDER_INPUT, "m1_release")


func m1_chain() -> Array:
	if not _fruit_on() or _locked() or not _m1_has:
		return []
	for n: String in IDS.ORDER_INPUT:
		var r: Variant = _mcall(n, "m1_chain")
		if r is Array and not (r as Array).is_empty():
			return r
	return [IDS.MV_S1]


func on_charge_release(k: float, kind: String) -> bool:
	if not _fruit_on() or not _m1_has:
		return super.on_charge_release(k, kind)
	_any(IDS.ORDER_INPUT, "on_charge_release", [k, kind])
	return true


# ---- 锁 / 受击

func attack_locked() -> bool:
	return _fruit_on() and _any(IDS.ORDER_ALL, "locked_attack")


func blink_locked() -> bool:
	return _fruit_on() and _any(IDS.ORDER_ALL, "locked_blink")


func move_k() -> float:
	var k := 1.0
	if _fruit_on():
		for n: String in IDS.ORDER_ALL:
			var r: Variant = _mcall(n, "move_k")
			if r is float or r is int:
				k = minf(k, float(r))
	return k


## 受击钩子：{} 照常 / {"info": 新 info} 换参数 / {"res": n} 模块已结算
func hurt_hook(src: Variant, info: Dictionary) -> Dictionary:
	if not _fruit_on():
		return {}
	for n: String in IDS.ORDER_HURT:
		var r: Variant = _mcall(n, "hurt", [src, info])
		if r is Dictionary and not (r as Dictionary).is_empty():
			return r
	return {}


## 身上那层境界色气场（觉醒时往上的彩带）关掉（air_melee 的可选钩子）
func aura_off() -> bool:
	return _fruit_on()


# ---- 3C

func blink_press() -> bool:
	if not _fruit_on() or _locked():
		return false
	return _any(IDS.ORDER_INPUT, "blink_press")


func jump_press() -> bool:
	if not _fruit_on():
		return false
	if _any(IDS.ORDER_INPUT, "jump_press"):
		return true
	if player.st != Player.St.AIR:
		return false      # 地面照常跳
	if _hop_t < 0.0:
		_hop_t = 0.0
		_hop_age = 0.0
	return true


func drive_move(dt: float, want: Vector3) -> Variant:
	if not _fruit_on():
		return null
	for n: String in IDS.ORDER_DRIVE:
		var r: Variant = _mcall(n, "drive", [dt, want])
		if r is Vector3:
			return r
	if _hop_t >= 0.0:
		# 空战里按跳：JUMP_T 秒里短升 JUMP_RISE 米（速度线性收掉；取这一步中点的速度，24 帧和 60 帧升得一样高），水平照常
		var tm := _hop_t + dt * 0.5
		_hop_t += dt
		if _hop_t >= IDS.JUMP_T:
			_hop_t = -1.0
		return want + Vector3.UP * (2.0 * IDS.JUMP_RISE / IDS.JUMP_T) * maxf(1.0 - tm / IDS.JUMP_T, 0.0)
	return null


func cam_req() -> Dictionary:
	if not _fruit_on():
		return {}
	for n: String in IDS.ORDER_CAM:
		var r: Variant = _mcall(n, "cam")
		if r is Dictionary and not (r as Dictionary).is_empty():
			return r
	return {}


## 斗法锁定是不是开着（开着时 cam_req 别带 focus）
func cam_locked() -> bool:
	return player.cam != null and IDS.ok(player.cam.get("lock"))


## 机距按米数换成 cam_req 的 dist 倍率
func cam_dist(meters: float) -> float:
	if player.cam == null:
		return 1.0
	var z := float(player.cam.zoom)
	if cam_locked():
		z = maxf(z, float(player.cam.lock_zoom))
	return meters / maxf(z, 0.5)


func _btn(fn: String, id: String) -> Variant:
	for n: String in IDS.ORDER_INPUT:
		var r: Variant = _mcall(n, fn, [id])
		if (r is String and str(r) != "") or (r is Array and not (r as Array).is_empty()):
			return r
	return null


func btn_text(id: String) -> String:
	if not _fruit_on():
		return ""
	var r: Variant = _btn("btn_text", id)
	if r is String:
		return r
	if id == "move":
		return IDS.BTN_JUMP
	if id == "attack" and _m1_has:
		return str(IDS.BTN_TEXT.get(_sp, ""))
	return ""


func btn_act(id: String) -> String:
	if not _fruit_on():
		return ""
	var r: Variant = _btn("btn_act", id)
	if r is String:
		return r
	return "jump" if id == "move" else ""


## 2026-12-07 触屏攻键摇杆：蓄力（凝矛 / 定势）中才要（按住「攻」拖 = 调出手角度，见 lz_charge._aim_tick）
func atk_stick_on() -> bool:
	if not _fruit_on() or _mod("charge") == null:
		return false
	return bool(_mcall("charge", "active", []))


func btn_ring(id: String) -> Array:
	if not _fruit_on():
		return []
	var r: Variant = _btn("btn_ring", id)
	return r if r is Array else []
