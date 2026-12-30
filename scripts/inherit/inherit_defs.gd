extends RefCounted
## 上古传承（2026-11-26，通用果实框架）：常量表——品阶、类型、名录、启灵价格与概率、觉醒要几份、熟练度。
## 设计与接口约定：_tasks/inherit/DESIGN.md（§九 的名字别改）。存档读写在 inherit_store.gd。
## 这个文件不 preload 任何脚本（raid_profile.gd / inherit_store.gd / UI / 局内都能放心 preload 它，不成环）；
## 传承的技能表在各自的 def 脚本里（化龙 = scripts/heroes/def_dragon.gd 的 DEF），用到时才 load（get_def），名录本身不拖资源。
## 名录由 _tasks/inherit/roster.json 生成（49 枚：凡 12 / 灵 13 / 玄 11 / 天 8 / 神 4 / 帝 1）；def 为空 = 未开放
## （图鉴里照常显示，但抽不到、掉不出、不能绑定）。
## 故意不写 class_name：用 preload 引用。

# ---------- 品阶（下标和 raid_data.gd 的 TIER_COLORS 对齐）----------
## col = 主色（卡缘辉光、品阶章、粒子），col2 = 副色（渐变 / 流光的另一头），fx = 卡面着色器的版本（小丑牌的 edition 概念）。
## 色相沿用 Data.TIER_COLORS（灰 / 绿 / 蓝 / 紫 / 金），饱和度和亮度拉高，够卡片发光用。
const TIERS := [
	{"name": "凡阶", "short": "凡", "col": Color(0.86, 0.89, 0.94), "col2": Color(0.62, 0.68, 0.78), "fx": "base"},
	{"name": "灵阶", "short": "灵", "col": Color(0.2, 1.0, 0.58), "col2": Color(0.12, 0.86, 0.9), "fx": "shimmer"},
	{"name": "玄阶", "short": "玄", "col": Color(0.22, 0.6, 1.0), "col2": Color(0.56, 0.9, 1.0), "fx": "foil"},
	{"name": "天阶", "short": "天", "col": Color(0.8, 0.34, 1.0), "col2": Color(1.0, 0.4, 0.82), "fx": "holo"},
	{"name": "神阶", "short": "神", "col": Color(1.0, 0.76, 0.18), "col2": Color(1.0, 0.34, 0.12), "fx": "poly"},
	# 2026-12-07 帝阶（神阶之上，白金 + 棱彩）：只有「雷神宙斯」一枚，暂未开放：不进启灵池（ODDS 故意只有 5 项），任何来源都不给。
	# 设计见 _tasks/inherit/leishen_zeus/DESIGN.md
	{"name": "帝阶", "short": "帝", "col": Color(0.84, 0.96, 1.0), "col2": Color(1.0, 0.52, 0.92), "fx": "prism"},
]
## 启灵（抽卡）能出的最高品阶：定向 / 保底 / 卷轴图集都认它（别再拿 TIERS.size() - 1 当「神阶」）
const DRAW_TOP := 4
## 最高品阶（帝阶）
const APEX_TIER := 5

# ---------- 类型（左栏；另有「全部」「已得」两个筛选在界面里）----------
const TYPES := [["beast", "兽"], ["elem", "元素"], ["arms", "武"], ["soul", "魂"], ["relic", "宝"], ["guard", "护"]]

