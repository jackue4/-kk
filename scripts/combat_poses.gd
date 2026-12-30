extends RefCounted
## 近战关键姿势与招式时间轴（全部手写关键帧，无外部动画资产）。
## 姿势在"角色本地系"里描述：-Z 前、+X 右、+Y 上；方向向量不必归一化。
##   ar 右臂指向（肩→手）  bl 剑身指向（手→剑尖）  al 左臂指向
##   tw 上身扭转（+ 向左转，右肩前送）  ln 上身前倾（+ 前倾）  tl 上身侧倾（+ 向左）
##   ll / lr 左/右腿前后摆（+ 向前）  lz 两腿外张  hop 离地  hd 头部额外偏转
## build 时把方向换算成四元数，FighterRig 在关键帧之间 slerp。
## 时间轴：[时刻, 姿势名, 缓动]，缓动 0 线性 1 先快后慢（出刀） 2 平滑 3 先慢后快（蓄力末段）

##   er / el 右/左肘屈（+ 手向前收）  kl / kr 左/右膝屈  ak 自动屈膝权重（1 = 由 FighterRig 按脚踩地解算，0 = 用 kl/kr）
##   ft 绷脚尖  bp / by / br 整身俯仰 / 自转 / 侧滚（空战翻身、回旋踢；由 Player 的 spin 节点执行）
const FLOATS := ["tw", "ln", "tl", "ll", "lr", "lz", "hop", "hd", "er", "el", "kl", "kr", "ak", "ft", "bp", "by", "br"]
const DEFAULTS := {"er": 0.3, "el": 0.35, "ak": 1.0}

