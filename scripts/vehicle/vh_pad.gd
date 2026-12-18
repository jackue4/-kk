extends RefCounted
## VH-01 载具 · 输入整形：摇杆死区 + 曲线，手柄怎么读。手柄：右扳机油门 · 左扳机刹车 · 左摇杆方向 · A 手刹 · X / B 氮气 · 右摇杆看四周 · Y 下车 · 上键换车 · Back 回到路上。
## 死区只用来消摇杆漂移，曲线让中间好微调（每辆车的 expo 不一样）。故意不写 class_name。

const DEAD := 0.12
var _used := 0.0


## 死区以内算 0，外面重新拉满 0~1，再过一条幂曲线
static func shape(v: float, dead: float, expo: float) -> float:
	var a := absf(v)
	if a <= dead:
		return 0.0
	return signf(v) * pow(clampf((a - dead) / (1.0 - dead), 0.0, 1.0), expo)


func read(expo: float) -> Array:
	var gas := clampf(Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT), 0.0, 1.0)
	var brk := clampf(Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT), 0.0, 1.0)
	var st := shape(-Input.get_joy_axis(0, JOY_AXIS_LEFT_X), DEAD, 1.35 * expo)
	var hand := Input.is_joy_button_pressed(0, JOY_BUTTON_A)
	var nos := Input.is_joy_button_pressed(0, JOY_BUTTON_X) or Input.is_joy_button_pressed(0, JOY_BUTTON_B)
	if gas + brk + absf(st) > 0.05 or hand or nos:
		_used = 1.0
	return [gas if gas > 0.04 else 0.0, brk if brk > 0.04 else 0.0, st, hand, nos,
		shape(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), DEAD, 1.4), shape(Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y), DEAD, 1.4)]


## 撞一下 / 点火：只有正在用手柄的人才震
func rumble(weak: float, strong: float, sec: float) -> void:
	if _used > 0.0:
		Input.start_joy_vibration(0, weak, strong, sec)


func stop() -> void:
	if _used > 0.0:
		Input.stop_joy_vibration(0)
	_used = 0.0