# ---------- 名录（49 枚；行尾注释 = 原图编号，_tasks/inherit/roster.json 的 file；只能在末尾追加：联机画面号段按下标定）----------
const ROSTER := [
	{"id": "tianyu_jianjue", "name": "天羽剑诀", "sub": "", "tier": 1, "type": "arms", "icon": "res://assets/inherit/icons/tianyu_jianjue.png", "def": ""},   # 01-01
	{"id": "zhumian_xiangmo", "name": "朱面降魔", "sub": "", "tier": 3, "type": "soul", "icon": "res://assets/inherit/icons/zhumian_xiangmo.png", "def": ""},   # 01-02
	{"id": "baixiao_yufeng", "name": "白枭驭风", "sub": "", "tier": 1, "type": "beast", "icon": "res://assets/inherit/icons/baixiao_yufeng.png", "def": ""},   # 02-01
	{"id": "xuantie_benleiquan", "name": "玄铁奔雷拳", "sub": "", "tier": 1, "type": "arms", "icon": "res://assets/inherit/icons/xuantie_benleiquan.png", "def": ""},   # 02-02
	{"id": "canghai_mingzhu", "name": "沧海明珠", "sub": "", "tier": 1, "type": "elem", "icon": "res://assets/inherit/icons/canghai_mingzhu.png", "def": ""},   # 02-03
	{"id": "yinhun_ling", "name": "引魂铃", "sub": "", "tier": 1, "type": "soul", "icon": "res://assets/inherit/icons/yinhun_ling.png", "def": ""},   # 03-01
	{"id": "jingang_fozhang", "name": "金刚佛掌", "sub": "", "tier": 3, "type": "arms", "icon": "res://assets/inherit/icons/jingang_fozhang.png", "def": "res://scripts/inherit/fozhang/def_fozhang.gd"},   # 03-02
	{"id": "liuxia_fuxianling", "name": "流霞缚仙绫", "sub": "", "tier": 0, "type": "relic", "icon": "res://assets/inherit/icons/liuxia_fuxianling.png", "def": ""},   # 03-03
	{"id": "youzhang_shihun", "name": "幽瘴噬魂", "sub": "", "tier": 1, "type": "soul", "icon": "res://assets/inherit/icons/youzhang_shihun.png", "def": ""},   # 03-04
	{"id": "hualong", "name": "化龙", "sub": "青龙游身", "tier": 4, "type": "beast", "icon": "res://assets/inherit/icons/hualong.png", "def": "res://scripts/heroes/def_dragon.gd"},   # 04-01
	{"id": "luoying_huifeng", "name": "落英回风", "sub": "", "tier": 0, "type": "guard", "icon": "res://assets/inherit/icons/luoying_huifeng.png", "def": ""},   # 04-02
	{"id": "baigu_liekongzhao", "name": "白骨裂空爪", "sub": "", "tier": 2, "type": "arms", "icon": "res://assets/inherit/icons/baigu_liekongzhao.png", "def": ""},   # 04-03
	{"id": "xuanbing_pozhenqiang", "name": "玄冰破阵枪", "sub": "", "tier": 2, "type": "elem", "icon": "res://assets/inherit/icons/xuanbing_pozhenqiang.png", "def": ""},   # 04-04
	{"id": "lihuo_hulu", "name": "离火葫芦", "sub": "", "tier": 1, "type": "elem", "icon": "res://assets/inherit/icons/lihuo_hulu.png", "def": ""},   # 04-05
	{"id": "yecha_zhenshayin", "name": "夜叉镇煞印", "sub": "", "tier": 3, "type": "soul", "icon": "res://assets/inherit/icons/yecha_zhenshayin.png", "def": ""},   # 05-01
	{"id": "jinhu_lieshanzhao", "name": "金虎裂山爪", "sub": "", "tier": 3, "type": "beast", "icon": "res://assets/inherit/icons/jinhu_lieshanzhao.png", "def": ""},   # 05-02
	{"id": "baiyou_dunxing", "name": "白幽遁形", "sub": "", "tier": 0, "type": "guard", "icon": "res://assets/inherit/icons/baiyou_dunxing.png", "def": ""},   # 05-03
	{"id": "liuli_huti", "name": "琉璃护体", "sub": "", "tier": 1, "type": "guard", "icon": "res://assets/inherit/icons/liuli_huti.png", "def": ""},   # 05-04
	{"id": "dari_fenxin", "name": "大日焚心", "sub": "", "tier": 2, "type": "elem", "icon": "res://assets/inherit/icons/dari_fenxin.png", "def": ""},   # 05-05
	{"id": "zhoutian_xingpan", "name": "周天星盘", "sub": "", "tier": 3, "type": "relic", "icon": "res://assets/inherit/icons/zhoutian_xingpan.png", "def": ""},   # 05-06
	{"id": "chiya_longshi", "name": "赤牙龙噬", "sub": "", "tier": 4, "type": "beast", "icon": "res://assets/inherit/icons/chiya_longshi.png", "def": ""},   # 05-07
	{"id": "xukong_sheshi", "name": "虚空摄石", "sub": "", "tier": 1, "type": "relic", "icon": "res://assets/inherit/icons/xukong_sheshi.png", "def": ""},   # 05-08
	{"id": "zidian_shuangzhan", "name": "紫电双斩", "sub": "", "tier": 1, "type": "arms", "icon": "res://assets/inherit/icons/zidian_shuangzhan.png", "def": ""},   # 05-09
	{"id": "yinyang_youyu", "name": "阴阳游鱼", "sub": "", "tier": 3, "type": "relic", "icon": "res://assets/inherit/icons/yinyang_youyu.png", "def": ""},   # 06-01
	{"id": "qiyao_jianzhen", "name": "七曜剑阵", "sub": "", "tier": 2, "type": "arms", "icon": "res://assets/inherit/icons/qiyao_jianzhen.png", "def": ""},   # 06-02
	{"id": "shuangya_shouxiao", "name": "霜牙兽啸", "sub": "", "tier": 2, "type": "beast", "icon": "res://assets/inherit/icons/shuangya_shouxiao.png", "def": ""},   # 06-03
	{"id": "jinmang_poxie", "name": "金芒破邪", "sub": "", "tier": 1, "type": "relic", "icon": "res://assets/inherit/icons/jinmang_poxie.png", "def": ""},   # 06-04
	{"id": "mingdeng_yindu", "name": "冥灯引渡", "sub": "", "tier": 2, "type": "soul", "icon": "res://assets/inherit/icons/mingdeng_yindu.png", "def": ""},   # 06-05
	{"id": "qingyan_lianhua", "name": "青焰莲华", "sub": "", "tier": 2, "type": "elem", "icon": "res://assets/inherit/icons/qingyan_lianhua.png", "def": ""},   # 06-06
	{"id": "feipu_ningshuang", "name": "飞瀑凝霜", "sub": "", "tier": 0, "type": "elem", "icon": "res://assets/inherit/icons/feipu_ningshuang.png", "def": ""},   # 06-07
	{"id": "kumu_huichunyin", "name": "枯木回春印", "sub": "", "tier": 0, "type": "guard", "icon": "res://assets/inherit/icons/kumu_huichunyin.png", "def": ""},   # 06-08
	{"id": "hongxian_tongxin", "name": "红线同心", "sub": "", "tier": 0, "type": "guard", "icon": "res://assets/inherit/icons/hongxian_tongxin.png", "def": ""},   # 06-09
	{"id": "jiuxiao_yinlei", "name": "九霄引雷", "sub": "", "tier": 3, "type": "elem", "icon": "res://assets/inherit/icons/jiuxiao_yinlei.png", "def": ""},   # 06-10
	{"id": "tianluo_yinsi", "name": "天罗银丝", "sub": "", "tier": 0, "type": "relic", "icon": "res://assets/inherit/icons/tianluo_yinsi.png", "def": ""},   # 06-11
	{"id": "jingguan_suohun", "name": "荆冠锁魂", "sub": "", "tier": 2, "type": "soul", "icon": "res://assets/inherit/icons/jingguan_suohun.png", "def": ""},   # 07-01
	{"id": "shenxiang_hanyue", "name": "神象撼岳", "sub": "", "tier": 3, "type": "beast", "icon": "res://assets/inherit/icons/shenxiang_hanyue.png", "def": ""},   # 07-02
	{"id": "zhusha_pilidan", "name": "朱砂霹雳弹", "sub": "", "tier": 0, "type": "relic", "icon": "res://assets/inherit/icons/zhusha_pilidan.png", "def": ""},   # 07-03
	{"id": "feihua_dunying", "name": "飞花遁影", "sub": "", "tier": 0, "type": "guard", "icon": "res://assets/inherit/icons/feihua_dunying.png", "def": ""},   # 07-04
	{"id": "rongyan_bengquan", "name": "熔岩崩拳", "sub": "", "tier": 2, "type": "elem", "icon": "res://assets/inherit/icons/rongyan_bengquan.png", "def": ""},   # 07-05
	{"id": "yuefu_qianying", "name": "月蝠潜影", "sub": "", "tier": 2, "type": "beast", "icon": "res://assets/inherit/icons/yuefu_qianying.png", "def": ""},   # 08-01
	{"id": "danfeng_huanyang", "name": "丹凤还阳", "sub": "", "tier": 4, "type": "beast", "icon": "res://assets/inherit/icons/danfeng_huanyang.png", "def": ""},   # 08-02
	{"id": "zhenyue_shanyin", "name": "镇岳山印", "sub": "", "tier": 1, "type": "relic", "icon": "res://assets/inherit/icons/zhenyue_shanyin.png", "def": ""},   # 09-01
	{"id": "xuanfeng_pogang", "name": "旋风破罡", "sub": "", "tier": 0, "type": "elem", "icon": "res://assets/inherit/icons/xuanfeng_pogang.png", "def": ""},   # 09-02
	{"id": "chiji_xuechi", "name": "赤棘血池", "sub": "", "tier": 1, "type": "soul", "icon": "res://assets/inherit/icons/chiji_xuechi.png", "def": ""},   # 09-03
	{"id": "tayun_bu", "name": "踏云步", "sub": "", "tier": 0, "type": "guard", "icon": "res://assets/inherit/icons/tayun_bu.png", "def": ""},   # 09-04
	{"id": "linglu_zhou", "name": "灵鹿咒", "sub": "", "tier": 2, "type": "beast", "icon": "res://assets/inherit/icons/linglu_zhou.png", "def": ""},   # 09-05
	{"id": "chaohuang_fenhai", "name": "潮皇分海", "sub": "", "tier": 4, "type": "beast", "icon": "res://assets/inherit/icons/chaohuang_fenhai.png", "def": ""},   # 09-06
	{"id": "zhuying_feixing", "name": "逐影飞星", "sub": "", "tier": 0, "type": "arms", "icon": "res://assets/inherit/icons/zhuying_feixing.png", "def": ""},   # 09-07
	{"id": "leishen_zeus", "name": "雷神宙斯", "sub": "神王雷霆", "tier": 5, "type": "elem", "icon": "res://assets/inherit/icons/leishen_zeus.png", "def": ""},   # 帝阶 01（2026-12-07）
]