const DEF := {
	# ---------- 主角 ----------
	# 中段戒备：右肩前送，剑尖斜指前上方对准对手
	"stance": {"ar": Vector3(0.35, -0.7, -0.6), "bl": Vector3(-0.22, 0.45, -0.87), "al": Vector3(-0.3, -0.85, -0.2),
		"tw": 0.25, "ln": 0.1, "ll": -0.3, "lr": 0.35, "lz": 0.12},
	# 拔剑：剑先向右上一抖再落回戒备
	"draw": {"ar": Vector3(0.75, 0.25, -0.35), "bl": Vector3(0.45, 0.85, -0.25), "al": Vector3(-0.35, -0.8, -0.3),
		"tw": -0.2, "ln": 0.0, "ll": -0.2, "lr": 0.25, "lz": 0.1},

	# 一段·起手斜斩（右上 → 左下）：右肩大幅后拧蓄势，斩落时腰带肩、肩带臂一路拧到左侧
	"a1_w": {"ar": Vector3(0.6, 0.72, 0.22), "bl": Vector3(0.25, 0.6, 0.78), "al": Vector3(-0.1, -0.4, -0.9),
		"tw": -0.78, "ln": -0.1, "tl": -0.14, "ll": 0.32, "lr": -0.3, "lz": 0.14, "hd": -0.1},
	# 过顶的引导帧：剑从右肩后翻到右前上方，保证刀路走"右上 → 前"而不是从身体里穿过
	"a1_r": {"ar": Vector3(0.55, 0.6, -0.6), "bl": Vector3(0.45, 0.85, -0.3), "al": Vector3(-0.25, -0.5, -0.8),
		"tw": -0.42, "ln": 0.02, "tl": -0.08, "ll": 0.5, "lr": -0.38, "lz": 0.16},
	"a1_m": {"ar": Vector3(0.12, 0.05, -0.99), "bl": Vector3(-0.35, -0.15, -0.92), "al": Vector3(-0.35, -0.55, -0.4),
		"tw": 0.15, "ln": 0.2, "ll": 0.68, "lr": -0.52, "lz": 0.19},
	# 跟随：剑一路带到左后下方，上身前压、右肩送到最前
	"a1_e": {"ar": Vector3(-0.55, -0.55, -0.6), "bl": Vector3(-0.85, -0.5, 0.22), "al": Vector3(-0.45, -0.55, 0.7),
		"tw": 1.0, "ln": 0.32, "tl": 0.12, "ll": 0.72, "lr": -0.52, "lz": 0.21},

	# 二段·回身横斩（左 → 右，反手平扫）：先把剑收到左腰后，再整个身子从左拧到右
	"a2_w": {"ar": Vector3(-0.6, -0.28, -0.35), "bl": Vector3(-0.75, 0.12, 0.65), "al": Vector3(0.1, -0.5, 0.85),
		"tw": 1.08, "ln": 0.18, "tl": 0.06, "ll": 0.5, "lr": -0.48, "lz": 0.2, "hop": -0.02},
	"a2_r": {"ar": Vector3(-0.45, -0.12, -0.88), "bl": Vector3(-0.92, 0.06, -0.38), "al": Vector3(-0.1, -0.55, 0.6),
		"tw": 0.62, "ln": 0.16, "ll": 0.42, "lr": -0.32, "lz": 0.18},
	"a2_m": {"ar": Vector3(0.1, -0.05, -1.0), "bl": Vector3(0.18, 0.05, -1.0), "al": Vector3(-0.55, -0.55, 0.4),
		"tw": 0.0, "ln": 0.14, "ll": 0.25, "lr": 0.05, "lz": 0.14, "hop": 0.02},
	"a2_e": {"ar": Vector3(0.82, 0.08, -0.35), "bl": Vector3(0.85, 0.2, 0.48), "al": Vector3(-0.9, -0.35, -0.1),
		"tw": -1.0, "ln": 0.06, "tl": -0.14, "ll": -0.38, "lr": 0.6, "lz": 0.21, "hop": 0.04, "hd": 0.1},

	# 三段·跃起下劈：双手举剑过顶 → 腾空悬停蓄力 → 劈落 → 振刀收势
	"a3_w1": {"ar": Vector3(-0.4, 0.85, 0.3), "bl": Vector3(0.0, 0.25, 0.97), "al": Vector3(0.5, 0.82, 0.28),
		"tw": -0.12, "ln": -0.3, "ll": 0.4, "lr": -0.12, "lz": 0.08, "hop": 0.2},
	"a3_w2": {"ar": Vector3(-0.35, 0.9, 0.22), "bl": Vector3(0.0, -0.2, 0.98), "al": Vector3(0.45, 0.86, 0.2),
		"tw": -0.12, "ln": -0.4, "ll": 0.62, "lr": 0.18, "lz": 0.06, "hop": 0.4},
	"a3_top": {"ar": Vector3(-0.3, 0.95, -0.1), "bl": Vector3(0.0, 1.0, 0.05), "al": Vector3(0.4, 0.9, -0.1),
		"tw": -0.05, "ln": -0.12, "ll": 0.6, "lr": -0.1, "lz": 0.08, "hop": 0.3},
	"a3_m": {"ar": Vector3(-0.2, 0.5, -0.84), "bl": Vector3(0.0, 0.7, -0.72), "al": Vector3(0.3, 0.5, -0.8),
		"tw": 0.0, "ln": 0.15, "ll": 0.65, "lr": -0.3, "lz": 0.1, "hop": 0.16},
	"a3_i": {"ar": Vector3(-0.3, -0.5, -0.81), "bl": Vector3(0.0, -0.8, -0.6), "al": Vector3(0.42, -0.5, -0.76),
		"tw": 0.0, "ln": 0.6, "ll": 0.92, "lr": -0.76, "lz": 0.25, "hop": -0.03},
	"a3_h": {"ar": Vector3(-0.3, -0.52, -0.8), "bl": Vector3(0.0, -0.8, -0.6), "al": Vector3(0.42, -0.5, -0.76),
		"tw": 0.0, "ln": 0.52, "ll": 0.88, "lr": -0.72, "lz": 0.24},
	"a3_c": {"ar": Vector3(0.82, -0.5, -0.25), "bl": Vector3(0.38, -0.45, -0.81), "al": Vector3(-0.3, -0.78, -0.55),
		"tw": -0.32, "ln": 0.04, "ll": 0.28, "lr": -0.35, "lz": 0.15, "hd": 0.15},

	# 上挑·击飞：沉身把剑压到右后下方 → 由下往上整条撩起，收势单腿提膝、剑指天
	"lf_w": {"ar": Vector3(0.5, -0.8, 0.32), "bl": Vector3(0.3, -0.5, 0.82), "al": Vector3(-0.3, -0.3, -0.9),
		"tw": -0.62, "ln": 0.38, "tl": -0.06, "ll": 0.62, "lr": -0.58, "lz": 0.26, "hop": -0.07},
	"lf_r": {"ar": Vector3(0.28, -0.78, -0.55), "bl": Vector3(0.12, -0.62, -0.78), "al": Vector3(-0.35, -0.45, -0.6),
		"tw": -0.25, "ln": 0.32, "ll": 0.6, "lr": -0.5, "lz": 0.24, "hop": -0.05},
	"lf_m": {"ar": Vector3(0.1, 0.3, -0.95), "bl": Vector3(0.05, 0.78, -0.62), "al": Vector3(-0.55, -0.6, 0.2),
		"tw": 0.1, "ln": 0.02, "ll": 0.4, "lr": -0.2, "lz": 0.15, "hop": 0.08},
	"lf_e": {"ar": Vector3(0.15, 0.96, -0.18), "bl": Vector3(0.05, 0.95, 0.3), "al": Vector3(-0.8, -0.3, 0.3),
		"tw": 0.28, "ln": -0.24, "tl": 0.05, "ll": -0.12, "lr": 0.62, "lz": 0.1, "hop": 0.22},

	# 空中待机：收腿、剑斜指前下
	"air_idle": {"ar": Vector3(0.45, -0.55, -0.55), "bl": Vector3(-0.1, 0.4, -0.9), "al": Vector3(-0.5, -0.5, 0.2),
		"tw": 0.2, "ln": 0.08, "ll": 0.6, "lr": 0.25, "lz": 0.14},
	# 空中·横斩（右 → 左，平扫过胸）：两腿收起、上身拧到底
	"r1_w": {"ar": Vector3(0.78, 0.25, 0.25), "bl": Vector3(0.6, 0.35, 0.72), "al": Vector3(-0.3, -0.3, -0.9),
		"tw": -0.85, "ln": -0.12, "tl": -0.12, "ll": 0.75, "lr": 0.35, "lz": 0.16},
	"r1_m": {"ar": Vector3(0.05, 0.0, -1.0), "bl": Vector3(-0.3, 0.0, -0.95), "al": Vector3(-0.4, -0.5, 0.2),
		"tw": 0.12, "ln": 0.16, "ll": 0.62, "lr": 0.48, "lz": 0.14},
	"r1_e": {"ar": Vector3(-0.72, -0.15, -0.6), "bl": Vector3(-0.92, -0.1, 0.38), "al": Vector3(-0.5, -0.6, 0.6),
		"tw": 1.0, "ln": 0.22, "tl": 0.1, "ll": 0.5, "lr": 0.65, "lz": 0.18},
	# 空中·回旋上斩（左下 → 右上）
	"r2_w": {"ar": Vector3(-0.6, -0.5, -0.3), "bl": Vector3(-0.6, -0.62, 0.5), "al": Vector3(0.1, -0.5, 0.8),
		"tw": 0.95, "ln": 0.28, "ll": 0.72, "lr": 0.22, "lz": 0.16},
	"r2_m": {"ar": Vector3(0.1, 0.1, -1.0), "bl": Vector3(0.2, 0.32, -0.93), "al": Vector3(-0.55, -0.55, 0.3),
		"tw": 0.0, "ln": 0.08, "ll": 0.55, "lr": 0.4, "lz": 0.14},
	"r2_e": {"ar": Vector3(0.65, 0.68, -0.2), "bl": Vector3(0.5, 0.78, 0.4), "al": Vector3(-0.85, -0.4, 0.1),
		"tw": -0.95, "ln": -0.18, "tl": -0.12, "ll": 0.3, "lr": 0.7, "lz": 0.16},
	# 下砸：空中双手举剑过顶、团身 → 剑尖朝下俯冲 → 砸地单膝沉身
	"sl_w": {"ar": Vector3(-0.3, 0.9, 0.3), "bl": Vector3(0.0, 0.2, 0.98), "al": Vector3(0.45, 0.85, 0.25),
		"tw": -0.05, "ln": -0.35, "ll": 0.85, "lr": 0.65, "lz": 0.12},
	"sl_d": {"ar": Vector3(-0.25, -0.2, -0.95), "bl": Vector3(0.0, -0.78, -0.62), "al": Vector3(0.4, -0.2, -0.9),
		"tw": 0.0, "ln": 0.5, "ll": 0.25, "lr": -0.3, "lz": 0.1},
	"sl_i": {"ar": Vector3(-0.3, -0.55, -0.78), "bl": Vector3(0.0, -0.9, -0.42), "al": Vector3(0.42, -0.55, -0.72),
		"tw": 0.0, "ln": 0.62, "ll": 0.98, "lr": -0.8, "lz": 0.3, "hop": -0.06},

	# 处决：反手收刀蓄势 → 贯穿突刺 → 拔出回旋 → 振刀
	"x_w": {"ar": Vector3(0.35, -0.55, 0.75), "bl": Vector3(0.0, 0.1, -1.0), "al": Vector3(-0.2, -0.2, -0.95),
		"tw": -0.55, "ln": 0.12, "ll": 0.45, "lr": -0.4, "lz": 0.18},
	"x_t": {"ar": Vector3(0.05, 0.0, -1.0), "bl": Vector3(0.0, 0.04, -1.0), "al": Vector3(-0.55, -0.4, 0.72),
		"tw": 0.5, "ln": 0.36, "ll": 0.9, "lr": -0.78, "lz": 0.16},
	"x_o": {"ar": Vector3(0.82, -0.15, 0.4), "bl": Vector3(0.62, -0.3, 0.72), "al": Vector3(-0.5, -0.6, -0.5),
		"tw": -0.6, "ln": 0.1, "ll": 0.4, "lr": -0.3, "lz": 0.15},

	# 受击 / 被弹开 / 破防 / 倒地
	"hurt": {"ar": Vector3(0.6, -0.3, 0.6), "bl": Vector3(0.4, 0.5, 0.75), "al": Vector3(-0.6, -0.4, 0.5),
		"tw": -0.35, "ln": -0.3, "ll": -0.15, "lr": 0.3, "lz": 0.1},
	"recoil": {"ar": Vector3(0.6, 0.6, 0.5), "bl": Vector3(0.35, 0.55, 0.75), "al": Vector3(-0.5, -0.5, -0.6),
		"tw": -0.4, "ln": -0.25, "ll": -0.2, "lr": 0.3, "lz": 0.1},
	"broken": {"ar": Vector3(0.75, -0.55, 0.3), "bl": Vector3(0.6, -0.7, 0.35), "al": Vector3(-0.75, -0.5, 0.3),
		"tw": 0.2, "ln": -0.35, "ll": -0.2, "lr": 0.4, "lz": 0.25},
	"down": {"ar": Vector3(0.3, -0.95, -0.1), "bl": Vector3(0.3, -0.5, -0.8), "al": Vector3(-0.2, -0.9, -0.3),
		"tw": 0.1, "ln": 0.7, "ll": 0.95, "lr": -0.15, "lz": 0.25},

	# ---------- 刀客（敌人） ----------
	"e_stance": {"ar": Vector3(0.45, -0.75, -0.45), "bl": Vector3(0.1, 0.3, -0.95), "al": Vector3(-0.35, -0.8, -0.3),
		"tw": 0.3, "ln": 0.12, "ll": -0.3, "lr": 0.38, "lz": 0.16},
	# 横斩：大幅右拧蓄力 → 横扫（pre/r 为引导帧：刀先摆到右侧，再从右侧外展扫到正前）
	"e_sw_pre": {"ar": Vector3(0.7, -0.4, -0.1), "bl": Vector3(0.9, 0.35, 0.1), "al": Vector3(-0.2, -0.4, -0.9),
		"tw": -0.5, "ln": 0.08, "ll": 0.2, "lr": -0.1, "lz": 0.18},
	"e_sw_r": {"ar": Vector3(0.85, -0.05, -0.25), "bl": Vector3(0.95, 0.05, -0.25), "al": Vector3(-0.3, -0.4, -0.8),
		"tw": -0.55, "ln": 0.08, "ll": 0.55, "lr": -0.42, "lz": 0.21},
	"e_sw_w": {"ar": Vector3(0.75, -0.1, 0.65), "bl": Vector3(0.2, 0.15, 0.97), "al": Vector3(-0.1, -0.25, -0.96),
		"tw": -1.0, "ln": 0.05, "ll": 0.45, "lr": -0.35, "lz": 0.2},
	"e_sw_w2": {"ar": Vector3(0.8, -0.05, 0.6), "bl": Vector3(0.1, 0.22, 0.97), "al": Vector3(-0.1, -0.2, -0.97),
		"tw": -1.12, "ln": 0.08, "ll": 0.52, "lr": -0.42, "lz": 0.22},
	"e_sw_m": {"ar": Vector3(0.15, -0.05, -0.99), "bl": Vector3(-0.1, 0.02, -1.0), "al": Vector3(-0.6, -0.5, 0.3),
		"tw": 0.0, "ln": 0.1, "ll": 0.6, "lr": -0.45, "lz": 0.2},
	"e_sw_e": {"ar": Vector3(-0.75, -0.1, -0.6), "bl": Vector3(-0.95, 0.0, 0.25), "al": Vector3(-0.5, -0.6, 0.6),
		"tw": 0.95, "ln": 0.15, "ll": 0.6, "lr": -0.5, "lz": 0.2},
	# 刺击：收刀于腰、沉身 → 突进直刺
	"e_th_w": {"ar": Vector3(0.3, -0.45, 0.85), "bl": Vector3(0.05, 0.08, -1.0), "al": Vector3(-0.15, -0.1, -0.98),
		"tw": -0.6, "ln": -0.08, "ll": 0.5, "lr": -0.5, "lz": 0.16},
	"e_th_w2": {"ar": Vector3(0.32, -0.4, 0.86), "bl": Vector3(0.05, 0.06, -1.0), "al": Vector3(-0.12, -0.08, -0.99),
		"tw": -0.66, "ln": -0.12, "ll": 0.62, "lr": -0.6, "lz": 0.18},
	"e_th_m": {"ar": Vector3(0.05, 0.0, -1.0), "bl": Vector3(0.0, 0.02, -1.0), "al": Vector3(-0.5, -0.35, 0.8),
		"tw": 0.5, "ln": 0.3, "ll": 0.9, "lr": -0.8, "lz": 0.12},
	# 延迟重击：双手举刀过顶，悬停（骗早弹）→ 劈落（pre/top 为过顶引导帧）
	"e_hv_pre": {"ar": Vector3(-0.2, 0.65, -0.7), "bl": Vector3(0.0, 1.0, -0.1), "al": Vector3(0.3, 0.6, -0.7),
		"tw": 0.0, "ln": -0.05, "ll": 0.2, "lr": -0.05, "lz": 0.14},
	"e_hv_top": {"ar": Vector3(-0.3, 0.95, -0.1), "bl": Vector3(0.0, 1.0, 0.05), "al": Vector3(0.4, 0.9, -0.1),
		"tw": -0.05, "ln": -0.12, "ll": 0.5, "lr": -0.3, "lz": 0.15},
	"e_hv_w1": {"ar": Vector3(-0.4, 0.85, 0.35), "bl": Vector3(0.0, 0.3, 0.95), "al": Vector3(0.5, 0.8, 0.3),
		"tw": -0.1, "ln": -0.25, "ll": 0.35, "lr": -0.2, "lz": 0.12},
	"e_hv_w2": {"ar": Vector3(-0.35, 0.9, 0.25), "bl": Vector3(0.0, -0.25, 0.97), "al": Vector3(0.45, 0.85, 0.25),
		"tw": -0.12, "ln": -0.34, "ll": 0.42, "lr": -0.25, "lz": 0.14},
	"e_hv_m": {"ar": Vector3(-0.2, 0.5, -0.85), "bl": Vector3(0.0, 0.65, -0.76), "al": Vector3(0.3, 0.5, -0.8),
		"tw": 0.0, "ln": 0.1, "ll": 0.6, "lr": -0.4, "lz": 0.16},
	"e_hv_i": {"ar": Vector3(-0.3, -0.45, -0.84), "bl": Vector3(0.0, -0.7, -0.71), "al": Vector3(0.4, -0.45, -0.8),
		"tw": 0.0, "ln": 0.5, "ll": 0.85, "lr": -0.7, "lz": 0.22},
	"e_block": {"ar": Vector3(0.25, -0.3, -0.92), "bl": Vector3(-0.5, 0.82, -0.25), "al": Vector3(0.05, -0.1, -1.0),
		"tw": 0.15, "ln": 0.08, "ll": 0.3, "lr": -0.3, "lz": 0.18},
	"e_hurt": {"ar": Vector3(0.7, -0.4, 0.45), "bl": Vector3(0.5, 0.4, 0.75), "al": Vector3(-0.6, -0.5, 0.4),
		"tw": 0.35, "ln": -0.32, "ll": -0.2, "lr": 0.35, "lz": 0.14},
	# 受击（反方向）：被从左往右砍时身子拧向另一侧
	"e_hurt2": {"ar": Vector3(0.55, -0.6, 0.5), "bl": Vector3(0.3, 0.55, 0.78), "al": Vector3(-0.75, -0.2, 0.5),
		"tw": -0.4, "ln": -0.3, "tl": 0.12, "ll": 0.3, "lr": -0.2, "lz": 0.16},
	# 重击受击：整个人后仰、双臂甩开
	"e_hurt_h": {"ar": Vector3(0.8, 0.1, 0.55), "bl": Vector3(0.55, 0.6, 0.6), "al": Vector3(-0.8, 0.0, 0.55),
		"tw": 0.2, "ln": -0.5, "tl": -0.08, "ll": -0.3, "lr": 0.45, "lz": 0.2, "hd": 0.15},
	# 浮空：被挑起后仰翻、四肢甩开
	"e_air": {"ar": Vector3(0.7, 0.55, 0.3), "bl": Vector3(0.5, 0.7, 0.5), "al": Vector3(-0.7, 0.5, 0.3),
		"tw": -0.2, "ln": -0.5, "ll": 0.65, "lr": 0.2, "lz": 0.22},
	"e_air2": {"ar": Vector3(0.75, 0.15, 0.6), "bl": Vector3(0.6, 0.2, 0.75), "al": Vector3(-0.75, 0.15, 0.55),
		"tw": 0.35, "ln": -0.35, "tl": 0.1, "ll": 0.3, "lr": 0.8, "lz": 0.2},
	# 上撩（防空）：沉身压刀于右后下 → 向上撩起
	"e_ri_w": {"ar": Vector3(0.5, -0.8, 0.3), "bl": Vector3(0.3, -0.5, 0.8), "al": Vector3(-0.3, -0.3, -0.9),
		"tw": -0.6, "ln": 0.35, "ll": 0.6, "lr": -0.55, "lz": 0.25, "hop": -0.06},
	"e_ri_m": {"ar": Vector3(0.1, 0.4, -0.9), "bl": Vector3(0.05, 0.82, -0.56), "al": Vector3(-0.55, -0.55, 0.2),
		"tw": 0.1, "ln": 0.0, "ll": 0.4, "lr": -0.2, "lz": 0.15, "hop": 0.06},
	"e_ri_e": {"ar": Vector3(0.15, 0.95, -0.2), "bl": Vector3(0.05, 0.95, 0.3), "al": Vector3(-0.8, -0.3, 0.3),
		"tw": 0.25, "ln": -0.22, "ll": -0.1, "lr": 0.55, "lz": 0.1, "hop": 0.12},
	"e_deflected": {"ar": Vector3(0.55, 0.75, 0.35), "bl": Vector3(0.3, 0.6, 0.75), "al": Vector3(-0.7, -0.3, 0.4),
		"tw": -0.35, "ln": -0.36, "ll": -0.25, "lr": 0.42, "lz": 0.16},
	"e_broken": {"ar": Vector3(0.35, -0.95, -0.1), "bl": Vector3(0.3, -0.6, -0.75), "al": Vector3(-0.2, -0.85, -0.45),
		"tw": 0.1, "ln": 0.55, "ll": 0.92, "lr": -0.15, "lz": 0.26},
	"e_dead": {"ar": Vector3(0.2, -0.98, 0.1), "bl": Vector3(0.6, -0.75, 0.2), "al": Vector3(-0.15, -0.95, 0.1),
		"tw": 0.0, "ln": 0.8, "ll": 0.95, "lr": 0.1, "lz": 0.3},

	# ---------- 空战拳脚（主角与空战对手共用；ak = 0：悬空，膝盖按给定值屈） ----------
	# 凌空架势：左肩在前，左拳护在颌前、右拳收在脸侧，左膝提起
	"f_idle": {"ar": Vector3(0.35, -0.75, -0.3), "bl": Vector3(0.0, 1.0, -0.4), "er": 1.9,
		"al": Vector3(-0.25, -0.45, -0.85), "alt": Vector3(0.0, 1.0, -0.3), "el": 1.5,
		"tw": -0.35, "ln": 0.12, "ll": 0.55, "kl": 1.0, "lr": -0.15, "kr": 0.5, "ft": 0.5, "ak": 0.0},
	# 追身突进：整身前俯、双臂后掠、两腿后拖
	"f_rush": {"ar": Vector3(0.35, -0.5, 0.8), "bl": Vector3(0.0, -0.3, 1.0), "er": 0.3,
		"al": Vector3(-0.35, -0.5, 0.8), "el": 0.3, "ln": -0.4, "bp": 1.15,
		"ll": -0.25, "kl": 0.3, "lr": -0.45, "kr": 0.9, "ft": 0.7, "ak": 0.0},
	# 一段·冲拳（右直拳）
	"f1_w": {"ar": Vector3(0.4, -0.5, 0.5), "bl": Vector3(0.0, 0.6, -0.8), "er": 2.2,
		"al": Vector3(-0.2, -0.3, -0.9), "alt": Vector3(0.0, 1.0, 0.0), "el": 0.9,
		"tw": -0.75, "ln": 0.05, "ll": 0.5, "kl": 1.0, "lr": -0.3, "kr": 0.8, "ft": 0.5, "ak": 0.0},
	"f1_m": {"ar": Vector3(-0.08, 0.02, -1.0), "bl": Vector3(0.0, 1.0, 0.0), "er": 0.03,
		"al": Vector3(-0.4, -0.7, 0.25), "el": 2.0,
		"tw": 0.8, "ln": 0.22, "bp": 0.25, "ll": 0.75, "kl": 0.9, "lr": -0.55, "kr": 0.3, "ft": 0.6, "ak": 0.0},
	# 二段·摆拳（左勾拳，横扫过面）
	"f2_w": {"ar": Vector3(0.1, -0.4, -0.9), "bl": Vector3(0.0, 1.0, 0.0), "er": 1.2,
		"al": Vector3(-0.65, -0.35, 0.35), "alt": Vector3(0.0, 0.3, -1.0), "el": 1.7,
		"tw": 0.85, "ln": 0.12, "ll": 0.3, "kl": 0.7, "lr": 0.3, "kr": 0.9, "ft": 0.5, "ak": 0.0},
	"f2_m": {"ar": Vector3(0.4, -0.7, 0.3), "bl": Vector3(0.0, 0.6, -0.8), "er": 2.0,
		"al": Vector3(-0.1, 0.02, -1.0), "alt": Vector3(1.0, 0.0, 0.0), "el": 1.35,
		"tw": -0.95, "ln": 0.18, "bp": 0.15, "tl": -0.1, "ll": -0.4, "kl": 0.4, "lr": 0.65, "kr": 1.0, "ft": 0.6, "ak": 0.0},
	# 三段·蹬踢（右腿前蹬）
	"f3_w": {"ar": Vector3(0.5, -0.6, -0.3), "bl": Vector3(0.0, 1.0, 0.0), "er": 1.5,
		"al": Vector3(-0.5, -0.6, -0.3), "alt": Vector3(0.0, 1.0, 0.0), "el": 1.5,
		"tw": 0.2, "ln": 0.15, "ll": -0.2, "kl": 0.5, "lr": 1.0, "kr": 2.0, "ak": 0.0},
	"f3_m": {"ar": Vector3(0.75, -0.4, 0.35), "bl": Vector3(0.6, 0.0, 0.8), "er": 0.6,
		"al": Vector3(-0.5, -0.3, -0.55), "alt": Vector3(0.0, 1.0, 0.0), "el": 1.3,
		"tw": 0.3, "ln": -0.3, "bp": -0.22, "ll": -0.35, "kl": 0.7, "lr": 1.6, "kr": 0.03, "ft": 0.2, "ak": 0.0},
	# 四段·回旋踢（整身自转一圈，左腿横扫）
	"f4_w": {"ar": Vector3(0.6, -0.4, -0.4), "bl": Vector3(0.0, 1.0, 0.0), "er": 1.3,
		"al": Vector3(-0.6, -0.5, 0.3), "el": 1.2, "by": 1.3,
		"tw": 0.5, "ln": 0.1, "ll": 0.4, "kl": 1.7, "lr": -0.2, "kr": 0.6, "ak": 0.0},
	"f4_m": {"ar": Vector3(0.85, -0.2, 0.3), "bl": Vector3(0.6, 0.0, 0.8), "er": 0.5,
		"al": Vector3(-0.8, 0.1, 0.4), "el": 0.4, "by": 5.0, "br": -0.45,
		"tw": -0.3, "ln": -0.15, "ll": 1.55, "kl": 0.05, "lr": -0.3, "kr": 0.9, "ft": 0.4, "ak": 0.0},
	"f4_e": {"ar": Vector3(0.7, -0.5, -0.2), "bl": Vector3(0.0, 1.0, 0.0), "er": 1.0,
		"al": Vector3(-0.7, -0.4, 0.2), "el": 0.8, "by": TAU, "br": -0.15,
		"tw": -0.5, "ln": 0.05, "ll": 0.9, "kl": 1.2, "lr": -0.3, "kr": 0.7, "ak": 0.0},
	# 五段·掣剑横斩（飞剑入手，左 → 右平扫，把人斩飞）
	"f5_w": {"ar": Vector3(-0.6, -0.28, -0.35), "bl": Vector3(-0.75, 0.12, 0.65), "er": 0.9,
		"al": Vector3(0.1, -0.5, 0.85), "el": 0.6,
		"tw": 1.08, "ln": 0.18, "ll": 0.6, "kl": 1.1, "lr": -0.3, "kr": 0.7, "ak": 0.0},
	"f5_m": {"ar": Vector3(0.1, -0.05, -1.0), "bl": Vector3(0.18, 0.05, -1.0), "er": 0.08,
		"al": Vector3(-0.55, -0.55, 0.4), "el": 0.8,
		"tw": 0.0, "ln": 0.16, "bp": 0.2, "ll": 0.7, "kl": 0.9, "lr": -0.5, "kr": 0.35, "ak": 0.0},
	"f5_e": {"ar": Vector3(0.82, 0.08, -0.35), "bl": Vector3(0.85, 0.2, 0.48), "er": 0.15,
		"al": Vector3(-0.9, -0.35, -0.1), "el": 0.5,
		"tw": -1.0, "ln": 0.06, "tl": -0.14, "bp": 0.1, "ll": 0.75, "kl": 0.8, "lr": -0.6, "kr": 0.4, "ak": 0.0},
	# 蓄力：右拳收到腰后、左掌前探，团身
	"f_chg": {"ar": Vector3(0.5, -0.45, 0.7), "bl": Vector3(0.0, 0.4, -0.9), "er": 2.3,
		"al": Vector3(-0.2, -0.25, -0.95), "alt": Vector3(0.0, 1.0, 0.0), "el": 0.5,
		"tw": -0.95, "ln": 0.14, "ll": 0.75, "kl": 1.3, "lr": -0.1, "kr": 1.1, "ft": 0.4, "ak": 0.0},
	# 崩拳（重击·击飞）：整个人顺着拳头飞出去
	"f_sm_m": {"ar": Vector3(-0.1, 0.02, -1.0), "bl": Vector3(0.0, 1.0, 0.0), "er": 0.0,
		"al": Vector3(-0.5, -0.6, 0.55), "el": 1.6,
		"tw": 1.05, "ln": 0.1, "bp": 0.6, "ll": -0.35, "kl": 0.2, "lr": -0.7, "kr": 0.5, "ft": 0.7, "ak": 0.0},
	# 挑飞（重击·上）：后空翻一圈，右腿自下而上撩起
	"f_up_w": {"ar": Vector3(0.6, -0.6, -0.2), "bl": Vector3(0.0, 1.0, 0.0), "er": 1.0,
		"al": Vector3(-0.6, -0.6, -0.2), "el": 1.0, "bp": 0.45,
		"ln": 0.2, "ll": 0.3, "kl": 1.0, "lr": -0.7, "kr": 1.3, "ak": 0.0},
	"f_up_m": {"ar": Vector3(0.8, 0.1, 0.4), "bl": Vector3(0.6, 0.0, 0.8), "er": 0.4,
		"al": Vector3(-0.8, 0.1, 0.4), "el": 0.4, "bp": -1.5,
		"ln": -0.2, "ll": 0.2, "kl": 1.4, "lr": 1.75, "kr": 0.0, "ft": 0.6, "ak": 0.0},
	"f_up_e": {"ar": Vector3(0.6, -0.5, -0.3), "bl": Vector3(0.0, 1.0, 0.0), "er": 1.2,
		"al": Vector3(-0.6, -0.5, -0.3), "el": 1.2, "bp": -TAU,
		"ln": 0.0, "ll": 0.8, "kl": 1.5, "lr": 0.5, "kr": 1.4, "ak": 0.0},
	# 陨落（重击·下）：双拳举过头顶 → 前翻锤落
	"f_dn_w": {"ar": Vector3(0.2, 0.95, 0.2), "bl": Vector3(0.0, 0.0, -1.0), "er": 0.7,
		"al": Vector3(-0.2, 0.95, 0.2), "alt": Vector3(0.0, 0.0, -1.0), "el": 0.7, "bp": -0.55,
		"ln": -0.3, "ll": -0.5, "kl": 1.3, "lr": -0.4, "kr": 1.3, "ak": 0.0},
	"f_dn_m": {"ar": Vector3(0.12, -0.6, -0.8), "bl": Vector3(0.0, 1.0, 0.0), "er": 0.1,
		"al": Vector3(-0.12, -0.6, -0.8), "alt": Vector3(0.0, 1.0, 0.0), "el": 0.1, "bp": 0.95,
		"ln": 0.4, "ll": 0.9, "kl": 1.5, "lr": 0.7, "kr": 1.5, "ak": 0.0},
	# 护体格挡：双臂交叉护在面前、团身
	"f_guard": {"ar": Vector3(-0.2, -0.3, -0.9), "bl": Vector3(-0.3, 1.0, 0.0), "er": 1.9,
		"al": Vector3(0.2, -0.3, -0.9), "alt": Vector3(0.3, 1.0, 0.0), "el": 1.9,
		"ln": 0.22, "ll": 0.55, "kl": 1.2, "lr": 0.2, "kr": 0.9, "ak": 0.0},
	# 受击（两个方向）/ 被击飞
	"f_hurt": {"ar": Vector3(0.7, -0.2, 0.5), "bl": Vector3(0.5, 0.3, 0.8), "er": 0.6,
		"al": Vector3(-0.7, -0.2, 0.5), "el": 0.6, "tw": -0.4, "ln": -0.42, "hd": 0.2,
		"ll": 0.35, "kl": 0.7, "lr": -0.2, "kr": 0.8, "ak": 0.0},
	"f_hurt2": {"ar": Vector3(0.6, -0.5, 0.4), "bl": Vector3(0.5, 0.3, 0.8), "er": 0.9,
		"al": Vector3(-0.8, 0.0, 0.4), "el": 0.4, "tw": 0.5, "ln": -0.3, "tl": 0.2, "hd": -0.2,
		"ll": -0.2, "kl": 0.9, "lr": 0.4, "kr": 0.6, "ak": 0.0},
	"f_blown": {"ar": Vector3(0.8, 0.4, 0.35), "bl": Vector3(0.5, 0.3, 0.8), "er": 0.4,
		"al": Vector3(-0.8, 0.3, 0.45), "el": 0.5, "ln": -0.5, "hd": 0.2,
		"ll": 0.6, "kl": 0.8, "lr": -0.3, "kr": 1.0, "ak": 0.0},
	# 剑指（飞剑点射）：右手并指前指
	"f_point": {"ar": Vector3(0.05, 0.05, -1.0), "bl": Vector3(0.0, 1.0, 0.0), "er": 0.1,
		"al": Vector3(-0.4, -0.7, 0.2), "el": 1.4,
		"tw": 0.55, "ln": 0.08, "ll": 0.5, "kl": 1.0, "lr": -0.2, "kr": 0.6, "ft": 0.5, "ak": 0.0},
	# 对波：双掌收在右腰蓄势 → 双掌前推
	"f_beam_w": {"ar": Vector3(0.45, -0.6, 0.35), "bl": Vector3(0.0, 0.2, -1.0), "er": 1.7,
		"al": Vector3(0.3, -0.6, -0.5), "alt": Vector3(1.0, 0.0, 0.2), "el": 1.5,
		"tw": -0.9, "ln": 0.1, "ll": 0.6, "kl": 0.9, "lr": -0.45, "kr": 0.5, "ft": 0.4, "ak": 0.0},
	"f_beam": {"ar": Vector3(-0.22, 0.02, -1.0), "bl": Vector3(0.0, 1.0, 0.0), "er": 0.08,
		"al": Vector3(0.22, 0.02, -1.0), "alt": Vector3(0.0, 1.0, 0.0), "el": 0.08,
		"tw": 0.0, "ln": 0.2, "bp": 0.12, "ll": 0.7, "kl": 0.8, "lr": -0.6, "kr": 0.35, "ft": 0.5, "ak": 0.0},
	# 调息（队友歇着回血时摆的，boss_aid/ba_fighter.gd）：双拳沉在身侧、两腿分开、仰头
	"f_rest": {"ar": Vector3(0.45, -0.85, -0.15), "bl": Vector3(0.0, 1.0, -0.3), "er": 1.3,
		"al": Vector3(-0.45, -0.85, -0.15), "alt": Vector3(0.0, 1.0, -0.3), "el": 1.3,
		"ln": -0.12, "ll": 0.2, "kl": 0.5, "lr": 0.1, "kr": 0.45, "lz": 0.3, "ft": 0.4, "ak": 0.0},
	# 破空蹬（冲刺攻击）：团身收膝 → 整个人打横，右腿蹬直踹出去，左腿收在身下
	"f_dk_w": {"ar": Vector3(0.5, -0.5, 0.5), "bl": Vector3(0.0, 0.5, -0.8), "er": 1.6,
		"al": Vector3(-0.5, -0.5, 0.5), "el": 1.6, "bp": 0.5,
		"ln": 0.3, "ll": 0.9, "kl": 1.9, "lr": 1.1, "kr": 2.0, "ak": 0.0},
	"f_dk_m": {"ar": Vector3(0.7, -0.2, 0.65), "bl": Vector3(0.6, 0.0, 0.8), "er": 0.4,
		"al": Vector3(-0.6, -0.5, -0.4), "alt": Vector3(0.0, 1.0, 0.0), "el": 1.5,
		"tw": 0.35, "ln": -0.35, "bp": -0.5, "ll": 0.5, "kl": 1.9, "lr": 1.75, "kr": 0.0, "ft": 0.1, "ak": 0.0},
	# 擒拿：双臂前探张开去抓 → 抓住了收在胸前、身子后仰借力（抡的时候整身自转）
	"f_grab_m": {"ar": Vector3(0.35, 0.1, -0.93), "bl": Vector3(0.0, 1.0, 0.0), "er": 0.25,
		"al": Vector3(-0.35, 0.1, -0.93), "alt": Vector3(0.0, 1.0, 0.0), "el": 0.25,
		"ln": 0.3, "bp": 0.25, "ll": 0.6, "kl": 0.8, "lr": -0.5, "kr": 0.5, "ft": 0.5, "ak": 0.0},
	"f_hold_m": {"ar": Vector3(0.15, -0.1, -0.98), "bl": Vector3(0.0, 1.0, 0.0), "er": 0.5,
		"al": Vector3(-0.15, -0.1, -0.98), "alt": Vector3(0.0, 1.0, 0.0), "el": 0.5,
		"ln": -0.35, "ll": 0.4, "kl": 0.7, "lr": 0.1, "kr": 0.6, "lz": 0.25, "ft": 0.4, "ak": 0.0},
	# 破防：护体被破开，双臂被震得甩开、整个人后仰
	"f_crush": {"ar": Vector3(0.9, 0.35, 0.25), "bl": Vector3(0.6, 0.5, 0.6), "er": 0.5,
		"al": Vector3(-0.9, 0.35, 0.25), "el": 0.5, "ln": -0.6, "hd": 0.3,
		"ll": 0.5, "kl": 0.9, "lr": 0.15, "kr": 0.7, "lz": 0.12, "ak": 0.0},
	# 挣脱：罡气外放，挺胸、双臂双腿向外撑开
	"f_burst": {"ar": Vector3(0.85, -0.45, 0.15), "bl": Vector3(0.6, 0.2, 0.2), "er": 0.25,
		"al": Vector3(-0.85, -0.45, 0.15), "el": 0.25, "ln": -0.3, "hd": 0.15,
		"ll": 0.25, "kl": 0.4, "lr": -0.2, "kr": 0.5, "lz": 0.38, "ft": 0.4, "ak": 0.0},
	# 单手弹开气弹：右手先收到左胸前 → 反手向右外侧一拨（左手垂着不动，身子几乎不转：举重若轻）
	"f_swat_w": {"ar": Vector3(-0.6, 0.1, -0.75), "bl": Vector3(0.0, 1.0, 0.0), "er": 1.3,
		"al": Vector3(-0.3, -0.85, 0.15), "el": 0.5,
		"tw": -0.25, "ln": 0.05, "ll": 0.4, "kl": 0.8, "lr": -0.15, "kr": 0.6, "ft": 0.5, "ak": 0.0},
	"f_swat_m": {"ar": Vector3(0.9, 0.15, -0.4), "bl": Vector3(0.0, 1.0, 0.0), "er": 0.08,
		"al": Vector3(-0.3, -0.85, 0.15), "el": 0.5,
		"tw": 0.4, "ln": 0.05, "ll": 0.4, "kl": 0.8, "lr": -0.15, "kr": 0.6, "ft": 0.5, "ak": 0.0},

	# ---------- 2026-11-24 英雄「苍鸿」（持剑空战，hero_defs.gd；ak = 0 悬空）。联机木偶靠姿势名同步，新招的姿势都得在这里 ----------
	# 凌空持剑架势：右手剑斜指前上，左掌在前
	"ck_idle": {"ar": Vector3(0.4, -0.7, -0.35), "bl": Vector3(0.1, 0.55, -0.83), "er": 0.9,
		"al": Vector3(-0.25, -0.5, -0.8), "alt": Vector3(0.0, 1.0, -0.3), "el": 1.4,
		"tw": -0.25, "ln": 0.12, "ll": 0.55, "kl": 1.0, "lr": -0.15, "kr": 0.5, "ft": 0.5, "ak": 0.0},
	# 斩一：右上 → 左下斜斩
	"ck1_w": {"ar": Vector3(0.6, 0.72, 0.22), "bl": Vector3(0.25, 0.6, 0.78), "er": 0.6,
		"al": Vector3(-0.1, -0.4, -0.9), "el": 0.9,
		"tw": -0.78, "ln": -0.1, "tl": -0.14, "ll": 0.5, "kl": 1.0, "lr": -0.3, "kr": 0.8, "ft": 0.5, "ak": 0.0},
	"ck1_m": {"ar": Vector3(0.12, 0.05, -0.99), "bl": Vector3(-0.35, -0.15, -0.92), "er": 0.08,
		"al": Vector3(-0.35, -0.55, -0.4), "el": 0.9,
		"tw": 0.15, "ln": 0.2, "bp": 0.2, "ll": 0.7, "kl": 0.9, "lr": -0.5, "kr": 0.35, "ft": 0.6, "ak": 0.0},
	"ck1_e": {"ar": Vector3(-0.55, -0.55, -0.6), "bl": Vector3(-0.85, -0.5, 0.22), "er": 0.15,
		"al": Vector3(-0.45, -0.55, 0.7), "el": 0.6,
		"tw": 1.0, "ln": 0.32, "tl": 0.12, "bp": 0.15, "ll": 0.75, "kl": 0.8, "lr": -0.55, "kr": 0.4, "ft": 0.6, "ak": 0.0},
	# 斩二：左 → 右反手平扫
	"ck2_w": {"ar": Vector3(-0.6, -0.28, -0.35), "bl": Vector3(-0.75, 0.12, 0.65), "er": 0.9,
		"al": Vector3(0.1, -0.5, 0.85), "el": 0.6,
		"tw": 1.08, "ln": 0.18, "ll": 0.5, "kl": 1.0, "lr": -0.3, "kr": 0.7, "ft": 0.5, "ak": 0.0},
	"ck2_m": {"ar": Vector3(0.1, -0.05, -1.0), "bl": Vector3(0.18, 0.05, -1.0), "er": 0.08,
		"al": Vector3(-0.55, -0.55, 0.4), "el": 0.8,
		"tw": 0.0, "ln": 0.16, "bp": 0.2, "ll": 0.7, "kl": 0.9, "lr": -0.5, "kr": 0.35, "ft": 0.6, "ak": 0.0},
	"ck2_e": {"ar": Vector3(0.82, 0.08, -0.35), "bl": Vector3(0.85, 0.2, 0.48), "er": 0.15,
		"al": Vector3(-0.9, -0.35, -0.1), "el": 0.5,
		"tw": -1.0, "ln": 0.06, "tl": -0.14, "bp": 0.1, "ll": 0.75, "kl": 0.8, "lr": -0.6, "kr": 0.4, "ft": 0.6, "ak": 0.0},
	# 回身斩：整身转一圈，带剑平扫
	"ck3_w": {"ar": Vector3(-0.5, -0.3, 0.5), "bl": Vector3(-0.6, 0.1, 0.8), "er": 0.7,
		"al": Vector3(0.3, -0.6, -0.4), "el": 0.8, "by": 1.3,
		"tw": 0.9, "ln": 0.1, "ll": 0.4, "kl": 1.5, "lr": -0.2, "kr": 0.7, "ft": 0.5, "ak": 0.0},
	"ck3_m": {"ar": Vector3(0.2, -0.05, -1.0), "bl": Vector3(0.3, 0.0, -0.95), "er": 0.05,
		"al": Vector3(-0.7, -0.4, 0.3), "el": 0.5, "by": 5.0, "br": -0.3,
		"tw": -0.2, "ln": 0.15, "ll": 0.6, "kl": 0.6, "lr": -0.5, "kr": 0.5, "ft": 0.5, "ak": 0.0},
	"ck3_e": {"ar": Vector3(0.85, 0.0, -0.3), "bl": Vector3(0.85, 0.15, 0.5), "er": 0.15,
		"al": Vector3(-0.85, -0.4, 0.0), "el": 0.5, "by": TAU, "br": -0.1,
		"tw": -0.9, "ln": 0.08, "ll": 0.7, "kl": 0.9, "lr": -0.5, "kr": 0.5, "ft": 0.5, "ak": 0.0},
	# 斩飞：沉剑于右后下 → 向前上方撩起，把人斩飞
	"ck4_w": {"ar": Vector3(0.5, -0.75, 0.4), "bl": Vector3(0.3, -0.6, 0.75), "er": 0.4,
		"al": Vector3(-0.3, -0.5, -0.8), "el": 0.9,
		"tw": -0.7, "ln": 0.25, "ll": 0.6, "kl": 1.2, "lr": -0.2, "kr": 1.0, "ft": 0.5, "ak": 0.0},
	"ck4_m": {"ar": Vector3(0.15, 0.4, -0.9), "bl": Vector3(0.0, 0.75, -0.65), "er": 0.05,
		"al": Vector3(-0.5, -0.6, 0.3), "el": 0.6,
		"tw": 0.4, "ln": 0.05, "bp": -0.15, "ll": 0.8, "kl": 0.6, "lr": -0.6, "kr": 0.3, "ft": 0.6, "ak": 0.0},
	"ck4_e": {"ar": Vector3(-0.1, 0.95, -0.25), "bl": Vector3(0.0, 1.0, 0.1), "er": 0.1,
		"al": Vector3(-0.7, -0.5, 0.2), "el": 0.5,
		"tw": 0.6, "ln": -0.15, "bp": -0.25, "ll": 0.5, "kl": 0.9, "lr": -0.4, "kr": 0.6, "ft": 0.5, "ak": 0.0},
	# 挑空：撩起时整身后仰
	"ckup_m": {"ar": Vector3(0.1, 0.6, -0.8), "bl": Vector3(0.0, 0.9, -0.4), "er": 0.05,
		"al": Vector3(-0.5, -0.6, 0.3), "el": 0.6,
		"tw": 0.3, "ln": -0.1, "bp": -0.6, "ll": 0.3, "kl": 1.2, "lr": 1.2, "kr": 0.2, "ft": 0.6, "ak": 0.0},
	"ckup_e": {"ar": Vector3(0.0, 0.95, 0.2), "bl": Vector3(0.0, 0.8, 0.6), "er": 0.1,
		"al": Vector3(-0.6, -0.4, 0.4), "el": 0.5,
		"tw": 0.2, "ln": -0.2, "bp": -0.9, "ll": 0.6, "kl": 1.0, "lr": 0.3, "kr": 0.8, "ft": 0.5, "ak": 0.0},
	# 下劈：双手举剑过顶 → 前压劈落
	"ckdn_w": {"ar": Vector3(-0.3, 0.95, 0.1), "bl": Vector3(0.0, 0.6, 0.8), "er": 0.4,
		"al": Vector3(0.4, 0.9, 0.0), "el": 0.4,
		"tw": -0.05, "ln": -0.3, "bp": -0.3, "ll": 0.5, "kl": 1.0, "lr": -0.2, "kr": 0.8, "ft": 0.5, "ak": 0.0},
	"ckdn_m": {"ar": Vector3(-0.15, -0.4, -0.9), "bl": Vector3(0.0, -0.75, -0.65), "er": 0.05,
		"al": Vector3(0.3, -0.4, -0.85), "el": 0.1,
		"tw": 0.0, "ln": 0.55, "bp": 0.5, "ll": 0.8, "kl": 0.6, "lr": -0.6, "kr": 0.4, "ft": 0.6, "ak": 0.0},
	"ckdn_e": {"ar": Vector3(-0.2, -0.6, -0.75), "bl": Vector3(0.0, -0.95, -0.3), "er": 0.05,
		"al": Vector3(0.35, -0.55, -0.7), "el": 0.1,
		"tw": 0.0, "ln": 0.6, "bp": 0.55, "ll": 0.8, "kl": 0.6, "lr": -0.6, "kr": 0.4, "ft": 0.6, "ak": 0.0},
	# 突刺：剑收在腰侧 → 整个人顺着剑刺出去
	"ckth_w": {"ar": Vector3(0.45, -0.4, 0.7), "bl": Vector3(0.0, 0.1, -1.0), "er": 1.6,
		"al": Vector3(-0.3, -0.3, -0.9), "el": 0.8,
		"tw": -0.9, "ln": 0.0, "ll": 0.6, "kl": 1.2, "lr": -0.2, "kr": 0.9, "ft": 0.5, "ak": 0.0},
	"ckth_m": {"ar": Vector3(0.05, 0.0, -1.0), "bl": Vector3(0.0, 0.0, -1.0), "er": 0.02,
		"al": Vector3(-0.6, -0.4, 0.5), "el": 0.6,
		"tw": 0.7, "ln": 0.25, "bp": 0.25, "ll": 0.8, "kl": 0.6, "lr": -0.7, "kr": 0.2, "ft": 0.7, "ak": 0.0},
	# 一闪：伏身按剑于左腰 → 拔剑横斩、整个人冲出去
	"ckiai_w": {"ar": Vector3(-0.4, -0.8, -0.3), "bl": Vector3(-0.5, -0.2, 0.85), "er": 0.8,
		"al": Vector3(-0.3, -0.7, -0.2), "el": 1.2,
		"tw": 0.9, "ln": 0.35, "bp": 0.3, "ll": 0.9, "kl": 1.4, "lr": -0.6, "kr": 1.2, "ft": 0.6, "ak": 0.0},
	"ckiai_m": {"ar": Vector3(0.3, 0.0, -0.95), "bl": Vector3(0.6, 0.05, -0.8), "er": 0.02,
		"al": Vector3(-0.7, -0.5, 0.3), "el": 0.5,
		"tw": -0.3, "ln": 0.4, "bp": 0.35, "ll": 1.0, "kl": 0.4, "lr": -0.9, "kr": 0.3, "ft": 0.7, "ak": 0.0},
	"ckiai_e": {"ar": Vector3(0.9, 0.05, 0.1), "bl": Vector3(0.8, 0.1, 0.55), "er": 0.1,
		"al": Vector3(-0.8, -0.5, 0.1), "el": 0.5,
		"tw": -1.0, "ln": 0.3, "bp": 0.2, "ll": 0.9, "kl": 0.5, "lr": -0.8, "kr": 0.4, "ft": 0.7, "ak": 0.0},
	# 回风：剑竖在面前，左掌贴着剑脊（招架架势）
	"ck_parry": {"ar": Vector3(0.2, -0.3, -0.92), "bl": Vector3(-0.25, 0.95, -0.1), "er": 1.3,
		"al": Vector3(0.2, -0.15, -0.95), "el": 1.2,
		"tw": 0.2, "ln": 0.1, "ll": 0.4, "kl": 1.0, "lr": -0.2, "kr": 0.6, "ft": 0.4, "ak": 0.0},
	# 万剑归宗：举剑指天 → 剑锋前指
	"ck_wj": {"ar": Vector3(0.05, 1.0, -0.1), "bl": Vector3(0.0, 1.0, 0.0), "er": 0.05,
		"al": Vector3(-0.6, -0.3, -0.6), "el": 0.6,
		"tw": 0.1, "ln": -0.15, "ll": 0.4, "kl": 0.8, "lr": -0.3, "kr": 0.5, "ft": 0.4, "ak": 0.0},
	"ckwj_m": {"ar": Vector3(0.05, 0.1, -1.0), "bl": Vector3(0.0, 0.1, -1.0), "er": 0.02,
		"al": Vector3(-0.6, -0.4, 0.4), "el": 0.6,
		"tw": 0.6, "ln": 0.2, "bp": 0.15, "ll": 0.7, "kl": 0.7, "lr": -0.5, "kr": 0.4, "ft": 0.5, "ak": 0.0},
	# 重伤倒地（英雄档，player.set_downed）：趴着，手脚摊开（趴下的整身俯仰由 player.gd / remote_player.gd 摆）
	"hd_down": {"ar": Vector3(0.6, -0.3, -0.7), "bl": Vector3(0.3, 0.0, -0.95), "er": 0.5,
		"al": Vector3(-0.6, -0.3, -0.7), "el": 0.5,
		"tw": 0.0, "ln": 0.0, "ll": -0.1, "kl": 0.2, "lr": 0.1, "kr": 0.3, "lz": 0.18, "ft": 0.6, "ak": 0.0},
}

