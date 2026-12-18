extends SceneTree
## 出手走位（net_v2/motion.gd 的 Drive）：真实角色脚本和招式表，空旷场地，不进房间、不判伤害。
## 一秒 20、30、60、120 帧和忽快忽慢各跑一遍，看判定时刻人到没到身前、一帧有没有走过头、收招有没有收住。
const Motion := preload("res://scripts/net_v2/motion.gd")
const Actors := preload("res://scripts/net_v2/room_actors.gd")
const Air := preload("res://scripts/air_melee.gd")
const Fist := preload("res://scripts/heroes/def_zhenyue.gd")
const Sword := preload("res://scripts/heroes/def_canghong.gd")
const Drive := Motion.Drive
# 每一组是轮着用的帧长。最后一组忽快忽慢，夹一帧十分之一秒的卡顿。
const BEATS := {"20 帧": [1.0 / 20.0], "30 帧": [1.0 / 30.0], "60 帧": [1.0 / 60.0], "120 帧": [1.0 / 120.0],
		"不均匀帧": [0.012, 0.033, 0.009, 0.06, 0.017, 0.1]}


class Pilot extends Player:
	func _ready() -> void:
		# 只要角色的数据和碰撞外形，不跑它自己的帧更新。
		process_mode = Node.PROCESS_MODE_DISABLED


var pilot := Pilot.new()
var camera := CameraRig.new()
var foe := Vector3.ZERO
var gap := 1.4
var opened: Array[String] = []
var checks := 0
var errors := 0
var _beat := 0


func _check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error(why)


func _fresh(hero: Dictionary, far: Vector3) -> Drive:
	var drive := Drive.new()
	pilot.air.call("apply_hero", hero)
	pilot.global_position = Vector3(0.0, 40.0, 0.0)
	pilot.velocity = Vector3.ZERO
	pilot.st = Player.St.AIR
	foe = pilot.center() + far
	drive.player = pilot
	drive.facing = Vector3.RIGHT
	drive.pick = func(reach: float, _current := -1) -> int: return 40 if foe.distance_to(pilot.center()) < reach else -1
	drive.look = func(id: int) -> Array: return [foe, gap] if id == 40 else []
	opened.clear()
	drive.opened.connect(func(move: String, _stage: int) -> void: opened.append(move))
	return drive


# 照角色自己的空战更新走：腾空那一档先把速度往站定方向收三倍加速度，剩下的才是真走的。返回走得最快的一帧。
func _run(drive: Drive, seconds: float, beat: Array, press := false) -> float:
	var top := 0.0
	var t := 0.0
	var next := 0.0
	while t < seconds - 0.0001:
		# 最后一帧截到整点，各种帧率量的是同一时刻。
		var dt := minf(float(beat[_beat % beat.size()]), seconds - t)
		_beat += 1
		if press and t >= next:
			next += 0.1
			drive.press(drive.get("_sword"), false)
		drive.step(dt)
		if drive.active():
			_check(pilot._air_t + dt < Player.AIR_RISE, "出招途中不算落地")
			var v := pilot.velocity.move_toward(Vector3.ZERO, Player.AIR_ACC * 3.0 * dt)
			top = maxf(top, v.length())
			pilot.global_position += v * dt
		t += dt
	return top


func _off() -> float:
	return pilot.center().distance_to(foe) - gap


func _initialize() -> void:
	_begin.call_deferred()


