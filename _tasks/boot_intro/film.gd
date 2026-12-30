extends RefCounted
## 大屏节目里的主角动画：游戏里的主角（阿拉灯）摆真实招式，透明底逐帧拍下来，合成和压缩在 bake.py。
## 由 city_shot.gd 的 run 命令现场跑：python city.py - res://_tasks/boot_intro/film.gd
const VoxelHero := preload("res://scripts/voxel_hero.gd")
const HeroSkin := preload("res://scripts/hero_skin.gd")
const Rig := preload("res://scripts/fighter_rig.gd")
const Poses := preload("res://scripts/combat_poses.gd")
const Blade := preload("res://scripts/blade_flow.gd")
const N := 16
const SIZE := Vector2i(960, 540)
# 名字: [朝向(弧度), 相机高, 看向高, 画面装多少米高, 有没有剑, [[起始秒, 招式], …], 总秒数]
const CLIPS := {
	"run": [PI * 0.5 + 0.80, 1.0, 0.95, 2.30, false, [], 0.0],
	"fly": [PI * 0.5 + 0.55, 0.9, 0.95, 3.00, false, [[-0.9, "f1"]], 1.4],
	"sword": [PI * 0.5 + 1.05, 1.1, 0.95, 2.80, true, [[0.08, "a1"], [0.40, "a2"], [0.76, "ck_iai"]], 1.28],
	"fist": [PI * 0.5 + 0.90, 1.0, 0.95, 2.30, false, [[0.04, "f1"], [0.24, "f2"], [0.44, "f1"], [0.66, "f5"]], 1.12],
}


static func run(tool: SceneTree) -> void:
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_8X
	vp.size = SIZE
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tool.root.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1.0, 0.98, 0.96)
	env.ambient_light_energy = 0.62
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	for l: Array in [[Vector3(0.5, -0.72, -1.0), 0.95, Color.WHITE], [Vector3(-0.7, -0.25, 1.0), 0.9, Color(0.6, 0.8, 1.0)]]:
		var d := DirectionalLight3D.new()
		d.basis = Basis.looking_at((l[0] as Vector3).normalized(), Vector3.UP)
		d.light_energy = l[1]
		d.light_color = l[2]
		vp.add_child(d)
	var cam := Camera3D.new()
	cam.fov = 24.0
	cam.near = 0.2
	cam.far = 60.0
	vp.add_child(cam)
	cam.current = true
	var path := {}
	for clip: String in CLIPS:
		var marks := []
		var c: Array = CLIPS[clip]
		var turn := Node3D.new()
		vp.add_child(turn)
		turn.rotation.y = c[0]
		var hero := VoxelHero.new({}, true, false, 0, HeroSkin.player_key())
		turn.add_child(hero)
		var weapon: Node3D = Blade.make(Color(0.45, 0.75, 1.0), 3) if c[4] else Node3D.new()
		var rig := Rig.new(hero, weapon, 1.0, -0.375, Blade.tip_of(weapon))
		var skin: Object = hero.get("skin")
		if skin != null:
			skin.set("manual", true)
		var dist := float(c[3]) * 0.5 / tan(deg_to_rad(cam.fov) * 0.5)
		var eye := Vector3(0.0, c[1], dist)
		cam.transform = Transform3D(Basis.looking_at(Vector3(0.0, c[2], 0.0) - eye, Vector3.UP), eye)
		var long := float(c[6])
		if clip == "run":
			var native: Array = skin.get("_clip_run") if skin != null else []
			long = (native[0] as Animation).length if not native.is_empty() else 0.7
			print("[film] run ", long)
		rig.snap(Poses.get_pose("stance" if c[4] else "f_idle"))
		var acts: Array = (c[5] as Array).duplicate()
		var t := -1.0          # 先空走一秒，待机和跑步的混合走到位
		var sub := 6
		var step := long / N / sub
		for i in roundi(1.0 / step) + N * sub:
			t = (i - roundi(1.0 / step)) * step
			while not acts.is_empty() and t >= float(acts[0][0]):
				rig.play(str(acts[0][1]))
				acts.pop_front()
			var fight := clip != "run"
			hero.animate(step, t * TAU / long, 0.0 if fight else 1.0, false, clip == "fly")
			rig.w_up_target = 1.0 if fight else 0.0
			rig.w_leg_target = 1.0 if fight else 0.0
			rig.update(step)
			rig.apply(step)
			hero.stream_step(step)
			if skin != null:
				skin.call("tick", step)
			await tool.process_frame
			if i >= roundi(1.0 / step):      # 剑尖、手心在画面里的位置：剑光和拳风照着画
				var a := cam.unproject_position(rig.tip_pos()) / Vector2(SIZE)
				var b := cam.unproject_position(rig.hand_pos()) / Vector2(SIZE)
				marks.append([snappedf(a.x, 0.0001), snappedf(a.y, 0.0001), snappedf(b.x, 0.0001), snappedf(b.y, 0.0001)])
			if i >= roundi(1.0 / step) and (i - roundi(1.0 / step)) % sub == 0:
				await RenderingServer.frame_post_draw
				vp.get_texture().get_image().save_png("%s/film_%s_%02d.png" % [tool.get("dir"), clip, (i - roundi(1.0 / step)) / sub])
		path[clip] = marks
		turn.queue_free()
	vp.queue_free()
	var f := FileAccess.open(str(tool.get("dir")) + "/film.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(path))
	f.close()