const SEQ := {
	"stance": [[0.2, "stance", 2]],
	"draw": [[0.12, "draw", 1], [0.34, "stance", 2]],
	# 轻击：蓄势短、出刀快——0.08 蓄势到位 → 0.14 出刀过中线（判定）→ 0.22 跟随到底 → 定住 → 回收
	"a1": [[0.08, "a1_w", 2], [0.112, "a1_r", 3], [0.14, "a1_m", 0], [0.22, "a1_e", 1], [0.4, "a1_e", 0],
		[0.6, "stance", 2]],
	"a2": [[0.07, "a2_w", 2], [0.098, "a2_r", 3], [0.125, "a2_m", 0], [0.21, "a2_e", 1], [0.42, "a2_e", 0],
		[0.64, "stance", 2]],
	# 三段：前摇更长（0.16 举剑过顶，0.3 腾空悬停蓄力）
	"a3": [[0.16, "a3_w1", 2], [0.3, "a3_w2", 2], [0.33, "a3_top", 3], [0.355, "a3_m", 0], [0.395, "a3_i", 0],
		[0.62, "a3_h", 2], [0.84, "a3_c", 2], [1.1, "a3_c", 0], [1.34, "stance", 2]],
	# 上挑：沉身蓄势并停一拍 → 撩起（0.25 判定）→ 剑指天定住
	"lf": [[0.12, "lf_w", 2], [0.2, "lf_w", 0], [0.226, "lf_r", 3], [0.25, "lf_m", 0], [0.33, "lf_e", 1],
		[0.6, "lf_e", 0], [0.85, "stance", 2]],
	"air_idle": [[0.15, "air_idle", 2]],
	"r1": [[0.065, "r1_w", 2], [0.115, "r1_m", 3], [0.19, "r1_e", 1], [0.36, "r1_e", 0], [0.52, "air_idle", 2]],
	"r2": [[0.065, "r2_w", 2], [0.12, "r2_m", 3], [0.2, "r2_e", 1], [0.38, "r2_e", 0], [0.55, "air_idle", 2]],
	# 下砸：蓄势后进入俯冲姿势并一直保持，落地由 slam_land 接手
	"slam": [[0.1, "sl_w", 2], [0.16, "sl_w", 0], [0.2, "sl_d", 3], [5.0, "sl_d", 0]],
	"slam_land": [[0.03, "sl_i", 1], [0.34, "sl_i", 0], [0.58, "a3_c", 2], [0.8, "stance", 2]],
	"exec": [[0.14, "x_w", 2], [0.2, "x_t", 1], [0.6, "x_t", 0], [0.78, "x_o", 1], [0.98, "a3_c", 2],
		[1.25, "a3_c", 0], [1.45, "stance", 2]],
	"hurt": [[0.05, "hurt", 1], [0.2, "hurt", 0], [0.42, "stance", 2]],
	"recoil": [[0.06, "recoil", 1], [0.3, "recoil", 0], [0.55, "stance", 2]],
	"broken": [[0.08, "broken", 1], [0.95, "broken", 0], [1.2, "stance", 2]],
	"down": [[0.12, "hurt", 1], [0.5, "down", 2]],

	"e_stance": [[0.25, "e_stance", 2]],
	"e_sweep": [[0.18, "e_sw_pre", 2], [0.42, "e_sw_w", 2], [0.6, "e_sw_w2", 2], [0.625, "e_sw_r", 3],
		[0.65, "e_sw_m", 0], [0.75, "e_sw_e", 1], [0.98, "e_sw_e", 0], [1.3, "e_stance", 2]],
	"e_thrust": [[0.45, "e_th_w", 2], [0.66, "e_th_w2", 2], [0.74, "e_th_m", 1], [1.0, "e_th_m", 0],
		[1.35, "e_stance", 2]],
	"e_heavy": [[0.2, "e_hv_pre", 2], [0.4, "e_hv_w1", 2], [1.02, "e_hv_w2", 2], [1.05, "e_hv_top", 3],
		[1.075, "e_hv_m", 0], [1.11, "e_hv_i", 0], [1.45, "e_hv_i", 0], [1.8, "e_stance", 2]],
	"e_block": [[0.04, "e_block", 1], [0.22, "e_block", 0], [0.42, "e_stance", 2]],
	"e_hurt": [[0.05, "e_hurt", 1], [0.16, "e_hurt", 0], [0.38, "e_stance", 2]],
	"e_hurt_big": [[0.06, "e_hurt", 1], [0.32, "e_hurt", 0], [0.6, "e_stance", 2]],
	"e_rise": [[0.2, "e_ri_w", 2], [0.52, "e_ri_w", 0], [0.56, "e_ri_m", 3], [0.62, "e_ri_e", 1], [0.9, "e_ri_e", 0],
		[1.2, "e_stance", 2]],
	"e_air": [[0.08, "e_air", 1]],
	"e_down": [[0.1, "e_broken", 1], [0.5, "e_dead", 2]],
	"e_broken": [[0.1, "e_deflected", 1], [0.42, "e_broken", 2]],
	"e_dead": [[0.08, "e_deflected", 1], [0.55, "e_dead", 2]],

	# 空战拳脚：时间轴都停在跟随姿势上，由状态机在收招时另播 f_idle（自转 / 空翻的整圈角度在 play 时折回）
	"f_idle": [[0.18, "f_idle", 2]],
	"f_rush": [[0.06, "f_rush", 1]],
	"f1": [[0.045, "f1_w", 2], [0.085, "f1_m", 3]],
	"f2": [[0.045, "f2_w", 2], [0.085, "f2_m", 3]],
	"f3": [[0.05, "f3_w", 2], [0.1, "f3_m", 3]],
	"f4": [[0.06, "f4_w", 2], [0.14, "f4_m", 0], [0.26, "f4_e", 1]],
	"f5": [[0.07, "f5_w", 2], [0.13, "f5_m", 3], [0.21, "f5_e", 1]],
	"f_chg": [[0.12, "f_chg", 2]],
	"f_sm": [[0.05, "f_sm_m", 3]],
	"f_up": [[0.05, "f_up_w", 2], [0.11, "f_up_m", 3], [0.28, "f_up_e", 1]],
	"f_dn": [[0.07, "f_dn_w", 2], [0.12, "f_dn_m", 3]],
	"f_guard": [[0.06, "f_guard", 1]],
	"f_hurt": [[0.04, "f_hurt", 1]],
	"f_hurt2": [[0.04, "f_hurt2", 1]],
	"f_blown": [[0.06, "f_blown", 1]],
	"f_point": [[0.06, "f_point", 1]],
	"f_beam_w": [[0.14, "f_beam_w", 2]],
	"f_beam": [[0.07, "f_beam", 1]],
	"f_rest": [[0.14, "f_rest", 2]],
	"f_dk": [[0.045, "f_dk_w", 2], [0.09, "f_dk_m", 3]],
	"f_crush": [[0.05, "f_crush", 1]],
	"f_grab": [[0.06, "f_chg", 2], [0.16, "f_grab_m", 3]],
	"f_hold": [[0.08, "f_hold_m", 1]],
	"f_burst": [[0.05, "f_burst", 1]],
	"f_swat": [[0.03, "f_swat_w", 2], [0.07, "f_swat_m", 3]],
	# 2026-11-24 英雄「苍鸿」
	"ck_idle": [[0.18, "ck_idle", 2]],
	"ck1": [[0.06, "ck1_w", 2], [0.09, "ck1_m", 3], [0.17, "ck1_e", 1]],
	"ck2": [[0.06, "ck2_w", 2], [0.09, "ck2_m", 3], [0.17, "ck2_e", 1]],
	"ck3": [[0.07, "ck3_w", 2], [0.13, "ck3_m", 0], [0.24, "ck3_e", 1]],
	"ck4": [[0.08, "ck4_w", 2], [0.14, "ck4_m", 3], [0.26, "ck4_e", 1]],
	"ck_up": [[0.06, "ck4_w", 2], [0.11, "ckup_m", 3], [0.26, "ckup_e", 1]],
	"ck_dn": [[0.08, "ckdn_w", 2], [0.12, "ckdn_m", 3], [0.24, "ckdn_e", 1]],
	"ck_sm": [[0.03, "ckdn_w", 2], [0.055, "ckdn_m", 3], [0.2, "ckdn_e", 1]],
	"ck_th": [[0.05, "ckth_w", 2], [0.09, "ckth_m", 3]],
	"ck_iai": [[0.08, "ckiai_w", 2], [0.14, "ckiai_m", 3], [0.3, "ckiai_e", 1]],
	"ck_parry": [[0.06, "ck_parry", 1]],
	"ck_wj": [[0.15, "ck_wj", 2], [0.5, "ck_wj", 0], [0.6, "ckwj_m", 3]],
	"hd_down": [[0.25, "hd_down", 2]],
}