## 新档自带、已是本命的那枚（没有备份）
const STARTER_ID := "hualong"

# ---------- 启灵（抽卡）----------
## 每抽各品阶概率（%，同品阶内平均）。
## 2026-11-27 DESIGN §十四（照 Blox Fruits，高阶要真稀缺）：原 45 / 30 / 16 / 7 / 2、20 抽天阶保底、80 抽神阶（60 起每抽 +4%）。
## 数是 _tasks/inherit/econ_model.py 按每分钟约 15 只怪的节奏对出来的（随机一份神阶终局约 20 小时、天阶约 5 小时、玄阶约 1.5 小时）；
## 含保底的长期综合概率约 53.7 / 30.5 / 10.8 / 4.1 / 0.9%（约 110 抽一个神阶，effective_odds）
const ODDS := [55.0, 31.2, 11.0, 2.45, 0.35]      # 故意只有 5 项：帝阶不进启灵池
const PITY_HI := 30         # 连续 30 抽里必出一个天阶以上（第 30 抽没出就强制）
const PITY_TOP := 200       # 第 200 抽必出神阶
const SOFT_TOP := 170       # 距上次神阶的第 170 抽起，神阶概率每抽 +SOFT_STEP（第 170 抽 = 0.35 + 3 ≈ 3.4%，第 199 抽 ≈ 90%）
const SOFT_STEP := 3.0
const TEN := 10             # 十连：一次最多抽 10，十连里保底一个玄阶以上
const TEN_MIN_TIER := 2
const FIRST_MIN_TIER := 3   # 新手：有生以来第一抽必出天阶以上
## 一抽几星钻、服务端存档格式号、每级觉醒花多少觉醒碎片（和服务端 inherit_rules_data.ts 同表，经 PF-44 对照）
const PULL_PRICE := 100
const STATE_V := 6
const AWAKEN := [[60, 120, 180, 240], [100, 200, 300, 400], [150, 300, 450, 600], [200, 400, 600, 800], [200, 400, 600, 800], [200, 400, 600, 800]]
## 定向：抽中神阶时，本命是神阶的话有这个概率直接是它。已开放的神阶不到两枚时没有意义，不生效也不公示
const RATE_UP := 0.35
## UI-01：喂掉一份换多少熟练度，按品阶。和服务端 inherit_rules_data.ts 同表
const COPY_XP := [400, 800, 2400, 8000, 8000, 8000]
## 各品阶从哪儿得，按 Econ.COPIES 的权重写：只有抽传承出神阶，首领不出凡阶，搜点最高到玄阶
const SOURCES := ["抽传承 / 探索 / 任务 / 都市计划", "抽传承 / 探索 / 首领 / 都市计划", "抽传承 / 探索 / 首领 / 都市计划", "抽传承 / 首领 / 都市计划", "抽传承"]
const NOT_OPEN := "暂未开放"

