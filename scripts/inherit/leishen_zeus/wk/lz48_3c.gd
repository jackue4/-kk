extends RefCounted
## 雷神宙斯走查分片 lz48_3c（2026-12-07）：雷闪 / 雷影 / 回闪 / 影矛（模块 lz_blink；DESIGN 3.1 + 第二节「雷影」）。
##   python -I _tasks/inherit/leishen_zeus/tools/gpu_run.py _shots/lz_blink_3c --v2 -- --tsb-show=yujian --tsb-only=lz48_3c --touch
## 量的东西（每条一行 `lz48 3c-<名> PASS/FAIL：量到的数`）：
##   一、雷闪：侧闪 8 米、旧位置留雷影、扣一次、无敌、_blink_cd、联机包、镜头没硬跳；雷影寿命 2 秒
##   二、上限：第三个雷影把最老的挤掉
##   三、回闪的锥：夹角 30 度内外 / 距离 14 米内外 / 摇杆推没推够 / 几个里取最正的 / 高低差
##   四、回闪：被选中的雷影有标记、按下当帧不动 + 无敌 + 退半次、0.10 秒后人到、不留新雷影；4 秒内第二次不退、4 秒后又退；HURT 里不退；
##       被打飞（BLOWN）里 = 受身：不扣次数、不回闪；次数不够不接管
##   五、两点之间连按 3 秒：净消耗（闪的次数 − 退还）≥ 3，和回充对得上账
##   六、影矛：每个雷影一道、0.55 秒到、打怪 0.25、打真人 0.3 chip、朝空落点不中、目标挪远 = 打空、挪一点照中；出手后雷影消散
##   七、地面闪避：不接管（原版闪避照走、不扣空战次数），起点留雷影
##   八、贴墙：落点逐级缩短、全不行原地闪（照扣、照留雷影、照给无敌）
##   九、踩灭：扮真人的木桩进 1.5 米雷影消散、普通木桩不踩；stomp() / 本人挨打扫到
##   十、接口：drop_shade / leave_shade / list / pop / count
##   十一、回充 ×1.25
##   十二、烘网格的毫秒数（现烘 / 纯烘 / 模板）
##   十三、觉醒：9 米、寿命 3.5 秒、上限 3 个、攒 3 次；觉醒收了多出来的雷影收掉
##   十四、remote_fx：远端的雷影（立 / 掷 / 收 / 自带寿命 / EAT_END 清场）
##   十五、传承结束：雷影和在路上的影矛全清，场景里没有残留
## 故意不写 class_name。

