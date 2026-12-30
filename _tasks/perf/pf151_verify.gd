extends SceneTree
## PF-151：用 --headless --script res://_tasks/perf/pf151_verify.gd 单独回放。
## 旧版在 bdbe6eb5e 的隔离工程放同一脚本并加 -- --pf151-before，验证能否复现两项旧故障。
## 不写玩家设置。这里只模拟时间和通知，draw 留空，真包固定镜头另测。

const Perf := preload("res://scripts/perf_kit/pk_level.gd")
const Quality := preload("res://scripts/quality.gd")

var before := OS.get_cmdline_user_args().has("--pf151-before")
var checks := 0
var failures := 0
var windows := 0
var track := ""
var sun := DirectionalLight3D.new()


# 进入关卡时主场景常已盖幕，复现先切换、后挂载和取消切换两种顺序。
class TransitionHost extends Node:
	signal scene_switching_changed(active: bool)
	var _switching := true

	func change(active: bool) -> void:
		_switching = active
		scene_switching_changed.emit(active)


func _initialize() -> void:
	_run.call_deferred()


func _expect(label: String, valid: bool) -> void:
	checks += 1
	if not valid:
		failures += 1
		push_error("PF151 " + track + " " + label)


func _start(label: String, selection := "high") -> Perf:
	track = label
	# 只替换选档输入。日光、缩放和特效仍走正式步骤，重建时检查上一轮是否已经撤档。
	Quality._id = selection
	_expect("入场基准", is_equal_approx(root.scaling_3d_scale, 0.8) and is_equal_approx(sun.directional_shadow_max_distance, 320.0))
	var pk := Perf.attach(root, {"tier": 2, "sun": sun}) as Perf
	_expect("新轮无历史", pk.lv == 0 and pk._cap_n == 0 and pk._good_t == 0.0 and pk._up_wait == 5.0)
	return pk


func _feed(pk: Perf, ms: float, count: int, busy := 2.0) -> void:
	for i in count:
		# 按原窗口累计量记录结束时的实际平均值，不复制判档逻辑或按固定帧数猜窗口。
		var n := pk._n
		var total := pk._sum
		var old := pk.lv
		pk._t += ms * 0.001
		pk._busy = busy
		pk._govern(ms)
		if n > 0 and pk._n == 0 and pk._win_t == 0.0:
			windows += 1
			var why := "保持"
			if pk.lv > old:
				why = "慢帧收紧"
			elif pk.lv < old:
				why = "稳定回升" if not pk._capped else "锁帧回升"
			elif pk._capped:
				why = "锁帧确认" if pk._cap_n == 6 else "锁帧等待"
			print("PF151 WINDOW ", JSON.stringify({"track": track, "window": windows, "frames": n + 1,
					"fps": 1000.0 * (n + 1) / (total + ms), "draw": null, "lv": pk.lv, "why": why,
					"cap": pk._cap_n, "good": pk._good_t, "wait": pk._up_wait}))


func _long_frames() -> void:
	var pk := _start("长帧与重入")
	_feed(pk, 25.0, 39)
	_feed(pk, 150.0, 1)
	_feed(pk, 25.0, 40)
	_expect("孤立停顿丢弃残窗和随后一秒", pk.lv == 0 and pk._n == 0)
	_feed(pk, 250.0, 12)
	_expect("首帧隔离后尚不足十二帧", pk.lv == 0)
	_feed(pk, 250.0, 1)
	_expect("连续四帧每秒能收紧", pk.lv == (0 if before else 2))
	_feed(pk, 121.0, 24)
	_expect("固定档不越界", pk.lv == (0 if before else 2)
			and is_equal_approx(root.scaling_3d_scale, 0.8) and is_equal_approx(sun.directional_shadow_max_distance, 320.0))
	pk.free()
	pk = _start("自动档主线程与显卡", "auto")
	_feed(pk, 130.0, 13, 48.0)
	_expect("主线程慢先收特效与日光", pk.lv == (0 if before else 2)
			and is_equal_approx(sun.directional_shadow_max_distance, 320.0 if before else 176.0))
	_feed(pk, 130.0, 12)
	_expect("显卡慢才收分辨率", is_equal_approx(root.scaling_3d_scale, 0.8 if before else 0.68))
	pk.free()


