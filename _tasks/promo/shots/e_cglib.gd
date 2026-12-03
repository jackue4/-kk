extends "res://_tasks/promo/shots/e_lib.gd"
## 苍鸿 / 霜华等「在大世界里拍」的镜头公共部分：进图、找几块平地、每条换一块没炸过的地

var sites: Array = []
var f0: Node3D
var f1: Node3D
var f2: Node3D
var H := Vector3.ZERO
var T := Vector3.ZERO
var D := Vector3(0, 0, -1)       # 轴向（主角 → 目标）
var R := Vector3(1, 0, 0)        # 轴的右手边
var _si := 0
var base_dir := Vector3(0, 0, -1)


func open_world(hero_id: String, level_id: String, realm := 4, n_sites := 8, turn := 0.0) -> void:
	await prep(hero_id, realm)
	var lv := await enter_level(level_id)
	say("level %s spawn %s" % [str(lv), str(P.global_position)])
	ui_hide()
	base_dir = (P.cam.flat_forward() as Vector3).rotated(Vector3.UP, turn)      # turn：轴向相对进图朝向转多少（换背景）
	P.set_invuln(900.0)
	sites = find_sites(P.global_position, n_sites, 20.0, 90.0 if level_id != "mulan" else 130.0, 14.0, 30.0)
	if sites.size() < 3:
		say("!! 平地不够（%d 块），放宽障碍检查重找" % sites.size())
		sites = find_sites(P.global_position, n_sites, 20.0, 90.0, 10.0, 26.0)
	f0 = spawn_foe(sites[0] + Vector3(0, 1.3, 0), "魔修·厉无咎")
	f1 = spawn_foe(sites[0] + Vector3(3, 1.3, 0), "寒鸦")
	f2 = spawn_foe(sites[0] + Vector3(-3, 1.3, 0), "魔修·夜枭")
	await wait(0.6)


## 换下一块地：主角在 H、目标 f0 在 T，相距 dist；dir 缺省用进图时的朝向。center_k = 场地中心落在轴上的哪一点（0 = 主角站中心，0.5 = 两人对称）
func stage(dist: float, solo := true, dir := Vector3.ZERO, center_k := 0.5) -> void:
	var o: Vector3 = sites[_si % sites.size()]
	_si += 1
	D = (dir if dir != Vector3.ZERO else base_dir).normalized()
	R = D.cross(Vector3.UP).normalized()
	reset_cds()
	T = on_ground(o + D * dist * (1.0 - center_k), 1.3)
	set_home(f0, T)
	if solo:
		stash([f1, f2])
	else:
		set_home(f1, on_ground(T + D * 1.5 - R * 3.2, 1.3))
		set_home(f2, on_ground(T + D * 1.5 + R * 3.2, 1.3))
	# 先把人挪过去等地形 / 装饰流式加载出来，再摆位
	P.global_position = on_ground(o, 0.6)
	await wait(0.8)
	park(f0, dist, D)
	H = P.global_position


## 不换地，原地重摆（同一招换机位再来一遍、又不想换背景时用）
func restage(dist: float) -> void:
	reset_cds()
	set_home(f0, T)
	await wait(0.3)
	park(f0, dist, D)
	H = P.global_position


func chain_e() -> void:
	var g := 0
	while int(P.kit.get("_e_k")) > 0 and g < 12:
		g += 1
		await wait(0.28)
		if int(P.kit.get("_e_k")) > 0:
			skill(0)


## 先觉醒一次（不拍），之后用 keep_awake() 续着
func pre_awaken() -> void:
	cam_off()
	P.air.awaken = 100.0
	P.air.press_awaken()
	await wait(2.6)
	keep_awake(30.0)
