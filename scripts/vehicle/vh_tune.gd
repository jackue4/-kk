extends RefCounted
## VH-01 载具 · 车表：每辆车一套操控档案（HandlingProfile）。调手感只改这个文件；运行时在 F10 GM 面板「载具」页（vh_box.gd）边开边调，满意了把数抄回来。
## 长度米、时间秒、角度弧度、力按加速度算（米 / 秒²，质量已经除掉）；车头朝 +z，左边是 +x。尺寸是烘网格时定的（_tasks/vehicle/bake_lib.py 的 CARS）。
## 故意不写 class_name。

## 2026-12-17 VS-01 加了四台（扭扭车 / 先行者 / 观光车 / 南瓜车）：只往后加，不改前四台的位置（联机状态包里按这个下标发车型，3 位最多 8 台）
const ORDER := ["meteor", "wolf", "cat", "wild", "twist", "pioneer", "duck", "pump"]

## ---- 每一项是什么 ----
## 动力  top 极速 · acc 推力 · curve 推力往极速掉得多晚（大 = 一直有劲，小 = 低速猛后面没了）· launch 起步多给几成 · brake 刹车 · gears 各挡换挡点（极速的几成）
##       nos 蓝氮推力 · nos_top 氮气极速倍数 · tank 蓝氮烧几秒 · fill 漂移攒氮的快慢 · mass 吨（只管撞东西谁掉速）
## 抓地  L 虚拟轴距（手感用，不是模型的）· cg 前轴压多少重量 · mu_f / mu_r 前 / 后轴最多能给的侧向力 · pk_f / pk_r 侧滑到多少角度抓地最大
##       fall_f / fall_r 过了最大以后剩几成 · aero 高速下压力多给几成抓地 · shift 加减速时重量前后挪多少 · pow_f / pow_r 油门占掉前 / 后轴多少侧向抓地
## 转向  lock 低速最大转角 · bite 高速满舵时前轮用到抓地峰值的几倍 · up / back 打方向 / 回正的快慢 · expo 摇杆曲线 · inertia 横摆惯性
## 辅助  resp 转向响应 · counter 反打辅助 · stab 横摆稳定 · tc 牵引控制（0~1）
## 漂移  d_kick 起漂多猛 · d_ang 最大角 · d_min 松着方向时的角（占最大角几成）· d_k / d_c 姿态弹簧 · d_gas 油门对角度的影响 · d_turn 漂移中拐弯的力
##       d_drive 漂移中动力剩几成 · d_loss 角度大时掉多少速 · d_rec 收尾抓地几秒长回来 · natural 油门踩狠了会不会自己甩出去
## 越野  off_grip 草地上抓地剩几成 · off_top 极速剩几成 · off_drag 阻力
## show = 性能卡上的五项（极速 加速 操控 漂移 越野）；exd = 喷口往上翘多少
## 车身  roll / dive 侧倾 / 点头幅度 · sus 悬挂软硬 · damp 回弹收得快慢；镜头 cam = [距离, 高, 跟得多快, 视野加几度]
const CARS := {
	# 超级跑车：下压力大、越快越稳、尾速最长；漂移角收着，甩起来但不夸张
	"meteor": {"show": [10, 8, 8, 5, 2], "name": "流星", "kind": "超级跑车", "skins": [0.0, 0.42, 0.72, 0.56],
		"wf": Vector3(0.881, 0.292, 0.629), "wr": Vector3(0.896, 0.337, -0.85), "rad": Vector2(0.279, 0.337), "box": Vector3(0.96, 1.5, 0.92),
		"exh": Vector3(0.144, 0.245, -1.46), "exr": 0.11, "tail": Vector3(0.80, 0.72, -1.40), "lamp": Vector3(0.66, 0.42, 1.22), "seat": Vector3(0.0, 0.22, -0.42),
		"top": 72.0, "acc": 16.5, "curve": 3.0, "launch": 0.10, "brake": 34.0, "gears": [0.0, 0.11, 0.21, 0.33, 0.47, 0.63, 0.81, 1.02],
		"nos": 17.0, "nos_top": 1.24, "tank": 4.6, "fill": 0.85, "mass": 1.3,
		"L": 2.65, "cg": 0.46, "mu_f": 23.0, "mu_r": 25.5, "pk_f": 0.105, "pk_r": 0.110, "fall_f": 0.90, "fall_r": 0.84, "aero": 0.26, "shift": 0.0045, "pow_f": 0.02, "pow_r": 0.08,
		"lock": 0.58, "bite": 1.00, "up": 5.6, "back": 13.0, "expo": 1.05, "inertia": 0.95, "resp": 7.5, "counter": 0.95, "stab": 0.80, "tc": 0.85,
		"d_kick": 0.85, "d_ang": 0.70, "d_min": 0.52, "d_k": 44.0, "d_c": 10.5, "d_gas": 0.10, "d_turn": 31.0, "d_drive": 0.80, "d_loss": 11.5, "d_rec": 0.35, "natural": 0.0,
		"off_grip": 0.66, "off_top": 0.55, "off_drag": 5.0, "roll": 0.0026, "dive": 0.0026, "sus": 190.0, "damp": 15.0, "cam": [5.9, 2.10, 5.6, 2.0]},
	# 肌肉 / 漂移车：低速扭矩最大、后轴松，油门踩狠了屁股自己出去；角度大、挂得住、漂着几乎不掉速，直线尾速一般
	"wolf": {"show": [7, 9, 5, 10, 3], "name": "战狼", "kind": "漂移肌肉车", "skins": [0.0, 0.30, 0.55, 0.80],
		"wf": Vector3(0.59, 0.241, 0.498), "wr": Vector3(0.774, 0.241, -0.348), "rad": Vector2(0.241, 0.241), "box": Vector3(1.02, 1.1, 1.3),
		"exh": Vector3(0.56, 1.20, -0.98), "exr": 0.17, "exd": -0.55, "tail": Vector3(0.80, 0.62, -0.95), "lamp": Vector3(0.42, 0.36, 0.86), "seat": Vector3(0.0, 0.30, -0.14),
		"top": 63.0, "acc": 18.5, "curve": 1.7, "launch": 0.22, "brake": 28.0, "gears": [0.0, 0.18, 0.35, 0.56, 0.80, 1.02],
		"nos": 20.0, "nos_top": 1.28, "tank": 4.0, "fill": 1.45, "mass": 1.7,
		"L": 2.90, "cg": 0.54, "mu_f": 20.0, "mu_r": 20.6, "pk_f": 0.125, "pk_r": 0.135, "fall_f": 0.92, "fall_r": 0.74, "aero": 0.06, "shift": 0.0075, "pow_f": 0.0, "pow_r": 0.60,
		"lock": 0.66, "bite": 1.08, "up": 5.0, "back": 11.5, "expo": 1.0, "inertia": 1.25, "resp": 4.6, "counter": 0.80, "stab": 0.30, "tc": 0.15,
		"d_kick": 1.10, "d_ang": 1.02, "d_min": 0.60, "d_k": 33.0, "d_c": 8.2, "d_gas": 0.34, "d_turn": 33.5, "d_drive": 1.12, "d_loss": 6.2, "d_rec": 0.65, "natural": 1.0,
		"off_grip": 0.70, "off_top": 0.62, "off_drag": 4.0, "roll": 0.0058, "dive": 0.0060, "sus": 105.0, "damp": 8.0, "cam": [5.7, 2.35, 4.4, 0.0]},
	# 轻型街车：最轻最灵，打方向立刻有；起步快、没尾速，氮气烧得久；撞什么都吃亏
	"cat": {"show": [4, 8, 10, 7, 3], "name": "喵喵", "kind": "轻型街车", "skins": [0.0, 0.28, 0.50, 0.86],
		"wf": Vector3(0.548, 0.294, 0.591), "wr": Vector3(0.548, 0.294, -0.252), "rad": Vector2(0.294, 0.294), "box": Vector3(0.74, 1.15, 1.2),
		"exh": Vector3(0.30, 0.24, -0.80), "exr": 0.075, "tail": Vector3(0.44, 0.43, -0.78), "lamp": Vector3(0.42, 0.60, 1.10), "seat": Vector3(0.0, 0.30, -0.16),
		"top": 54.0, "acc": 17.5, "curve": 2.1, "launch": 0.30, "brake": 32.0, "gears": [0.0, 0.17, 0.33, 0.53, 0.77, 1.02],
		"nos": 14.0, "nos_top": 1.30, "tank": 6.6, "fill": 1.10, "mass": 0.8,
		"L": 2.25, "cg": 0.58, "mu_f": 23.5, "mu_r": 23.8, "pk_f": 0.095, "pk_r": 0.100, "fall_f": 0.90, "fall_r": 0.80, "aero": 0.0, "shift": 0.0060, "pow_f": 0.10, "pow_r": 0.0,
		"lock": 0.74, "bite": 1.05, "up": 8.5, "back": 17.0, "expo": 0.95, "inertia": 0.72, "resp": 10.5, "counter": 0.95, "stab": 0.60, "tc": 0.60,
		"d_kick": 0.95, "d_ang": 0.82, "d_min": 0.50, "d_k": 58.0, "d_c": 11.0, "d_gas": 0.12, "d_turn": 33.0, "d_drive": 0.92, "d_loss": 8.0, "d_rec": 0.28, "natural": 0.0,
		"off_grip": 0.72, "off_top": 0.64, "off_drag": 3.6, "roll": 0.0066, "dive": 0.0062, "sus": 150.0, "damp": 7.5, "cam": [5.3, 2.10, 6.4, 0.0]},
	# 越野重车：四驱，草地上和公路上差不多快，撞车不掉速；车高、侧倾大、转向慢半拍，漂不出大角度
	"wild": {"show": [5, 6, 5, 3, 10], "name": "狂野", "kind": "越野重车", "skins": [0.0, 0.33, 0.60, 0.80],
		"wf": Vector3(0.798, 0.471, 0.828), "wr": Vector3(0.798, 0.471, -0.879), "rad": Vector2(0.465, 0.471), "box": Vector3(1.0, 1.32, 1.9),
		"exh": Vector3(0.50, 0.40, -1.22), "exr": 0.085, "tail": Vector3(0.47, 0.66, -1.24), "lamp": Vector3(0.74, 1.04, 1.24), "seat": Vector3(0.28, 0.66, -0.20),
		"top": 58.0, "acc": 13.5, "curve": 1.9, "launch": 0.25, "brake": 27.0, "gears": [0.0, 0.16, 0.32, 0.52, 0.76, 1.02],
		"nos": 16.0, "nos_top": 1.24, "tank": 5.4, "fill": 0.95, "mass": 2.6,
		"L": 2.85, "cg": 0.50, "mu_f": 18.5, "mu_r": 19.6, "pk_f": 0.140, "pk_r": 0.150, "fall_f": 0.94, "fall_r": 0.90, "aero": 0.0, "shift": 0.0065, "pow_f": 0.04, "pow_r": 0.05,
		"lock": 0.62, "bite": 1.05, "up": 4.6, "back": 10.0, "expo": 1.0, "inertia": 1.20, "resp": 5.4, "counter": 0.90, "stab": 0.55, "tc": 0.70,
		"d_kick": 0.80, "d_ang": 0.58, "d_min": 0.48, "d_k": 34.0, "d_c": 9.0, "d_gas": 0.08, "d_turn": 26.0, "d_drive": 0.85, "d_loss": 10.0, "d_rec": 0.50, "natural": 0.0,
		"off_grip": 0.96, "off_top": 0.96, "off_drag": 0.4, "roll": 0.0092, "dive": 0.0085, "sus": 78.0, "damp": 6.2, "cam": [6.2, 2.75, 4.8, 0.0]},
	# ---- 2026-12-17 VS-01 新四台（模型 miniw_assets，烘焙 _tasks/vehicle/bake_lib.py；品质 / 价格在 vh_own.gd）----
	# 玩具扭扭车：最轻、起步最冲、打方向最灵，尾速最低；甩起来角度大但收得快，草地上很吃亏
	"twist": {"show": [3, 9, 9, 8, 2], "name": "扭扭", "kind": "玩具扭扭车", "skins": [0.0, 0.18, 0.55, 0.78],
		"wf": Vector3(0.28, 0.095, 0.678), "wr": Vector3(0.467, 0.198, -0.104), "rad": Vector2(0.098, 0.203), "box": Vector3(0.70, 1.15, 0.99),
		"exh": Vector3(0.20, 0.30, -0.56), "exr": 0.07, "tail": Vector3(0.36, 0.50, -0.50), "lamp": Vector3(0.30, 0.46, 1.00), "seat": Vector3(0.0, 0.40, -0.18),
		"top": 48.0, "acc": 18.5, "curve": 1.6, "launch": 0.36, "brake": 33.0, "gears": [0.0, 0.18, 0.36, 0.58, 0.82, 1.02],
		"nos": 13.0, "nos_top": 1.32, "tank": 6.2, "fill": 1.20, "mass": 0.6,
		"L": 2.10, "cg": 0.58, "mu_f": 23.0, "mu_r": 22.8, "pk_f": 0.095, "pk_r": 0.100, "fall_f": 0.90, "fall_r": 0.78, "aero": 0.0, "shift": 0.0065, "pow_f": 0.10, "pow_r": 0.0,
		"lock": 0.78, "bite": 1.05, "up": 9.0, "back": 17.5, "expo": 0.95, "inertia": 0.66, "resp": 11.0, "counter": 0.95, "stab": 0.55, "tc": 0.60,
		"d_kick": 1.00, "d_ang": 0.92, "d_min": 0.50, "d_k": 60.0, "d_c": 11.5, "d_gas": 0.12, "d_turn": 34.0, "d_drive": 0.90, "d_loss": 8.5, "d_rec": 0.26, "natural": 0.0,
		"off_grip": 0.62, "off_top": 0.50, "off_drag": 5.0, "roll": 0.0070, "dive": 0.0066, "sus": 160.0, "damp": 7.5, "cam": [5.1, 2.00, 6.6, 0.0]},
	# 三轮萌宝车：前面一个轮子；轻、悬挂软、草地上几乎不掉速，公路上中规中矩；车身高、侧倾大
	"pioneer": {"show": [5, 7, 7, 6, 8], "name": "先行者", "kind": "三轮萌宝车", "skins": [0.0, 0.25, 0.50, 0.75],
		"wf": Vector3(0.0, 0.23, 0.723), "wr": Vector3(0.606, 0.315, -0.475), "rad": Vector2(0.23, 0.314), "box": Vector3(0.84, 0.98, 1.92), "trike": 1,
		"exh": Vector3(0.26, 0.35, -0.80), "exr": 0.07, "tail": Vector3(0.54, 0.80, -0.62), "lamp": Vector3(0.24, 0.69, 0.82), "seat": Vector3(0.0, 0.66, -0.08),
		"top": 56.0, "acc": 16.5, "curve": 1.9, "launch": 0.28, "brake": 30.0, "gears": [0.0, 0.17, 0.34, 0.55, 0.78, 1.02],
		"nos": 15.0, "nos_top": 1.28, "tank": 5.6, "fill": 1.05, "mass": 0.9,
		"L": 2.40, "cg": 0.52, "mu_f": 20.5, "mu_r": 21.5, "pk_f": 0.120, "pk_r": 0.130, "fall_f": 0.93, "fall_r": 0.86, "aero": 0.0, "shift": 0.0070, "pow_f": 0.04, "pow_r": 0.10,
		"lock": 0.70, "bite": 1.05, "up": 6.8, "back": 14.0, "expo": 1.0, "inertia": 0.90, "resp": 7.8, "counter": 0.92, "stab": 0.55, "tc": 0.65,
		"d_kick": 0.90, "d_ang": 0.76, "d_min": 0.50, "d_k": 42.0, "d_c": 9.8, "d_gas": 0.12, "d_turn": 30.0, "d_drive": 0.90, "d_loss": 8.8, "d_rec": 0.40, "natural": 0.0,
		"off_grip": 0.90, "off_top": 0.86, "off_drag": 1.0, "roll": 0.0100, "dive": 0.0090, "sus": 85.0, "damp": 6.5, "cam": [5.8, 2.65, 5.2, 0.0]},
	# 观光敞篷车：车身长、越开越稳，高速抓地仅次于流星；漂移角中等、几乎不掉速，氮气罐最大，什么路都不怵（全能型）
	"duck": {"show": [8, 7, 8, 7, 6], "name": "乐游鸭", "kind": "观光敞篷车", "skins": [0.0, 0.40, 0.62, 0.86],
		"wf": Vector3(0.522, 0.298, 1.047), "wr": Vector3(0.522, 0.298, -0.746), "rad": Vector2(0.298, 0.298), "box": Vector3(0.72, 1.45, 1.09),
		"exh": Vector3(0.26, 0.30, -1.46), "exr": 0.09, "tail": Vector3(0.48, 0.58, -1.42), "lamp": Vector3(0.46, 0.55, 1.40), "seat": Vector3(0.0, 0.50, 0.10),
		"top": 67.0, "acc": 15.8, "curve": 2.6, "launch": 0.16, "brake": 32.0, "gears": [0.0, 0.13, 0.25, 0.39, 0.55, 0.74, 1.02],
		"nos": 17.0, "nos_top": 1.26, "tank": 6.8, "fill": 1.10, "mass": 1.5,
		"L": 2.80, "cg": 0.50, "mu_f": 22.5, "mu_r": 24.0, "pk_f": 0.110, "pk_r": 0.118, "fall_f": 0.91, "fall_r": 0.84, "aero": 0.16, "shift": 0.0050, "pow_f": 0.03, "pow_r": 0.12,
		"lock": 0.62, "bite": 1.02, "up": 6.0, "back": 13.0, "expo": 1.0, "inertia": 1.00, "resp": 7.6, "counter": 0.95, "stab": 0.75, "tc": 0.80,
		"d_kick": 0.90, "d_ang": 0.78, "d_min": 0.52, "d_k": 40.0, "d_c": 10.0, "d_gas": 0.16, "d_turn": 32.0, "d_drive": 0.84, "d_loss": 8.6, "d_rec": 0.40, "natural": 0.0,
		"off_grip": 0.80, "off_top": 0.74, "off_drag": 2.4, "roll": 0.0050, "dive": 0.0050, "sus": 140.0, "damp": 11.0, "cam": [6.1, 2.20, 5.4, 1.5]},
	# 魔法南瓜马车：重、冲劲足，像飘着走：漂移角大、漂着不掉速（仅次于战狼），草地上和公路上一样快；转向慢半拍
	"pump": {"show": [8, 6, 5, 9, 9], "name": "南瓜马车", "kind": "魔法南瓜车", "skins": [0.0, 0.22, 0.48, 0.70],
		"wf": Vector3(0.677, 0.34, 1.108), "wr": Vector3(0.682, 0.513, -0.755), "rad": Vector2(0.34, 0.485), "box": Vector3(0.95, 1.45, 2.2),
		"exh": Vector3(0.40, 0.50, -1.40), "exr": 0.10, "tail": Vector3(0.62, 1.10, -1.30), "lamp": Vector3(0.72, 1.45, 1.30), "seat": Vector3(0.0, 0.78, -0.18),
		"top": 65.0, "acc": 15.0, "curve": 2.2, "launch": 0.20, "brake": 27.0, "gears": [0.0, 0.15, 0.30, 0.48, 0.70, 1.02],
		"nos": 18.0, "nos_top": 1.26, "tank": 5.8, "fill": 1.30, "mass": 2.2,
		"L": 2.90, "cg": 0.50, "mu_f": 19.5, "mu_r": 20.2, "pk_f": 0.130, "pk_r": 0.140, "fall_f": 0.93, "fall_r": 0.80, "aero": 0.04, "shift": 0.0070, "pow_f": 0.02, "pow_r": 0.30,
		"lock": 0.62, "bite": 1.06, "up": 5.0, "back": 11.0, "expo": 1.0, "inertia": 1.20, "resp": 5.2, "counter": 0.85, "stab": 0.45, "tc": 0.40,
		"d_kick": 1.00, "d_ang": 0.90, "d_min": 0.58, "d_k": 34.0, "d_c": 8.6, "d_gas": 0.24, "d_turn": 31.0, "d_drive": 0.98, "d_loss": 7.0, "d_rec": 0.55, "natural": 0.0,
		"off_grip": 0.94, "off_top": 0.93, "off_drag": 0.6, "roll": 0.0080, "dive": 0.0075, "sus": 95.0, "damp": 7.0, "cam": [6.4, 2.85, 4.8, 0.5]},
}
static var _of := {}


## 这辆车的档案（可以改：调试面板直接写这里）
static func of(id: String) -> Dictionary:
	if not _of.has(id):
		_of[id] = (CARS[id] as Dictionary).duplicate(true)
	return _of[id]