func _background() -> void:
	var pk := _start("失焦与后台交错")
	_feed(pk, 25.0, 40)
	_feed(pk, 16.0, 63 * 4)
	pk.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	pk.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_feed(pk, 900.0, 18)
	pk.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_feed(pk, 25.0, 80)
	if not before:
		_expect("已恢复但未聚焦不能累计", pk.lv == 1 and pk._good_t == 0.0 and pk._n == 0)
	pk.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	_feed(pk, 25.0, 40)
	if not before:
		_expect("回前台保档并隔离首秒", pk.lv == 1 and pk._n == 0)
	_feed(pk, 16.0, 63 * 4)
	if not before:
		_expect("不拼接后台前后的稳定窗", pk.lv == 1)
	_feed(pk, 16.0, 63)
	if not before:
		_expect("回前台重新稳五窗", pk.lv == 0)
	pk.free()


func _lock_and_recover() -> void:
	var pk := _start("锁帧与反跳")
	_feed(pk, 33.4, 30 * 5)
	_expect("前五窗不判锁帧", pk.lv == 2 and not pk._capped)
	var history := pk._stack.duplicate()
	_feed(pk, 33.4, 30)
	_expect("第六窗确认并保留档位", pk._capped and (pk.lv == 0 if before else pk._stack == history))
	_feed(pk, 33.4, 30 * 4)
	_expect("回升不能提前", pk.lv == (0 if before else 2))
	_feed(pk, 33.4, 30)
	_expect("每次仅回一档", pk.lv == (0 if before else 1))
	_feed(pk, 25.0, 40 * 3)
	if not before:
		_expect("解除锁帧后反跳只翻一次", not pk._capped and pk.lv == 2 and pk._up_wait == 10.0)
	_feed(pk, 16.0, 63 * 9)
	if not before:
		_expect("九个稳窗仍等待", pk.lv == 2)
	_feed(pk, 16.0, 63)
	if not before:
		_expect("第十窗只回一档", pk.lv == 1)
	_feed(pk, 16.0, 63 * 10)
	_expect("持续稳定回满", pk.lv == 0)
	pk.free()
	pk = _start("伪锁帧")
	# 均值 33.4 毫秒且全是慢帧，实际上长短交替。只靠均值会在第六窗误放全档。
	for i in 6 * 15:
		_feed(pk, 24.0, 1)
		_feed(pk, 42.8, 1)
	_expect("抖动不能当锁帧", pk._capped == before and pk.lv == (0 if before else 2))
	pk.free()
	pk = _start("锁帧候选中断")
	_feed(pk, 33.4, 30 * 5)
	_feed(pk, 500.0, 1)
	_feed(pk, 25.0, 40)
	_feed(pk, 33.4, 30)
	_expect("无效窗隔断锁帧候选", pk._capped == before and pk._cap_n == (6 if before else 1))
	pk.free()


func _transition() -> void:
	var host := TransitionHost.new()
	root.add_child(host)
	current_scene = host
	var pk := _start("联机切图与重连", "auto")
	_feed(pk, 260.0, 80)
	_expect("先盖幕再建场，预热不降档", pk.lv == 0 and pk._n == 0 and pk.stats.down == 0)
	pk._f0 = 123
	host.change(false)
	_expect("忽略跨揭幕间隔", pk._f0 == 0)
	_feed(pk, 25.0, 40)
	_expect("揭幕后正常收紧", pk.lv == 1)
	_feed(pk, 16.0, 63 * 4)
	host.change(true)
	_feed(pk, 230.0, 36)
	_expect("再次盖幕保持档位并清空残窗", pk.lv == 1 and pk._n == 0 and pk._good_t == 0.0)
	host.change(false)
	_feed(pk, 16.0, 63 * 4)
	_expect("不能拼接过场前的稳定窗", pk.lv == 1)
	_feed(pk, 16.0, 63)
	_expect("仍可逐级恢复", pk.lv == 0)
	root.remove_child(pk)
	_expect("离树解绑", host.scene_switching_changed.get_connections().is_empty())
	pk.free()
	current_scene = null
	host.free()


func _run() -> void:
	Quality.baseline = false
	Quality.set_scale_base(root, 0.8)
	root.add_child(sun)
	sun.directional_shadow_max_distance = 320.0
	_long_frames()
	_background()
	_lock_and_recover()
	if not before:
		_transition()
	sun.free()
	print("PF151 RESULT before=%s checks=%d failures=%d windows=%d" % [before, checks, failures, windows])
	quit(0 if failures == 0 else 1)