# ---------- 网页版默认（2026-12-07 用户：「网页端部署也要常驻雷神，满级，永久时间」）----------
## JC-069：页面启动不能给正式账号加库存或重绑本命。只允许离线开发者显式使用自检参数。
static func cmd_args() -> PackedStringArray:
	if OS.has_feature("web") or not (OS.has_feature("editor") or OS.is_debug_build()):
		return PackedStringArray()
	var args := OS.get_cmdline_user_args()
	return PackedStringArray() if args.has("--xiuxian-desktop") else args


# ---------- 熟练度 ----------
const MAX_LV := 30
const UNLOCK := [1, 3, 6, 10]      # E / Z / Q / R 解锁等级（各传承 def 的 "unlock" 可覆盖）。fix 轮：原 1 / 5 / 10 / 15，第一次化龙只有一招太单薄
const SKILL_KEYS := ["E", "Z", "Q", "R"]
const DMG_PER_LV := 0.02           # 伤害 1 + 0.02 × (Lv − 1)，Lv30 = +58%
const PVP_DMG_CAP := 0.30          # PvP 里加成封顶 +30%
const XP_BASE := 300.0             # need(L) = round(300 × 1.12^(L−1))
const XP_GROWTH := 1.12
const XP_REF_PER_H := 4300.0       # 约 6 只 / 分钟的化龙击杀（曲线就按这个对的：Lv10 ≈ 1 h、Lv20 ≈ 4.4 h、Lv30 ≈ 15 h）
## 里程碑
const DUR_LV := 20                 # 传承时长 +2 秒
const DUR_BONUS := 2.0
const CD_LV := 25                  # 冷却 -10%
const CD_MULT := 0.9
const PERFECT_LV := 30             # 卡面「圆满」金边
const MILESTONES := [[20, "传承时长 +2 秒"], [25, "传承冷却 -10%"], [30, "圆满"]]     # Lv25 只缩传承本身的冷却（四招各自的冷却不变）
## 击杀经验：每只 round(xp_k × 10)（普通 10 / 浮空 9 / 巨型 24 / 精英 ×3 / Boss 280 / AI 修士 50），被境界压制 ×0.25
const EXP_K := 10.0
const BOSS_EXP_MULT := 2.0         # Boss 的 xp_k 是 14 → 140，再 ×2 = 280
const SUPPRESS_EXP := 0.25

