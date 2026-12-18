extends RefCounted
## 上古传承「雷神宙斯」的走查（2026-12-07，inherit-forge 脚手架生成；tsb_show 按 TAGS 自动调，全部 opt-in）：
##   --tsb-show=yujian --tsb-only=lz48_e,lz48_z,lz48_q,lz48_r,lz48_aw,lz48_end
## 试剑台、面前三个木桩（tsb_show 摆的）。每条打一行 PASS / FAIL + 量到的数；连拍存 _shots/preview/tsb_yujian_<条>_<n>.jpg。
## 伤害按「单位」量：木桩掉的血 ÷ 英雄基数；期望 = lz_ids 的 PLACE_U（占位四招）× 熟练倍率。招式改了就跟着改断言，别删断言。
## 故意不写 class_name。

const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const IDS := preload("res://scripts/inherit/leishen_zeus/lz_ids.gd")
const ID := "leishen_zeus"
const TAGS := ["lz48_e", "lz48_z", "lz48_q", "lz48_r", "lz48_aw", "lz48_end",
	"lz48_look", "lz48_pose", "lz48_m1", "lz48_miss", "lz48_chg", "lz48_3c", "lz48_net", "lz48_sk", "lz48_fin", "lz48_intro", "lz48_film", "lz48_x1", "lz48_x2", "lz48_x3", "lz48_mash", "lz48_rng", "lz48_rfilm"]
## 分片走查：上面第 7 个起的标签，各自一个文件 scripts/inherit/leishen_zeus/wk/<标签>.gd（extends RefCounted，写 func run(w) -> void，w = 这个走查对象：
##   w.s（tsb_show）· w.player · w.kit · w._say(t) · w._pf(ok) · w._u_all() · w._d(i) · await w._equip(lv, aw) · await w._keep(aw)）。
## 文件不在 = 这一片还没写，跳过并打一行。这样几个人能各写各的走查，不用抢这个文件。
const PART_FROM := 6
const PART_DIR := "res://scripts/inherit/leishen_zeus/wk/"

var s: Node
var player: Node
var kit: Node = null
var all_ok := true


func _say(t: String) -> void:
	s.call("say", t)


func _pf(ok: bool) -> String:
	if not ok:
		all_ok = false
	return "PASS" if ok else "FAIL"


func _d(i: int) -> Node3D:
	return (s.get("dummies") as Array)[i]


func _u_all() -> float:
	var t := 0.0
	for i in (s.get("dummies") as Array).size():
		var d := _d(i)
		t += (float(d.get("max_hp")) - float(d.get("hp"))) / float(player.call("hero_base"))
	return t


func run(show: Node) -> void:
	s = show
	player = s.get("player")
	var only: Array = s.get("_only")
	if not TAGS.any(func(t: String) -> bool: return only.has(t)):
		return
	await _equip(InhDefs.MAX_LV, 4)
	for i in 4:
		if only.has(TAGS[i]):
			await _skill(i, false)
	if only.has("lz48_aw"):
		for i in 3:
			await _skill(i, true)
	if only.has("lz48_end"):
		await _finisher()
	for i in range(PART_FROM, TAGS.size()):
		var tag: String = TAGS[i]
		if not only.has(tag):
			continue
		var path := PART_DIR + tag + ".gd"
		if not ResourceLoader.exists(path):
			_say("%s 跳过：还没有 %s" % [tag, path])
			continue
		var part: RefCounted = (load(path) as GDScript).new()
		await part.call("run", self)
	s.call("flush")      # 连拍存盘（_shots/preview/tsb_yujian_<名>.jpg）；分片自己中途 flush 过也没关系
	_say("lz48 总 %s" % ("PASS" if all_ok else "FAIL"))


## 测试存档里把这枚摆成 Lv lv、觉醒 aw，设成本命
func _equip(lv: int, aw: int) -> void:
	var fr: Node = player.get("fruit")
	if bool(fr.get("active")):
		fr.call("end", "reset")
	InhStore.grant(ID, 1, 0, true)
	var e: Dictionary = (InhStore.data()["owned"] as Dictionary)[ID]
	e["lv"] = clampi(lv, 1, InhDefs.MAX_LV)
	e["aw"] = clampi(aw, 0, 4)
	e["cnt"] = 99
	InhStore.data()["bound"] = ID
	InhStore.data()["eq"] = ID
	fr.call("equipped_id", true)
	fr.call("refresh", ID)
	await s.call("wait", 0.2)


func _keep(aw: bool) -> bool:
	if aw:
		await s.call("_keep_fruit_awake")
	else:
		await s.call("_keep_fruit")
	kit = player.get("kit")
	var ok := kit != null and str(kit.name) == "LeishenZeusKit"
	if not ok:
		_say("lz48 FAIL 不是本传承的 kit：%s" % (str(kit.name) if kit != null else "-"))
		all_ok = false
	return ok


## 第 i 招（aw = 觉醒版）：放一下，量三个木桩合计掉了多少单位
func _skill(i: int, aw: bool) -> void:
	s.call("_reset")
	if not await _keep(aw):
		return
	s.call("_park", 4.0)      # 站到中间那根木桩前 4 米、面朝它（招式射程改了就跟着改）
	await s.call("wait", 0.3)
	var before := _u_all()
	kit.call("press", i)
	for k in 4:
		await s.call("snap", "%s_%s%d" % ["lz48", "a" if aw else "", i * 10 + k])
		await s.call("wait", 0.12)
	await s.call("wait", 0.8)
	var got := _u_all() - before
	var dk := float(player.get("fruit").call("dmg_k", false))
	var want := float(IDS.PLACE_U[i][1 if aw else 0]) * dk
	_say("lz48 %s%s %s：木桩合计 %.2f 单位（单体应 %.2f，dk %.2f）" % ["觉醒 " if aw else "", "EZQR"[i], _pf(got >= want * 0.85), got, want, dk])


## 觉醒 R = 终结：放完觉醒和传承一起收掉
func _finisher() -> void:
	s.call("_reset")
	if not await _keep(true):
		return
	s.call("_park", 4.0)
	await s.call("wait", 0.3)
	kit.call("press", 3)
	var fr: Node = player.get("fruit")
	var t := 0.0
	while bool(fr.get("active")) and t < 6.0:
		await s.call("wait", 0.1)
		t += 0.1
	_say("lz48 终结 %s：%.1f 秒后传承收掉 %s" % [_pf(not bool(fr.get("active"))), t, str(not bool(fr.get("active")))])