static var _poses: Dictionary = {}
static var _seqs: Dictionary = {}


## 2026-11-25 各英雄自己的姿势包（scripts/heroes/poses_*.gd，各有 DEF / SEQ 两张表）：上面两张表里查不到的名字到包里找。
## 新英雄的姿势写进自己的包，不用再改这个文件
const PACKS: Array = [
	preload("res://scripts/heroes/poses_zhenyue.gd"),
	preload("res://scripts/heroes/poses_canghong.gd"),
	preload("res://scripts/heroes/poses_dragon.gd"),      # 2026-11-26 化龙果实
	preload("res://scripts/inherit/fozhang/poses_fozhang.gd"),      # 2026-11-30 上古传承「金刚佛掌」
]

static var _packs_all: Array = []


## PACKS + 按约定放在 scripts/inherit/<id>/ 的传承姿势包（inherit_registry.gd；2026-12-02 批量做传承，新传承不用改这个文件）
static func _all_packs() -> Array:
	if _packs_all.is_empty():
		_packs_all = PACKS.duplicate()
		_packs_all.append_array((load("res://scripts/inherit/inherit_registry.gd") as GDScript).call("packs"))
	return _packs_all


# 首拳和普通英雄动作都已在 PACKS 中。先按旧顺序查这四份，避免为一个刺拳加载所有传承。
# 传承的全局唯一前缀遵循 inherit-forge/scripts/new_inherit.py 的 px_of。
# 只从登记名录生成索引，不用姿势名拼路径；未约定、缺表或缺键仍走原全表顺序与兜底。
static var _pose_ids: Dictionary = {}
static var _pose_scripts: Dictionary = {}