# ---------- 本命传承 / 份数（2026-11-27 §十四，照 Blox Fruits）----------
## cnt = 手里存着的份数。绑定 = 花一份，把这枚变成本命传承（存档 bound）：之后化形不限次数、只看冷却，身死 / 下线都不丢；
## 换另一枚 = 替换本命，旧的那份不退，要换回来得再花它一份。新号自带绑好的化龙，没有备份。
## 熟练 / 觉醒按传承分开保存（换回来还在）；RESET_ON_SWAP = true 时被替换下去的那枚清零
const RESET_ON_SWAP := false
const MAX_CNT := 9999                   # 份数上限（防坏档 / 刷出天文数字）
const BIND_HINT := "将替换当前本命"             # bind(id) 没带 force、要替换别的本命时的拒绝文本（界面确认后带 force 再调）
const BOUND_HINT := "已是本命传承"
const NO_COPY_HINT := "份数用完了，再弄一份才能带上"

## 局内捡到的一份传承：不占背包格，撤离才归自己
const KIND_COPY := "inh_copy"

static var _idx := {}          # id → ROSTER 下标
static var _def_cache := {}    # id → DEF（get_def 第一次用到时才 load）
static var _path_cache := {}   # id → def 脚本路径（"" = 未开放）
static var _released: Array = []   # 品阶 → 已开放的 id