func _begin() -> void:
	pilot.cam = camera
	root.add_child(pilot)
	pilot.air = Air.new()
	pilot.air.player = pilot
	pilot.realm_idx = 2
	for label: String in BEATS:
		var dt: Array = BEATS[label]
		var tag := " " + label
		# 普攻第一段：四米内判定前贴到身前。
		var d := _fresh(Fist.DEF, Vector3(4.0, 0.5, 1.0))
		d.press(false, false)
		_check(opened == ["zy1"], "近处当场出拳" + tag)
		var top := _run(d, 0.1, dt)
		_check(_off() < 1.2 and top <= 80.01, "判定时刻贴到身前" + tag)
		# 连按四段，段位不重不漏。
		d = _fresh(Fist.DEF, Vector3(3.0, 0.0, 0.0))
		d.press(false, false)
		_run(d, 1.2, dt, true)
		_check(opened == ["zy1", "zy2", "zy3", "zy4"], "四段接满 " + str(opened) + tag)
		_run(d, 0.9, dt)
		_check(not d.active(), "收招停下" + tag)
		# 远处先冲过去，到了才出第一拳。
		d = _fresh(Fist.DEF, Vector3(25.0, 3.0, 0.0))
		d.press(false, false)
		_check(d.kind == Drive.Kind.RUSH and opened.is_empty(), "远处先冲" + tag)
		top = _run(d, 0.6, dt)
		_check(opened.size() == 1 and _off() < 1.6 and top <= 80.01, "冲到了再出拳" + tag)
		# 剑第三、四段：后跃、御剑冲回、腾空、砸落。
		d = _fresh(Sword.DEF, Vector3(3.0, 0.0, 0.0))
		d.press(true, false)
		_run(d, 0.78 + 1.0 + 0.4, dt, true)
		_check(opened == ["cg1", "cg2", "cg3", "cg4"], "剑四段 " + str(opened) + tag)
		_check(pilot.center().y > foe.y + 2.5, "第四段腾空 %.2f" % (pilot.center().y - foe.y) + tag)
		_run(d, 0.3, dt)
		_check(_off() < 1.6, "砸回身前 %.2f" % _off() + tag)
		# 连打只追六米以内的。
		d = _fresh(Fist.DEF, Vector3(5.0, 0.0, 0.0))
		d.cast(Drive.Kind.BLITZ)
		d.landed = true
		top = _run(d, 0.1, dt)
		_check(_off() < 1.5 and top <= 190.01, "连打第一拳到位" + tag)
		_run(d, 1.2, dt)
		_check(not d.active() and pilot.velocity.length() <= 6.01, "连打收住冲势" + tag)
		d = _fresh(Fist.DEF, Vector3(9.0, 0.0, 0.0))
		d.cast(Drive.Kind.BLITZ)
		_run(d, 0.1, dt)
		_check(pilot.global_position.x < 1.6, "够不着时只往前挪" + tag)
		# 音爆：有人冲到身前，没人朝前直冲十六米。
		d = _fresh(Fist.DEF, Vector3(14.0, 0.0, 0.0))
		d.cast(Drive.Kind.BOOM)
		_run(d, 0.2, dt)
		_check(_off() < 1.6, "音爆到位" + tag)
		d = _fresh(Fist.DEF, Vector3(60.0, 0.0, 0.0))
		d.cast(Drive.Kind.BOOM)
		_run(d, 0.2, dt)
		_check(absf(pilot.global_position.x - 16.15) < 0.3, "音爆空放 %.2f" % pilot.global_position.x + tag)
		# 整个冲刺都落在一帧里也要走到。
		d = _fresh(Fist.DEF, Vector3(14.0, 0.0, 0.0))
		d.cast(Drive.Kind.BOOM)
		top = _run(d, 0.2, [0.2])
		_check(_off() < 1.6 and top <= 150.01, "音爆卡一帧 %.2f" % _off() + tag)
		# 陨日：升到二十多米再砸到落点。
		d = _fresh(Fist.DEF, Vector3(20.0, -10.0, 0.0))
		d.cast(Drive.Kind.SUN)
		_run(d, 1.5, dt)
		_check(pilot.global_position.y > 62.0, "陨日升空 %.1f" % pilot.global_position.y + tag)
		# 砸地那一刻正好到，不是之后才补上。
		top = _run(d, 0.71, dt)
		_check(pilot.center().distance_to(foe) < 0.5 and top <= 240.01, "陨日砸到落点 %.2f 最快 %.1f" % [pilot.center().distance_to(foe), top] + tag)
		# 最远最深的一种，限速下差一点赶不完，多给的一小截里补上。
		d = _fresh(Fist.DEF, Vector3(21.0, -27.5, 0.0))
		d.cast(Drive.Kind.SUN)
		top = _run(d, 2.26, dt)
		_check(pilot.center().distance_to(foe) < 0.5 and top <= 240.01, "陨日最远落点 %.2f 最快 %.1f" % [pilot.center().distance_to(foe), top] + tag)
		_run(d, 0.3, dt)
		_check(pilot.center().distance_to(foe) < 0.5, "砸完站住" + tag)
		# 断招当场收住，段位对不上照房间的来。
		d = _fresh(Fist.DEF, Vector3(25.0, 0.0, 0.0))
		d.press(false, false)
		_run(d, 0.1, dt)
		d.stop()
		_check(not d.active() and pilot.velocity.length() <= 6.01, "断招收住" + tag)
		# 挨了一下：招断掉，硬直里点的先留着，过去了才出。
		d = _fresh(Fist.DEF, Vector3(3.0, 0.0, 0.0))
		d.hurt()
		d.press(false, false)
		_run(d, 0.1, dt)
		_check(not d.active() and opened.is_empty() and pilot.velocity == Vector3.ZERO, "硬直里不动" + tag)
		_run(d, 0.14, dt)
		_check(opened == ["zy1"], "硬直过了接着打" + tag)
		d = _fresh(Fist.DEF, Vector3(3.0, 0.0, 0.0))
		d.press(false, false)
		_check(d.confirm(1, false, false) and opened.size() == 1, "本机先打的不重摆" + tag)
		_check(not d.confirm(3, false, false) and opened == ["zy1", "zy3"], "对不上照房间的" + tag)
	# 走速按服务端步号算，停下和瞬移不往前推。
	var actors := Actors.new()
	actors.track(40, Vector3.ZERO, 10, 1920.0)
	actors.track(40, Vector3(0.5, 0.0, 0.0), 11, 1920.0)
	_check((actors.seen(40, Vector3(0.5, 0.0, 0.0), 11, 0.2, Vector3.ZERO, 1920.0)[0] as Vector3).is_equal_approx(Vector3(2.5, 0.95, 0.0)), "往前推一个来回")
	_check((actors.seen(40, Vector3(0.5, 0.0, 0.0), 14, 0.2, Vector3.ZERO, 1920.0)[0] as Vector3).is_equal_approx(Vector3(0.5, 0.95, 0.0)), "停下不推")
	actors.track(40, Vector3(9.0, 0.0, 0.0), 12, 1920.0)
	_check((actors.seen(40, Vector3(9.0, 0.0, 0.0), 12, 0.2, Vector3.ZERO, 1920.0)[0] as Vector3).is_equal_approx(Vector3(9.0, 0.95, 0.0)), "打飞不推")
	actors.free()
	print("PF59B10 checks=%d errors=%d" % [checks, errors])
	pilot.air.free()
	pilot.queue_free()
	camera.cam.free()
	camera.free()
	quit(1 if errors else 0)