static func _inherit_pack(name: String) -> GDScript:
	var prefix := name.get_slice("_", 0)
	if _pose_scripts.has(prefix):
		return _pose_scripts[prefix]
	var registry: Variant = load("res://scripts/inherit/inherit_registry.gd")
	if _pose_ids.is_empty():
		for id: String in registry.ids():
			var key := ""
			for word: String in id.split("_", false):
				key += word.left(1)
			_pose_ids[key + str(registry.Defs.index_of(id))] = id
	if not _pose_ids.has(prefix):
		return null
	var pack: GDScript = registry.call("_script", _pose_ids[prefix], "poses")
	if pack != null:
		_pose_scripts[prefix] = pack
	return pack


static func _find_pack(name: String, sequence: bool) -> GDScript:
	# 完整表一旦建好就按原顺序查询；按需命中前也先检查所有手工包，保留同名优先级。
	if _packs_all.is_empty():
		for p: Variant in PACKS:
			if (p.SEQ if sequence else p.DEF).has(name):
				return p
		var candidate: Variant = _inherit_pack(name)
		if candidate != null and (candidate.SEQ if sequence else candidate.DEF).has(name):
			return candidate
	for p: Variant in _all_packs():
		if (p.SEQ if sequence else p.DEF).has(name):
			return p
	return null


