extends Node
## 伤害飘字逐字动效的走查（2026-12-09，用户：出现时从左往右逐字从小变大，消失也一样）：`-- --dmg-pop-test [--touch]`。
## 试剑台里在主角前面依次飘四档字（普通 / 重击 / 高伤 / 大招，外加带单位的「2.3万」），每一档按时间抓一排小图拼成胶片：
## _shots/preview/dmgpop_film.jpg（每行一档，从左到右 = 入场 → 停住 → 逐字缩没）。故意不写 class_name。

const DmgPop := preload("res://scripts/dmg_pop.gd")

var m: Node
var arg := ""
var fails := 0

## 2026-12-14 数字改成写全（不带万 / 亿）：四档各给一个越来越长的数（四位 → 十位），看长数字挤不挤、出不出框
## 2026-12-14 加两行暴击（第三项 = 暴击）：普通的一下暴击（至少升到高伤档的字号、黄橙色 +「暴击」签）、高伤档对照着看分不分得开
const CASES := [[0, 1165.0], [1, 438000.0], [2, 23400000.0], [3, 7461000000.0], [0, 7718.0, true], [2, 23400000.0, true]]
const CW := 880
const CH := 200


func _ready() -> void:
	_run.call_deferred()


func say(s: String) -> void:
	print("[dmgpop] ", s)


func wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


func _run() -> void:
	var cam0: Node = m.get("cam")
	if cam0 != null:
		cam0.set("capture_mouse", false)
	await wait(2.0)
	await m.call("_goto_test_hall")
	await wait(6.0)      # 手机档跳过去有一段空间跳跃 + 载入
	var player: Node3D = m.get("player")
	var rows: Array = []
	for cs: Array in CASES:
		var tier: int = cs[0]
		var cam := get_viewport().get_camera_3d()
		var fwd := -cam.global_basis.z
		fwd.y = 0.0
		var pos := player.global_position + fwd.normalized() * 3.0 + Vector3(0, 1.4, 0)
		var n0 := DmgPop.n_spawned
		var is_crit: bool = cs.size() > 2 and bool(cs[2])
		if is_crit:
			tier = maxi(tier, 2)
		DmgPop.spawn(pos, float(cs[1]), {"tier": tier, "crit": is_crit})
		var life: float = (DmgPop.TIERS[tier] as Array)[2]
		var ex0 := life * 0.58
		var want: Array = [0.03, 0.07, 0.11, 0.16, 0.24, 0.36, ex0 + 0.04, ex0 + 0.1, ex0 + 0.17, ex0 + 0.26]
		var t0 := Time.get_ticks_usec()
		var frames: Array = []
		var k := 0
		while k < want.size():
			await RenderingServer.frame_post_draw
			var t := float(Time.get_ticks_usec() - t0) * 1e-6
			if t >= float(want[k]):
				var img := get_viewport().get_texture().get_image()
				var cv := get_viewport().get_camera_3d()
				var sp := cv.unproject_position(pos) if cv != null else Vector2(get_viewport().get_visible_rect().size * 0.5)
				var r := Rect2i(int(sp.x) - CW / 2, int(sp.y) - CH / 2 - 40, CW, CH)
				r = r.intersection(Rect2i(Vector2i.ZERO, img.get_size()))
				frames.append([img.get_region(r), t])
				while k < want.size() and t >= float(want[k]):
					k += 1
			if t > life + 0.5:
				break
		if DmgPop.n_spawned == n0:
			fails += 1
			say("FAIL 档 %d 没飘出来" % tier)
		rows.append(frames)
		say("档 %d 抓了 %d 帧" % [tier, frames.size()])
		await wait(0.5)
	# 拼胶片
	var cols := 10
	var sw := CW / 2
	var sh := CH / 2
	var film := Image.create(cols * sw, rows.size() * sh, false, Image.FORMAT_RGB8)
	for ri in rows.size():
		var fr: Array = rows[ri]
		for ci in mini(fr.size(), cols):
			var im: Image = (fr[ci] as Array)[0]
			im.convert(Image.FORMAT_RGB8)
			im.resize(sw, sh, Image.INTERPOLATE_BILINEAR)
			film.blit_rect(im, Rect2i(Vector2i.ZERO, Vector2i(sw, sh)), Vector2i(ci * sw, ri * sh))
	film.save_jpg("res://_shots/preview/dmgpop_film.jpg", 0.85)
	say("胶片 _shots/preview/dmgpop_film.jpg")
	say("总计 失败 %d 项" % fails)
	get_tree().quit(0 if fails == 0 else 1)
