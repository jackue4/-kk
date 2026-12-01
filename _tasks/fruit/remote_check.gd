extends SceneTree
## 化龙果实：别人那边看到的画面（kit_dragon.remote_fx，号段 100 ~ 110）挨个放一遍，看有没有运行时报错、顺手拍几张。
## 用法：python -I _tasks/trailer/run_hidden.py . <日志> --resolution 1280x720 -s res://_tasks/fruit/remote_check.gd
## 图在 _shots/preview/dremote_<号>.jpg。测试脚本：故意不写 class_name。

const Kit := preload("res://scripts/heroes/kit_dragon.gd")

var cam: Camera3D


func _init() -> void:
	var world := Node3D.new()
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
	pm.size = Vector2(120.0, 120.0)
	fl.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.72, 0.72, 0.7)
	fl.material_override = fm
	world.add_child(fl)
	cam = Camera3D.new()
	world.add_child(cam)
	cam.position = Vector3(9.0, 6.0, 14.0)
	cam.look_at_from_position(cam.position, Vector3(0.0, 1.5, -6.0))
	var fx := Node3D.new()
	world.add_child(fx)
	Vfx.root = fx
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var p := Vector3(0.0, 1.2, 0.0)
	var f := Vector3.FORWARD
	var kinds := [[Kit.FX_EAT, p, Vector3.UP, 0.0], [Kit.FX_INHALE, p + Vector3.UP * 0.6, f, 0.0], [Kit.FX_BREATH, p + Vector3.UP * 0.6, f, 18.0],
		[Kit.FX_BREATH, p + Vector3.UP * 0.6, f, 1028.0], [Kit.FX_CLAW, p + f * 1.2, f, 1.0], [Kit.FX_CLAW, p + f * 1.2, f, 1001.35],
		[Kit.FX_TAIL, Vector3.ZERO, f, 7.0], [Kit.FX_SUMMON, p, f, 0.0], [Kit.FX_ROAR, p, f, 1001.0], [Kit.FX_VORTEX, p, f, 0.0],
		[Kit.FX_VORTEX, p, f, 1.0], [Kit.FX_TAKEOFF, p, Vector3.UP, 0.0], [Kit.FX_DIVE, Vector3(0.0, 0.0, -8.0), Vector3.DOWN, 1.3], [Kit.FX_END, p, Vector3.UP, 0.0]]
	var n := 0
	for k: Array in kinds:
		Kit.remote_fx(int(k[0]), k[1], k[2], float(k[3]), Color.WHITE)
		var t0 := Time.get_ticks_msec()
		var shot := false
		while Time.get_ticks_msec() - t0 < 900:
			await process_frame
			if not shot and Time.get_ticks_msec() - t0 > 320:
				shot = true
				await RenderingServer.frame_post_draw
				var img := get_root().get_texture().get_image()
				img.resize(640, 360, Image.INTERPOLATE_BILINEAR)
				img.save_jpg("res://_shots/preview/dremote_%02d_%d.jpg" % [n, int(k[0])], 0.85)
		n += 1
		print("[remote] %d ok" % int(k[0]))
	print("[remote] done")
	quit()