# ---------- 名录查询 ----------

static func index_of(id: String) -> int:
	if _idx.is_empty():
		for i in ROSTER.size():
			_idx[str(ROSTER[i]["id"])] = i
	return int(_idx.get(id, -1))


static func has(id: String) -> bool:
	return index_of(id) >= 0


## 名录条目（{id, name, sub, tier, type, icon, def}）；不认识的 id 返回 {}
static func entry(id: String) -> Dictionary:
	var i := index_of(id)
	return ROSTER[i] if i >= 0 else {}


static func ids() -> Array:
	var out: Array = []
	for e: Dictionary in ROSTER:
		out.append(e["id"])
	return out


## 某品阶的所有条目（按名录顺序；t 越界返回 []）
static func by_tier(t: int) -> Array:
	var out: Array = []
	for e: Dictionary in ROSTER:
		if int(e["tier"]) == t:
			out.append(e)
	return out


static func ids_by_tier(t: int) -> Array:
	var out: Array = []
	for e: Dictionary in by_tier(t):
		out.append(e["id"])
	return out


## 某类型的所有条目；k = "" / "all" 返回全部
static func by_type(k: String) -> Array:
	var out: Array = []
	for e: Dictionary in ROSTER:
		if k == "" or k == "all" or str(e["type"]) == k:
			out.append(e)
	return out


static func name_of(id: String) -> String:
	return str(entry(id).get("name", ""))


static func tier_of(id: String) -> int:
	return int(entry(id).get("tier", -1))


static func type_of(id: String) -> String:
	return str(entry(id).get("type", ""))


static func type_name(k: String) -> String:
	for t: Array in TYPES:
		if t[0] == k:
			return str(t[1])
	return ""


static func tier_name(t: int) -> String:
	return str(TIERS[t]["name"]) if t >= 0 and t < TIERS.size() else ""


static func tier_col(t: int) -> Color:
	return TIERS[clampi(t, 0, TIERS.size() - 1)]["col"]


## 图标贴图（导入过的 png；找不到返回 null）
static func tex(id: String) -> Texture2D:
	var p := str(entry(id).get("icon", ""))
	return load(p) as Texture2D if p != "" and ResourceLoader.exists(p) else null


