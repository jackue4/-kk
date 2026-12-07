extends RefCounted
## 雷神宙斯走查分片 lz48_x1（2026-12-07）：特效库 lz_vfx.gd 放进真实关卡（试剑台）里看一遍 —— 不经过 kit，直接在主角和木桩之间调库。
##   python -I _tasks/inherit/leishen_zeus/tools/gpu_run.py _shots/lz2_x1 --v2 -- --tsb-show=yujian --tsb-only=lz48_x1 --touch
##       [--gl]（放在第一个 -- 前面）兼容渲染器 · [--lz-x1-aw] 觉醒配色 · [--lz-x1-nopost] 不让库去动 lz_post 的全屏后处理
## 连拍存 _shots/preview/tsb_yujian_lz48_x1_<段>_<n>.jpg（兼容渲染器加 gl 前缀：lz48_x1gl_…；觉醒再加 aw）。
## 查三件事：每个函数在真实关卡里返回了节点 · 搭一次要多少毫秒（天雷 / 光液环这种大件）· 放完 3 秒后一个不剩。
## 故意不写 class_name。

const LzVfx := preload("res://scripts/inherit/leishen_zeus/lz_vfx.gd")
const SELF_VFX := "res://scripts/inherit/leishen_zeus/lz_vfx.gd"

var _w: RefCounted
var _s: Node
var _tag := "lz48_x1"


func _snaps(seg: String, n: int, every: float) -> void:
	for i in n:
		await _s.call("snap", "%s_%s_%d" % [_tag, seg, i])
		await _s.call("wait", every)


func _ms(t0: int) -> float:
	return float(Time.get_ticks_usec() - t0) / 1000.0


func _left() -> int:
	var c := 0
	if Vfx.root == null:
		return 0
	for n: Node in Vfx.root.get_children():
		var sc: Script = n.get_script()
		if sc != null and sc.resource_path == SELF_VFX:
			c += 1
	return c


