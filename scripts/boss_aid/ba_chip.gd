extends CanvasLayer
## Boss 战休战的小牌子（BA-01，2026-12-15）：Boss 血条上面那一行的右头，一枚圆角深色片（血条下面是题名 / 播报的地方，别去挤）。
## · 只讲休战。**不提来了多少人 / 谁来帮忙**：负责人 2026-12-15 定，来的人要像同服玩家自己凑过来的，界面上不点破；
## · 房里有别的真人时：打的时候写「Boss 战中 · 玩家休战」，打完倒数「休战 N 秒」，到 0 收掉。单机没有 PvP，不写休战。
## 按真实时间走；写完自己删。故意不写 class_name。

const VK := preload("res://scripts/vivid/vk.gd")
const Soft := preload("res://scripts/vivid/vk_soft.gd")
const Truce := preload("res://scripts/boss_aid/ba_truce.gd")

var squad: Node = null
var mobile := false

var _c: Control
var _a := 0.0
var _txt := ""
var _num := ""
var _col := Color.WHITE
var _online := false
var _last := 0
var _idle := 0.0
var _row := 92.0                # 名签那一行的中线（900 高的尺子；剑冢的血条低一点）


func _ready() -> void:
	layer = 11
	_c = Control.new()
	_c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_c.draw.connect(_draw_chip)
	if squad != null and str(squad.get("key")) == "arena":
		_row = 178.0      # 那边血条上面一行的右头压着入口圆钮，挪到条下面
	add_child(_c)


func _process(_dt: float) -> void:
	var us := Time.get_ticks_usec()
	var dt := clampf(float(us - _last) * 1e-6, 0.0, 0.1) if _last > 0 else 0.0
	_last = us
	var t := ""
	var num := ""
	var live := squad != null and is_instance_valid(squad)
	var on := live and not bool(squad.get("ended"))
	if live:
		_online = bool(squad.call("_online"))
	if _online:
		if on and bool(squad.get("_tr_on")):
			t = "Boss 战中 · 玩家休战"
			_col = VK.BLUE
		elif Truce.active():
			t = "玩家休战"
			num = "%d 秒" % ceili(Truce.left())
			_col = VK.YELLOW
	if t != "":
		if t != _txt or num != _num:
			_txt = t
			_num = num
			_c.queue_redraw()
		_idle = 0.0
	else:
		_idle += dt
	var goal := 1.0 if t != "" else 0.0
	if not is_equal_approx(_a, goal):
		_a = move_toward(_a, goal, dt / 0.18)
		_c.queue_redraw()
	if not on and _a <= 0.0 and _idle > 0.5:
		queue_free()


func _draw_chip() -> void:
	if _a <= 0.005 or _txt == "":
		return
	var vs := _c.size
	var k := vs.y / 900.0
	var fs := maxi(int(17.0 * k), 13)
	var f := VK.body()
	var w1 := VK.text_w(f, _txt, fs)
	var w2 := VK.text_w(f, _num, fs) + 12.0 * k if _num != "" else 0.0
	var h := float(fs) + 12.0 * k
	var w := w1 + w2 + 44.0 * k
	var right := (vs.x + minf(640.0 * k, vs.x * 0.46)) * 0.5
	var r := Rect2(Vector2(roundf(right - w), roundf((_row - 8.0 * (1.0 - _a)) * k - h * 0.5)), Vector2(w, h))
	VK.fill(_c, Soft.rr(r, h * 0.5), Color(VK.GLASS, VK.GLASS.a * _a))
	_c.draw_circle(Vector2(r.position.x + 18.0 * k, r.get_center().y), 4.0 * k, Color(_col, _a), true, -1.0, true)
	var x := r.position.x + 30.0 * k
	VK.text(_c, f, _txt, x, r.get_center().y, fs, Color(1, 1, 1, _a))
	if _num != "":
		VK.text(_c, f, _num, x + w1 + 12.0 * k, r.get_center().y, fs, Color(_col.lightened(0.25), _a))