## 大卡用的图标（fix2）：assets/inherit/icons_hd/<id>.png 有就用它（天 / 神阶 12 枚，_tasks/inherit/make_hd_icons.py 做的 384²），没有就退回 tex()。
## 只给大卡（卡 inherit_card.gd 的 hd = true）：小格子 / 列表照旧 192，网页上别多占内存
const ICON_HD_DIR := "res://assets/inherit/icons_hd/"
static func tex_hd(id: String) -> Texture2D:
	var p := ICON_HD_DIR + id + ".png"
	if id != "" and ResourceLoader.exists(p):
		return load(p) as Texture2D
	return tex(id)


# ---------- 技能（从 def 读）----------

## 这枚的 def 脚本在哪；没有 = 未开放。只看文件在不在，不载入。
## 名录里没写 def 的按约定路径找 scripts/inherit/<id>/def_<id>.gd（批量做传承，新传承不用改名录）
static func def_path(id: String) -> String:
	if not _path_cache.has(id):
		var p := str(entry(id).get("def", ""))
		if p == "" and has(id):
			p = conv_path(id, "def")
		_path_cache[id] = p if p != "" and ResourceLoader.exists(p) else ""
	return _path_cache[id]


## 传承的 def（DEF 字典：name / dur / cd / weak / moves / skills / touch …）；未开放 / 不认识 / 载不进来 → {}
static func get_def(id: String) -> Dictionary:
	if _def_cache.has(id):
		return _def_cache[id]
	var out := {}
	var p := def_path(id)
	if p != "":
		var s: Variant = load(p)
		if s is GDScript:
			var c: Dictionary = (s as GDScript).get_script_constant_map()
			if c.get("DEF") is Dictionary:
				out = c["DEF"]
	_def_cache[id] = out
	return out


## 约定路径（批量做传承用）：scripts/inherit/<id>/<kind>_<id>.gd（kind = def / kit / poses / look / walk）
static func conv_path(id: String, kind: String) -> String:
	return "res://scripts/inherit/%s/%s_%s.gd" % [id, kind, id]


## 约定的联机画面号段：名录下标 i → [1000 + 30i, 1029 + 30i]（化龙 100~129 / 佛掌 130~159 / 法诀 160~189 是手写的老号段，不在这里）
const FX_BASE := 1000
const FX_SPAN := 30
static func fx_range(id: String) -> Array:
	var i := index_of(id)
	if i < 0:
		return []
	return [FX_BASE + FX_SPAN * i, FX_BASE + FX_SPAN * i + FX_SPAN - 1]


## 已经开放、能绑定（有 def 脚本）。图鉴一次要问全名录，只查路径不载脚本，网页上开页不卡
static func playable(id: String) -> bool:
	return def_path(id) != ""


## 某品阶已经开放的传承，不要改返回的数组。抽卡、掉落和任务只从这里出；帝阶（雷神）还没有获得途径，不算
static func released_ids(t: int) -> Array:
	if _released.is_empty():
		for tt in DRAW_TOP + 1:
			_released.append(ids_by_tier(tt).filter(playable))
	return _released[t] if t >= 0 and t < _released.size() else []


## 这枚现在有没有获得途径（雷神能用，但没有任何来源会给）
static func obtainable(id: String) -> bool:
	return released_ids(tier_of(id)).has(id)


## 这枚从哪儿得（图鉴 / 养成的提示）
static func source_text(id: String) -> String:
	return SOURCES[tier_of(id)] if obtainable(id) else NOT_OPEN


## 从 aw 级再觉醒一级要多少觉醒碎片，满了是 0。只看品阶和级数，和份数无关
static func awaken_cost(id: String, aw: int) -> int:
	var costs: Array = AWAKEN[clampi(tier_of(id), 0, APEX_TIER)]
	return int(costs[aw]) if aw >= 0 and aw < costs.size() else 0