func run(w: RefCounted) -> void:
	_w = w
	_s = w.get("s")
	var args := OS.get_cmdline_user_args()
	var aw := args.has("--lz-x1-aw")
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		_tag += "gl"
	if aw:
		_tag += "aw"
	if args.has("--lz-x1-nopost") and Vfx.root != null:
		Vfx.root.set_meta("lzv_no_post", true)
	_s.call("_reset")
	_s.call("_park", 7.0)
	await _s.call("wait", 0.6)
	# 主角落地后会自己贴到木桩跟前（挡在镜头正中），所以特效都摆在木桩这一排的两侧 / 后面，按镜头的左右和前后来定位
	var cam: Camera3D = _s.get_viewport().get_camera_3d()
	var d: Vector3 = (w.call("_d", 1) as Node3D).global_position
	var fwd := -cam.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	var gy := d.y
	var a_l := d - right * 4.5 + fwd * 1.5      # 左边空地
	var a_r := d + right * 4.5 + fwd * 1.5      # 右边空地
	var a_b := d + fwd * 6.0                    # 木桩后面
	a_l.y = gy
	a_r.y = gy
	a_b.y = gy
	var made := 0
	var want := 0

	# 一、闪电：横着穿过画面的一道 + 斜着打到地上的一道
	var t0 := Time.get_ticks_usec()
	want += 2
	made += int(LzVfx.bolt(null, a_l + Vector3(0.0, 2.6, 0.0), a_r + Vector3(0.0, 1.2, 0.0), aw, {"ends": 2}) != null)
	made += int(LzVfx.bolt(null, a_b + Vector3(0.0, 4.5, 0.0) - right * 2.0, a_b + right * 1.0, aw, {"width": 0.03, "forks": 1}) != null)
	var ms_bolt := _ms(t0)
	await _snaps("bolt", 4, 0.07)
	_s.call("flush")
	await _s.call("wait", 0.8)

	# 二、命中爆点：左边半空一个（侧向）+ 右边地上一个（贴地）
	want += 2
	made += int(LzVfx.impact(null, a_l + Vector3(0.0, 1.4, 0.0), -fwd, 1.2, aw) != null)
	made += int(LzVfx.impact(null, a_r, Vector3.UP, 2.2, aw) != null)
	await _snaps("impact", 5, 0.06)
	_s.call("flush")
	await _s.call("wait", 1.0)

	# 三、天雷：先预警圈，再落（右边中档、木桩后面大档各一道；云高压到 5 米，游戏机位才看得见）
	want += 3
	made += int(LzVfx.warn(null, a_r, 2.6, 0.7, aw) != null)
	await _snaps("warn", 2, 0.3)
	await _s.call("wait", 0.1)
	t0 = Time.get_ticks_usec()
	made += int(LzVfx.strike(null, a_r, 2.6, aw, {"height": 5.0}) != null)
	var ms_strike := _ms(t0)
	await _snaps("strike", 7, 0.07)
	_s.call("flush")
	await _s.call("wait", 1.2)
	made += int(LzVfx.strike(null, a_b, 5.0, aw, {"height": 6.0}) != null)
	await _snaps("strike_big", 8, 0.07)
	_s.call("flush")
	await _s.call("wait", 1.4)

	# 四、光液环：左边半空一个竖着的（环面朝镜头）+ 右边地上一个平躺的
	want += 2
	t0 = Time.get_ticks_usec()
	made += int(LzVfx.ring(null, a_l + Vector3(0.0, 1.8, 0.0), -fwd, 1.6, aw) != null)
	var ms_ring := _ms(t0)
	await _snaps("ring", 6, 0.06)
	_s.call("flush")
	await _s.call("wait", 0.5)
	made += int(LzVfx.ring(null, a_r + Vector3(0.0, 0.25, 0.0), Vector3.UP, 2.4, aw) != null)
	await _snaps("ring_flat", 5, 0.07)
	_s.call("flush")
	await _s.call("wait", 0.6)

	# 五、矛飞一趟（从左到右横穿画面）：聚拢 → 拖尾 + 光丝 → 余辉线 → 命中 → 麻痹
	want += 5
	var hand := a_l + Vector3(0.0, 1.6, 0.0)
	var chest := a_r + Vector3(0.0, 1.2, 0.0)
	var dir := (chest - hand).normalized()
	made += int(LzVfx.gather(null, hand, 1.6, 0.5, aw, {"axis": dir, "len": 2.2}) != null)
	await _snaps("gather", 4, 0.13)
	var dart := Node3D.new()
	Vfx.root.add_child(dart)
	dart.global_position = hand
	made += int(LzVfx.trail(dart, aw) != null)
	made += int(LzVfx.streaks(null, hand, dir, 5.0, aw) != null)
	var fly := 0.2
	var k := 0
	var shots := 0
	var el := 0.0
	while el < fly:
		await _s.get_tree().process_frame
		el += _s.get_process_delta_time()
		if not is_instance_valid(dart):
			break
		dart.global_position = hand.lerp(chest, minf(el / fly, 1.0))
		if k % 3 == 1:
			await _s.call("snap", "%s_fly_%d" % [_tag, shots])
			shots += 1
		k += 1
	if is_instance_valid(dart):
		dart.queue_free()
	made += int(LzVfx.afterglow(null, hand, chest, aw) != null)
	LzVfx.impact(null, chest, -dir, 1.6, aw)
	made += int(LzVfx.para(w.call("_d", 2) as Node3D, 1.2, aw) != null)
	await _snaps("hit", 6, 0.1)
	_s.call("flush")
	await _s.call("wait", 0.8)

	# 六、烟
	want += 1
	made += int(LzVfx.smoke(null, a_l + Vector3(0.0, 0.3, 0.0), 1.2, aw, {"ground": true}) != null)
	await _snaps("smoke", 3, 0.3)
	_s.call("flush")

	await _s.call("wait", 3.2)
	var left := _left()
	var ok := made == want and left == 0
	_w.call("_say", "lz48_x1 %s：库函数返回节点 %d / %d · 放完 3 秒后剩 %d 个 · 搭一次：闪电两道 %.1f 毫秒 · 天雷 %.1f · 光液环 %.1f（%s%s）" % [
		_w.call("_pf", ok), made, want, left, ms_bolt, ms_strike, ms_ring, "兼容渲染器" if _tag.contains("gl") else "桌面渲染器", " 觉醒配色" if aw else ""])
