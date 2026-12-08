extends RefCounted
## 上古传承（2026-11-26，通用果实框架）：常量表——品阶、类型、48 枚名录、启灵概率与保底、炼化、熟练度、局内掉落。
## 设计与接口约定：_tasks/inherit/DESIGN.md（§九 的名字别改）。存档读写在 inherit_store.gd。
## 这个文件不 preload 任何脚本（raid_profile.gd / inherit_store.gd / UI / 局内都能放心 preload 它，不成环）；
## 传承的技能表在各自的 def 脚本里（化龙 = scripts/heroes/def_dragon.gd 的 DEF），用到时才 load（get_def），名录本身不拖资源。
## 名录由 _tasks/inherit/roster.json 生成（49 枚：凡 12 / 灵 13 / 玄 11 / 天 8 / 神 4 / 帝 1）；def 为空 = 未开放
## （卡面照常显示、能抽到、能收藏、能攒觉醒、能当融合材料，但不能装配）。
## 故意不写 class_name：用 preload 引用。

# ---------- 品阶（下标和 raid_data.gd 的 TIER_COLORS / roll_tier 对齐：碎片按地区掉落档位直接用）----------
## col = 主色（卡缘辉光、品阶章、粒子），col2 = 副色（渐变 / 流光的另一头），fx = 卡面着色器的版本（小丑牌的 edition 概念）。
## 色相沿用 Data.TIER_COLORS（灰 / 绿 / 蓝 / 紫 / 金），饱和度和亮度拉高，够卡片发光用。
const TIERS := [
	{"name": "凡阶", "short": "凡", "col": Color(0.86, 0.89, 0.94), "col2": Color(0.62, 0.68, 0.78), "fx": "base"},
	{"name": "灵阶", "short": "灵", "col": Color(0.2, 1.0, 0.58), "col2": Color(0.12, 0.86, 0.9), "fx": "shimmer"},
	{"name": "玄阶", "short": "玄", "col": Color(0.22, 0.6, 1.0), "col2": Color(0.56, 0.9, 1.0), "fx": "foil"},
	{"name": "天阶", "short": "天", "col": Color(0.8, 0.34, 1.0), "col2": Color(1.0, 0.4, 0.82), "fx": "holo"},
	{"name": "神阶", "short": "神", "col": Color(1.0, 0.76, 0.18), "col2": Color(1.0, 0.34, 0.12), "fx": "poly"},
	# 2026-12-07 帝阶（神阶之上，白金 + 棱彩）：只有「雷神宙斯」一枚；不进启灵池（ODDS 故意只有 5 项）、局内不掉帝阶碎片（SHARD_TIER 故意只有 5 列），
	# 来源 = 神阶融合（FUSE_COST[4]）/ 帝阶碎片合成。设计见 _tasks/inherit/leishen_zeus/DESIGN.md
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

## 新档自带、已是本命的那枚（见 STARTER）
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
## 材料（不占背包格，单独记账）
const MATS := [["shougu", "兽骨"], ["lingjing", "灵晶"], ["guhun", "古魂"]]
const DRAW_COST := {"shougu": 24, "lingjing": 6}     # 一抽（§十四：原 8 + 2；每小时约 2.5 抽，灵晶卡着）
const BOOST_MAT := "guhun"                           # 每抽可再放一个 = 这一抽「天灵加持」：不出凡阶，其余按比例放大
## 材料 / 碎片的图标（素材工作者生成；没有时 mat_tex / shard_tex 返回 null，界面自己兜底）
const MAT_ICON := {"shougu": "res://assets/inherit/mats/shougu.png", "lingjing": "res://assets/inherit/mats/lingjing.png",
		"guhun": "res://assets/inherit/mats/guhun.png"}
const SHARD_ICON := "res://assets/inherit/mats/shard.png"     # 白 / 中性晶片，引擎按品阶染色（TIERS[t].col）
## 定向（fix 轮补的）：抽中神阶时，装配中的那枚神阶（能用、觉醒没满 4/4）有 RATE_UP 的概率直接是它，否则照常在神阶里平均
## （也可能还是它：合起来 0.35 + 0.65 / 4 ≈ 51%）。品阶概率不变（概率公示照写）；为的是 47 枚还没开放，抽到神阶却是用不了的那几枚太伤人、
## 化龙觉醒满原来要二十多小时（review_econ_sim：真人节奏约 12 小时、p90 15 小时）
const RATE_UP := 0.35
## 哪里来（点顶栏数量牌 / 材料不够时的提示）
const MAT_SRC := {"shougu": "大世界普通怪 / 精英 / 搜点掉落", "lingjing": "精英 / Boss / 宝箱 / AI 修士掉落",
		"guhun": "巢穴 Boss 必掉 · 游荡 Boss / AI 修士偶尔掉"}
const SHARD_SRC := "大世界打怪常掉（普通怪十几只就见一堆、精英必掉、首领一掉几十片）· 高阶碎片稀有，越往后的地区越常见"

# ---------- 炼化 ----------
## 2026-11-30 §十八（用户：「合成碎片怎么都变成一种了，还是要分品质的，这样才有意思……不同品质碎片掉落概率也不同」）：
## 碎片回到五阶（凡 / 灵 / 玄 / 天 / 神 碎片各自记账、各自的掉率，见下面 SHARD_TIER）。合成一份指定的传承花**它那一阶**的碎片；
## 分解一份得本阶碎片 ≈ 合成价一成（「分解 → 合成」刷不出指定传承）；五合一的份数随品阶变多（FUSE_COST[t] 份 t 阶 → 随机一份 t+1 阶）。
## 数见 _tasks/inherit/econ_model.py（§十四 的稀缺度目标不变：随机神阶 ≥ 20 小时、指定神阶终局约 56 小时 / 草原 250 小时以上）
## 2026-12-08 §二十五（用户：「掉落率提高，但是需要合成的碎片增加，这样玩家才有驱动，觉得东西好拿，有欲望继续大世界杀怪」）：
## 碎片掉得约 10 倍多（DROPS 的 shard），合成 / 分解价同样 ×SHARD_K —— 攒一份指定传承的时间基本不变；老存档的碎片余额一次 ×SHARD_K（inherit_store v5）
const SHARD_K := 10                              # §二十五 碎片的量级倍数（掉落 / 合成价 / 分解价 / 老档余额都按它放大）
const SHARD_NAME := "传承碎片"                    # 总称（不分阶的地方）；各阶 = shard_name(t)「玄阶碎片」
const SYNTH_COST := [200, 250, 300, 400, 500, 800]     # 花本阶碎片合成一份指定的传承（凡 200 / 灵 250 / 玄 300 / 天 400 / 神 500 / 帝 800 个；§十八 的 ×SHARD_K）
const DUP_SHARDS := [20, 20, 30, 40, 50, 80]           # 分解一份（从份数 cnt 里取）得本阶碎片（约合成价一成；帝阶碎片只有分解帝阶这一个来源）
const FUSE_COST := [5, 6, 8, 20, 3]              # 凡 → 灵 5 份、灵 → 玄 6、玄 → 天 8、天 → 神 20、神 → 帝 3（帝阶不能再融合）
const FUSE_N := 5                                # 老名字：最少的那档（凡阶）；按品阶用 fuse_n(t)
## 老存档折算（只折一次，inherit_store._normalize）：
## v3 的统一碎片（"shard": n，§十四）按价值全折成凡阶碎片（统一价凡阶 30 → 本阶价 200），不凭空变出高阶碎片；
## v2 的分阶碎片（"shards": [凡, 灵, 玄, 天, 神]，老价 20 / 30 / 50 / 80 / 100）留着、按本阶价值折（× 新价 / 老价），向下取整
## （§二十五 起新价是 ×SHARD_K 的那套，所以这两个折算率也含 ×SHARD_K：老档够合成一份的，折完还是刚好一份）
const SHARD_UNI_TO_FAN := 200.0 / 30.0
const SHARD_V2_RATE := [200.0 / 20.0, 250.0 / 30.0, 300.0 / 50.0, 400.0 / 80.0, 500.0 / 100.0, 10.0]

# ---------- 网页版默认（2026-12-07 用户：「网页端部署也要常驻雷神，满级，永久时间」）----------
## 网页版正式页面（没带任何启动参数）开机等于带了 --inherit-grant=雷神:满级:满觉醒:99 份 + --inherit-forever，上古传承各品阶都开放；
## 带了参数的网页探针页 / 桌面版都不受影响（别的会话的网页自检照旧）。
const WEB_DEFAULT_ID := "leishen_zeus"


static func web_default() -> bool:
	return OS.has_feature("web") and OS.get_cmdline_user_args().is_empty()


## main.gd 交给 inherit_store.apply_cmdline 的参数：网页默认时补上雷神那两条
static func cmd_args() -> PackedStringArray:
	var a := OS.get_cmdline_user_args()
	if web_default():
		a.append("--inherit-grant=%s:%d:4:99" % [WEB_DEFAULT_ID, MAX_LV])
		a.append("--inherit-forever")
	return a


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

## 新档 / 老存档第一次读到传承时的见面礼「仙缘」（够一次十连）；化龙 Lv1、觉醒 0/4。
## 2026-11-27 §十四：化龙直接就是本命传承（bound），不再送份数（cnt = 0）
const STARTER := {"mats": {"shougu": 240, "lingjing": 60, "guhun": 1}, "cnt": 0}

# ---------- 本命传承 / 份数（2026-11-27 §十四，照 Blox Fruits）----------
## cnt = 手里存着的传承灵丹份数。「吃下」= 花一份，把这枚绑成本命传承（存档 bound）：之后化龙不限次数、只看冷却，身死 / 下线都不丢；
## 吃另一枚 = 替换本命（旧的能力没了，要换回来得再花它一份）。perm = 永久（付费，以后做）：随时切成本命、不花份数。
## 份数的用途：吃下（绑定）/ 重复得到 → 觉醒下一招 / 五合一 / 分解。本命那枚不再「留一份备用」（能力已经绑定，不靠份数）。
## 熟练 / 觉醒按传承分开保存（换回来还在）；RESET_ON_SWAP = true 就照 Blox 狠一点：被替换下去的那枚熟练 / 觉醒清零
const RESET_ON_SWAP := false
const KEEP_ONE := 0                     # 老名字：§十三「装配中留一份」作废
const MAX_CNT := 9999                   # 份数上限（防坏档 / 刷出天文数字）
const EMPTY_HINT := "尚无本命传承 · 去图鉴吃下一枚"     # 没有本命传承时按果键的提示（§十三「份数用尽」作废）
const KEEP_HINT := "留一份备用"                  # 老名字（§十三）；§十四 起没人用
const BIND_HINT := "将替换当前本命"             # bind(id) 没带 force、要替换别的本命时的拒绝文本（界面确认后带 force 再调）
const BOUND_HINT := "已是本命传承"
const NO_COPY_HINT := "没有这枚传承的灵丹 · 启灵或碎片合成可得"
## 局内掉落的材料色（地上的图标光晕 / 脚下光圈、拾取提示的字色）：兽骨骨白、灵晶冰蓝、古魂幽紫；碎片用品阶色 TIERS[t].col
const MAT_COL := {"shougu": Color(0.98, 0.86, 0.62), "lingjing": Color(0.45, 0.9, 1.0), "guhun": Color(0.8, 0.5, 1.0)}

# ---------- 局内掉落（raid_manager 用；材料 / 碎片不占背包格）----------
## 来源 → {"mats": [[材料, 概率, 最少, 最多] …], "shard": [概率, 最少, 最多]}（老写法 [概率, 个数] = 最少 = 最多，照样认；期望见 shard_avg）。
## 碎片（§十八 五阶）：掉一次 = 「个数」个碎片，**每个各掷一次品阶**（按地区 SHARD_TIER；传承自己的表，不借法宝的 Data.roll_tier——那张终局 74% 顶阶太松），
## 同阶的合成一堆（Boss 的 40 个可能是 28 凡 + 9 灵 + 3 玄 = 三堆）。
## 数是 _tasks/inherit/econ_model.py 对的（每小时：兽骨约 66、灵晶约 15、古魂约 0.84 → 约 2.5 抽；碎片约 253 个，品阶按地区分）。
## §二十五（12-08）碎片 ×约 10：普通怪 0.8% ×1 → 6% ×1~2（十几只就见一堆）、精英 25% ×1 → 必掉 2~3、游荡 Boss 3 → 30、巢穴 Boss 4 → 40、AI 修士 50% ×1 → 必掉 4~6
const DROPS := {
	"mob": {"mats": [["shougu", 0.014, 1, 2], ["lingjing", 0.0035, 1, 1]], "shard": [0.06, 1, 2]},
	"elite": {"mats": [["shougu", 1.0, 1, 1], ["lingjing", 0.12, 1, 1]], "shard": [1.0, 2, 3]},
	"boss_wander": {"mats": [["shougu", 1.0, 4, 4], ["lingjing", 1.0, 2, 2], ["guhun", 0.25, 1, 1]], "shard": [1.0, 30, 30]},
	"boss_lair": {"mats": [["shougu", 1.0, 5, 5], ["lingjing", 1.0, 3, 3], ["guhun", 0.5, 1, 1]], "shard": [1.0, 40, 40]},
	"rival": {"mats": [["lingjing", 0.35, 1, 1], ["guhun", 0.03, 1, 1]], "shard": [1.0, 4, 6]},
	"site": {"mats": [["shougu", 0.15, 2, 2], ["lingjing", 0.1, 1, 1]], "shard": [0.0, 0]},
	"chest": {"mats": [["lingjing", 0.25, 1, 1]], "shard": [0.0, 0]},
}
## 各地区碎片品阶的权重（%，凡 灵 玄 天 神；下标 = Data.REGIONS：木兰草原 / 黄枫谷 / 血色禁地 / 云梦山 / 坠魔谷）：
## 高阶哪儿都稀有、越往后略多（神阶 0.8% → 3.5%：草原约 5 小时见一片、坠魔谷约 70 分钟一片）
const SHARD_TIER := [
	[69.5, 22.0, 6.5, 1.2, 0.8],
	[62.8, 25.0, 9.0, 2.0, 1.2],
	[56.2, 27.0, 12.0, 3.0, 1.8],
	[50.1, 28.0, 15.0, 4.3, 2.6],
	[44.0, 29.0, 18.0, 5.5, 3.5],
]
const DEATH_KEEP := 0.5            # 身死：局内拿到的材料 / 碎片保留一半（向下取整；古魂、天 / 神阶碎片向上取整）；撤离全收。熟练经验两种都全收
## 局内拾取的物品种类（_take 里提前分支直接记账，不占格）
const KIND_MAT := "inh_mat"
const KIND_SHARD := "inh_shard"

static var _idx := {}          # id → ROSTER 下标
static var _def_cache := {}    # id → DEF（get_def 第一次用到时才 load）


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


static func mat_name(k: String) -> String:
	for m: Array in MATS:
		if m[0] == k:
			return str(m[1])
	return ""


## 碎片名（§十八 五阶）：t = 0..4 →「玄阶碎片」；-1 / 越界 → 总称「传承碎片」
static func shard_name(t := -1) -> String:
	if t >= 0 and t < TIERS.size():
		return "%s碎片" % tier_name(t)
	return SHARD_NAME


## 碎片 / 材料的数写在界面上（§二十五 碎片 ×10 后常见三四位数）：9999 以内照写，上万才缩成 12.3k / 123k（往下取：39990 别写成 40k，看着像够了）
static func short_n(n: int) -> String:
	if n < 10000:
		return str(n)
	if n < 100000:
		return "%d.%dk" % [n / 1000, (n % 1000) / 100]
	return "%dk" % (n / 1000)


## 五合一：t 阶要几份（凡 5 / 灵 6 / 玄 8 / 天 20）；神阶 / 越界 → 0（不能融合）
static func fuse_n(t: int) -> int:
	return int(FUSE_COST[t]) if t >= 0 and t < FUSE_COST.size() else 0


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


static func mat_tex(k: String) -> Texture2D:
	var p := str(MAT_ICON.get(k, ""))
	return load(p) as Texture2D if p != "" and ResourceLoader.exists(p) else null


static func shard_tex() -> Texture2D:
	return load(SHARD_ICON) as Texture2D if ResourceLoader.exists(SHARD_ICON) else null


## 碎片在界面上的图标（顶栏 / 合成按钮 / 飞向数量牌的那一颗）：t = 0..4 → 本阶上好色的 mats/shard_<t>.png（§十八）；
## -1 = 不分阶的总称（紫晶片，§十四 统一碎片时的那张）
const SHARD_ICON_UNI := "res://assets/inherit/mats/shard_3.png"
const SHARD_COL := Color(0.86, 0.6, 1.0)
static func shard_icon(t := -1) -> Texture2D:
	if t >= 0 and t < TIERS.size():
		var st: Array = shard_tex_tier(t)
		if st[0] != null:
			return st[0]
	return load(SHARD_ICON_UNI) as Texture2D if ResourceLoader.exists(SHARD_ICON_UNI) else shard_tex()


## 碎片的字色（数量牌 / 提示）：本阶色往白里提一点（凡阶本来就是素灰）；-1 = 总称的紫
static func shard_col(t := -1) -> Color:
	if t >= 0 and t < TIERS.size():
		return tier_col(t).lerp(Color.WHITE, 0.35)
	return SHARD_COL.lerp(Color.WHITE, 0.45)


## 某品阶的碎片图标：有按品阶上好色的 mats/shard_<t>.png 就用它（tinted = true），没有退回白晶片 shard.png（调用方自己按 tier_col 染色）。
## 返回 [Texture2D 或 null, 已染色]
static func shard_tex_tier(t: int) -> Array:
	var p := "res://assets/inherit/mats/shard_%d.png" % clampi(t, 0, TIERS.size() - 1)
	if ResourceLoader.exists(p):
		return [load(p) as Texture2D, true]
	return [shard_tex(), false]


## 材料色（MAT_COL；不认识的给暖白）
static func mat_col(k: String) -> Color:
	return MAT_COL.get(k, Color(0.95, 0.85, 0.6))


# ---------- 技能（从 def 读）----------

## 传承的 def（DEF 字典：name / dur / cd / weak / moves / skills / touch …）；未开放 / 不认识 / 载不进来 → {}
static func get_def(id: String) -> Dictionary:
	if _def_cache.has(id):
		return _def_cache[id]
	var out := {}
	var p := str(entry(id).get("def", ""))
	# 2026-12-02 批量做传承（.claude/skills/inherit-forge）：名录里没写 def 的，按约定路径找 scripts/inherit/<id>/def_<id>.gd —— 新传承不用改这张表
	if p == "" and has(id):
		p = conv_path(id, "def")
	if p != "" and ResourceLoader.exists(p):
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


## 能装配 / 能用（有 def 且载得进来）
static func playable(id: String) -> bool:
	return not get_def(id).is_empty()


## 第 i 个技能（0..3 = E Z Q R）的解锁等级：def 的 "unlock" 覆盖默认 UNLOCK
static func unlock_of(id: String, i: int) -> int:
	if i < 0 or i >= UNLOCK.size():
		return MAX_LV + 1
	var u: Variant = get_def(id).get("unlock")
	if u is Array and (u as Array).size() > i and ((u as Array)[i] is int or (u as Array)[i] is float):
		return clampi(int((u as Array)[i]), 1, MAX_LV)
	return int(UNLOCK[i])


## 图鉴 / 养成右栏一行：{key, name, awake_name, desc, awake, cd, finisher, unlock, open}；未开放的 name = 「技能待参悟」
static func skill_row(id: String, i: int) -> Dictionary:
	var row := {"key": SKILL_KEYS[clampi(i, 0, 3)], "name": "技能待参悟", "awake_name": "", "desc": "", "awake": "", "cd": 0.0,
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


# ---------- 局内掉落 ----------

## 按来源掷一次：返回 {"shougu": n, "lingjing": n, "guhun": n, "shards": [凡, 灵, 玄, 天, 神], "shard": 碎片总数}，只含 > 0 的项。
## ri = 地区（碎片每个各掷一次品阶，按 SHARD_TIER[ri]）
static func roll_drop(src: String, rng: RandomNumberGenerator, ri := 0) -> Dictionary:
	var out := {}
	var d: Dictionary = DROPS.get(src, {})
	if d.is_empty() or rng == null:
		return out
	for m: Array in d.get("mats", []):
		if rng.randf() < float(m[1]):
			var n := rng.randi_range(int(m[2]), int(m[3]))
			if n > 0:
				out[m[0]] = int(out.get(m[0], 0)) + n
	var sh: Array = d.get("shard", [0.0, 0])
	var lo := int(sh[1]) if sh.size() > 1 else 0
	var hi := maxi(int(sh[2]), lo) if sh.size() > 2 else lo
	if hi > 0 and rng.randf() < float(sh[0]):
		var k := rng.randi_range(lo, hi) if hi > lo else lo
		if k > 0:
			var arr := [0, 0, 0, 0, 0]
			for i in k:
				arr[roll_shard_tier(ri, rng)] += 1
			out["shards"] = arr
			out["shard"] = k
	return out


## 某来源掉一次（含没掉的）平均几个碎片 = 概率 × (最少 + 最多) / 2（econ / sim / 走查用，§二十五 起 DROPS 的 shard 可以是 [概率, 最少, 最多]）
static func shard_avg(src: String) -> float:
	var sh: Array = (DROPS.get(src, {}) as Dictionary).get("shard", [0.0, 0])
	var lo := float(sh[1]) if sh.size() > 1 else 0.0
	var hi := maxf(float(sh[2]), lo) if sh.size() > 2 else lo
	return float(sh[0]) * (lo + hi) * 0.5


## 一个碎片的品阶（0..4，按地区 SHARD_TIER 的权重）
static func roll_shard_tier(ri: int, rng: RandomNumberGenerator) -> int:
	var w: Array = SHARD_TIER[clampi(ri, 0, SHARD_TIER.size() - 1)]
	var s := 0.0
	for x: float in w:
		s += x
	var r := rng.randf() * s
	for g in w.size():
		r -= float(w[g])
		if r < 0.0:
			return g
	return 0


## 某地区掉的碎片里 t 阶占多少（0..1；econ / sim / 概率公示用）
static func shard_share(ri: int, t: int) -> float:
	var w: Array = SHARD_TIER[clampi(ri, 0, SHARD_TIER.size() - 1)]
	var s := 0.0
	for x: float in w:
		s += x
	return float(w[t]) / s if s > 0.0 and t >= 0 and t < w.size() else 0.0


## 局内地上 / 宝箱里的物品（{kind, id / tier, name, n, value}；value 0 = 不算进带出价值）
static func mat_item(k: String, n: int) -> Dictionary:
	return {"kind": KIND_MAT, "id": k, "name": mat_name(k), "tier": 0, "n": maxi(n, 1), "value": 0}


## 一堆碎片：t = 品阶（§十八 各阶各自记账；图标 / 光圈也按它），n = 个数
static func shard_item(t: int, n: int) -> Dictionary:
	var tt := clampi(t, 0, TIERS.size() - 1)
	return {"kind": KIND_SHARD, "tier": tt, "name": shard_name(tt), "n": maxi(n, 1), "value": 0}


## 身死时保留几个（向下取整，至少 0）
static func death_keep(n: int) -> int:
	return maxi(int(floor(float(maxi(n, 0)) * DEATH_KEEP)), 0)


## 身死时某种材料保留几个：兽骨 / 灵晶照 death_keep 向下取整；古魂最稀（一小时两三个、多半一次只带着一个）→ 向上取整（带一个死了也不丢）
static func death_keep_mat(k: String, n: int) -> int:
	if k == BOOST_MAT:
		return maxi(int(ceil(float(maxi(n, 0)) * DEATH_KEEP)), 0)
	return death_keep(n)


## 身死时某阶碎片保留几个：凡 / 灵 / 玄照 death_keep 向下取整；天 / 神阶碎片最稀 → 向上取整（带一片死了也不丢；§二十五 碎片 ×10 后照旧，单数时只多留半片）
static func death_keep_shard(t: int, n: int) -> int:
	if t >= 3:
		return maxi(int(ceil(float(maxi(n, 0)) * DEATH_KEEP)), 0)
	return death_keep(n)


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