const IDS := preload("res://scripts/inherit/leishen_zeus/lz_ids.gd")
const KIT_PATH := "res://scripts/inherit/leishen_zeus/kit_leishen_zeus.gd"
const Proj := preload("res://scripts/spell_projectile.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const MOVES := ["move_left", "move_right", "move_forward", "move_back"]
const UP_C := Vector3(0.0, 0.95, 0.0)

var w: Variant
var s: Variant
var player: Variant
var kit: Variant
var bm: Variant             # lz_blink 模块
var _extra: Array = []      # 这一片自己加的节点（WeakRef），最后收掉
var _pre_end: Array = []    # 结束那一条：结束前场上的主矛 / 雷影节点（查残留是谁的）


# ================================================================ 小工具

func _a(name: String, ok: bool, got: String) -> void:
	w._say("lz48 3c-%s %s：%s" % [name, w._pf(ok), got])


func _frames(n: int) -> void:
	for i in n:
		await s.get_tree().process_frame


func _now() -> float:
	return float(kit.now())


func _until(cond: Callable, max_sec: float) -> float:
	var t0 := _now()
	while not bool(cond.call()) and _now() - t0 < max_sec:
		await s.get_tree().process_frame
	return _now() - t0


func _sleep(sec: float) -> void:
	var t0 := _now()
	while _now() - t0 < sec:
		await s.get_tree().process_frame


func _hold() -> void:
	var fr: Node = player.fruit
	fr.set("fruit_t", maxf(float(fr.get("fruit_t")), 60.0))


func _stick(x: float, y: float) -> void:
	for a: String in MOVES:
		Input.action_release(a)
	if x > 0.0:
		Input.action_press("move_right", minf(x, 1.0))
	elif x < 0.0:
		Input.action_press("move_left", minf(-x, 1.0))
	if y > 0.0:
		Input.action_press("move_back", minf(y, 1.0))
	elif y < 0.0:
		Input.action_press("move_forward", minf(-y, 1.0))


## 把摇杆推向世界里的某个水平方向（按镜头现在的偏航换算）
func _stick_world(dir: Vector3) -> void:
	var f := Vector3(dir.x, 0.0, dir.z)
	if f.length() < 0.001:
		_stick(0.0, 0.0)
		return
	var loc: Vector3 = Basis(Vector3.UP, float(player.cam.yaw)).inverse() * f.normalized()
	_stick(loc.x, loc.z)


func _right() -> Vector3:
	return Basis(Vector3.UP, float(player.cam.yaw)) * Vector3.RIGHT


func _fwd() -> Vector3:
	return Basis(Vector3.UP, float(player.cam.yaw)) * Vector3.FORWARD


## 按一下闪现（先把冷却清掉）。x / y = 摇杆（x 右正、y 后正）
func _blink(x: float, y: float) -> bool:
	player.set("_blink_cd", 0.0)
	_stick(x, y)
	var ok := bool(player.call("blink"))
	_stick(0.0, 0.0)
	return ok


func _blink_world(dir: Vector3, reset_cd := true) -> bool:
	if reset_cd:
		player.set("_blink_cd", 0.0)
	_stick_world(dir)
	var ok := bool(player.call("blink"))
	_stick(0.0, 0.0)
	return ok


func _pos() -> Vector3:
	return player.global_position


func _dash() -> float:
	return float(player.dash_n)


func _sent(off: int) -> int:
	return int((kit.sent as Dictionary).get(off, 0))


func _stat(k: String) -> int:
	return int((bm.stat as Dictionary).get(k, 0))


func _shades() -> Array:
	return kit.shades()


func _ids() -> Array:
	var out: Array = []
	for sh: Dictionary in _shades():
		out.append(int(sh["id"]))
	return out


func _lost(d: Node3D) -> float:
	return (float(d.get("max_hp")) - float(d.get("hp"))) / float(player.call("hero_base"))


func _dk() -> float:
	return float(player.fruit.call("dmg_k", false))


func _cam_pos() -> Vector3:
	var c3: Camera3D = player.get_viewport().get_camera_3d()
	return c3.global_position if c3 != null else Vector3.ZERO


func _dummy(pos: Vector3, as_player: bool) -> Node3D:
	var d: Node3D = s.call("_gulp_dummy", pos, as_player)
	_extra.append(weakref(d))
	return d


func _free_extra() -> void:
	for wr: WeakRef in _extra:
		var d: Variant = wr.get_ref()
		if d != null and is_instance_valid(d):
			(d as Node).queue_free()
	_extra.clear()


func _group_n(g: String) -> int:
	var n := 0
	for x: Node in s.get_tree().get_nodes_in_group(g):
		if not x.is_queued_for_deletion():
			n += 1
	return n


## 回到干净的起点：传承开着（aw = 觉醒着）、站在中间木桩前 4 米、雷影清空、闪现攒满
func _fresh(aw := false) -> bool:
	_stick(0.0, 0.0)
	s.call("_reset")
	if not await w._keep(aw):
		return false
	kit = w.kit
	_hold()
	s.call("_park", 4.0)
	await s.call("wait", 0.3)
	await _until(func() -> bool: return int(player.air.state) != int(player.air.A.ATTACK) or str(player.air.move_id) != IDS.MV_EAT, 3.0)
	kit.hold_life(false)
	bm = (kit.get("_mods") as Dictionary).get("blink")
	if bm == null:
		_a("模块", false, "kit 里没有 blink 模块（lz_blink.gd 载不进来？）")
		return false
	_clean()
	await _frames(2)
	return true


## 不重吃的轻量复位：回到木桩前、雷影清空、闪现攒满、冷却清掉
func _re() -> void:
	_stick(0.0, 0.0)
	s.call("_reset")
	_hold()
	s.call("_park", 4.0)
	await s.call("wait", 0.25)
	_clean()
	await _frames(2)


func _clean() -> void:
	bm.clear()
	bm.set("_refund_cd", 0.0)
	player.dash_n = Player.DASH_MAX
	player.set("_blink_cd", 0.0)
	player.velocity = Vector3.ZERO


func _scan(root: Node, out: Dictionary, who: Array = []) -> void:
	for c: Node in root.get_children():
		if c == kit:
			continue
		var sc: Variant = c.get_script()
		var path := (sc as Script).resource_path if sc is Script else ""
		var nm := str(c.name)
		if path.contains("leishen_zeus") or nm.begins_with("Lz48") or c.is_in_group("lz48_fx"):
			var key := path.get_file() if path != "" else nm
			out[key] = int(out.get(key, 0)) + 1
			if key == "lz_spear.gd" or key == "lz_shade.gd":
				who.append("%s ← %s（state %s / ev %s / 组 %s / 是主矛 %s）" % [key, str(c.get_parent().name), str(c.get("state")), str(c.get("ev")), str(c.get_groups()), str(c == kit.spear_node())])
			continue
		_scan(c, out, who)


# ================================================================ 入口

func run(walk: Variant) -> void:
	w = walk
	s = w.s
	player = w.player
	if not await _fresh(false):
		return
	await _t_flash()
	await _t_cap()
	await _t_pick()
	await _t_back()
	await _t_spam()
	await _t_volley()
	await _t_ground()
	await _t_wall()
	await _t_stomp()
	await _t_api()
	await _t_regen()
	await _t_bake()
	await _t_awake()
	await _t_remote()
	await _t_end()
	_stick(0.0, 0.0)
	_free_extra()
	s.call("flush")


# ---------------------------------------------------------------- 一、雷闪 + 寿命

func _t_flash() -> void:
	await _re()
	var p0 := _pos()
	var right := _right()
	var n0 := _sent(IDS.FX_BLINK)
	var cam0 := _cam_pos()
	await s.call("snap", "lz48_3c_flash0")
	await _frames(1)      # snap 是在画完之后回来的：先对齐到帧头，下面「闪后第一帧」才是真的过了一帧
	cam0 = _cam_pos()
	var t0 := _now()
	var ok := _blink(1.0, 0.0)
	var p1 := _pos()
	var mv := p1 - p0
	var d := mv.length()
	var side := mv.dot(right)
	var dash1 := _dash()
	var cd := float(player.get("_blink_cd"))
	var ifr := float(player.air.get("_iframe"))
	var shs := _shades()
	var at_old := shs.size() == 1 and ((shs[0] as Dictionary)["feet"] as Vector3).distance_to(p0) < 0.05
	var ref: Variant = (shs[0] as Dictionary)["ref"] if shs.size() == 1 else null
	var pillar: Variant = ref.get("pillar") if ref != null and is_instance_valid(ref) else null
	var left0 := float((shs[0] as Dictionary)["left"]) if shs.size() == 1 else -1.0
	var how := str((bm.last as Dictionary).get("cam", "?"))
	_a("雷闪-距离", ok and absf(d - IDS.BLINK_DIST) < 0.1 and side > IDS.BLINK_DIST - 0.2,
		"摇杆右推按闪：blink() 返回 %s，当帧位移 %.2f 米（应 %.1f；沿镜头右方 %.2f 米）" % [str(ok), d, IDS.BLINK_DIST, side])
	_a("雷闪-雷影", at_old and absf(left0 - IDS.SHADE_LIFE) < 0.05,
		"场上雷影 %d 个，在出发点 %s，寿命 %.2f 秒（应 %.1f）；画面节点 %s（pillar = %s：true 是光柱、false 是烘出来的人形）" % [
		shs.size(), str(at_old), left0, IDS.SHADE_LIFE, "有" if ref != null else "没有", str(pillar)])
	_a("雷闪-账", absf(dash1 - 1.0) < 0.03 and absf(cd - IDS.BLINK_CD) < 0.02 and ifr >= 0.2 and _sent(IDS.FX_BLINK) == n0 + 1,
		"闪现次数 2 → %.2f（应 1）；_blink_cd %.2f（应 %.2f）；无敌 %.2f 秒（应 ≥ 0.2）；FX_BLINK 包 +%d（应 1）" % [dash1, cd, IDS.BLINK_CD, ifr, _sent(IDS.FX_BLINK) - n0])
	await _frames(1)
	var step1 := _cam_pos().distance_to(cam0)
	var lag1 := float((player.cam.req as Dictionary)["lag"])
	var warp1 := (player.cam.get("_warp_off") as Vector3).length()
	await s.call("snap", "lz48_3c_flash1")
	await _sleep(0.12)
	await s.call("snap", "lz48_3c_flash2")
	await _sleep(0.3)
	var total := _cam_pos().distance_to(cam0)
	_a("雷闪-镜头", (how == "lag" or how == "lag2") and lag1 > 0.005 and step1 < d * 0.85 and warp1 < 0.6 and total > d * 0.45,
		"处理方式 %s（lag = 软请求）；闪后第一帧镜头只挪了 %.2f 米（人挪了 %.2f，硬跳的话两个数一样）、cam.req.lag %.3f、斗法镜头的瞬移滞后 %.2f 米（应 ≈ 0，不叠两层）；0.45 秒后镜头共挪 %.2f 米" % [
		how, step1, d, lag1, warp1, total])
	# 寿命：什么都不做，等它自己散
	await _until(func() -> bool: return _shades().is_empty(), 4.0)
	var life := _now() - t0
	_a("雷影-寿命", absf(life - IDS.SHADE_LIFE) < 0.15 and _stat("expire") >= 1, "留下后 %.2f 秒消散（应 %.1f）；到寿命计数 %d" % [life, IDS.SHADE_LIFE, _stat("expire")])


# ---------------------------------------------------------------- 二、上限

func _t_cap() -> void:
	await _re()
	var sq0 := _stat("squeeze")
	var kinds: Array = []
	_blink(1.0, 0.0)
	kinds.append(str((bm.last as Dictionary).get("kind")))
	var id_a := int((bm.last as Dictionary).get("shade", 0))
	player.dash_n = Player.DASH_MAX
	_blink(0.0, 1.0)
	kinds.append(str((bm.last as Dictionary).get("kind")))
	var id_b := int((bm.last as Dictionary).get("shade", 0))
	var n2 := _shades().size()
	player.dash_n = Player.DASH_MAX
	_blink(1.0, 0.0)
	kinds.append(str((bm.last as Dictionary).get("kind")))
	var id_c := int((bm.last as Dictionary).get("shade", 0))
	var ids := _ids()
	await _frames(2)
	await s.call("snap", "lz48_3c_cap")
	_a("雷影-上限", n2 == 2 and ids == [id_b, id_c] and not ids.has(id_a) and _stat("squeeze") == sq0 + 1 and kinds == ["flash", "flash", "flash"],
		"连闪三次（右 / 后 / 右，都是普通雷闪 %s）：第二次后 %d 个，第三次后表里是 %s（应 [#%d, #%d]，最老的 #%d 被挤掉；挤掉计数 +%d）" % [
		str(kinds), n2, str(ids), id_b, id_c, id_a, _stat("squeeze") - sq0])


# ---------------------------------------------------------------- 三、回闪的锥

func _pick_at(deg: float, dist: float, up := 0.0, sx := 1.0) -> int:
	bm.clear()
	var c := _pos()
	var a := deg_to_rad(deg)
	var id := int(bm.drop_shade(c + (_right() * cos(a) + _fwd() * sin(a)) * dist + Vector3.UP * up))
	_stick(sx, 0.0)
	var pk: Dictionary = bm.call("_back_pick")
	_stick(0.0, 0.0)
	return 1 if (not pk.is_empty() and int(pk["id"]) == id) else 0


func _t_pick() -> void:
	await _re()
	var got_c: Array = []
	for deg: float in [20.0, 28.0, 32.0, 40.0, 180.0, -28.0, -32.0]:
		got_c.append(_pick_at(deg, 8.0))
	_a("回闪-锥", got_c == [1, 1, 0, 0, 0, 1, 0], "摇杆右推、雷影放在偏开 20 / 28 / 32 / 40 / 180 / −28 / −32 度的 8 米处（1 = 选中）：%s（应 [1, 1, 0, 0, 0, 1, 0]；锥 = %.0f 度）" % [str(got_c), IDS.BACK_CONE_DEG])
	var r_in := _pick_at(0.0, 13.5)
	var r_out := _pick_at(0.0, 14.5)
	var r_min := _pick_at(0.0, 0.6)
	_a("回闪-距离", r_in == 1 and r_out == 0 and r_min == 0, "正对着：13.5 米 %d / 14.5 米 %d / 0.6 米（人就站在上面）%d（应 1 0 0；射程 %.0f 米）" % [r_in, r_out, r_min, IDS.BACK_RANGE])
	# 摇杆推没推够
	_stick(0.55, 0.0)
	var weak_len := (kit.stick() as Vector2).length()
	var weak := _pick_at(0.0, 8.0, 0.0, 0.55)
	_stick(0.9, 0.0)
	var strong_len := (kit.stick() as Vector2).length()
	var strong := _pick_at(0.0, 8.0, 0.0, 0.9)
	var none := _pick_at(0.0, 8.0, 0.0, 0.0)
	_a("回闪-摇杆", none == 0 and (weak == 0) == (weak_len < IDS.STICK_PUSH) and (strong == 1) == (strong_len >= IDS.STICK_PUSH) and strong == 1,
		"没推 %d；轻推（读数 %.2f）%d；推到底（读数 %.2f）%d（门槛 %.1f）" % [none, weak_len, weak, strong_len, strong, IDS.STICK_PUSH])
	# 两个都在锥里：取夹角小的
	bm.clear()
	var c := _pos()
	var a10 := deg_to_rad(10.0)
	var a25 := deg_to_rad(-25.0)
	player.dash_n = Player.DASH_MAX
	var id25 := int(bm.drop_shade(c + (_right() * cos(a25) + _fwd() * sin(a25)) * 6.0))
	var id10 := int(bm.drop_shade(c + (_right() * cos(a10) + _fwd() * sin(a10)) * 9.0))
	_stick(1.0, 0.0)
	var pk: Dictionary = bm.call("_back_pick")
	_stick(0.0, 0.0)
	var got := int(pk.get("id", 0))
	# 高低差：水平方向对着就算（高 5 米）；几乎在正上方的要摇杆真的指上去
	var hi := _pick_at(0.0, 8.0, 5.0)
	var top := _pick_at(0.0, 0.2, 6.0)
	_a("回闪-取谁", got == id10 and hi == 1 and top == 0,
		"偏 10 度（#%d）和偏 25 度（#%d）都在锥里 → 选中 #%d（应前一个）；水平正对但高 5 米 %d（应 1：比水平夹角）；在头顶正上方 6 米、摇杆平推 %d（应 0）" % [id10, id25, got, hi, top])
	bm.clear()


# ---------------------------------------------------------------- 四、回闪

## 闪到右边 8 米（原地留雷影 A），返回 [A 的位置, 雷影 id]
func _setup_back() -> Array:
	player.dash_n = Player.DASH_MAX
	var p0 := _pos()
	_blink(1.0, 0.0)
	return [p0, int((bm.last as Dictionary).get("shade", 0))]


func _wait_back() -> float:
	return await _until(func() -> bool: return (bm.get("_back") as Dictionary).is_empty(), 0.8)


func _t_back() -> void:
	await _re()
	var fr := 0.0
	# ---- ① 标记 + 发动 + 到达
	var st: Array = _setup_back()
	var pa: Vector3 = st[0]
	var sid := int(st[1])
	await _frames(2)
	_stick_world(pa - _pos())
	var tf := _now()
	await _frames(4)
	fr = (_now() - tf) / 4.0
	var mark := int(bm.get("_mark_id"))
	var txt := str(kit.btn_text("dash"))
	_stick(0.0, 0.0)
	await s.call("snap", "lz48_3c_back0")
	await _frames(1)
	var txt_off := str(kit.btn_text("dash"))
	_a("回闪-标记", mark == sid and txt == IDS.BTN_BACK and txt_off == "", "摇杆指着雷影 #%d 时被选中的是 #%d，「闪」键的字 = 「%s」（应「%s」）；松开摇杆后 = 「%s」（应空）" % [sid, mark, txt, IDS.BTN_BACK, txt_off])
	var pb := _pos()
	var n_use := _sent(IDS.FX_SHADE_USE)
	var n_bl := _sent(IDS.FX_BLINK)
	var sh0 := _stat("shade")
	var d0 := _dash()
	var t0 := _now()
	var ok := _blink_world(pa - pb)
	var kind := str((bm.last as Dictionary).get("kind"))
	var still := _pos().distance_to(pb)
	var cd := float(player.get("_blink_cd"))
	var ifr := float(player.air.get("_iframe"))
	var dd := _dash() - d0
	var locked := bool(kit.attack_locked())
	var busy := _shades().size() == 1 and bool((_shades()[0] as Dictionary)["busy"])
	_a("回闪-发动", ok and kind == "back" and still < 0.02 and absf(cd - IDS.BACK_CD) < 0.02 and ifr >= 0.2 and absf(dd + 1.0 - IDS.BACK_REFUND) < 0.03 and locked and busy and _sent(IDS.FX_SHADE_USE) == n_use + 1,
		"摇杆指着雷影按闪：%s（kind = %s）；当帧人没动（%.2f 米）、无敌 %.2f 秒、_blink_cd %.2f（应 %.2f）、次数 %+.2f（应 −1 + 退 %.1f）、预亮中不能出手 %s、雷影标成在用 %s、预亮包 +%d" % [
		str(ok), kind, still, ifr, cd, IDS.BACK_CD, dd, IDS.BACK_REFUND, str(locked), str(busy), _sent(IDS.FX_SHADE_USE) - n_use])
	await _until(func() -> bool: return _pos().distance_to(pa) < 0.5, 0.8)
	var lead := _now() - t0
	var off := _pos().distance_to(pa)
	var left_n := _shades().size()
	await s.call("snap", "lz48_3c_back1")
	_a("回闪-到达", lead >= IDS.BACK_LEAD - 0.01 and lead <= IDS.BACK_LEAD + fr * 2.3 + 0.02 and off < 0.2 and left_n == 0 and _stat("shade") == sh0 and _sent(IDS.FX_BLINK) == n_bl + 1,
		"按下 %.3f 秒后人到（应 %.2f ~ %.2f + 两帧，这一轮一帧 %.3f 秒）；落点离雷影 %.2f 米；雷影剩 %d 个（应 0：消耗掉、不留新的，新留计数 +%d）；到达包 +%d" % [
		lead, IDS.BACK_LEAD, IDS.BACK_LEAD, fr, off, left_n, _stat("shade") - sh0, _sent(IDS.FX_BLINK) - n_bl])
	# ---- ② 4 秒内第二次不退
	var t_ref := _now()
	var gap0 := float(bm.get("_refund_cd"))
	st = _setup_back()
	pa = st[0]
	d0 = _dash()
	var ok2 := _blink_world(pa - _pos())
	var dd2 := _dash() - d0
	var kind2 := str((bm.last as Dictionary).get("kind"))
	await _wait_back()
	_a("回闪-四秒一次", ok2 and kind2 == "back" and absf(dd2 + 1.0) < 0.03 and absf(gap0 - IDS.BACK_REFUND_GAP) < 0.5,
		"刚退过（退还冷却还剩 %.2f 秒，应 ≈ %.1f）马上再回闪一次：%s（%s），次数 %+.2f（应 −1，不退）" % [gap0, IDS.BACK_REFUND_GAP, str(ok2), kind2, dd2])
	# ---- ③ HURT 里发动不退（把退还冷却清掉，只剩「挨打中」这一个理由）
	bm.set("_refund_cd", 0.0)
	st = _setup_back()
	pa = st[0]
	d0 = _dash()
	player.air.state = player.air.A.HURT
	var ok3 := _blink_world(pa - _pos())
	var dd3 := _dash() - d0
	var kind3 := str((bm.last as Dictionary).get("kind"))
	var cd_after := float(bm.get("_refund_cd"))
	await _wait_back()
	var off3 := _pos().distance_to(pa)
	_a("回闪-挨打中不退", ok3 and kind3 == "back" and absf(dd3 + 1.0) < 0.03 and cd_after <= 0.0 and off3 < 0.2,
		"硬直（HURT）里指着雷影按闪：%s（%s），次数 %+.2f（应 −1，不退；退还冷却没被占用 %s），人照样到了（离雷影 %.2f 米）" % [str(ok3), kind3, dd3, str(cd_after <= 0.0), off3])
	# ---- ④ 等够 4 秒再回闪：又退
	bm.set("_refund_cd", maxf(IDS.BACK_REFUND_GAP - (_now() - t_ref), 0.0))
	await _sleep(float(bm.get("_refund_cd")) + 0.08)
	st = _setup_back()
	pa = st[0]
	d0 = _dash()
	var ok4 := _blink_world(pa - _pos())
	var dd4 := _dash() - d0
	var waited := _now() - t_ref
	await _wait_back()
	_a("回闪-四秒后再退", ok4 and absf(dd4 + 1.0 - IDS.BACK_REFUND) < 0.03 and waited >= IDS.BACK_REFUND_GAP,
		"离上次退还 %.2f 秒后再回闪：次数 %+.2f（应 −1 + 退 %.1f）" % [waited, dd4, IDS.BACK_REFUND])
	# ---- ⑤ 被打飞里 = 受身：不扣次数、不回闪
	await _re()
	var c := _pos()
	var right := _right()
	var sid5 := int(bm.drop_shade(c + right * 6.0))
	player.dash_n = 1.3
	d0 = _dash()
	var tech0 := _stat("tech")
	player.air.state = player.air.A.BLOWN
	player.air.set("_t", 1.0)
	var ok5 := _blink(1.0, 0.0)
	var mv5 := (_pos() - c).length()
	var kind5 := str((bm.last as Dictionary).get("kind"))
	var dd5 := _dash() - d0
	var ids5 := _ids()
	_a("受身", ok5 and kind5 == "tech" and absf(mv5 - IDS.BLINK_DIST) < 0.1 and absf(dd5) < 0.02 and ids5.size() == 2 and ids5.has(sid5) and _stat("tech") == tech0 + 1 and int(player.air.state) == int(player.air.A.IDLE),
		"被打飞（BLOWN）里指着 6 米处的雷影按闪：%s（kind = %s）；当帧闪出 %.2f 米（应 %.1f：普通雷闪，不是回闪的 6 米）；次数 %+.2f（应 0）；雷影 %s（原来的 #%d 还在 + 新留一个）；空战状态回到 IDLE %s" % [
		str(ok5), kind5, mv5, IDS.BLINK_DIST, dd5, str(ids5), sid5, str(int(player.air.state) == int(player.air.A.IDLE))])
	# ---- ⑥ 次数不够：不接管
	await _re()
	player.dash_n = 0.6
	var p6 := _pos()
	var took := bool(bm.blink_press())
	var ok6 := _blink(1.0, 0.0)
	await _frames(2)
	_a("次数不够", not took and not ok6 and _pos().distance_to(p6) < 0.3 and _shades().is_empty(),
		"只剩 0.6 次时：blink_press() = %s（应 false）、blink() = %s（应 false）、人挪了 %.2f 米、雷影 %d 个" % [str(took), str(ok6), _pos().distance_to(p6), _shades().size()])


# ---------------------------------------------------------------- 五、两点之间连按 3 秒

func _t_spam() -> void:
	await _re()
	var pa := _pos()
	var pb := pa + _right() * IDS.BLINK_DIST
	var f0 := _stat("flash")
	var b0 := _stat("back")
	var r0 := _stat("refund")
	var pool0 := float(kit.dash_total())
	var t0 := _now()
	var presses := 0
	var tried := 0
	var times: Array = []
	var to_b := true
	while _now() - t0 < 3.0:
		if float(player.get("_blink_cd")) <= 0.0 and (bm.get("_back") as Dictionary).is_empty():
			var goal := pb if to_b else pa
			tried += 1
			if _blink_world(goal - _pos(), false):
				presses += 1
				times.append("%.2f" % (_now() - t0))
				to_b = not to_b
		await s.get_tree().process_frame
	var el := _now() - t0
	var pool1 := float(kit.dash_total())
	await _wait_back()
	var flashes := _stat("flash") - f0
	var backs := _stat("back") - b0
	var refunds := _stat("refund") - r0
	var net := float(presses) - IDS.BACK_REFUND * float(refunds)
	var want := pool0 + el * IDS.DASH_REGEN_K / Player.DASH_REGEN - net
	await s.call("snap", "lz48_3c_spam")
	_a("两点连闪", net >= 3.0 - 0.001 and presses == flashes + backs and absf(pool1 - want) < 0.15,
		"两点之间一能按就按，%.2f 秒里闪了 %d 次（第 %s 秒；雷闪 %d + 回闪 %d，退还 %d 次；没闪成的按键 %d 帧）→ 净消耗 %.1f 次（应 ≥ 3）；对账：%.2f + 回充 %.2f − %.1f = %.2f，实际剩 %.2f" % [
		el, presses, " / ".join(times), flashes, backs, refunds, tried - presses, net, pool0, el * IDS.DASH_REGEN_K / Player.DASH_REGEN, net, want, pool1])


# ---------------------------------------------------------------- 六、影矛

func _t_volley() -> void:
	await _re()
	var d1: Node3D = w._d(1)
	var c := _pos()
	var right := _right()
	var fwd := _fwd()
	var dk := _dk()
	# ---- ① 两个雷影打木桩
	bm.drop_shade(c + right * 3.0 - fwd * 1.0)
	bm.drop_shade(c - right * 3.0 - fwd * 1.0)
	await _frames(2)
	var hp0 := float(d1.get("hp"))
	var lost0 := _lost(d1)
	var n_use := _sent(IDS.FX_SHADE_USE)
	var n_thr := _sent(IDS.FX_THROW)
	var vl0 := (bm.vlog as Array).size()
	var t0 := _now()
	var tf := _now()
	var n := int(kit.volley(d1, Proj.aim_of(d1)))
	var use_now := _sent(IDS.FX_SHADE_USE) - n_use
	var fcount := 0
	while float(d1.get("hp")) >= hp0 - 0.0001 and _now() - t0 < 1.5:
		await s.get_tree().process_frame
		fcount += 1
	var t_hit := _now() - t0
	var fr := (_now() - tf) / maxf(float(fcount), 1.0)
	await _sleep(0.2)
	var got := _lost(d1) - lost0
	var want := 2.0 * IDS.VOLLEY_U * dk
	var left_n := _shades().size()
	var vl: Array = bm.vlog
	var both := vl.size() == vl0 + 2 and int((vl[-1] as Dictionary)["res"]) >= 0 and int((vl[-2] as Dictionary)["res"]) >= 0 and not bool((vl[-1] as Dictionary)["real"])
	_a("影矛-出手", n == 2 and use_now == 2 and _sent(IDS.FX_THROW) == n_thr + 2 and left_n == 0,
		"两个雷影：kit.volley() 返回 %d；预亮包 +%d、掷矛包 +%d；出手后雷影剩 %d 个（应 0）" % [n, use_now, _sent(IDS.FX_THROW) - n_thr, left_n])
	_a("影矛-时刻", t_hit >= IDS.VOLLEY_T - 0.02 and t_hit <= IDS.VOLLEY_T + fr * 2.3 + 0.02, "亮起后 %.3f 秒木桩掉血（应 %.2f ~ %.2f + 两帧，这一轮一帧 %.3f 秒）" % [t_hit, IDS.VOLLEY_T, IDS.VOLLEY_T, fr])
	_a("影矛-打怪", both and absf(got - want) < want * 0.06, "木桩掉 %.3f 单位（应 2 × %.2f × 熟练 %.2f = %.3f）；两道都中 %s" % [got, IDS.VOLLEY_U, dk, want, str(both)])
	# ---- ② 扮真人的木桩：0.3 的 chip（连拍在这一轮）
	await _re()
	c = _pos()
	right = _right()
	fwd = _fwd()
	var rp: Node3D = _dummy(c + fwd * 7.0 + right * 6.0 + Vector3.UP * 1.0, true)
	await _frames(2)
	bm.drop_shade(c - right * 2.5)
	bm.drop_shade(c + right * 1.5 - fwd * 2.0)
	await _frames(2)
	var rl0 := _lost(rp)
	kit.volley(rp, Proj.aim_of(rp))
	await s.call("snap", "lz48_3c_vol0")
	await _sleep(0.2)
	await s.call("snap", "lz48_3c_vol1")
	await _sleep(0.18)
	await s.call("snap", "lz48_3c_vol2")
	await _sleep(0.12)
	await s.call("snap", "lz48_3c_vol3")
	await _sleep(0.35)
	var lh: Dictionary = kit.last_hit
	var rgot := _lost(rp) - rl0
	var k_real := float(lh.get("k", 1.0))
	var chip := bool((IDS.HIT["volley_real"] as Dictionary).get("chip", false))
	_a("影矛-真人", bool(lh.get("real", false)) and absf(float(lh.get("u", 0.0)) - IDS.VOLLEY_U_REAL) < 0.001 and chip and rgot > 0.0 and rgot <= 2.0 * IDS.VOLLEY_U_REAL * dk * 1.06,
		"扮真人的木桩：最后一下 u = %.2f（应 %.2f）、按真人结算 %s、命中表带 chip %s、伤害账本倍率 %.2f；两道合计掉 %.3f 单位（应 ≤ 2 × %.2f × %.2f）" % [
		float(lh.get("u", 0.0)), IDS.VOLLEY_U_REAL, str(lh.get("real", false)), str(chip), k_real, rgot, IDS.VOLLEY_U_REAL, dk])
	# ---- ③ 朝空落点：不中
	await _re()
	c = _pos()
	bm.drop_shade(c + _right() * 3.0)
	var all0 := float(w._u_all()) + _lost(rp)
	vl0 = (bm.vlog as Array).size()
	var n3 := int(kit.volley(null, c + Vector3.UP * 7.0 - _fwd() * 4.0))
	await _sleep(IDS.VOLLEY_T + 0.2)
	vl = bm.vlog
	var miss := vl.size() == vl0 + 1 and int((vl[-1] as Dictionary)["res"]) < 0 and not bool((vl[-1] as Dictionary)["had"])
	var all1 := float(w._u_all()) + _lost(rp)
	_a("影矛-打空", n3 == 1 and miss and absf(all1 - all0) < 0.0001 and _shades().is_empty(), "没目标、朝半空的落点掷：返回 %d、落定没打到人 %s、所有木桩合计多掉 %.4f 单位（应 0）、雷影剩 %d 个" % [n3, str(miss), all1 - all0, _shades().size()])
	# ---- ④ 出手后目标挪远（> VOLLEY_TRACK）= 打空；挪一点（< VOLLEY_TRACK）照中
	var res_txt: Array = []
	var ok4 := true
	for far: bool in [true, false]:
		await _re()
		c = _pos()
		right = _right()
		fwd = _fwd()
		var e: Node3D = _dummy(c + fwd * 6.0 - right * 7.0, false)
		await _frames(2)
		bm.drop_shade(c + right * 2.0)
		var e0 := _lost(e)
		vl0 = (bm.vlog as Array).size()
		t0 = _now()
		kit.volley(e, Proj.aim_of(e))
		await _sleep(IDS.VOLLEY_GATHER + 0.09)
		var shift := (IDS.VOLLEY_TRACK + 3.0) if far else (IDS.VOLLEY_TRACK - 1.5)
		e.position -= right * shift
		await _sleep(IDS.VOLLEY_T - IDS.VOLLEY_GATHER + 0.15)
		vl = bm.vlog
		var eg := _lost(e) - e0
		var lost_flag := vl.size() == vl0 + 1 and bool((vl[-1] as Dictionary)["lost"])
		if far:
			ok4 = ok4 and eg < 0.0001 and lost_flag
		else:
			ok4 = ok4 and absf(eg - IDS.VOLLEY_U * dk) < IDS.VOLLEY_U * dk * 0.06 and not lost_flag
		res_txt.append("出手后挪 %.1f 米 → 掉 %.3f 单位、记成躲开 %s" % [shift, eg, str(lost_flag)])
		e.queue_free()
	_a("影矛-躲开", ok4, "%s（追踪范围 %.1f 米：超了打空、没超照中 %.3f）" % ["；".join(res_txt), IDS.VOLLEY_TRACK, IDS.VOLLEY_U * dk])
	rp.queue_free()
	await _frames(2)


# ---------------------------------------------------------------- 七、地面闪避

func _t_ground() -> void:
	await _re()
	var g := _pos()
	g.y = float(kit.floor_y(g))
	player.global_position = g
	player.call("_land")
	await _frames(4)
	var on_ground := int(player.st) == Player.St.GROUND
	player.dash_n = Player.DASH_MAX
	await _frames(1)
	var p0 := _pos()
	var d0 := _dash()
	var n0 := _sent(IDS.FX_BLINK)
	var dg0 := _stat("dodge")
	var took := bool(bm.blink_press())
	var ok := _blink(1.0, 0.0)
	var dashing := bool(player.is_dashing())
	await _frames(2)
	var shs := _shades()
	var at_start := shs.size() == 1 and ((shs[0] as Dictionary)["feet"] as Vector3).distance_to(p0) < 0.3
	await s.call("snap", "lz48_3c_ground")
	await _sleep(0.6)
	var mv := _pos().distance_to(p0)
	var dd := _dash() - d0
	_a("地面闪避", on_ground and not took and ok and dashing and at_start and mv > 2.0 and mv < 4.5 and absf(dd) < 0.02 and _stat("dodge") == dg0 + 1 and _sent(IDS.FX_BLINK) == n0 + 2,
		"站在地上 %s：blink_press() = %s（应 false，不接管）、原版闪避照走 %s（冲刺中 %s，共挪 %.2f 米）；起点留了雷影 %s（场上 %d 个）；空战闪现次数 %+.2f（应 0）；起 / 止两个包 +%d" % [
		str(on_ground), str(took), str(ok), str(dashing), mv, str(at_start), shs.size(), dd, _sent(IDS.FX_BLINK) - n0])


# ---------------------------------------------------------------- 八、贴墙

func _wall(center: Vector3, right: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.6, 8.0, 10.0)
	cs.shape = box
	body.add_child(cs)
	s.add_child(body)
	body.global_transform = Transform3D(Basis(right, Vector3.UP, right.cross(Vector3.UP)), center)
	_extra.append(weakref(body))
	return body


func _t_wall() -> void:
	await _re()
	var c := _pos()
	var right := _right()
	# 墙面在右边 4.7 米（墙心 5.0、厚 0.6）：8 / 6.5 被墙挡着视线、5 在墙里、3.5 站得下
	var wl := _wall(c + right * 5.0 + Vector3.UP * 2.0, right)
	for i in 3:
		await s.get_tree().physics_frame
	var ok := _blink(1.0, 0.0)
	var d1 := (_pos() - c).dot(right)
	await _frames(2)
	await s.call("snap", "lz48_3c_wall")
	# 墙面贴到右边 1.2 米：2 米也站不下 → 原地闪
	wl.global_position = _pos() + right * 1.5 + Vector3.UP * 2.0
	for i in 3:
		await s.get_tree().physics_frame
	var c2 := _pos()
	var gap := (wl.global_position - c2).dot(right) - 0.3
	player.dash_n = Player.DASH_MAX
	var d0 := _dash()
	var sh0 := _stat("shade")
	var stay0 := _stat("stay")
	var ok2 := _blink(1.0, 0.0)
	var d2 := _pos().distance_to(c2)
	var ifr := float(player.air.get("_iframe"))
	var dd := _dash() - d0
	wl.queue_free()
	_a("贴墙-缩短", ok and absf(d1 - 3.5) < 0.05, "右边 4.7 米有墙：闪出 %.2f 米（应 3.5：8 / 6.5 / 5 都不合法，没穿墙）" % d1)
	_a("贴墙-原地闪", ok2 and d2 < 0.02 and absf(dd + 1.0) < 0.03 and ifr >= 0.2 and _stat("shade") == sh0 + 1 and _stat("stay") == stay0 + 1,
		"墙贴到右边 %.2f 米：blink() = %s，位移 %.2f 米（应 0，原地闪；原地闪计数 +%d）；照扣 %+.2f 次、无敌 %.2f 秒、雷影照留（+%d）" % [gap, str(ok2), d2, _stat("stay") - stay0, dd, ifr, _stat("shade") - sh0])
	await _frames(2)


# ---------------------------------------------------------------- 九、踩灭

func _t_stomp() -> void:
	await _re()
	var c := _pos()
	var right := _right()
	var fwd := _fwd()
	var at := c + right * 6.0
	var sid := int(bm.drop_shade(at))
	var plain: Node3D = _dummy(at + fwd * 0.6, false)
	await _frames(4)
	var n_plain := _shades().size()
	var real: Node3D = _dummy(at - fwd * 4.0, true)
	await _frames(4)
	var n_far := _shades().size()
	var st0 := _stat("stomp")
	var n_use := _sent(IDS.FX_SHADE_USE)
	real.position = at - fwd * 1.2
	await _frames(3)
	var n_near := _shades().size()
	_a("踩灭-真人", n_plain == 1 and n_far == 1 and n_near == 0 and _stat("stomp") == st0 + 1 and _sent(IDS.FX_SHADE_USE) == n_use + 1,
		"雷影 #%d：普通木桩贴着（0.6 米）还在 %d 个；扮真人的木桩在 4 米外还在 %d 个；挪到 1.2 米（半径 %.1f）后剩 %d 个；踩灭计数 +%d、消散包 +%d" % [
		sid, n_plain, n_far, IDS.SHADE_STOMP_R, n_near, _stat("stomp") - st0, _sent(IDS.FX_SHADE_USE) - n_use])
	plain.queue_free()
	real.queue_free()
	await _frames(2)
	# stomp() 接口 + 本人挨打扫到
	bm.clear()
	var id_l := int(bm.drop_shade(c - right * 5.0))
	var id_r := int(bm.drop_shade(c + right * 5.0))
	var hit_n := int(bm.stomp(c + right * 5.0 + UP_C, 1.0))
	var ids1 := _ids()
	var id_me := int(bm.drop_shade(c + right * 1.5))
	bm.hurt(null, {})
	var ids2 := _ids()
	_a("踩灭-命中扫到", hit_n == 1 and ids1 == [id_l] and ids2 == [id_l] and id_me > id_r,
		"stomp(右边那个的位置, 1 米) 扫掉 %d 个、剩 %s（应只剩左边的 #%d）；再在身边 1.5 米留一个 #%d、本人挨一下打 → 剩 %s（身边 %.1f 米内的被扫掉，5 米外的还在）" % [
		hit_n, str(ids1), id_l, id_me, str(ids2), IDS.SHADE_HURT_R])
	bm.clear()


# ---------------------------------------------------------------- 十、接口

func _t_api() -> void:
	await _re()
	var c := _pos()
	var n0 := _sent(IDS.FX_BLINK)
	var id1 := int(bm.drop_shade())
	var id2 := int(kit.ask("blink", "leave_shade", [c + _right() * 4.0]))
	var id3 := int(bm.drop_shade(c - _right() * 4.0, 1.0))
	var ls := _shades()
	var keys_ok := true
	for sh: Dictionary in ls:
		for k: String in ["pos", "feet", "yaw", "ref", "left", "id", "busy"]:
			keys_ok = keys_ok and sh.has(k)
	var pos_ok := ls.size() == 2 and (((ls[0] as Dictionary)["pos"] as Vector3) - (c + _right() * 4.0 + UP_C)).length() < 0.01 and absf(float((ls[1] as Dictionary)["yaw"]) - 1.0) < 0.001
	var popped := bool(bm.pop(id2))
	var popped2 := bool(bm.pop(9999))
	_a("接口", id1 > 0 and id2 > id1 and id3 > id2 and keys_ok and pos_ok and popped and not popped2 and int(bm.count()) == 1 and _sent(IDS.FX_BLINK) == n0 + 3,
		"drop_shade() = #%d、kit.ask(\"blink\", \"leave_shade\", [位置]) = #%d、drop_shade(位置, 朝向) = #%d（上限 2：第一个被挤掉）；kit.shades() %d 项、键齐 %s、pos = 脚底 + 0.95 %s；pop(#%d) %s、pop(不存在的) %s、count() = %d；各发一个包（+%d）" % [
		id1, id2, id3, ls.size(), str(keys_ok), str(pos_ok), id2, str(popped), str(popped2), int(bm.count()), _sent(IDS.FX_BLINK) - n0])
	bm.clear()


# ---------------------------------------------------------------- 十一、回充

func _t_regen() -> void:
	await _re()
	player.dash_n = 0.2
	await _frames(1)
	var d0 := _dash()
	var t0 := _now()
	await _sleep(1.0)
	var gain := _dash() - d0
	var dtm := _now() - t0
	var k := gain * Player.DASH_REGEN / maxf(dtm, 0.001)
	_a("回充", absf(k - IDS.DASH_REGEN_K) < 0.07, "%.2f 秒里回了 %.3f 次 = 原速的 %.2f 倍（应 %.2f）" % [dtm, gain, k, IDS.DASH_REGEN_K])
	player.dash_n = Player.DASH_MAX


# ---------------------------------------------------------------- 十二、烘网格的毫秒数

func _stats(a: Array) -> String:
	if a.is_empty():
		return "没量到"
	var sum := 0.0
	var mx := 0.0
	for v: float in a:
		sum += v
		mx = maxf(mx, v)
	return "平均 %.2f / 最大 %.2f 毫秒（%d 次）" % [sum / float(a.size()), mx, a.size()]


func _t_bake() -> void:
	await _re()
	var info: Dictionary = bm.bake_info()
	var probe := float(info["probe_ms"])
	var auto_on := bool(info["tpl_on"])
	var auto_n := int(info["tpl_n"])
	var c := _pos()
	var right := _right()
	# 自动档（就是玩家实际跑的那一档）：立三个，看是不是人形、有没有现烘
	(bm.make_ms as Array).clear()
	for i in 3:
		bm.drop_shade(c + _fwd() * 3.0 + right * (float(i) * 2.0 - 2.0))
		await _frames(2)
	var auto_ms: Array = []
	var auto_live := 0
	for e: Array in bm.make_ms:
		auto_ms.append(float(e[0]))
		auto_live += 1 if bool(e[1]) else 0
	var la := _shades()
	var ref_auto: Variant = (la[-1] as Dictionary)["ref"] if not la.is_empty() else null
	var pil_auto: Variant = ref_auto.get("pillar") if ref_auto != null and is_instance_valid(ref_auto) else null
	await s.call("snap", "lz48_3c_bake0")
	bm.clear()
	# 现烘：整次 lz_shade.make 的耗时
	bm.set_prebake(0)
	(bm.make_ms as Array).clear()
	for i in 6:
		bm.drop_shade(c + right * (3.0 + float(i)))
		await _frames(2)
	var live: Array = []
	var live_flag := true
	for e: Array in bm.make_ms:
		live.append(float(e[0]))
		live_flag = live_flag and bool(e[1])
	var ls := _shades()
	var ref_live: Variant = (ls[-1] as Dictionary)["ref"] if not ls.is_empty() else null
	var pil_live: Variant = ref_live.get("pillar") if ref_live != null and is_instance_valid(ref_live) else null
	# 纯烘：只算 bake_mesh_from_current_skeleton_pose
	var pure: Array = []
	var meshes := 0
	for i in 6:
		var r: Array = bm.call("_bake_pose")
		if not (r[0] as Array).is_empty():
			pure.append(float(r[1]))
			meshes = int(r[2])
		await _frames(1)
	# 模板：第一张当场补，后面的轮着复用（不再烘）
	bm.clear()
	bm.set_prebake(1)
	(bm.make_ms as Array).clear()
	for i in 5:
		bm.drop_shade(c - right * (3.0 + float(i)))
		await _frames(2)
	var tpl: Array = []
	for e: Array in bm.make_ms:
		if not bool(e[1]):
			tpl.append(float(e[0]))
	ls = _shades()
	var ref_tpl: Variant = (ls[-1] as Dictionary)["ref"] if not ls.is_empty() else null
	var pil_tpl: Variant = ref_tpl.get("pillar") if ref_tpl != null and is_instance_valid(ref_tpl) else null
	var tpl_n := int((bm.bake_info() as Dictionary)["tpl_n"])
	await s.call("snap", "lz48_3c_bake")
	bm.set_prebake(-1)
	bm.clear()
	var pure_max := 0.0
	for v: float in pure:
		pure_max = maxf(pure_max, v)
	var auto_ok: bool = pil_auto == false and ((auto_on and auto_n == IDS.SHADE_TPL_N and auto_live == 0) or (not auto_on and auto_live == 3))
	_a("烘网格", probe >= 0.0 and not pure.is_empty() and live_flag and pil_live == false and pil_tpl == false and tpl.size() >= 3 and auto_on == (probe > IDS.SHADE_BAKE_MS) and auto_ok,
		"渲染器 %s；登场招里量的第一张 = %.2f 毫秒（%d 块网格；门槛 %.1f → 自动判定%s用模板，登场招里备了 %d 张）；自动档立三个雷影：%s，其中现烘 %d 次，是人形 %s；现在再量：纯烘 %s；强制现烘时立一个 %s（是人形 %s）；强制模板时立一个 %s（%d 张模板，是人形 %s）" % [
		str(RenderingServer.get_current_rendering_method()), probe, meshes if meshes > 0 else int(info["probe_n"]), IDS.SHADE_BAKE_MS, "" if auto_on else "不", auto_n,
		_stats(auto_ms), auto_live, str(pil_auto == false), _stats(pure), _stats(live), str(pil_live == false), _stats(tpl), tpl_n, str(pil_tpl == false)])


# ---------------------------------------------------------------- 十三、觉醒

func _t_awake() -> void:
	if not await _fresh(true):
		return
	var is_aw := bool(kit.aw())
	# 9 米 + 寿命 3.5
	var p0 := _pos()
	var t0 := _now()
	var ok := _blink(1.0, 0.0)
	var d := _pos().distance_to(p0)
	var left0 := float((_shades()[0] as Dictionary)["left"]) if _shades().size() == 1 else -1.0
	await _frames(2)
	await s.call("snap", "lz48_3c_aw0")
	await _until(func() -> bool: return _shades().is_empty(), 5.5)
	var life := _now() - t0
	_a("觉醒-雷闪", is_aw and ok and absf(d - IDS.BLINK_DIST_AW) < 0.1 and absf(left0 - IDS.SHADE_LIFE_AW) < 0.05 and absf(life - IDS.SHADE_LIFE_AW) < 0.2,
		"觉醒中 %s：闪出 %.2f 米（应 %.1f）；雷影寿命 %.2f 秒、实际 %.2f 秒后消散（应 %.1f）" % [str(is_aw), d, IDS.BLINK_DIST_AW, left0, life, IDS.SHADE_LIFE_AW])
	# 攒 3 次：不补次数连闪，第四次闪不出
	s.call("_park", 4.0)
	await s.call("wait", 0.25)
	_clean()
	player.dash_n = Player.DASH_MAX
	kit.set("_dash_bonus", 1.0)
	await _frames(2)
	var tot := float(kit.dash_total())
	var seq: Array = []
	for dir: Vector2 in [Vector2(1.0, 0.0), Vector2(0.0, 1.0), Vector2(1.0, 0.0), Vector2(0.0, 1.0)]:
		seq.append(_blink(dir.x, dir.y))
		await _frames(2)
	var ids := _ids()
	await s.call("snap", "lz48_3c_aw1")
	_a("觉醒-三次三个", absf(tot - IDS.DASH_CAP_AW) < 0.01 and seq == [true, true, true, false] and ids.size() == IDS.SHADE_MAX_AW,
		"攒满 %.2f 次（应 %.0f）；不补次数连闪四下 = %s（应前三下成、第四下不成）；场上雷影 %d 个 %s（上限 %d）" % [tot, IDS.DASH_CAP_AW, str(seq), ids.size(), str(ids), IDS.SHADE_MAX_AW])
	# 觉醒收了：多出来的那个收掉
	player.air.end_awaken()
	await _until(func() -> bool: return not bool(kit.aw()), 3.0)
	await _frames(3)
	var ids2 := _ids()
	_a("觉醒-收束", not bool(kit.aw()) and ids2.size() <= IDS.SHADE_MAX and (ids2.is_empty() or ids2[-1] == ids[-1]),
		"觉醒结束后雷影剩 %s（上限回到 %d，留下的是新的）" % [str(ids2), IDS.SHADE_MAX])
	bm.clear()


# ---------------------------------------------------------------- 十四、remote_fx

func _t_remote() -> void:
	await _re()
	var ks: GDScript = load(KIT_PATH)
	var right := _right()
	var fwd := _fwd()
	var base: Vector3 = _pos() + fwd * 10.0 - right * 6.0
	base.y = float(HeroFx.floor_y(player, base))
	var has_vis := IDS.scr("shade") != null and IDS.scr("spear") != null
	var g := "lz48_rshade"
	var n0 := _group_n(g)
	# 立一个 → 掷影矛
	ks.call("remote_fx", IDS.FX0 + IDS.FX_BLINK, base, right * 8.0, IDS.roll(IDS.BLINK_NORMAL, 20, false), Color.WHITE)
	await _frames(2)
	var n1 := _group_n(g) - n0
	var in_all := _group_n(IDS.REMOTE_GROUP)
	ks.call("remote_fx", IDS.FX0 + IDS.FX_SHADE_USE, base, fwd * 6.0 + right * 3.0, IDS.roll(IDS.SHADE_CAST, 0, false), Color.WHITE)
	await _sleep(IDS.VOLLEY_GATHER)
	ks.call("remote_fx", IDS.FX0 + IDS.FX_THROW, base + UP_C, fwd * 6.0 + right * 3.0, IDS.roll(IDS.THROW_SHADE, 20, false), Color.WHITE)
	await _frames(2)
	await s.call("snap", "lz48_3c_remote")
	await _sleep(1.0)
	var n_cast := _group_n(g) - n0
	# 自带寿命：值写 9.9 秒也只留 REMOTE_SHADE_LIFE
	var b2 := base + right * 4.0
	var t0 := _now()
	ks.call("remote_fx", IDS.FX0 + IDS.FX_BLINK, b2, Vector3.ZERO, IDS.roll(IDS.BLINK_NORMAL, 99, false), Color.WHITE)
	await _frames(2)
	var n2 := _group_n(g) - n0
	await _until(func() -> bool: return _group_n(g) - n0 <= 0, 5.0)
	var life := _now() - t0
	# SHADE_FADE 收掉；BLINK_BACK 收掉落点的那个
	var b3 := base + right * 8.0
	ks.call("remote_fx", IDS.FX0 + IDS.FX_BLINK, b3, Vector3.ZERO, IDS.roll(IDS.BLINK_NORMAL, 20, false), Color.WHITE)
	ks.call("remote_fx", IDS.FX0 + IDS.FX_BLINK, b3 + fwd * 5.0, Vector3.ZERO, IDS.roll(IDS.BLINK_DODGE_IN, 20, false), Color.WHITE)
	await _frames(2)
	var n3 := _group_n(g) - n0
	ks.call("remote_fx", IDS.FX0 + IDS.FX_SHADE_USE, b3, Vector3.ZERO, IDS.roll(IDS.SHADE_FADE, 0, false), Color.WHITE)
	ks.call("remote_fx", IDS.FX0 + IDS.FX_BLINK, b3 + fwd * 13.0, -fwd * 8.0, IDS.roll(IDS.BLINK_BACK, 0, false), Color.WHITE)
	await _sleep(0.7)
	var n4 := _group_n(g) - n0
	# EAT_END 清场（觉醒的）
	ks.call("remote_fx", IDS.FX0 + IDS.FX_BLINK, b3, right * 9.0, IDS.roll(IDS.BLINK_NORMAL, 35, true), Color.WHITE)
	await _frames(2)
	var n5 := _group_n(g) - n0
	ks.call("remote_fx", IDS.FX0 + IDS.FX_EAT, b3, Vector3.UP, IDS.roll(IDS.EAT_END, 0, true), Color.WHITE)
	await _frames(2)
	var n6 := _group_n(g) - n0
	var cap := IDS.REMOTE_SHADE_LIFE + 0.42
	_a("远端", (not has_vis) or (n1 == 1 and in_all >= 1 and n_cast == 0 and n2 == 1 and life > 1.5 and life < cap + 0.4 and n3 == 2 and n4 == 0 and n5 == 1 and n6 == 0),
		"画面脚本能用 %s；BLINK → 远端雷影 %d 个（应 1，在清场组里 %d 个）；CAST + THROW 后一秒剩 %d（应 0：掷完散）；寿命写 9.9 秒的 %d 个实际 %.2f 秒没了（上限 %.1f + 消散 0.42）；再立两个 = %d → SHADE_FADE 和 BLINK_BACK 各收一个后剩 %d；觉醒的立 %d 个 → EAT_END 后剩 %d" % [
		str(has_vis), n1, in_all, n_cast, n2, life, IDS.REMOTE_SHADE_LIFE, n3, n4, n5, n6])


# ---------------------------------------------------------------- 十五、传承结束

func _t_end() -> void:
	if not await _fresh(false):
		return
	var d1: Node3D = w._d(1)
	var c := _pos()
	var right := _right()
	# 场上：两个雷影正在汇电（影矛在路上）+ 一次回闪预亮中
	bm.drop_shade(c + right * 3.0)
	bm.drop_shade(c - right * 3.0)
	await _frames(2)
	var pre0 := {}
	var who0: Array = []
	_scan(s.get_tree().root, pre0, who0)
	_pre_end = who0
	var hp0 := float(d1.get("hp"))
	var n := int(kit.volley(d1, Proj.aim_of(d1)))
	await _sleep(IDS.VOLLEY_GATHER + 0.04)      # 已经出手、还没落定
	var flying := (bm.get("_vol") as Array).size()
	bm.drop_shade(c - right * 6.0)
	var before := _shades().size()
	player.fruit.call("end", "reset")
	var now_n := _shades().size()
	var vol_n := (bm.get("_vol") as Array).size()
	await s.call("wait", 1.5)
	var found := {}
	var who: Array = []
	_scan(s.get_tree().root, found, who)
	var shade_nodes := int(found.get("lz_shade.gd", 0))
	var spear_nodes := int(found.get("lz_spear.gd", 0))
	var roots := 0
	for key: String in found:
		if key.begins_with("Lz48"):
			roots += int(found[key])
	var hp1 := float(d1.get("hp"))
	await s.call("snap", "lz48_3c_end1")
	_a("结束-全清", n == 2 and flying == 2 and before >= 1 and now_n == 0 and vol_n == 0 and shade_nodes == 0 and spear_nodes == 0 and roots == 0 and absf(hp1 - hp0) < 0.0001
			and (bm.get("_back") as Dictionary).is_empty(),
		"结束前：在路上的影矛 %d 道、雷影 %d 个；传承结束当帧 kit.shades() %d 项、影矛 %d 道；1.5 秒后场景里 lz_shade 节点 %d 个、lz_spear 节点 %d 个、特效根 %d 个；没落定的影矛不再结算（木桩血量变化 %.4f）%s %s；结束前就在场上的 %s" % [
		flying, before, now_n, vol_n, shade_nodes, spear_nodes, roots, hp1 - hp0, str(found), str(who), str(_pre_end)])