## 地上的一份传承（raid_pickup / 背包提示 / 结算图标用）
static func copy_item(id: String) -> Dictionary:
	return {"kind": KIND_COPY, "id": id, "name": name_of(id), "tier": tier_of(id), "n": 1, "value": 0}


## 第 i 个技能（0..3 = E Z Q R）的解锁等级：def 的 "unlock" 覆盖默认 UNLOCK
static func unlock_of(id: String, i: int) -> int:
	if i < 0 or i >= UNLOCK.size():
		return MAX_LV + 1
	var u: Variant = get_def(id).get("unlock")
	if u is Array and (u as Array).size() > i and ((u as Array)[i] is int or (u as Array)[i] is float):
		return clampi(int((u as Array)[i]), 1, MAX_LV)
	return int(UNLOCK[i])


## 图鉴 / 养成右栏一行：{key, name, awake_name, desc, awake, cd, finisher, unlock, open}；未开放的 name = 「技能未公布」
static func skill_row(id: String, i: int) -> Dictionary:
	var row := {"key": SKILL_KEYS[clampi(i, 0, 3)], "name": "技能未公布", "awake_name": "", "desc": "", "awake": "", "cd": 0.0,
			"finisher": false, "unlock": unlock_of(id, i), "open": false}
	var sk: Variant = get_def(id).get("skills")
	if sk is Array and i >= 0 and i < (sk as Array).size() and (sk as Array)[i] is Dictionary:
		var s: Dictionary = (sk as Array)[i]
		row["name"] = str(s.get("name", row["name"]))
		row["awake_name"] = str(s.get("awake_name", ""))
		row["desc"] = str(s.get("desc", ""))
		row["awake"] = str(s.get("awake", ""))
		row["cd"] = float(s.get("cd", 0.0))
		row["finisher"] = bool(s.get("finisher", false))
		row["open"] = true
	return row


# ---------- 熟练度曲线 ----------

## 从 lv 升到 lv+1 要的经验（lv 夹到 1..MAX_LV；满级也照公式给数，界面按 lv >= MAX_LV 显示圆满，别拿它当除数以外的判断）
static func xp_need(lv: int) -> int:
	return int(round(XP_BASE * pow(XP_GROWTH, float(clampi(lv, 1, MAX_LV) - 1))))


## 从 Lv1 0 经验到刚好升到 lv 的累计经验
static func xp_total(lv: int) -> int:
	var s := 0
	for l in range(1, clampi(lv, 1, MAX_LV)):
		s += xp_need(l)
	return s


## 熟练等级 lv 的伤害倍率（PvP 加成封顶 PVP_DMG_CAP）
static func dmg_at(lv: int, pvp := false) -> float:
	var b := DMG_PER_LV * float(clampi(lv, 1, MAX_LV) - 1)
	if pvp:
		b = minf(b, PVP_DMG_CAP)
	return 1.0 + b


## 一只怪给传承的熟练经验：round(xp_k × 10)；Boss ×2；被境界压制 ×0.25（局内实时显示「传承熟练 +N」用同一个数）
static func kill_exp(xp_k: float, boss := false, suppressed := false) -> int:
	var v := maxf(xp_k, 0.0) * EXP_K * (BOSS_EXP_MULT if boss else 1.0)
	if suppressed:
		v *= SUPPRESS_EXP
	return int(round(v))


## 第 i 个技能的键字（图鉴的技能行 / 养成环上的觉醒珠 / 养成的解锁路线都用这一个，和局内按钮同一条规则）：
## awake = 这一招觉醒了 → def.touch_awake，否则 def.touch；未开放 / 没写 → ""（调用方自己兜底）
static func skill_glyph(id: String, i: int, awake := false) -> String:
	var d := get_def(id)
	var arr: Variant = d.get("touch_awake") if awake else d.get("touch")
	if awake and not (arr is Array and (arr as Array).size() > i):
		arr = d.get("touch")
	if arr is Array and i >= 0 and i < (arr as Array).size():
		return str((arr as Array)[i])
	return ""
