extends RefCounted
## 羽状光流（shaders/nova_fx/nv_plume.gdshader）的入口。2026-12-15 负责人：「游戏内很多三角形像刺一样的爆炸特效，太丑，
## 周围爆开的特效要细腻」—— 老画法是拿 cg_gate_wave 画一个根宽梢尖的实心三角（w1 = 0、w0 ≥ 0.6）。
## 那张着色器的参数名这张全有，所以只在选着色器的地方问一句 is_spike()，是就换成 SH，调用点不用改。
## 现在接的两处：heroes/cg_gate.gd（剑觉醒终结）、heroes/sn_art.gd（拳四招 + 拳觉醒终结的底子）。
## 对照老画面：启动参数 -- --fx-spike-old

const SH := preload("res://shaders/nova_fx/nv_plume.gdshader")

static var _old := -1


## p = 传给 cg_gate_wave 的参数表：是不是在画「尖刺」
static func is_spike(p: Dictionary) -> bool:
	if _old < 0:
		_old = 1 if OS.get_cmdline_user_args().has("--fx-spike-old") else 0
	if _old == 1:
		return false
	return float(p.get("w1", 0.08)) <= 0.001 and float(p.get("w0", 0.5)) >= 0.6
