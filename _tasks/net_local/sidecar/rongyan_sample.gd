extends "res://scripts/inherit/rongyan_bengquan/kit_rongyan_bengquan.gd"

# 只隔离角色整场初始化、地形和二次出招。地底推进、预警和出土时点直接取原实现。
class QuietPlayer extends Player:
	func _ready() -> void:
		pass

var emerged := false

func floor_y(_p: Vector3) -> float:
	return 0.0

func _dive_emerge() -> void:
	emerged = true

func measure(root: Node) -> bool:
	player = QuietPlayer.new()
	player.air = preload("res://scripts/air_melee.gd").new()
	root.add_child(player)
	player.set_process(false)
	var muted = Vfx.mute
	Vfx.mute = 1
	var good := true
	for hz: int in [20, 30, 60, 120]:
		var dt := 1.0 / float(hz)
		for awake: bool in [false, true]:
			_dive = {"t": 0.0, "from": Vector3.ZERO, "to": Vector3.FORWARD * 12.0,
				"aw": awake, "r": 3.0, "gen": _gen, "warned": false}
			emerged = false
			var warn := -1
			var exit := -1
			# player._process 在 air.tick 后立即调用 kit.tick，释放帧本身记为零。
			for frame in range(hz):
				_clock = frame * dt
				_dive_tick(dt)
				if bool(_dive.warned) and warn < 0:
					warn = frame
				if emerged:
					exit = frame
					break
			print("PF35 Q hz=", hz, " awake=", awake, " warn=", warn, " exit=", exit,
				" warn_ms=", warn * dt * 1000, " exit_ms=", exit * dt * 1000)
			# 固定 60 Hz 是当前动作对照样本。其余帧率允许释放当帧带来的一个渲染步差异。
			good = good and warn > 0 and exit > warn and absf(exit * dt - Q_DIVE_T) <= dt + 0.000001
			good = good and absf(warn * dt - (Q_DIVE_T - Q_WARN)) <= dt + 0.000001
			if hz == 60:
				good = good and warn == 9 and exit == 27
	Vfx.mute = muted
	player.air.free()
	player.free()
	return good