static func _def_of(name: String) -> Dictionary:
	if DEF.has(name):
		return DEF[name]
	var p: Variant = _find_pack(name, false)
	if p != null:
		return p.DEF[name]
	push_error("combat_poses: 没有这个姿势 " + name)
	return DEF["f_idle"]


static func _seq_of(name: String) -> Array:
	if SEQ.has(name):
		return SEQ[name]
	var p: Variant = _find_pack(name, true)
	if p != null:
		return p.SEQ[name]
	push_error("combat_poses: 没有这个时间轴 " + name)
	return SEQ["f_idle"]


static func has_def(name: String) -> bool:
	return DEF.has(name) or _find_pack(name, false) != null


## 时间轴的原始表（[[时刻, 姿势名, 缓动], ...]；界面上比划招式用）
static func raw_seq(name: String) -> Array:
	return _seq_of(name)


static func has_seq(name: String) -> bool:
	return SEQ.has(name) or _find_pack(name, true) != null


static func get_pose(name: String) -> Dictionary:
	if not _poses.has(name):
		_poses[name] = build(_def_of(name))
	return _poses[name]


## 时间轴：返回 [[t, pose_dict, ease], ...]
static func seq(name: String) -> Array:
	if not _seqs.has(name):
		var out: Array = []
		for k: Array in _seq_of(name):
			out.append([float(k[0]), get_pose(k[1]), int(k[2])])
		_seqs[name] = out
	return _seqs[name]


