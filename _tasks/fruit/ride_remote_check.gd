extends SceneTree
## 化龙二期 C（觉醒驭龙）：别人那边看到的样子 —— remote_player 收到 128 + 驭龙位（1<<15）画 22 米神龙跟着飞（朝向 / 俯仰 / 侧倾跟速度）、
## 缩回位（1<<16）盘着缩回、128 落下人身回来；再把驭龙的一次性画面（remote_fx 120 ~ 125）挨个放一遍。
## 用法：python -I _tasks/trailer/run_hidden.py . _shots/rideremote --resolution 1280x720 -s res://_tasks/fruit/ride_remote_check.gd
## 图在 _shots/preview/rremote_*.jpg；[rremote] 行是断言。测试脚本：故意不写 class_name。

const RP := preload("res://scripts/remote_player.gd")
const Kit := preload("res://scripts/heroes/kit_dragon.gd")
const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")

var cam: Camera3D
var world: Node3D
var _n := 0


func _init() -> void:
	world = Node3D.new()
	get_root().add_child(world)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.62, 0.7, 0.8)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.8, 0.8, 0.85)
	env.environment = e
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.5, 0.0)
	world.add_child(sun)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200.0, 200.0)
	fl.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.72, 0.72, 0.7)
	fl.material_override = fm
	world.add_child(fl)
	cam = Camera3D.new()
	world.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 26.0, 46.0), Vector3(0.0, 6.0, 0.0))
	var fx := Node3D.new()
	world.add_child(fx)
	Vfx.root = fx
	_run.call_deferred()


func _shot(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_root().get_texture().get_image()
	img.resize(800, int(800.0 * img.get_height() / img.get_width()), Image.INTERPOLATE_BILINEAR)
	img.save_jpg("res://_shots/preview/rremote_%s.jpg" % tag, 0.85)
	print("[shot] rremote_", tag)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	await process_frame
	var rp: Node3D = RP.new()
	world.add_child(rp)
	var idx := InhDefs.index_of("hualong")
	var base := 64 | 32 | (((idx + 1) & 63) << 8) | (1 << 14)
	var ride := base | 128 | (1 << 15)
	var shrink := base | 128 | (1 << 16)
	# 0 ~ 4.0 秒：驭龙中，绕一个 18 米的圈飞（高 8 米、上下起伏 3 米）；4.0 ~ 4.8：缩回；之后 128 落下
	var t0 := Time.get_ticks_msec()
	var send_t := 0.0
	var len_at_1 := -1.0
	var hidden_ok := true
	var pitch_seen := 0.0
	var shots := [0.3, 1.0, 1.8, 2.6, 3.4, 4.2, 4.6, 5.2]
	var si := 0
	var flags := ride
	while true:
		var t := (Time.get_ticks_msec() - t0) * 0.001
		if t > 5.6:
			break
		var a := t * 22.0 / 18.0
		var pos := Vector3(cos(a) * 18.0, 8.0 + sin(t * 1.3) * 3.0, sin(a) * 18.0)
		var vel := Vector3(-sin(a) * 22.0, cos(t * 1.3) * 3.9, cos(a) * 22.0)
		if t > 4.0:
			pos = Vector3(cos(4.0 * 22.0 / 18.0) * 18.0, 8.0 + sin(4.0 * 1.3) * 3.0, sin(4.0 * 22.0 / 18.0) * 18.0)
			vel = Vector3.ZERO
		flags = ride if t < 4.0 else (shrink if t < 4.8 else base)
		send_t -= 1.0 / 60.0
		if send_t <= 0.0:
			send_t = 0.05      # 20 Hz（同 net.gd 的 STATE_HZ 量级）
			rp.call("push_state", pos, atan2(-vel.x, -vel.z) if vel.length() > 0.1 else 0.0, 3, 3, 100.0, "", 0, 9, vel, flags)
		var sp: Variant = rp.get("_dr_serp")
		if t > 1.0 and len_at_1 < 0.0 and sp is Node3D and is_instance_valid(sp):
			len_at_1 = float((sp as Node3D).get("length_m"))
		if t > 0.3 and t < 4.0:
			hidden_ok = hidden_ok and not bool((rp.get("hero") as Node3D).visible)
			if sp is Node3D and is_instance_valid(sp) and (sp as Node3D).has_method("head_dir"):
				pitch_seen = maxf(pitch_seen, absf(((sp as Node3D).call("head_dir") as Vector3).y))
		if si < shots.size() and t >= float(shots[si]):
			await _shot("ride_%d" % si)
			si += 1
		else:
			await process_frame
	await create_timer(0.4).timeout
	var sp2: Variant = rp.get("_dr_serp")
	var back := bool((rp.get("hero") as Node3D).visible) and (sp2 == null or not is_instance_valid(sp2))
	var ok := absf(len_at_1 - 22.0) < 0.6 and hidden_ok and back and pitch_seen > 0.05
	print("[rremote] 驭龙远端 %s：1 秒时龙长 %.1f（应 22）· 驭龙中人身藏着 %s · 龙头俯仰最大 %.2f · 缩回后人身回来、龙清掉 %s" % [
			"PASS" if ok else "FAIL", len_at_1, str(hidden_ok), pitch_seen, str(back)])
	# 驭龙的一次性画面
	var p := Vector3(0.0, 6.0, 0.0)
	var f := Vector3.FORWARD
	var kinds := [[120, p, f, 0.0], [121, p, f, 0.0], [122, p + f * 2.0, f, 1.0], [123, Vector3(0.0, 0.0, 6.0), -f, 11.0],
		[124, p, (f + Vector3.DOWN * 0.3).normalized(), 24.0], [125, p + Vector3.RIGHT * 3.0, f, 1.0]]
	for k: Array in kinds:
		Kit.remote_fx(int(k[0]), k[1], k[2], float(k[3]), Color.WHITE)
		var t1 := Time.get_ticks_msec()
		var shot := false
		while Time.get_ticks_msec() - t1 < 1000:
			if not shot and Time.get_ticks_msec() - t1 > 300:
				shot = true
				await _shot("fx_%d" % int(k[0]))
			else:
				await process_frame
	print("[rremote] 一次性画面 120 ~ 125 放完")
	quit()