static func build(d: Dictionary) -> Dictionary:
	var ar: Vector3 = (d.get("ar", Vector3(0.1, -1.0, 0.0)) as Vector3).normalized()
	var bl: Vector3 = (d.get("bl", Vector3(0.0, 0.0, -1.0)) as Vector3).normalized()
	var al: Vector3 = (d.get("al", Vector3(-0.1, -1.0, 0.0)) as Vector3).normalized()
	var out := {"ar": arm_quat(ar, bl), "bl": blade_quat(bl, ar), "al": arm_quat(al, d.get("alt", Vector3(0.0, 0.0, -1.0)) as Vector3)}
	for k: String in FLOATS:
		out[k] = float(d.get(k, DEFAULTS.get(k, 0.0)))
	return out


## 手臂朝 dir 伸出（模型本地 -Y 指向 dir），手腕一侧（本地 -Z）尽量朝向 toward
static func arm_quat(dir: Vector3, toward: Vector3) -> Quaternion:
	var y := -dir
	var z := -toward
	z -= y * z.dot(y)
	if z.length_squared() < 1e-4:
		z = Vector3.BACK - y * y.z
		if z.length_squared() < 1e-4:
			z = Vector3.UP - y * y.y
	z = z.normalized()
	return Basis(y.cross(z), y, z).get_rotation_quaternion()


## 剑尖（模型 +Y）朝 bl，剑面法线偏向手臂一侧
static func blade_quat(bl: Vector3, ar: Vector3) -> Quaternion:
	var y := bl
	var z := ar - y * ar.dot(y)
	if z.length_squared() < 1e-4:
		z = Vector3.BACK - y * y.z
		if z.length_squared() < 1e-4:
			z = Vector3.UP - y * y.y
	z = z.normalized()
	return Basis(y.cross(z), y, z).get_rotation_quaternion()


static func lerp_pose(a: Dictionary, b: Dictionary, u: float) -> Dictionary:
	var out := {
		"ar": (a["ar"] as Quaternion).slerp(b["ar"], u),
		"bl": (a["bl"] as Quaternion).slerp(b["bl"], u),
		"al": (a["al"] as Quaternion).slerp(b["al"], u),
	}
	for k: String in FLOATS:
		out[k] = lerpf(a[k], b[k], u)
	return out
