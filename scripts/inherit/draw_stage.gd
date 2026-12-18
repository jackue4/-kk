extends Control
## 启灵 · 星界（2026-11-30，替换启灵阁立绘 draw_scene.gd；页 = page_draw3d.gd）。
## 用户：「将抽卡做成3D场景，参考图一，简约繁星加一点银河，地面是一片平静的水面，有一点折射的质感，然后从天上掉下卡片，
## 卡片以3d形式呈现在玩家周围，参考图二，有一种异宝降世的感觉，根据可能出现的卡片，天空有对应的异象表现，然后卡片自旋转，
## 随机变化形态，直到最后确定结果，10连抽就是掉落10张卡片……做成3d的话，可以利用空间波动等效果显示」。
##
## 这是 3D 舞台本身（一只自带世界的小视口，画到页上）；什么时候演什么由页定，这里只管「怎么演」：
##   天穹（shaders/draw_sky）：星 + 银河 + 地平线的雾；异象 = 涡旋 / 极光 / 雷云 / 天门，set_omen(品阶, 开多少)
##   水面（shaders/draw_water）：镜像相机拍的倒影按水纹晃 + 经纬格 + 主角脚下的阵盘 + 涟漪 ripple()
##   主角：站在阵盘正中、背对镜头看着卡（模型 / 兵器照 hero_doll.gd 的搭法）
##   供品：一键放入的材料 = 绕着主角转的三圈光团（set_counts；启灵时卷进光柱升天）
##   卡（Slot）：从天上的异象里一颗颗流星似的砸下来（drop）→ 悬在水面上自转、每转一圈换一次形态（卡背先透出下一个形态的品阶色）
##     → request_lock(j, plan)：收速——两面都换成卡背、每转半圈露出一阶的颜色，越转越慢，停在真品阶上（held）；
##       plan 里可以加戏（第二轮，用户：「卡片好像要随到金了，但是又慢慢转回去了，反之亦然」）：差点转到另一面又慢慢转回来 / 看着停稳了又一点点翻过去
##     → flip：翻到正面（flip_mid 那一下由页爆光）→ 静置（轻轻晃；juice 弹一下、tilt_card 手指拖着歪）
##     卡面 = 真的 2D 卡（inherit_card.gd）画在一张图集小视口里，贴到 3D 面片上：卡面的品阶效果 / 字 / 觉醒珠原样保留
##   光：卡背后的晕、冲天光柱、流星尾、天光、雷（shaders/draw_fx3d）+ 一个 MultiMesh 粒子池（shaders/draw_part3d）
##   成片（shaders/draw_present）：贴到页上时做空间波动（折射波 shock_at / 鼓一下 bulge_at / 色散 / 聚焦压暗）
##   镜头：cam_shot("idle" / "sky" / "result" / "god")，各段之间缓动；结果画面按卡的多少和画面比例自己找距离
## 坐标：水面 y = 0，主角在原点，镜头在 +z 一侧看向 −z；卡排在主角前方的一道弧上、面朝镜头。to_page() 把世界坐标换成页坐标（页上的印章 / 名字跟着卡）。
## 故意不写 class_name。

signal landed(j: int)
signal launched(j: int)                   # 这张卡从天门里冲出来的那一下（跟拍镜头、页上的声音认它）
signal ticked(j: int, tier: int)          # 换了一次形态
signal held(j: int)                       # 卡背朝人停住了（真品阶的颜色亮出来）
signal teased(j: int, what: String, tier: int)   # 收速时加的戏走到哪一步了（peek 另一面的颜色露出来 / peak 悬在那儿 / back 慢慢转回去 /
                                          #   rest 看着像停稳了 / creep 又一点点蹭起来 / edge 蹭到侧面、真颜色透出来 / tip 翻过去了 / land 翻过去落定）
signal flip_mid(j: int)                   # 翻到一半（正面刚露出来）
signal flipped(j: int)
signal built_done                         # 搭完了（分步搭的，见 _build_rest）

const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const Card := preload("res://scripts/inherit/inherit_card.gd")
const Card3D := preload("res://scripts/inherit/card3d.gd")
const HeroDefs := preload("res://scripts/hero_defs.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const HeroSkin := preload("res://scripts/hero_skin.gd")
const VoxelHero := preload("res://scripts/voxel_hero.gd")
const Rig := preload("res://scripts/fighter_rig.gd")
const Poses := preload("res://scripts/combat_poses.gd")
const UiStyle := preload("res://scripts/ui_style.gd")

const SH_SKY := "res://shaders/draw_sky.gdshader"
const SH_WATER := "res://shaders/draw_water.gdshader"
const SH_CARD := "res://shaders/draw_card3d.gdshader"
const SH_FX := "res://shaders/draw_fx3d.gdshader"
const SH_PART := "res://shaders/draw_part3d.gdshader"
const SH_PRESENT := "res://shaders/draw_present.gdshader"
const NOISE_PATH := "res://fx/cine/cine_noise.png"
const STAR_PATH := "res://assets/inherit/draw3d/stars.png"
const BACK_ART := "res://assets/inherit/draw3d/back_art.png"       # 国风卡背（朱砂底 + 金线 + 米白祥云；_tasks/draw3d/make_fest.py）
const BACK_MASK := "res://assets/inherit/draw3d/back_mask.png"     # 分色图：R 朱砂底 / G 深绛 / B 金线
const SPARK_PATH := "res://assets/inherit/sparkle.png"

const CARD_W := 1.2
const CARD_H := 1.8
const CELL := Vector2(450.0, 600.0)                 # 图集里一格（卡 300 × 450 + 四周 75 的光晕）
const ONE_CAM := Vector3(0.0, 3.1, 6.8)             # 单抽的结果镜头（第三轮，用户：「单抽卡片的时候，卡片要居中，描述文本可以放在侧面」）：正对着卡，卡在画面正中，主角的头顶在正下方两颗按钮之间
const ONE_LOOK := Vector3(0.0, 2.93, -2.2)
const ONE_FOV := 24.0
const EMERGE_D := 260.0                            # 卡在天门里现身的地方离镜头多远（天门画在天穹上、没有远近；卡得有：太远了镜头推上去也只是一个点）
const FALL_HOLD := 0.16                             # 降世头一小段：在天门里现身（原地涨大、越来越亮），然后才冲出来
const FAR_K := 3.0                                  # 远处的卡最多画大几倍（第四轮二改：6.5 → 1.8。用户：「要有空间感，看到卡片从很远的距离飞过来」——
                                                    # 原来按距离画大，一路上看着一样大，没有远近；现在只在天门那么远时略放大一点保证看得见，飞近的过程是真实的近大远小）
const FAR_NEAR := 40.0                              # 飞到离镜头这么近就是真大小了
const FAR_D := 9.5                                  # 离镜头比这远的卡按距离画大（看上去一直是「这么远的一张卡」那么大），飞到这以内才是真大小
const ARC_R := 4.2                                  # 多抽：卡排在离主角多远的弧上
const OMEN_DIR := Vector3(0.0, 0.45, -0.893)        # 异象在天上哪个方向
const KEYS := ["shougu", "lingjing", "guhun"]
const KEY_COL := {"shougu": Color(1.0, 0.86, 0.6), "lingjing": Color(0.42, 0.95, 1.0), "guhun": Color(0.8, 0.52, 1.0)}
const ORB_R := {"shougu": 1.95, "lingjing": 2.5, "guhun": 1.4}
const ORB_Y := {"shougu": 0.8, "lingjing": 1.25, "guhun": 1.75}
const ORB_W := {"shougu": 0.34, "lingjing": -0.26, "guhun": 0.52}
const VIS_ODDS := [40.0, 28.0, 18.0, 10.0, 4.0]     # 变形态时各品阶露脸的机会（比真概率多一点高阶；结果不受它影响）
const HALO_REST := [0.0, 0.14, 0.24, 0.46, 0.75]
const PILLAR_REST := [0.0, 0.0, 0.0, 0.1, 0.34]     # 第二轮：卡背后的光柱改成又短又柔的一团光（用户嫌细细的一道光柱不好看），低阶的不留
## 卡背原图里的四种颜色（底 / 深 / 线 / 米白）和各品阶换成什么（差值交给着色器）。神阶 = 金底、朱砂云角、线提成亮金
const BACK_SRC := [Color(0.82, 0.188, 0.094), Color(0.627, 0.137, 0.067), Color(0.914, 0.573, 0.243), Color(0.976, 0.816, 0.533)]
const BACK_PAL := [
	[Color(0.44, 0.47, 0.55), Color(0.306, 0.337, 0.416), Color(0.886, 0.84, 0.745), Color(0.976, 0.816, 0.533)],
	[Color(0.094, 0.54, 0.408), Color(0.055, 0.392, 0.314), Color(0.94, 0.77, 0.376), Color(0.976, 0.816, 0.533)],
	[Color(0.133, 0.376, 0.8), Color(0.086, 0.26, 0.612), Color(0.94, 0.77, 0.376), Color(0.976, 0.816, 0.533)],
	[Color(0.486, 0.22, 0.776), Color(0.345, 0.14, 0.588), Color(0.957, 0.745, 0.43), Color(0.976, 0.816, 0.533)],
	[Color(0.925, 0.627, 0.118), Color(0.77, 0.227, 0.094), Color(1.0, 0.91, 0.627), Color(1.0, 0.98, 0.91)],
]
const BACK_FOIL := [0.0, 0.2, 0.36, 0.7, 1.25]      # 卡背上的流光 / 细闪
const FACE_HOLO := [0.0, 0.0, 0.0, 0.55, 1.0]       # 卡面的彩虹箔
const BUILD_STEPS := 6
const HOR := Color(0.72, 0.73, 0.9)
const HOR_NIGHT := Color(0.13, 0.14, 0.3)          # 演出时天色暗下来：地平线的雾也收成一线暗蓝
const NIGHT_IDLE := 0.18
## 各品阶的天象：涡旋 / 极光的颜色、极光多浓、雷云多厚、整片天染多少
const SKY := [
	{"col": Color(0.82, 0.88, 1.0), "aur": 0.0, "a": Color(0.6, 0.7, 1.0), "b": Color(0.7, 0.8, 1.0), "storm": 0.0, "tint": 0.0},
	{"col": Color(0.35, 1.0, 0.7), "aur": 0.85, "a": Color(0.2, 1.0, 0.6), "b": Color(0.15, 0.75, 0.9), "storm": 0.0, "tint": 0.16},
	{"col": Color(0.4, 0.68, 1.0), "aur": 1.0, "a": Color(0.25, 0.6, 1.0), "b": Color(0.6, 0.88, 1.0), "storm": 0.0, "tint": 0.2},
	{"col": Color(0.8, 0.45, 1.0), "aur": 0.42, "a": Color(0.7, 0.35, 1.0), "b": Color(1.0, 0.45, 0.85), "storm": 1.0, "tint": 0.28},
	{"col": Color(1.0, 0.78, 0.3), "aur": 0.55, "a": Color(1.0, 0.8, 0.3), "b": Color(1.0, 0.5, 0.2), "storm": 0.75, "tint": 0.36},
]


## 一张 3D 卡连同它的光（数据 + 节点；怎么动在外面 _tick_slot）
class Slot extends Node3D:
	var j := 0
	var face: Control
	var spinner: Node3D
	var fq: MeshInstance3D        # 正面那张面片（卡面）
	var edge_n: MeshInstance3D    # 老的「卡厚度」方块：立体卡换上来以后要藏掉（它的正面和立体卡的卡身在同一个平面上，抢深度会一条条地闪）
	var c3: Node3D                # 2026-12-02 立体卡（card3d.gd）：翻到正面揭晓那一下顶替 fq（转着变形态的那一段还是 fq：要错位 / 色散 / 一格格换图）
	var bq: MeshInstance3D        # 卡背
	var bq2: MeshInstance3D       # 正面那一侧的第二张卡背：收速 / 吊胃口时两面都是卡背（各一阶的颜色），翻面揭晓时才换回卡面
	var mf: ShaderMaterial
	var mb: ShaderMaterial
	var mb2: ShaderMaterial
	var side := [0, 0]            # 两面卡背现在各是哪一阶 [bq, bq2]
	var plan := {}                # 页给的收速安排（request_lock）
	var segs: Array = []          # 收速的动作表（_plan_segs）
	var seg_i := -1
	var seg_t := 0.0
	var seq: Array = []           # 接下来每转过半圈、露出来的那一面是哪一阶
	var seq_i := 0
	var n_faces := 0             # 停稳之前一共转过几面（再往后露出来的就是加戏的那一面）
	var js := 0.0                 # 「弹一下」（juice）：放大的弹簧 / 歪一下的弹簧
	var jsv := 0.0
	var jr := 0.0
	var jrv := 0.0
	var tilt2 := Vector2.ZERO     # 结果页手指按着拖：卡跟着歪，松手弹回去
	var tilt2_to := Vector2.ZERO
	var tilt2_v := Vector2.ZERO
	var spark_t := 0.0
	var me: StandardMaterial3D
	var halo: MeshInstance3D
	var mh: ShaderMaterial
	var pillar: MeshInstance3D
	var mp: ShaderMaterial
	var streak: MeshInstance3D
	var ms: ShaderMaterial
	var rays: MeshInstance3D
	var mr: ShaderMaterial
	var rays_k := 0.0
	var trail: Array = []         # 落下来这一路走过的点（流星尾：一条跟着弧线弯的带子）
	var trail_k := 0.0
	var res := {}
	var tier := 0
	var mode := "wait"            # wait / fall / morph / wind（收速 + 吊胃口）/ hold / flip / rest / spin1
	var t := 0.0
	var dur := 1.0
	var yaw := 0.0
	var y0 := 0.0
	var y1 := 0.0
	var spin := 15.0
	var rest := Vector3.ZERO
	var rest_yaw := 0.0
	var b0 := Vector3.ZERO
	var b1 := Vector3.ZERO
	var b2 := Vector3.ZERO        # 第四轮：路线多一个拐点（从另一侧、靠近镜头的地方兜回来），飞得远一点、看得见这一路
	var hold := 0.16              # 这一趟头上有多大一段是在天门里等着（占 dur 的几成）
	var form_tier := 0
	var lock_req := false
	var force_tier := -1
	var forms := 0
	var mid_done := false
	var drop := 0.0
	var drop_v := 0.0
	var glitch := 0.0
	var flash := 0.0
	var halo_k := 0.0
	var halo_to := 0.0
	var pillar_k := 0.0
	var pillar_to := 0.0
	var dim := 0.0
	var dim_to := 0.0
	var seal := 0.0
	var shake := 0.0
	var zoom := Vector2.ONE
	var tilt := Vector2.ZERO
	var roll := 0.0
	var ph := 0.0
	var col := Color.WHITE
	var last_pos := Vector3.ZERO
	var mote_t := 0.0
	var launched := false         # 冲出天门了没有
	var far := 1.0                # 降世时远处画大多少（_tick_slot 每帧算）


var shell
var lite := false
var card3d := true                # 揭晓后的卡用立体卡（带 --card2d 启动 = 老的平面卡，对照用）
var speed := 1.0                  # 演出的时间倍率（点一下快进 = 3）
var placed_n := 0
var charge_k := 0.0               # 启灵蓄力 0..1：供品卷进光柱、主角浮起来、水纹乱
var beam_k := 0.0                 # 主角脚下冲天的光柱
var boost := 0.0                  # 古魂加持：光柱带紫
var busy := false                 # 演出中（镜头不跟指针飘）
var built := false                # 搭完了没有
var build_step := 0               # 搭到第几步（一共 BUILD_STEPS 步）
var hold_build := 0.0             # 分步搭之前先等几秒（2026-12-14，见 _build_rest）
var drift := 0.5                  # 结果画面里镜头轻轻飘多少（单抽 = 0：底下的名字 / 印章是钉在页上的）

var _T := 0.0
var _frame := 0
var _rng := RandomNumberGenerator.new()
var _vp: SubViewport
var _refl: SubViewport
var _atlas: SubViewport
var _view: ColorRect
var _pm: ShaderMaterial
var _world: Node3D
var _cam: Camera3D
var _rcam: Camera3D
var _sky: MeshInstance3D
var _sky_mat: ShaderMaterial
var _water_mat: ShaderMaterial
var _key_light: DirectionalLight3D
var _noise: Texture2D
var _quad: QuadMesh
var _beam: MeshInstance3D
var _beam_mat: ShaderMaterial
var _beam_d := 0.0
var _back_tex: Texture2D
var _back_mask: Texture2D
var _rays: Array = []             # 天光（神阶）：[面片, 材质, 落点]
var _bolts: Array = []            # 雷：{mi, mat, age, life}
var _slots: Array = []            # Slot
var _faces_n := 0
var _atlas_hot := 0.0
var _orbs: Array = []
var _orb_mats := {}
var _snd_last := -100000
var _hero_root: Node3D
var _hero: VoxelHero
var _rig: Rig
var _blade := false
var _rest_q := Quaternion.IDENTITY
var _levit := 0.0
# 镜头
var _shot := "idle"
var _c0 := [Vector3(0.0, 2.2, 10.5), Vector3(0.0, 3.0, 0.0), 50.0]
var _c1 := [Vector3(0.0, 2.2, 10.5), Vector3(0.0, 3.0, 0.0), 50.0]
var _cu := 1.0
var _cdur := 1.0
var _cam_shake := 0.0
var _par := Vector2.ZERO
var _orbit := 0.0                 # 神阶特写时绕着卡慢慢转一点
var _fov_kick := 0.0              # 镜头猛推一下（视角一缩再松回来）
var _zoom := 0.0                  # 直播 / 纪实片式的变焦：视角额外加减多少度（一根带过冲的弹簧：猛拉一下、收住）
var _zoom_to := 0.0
var _zoom_v := 0.0
var _hand := 0.0                  # 手持晃动有多大（0 = 架在脚架上）
var _hand_to := 0.0
var _fl := {}                     # 跟拍（cam_follow）：{t, dur, k0, k2, j, look, side}
var _cur: Array = [Vector3(0.0, 2.2, 10.5), Vector3(0.0, 3.0, 0.0), 50.0]      # 这一帧镜头实际在哪（不算飘 / 抖）
# 天象（现在的值 / 要去的值）
var _sk := {"omen_k": 0.0, "storm_k": 0.0, "rift_k": 0.0, "aurora_k": 0.0, "tint_k": 0.0, "dim_k": 0.0, "ring_k": 0.3, "glow_k": 0.0, "calm": 1.0, "night": 0.18}
var _sk_to := {"omen_k": 0.0, "storm_k": 0.0, "rift_k": 0.0, "aurora_k": 0.0, "tint_k": 0.0, "dim_k": 0.0, "ring_k": 0.3, "glow_k": 0.0, "calm": 1.0, "night": 0.18}
var _col := {"omen": Color(0.82, 0.88, 1.0), "aur_a": Color(0.6, 0.7, 1.0), "aur_b": Color(0.7, 0.8, 1.0), "tint": Color(1, 1, 1), "ring": Color(0.55, 0.66, 1.0)}
var _col_to := {"omen": Color(0.82, 0.88, 1.0), "aur_a": Color(0.6, 0.7, 1.0), "aur_b": Color(0.7, 0.8, 1.0), "tint": Color(1, 1, 1), "ring": Color(0.55, 0.66, 1.0)}
var _bolt_k := 0.0
var _hint_k := 0.0
var _hint_tier := 0
var _spin_acc := 0.0
var _ring_rot := 0.0
var _glow_at := Vector2.ZERO
var _rips: Array = []             # 涟漪 [x, z, t0, amp]（最多 8 个，循环用）
var _rip_i := 0
# 成片的空间波动
var _waves: Array = []            # [uv, age, life, strength, max_r]
var _bulge := 0.0
var _bulge_c := Vector2(0.5, 0.5)
var _chroma := 0.0
var _focus := 0.0
var _focus_to := 0.0
var _focus_j := -1
var _wash := Color(1, 1, 1)
var _wash_k := 0.0
var _wash_to := 0.0
# 粒子
var _pmax := 420
var _pn := 0
var _pp := PackedVector3Array()
var _pv := PackedVector3Array()
var _pl := PackedFloat32Array()
var _pml := PackedFloat32Array()
var _pc := PackedColorArray()
var _ps := PackedFloat32Array()
var _pk := PackedFloat32Array()
var _pg := PackedFloat32Array()
var _pd := PackedFloat32Array()
var _pt := PackedVector3Array()       # 往哪儿吸（_pf = 1 时）
var _pf := PackedFloat32Array()
var _pbuf := PackedFloat32Array()
var _mm: MultiMesh
var _mote_acc := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_priority = -10            # 比页先走：页拿到的卡的屏幕位置就是这一帧的
	_rng.randomize()
	card3d = not OS.get_cmdline_user_args().has("--card2d")


func _ready() -> void:
	if lite:
		_pmax = 220
	_noise = load(NOISE_PATH) as Texture2D
	_back_tex = load(BACK_ART) as Texture2D
	_back_mask = load(BACK_MASK) as Texture2D
	_quad = QuadMesh.new()
	_quad.size = Vector2(1.0, 1.0)
	_rest_q = Poses.blade_quat(Vector3(0.3, -0.9, -0.32).normalized(), Vector3(0.1, -1.0, 0.0).normalized())
	_build_world()
	_build_view()
	_build_rest()


## 剩下的一步步搭（每步之间出一帧）：网页 / 手机上每个着色器第一次画到都要现编一秒上下，一口气搭完整页会卡死好几秒；
## 分开搭，页上能显示「引星入界」的进度（桌面上六帧就过去了）
func _build_rest() -> void:
	# 2026-12-14：页的载入页（load_veil.gd）改成斜条扫入，扫的那半秒别抢帧——先等 hold_build 秒（页在载入页盖严时清零、提前放行）
	var hb0 := Time.get_ticks_msec()
	while hold_build > 0.0 and float(Time.get_ticks_msec() - hb0) * 0.001 < hold_build:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	var steps: Array = [_build_sky, _build_water, _build_fx, _build_parts, _build_hero, _prime]
	for i in steps.size():
		(steps[i] as Callable).call()
		build_step = i + 1
		await get_tree().process_frame
		if not is_inside_tree():
			return
	_apply_cam(0.0)
	built = true
	built_done.emit()


# ====================================================================
# 搭
# ====================================================================


static func _v3(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)


func _fx_mat(mode: int, prio := -2) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(SH_FX) as Shader
	m.set_shader_parameter("noise_tex", _noise)
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("k", 0.0)
	m.set_shader_parameter("seed", _rng.randf())
	m.render_priority = prio
	return m


func _fx_quad(mat: Material, parent: Node) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _quad
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 400.0
	parent.add_child(mi)
	return mi


func _build_world() -> void:
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = false
	_vp.msaa_3d = Viewport.MSAA_DISABLED if lite else Viewport.MSAA_2X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.gui_disable_input = true
	_vp.size = Vector2i(320, 180)
	add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.02, 0.05)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.66, 0.95)
	env.ambient_light_energy = 0.55
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	_world = Node3D.new()
	_vp.add_child(_world)
	# 灯：只照主角（别的都是不受光的）。主光从卡那边打过来（镜头里主角是逆光的剪影 + 一圈亮边），镜头这边一点补光
	_key_light = DirectionalLight3D.new()
	_key_light.basis = Basis.looking_at(Vector3(0.25, -0.5, 1.0).normalized(), Vector3.UP)
	_key_light.light_energy = 1.25
	_key_light.light_color = Color(0.8, 0.86, 1.0)
	_world.add_child(_key_light)
	var fill := DirectionalLight3D.new()
	fill.basis = Basis.looking_at(Vector3(-0.3, -0.35, -1.0).normalized(), Vector3.UP)
	fill.light_energy = 0.38
	fill.light_color = Color(0.62, 0.68, 1.0)
	_world.add_child(fill)
	_cam = Camera3D.new()
	_cam.near = 0.15
	_cam.far = 1600.0
	_cam.fov = 42.0
	_cam.cull_mask = 3
	_world.add_child(_cam)
	_cam.current = true
	# 镜像相机拍倒影（共用这个世界；不拍水面自己——水面在第 2 层）
	_refl = SubViewport.new()
	_refl.own_world_3d = false
	_refl.transparent_bg = false
	_refl.msaa_3d = Viewport.MSAA_DISABLED
	_refl.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_refl.gui_disable_input = true
	_refl.size = Vector2i(160, 90)
	_vp.add_child(_refl)
	_rcam = Camera3D.new()
	_rcam.near = 0.15
	_rcam.far = 1600.0
	_rcam.cull_mask = 1
	_refl.add_child(_rcam)
	_rcam.current = true
	for i in 8:
		_rips.append(Vector4(0.0, 0.0, -100.0, 0.0))
	# 卡面图集
	_atlas = SubViewport.new()
	_atlas.disable_3d = true
	_atlas.transparent_bg = true
	_atlas.gui_disable_input = true
	_atlas.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_atlas.size = Vector2i(450, 600)
	add_child(_atlas)


func _build_sky() -> void:
	# 天穹
	var sm := SphereMesh.new()
	sm.radius = 900.0
	sm.height = 1800.0
	sm.radial_segments = 32
	sm.rings = 16
	_sky = MeshInstance3D.new()
	_sky.mesh = sm
	_sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sky.extra_cull_margin = 4000.0
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = load(SH_SKY) as Shader
	_sky_mat.set_shader_parameter("star_tex", load(STAR_PATH))
	_sky_mat.set_shader_parameter("noise_tex", _noise)
	# 银河：从左下（方位 −50°、仰角 6°）斜着升到右上（方位 +35°、仰角 38°），待机镜头里正好横过半边天，异象就开在它上面
	var ma := Vector3(-0.762, 0.105, -0.639).normalized()
	var mn := ma.cross(Vector3(0.452, 0.616, -0.645).normalized()).normalized()
	_sky_mat.set_shader_parameter("mw_n", mn)
	_sky_mat.set_shader_parameter("mw_a", ma)
	_sky_mat.set_shader_parameter("mw_b", mn.cross(ma).normalized())
	_sky_mat.set_shader_parameter("neb_dir", Vector3(0.72, 0.42, -0.55).normalized())
	var ox := Vector3.UP.cross(OMEN_DIR).normalized()
	_sky_mat.set_shader_parameter("omen_dir", OMEN_DIR.normalized())
	_sky_mat.set_shader_parameter("omen_x", ox)
	_sky_mat.set_shader_parameter("omen_y", OMEN_DIR.normalized().cross(ox).normalized())
	_sky_mat.set_shader_parameter("hor_col", _v3(HOR))
	_sky.material_override = _sky_mat
	_world.add_child(_sky)


func _build_water() -> void:
	# 水面
	var pm := PlaneMesh.new()
	pm.size = Vector2(2600.0, 2600.0)
	var water := MeshInstance3D.new()
	water.mesh = pm
	water.layers = 2
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_water_mat = ShaderMaterial.new()
	_water_mat.shader = load(SH_WATER) as Shader
	_water_mat.set_shader_parameter("refl_tex", _refl.get_texture())
	_water_mat.set_shader_parameter("noise_tex", _noise)
	_water_mat.set_shader_parameter("ring_tex", UiStyle.tex("meta_ring"))
	_water_mat.set_shader_parameter("hor_col", _v3(HOR))
	_water_mat.set_shader_parameter("rip_n", 4 if lite else 8)
	water.material_override = _water_mat
	_world.add_child(water)


func _build_fx() -> void:
	# （第一轮在远处地平线上立过一根通天的光柱；用户：「场景远处有一道光柱，我不需要不好看」——拿掉了）
	# 主角脚下往上涌的一团光（蓄力）：又宽又柔、往上很快淡没，不是细细的一道
	_beam_mat = _fx_mat(1, -3)
	_beam_mat.set_shader_parameter("p0", 0.92)
	_beam_mat.set_shader_parameter("p1", 3.0)
	_beam_mat.set_shader_parameter("soft", 1.0)
	_beam = _fx_quad(_beam_mat, _world)
	_beam.transform = Transform3D(Basis.from_scale(Vector3(3.4, 46.0, 1.0)), Vector3(0.0, 23.0, 0.0))
	_beam.visible = false
	# 天光（神阶：从天门垂下来的四扇）
	var top := OMEN_DIR.normalized() * 230.0
	for i in 4:
		var m := _fx_mat(4, -4)
		m.set_shader_parameter("col", Vector3(1.0, 0.8, 0.42))
		var q := _fx_quad(m, _world)
		q.visible = false
		_rays.append([q, m, Vector3(lerpf(-16.0, 16.0, float(i) / 3.0), 0.0, -5.0 + 3.0 * float(i % 2)), top])
	# 雷（四条轮着用）
	for i in 4:
		var bm := _fx_mat(5, 1)
		var bi := MeshInstance3D.new()
		bi.mesh = ImmediateMesh.new()
		bi.material_override = bm
		bi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bi.extra_cull_margin = 400.0
		bi.visible = false
		_world.add_child(bi)
		_bolts.append({"mi": bi, "mat": bm, "age": 1.0, "life": 0.0, "col": Color.WHITE})


func _build_hero() -> void:
	var def := HeroDefs.def_of(Profile.hero())
	if def.is_empty():
		def = HeroDefs.def_of(HeroDefs.DEFAULT)
	_hero_root = Node3D.new()
	_world.add_child(_hero_root)
	_hero = VoxelHero.new({}, true, false, Profile.realm(), HeroSkin.hero_key(str(def.get("skin", ""))))
	_hero_root.add_child(_hero)
	_blade = bool(def.get("blade_always", false))
	var weapon: Node3D
	if _blade:
		var gc: Color = def.get("sword_glow", Color(0.6, 0.8, 1.0))
		weapon = preload("res://scripts/blade_flow.gd").make(gc, Profile.realm())
		var bmat := weapon.get_meta("blade_mat") as StandardMaterial3D
		if bmat != null:
			bmat.albedo_color = def.get("sword_col", Color(0.86, 0.9, 0.95)) as Color
			bmat.emission_energy_multiplier = 0.9
	else:
		weapon = Node3D.new()
	_rig = Rig.new(_hero, weapon, 1.0, -0.375, preload("res://scripts/blade_flow.gd").tip_of(weapon))
	var pmap: Variant = def.get("pose_map", {})
	if pmap is Dictionary:
		_rig.remap = pmap
	var idle := str(_rig.remap.get("f_idle", "f_idle"))
	if Poses.has_def(idle):
		_rig.snap(Poses.get_pose(idle))
	_tick_hero(0.0)


func _build_parts() -> void:
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.use_custom_data = true
	_mm.mesh = _quad
	_mm.instance_count = _pmax
	_mm.visible_instance_count = 0
	_mm.custom_aabb = AABB(Vector3(-600, -50, -600), Vector3(1200, 600, 1200))
	var mat := ShaderMaterial.new()
	mat.shader = load(SH_PART) as Shader
	mat.set_shader_parameter("spark_tex", load(SPARK_PATH))
	mat.render_priority = 2
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world.add_child(mi)
	_pp.resize(_pmax)
	_pv.resize(_pmax)
	_pl.resize(_pmax)
	_pml.resize(_pmax)
	_pc.resize(_pmax)
	_ps.resize(_pmax)
	_pk.resize(_pmax)
	_pg.resize(_pmax)
	_pd.resize(_pmax)
	_pt.resize(_pmax)
	_pf.resize(_pmax)
	_pbuf.resize(_pmax * 20)
	# 一开场水面上就飘着些光点
	for i in (16 if lite else 30):
		_spawn_mote(_rng.randf())


func _build_view() -> void:
	_view = ColorRect.new()
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pm = ShaderMaterial.new()
	_pm.shader = load(SH_PRESENT) as Shader
	_pm.set_shader_parameter("scene_tex", _vp.get_texture())
	_view.material = _pm
	add_child(_view)


## 着色器 / 材质先在镜头里画一小块（手机网页上第一次用到才现编，别卡在卡落下来那一下）：卡的着色器、供品的贴图片
func _prime() -> void:
	var box := Node3D.new()
	_world.add_child(box)
	var m := _back_mat()
	m.set_shader_parameter("alpha", 0.02)
	_set_back(m, 4)
	var q := _fx_quad(m, box)
	q.transform = Transform3D(Basis.from_scale(Vector3(0.05, 0.05, 0.05)), Vector3(0.0, 2.2, 2.0))
	for k: String in KEYS:
		var oq := _fx_quad(_orb_mat(k), box)
		oq.transform = Transform3D(Basis.from_scale(Vector3(0.03, 0.03, 0.03)), Vector3(0.3, 2.2, 2.0))
	var em := StandardMaterial3D.new()
	em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var eq := _fx_quad(em, box)
	eq.transform = Transform3D(Basis.from_scale(Vector3(0.02, 0.02, 0.02)), Vector3(-0.3, 2.2, 2.0))
	var pf: Control = Card.new()
	pf.size = Vector2(Card.W0, Card.H0)
	pf.set("hover_tilt", false)
	pf.set("idle", false)
	pf.set("shadow", 0.0)
	_atlas.add_child(pf)
	pf.position = (CELL - pf.size) * 0.5
	pf.call("set_card", _rand_id(4), false)
	_atlas.render_target_update_mode = SubViewport.UPDATE_ONCE
	if card3d:
		# 立体卡的几个着色器也在这儿先画一小块（不然第一次揭晓那一下才现编，量到过一帧 200 毫秒）
		var pc: Node3D = Card3D.new()
		box.add_child(pc)
		pc.call("setup", lite, true)
		pc.call("set_card", _rand_id(4), false)
		pc.call("set_state", true, 2, true, 3, false)
		pc.transform = Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0)).scaled(Vector3(0.05, 0.05, 0.05)), Vector3(0.6, 2.2, 2.0))
		pc.set("alpha", 0.9)          # 半透明：只画灵丹的软边那一遍……
		pc.call("tick", 0.016, _cam.global_position)
		var pc2: Node3D = Card3D.new()      # ……不透明的那一遍另起一张
		box.add_child(pc2)
		pc2.call("setup", lite, true)
		pc2.call("set_card", _rand_id(4), false)
		pc2.transform = Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0)).scaled(Vector3(0.05, 0.05, 0.05)), Vector3(0.9, 2.2, 2.0))
		pc2.call("tick", 0.016, _cam.global_position)
	# （直接连到它们自己的 queue_free：页先关掉时这两样已经没了，连接跟着没，不会报「闭包抓着的东西已释放」）
	var tm := get_tree().create_timer(1.5, true, false, true)
	tm.timeout.connect(box.queue_free)
	tm.timeout.connect(pf.queue_free)


## 画面大小变了：3D 小视口按实际像素开（手机档最多 720 线），倒影小一半
func layout_stage(us: Vector2, _content: Rect2) -> void:
	size = us
	_view.size = us
	var px := us * get_global_transform_with_canvas().get_scale()
	var vp0 := get_viewport()
	if vp0 != null:
		px *= vp0.get_final_transform().get_scale()
	var cap := 720.0 if lite else 1440.0
	if px.y > cap:
		px *= cap / px.y
	var want := Vector2i(maxi(int(roundf(px.x)), 64), maxi(int(roundf(px.y)), 36))
	if _vp.size != want:
		_vp.size = want
		var rk := 0.42 if lite else 0.5
		_refl.size = Vector2i(maxi(int(roundf(px.x * rk)), 32), maxi(int(roundf(px.y * rk)), 18))
	_pm.set_shader_parameter("aspect", us.x / maxf(us.y, 1.0))
	if not _slots.is_empty():
		_c1 = _shot_of(_shot)
		_cu = 1.0
		_fit_atlas()


# ====================================================================
# 每帧
# ====================================================================


func _process(dt: float) -> void:
	if not built:
		return
	dt = minf(dt, 0.05)
	_T += dt
	_frame += 1
	var sdt := dt * speed
	_apply_cam(sdt)
	_tick_sky(sdt)
	_tick_hero(dt)
	_tick_orbs(dt)
	for s: Slot in _slots:
		_tick_slot(s, sdt)
	_tick_bolts(sdt)
	_tick_motes(dt)
	_tick_parts(sdt)
	_tick_present(sdt)
	_tick_atlas(dt)


func _ease(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	return u * u * u * (u * (u * 6.0 - 15.0) + 10.0)


func _apply_cam(dt: float) -> void:
	_cu = minf(_cu + dt / maxf(_cdur, 0.001), 1.0)
	var e := _ease(_cu)
	var pos: Vector3 = (_c0[0] as Vector3).lerp(_c1[0], e)
	var look: Vector3 = (_c0[1] as Vector3).lerp(_c1[1], e)
	var fov := lerpf(float(_c0[2]), float(_c1[2]), e)
	var roll := 0.0
	if _shot == "follow":
		var fp := _follow_pose(dt)
		pos = fp[0]
		look = fp[1]
		fov = float(fp[2])
		roll = float(fp[3])
	_cur = [pos, look, fov]
	_fov_kick = lerpf(_fov_kick, 0.0, 1.0 - exp(-5.0 * dt))
	fov -= _fov_kick
	# 第四轮（用户：「镜头fov迅速拉大，镜头左右晃动，模拟那种拍美剧直播的镜头拍摄手法」）：变焦走弹簧（约 0.2 秒到位、过冲一成再收住）
	_zoom_v += ((_zoom_to - _zoom) * 150.0 - _zoom_v * 15.0) * dt
	_zoom += _zoom_v * dt
	fov = clampf(fov + _zoom, 12.0, 112.0)
	# 三改（用户：「fov拉的还是不够远，再拉远一点」）：视角拉开的同时机位顺着视线往后退一截——光放大视角只是画面被撑开，退一步才有「拉远」的感觉
	# （只在水平方向退、再抬高一点：镜头是仰着的，顺着视线退会钻到水面底下）
	if _zoom > 0.0:
		var bk := Vector3(look.x - pos.x, 0.0, look.z - pos.z).normalized()
		pos += -bk * _zoom * 0.11 + Vector3(0.0, _zoom * 0.02, 0.0)
	_hand = lerpf(_hand, _hand_to, 1.0 - exp(-3.5 * dt))
	# 轻轻飘（待机 / 结果）+ 跟一点指针（待机）
	var dk := 1.0 if _shot == "idle" else (drift if _shot == "result" else 0.25)
	pos += Vector3(sin(_T * 0.23) * 0.22, sin(_T * 0.17 + 1.0) * 0.07, 0.0) * dk
	var want := Vector2.ZERO
	if not busy and _shot == "idle" and size.x > 1.0:
		var mp := get_local_mouse_position() / size - Vector2(0.5, 0.5)
		want = mp.clamp(Vector2(-0.5, -0.5), Vector2(0.5, 0.5))
	_par = _par.lerp(want, 1.0 - exp(-2.5 * dt))
	pos += Vector3(_par.x * 0.7, -_par.y * 0.3, 0.0)
	if _shot == "god" and _focus_j >= 0 and _focus_j < _slots.size():
		_orbit += dt * 0.11
		var c: Vector3 = (_slots[_focus_j] as Slot).rest
		var rel := pos - c
		pos = c + rel.rotated(Vector3.UP, sin(_orbit) * 0.2)
	if _cam_shake > 0.0:
		_cam_shake = maxf(_cam_shake - dt * 2.6, 0.0)
		var a := _cam_shake * _cam_shake * 0.16
		pos += Vector3(_rng.randf_range(-a, a), _rng.randf_range(-a, a), 0.0)
		look += Vector3(_rng.randf_range(-a, a), _rng.randf_range(-a, a), 0.0) * 1.6
	if _hand > 0.002:
		# 手持：主要是左右晃（几个不成倍数的慢波叠起来，不是随机抖），带一点点上下和侧倾；长焦时角度收小（不然画面甩得太厉害）
		var ht := _T
		var hk := _hand * clampf(fov / 56.0, 0.4, 1.4)
		var hy := (sin(ht * 2.1) * 0.55 + sin(ht * 4.3 + 1.3) * 0.3 + sin(ht * 8.7 + 0.5) * 0.15) * 0.085 * hk
		var hp := (sin(ht * 2.6 + 0.7) * 0.55 + sin(ht * 5.1) * 0.3 + sin(ht * 9.6 + 2.0) * 0.15) * 0.03 * hk
		var hd := look - pos
		var hr := hd.cross(Vector3.UP).normalized()
		look = pos + hd.rotated(Vector3.UP, hy).rotated(hr, hp)
		pos += hr * sin(ht * 1.7 + 0.9) * 0.16 * _hand
		roll += sin(ht * 1.5 + 0.4) * 0.02 * _hand
	_cam.fov = fov
	var cb := Basis.looking_at(look - pos, Vector3.UP)
	if roll != 0.0:
		cb = cb * Basis(Vector3(0.0, 0.0, 1.0), roll)
	_cam.global_transform = Transform3D(cb, pos)
	if _sky == null:
		return
	# 镜像相机：位置、三根轴都对水面（y = 0）镜像，再把上方向反过来（保持右手系；图是上下颠倒的，水面着色器里翻回来）
	var xf := _cam.global_transform
	var bx := xf.basis.x
	var by := xf.basis.y
	var bz := xf.basis.z
	_rcam.fov = fov
	_rcam.global_transform = Transform3D(Basis(Vector3(bx.x, -bx.y, bx.z), -Vector3(by.x, -by.y, by.z), Vector3(bz.x, -bz.y, bz.z)), Vector3(pos.x, -pos.y, pos.z))
	_sky.global_position = pos


## 现在镜头在哪（换镜头从这儿接着走）
func _cam_now() -> Array:
	if _shot == "follow":
		return _cur.duplicate()
	var e := _ease(_cu)
	return [(_c0[0] as Vector3).lerp(_c1[0], e), (_c0[1] as Vector3).lerp(_c1[1], e), lerpf(float(_c0[2]), float(_c1[2]), e)]


## 跟拍（第三轮，用户：「卡片从黑洞飞出来的时候，有个跟随的运镜效果，一种异宝出世的既视感……运镜效果一定要高品质」）。
## 一个长镜头，从现在的机位（仰头看天）走到结果机位，眼睛一直咬着第 j 张卡：
##   ① 推：视角从广角收成长焦，天门连同里面那一点光顶到画面正中
##   ② 甩：卡冲出来的那一下它比镜头快——先冲出画面中心、镜头再追上去（跟拍的「追」靠这点滞后）；视角同时放开，速度感出来
##   ③ 摇臂：机位升起来、往卡来的反方向荡出去一截再荡回来（背景——天 / 地平线 / 水面 / 主角——从卡后面横着扫过去，卡始终在画面里），带一点侧倾
##   ④ 收：卡越飞越慢，视角再收回长焦、机位落到结果机位上，侧倾回正
## dur = 整段多长（从调用起算，含卡出发前那一小段）。演完自己变回 result 镜头
func cam_follow(dur: float, j := 0, launch_t := -1.0) -> void:
	var k0 := _cam_now()
	var k2 := _shot_result()
	var side := 1.0
	if j >= 0 and j < _slots.size():
		var s: Slot = _slots[j]
		side = -signf(s.b1.x - s.rest.x) if absf(s.b1.x - s.rest.x) > 0.01 else 1.0
	# 直播式变焦这会儿加在视角上的那一截并进起点里（之后的视角全由跟拍自己走）
	k0[2] = clampf(float(k0[2]) + _zoom, 12.0, 112.0)
	if _zoom > 0.0:
		# 退出去的那一截也并进起点（不然找焦那一下机位会跳）
		var kb := Vector3((k0[1] as Vector3).x - (k0[0] as Vector3).x, 0.0, (k0[1] as Vector3).z - (k0[0] as Vector3).z).normalized()
		k0[0] = (k0[0] as Vector3) - kb * _zoom * 0.11 + Vector3(0.0, _zoom * 0.02, 0.0)
	_zoom = 0.0
	_zoom_to = 0.0
	_zoom_v = 0.0
	_fl = {"t": 0.0, "dur": maxf(dur, 0.2), "k0": k0, "k2": k2, "j": j, "look": k0[1], "side": side,
			"ul": (launch_t / maxf(dur, 0.2)) if launch_t > 0.0 else 0.17}
	_shot = "follow"
	_focus_j = -1
	_c0 = k2
	_c1 = k2
	_cu = 1.0
	_cdur = 0.01
	_cur = k0.duplicate()


## 直播式的开场（第四轮）：视角猛地拉大 wide 度、机位开始左右晃（hand = 晃多大）
func live_open(wide := 20.0, hand := 1.0) -> void:
	_zoom_to = wide
	_hand_to = hand
	_hand = maxf(_hand, hand * 0.5)


## 变焦到（相对当前镜头的视角）加减 z 度；hand >= 0 时顺便改手持晃动的大小
func live_zoom(z: float, hand := -1.0) -> void:
	_zoom_to = z
	if hand >= 0.0:
		_hand_to = hand


## 跟拍这一帧的机位：[位置, 看哪, 视角, 侧倾]
## 第四轮（用户：「聚焦黑洞中飞出来的卡片，卡片可以稍等1秒后飞出，镜头跟随卡片飞出来的轨迹慢慢恢复，需要看到卡片飞行的轨迹和运动路线」）：
##   ① 找焦：视角从广角猛推成长焦（过头一点再收住，像摄影师在找焦），天门连同里面那张卡顶到画面正中；手上还在微微晃
##   ② 等：卡在天门里越来越亮，镜头架着不动（长焦上轻轻呼吸）
##   ③ 追：卡冲出来的那一下比镜头快——先甩出画面中心，镜头滞后着追；视角同时慢慢放开，卡走的这一路（拖尾）都在画面里
##   ④ 收：机位沿一条弧摇到结果机位，视角收回结果画面，手稳下来
func _follow_pose(dt: float) -> Array:
	_fl["t"] = float(_fl["t"]) + dt
	var tt := float(_fl["t"])
	var u := clampf(tt / float(_fl["dur"]), 0.0, 1.0)
	var ul := clampf(float(_fl.get("ul", 0.17)), 0.02, 0.8)
	var v := clampf((u - ul) / (1.0 - ul), 0.0, 1.0)          # 卡冲出来以后这一段走了多少
	var k0: Array = _fl["k0"]
	var k2: Array = _fl["k2"]
	var side := float(_fl["side"])
	var single := _slots.size() <= 1
	var p0: Vector3 = k0[0]
	var p2: Vector3 = k2[0]
	# 机位：卡出来之前架在原地；出来以后沿一条弧（升高 + 往侧面荡出去）摇到结果机位
	var ctrl := (p0 + p2) * 0.5 + Vector3(side * (4.8 if single else 5.8), 5.4 if single else 6.2, 1.1)
	var ep := _ease(v)
	var pos := p0.lerp(ctrl, ep).lerp(ctrl.lerp(p2, ep), ep)
	# 看哪：咬着卡走；后半程让到结果画面的构图上
	var tgt: Vector3 = k2[1]
	var card_d := 12.0            # 卡离镜头多远（视角跟着它放开）
	var j := int(_fl["j"])
	if j >= 0 and j < _slots.size():
		var s: Slot = _slots[j]
		var cp := s.rest
		if s.mode == "wait":
			cp = s.b0
		elif s.mode == "fall":
			cp = s.global_position
		card_d = cp.distance_to(pos)
		if single:
			tgt = cp + ((k2[1] as Vector3) - s.rest) * smoothstep(0.45, 1.0, v)
		else:
			tgt = cp.lerp(k2[1], smoothstep(0.45, 0.9, v))
	# 找焦那一下甩得快；卡刚冲出来时故意慢半拍（它先跑出画面中心，轨迹才看得出来），之后越咬越紧
	var rate := 14.0 if v <= 0.0 else lerpf(3.6, 11.5, smoothstep(0.0, 0.55, v))
	var lk: Vector3 = (_fl["look"] as Vector3).lerp(tgt, 1.0 - exp(-rate * dt))
	_fl["look"] = lk
	var look := lk.lerp(k2[1], smoothstep(0.9, 1.0, v))
	# 视角
	var f0 := float(k0[2])
	var f2 := float(k2[2])
	var f_in := 24.0 if single else 30.0
	var f_mid := 56.0 if single else 62.0          # 三改：卡飞到跟前时视角放得更开（掠过镜头那一下背景被撑开）
	var fov := f2
	if v <= 0.0:
		var x := clampf(tt / 0.34, 0.0, 1.0)
		var back := 1.0 + 2.2 * pow(x - 1.0, 3.0) + 1.2 * pow(x - 1.0, 2.0)          # 过头一点再回来
		fov = lerpf(f0, f_in, back) + sin(tt * 5.2) * 0.45 * smoothstep(0.34, 0.7, tt)
	else:
		# 二改：卡还远的时候一直用长焦咬着它（看得见它从天门那么远的地方过来、越来越大），飞近了视角才跟着放开（背景一下子铺开：纵深和速度都在这儿），落位前收到结果画面
		var near := 1.0 - smoothstep(12.0, 80.0, card_d)
		fov = lerpf(lerpf(f_in, f_mid, near), f2, _ease(clampf((v - 0.62) / 0.38, 0.0, 1.0)))
	# 手持：等卡时晃得小，卡出来那一下大一点，之后一路收，落位时稳住
	_hand_to = 0.5 if v <= 0.0 else lerpf(0.9, 0.0, smoothstep(0.05, 0.85, v))
	var roll := side * 0.07 * sin(PI * clampf(v * 1.2, 0.0, 1.0)) * (1.0 - v) * 2.0
	if u >= 1.0:
		_shot = "result"
		_fl = {}
		_hand_to = 0.0
		return [p2, k2[1], f2, 0.0]
	return [pos, look, fov, roll]


## 换镜头：idle 待机 / sky 仰头看天 / result 看卡 / god 第 j 张的特写。dur 秒缓过去
func cam_shot(shot: String, dur := 1.0, j := -1) -> void:
	_c0 = _cam_now()
	_shot = shot
	if shot == "god" or shot == "lean":
		_focus_j = j
		_orbit = 0.0
	_c1 = _shot_of(shot)
	_cu = 0.0 if dur > 0.01 else 1.0
	_cdur = maxf(dur, 0.01)
	if shot != "sky" and shot != "gate":
		# 直播式的变焦 / 手持只属于仰头看天那一段：换到别的镜头就收掉
		_zoom_to = 0.0
		_hand_to = 0.0


func _shot_of(shot: String) -> Array:
	match shot:
		"sky":
			return [Vector3(0.0, 1.25, 6.8), Vector3(0.0, 9.6, -14.0), 56.0]
		"gate":
			# 第四轮：和 sky 同一个机位，镜头对正天门（异象的正中）
			return [Vector3(0.0, 1.25, 6.8), Vector3(0.0, 1.25, 6.8) + OMEN_DIR.normalized() * 30.0, 56.0]
		"result":
			return _shot_result()
		"god":
			if _focus_j >= 0 and _focus_j < _slots.size():
				var s: Slot = _slots[_focus_j]
				var nrm := Vector3(sin(s.rest_yaw), 0.0, cos(s.rest_yaw))
				return [s.rest + nrm * 4.3 + Vector3(0.0, -0.3, 0.0), s.rest + Vector3(0.0, 0.1, 0.0), 38.0]
		"lean":
			# 凑近一点看第 j 张（它在收速 / 吊胃口）：从结果镜头往它那边探过去一截
			if _focus_j >= 0 and _focus_j < _slots.size():
				var s2: Slot = _slots[_focus_j]
				var r := _shot_result()
				if _slots.size() <= 1:
					return [(r[0] as Vector3).lerp(s2.rest, 0.16), (r[1] as Vector3).lerp(s2.rest, 0.55), float(r[2]) - 3.0]
				var n2 := Vector3(sin(s2.rest_yaw), 0.0, cos(s2.rest_yaw))
				var gp := s2.rest + n2 * 5.4 + Vector3(0.0, -0.1, 0.0)
				return [(r[0] as Vector3).lerp(gp, 0.5), (r[1] as Vector3).lerp(s2.rest, 0.7), lerpf(float(r[2]), 38.0, 0.5)]
	return [Vector3(0.0, 2.2, 10.5), Vector3(0.0, 3.0, 0.0), 50.0]


func _asp() -> float:
	return float(_vp.size.x) / maxf(float(_vp.size.y), 1.0)


## 假想镜头在 pos 看 look 时，世界里一点落在画面哪（x / y = −1..1，z = 多远）
func _proj(pos: Vector3, look: Vector3, fov: float, w: Vector3) -> Vector3:
	var l := Basis.looking_at(look - pos, Vector3.UP).inverse() * (w - pos)
	var d := maxf(-l.z, 0.01)
	var th := tan(deg_to_rad(fov) * 0.5)
	return Vector3(l.x / (d * th * _asp()), l.y / (d * th), d)


## 结果画面：单抽 = 正对着卡（卡在画面正中，名字 / 印章 / 说明在卡右边，主角的头顶在正下方）；
## 多抽 = 正对着那道弧，往后退到所有卡（连同底下的印章）都进画面为止
func _shot_result() -> Array:
	var n := _slots.size()
	if n <= 1:
		return [ONE_CAM, ONE_LOOK, ONE_FOV]
	var rows := 1 if n <= 5 else 2
	var h := 2.75 if rows == 1 else 3.0
	var look := Vector3(0.0, 2.6 if rows == 1 else 3.3, -ARC_R)
	var z := 4.8
	for _i in 40:
		var ok := true
		for s: Slot in _slots:
			for q: Vector3 in [Vector3(-0.7, 0.98, 0.0), Vector3(0.7, 0.98, 0.0), Vector3(-0.7, -1.4, 0.0), Vector3(0.7, -1.4, 0.0)]:
				var p := _proj(Vector3(0.0, h, z), look, 42.0, s.rest + Basis(Vector3.UP, s.rest_yaw) * q)
				if absf(p.x) > 0.9 or p.y > 0.8 or p.y < -0.66:
					ok = false
		if ok:
			break
		z += 0.3
	return [Vector3(0.0, h, z), look, 42.0]


## 世界坐标 → 页坐标
func to_page(w: Vector3) -> Vector2:
	var p := _cam.unproject_position(w)
	return p / Vector2(_vp.size) * size


func _uv_of(w: Vector3) -> Vector2:
	return _cam.unproject_position(w) / Vector2(_vp.size)


## 第 j 张卡在页上的四个角（左上、右上、右下、左下；只算卡本身，不算光晕）
func card_quad(j: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	if j < 0 or j >= _slots.size():
		return out
	var s: Slot = _slots[j]
	var xf := s.spinner.global_transform
	for q: Vector2 in [Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		out.append(to_page(xf * Vector3(q.x * CARD_W * 0.5, q.y * CARD_H * 0.5, 0.0)))
	return out


## 第 j 张卡静置时在页上的框（中心和大小按静置位置算，不跟着弹 / 晃）
func card_rect(j: int) -> Rect2:
	if j < 0 or j >= _slots.size():
		return Rect2()
	var s: Slot = _slots[j]
	var b := Basis(Vector3.UP, s.rest_yaw)
	var a := to_page(s.rest + b * Vector3(-CARD_W * 0.5, CARD_H * 0.5, 0.0))
	var c := to_page(s.rest + b * Vector3(CARD_W * 0.5, -CARD_H * 0.5, 0.0))
	return Rect2(a, c - a).abs()


## 第 j 张卡在结果画面（镜头走到位以后）里的框——镜头还在路上时也能先知道名字 / 印章该摆哪
func card_rect_final(j: int) -> Rect2:
	if j < 0 or j >= _slots.size():
		return Rect2()
	var s: Slot = _slots[j]
	var sh := _shot_result()
	var b := Basis(Vector3.UP, s.rest_yaw)
	var a := _proj(sh[0], sh[1], float(sh[2]), s.rest + b * Vector3(-CARD_W * 0.5, CARD_H * 0.5, 0.0))
	var c := _proj(sh[0], sh[1], float(sh[2]), s.rest + b * Vector3(CARD_W * 0.5, -CARD_H * 0.5, 0.0))
	var pa := Vector2(a.x * 0.5 + 0.5, 0.5 - a.y * 0.5) * size
	var pc := Vector2(c.x * 0.5 + 0.5, 0.5 - c.y * 0.5) * size
	return Rect2(pa, pc - pa).abs()


## 天上异象的正中（世界坐标；空间波动从这儿推开）
func omen_world() -> Vector3:
	return OMEN_DIR.normalized() * 150.0


func card_center(j: int) -> Vector2:
	if j < 0 or j >= _slots.size():
		return size * 0.5
	return to_page((_slots[j] as Slot).global_position)


func card_world(j: int) -> Vector3:
	if j < 0 or j >= _slots.size():
		return Vector3.ZERO
	return (_slots[j] as Slot).rest


func card_mode(j: int) -> String:
	if j < 0 or j >= _slots.size():
		return ""
	return (_slots[j] as Slot).mode


func card_count() -> int:
	return _slots.size()


## 页上一点点在哪张卡上（结果页点卡）：−1 = 没点着
func pick_card(p: Vector2) -> int:
	for j in _slots.size():
		if (_slots[j] as Slot).mode == "rest" and card_rect(j).grow(4.0).has_point(p):
			return j
	return -1


# ====================================================================
# 天象
# ====================================================================


## 天上的异象换成哪一阶的（k = 涡旋开多少，0 = 收掉）
func set_omen(tier: int, k: float) -> void:
	tier = clampi(tier, 0, 4)
	var d: Dictionary = SKY[tier]
	_sk_to["omen_k"] = k
	_sk_to["storm_k"] = float(d["storm"]) * minf(k * 1.2, 1.0)
	_sk_to["aurora_k"] = float(d["aur"]) * minf(k * 1.2, 1.0)
	_sk_to["tint_k"] = float(d["tint"]) * minf(k, 1.0)
	if k > 0.0:
		_col_to["omen"] = d["col"]
		_col_to["aur_a"] = d["a"]
		_col_to["aur_b"] = d["b"]
		_col_to["tint"] = (d["col"] as Color).lerp(Color.WHITE, 0.35)
		_col_to["ring"] = (d["col"] as Color).lerp(Color(0.55, 0.66, 1.0), 0.25)
	else:
		_col_to["ring"] = Color(0.55, 0.66, 1.0)
		_sk_to["rift_k"] = 0.0
		_sk_to["glow_k"] = 0.0


## 天门（神阶）开多少；水面跟着被照成金的
func set_rift(k: float) -> void:
	_sk_to["rift_k"] = k
	_sk_to["glow_k"] = k * 0.9


func set_sky(key: String, v: float) -> void:
	if _sk_to.has(key):
		_sk_to[key] = v


## 涡旋猛转一下 + 亮一下（异象升阶 / 卡出来的那一下）
func omen_kick(k := 1.0) -> void:
	_spin_acc += 2.6 * k
	_sk["omen_k"] = minf(float(_sk["omen_k"]) + 0.35 * k, 1.5)


## 打一下雷：云被照亮（要有雷云才看得出）；with_bolt = 天上再劈一道到远处水面
func thunder(with_bolt := true) -> void:
	_bolt_k = 1.0
	if with_bolt:
		var a := OMEN_DIR.normalized() * 150.0 + Vector3(_rng.randf_range(-30.0, 30.0), _rng.randf_range(-6.0, 10.0), 0.0)
		var b := Vector3(_rng.randf_range(-60.0, 60.0), 0.0, _rng.randf_range(-150.0, -60.0))
		bolt(a, b, _col["omen"], 0.26, 0.9)


## 卡变形态时闪过高阶：天上的极光跟着闪一下那一阶的颜色（「可能出现的卡」）
func sky_hint(tier: int) -> void:
	if tier >= _hint_tier or _hint_k < 0.2:
		_hint_tier = tier
		_hint_k = 1.0


func _tick_sky(dt: float) -> void:
	for k: String in _sk.keys():
		var rate := 2.4
		if k == "night":
			rate = 1.3
		elif k == "dim_k" or k == "ring_k":
			rate = 4.0
		elif k == "rift_k":
			rate = 2.0
		_sk[k] = lerpf(float(_sk[k]), float(_sk_to[k]), 1.0 - exp(-rate * dt))
	for k: String in _col.keys():
		_col[k] = (_col[k] as Color).lerp(_col_to[k], 1.0 - exp(-3.0 * dt))
	_bolt_k = maxf(_bolt_k - dt * 3.4, 0.0)
	_hint_k = maxf(_hint_k - dt * 2.2, 0.0)
	_spin_acc = lerpf(_spin_acc, 0.0, 1.0 - exp(-1.6 * dt))
	var ok := float(_sk["omen_k"])
	_sk_spin += dt * (0.45 + 1.5 * ok + _spin_acc + 3.5 * charge_k * charge_k)
	_ring_rot += dt * (0.1 + 0.9 * charge_k + 0.25 * ok)
	var m := _sky_mat
	m.set_shader_parameter("t", _T)
	m.set_shader_parameter("omen_k", ok)
	m.set_shader_parameter("omen_spin", _sk_spin)
	m.set_shader_parameter("omen_col", _v3(_col["omen"]))
	m.set_shader_parameter("storm_k", float(_sk["storm_k"]))
	m.set_shader_parameter("bolt_k", _bolt_k * (0.65 + 0.35 * sin(_T * 61.0)))
	m.set_shader_parameter("rift_k", float(_sk["rift_k"]))
	# 极光：异象本来的 + 卡变形态闪过的那一阶
	var hint_c: Color = (SKY[_hint_tier] as Dictionary)["col"]
	var hk := _hint_k * (0.35 + 0.18 * float(_hint_tier))
	var ak := maxf(float(_sk["aurora_k"]), hk)
	var mixk := clampf(hk / maxf(ak, 0.001), 0.0, 1.0) * (1.0 if hk > float(_sk["aurora_k"]) else 0.5)
	m.set_shader_parameter("aurora_k", ak)
	m.set_shader_parameter("aurora_a", _v3((_col["aur_a"] as Color).lerp(hint_c, mixk)))
	m.set_shader_parameter("aurora_b", _v3((_col["aur_b"] as Color).lerp(hint_c.lerp(Color.WHITE, 0.3), mixk)))
	m.set_shader_parameter("tint", _v3(_col["tint"]))
	m.set_shader_parameter("tint_k", float(_sk["tint_k"]))
	m.set_shader_parameter("dim_k", float(_sk["dim_k"]))
	var night := float(_sk["night"])
	var hor := _v3(HOR.lerp(HOR_NIGHT, night))
	m.set_shader_parameter("night", night)
	m.set_shader_parameter("hor_col", hor)
	var w := _water_mat
	w.set_shader_parameter("hor_col", hor)
	w.set_shader_parameter("t", _T)
	w.set_shader_parameter("tint", _v3(_col["tint"]))
	w.set_shader_parameter("tint_k", float(_sk["tint_k"]))
	w.set_shader_parameter("dim_k", float(_sk["dim_k"]))
	w.set_shader_parameter("ring_col", _v3((_col["ring"] as Color).lerp(KEY_COL["guhun"], boost * 0.5 * charge_k)))
	w.set_shader_parameter("ring_k", float(_sk["ring_k"]) * (1.0 + 0.12 * sin(_T * 1.7)) + 0.9 * charge_k)
	w.set_shader_parameter("ring_rot", _ring_rot)
	w.set_shader_parameter("glow_k", float(_sk["glow_k"]))
	w.set_shader_parameter("glow_at", _glow_at)
	w.set_shader_parameter("calm", float(_sk["calm"]) + 1.3 * charge_k)
	# 主角脚下的光柱
	_beam_d = lerpf(_beam_d, beam_k, 1.0 - exp(-5.0 * dt))
	_beam.visible = _beam_d > 0.004
	if _beam.visible:
		var bc := Color(0.8, 0.88, 1.0).lerp(_col["omen"], clampf(ok, 0.0, 1.0) * 0.8).lerp(KEY_COL["guhun"], boost * 0.45)
		_beam_mat.set_shader_parameter("col", _v3(bc))
		_beam_mat.set_shader_parameter("k", _beam_d * (0.9 + 0.1 * sin(_T * 9.0)))
		_beam_mat.set_shader_parameter("t", _T)
		var cp := _cam.global_position
		_beam.global_transform = Transform3D(Basis(Vector3.UP, atan2(cp.x, cp.z)) * Basis.from_scale(Vector3(3.4 + 2.2 * _beam_d, 46.0, 1.0)), Vector3(0.0, 23.0, 0.0))
	# 天光
	var rk := float(_sk["rift_k"])
	for r: Array in _rays:
		var q: MeshInstance3D = r[0]
		q.visible = rk > 0.02
		if q.visible:
			var top: Vector3 = r[3]
			var bot: Vector3 = (r[2] as Vector3) + Vector3(_glow_at.x * 0.4, 0.0, 0.0)
			var up := (top - bot).normalized()
			var mid := (top + bot) * 0.5
			var side := up.cross(_cam.global_position - mid).normalized()
			q.global_transform = Transform3D(Basis(side * 34.0, up * top.distance_to(bot), side.cross(up)), mid)
			(r[1] as ShaderMaterial).set_shader_parameter("k", rk * 0.5)
			(r[1] as ShaderMaterial).set_shader_parameter("t", _T)
	_key_light.light_color = Color(0.8, 0.86, 1.0).lerp(_col["omen"], clampf(ok, 0.0, 1.0) * 0.6)
	_key_light.light_energy = 1.25 + 0.9 * _bolt_k + 0.5 * rk


var _sk_spin := 0.0


## 水面上一圈涟漪（xz 世界坐标）
func ripple(at: Vector2, amp := 1.0) -> void:
	if _water_mat == null:
		return
	_rips[_rip_i] = Vector4(at.x, at.y, _T, amp)
	_rip_i = (_rip_i + 1) % (4 if lite else 8)
	var arr := PackedVector4Array()
	for v: Vector4 in _rips:
		arr.append(v)
	_water_mat.set_shader_parameter("rip", arr)


# ====================================================================
# 主角
# ====================================================================


func _tick_hero(dt: float) -> void:
	if _hero == null:
		return
	_levit = lerpf(_levit, charge_k, 1.0 - exp(-4.0 * dt))
	_hero_root.position.y = 0.42 * _levit + sin(_T * 2.1) * 0.03 * _levit
	_hero_root.rotation.y = sin(_T * 0.5) * 0.04
	_hero.animate(dt, 0.0, 0.0, false, _levit > 0.2)
	_rig.w_up_target = 0.0
	_rig.w_leg_target = 0.0
	_rig.update(dt)
	_rig.apply(dt)
	if _blade:
		var want := (_hero.global_basis.orthonormalized() * Basis(_rest_q)).get_rotation_quaternion()
		var now := _rig.holder.global_basis.orthonormalized().get_rotation_quaternion()
		_rig.holder.global_basis = Basis(now.slerp(want, clampf(1.0 - _rig.w_up * 1.5, 0.0, 1.0)))


# ====================================================================
# 供品：绕着主角转的材料光团
# ====================================================================


func _orb_mat(key: String) -> StandardMaterial3D:
	if _orb_mats.has(key):
		return _orb_mats[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.albedo_texture = Defs.mat_tex(key)
	m.disable_receive_shadows = true
	m.render_priority = 1
	_orb_mats[key] = m
	return m


func count_items(key := "") -> int:
	var n := 0
	for o: Dictionary in _orbs:
		if str(o["st"]) != "out" and (key == "" or str(o["key"]) == key):
			n += 1
	return n


func falling() -> int:
	var n := 0
	for o: Dictionary in _orbs:
		if str(o["st"]) == "fall" or str(o["st"]) == "wait":
			n += 1
	return n


## 该有几团：多了的一颗颗从天上落下来（animate），少了的升上去散掉
func set_counts(want: Dictionary, animate := true) -> void:
	if not built:
		return
	var cap := 9 if lite else 12
	var delay := 0.0
	for key: String in KEYS:
		var w := mini(int(want.get(key, 0)), cap if key != "guhun" else 6)
		var have := count_items(key)
		if w < have:
			var drop := have - w
			for i in range(_orbs.size() - 1, -1, -1):
				if drop <= 0:
					break
				var o: Dictionary = _orbs[i]
				if str(o["key"]) == key and str(o["st"]) != "out":
					o["st"] = "out"
					o["t"] = 0.0
					drop -= 1
		elif w > have:
			for i in w - have:
				_add_orb(key, delay if animate else 0.0, animate)
				if animate:
					delay += 0.07
	_respace()


func _add_orb(key: String, delay: float, animate: bool) -> void:
	var mi := _fx_quad(_orb_mat(key), _world)
	mi.scale = Vector3(0.52, 0.52, 0.52)
	mi.visible = not animate
	var o := {"key": key, "mi": mi, "st": "wait" if animate else "orbit", "t": -delay, "ang": _rng.randf() * TAU, "want": 0.0,
			"y": float(ORB_Y[key]) + (9.0 + _rng.randf_range(0.0, 3.0) if animate else 0.0), "vy": 0.0, "a": 1.0, "ph": _rng.randf() * TAU}
	_orbs.append(o)


## 同一圈的几团均匀排开
func _respace() -> void:
	for key: String in KEYS:
		var ring: Array = []
		for o: Dictionary in _orbs:
			if str(o["key"]) == key and str(o["st"]) != "out":
				ring.append(o)
		for i in ring.size():
			(ring[i] as Dictionary)["want"] = TAU * float(i) / float(maxi(ring.size(), 1))


func reset() -> void:
	consume()
	charge_k = 0.0
	beam_k = 0.0
	boost = 0.0
	busy = false
	placed_n = 0


## 供品化光了：全收掉
func consume() -> void:
	for o: Dictionary in _orbs:
		(o["mi"] as Node).queue_free()
	_orbs.clear()


func set_badges(_vals: Dictionary) -> void:
	pass


## 材料不够 / 历练中：镜头晃一下
func shake(amp := 0.5) -> void:
	_cam_shake = maxf(_cam_shake, amp)


func _tick_orbs(dt: float) -> void:
	for i in range(_orbs.size() - 1, -1, -1):
		var o: Dictionary = _orbs[i]
		var key := str(o["key"])
		var mi: MeshInstance3D = o["mi"]
		o["t"] = float(o["t"]) + dt
		var r := float(ORB_R[key])
		var base_y := float(ORB_Y[key])
		var ck := charge_k
		# 一圈一起转；每团慢慢挪到自己那一格
		var lead := _T * float(ORB_W[key]) * (1.0 + 7.0 * ck * ck)
		o["ang"] = lerp_angle(float(o["ang"]), float(o["want"]), 1.0 - exp(-3.0 * dt))
		var ang := float(o["ang"]) + lead
		var sc := 0.52
		match str(o["st"]):
			"wait":
				if float(o["t"]) >= 0.0:
					o["st"] = "fall"
					mi.visible = true
			"fall":
				o["vy"] = float(o["vy"]) - 26.0 * dt
				o["y"] = float(o["y"]) + float(o["vy"]) * dt
				if float(o["y"]) <= base_y:
					o["y"] = base_y
					o["st"] = "orbit"
					o["t"] = 0.0
					var at := Vector3(cos(ang) * r, 0.0, sin(ang) * r)
					ripple(Vector2(at.x, at.z), 0.3)
					burst3d(at + Vector3(0.0, base_y, 0.0), KEY_COL[key], 4, 1.6, 0.1, 1, 1.5)
					var now := Time.get_ticks_msec()
					if now - _snd_last >= 45 and shell != null:
						_snd_last = now
						var pitch: float = {"shougu": 0.78, "lingjing": 1.3, "guhun": 1.02}[key]
						shell.sfx("pickup", -12.0, pitch * _rng.randf_range(0.95, 1.07))
			"orbit":
				var settle := exp(-float(o["t"]) * 5.0)
				o["y"] = base_y + sin(_T * 1.6 + float(o["ph"])) * 0.09 - sin(float(o["t"]) * 16.0) * 0.25 * settle
			"out":
				o["y"] = float(o["y"]) + 9.0 * dt
				o["a"] = maxf(1.0 - float(o["t"]) / 0.4, 0.0)
				if float(o["t"]) >= 0.4:
					mi.queue_free()
					_orbs.remove_at(i)
					continue
		var y := float(o["y"])
		if ck > 0.0 and str(o["st"]) == "orbit":
			# 蓄力：越转越快、卷向正中、顺着光柱升上去、越来越小越亮
			r *= 1.0 - pow(ck, 1.3) * 0.9
			y += ck * ck * 15.0
			sc *= 1.0 - 0.6 * ck * ck
			if _rng.randf() < 0.35:
				emit(Vector3(cos(ang) * r, y, sin(ang) * r), Vector3(0.0, 1.5, 0.0), 0.5, Color(KEY_COL[key] as Color, 0.7), 0.12, 0)
		mi.position = Vector3(cos(ang) * r, y, sin(ang) * r)
		mi.scale = Vector3(sc, sc, sc)
		mi.transparency = 1.0 - float(o["a"])


# ====================================================================
# 卡
# ====================================================================


## 摆好这一次的卡（先都藏着，等 drop）：res = InheritStore.draw 的结果
func begin(res: Array) -> void:
	clear_cards()
	var n := res.size()
	var cols := mini(n, 5)
	var rows := int(ceil(float(n) / 5.0))
	_faces_n = n
	_atlas.size_2d_override = Vector2i(int(CELL.x) * cols, int(CELL.y) * rows)
	_atlas.size_2d_override_stretch = true
	var spots := _layout(n)
	for j in n:
		var s := Slot.new()
		s.j = j
		s.res = res[j]
		s.tier = int((res[j] as Dictionary)["tier"])
		s.rest = spots[j][0]
		s.rest_yaw = float(spots[j][1])
		s.ph = _rng.randf() * TAU
		_world.add_child(s)
		s.position = s.rest
		s.rotation.y = s.rest_yaw
		s.visible = false
		# 卡面（2D 的真卡，画在图集的一格里）
		var face: Control = Card.new()
		face.size = Vector2(Card.W0, Card.H0)
		face.set("hover_tilt", false)
		face.set("idle", false)
		face.set("show_badges", false)
		face.set("shadow", 0.0)
		face.set("hd", n == 1)
		_atlas.add_child(face)
		face.position = Vector2(float(j % 5) * CELL.x, float(j / 5) * CELL.y) + (CELL - face.size) * 0.5
		s.face = face
		s.spinner = Node3D.new()
		s.add_child(s.spinner)
		s.mf = ShaderMaterial.new()
		s.mf.shader = load(SH_CARD) as Shader
		s.mf.set_shader_parameter("tex", _atlas.get_texture())
		s.mf.set_shader_parameter("cell", Vector4(float(j % 5) / float(cols), float(j / 5) / float(rows), 1.0 / float(cols), 1.0 / float(rows)))
		s.mf.set_shader_parameter("premult", 1.0)
		s.mf.set_shader_parameter("seed", _rng.randf())
		s.fq = _fx_quad(s.mf, s.spinner)
		s.fq.transform = Transform3D(Basis.from_scale(Vector3(CARD_W * 1.5, CARD_H * 4.0 / 3.0, 1.0)), Vector3(0.0, 0.0, 0.022))
		if card3d:
			# 立体卡：平躺的卡（正面 +Y、卡顶 −Z）立起来朝 +Z，先藏着，flip() / finish() 时换上
			s.c3 = Card3D.new()
			s.spinner.add_child(s.c3)
			s.c3.call("setup", lite, n > 1)
			s.c3.transform = Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0)).scaled(Vector3(CARD_W, CARD_W, CARD_W)), Vector3(0.0, 0.0, 0.02))
			s.c3.visible = false
		# 卡背（背面一张；正面那一侧还有一张，收速时才露）
		s.mb = _back_mat()
		s.bq = _fx_quad(s.mb, s.spinner)
		s.bq.transform = Transform3D(Basis(Vector3.UP, PI) * Basis.from_scale(Vector3(CARD_W, CARD_H, 1.0)), Vector3(0.0, 0.0, -0.022))
		s.mb2 = _back_mat()
		s.bq2 = _fx_quad(s.mb2, s.spinner)
		s.bq2.transform = Transform3D(Basis.from_scale(Vector3(CARD_W, CARD_H, 1.0)), Vector3(0.0, 0.0, 0.022))
		s.bq2.visible = false
		var edge := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(CARD_W - 0.07, CARD_H - 0.07, 0.04)
		edge.mesh = bm
		s.me = StandardMaterial3D.new()
		s.me.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		edge.material_override = s.me
		edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s.spinner.add_child(edge)
		s.edge_n = edge
		s.mh = _fx_mat(0, -2)
		s.halo = _fx_quad(s.mh, s)
		s.mp = _fx_mat(1, -3)
		s.mp.set_shader_parameter("p0", 0.9)
		s.mp.set_shader_parameter("p1", 2.5)
		s.mp.set_shader_parameter("soft", 1.0)
		s.pillar = _fx_quad(s.mp, s)
		s.pillar.visible = false
		s.ms = _fx_mat(2, -1)
		s.streak = MeshInstance3D.new()
		s.streak.mesh = ImmediateMesh.new()
		s.streak.material_override = s.ms
		s.streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s.streak.extra_cull_margin = 400.0
		s.streak.visible = false
		_world.add_child(s.streak)      # 带子的顶点直接是世界坐标，不跟着卡转
		s.mr = _fx_mat(6, -2)
		s.mr.set_shader_parameter("p0", 0.12)
		s.rays = _fx_quad(s.mr, s)
		s.rays.visible = false
		_slots.append(s)
		_set_form(s, _rand_id(_vis_tier()), false)
		_set_side(s, 0, s.form_tier)
		_set_side(s, 1, s.form_tier)
		s.col = _tier_col(s.form_tier)
	_fit_atlas()
	_atlas_hot = 1.0


## 一份卡背材质（国风卡背 + 分色图；颜色由 _set_back 按品阶给）
func _back_mat() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(SH_CARD) as Shader
	m.set_shader_parameter("tex", _back_tex)
	m.set_shader_parameter("mask_tex", _back_mask)
	m.set_shader_parameter("premult", 0.0)
	m.set_shader_parameter("back_k", 1.0)
	m.set_shader_parameter("seed", _rng.randf())
	return m


static func _v3d(a: Color, b: Color) -> Vector3:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b)


func _set_back(m: ShaderMaterial, tier: int) -> void:
	var pal: Array = BACK_PAL[clampi(tier, 0, 4)]
	m.set_shader_parameter("field_d", _v3d(pal[0], BACK_SRC[0]))
	m.set_shader_parameter("dark_d", _v3d(pal[1], BACK_SRC[1]))
	m.set_shader_parameter("line_d", _v3d(pal[2], BACK_SRC[2]))
	m.set_shader_parameter("cream_d", _v3d(pal[3], BACK_SRC[3]))
	m.set_shader_parameter("foil", float(BACK_FOIL[clampi(tier, 0, 4)]))


## 某一面卡背换成哪一阶的颜色（side 0 = 背面那张、1 = 正面那一侧的那张）
func _set_side(s: Slot, side: int, tier: int) -> void:
	tier = clampi(tier, 0, 4)
	s.side[side] = tier
	_set_back(s.mb if side == 0 else s.mb2, tier)


static func _tier_col(t: int) -> Color:
	return Color(1.0, 0.8, 0.32) if t >= 4 else Defs.tier_col(t)


## n 张卡各在哪、朝哪：[[位置, 朝向角] …]。单抽一张在主角正前方；多抽排在弧上（≤ 5 张一排，多了两排、上排多一张），都面朝结果镜头
func _layout(n: int) -> Array:
	var out: Array = []
	if n <= 1:
		var p := Vector3(0.0, 3.2, -2.2)
		out.append([p, atan2(ONE_CAM.x - p.x, ONE_CAM.z - p.z)])
		return out
	var rows := 1 if n <= 5 else 2
	var top_n := n if rows == 1 else int(ceil(float(n) / 2.0))
	var step := 1.62 / ARC_R
	for i in n:
		var row := 0 if i < top_n else 1
		var cnt := top_n if row == 0 else n - top_n
		var col := i if row == 0 else i - top_n
		var th := (float(col) - float(cnt - 1) * 0.5) * step
		var y := 2.9
		if rows == 2:
			y = 4.97 if row == 0 else 2.75
		var p := Vector3(sin(th) * ARC_R, y, -cos(th) * ARC_R)
		out.append([p, atan2(-p.x, 4.8 - p.z)])
	return out


## 图集开多大：一格的像素高 ≈ 卡在结果画面里的像素高（略多一点，卡晃的时候不糊）
func _fit_atlas() -> void:
	if _slots.is_empty():
		return
	var sh := _shot_result()
	var s0: Slot = _slots[0]
	var d := _proj(sh[0], sh[1], float(sh[2]), s0.rest).z
	var px_h := CARD_H / (2.0 * d * tan(deg_to_rad(float(sh[2])) * 0.5)) * float(_vp.size.y)
	var k := clampf(px_h * (4.0 / 3.0) / CELL.y * (1.1 if lite else 1.3), 0.34, 1.7)
	var lg := Vector2(_atlas.size_2d_override)
	_atlas.size = Vector2i(maxi(int(roundf(lg.x * k)), 16), maxi(int(roundf(lg.y * k)), 16))
	_atlas_hot = 0.6


func clear_cards() -> void:
	for s: Slot in _slots:
		if is_instance_valid(s.face):
			s.face.queue_free()
		if is_instance_valid(s.streak):
			s.streak.queue_free()
		s.queue_free()
	_slots.clear()
	_faces_n = 0
	_focus_j = -1
	_focus_to = 0.0
	_wash_to = 0.0


func _vis_tier() -> int:
	var x := _rng.randf() * 100.0
	var acc := 0.0
	for t in VIS_ODDS.size():
		acc += float(VIS_ODDS[t])
		if x < acc:
			return t
	return 0


func _rand_id(tier: int) -> String:
	var ids: Array = Defs.ids_by_tier(tier)
	if ids.is_empty():
		return ""
	return str(ids[_rng.randi() % ids.size()])


## 卡面换成某个形态（final = 定下来的真身：按结果摆觉醒珠 / 加持章 / 未启的小锁）。只管卡面，卡背的颜色另由 _set_side 管
func _set_form(s: Slot, id: String, final: bool) -> void:
	var face := s.face
	if final:
		var r := s.res
		id = str(r["id"])
		face.set("boosted", bool(r.get("boosted", false)))
		face.set("sealed", not Defs.playable(id))
		face.call("set_card", id, false)
		var outcome := str(r["outcome"])
		var aw0 := 0
		if outcome == "awaken":
			aw0 = int(r["aw"]) - 1
		elif outcome == "copy" or outcome == "spare":
			aw0 = 4
		face.call("set_state", false, aw0, false, false, false)
		s.form_tier = s.tier
		if s.c3 != null:
			s.c3.call("set_card", id, false)
			s.c3.call("set_state", true, aw0, false, -1, false)
	else:
		face.set("boosted", false)
		face.set("sealed", false)
		face.call("set_card", id, false)
		face.call("set_state", false, 0, false, false, false)
		s.form_tier = int(Defs.entry(id).get("tier", 0))
	s.mf.set_shader_parameter("holo", float(FACE_HOLO[clampi(s.form_tier, 0, 4)]))
	_atlas_hot = maxf(_atlas_hot, 0.5)


## 觉醒的那颗珠点亮（揭晓之后）
func light_pip(j: int) -> void:
	if j < 0 or j >= _slots.size():
		return
	var s: Slot = _slots[j]
	if str(s.res.get("outcome", "")) == "awaken":
		s.face.call("set_state", false, int(s.res["aw"]), false, false, false)
		if s.c3 != null:
			s.c3.call("set_state", true, int(s.res["aw"]), false, -1, false)
		_atlas_hot = maxf(_atlas_hot, 0.5)


## 第 j 张从天上砸下来（delay 秒后出发，dur 秒落到自己的位置）
## 降世这一路走到哪了（0..1）：头一小段在天门里几乎不动（现身），冲出来的那一下最快，之后越飞越慢、缓缓到位
func _fall_e(u: float, h := FALL_HOLD) -> float:
	if u < h:
		var a := u / h
		return 0.025 * a * a
	var v := (u - h) / (1.0 - h)
	return 0.025 + 0.975 * (1.0 - pow(1.0 - v, 2.2))      # 第四轮：3.3 → 2.2，前半程别冲得那么急（远远飞过来的那一段要看得清）


## hold_s = 这一趟头上在天门里等多久（秒；第四轮：等一秒再冲出来。不给 = 老的比例 FALL_HOLD）
func drop(j: int, delay := 0.0, dur := 0.95, hold_s := -1.0) -> void:
	if j < 0 or j >= _slots.size():
		return
	var s: Slot = _slots[j]
	s.mode = "wait"
	s.t = -delay
	s.dur = dur
	# 第三轮（跟拍）：卡在天门正中现身（从镜头这会儿的位置顺着天门的方向量出去），多抽的往四周散开一点；
	# 走一条从侧上方兜下来的弧，越飞越慢，最后缓缓落到位（原来是越落越快、砸下来）
	var c0: Vector3 = _cam_now()[0]
	var fan := 0.0 if _slots.size() <= 1 else 1.0
	s.b0 = c0 + OMEN_DIR.normalized() * EMERGE_D + Vector3(_rng.randf_range(-3.0, 3.0), _rng.randf_range(-2.0, 2.0), 0.0) * fan
	var side := signf(s.rest.x) if absf(s.rest.x) > 0.3 else (1.0 if _rng.randf() < 0.5 else -1.0)
	s.b1 = s.rest + Vector3(side * _rng.randf_range(24.0, 34.0), _rng.randf_range(18.0, 26.0), -_rng.randf_range(34.0, 52.0))      # 三改：拐点再放远一倍，弧更长更开
	# 第四轮（用户：「需要看到卡片飞行的轨迹和运动路线，卡片可以稍微飞一点距离」）：从侧上方兜下来以后不直接落位，
	# 先掠到另一侧、靠近镜头的地方再拐回来（一条 S 形的路）。多抽的拐得小（十张都往镜头前掠会糊成一团）
	var hook := 1.0 if _slots.size() <= 1 else 0.4
	s.b2 = s.rest + Vector3(-side * _rng.randf_range(6.0, 8.0), _rng.randf_range(2.0, 3.2), _rng.randf_range(4.0, 5.2)) * hook
	s.hold = clampf(hold_s / maxf(dur, 0.05), 0.02, 0.8) if hold_s > 0.0 else FALL_HOLD
	s.launched = false
	s.far = FAR_K
	s.trail.clear()
	s.trail_k = 0.0
	s.yaw = _rng.randf() * TAU
	s.spin = 15.0


func all_landed() -> bool:
	for s: Slot in _slots:
		if s.mode == "wait" or s.mode == "fall":
			return false
	return true


## 这张开始收速（转完这半圈、卡背刚转到侧面那一刻起）。plan = 怎么收：
##   faces  停稳之前依次露出来的每一面是哪一阶（最后一个 = 停稳时朝人的那一面）
##   tease  "" 老老实实停在真品阶上 / "miss" 停过了头、另一面（bait 那一阶，多半是金）露出来一截，悬一下又慢慢转回去 /
##          "flip" 先停在一面低阶的上（看着像停稳了），歇一会儿又一点点蹭起来、蹭过侧面、翻到真品阶 /
##          "miss_flip" 真品阶先露一截又转回去，歇一会儿到底还是翻过去了
##   bait（miss：露出来的是哪一阶）、peak（露多少，弧度）、rest（flip：歇多久）
## 停稳（卡背朝人、真品阶的颜色）时发 held；中间每露一面发 ticked，加的戏走到哪一步发 teased
func request_lock(j: int, plan := {}) -> void:
	if j >= 0 and j < _slots.size():
		var s: Slot = _slots[j]
		s.plan = plan
		s.lock_req = true


## 下一次变形态指定变成哪一阶（「差一点」）
func force_next(j: int, tier: int) -> void:
	if j >= 0 and j < _slots.size():
		(_slots[j] as Slot).force_tier = tier


func set_spin(j: int, w: float) -> void:
	if j >= 0 and j < _slots.size():
		(_slots[j] as Slot).spin = w


## 翻到正面（要先 held）。翻之前把正面那一侧换回卡面（这时它背对着镜头，看不见）
func flip(j: int, dur := 0.5) -> void:
	if j < 0 or j >= _slots.size():
		return
	var s: Slot = _slots[j]
	s.fq.visible = s.c3 == null
	if s.c3 != null:
		# 这时正面背对着镜头：换成立体卡（先是平的），翻过来那一下弹成立体（_tick_slot 的 flip 段）
		s.c3.visible = true
		s.edge_n.visible = false      # 厚度由立体卡自己的侧边管
		s.c3.call("pop_in")
		s.c3.set("pop", 0.0)
	s.bq2.visible = false
	s.mode = "flip"
	s.t = 0.0
	s.dur = dur
	s.mid_done = false
	s.shake = 0.0


## 结果页点卡：转一圈
func spin_card(j: int) -> void:
	if j < 0 or j >= _slots.size():
		return
	var s: Slot = _slots[j]
	if s.mode != "rest":
		return
	s.mode = "spin1"
	s.t = 0.0
	s.dur = 0.8
	s.halo_k += 0.5


## 憋劲时抖（0..1）
func set_shake(j: int, v: float) -> void:
	if j >= 0 and j < _slots.size():
		(_slots[j] as Slot).shake = v


## 整面化成金光（神阶憋劲：真身先不让看）
func set_seal(j: int, v: float) -> void:
	if j >= 0 and j < _slots.size():
		(_slots[j] as Slot).seal = v


## 页上的替身给的压扁 / 拉长 / 歪（小丑牌式的乱晃）
func set_squash(j: int, zoom: Vector2, tilt: Vector2, roll: float) -> void:
	if j >= 0 and j < _slots.size():
		var s: Slot = _slots[j]
		s.zoom = zoom
		s.tilt = tilt
		s.roll = roll


func kick(j: int, halo := 1.0, pillar := 1.0, flash := 0.0, rays := 0.0) -> void:
	if j < 0 or j >= _slots.size():
		return
	var s: Slot = _slots[j]
	s.rays_k = maxf(s.rays_k, rays)
	s.halo_k = maxf(s.halo_k, halo)
	s.pillar_k = maxf(s.pillar_k, pillar)
	s.flash = maxf(s.flash, flash)
	if flash > 0.5 and is_instance_valid(s.face):
		s.face.call("kick_glow", 1.2 + 0.3 * float(s.tier))      # 卡面自己的辉光也猛亮一下（2D 卡原来翻出来那一下）
		_atlas_hot = maxf(_atlas_hot, 0.8)


## 除了第 j 张，别的都压暗（j = −1：都亮回来）；成片上也把四周压一压
func focus_on(j: int, k := 1.0) -> void:
	_focus_j = j if j >= 0 else _focus_j
	for s: Slot in _slots:
		s.dim_to = k * 0.75 if (j >= 0 and s.j != j) else 0.0
	_focus_to = k * 0.55 if j >= 0 else 0.0
	_sk_to["dim_k"] = k * 0.55 if j >= 0 else 0.0
	if j >= 0 and j < _slots.size():
		_glow_at = Vector2((_slots[j] as Slot).rest.x, (_slots[j] as Slot).rest.z)


## 直接摆成最后的样子（点了两下「直接看结果」）
func finish() -> void:
	for s: Slot in _slots:
		s.visible = true
		s.mode = "rest"
		s.yaw = 0.0
		s.drop = 0.0
		s.drop_v = 0.0
		s.position = s.rest
		_set_form(s, "", true)
		_set_side(s, 0, s.tier)
		s.col = _tier_col(s.tier)
		s.fq.visible = s.c3 == null
		if s.c3 != null:
			s.c3.visible = true
			s.edge_n.visible = false
			s.c3.set("pop", 1.0)
		s.bq2.visible = false
		s.segs.clear()
		s.lock_req = false
		light_pip(s.j)
		s.face.set("idle", true)
		s.glitch = 0.0
		s.flash = 0.0
		s.seal = 0.0
		s.shake = 0.0
		s.dim = 0.0
		s.dim_to = 0.0
		s.zoom = Vector2.ONE
		s.tilt = Vector2.ZERO
		s.roll = 0.0
		s.js = 0.0
		s.jsv = 0.0
		s.jr = 0.0
		s.jrv = 0.0
		s.halo_to = float(HALO_REST[s.tier])
		s.pillar_to = float(PILLAR_REST[s.tier])
		s.streak.visible = false
		s.trail_k = 0.0
		s.rays_k = 0.0
	_waves.clear()
	_bulge = 0.0
	_chroma = 0.0
	_focus_to = 0.0
	_focus = 0.0
	_fov_kick = 0.0
	_zoom = 0.0
	_zoom_to = 0.0
	_zoom_v = 0.0
	_hand = 0.0
	_hand_to = 0.0
	_sk_to["dim_k"] = 0.0
	charge_k = 0.0
	beam_k = 0.0
	for b: Dictionary in _bolts:
		b["age"] = 9.0


## 小丑牌式的「弹一下」：amp = 猛地放大多少（0.12 = 一成多，带回弹），rot = 顺带歪多少弧度
func juice(j: int, amp := 0.12, rot := 0.0) -> void:
	if j < 0 or j >= _slots.size():
		return
	var s: Slot = _slots[j]
	s.jsv += amp * 21.0
	s.jrv += rot * 20.0


## 结果页：手指按着第 j 张拖 = 卡跟着歪（v = 指针离卡心多远，−1..1），j = −1 / 松手 = 都弹回去
func tilt_card(j: int, v := Vector2.ZERO) -> void:
	for s: Slot in _slots:
		s.tilt2_to = Vector2.ZERO
	if j >= 0 and j < _slots.size():
		(_slots[j] as Slot).tilt2_to = Vector2(clampf(v.x, -1.0, 1.0) * 0.55, clampf(v.y, -1.0, 1.0) * 0.4)


## 镜头猛推一下（视角缩 k 度再松回来）
func cam_punch(k := 4.0) -> void:
	_fov_kick = maxf(_fov_kick, k)


## 画面以世界里一点为心鼓一下再弹回去（k = 多少，正 = 往里吸）
func bulge_at(w: Vector3, k := 0.12) -> void:
	_bulge = k
	_bulge_c = _uv_of(w)


# ---- 收速 + 吊胃口 ----

## 卡背刚转到侧面的那一刻：真身换上去（正面那张面片从现在起藏着，等翻面时再露，图集有时间把它画好），
## 正面那一侧换成第二张卡背——从这儿起两面都是卡背，每转过半圈露出来的那一面是表里的下一阶
func _begin_wind(s: Slot) -> void:
	_set_form(s, "", true)
	s.fq.visible = false
	s.bq2.visible = true
	_set_side(s, 1, int(s.side[0]))
	s.mode = "wind"
	s.t = 0.0
	s.lock_req = false
	s.yaw = floorf((s.yaw - PI * 0.5) / TAU) * TAU + PI * 0.5 + 0.0002
	s.segs = _plan_segs(s)
	s.seg_i = -1
	s.seq_i = 0
	_show_next_side(s)
	_next_seg(s)


## 动作表。每段 {k: 哪种, …}：decel 匀减速转过 ang（v0 → v1）/ wob 带着余速晃两下停住（a = 幅度）/ hang 悬着抖 /
## swing 慢慢转 ang（可负 = 转回去）/ wait 停着 / creep 一点点蹭 / lin 匀速蹭过侧面 / tip 越来越快地翻过去；sig = 这一段开始时发的 teased
func _plan_segs(s: Slot) -> Array:
	var p := s.plan
	var faces: Array = (p.get("faces", []) as Array).duplicate()
	var tease := str(p.get("tease", ""))
	var want_back := tease == "" or tease == "miss"       # 先停下来的那一面是不是背面那张（真品阶最后要落在它上）
	if faces.is_empty():
		faces = [s.tier if want_back else maxi(s.tier - 1, 0)]
	if (faces.size() % 2 == 1) != want_back:
		faces.push_front(_vis_tier())
	if want_back:
		faces[faces.size() - 1] = s.tier
	s.n_faces = faces.size()
	s.seq = faces.duplicate()
	var ang0 := PI * 0.5 + PI * float(faces.size() - 1)
	var v0 := maxf(s.spin, 5.0)
	var peak := float(p.get("peak", 2.1))
	var rest_t := float(p.get("rest", 0.55))
	var segs: Array = []
	match tease:
		"miss":
			s.seq.append(int(p.get("bait", 4)))
			segs.append({"k": "decel", "ang": ang0 + peak, "v0": v0, "v1": 0.07})
			segs.append({"k": "hang", "dur": float(p.get("hang", 0.26)), "sig": "peak"})
			segs.append({"k": "swing", "ang": -peak, "dur": float(p.get("back", 1.05)), "sig": "back"})
			segs.append({"k": "wob", "a": -0.07, "dur": 0.34})
		"flip":
			s.seq.append(s.tier)
			segs.append({"k": "decel", "ang": ang0, "v0": v0, "v1": 1.4})
			segs.append({"k": "wob", "a": 0.14, "dur": 0.42, "sig": "rest"})
			segs.append({"k": "wait", "dur": rest_t})
			segs.append_array(_creep_segs(p))
		"miss_flip":
			s.seq.append(s.tier)
			segs.append({"k": "decel", "ang": ang0 + peak, "v0": v0, "v1": 0.07})
			segs.append({"k": "hang", "dur": 0.24, "sig": "peak"})
			segs.append({"k": "swing", "ang": -peak, "dur": 0.95, "sig": "back"})
			segs.append({"k": "wob", "a": -0.07, "dur": 0.36, "sig": "rest"})
			segs.append({"k": "wait", "dur": rest_t})
			segs.append_array(_creep_segs(p))
		_:
			segs.append({"k": "decel", "ang": ang0, "v0": v0, "v1": 1.5})
			segs.append({"k": "wob", "a": 0.15, "dur": 0.36})
	return segs


## 「看着像停稳了」之后：一点点蹭起来 → 很慢地蹭过侧面（真颜色从缝里透出来）→ 越来越快地翻过去 → 落定时大大地晃两下
func _creep_segs(p: Dictionary) -> Array:
	var c1 := float(p.get("creep", 1.05))
	return [{"k": "creep", "ang": 1.3, "dur": c1, "sig": "creep"}, {"k": "lin", "ang": 0.42, "dur": c1 * 0.52},
			{"k": "tip", "ang": PI - 1.72, "dur": 0.27, "sig": "tip"}, {"k": "wob", "a": 0.3, "w": 15.0, "lam": 7.0, "dur": 0.46, "sig": "land"}]


func _next_seg(s: Slot) -> void:
	var y := s.yaw
	if s.seg_i >= 0 and s.seg_i < s.segs.size():
		y = float((s.segs[s.seg_i] as Dictionary)["y1"])      # 上一段名义上的终点（不带抖）
	s.seg_i += 1
	s.seg_t = 0.0
	if s.seg_i >= s.segs.size():
		s.yaw = PI
		s.mode = "hold"
		s.t = 0.0
		s.segs.clear()
		s.col = _tier_col(int(s.side[0]))
		held.emit(s.j)
		return
	var sg: Dictionary = s.segs[s.seg_i]
	sg["y0"] = y
	sg["y1"] = y
	match str(sg["k"]):
		"decel":
			var v0 := float(sg["v0"])
			var v1 := float(sg["v1"])
			var ang := float(sg["ang"])
			var acc := maxf((v0 * v0 - v1 * v1) / (2.0 * ang), 0.001)
			sg["acc"] = acc
			sg["dur"] = (v0 - v1) / acc
			sg["y1"] = y + ang
		"swing", "creep", "lin", "tip":
			sg["y1"] = y + float(sg["ang"])
	if sg.has("sig"):
		teased.emit(s.j, str(sg["sig"]), int(s.side[0 if cos(y) < 0.0 else 1]))


func _seg_yaw(sg: Dictionary, tt: float) -> float:
	var y0 := float(sg["y0"])
	var dur := maxf(float(sg["dur"]), 0.0001)
	var u := clampf(tt / dur, 0.0, 1.0)
	match str(sg["k"]):
		"decel":
			return y0 + float(sg["v0"]) * tt - 0.5 * float(sg["acc"]) * tt * tt
		"wob":
			return y0 + float(sg["a"]) * exp(-float(sg.get("lam", 5.5)) * tt) * sin(float(sg.get("w", 10.0)) * tt)
		"hang":
			return y0 + sin(tt * 43.0) * 0.012 + sin(tt * 29.0) * 0.009
		"swing":
			return y0 + float(sg["ang"]) * (0.5 - 0.5 * cos(PI * u))
		"creep":
			return y0 + float(sg["ang"]) * u * u * (3.0 - 2.0 * u) + sin(tt * 37.0) * 0.007 * u
		"lin":
			return y0 + float(sg["ang"]) * u + sin(tt * 41.0) * 0.012
		"tip":
			return y0 + float(sg["ang"]) * u * u
	return y0


func _tick_wind(s: Slot, dt: float) -> void:
	var y_old := s.yaw
	var left := dt
	var guard := 0
	while left > 0.0 and s.mode == "wind" and guard < 8:
		guard += 1
		var sg: Dictionary = s.segs[s.seg_i]
		var dur := float(sg["dur"])
		var tt := minf(s.seg_t + left, dur)
		left -= tt - s.seg_t
		s.seg_t = tt
		s.yaw = _seg_yaw(sg, tt)
		if tt >= dur - 0.00001:
			_next_seg(s)
		else:
			break
	if s.mode != "wind":
		return
	# 转过侧面：新露出来的那一面换成下一阶
	if floorf((s.yaw - PI * 0.5) / PI) > floorf((y_old - PI * 0.5) / PI):
		_show_next_side(s)
	# 光跟着朝人的那一面走：颜色、亮度按两面各露多少混
	var wv := smoothstep(-0.22, 0.22, cos(s.yaw))       # 0 = 背面那张朝人、1 = 另一面朝人
	var ta := int(s.side[0])
	var tb := int(s.side[1])
	s.col = _tier_col(ta).lerp(_tier_col(tb), wv)
	s.halo_to = 0.3 + 0.17 * lerpf(float(ta), float(tb), wv)
	var vis := tb if wv > 0.5 else ta
	if vis >= 3:
		s.spark_t -= dt
		if s.spark_t <= 0.0:
			s.spark_t = (0.08 if vis >= 4 else 0.15) * (1.8 if lite else 1.0)
			emit(s.rest + Vector3(_rng.randf_range(-0.7, 0.7), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-0.2, 0.2)),
					Vector3(_rng.randf_range(-0.4, 0.4), _rng.randf_range(0.5, 1.4), 0.0), _rng.randf_range(0.6, 1.2),
					Color(s.col.lerp(Color.WHITE, 0.4), 0.9), _rng.randf_range(0.07, 0.15), 1)


## 转过侧面了：新露出来的那一面换成表里的下一阶（表用完了就不换——加戏时转回来 / 再翻过去的还是原来那两面）
func _show_next_side(s: Slot) -> void:
	var side := 0 if cos(s.yaw + 0.02) < 0.0 else 1
	var kind := ""
	if s.seg_i >= 0 and s.seg_i < s.segs.size():
		kind = str((s.segs[s.seg_i] as Dictionary)["k"])
	if s.seq_i < s.seq.size():
		var tier := int(s.seq[s.seq_i])
		var idx := s.seq_i
		s.seq_i += 1
		_set_side(s, side, tier)
		s.forms += 1
		s.halo_k = maxf(s.halo_k, 0.45 + 0.2 * float(tier))
		if tier >= 3:
			sky_hint(tier)
		ticked.emit(s.j, tier)
		if idx >= s.n_faces:
			teased.emit(s.j, "peek" if kind == "decel" else "edge", tier)
	elif kind == "creep" or kind == "lin" or kind == "tip":
		teased.emit(s.j, "edge", int(s.side[side]))


func _tick_slot(s: Slot, dt: float) -> void:
	s.t += dt
	var cam_p := _cam.global_position
	match s.mode:
		"wait":
			if s.t >= 0.0:
				# 出发：这一帧就得先挪到天上的起点再露面。第一轮漏了这一步——卡露面的头一帧还摆在落点上（带着一团很亮的晕），下一帧才跳到天上：
				# 十张卡一张接一张出发，看着就是「卡还没飞下来，场上已经有卡在一闪一闪」（用户报的）
				s.mode = "fall"
				s.t = 0.0
				s.global_position = s.b0
				s.last_pos = s.b0
				s.trail.clear()
				s.trail_k = 1.0
				s.halo_k = 0.4
				s.halo_to = 2.4          # 在天门里越来越亮
				s.visible = true
				if s.j == 0:
					bulge_at(s.b0, 0.07)      # 天门往里一吸
			else:
				return
		"fall":
			var u := clampf(s.t / s.dur, 0.0, 1.0)
			var e := _fall_e(u, s.hold)
			if not s.launched and u >= s.hold:
				# 冲出天门：一圈空间波动从天门推开、天门猛转一下；领头的那张镜头一缩 + 色散
				s.launched = true
				s.flash = 0.55
				s.halo_k = 2.6
				s.halo_to = 1.1
				shock_at(s.b0, 0.026 if s.j == 0 else 0.01, 0.9, 0.9)
				burst3d(s.b0, s.col.lerp(Color.WHITE, 0.5), (10 if lite else 22) if s.j == 0 else 5, 30.0, 2.6, 1, 3.0)      # 一把星屑跟着喷出天门（远，画大）
				if s.j == 0:
					omen_kick(1.3)
					cam_punch(5.0)
					chroma(0.012)
					_cam_shake = maxf(_cam_shake, 0.45)
				launched.emit(s.j)
			# 现身时从一个点涨开（带一点回弹）；远处画大一点、飞近了收回原大
			var pop := clampf(s.t / minf(0.34, s.hold * s.dur * 0.9), 0.0, 1.0)      # 现身只用三分之一秒（等的那一秒里它已经在那儿亮着了）
			pop = 1.0 + 2.2 * pow(pop - 1.0, 3.0) + 1.2 * pow(pop - 1.0, 2.0)
			var q0 := s.b0.lerp(s.b1, e)
			var q1 := s.b1.lerp(s.b2, e)
			var q2 := s.b2.lerp(s.rest, e)
			var p := q0.lerp(q1, e).lerp(q1.lerp(q2, e), e)
			s.far = (1.0 + (FAR_K - 1.0) * smoothstep(FAR_NEAR, EMERGE_D, p.distance_to(cam_p))) * maxf(pop, 0.0)      # 多抽的在天门口挤在一起，别画那么大
			var vel := (p - s.last_pos) / maxf(dt, 0.001)
			s.last_pos = p
			s.global_position = p
			s.yaw += 14.0 * dt      # 落的时候转慢一点：远远的一个小点转得飞快，看着是在闪
			var sp := vel.length()
			s.trail.append(p)
			if s.trail.size() > (64 if lite else 140):      # 第四轮：尾巴拉长一倍多（一秒多走过的路都留在画面里）
				s.trail.pop_front()
			if sp > 0.5:
				var back := -vel / sp
				for i in (1 if lite else 2):
					emit(p + back * _rng.randf_range(0.0, minf(sp * 0.03, 8.0)), Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)) * 1.5,
							_rng.randf_range(0.4, 0.9), Color(s.col.lerp(Color.WHITE, 0.4), 0.9), _rng.randf_range(0.14, 0.34) * (0.5 + 1.5 * (1.0 - u)), i % 2)
			if u >= 1.0:
				s.mode = "morph"
				s.t = 0.0
				s.position = s.rest
				s.far = 1.0
				s.drop = 0.0
				s.drop_v = -2.6          # 第三轮：是缓缓飘到位的，定住时只轻轻一沉（原来是砸下来）
				s.flash = 0.5
				s.halo_k = 1.6
				s.pillar_k = 1.0
				s.halo_to = 0.34
				s.pillar_to = 0.0
				ripple(Vector2(s.rest.x, s.rest.z), 1.0)
				burst3d(Vector3(s.rest.x, 0.1, s.rest.z), Color(0.8, 0.88, 1.0), 10 if lite else 18, 5.0, 0.16, 0, 9.0, Vector3(0.0, 4.5, 0.0))
				burst3d(s.rest, s.col.lerp(Color.WHITE, 0.4), 6 if lite else 12, 4.0, 0.2, 1, 2.0)
				_cam_shake = maxf(_cam_shake, 0.16)
				landed.emit(s.j)
		"morph":
			var y_old := s.yaw
			s.yaw += s.spin * dt
			if floorf((s.yaw - PI * 0.5) / TAU) != floorf((y_old - PI * 0.5) / TAU):
				# 正面刚转过去（卡背朝人了）：该收速了就从这儿收；不然换形态——卡背先透出它的品阶色，再转半圈正面才露出来
				if s.lock_req:
					_begin_wind(s)
				else:
					var ft := s.force_tier if s.force_tier >= 0 else _vis_tier()
					s.force_tier = -1
					_set_form(s, _rand_id(ft), false)
					_set_side(s, 0, s.form_tier)
					s.col = _tier_col(s.form_tier)
					s.forms += 1
					s.glitch = 0.7
					s.halo_k = maxf(s.halo_k, 0.5 + 0.22 * float(ft))
					if ft >= 3:
						sky_hint(ft)
						burst3d(s.rest, s.col.lerp(Color.WHITE, 0.3), 4, 3.0, 0.14, 1, 1.0)
					ticked.emit(s.j, ft)
		"wind":
			_tick_wind(s, dt)
		"hold":
			s.yaw = PI + sin(s.t * 33.0) * 0.07 * s.shake
			s.roll = sin(s.t * 41.0 + 1.0) * 0.05 * s.shake
		"flip":
			var u3 := clampf(s.t / s.dur, 0.0, 1.0)
			var e3 := 0.5 - 0.5 * cos(u3 * PI)
			s.yaw = PI + PI * e3
			s.roll = 0.0
			if not s.mid_done and e3 >= 0.5:
				s.mid_done = true
				if s.c3 != null:
					s.c3.set("pop", 1.0)      # 正面转出来了：灵丹从卡框里弹出来
				flip_mid.emit(s.j)
			if u3 >= 1.0:
				s.yaw = 0.0
				s.mode = "rest"
				s.t = 0.0
				s.face.set("idle", true)
				s.halo_to = float(HALO_REST[s.tier])
				s.pillar_to = float(PILLAR_REST[s.tier])
				flipped.emit(s.j)
		"spin1":
			var u4 := clampf(s.t / s.dur, 0.0, 1.0)
			s.yaw = TAU * _ease(u4)
			if u4 >= 1.0:
				s.yaw = 0.0
				s.mode = "rest"
				s.t = 0.0
		"rest":
			s.yaw = sin(_T * 0.7 + s.ph) * 0.07
			# 高阶的卡周围一直往上飘光点
			if s.tier >= 3:
				s.mote_t -= dt
				if s.mote_t <= 0.0:
					s.mote_t = (0.3 if s.tier >= 4 else 0.5) * (1.8 if lite else 1.0)
					emit(s.rest + Vector3(_rng.randf_range(-0.8, 0.8), _rng.randf_range(-1.0, 0.6), _rng.randf_range(-0.2, 0.2)), Vector3(0.0, _rng.randf_range(0.4, 0.9), 0.0),
							_rng.randf_range(1.2, 2.2), Color(s.col.lerp(Color.WHITE, 0.4), 0.8), _rng.randf_range(0.08, 0.16), 1)
	# 流星尾：落着的时候跟着走，落定后很快淡掉
	if s.trail_k > 0.0:
		if s.mode != "fall":
			s.trail_k = maxf(s.trail_k - dt * 3.5, 0.0)
		_build_trail(s, cam_p)
	if s.mode != "fall":
		# 落下来那一下往水面一沉再弹回来；平时轻轻浮
		s.drop_v += (-s.drop * 120.0 - s.drop_v * 11.0) * dt
		s.drop += s.drop_v * dt
		var bob := sin(_T * 1.3 + s.ph) * 0.06
		var jit := Vector3.ZERO
		if s.shake > 0.0 and s.mode == "hold":
			var a := s.shake * s.shake * 0.05
			jit = Vector3(_rng.randf_range(-a, a), _rng.randf_range(-a, a), 0.0)
		s.position = s.rest + Vector3(0.0, s.drop + bob, 0.0) + jit
	# 弹一下 / 手指拖着歪：三根弹簧（步子切小一点：快进三倍速时一帧的步长大，硬弹簧会炸）
	var steps := clampi(int(ceil(dt / 0.012)), 1, 8)
	var h := dt / float(steps)
	for _i in steps:
		s.jsv += (-s.js * 330.0 - s.jsv * 13.0) * h
		s.js += s.jsv * h
		s.jrv += (-s.jr * 300.0 - s.jrv * 11.0) * h
		s.jr += s.jrv * h
		s.tilt2_v += ((s.tilt2_to - s.tilt2) * 190.0 - s.tilt2_v * 14.0) * h
		s.tilt2 += s.tilt2_v * h
	s.spinner.rotation = Vector3(s.tilt.y + s.tilt2.y, s.yaw + s.tilt.x + s.tilt2.x, s.roll + s.jr)
	var fs := 1.0 if s.mode != "fall" else s.far
	s.spinner.scale = Vector3(s.zoom.x * fs * (1.0 + s.js), s.zoom.y * fs * (1.0 + s.js * 0.85), fs)
	s.me.albedo_color = s.col.darkened(0.45)
	s.glitch = maxf(s.glitch - dt * 7.0, 0.0)
	s.flash = maxf(s.flash - dt * 2.8, 0.0)
	s.dim = lerpf(s.dim, s.dim_to, 1.0 - exp(-6.0 * dt))
	s.halo_k = lerpf(s.halo_k, s.halo_to, 1.0 - exp(-3.2 * dt))
	s.pillar_k = lerpf(s.pillar_k, s.pillar_to, 1.0 - exp(-2.4 * dt))
	for m: ShaderMaterial in [s.mf, s.mb, s.mb2]:
		m.set_shader_parameter("flash", s.flash)
		m.set_shader_parameter("flash_col", _v3(s.col.lerp(Color.WHITE, 0.7)))
		m.set_shader_parameter("dim", s.dim)
		m.set_shader_parameter("t", _T)
	s.mf.set_shader_parameter("glitch", s.glitch)
	s.mf.set_shader_parameter("seal", s.seal)
	if s.c3 != null and s.c3.visible:
		s.c3.set("dim", s.dim * 0.7)
		s.c3.set("hot", minf(s.flash * 2.2, 2.0))
		s.c3.set("light", (s.tilt2 * 2.5).clamp(Vector2(-1, -1), Vector2(1, 1)))      # 手指拖着歪卡时主灯跟着走
		s.c3.call("tick", dt, cam_p)
	s.mf.set_shader_parameter("seed", floorf(_T * 24.0) * 0.137 + float(s.j))
	# 晕（跟着镜头摆正、垫在卡后面一点）和卡背后往上涌的一团光（绕竖轴朝着镜头）
	var gp := s.global_position
	var away := (gp - cam_p).normalized()
	var hk := s.halo_k * (1.0 - s.dim * 0.8)
	s.halo.visible = hk > 0.01
	if s.halo.visible:
		var hs := 3.4 * (0.85 + 0.25 * minf(hk, 1.6)) * (s.far if s.mode == "fall" else 1.0)
		s.halo.global_transform = Transform3D(_cam.global_basis.orthonormalized() * Basis.from_scale(Vector3(hs, hs * 1.25, 1.0)), gp + away * 0.3)
		s.mh.set_shader_parameter("col", _v3(s.col.lerp(Color.WHITE, 0.2)))
		s.mh.set_shader_parameter("k", hk * 0.85)
	# 揭晓那一下卡背后的一圈放射光（很快退）
	s.rays_k = maxf(s.rays_k - dt * (0.9 + s.rays_k * 0.9), 0.0)
	s.rays.visible = s.rays_k > 0.01
	if s.rays.visible:
		var rs := 6.0 + 2.2 * float(s.tier)
		s.rays.global_transform = Transform3D(_cam.global_basis.orthonormalized() * Basis.from_scale(Vector3(rs, rs, 1.0)), gp + away * 0.4)
		s.mr.set_shader_parameter("col", _v3(s.col.lerp(Color.WHITE, 0.25)))
		s.mr.set_shader_parameter("k", minf(s.rays_k, 1.6) * 0.9)
		s.mr.set_shader_parameter("t", _T)
	var pk := s.pillar_k * (1.0 - s.dim * 0.8)
	s.pillar.visible = pk > 0.01 and s.mode != "fall"
	if s.pillar.visible:
		s.pillar.global_transform = Transform3D(Basis(Vector3.UP, atan2(cam_p.x - gp.x, cam_p.z - gp.z)) * Basis.from_scale(Vector3(2.6 + 0.9 * minf(pk, 2.0), 24.0, 1.0)),
				Vector3(s.rest.x, 12.0, s.rest.z) + away * 0.5)
		s.mp.set_shader_parameter("col", _v3(s.col.lerp(Color.WHITE, 0.25)))
		s.mp.set_shader_parameter("k", pk * 0.8)
		s.mp.set_shader_parameter("t", _T)


## 流星尾：沿着这一路走过的点拉一条带子（宽的那头在卡上、越往后越细越淡），每帧朝着镜头重搭
func _build_trail(s: Slot, cam_p: Vector3) -> void:
	var im: ImmediateMesh = s.streak.mesh
	im.clear_surfaces()
	var n := s.trail.size()
	s.streak.visible = n >= 2 and s.trail_k > 0.01
	if not s.streak.visible:
		return
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in n:
		var p: Vector3 = s.trail[i]
		var dir: Vector3 = ((s.trail[mini(i + 1, n - 1)] as Vector3) - (s.trail[maxi(i - 1, 0)] as Vector3)).normalized()
		var v := float(i) / float(n - 1)
		var d := maxf(p.distance_to(cam_p), 1.0)
		var side := dir.cross(cam_p - p).normalized() * (0.26 + 0.012 * d) * (0.2 + 0.8 * v)      # 远处也看得见：宽度跟着距离放一点
		im.surface_set_uv(Vector2(0.0, v))
		im.surface_add_vertex(p - side)
		im.surface_set_uv(Vector2(1.0, v))
		im.surface_add_vertex(p + side)
	im.surface_end()
	s.ms.set_shader_parameter("k", 1.8 * s.trail_k)
	s.ms.set_shader_parameter("col", _v3(s.col.lerp(Color.WHITE, 0.45)))


func _tick_atlas(dt: float) -> void:
	_atlas_hot = maxf(_atlas_hot - dt, 0.0)
	if _slots.is_empty():
		_atlas.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	if not lite:
		_atlas.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		return
	# 手机档：卡面的小视口隔帧画（正在变形态时两帧一次，静下来三帧一次）
	if _frame % (2 if _atlas_hot > 0.0 else 3) == 0:
		_atlas.render_target_update_mode = SubViewport.UPDATE_ONCE


# ====================================================================
# 光：雷 / 粒子 / 空间波动
# ====================================================================


## 一道雷，从 a 劈到 b（折线带子，朝着这一刻的镜头）
func bolt(a: Vector3, b: Vector3, col: Color, life := 0.28, w := 0.4) -> void:
	var slot: Dictionary = _bolts[0]
	for bd: Dictionary in _bolts:
		if float(bd["age"]) >= float(bd["life"]):
			slot = bd
			break
		if float(bd["age"]) > float(slot["age"]):
			slot = bd
	var pts: Array = [a, b]
	var amp := a.distance_to(b) * 0.13
	for _lv in (4 if lite else 5):
		var nx: Array = []
		for i in pts.size() - 1:
			var p: Vector3 = pts[i]
			var q: Vector3 = pts[i + 1]
			nx.append(p)
			nx.append((p + q) * 0.5 + Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-0.6, 0.6), _rng.randf_range(-1.0, 1.0)) * amp)
		nx.append(pts[pts.size() - 1])
		pts = nx
		amp *= 0.52
	var im: ImmediateMesh = (slot["mi"] as MeshInstance3D).mesh
	im.clear_surfaces()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var cp := _cam.global_position
	for i in pts.size():
		var p: Vector3 = pts[i]
		var dir: Vector3 = ((pts[mini(i + 1, pts.size() - 1)] as Vector3) - (pts[maxi(i - 1, 0)] as Vector3)).normalized()
		var side := dir.cross(cp - p).normalized() * w * (0.5 + 0.5 * (1.0 - float(i) / float(pts.size())))
		im.surface_set_uv(Vector2(0.0, float(i) / float(pts.size())))
		im.surface_add_vertex(p - side)
		im.surface_set_uv(Vector2(1.0, float(i) / float(pts.size())))
		im.surface_add_vertex(p + side)
	im.surface_end()
	slot["age"] = 0.0
	slot["life"] = life
	slot["col"] = col
	(slot["mi"] as MeshInstance3D).visible = true


## 天上劈一道雷到第 j 张卡上
func bolt_to(j: int, col: Color) -> void:
	if j < 0 or j >= _slots.size():
		return
	var s: Slot = _slots[j]
	bolt(OMEN_DIR.normalized() * 150.0 + Vector3(_rng.randf_range(-12.0, 12.0), 0.0, 0.0), s.rest + Vector3(0.0, CARD_H * 0.5, 0.0), col, 0.3, 0.42)
	_bolt_k = 1.0


func _tick_bolts(dt: float) -> void:
	for bd: Dictionary in _bolts:
		var mi: MeshInstance3D = bd["mi"]
		if not mi.visible:
			continue
		bd["age"] = float(bd["age"]) + dt
		var u := float(bd["age"]) / maxf(float(bd["life"]), 0.001)
		if u >= 1.0:
			mi.visible = false
			continue
		var mat: ShaderMaterial = bd["mat"]
		mat.set_shader_parameter("col", _v3(bd["col"]))
		mat.set_shader_parameter("k", (1.0 - u * u) * (0.55 + 0.45 * _rng.randf()) * 1.6)


## 放一颗粒子。kind 0 柔光点 / 1 四角星；grav 往下拽多少；drag 每秒减速多少
func emit(pos: Vector3, vel: Vector3, life: float, col: Color, sz: float, kind := 0, grav := 0.0, drag := 1.2) -> int:
	var i := _pn
	if i >= _pmax:
		i = _rng.randi() % _pmax
	else:
		_pn += 1
	_pp[i] = pos
	_pv[i] = vel
	_pl[i] = life
	_pml[i] = life
	_pc[i] = col
	_ps[i] = sz
	_pk[i] = float(kind)
	_pg[i] = grav
	_pd[i] = drag
	_pf[i] = 0.0
	return i


## 一把往外迸的光点（up = 另加的初速，水花用）
func burst3d(pos: Vector3, col: Color, n := 16, sp := 4.0, sz := 0.16, kind := 0, grav := 3.0, up := Vector3.ZERO) -> void:
	for i in n:
		var d := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)).normalized()
		emit(pos + d * 0.1, d * sp * _rng.randf_range(0.3, 1.0) + up * _rng.randf_range(0.5, 1.0), _rng.randf_range(0.5, 1.1), Color(col.lerp(Color.WHITE, _rng.randf() * 0.4), 1.0),
				sz * _rng.randf_range(0.6, 1.4), kind, grav)


## 一把光点从四周往 pos 汇聚（憋劲）
func converge3d(pos: Vector3, col: Color, n := 6, radius := 5.0) -> void:
	for i in n:
		var d := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-0.6, 1.0), _rng.randf_range(-1.0, 1.0)).normalized()
		var k := emit(pos + d * radius * _rng.randf_range(0.6, 1.1), d.cross(Vector3.UP) * 2.0, 0.9, Color(col.lerp(Color.WHITE, _rng.randf() * 0.4), 1.0), _rng.randf_range(0.1, 0.2), i % 2, 0.0, 0.0)
		_pt[k] = pos
		_pf[k] = 1.0


func _spawn_mote(age_frac := 0.0) -> void:
	var life := _rng.randf_range(5.0, 9.0)
	var k := emit(Vector3(_rng.randf_range(-11.0, 11.0), _rng.randf_range(0.1, 5.5), _rng.randf_range(-13.0, 5.0)), Vector3(_rng.randf_range(-0.08, 0.08), _rng.randf_range(0.08, 0.3), 0.0),
			life, Color(0.72, 0.8, 1.0, 0.55), _rng.randf_range(0.05, 0.11), 1 if _rng.randf() < 0.4 else 0, 0.0, 0.0)
	_pl[k] = life * (1.0 - age_frac)


func _tick_motes(dt: float) -> void:
	_mote_acc += dt * (3.0 if lite else 5.5) * (1.0 + 2.5 * charge_k + float(placed_n) * 0.08)
	while _mote_acc >= 1.0:
		_mote_acc -= 1.0
		if _pn < _pmax - 60:
			_spawn_mote()
	# 蓄力：光点顺着光柱往上卷
	if charge_k > 0.05 and _rng.randf() < 0.6:
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(0.4, 2.6) * (1.0 - 0.5 * charge_k)
		emit(Vector3(cos(a) * r, _rng.randf_range(0.0, 1.0), sin(a) * r), Vector3(-sin(a) * 2.0, 6.0 + 10.0 * charge_k, cos(a) * 2.0), 0.9,
				Color(Color(0.8, 0.88, 1.0).lerp(KEY_COL["guhun"], boost * 0.6), 0.9), _rng.randf_range(0.08, 0.18), 1, -2.0, 0.2)


func _tick_parts(dt: float) -> void:
	var i := _pn - 1
	while i >= 0:
		var life := _pl[i] - dt
		if life <= 0.0:
			_pn -= 1
			if i != _pn:
				_pp[i] = _pp[_pn]
				_pv[i] = _pv[_pn]
				_pl[i] = _pl[_pn]
				_pml[i] = _pml[_pn]
				_pc[i] = _pc[_pn]
				_ps[i] = _ps[_pn]
				_pk[i] = _pk[_pn]
				_pg[i] = _pg[_pn]
				_pd[i] = _pd[_pn]
				_pt[i] = _pt[_pn]
				_pf[i] = _pf[_pn]
			i -= 1
			continue
		_pl[i] = life
		var v := _pv[i]
		if _pf[i] > 0.5:
			var to := _pt[i] - _pp[i]
			var d := to.length()
			if d < 0.25:
				_pl[i] = 0.0
			else:
				v = v.lerp(to / d * (4.0 + 14.0 / maxf(d, 0.5)), 1.0 - exp(-5.0 * dt))
		else:
			v *= exp(-_pd[i] * dt)
			v.y -= _pg[i] * dt
		_pv[i] = v
		_pp[i] += v * dt
		i -= 1
	var buf := _pbuf
	for k in _pn:
		var o := k * 20
		var p := _pp[k]
		var u := _pl[k] / maxf(_pml[k], 0.001)
		var c := _pc[k]
		var fade := minf((1.0 - u) * 8.0, 1.0) * minf(u * 2.5, 1.0)
		if _pk[k] > 0.5:
			fade *= 0.6 + 0.4 * sin(_T * 9.0 + float(k) * 1.7)
		buf[o] = 1.0
		buf[o + 1] = 0.0
		buf[o + 2] = 0.0
		buf[o + 3] = p.x
		buf[o + 4] = 0.0
		buf[o + 5] = 1.0
		buf[o + 6] = 0.0
		buf[o + 7] = p.y
		buf[o + 8] = 0.0
		buf[o + 9] = 0.0
		buf[o + 10] = 1.0
		buf[o + 11] = p.z
		buf[o + 12] = c.r
		buf[o + 13] = c.g
		buf[o + 14] = c.b
		buf[o + 15] = c.a * fade
		buf[o + 16] = _ps[k] * (0.6 + 0.4 * u)
		buf[o + 17] = float(k) * 0.7
		buf[o + 18] = _pk[k]
		buf[o + 19] = 0.0
	_mm.buffer = buf
	_mm.visible_instance_count = _pn


## 空间波动：从世界里一点（在画面上的位置）推开一圈折射波。strength = 挪多少（画面高的比例），max_r = 推到多大
func shock_at(w: Vector3, strength := 0.02, life := 0.7, max_r := 0.75) -> void:
	var wv := [_uv_of(w), 0.0, life, strength, max_r]
	if _waves.size() >= 4:
		_waves.pop_front()
	_waves.append(wv)


func chroma(v: float) -> void:
	_chroma = maxf(_chroma, v)


## 整个画面染一点品阶色（k = 0 收掉）
func wash(col: Color, k: float) -> void:
	if k > 0.0:
		_wash = col
	_wash_to = k


func _tick_present(dt: float) -> void:
	for i in range(_waves.size() - 1, -1, -1):
		var wv: Array = _waves[i]
		wv[1] = float(wv[1]) + dt
		if float(wv[1]) >= float(wv[2]):
			_waves.remove_at(i)
	for i in 4:
		var v := Vector4.ZERO
		if i < _waves.size():
			var wv: Array = _waves[i]
			var u := float(wv[1]) / float(wv[2])
			var c: Vector2 = wv[0]
			v = Vector4(c.x, c.y, float(wv[4]) * (1.0 - pow(1.0 - u, 2.2)), float(wv[3]) * pow(1.0 - u, 1.4))
		_pm.set_shader_parameter("wave%d" % i, v)
	_bulge = lerpf(_bulge, 0.0, 1.0 - exp(-7.0 * dt))
	_chroma = maxf(_chroma - dt * 0.05, 0.0)
	_focus = lerpf(_focus, _focus_to, 1.0 - exp(-5.0 * dt))
	_wash_k = lerpf(_wash_k, _wash_to, 1.0 - exp(-3.0 * dt))
	_pm.set_shader_parameter("bulge", Vector4(_bulge_c.x, _bulge_c.y, _bulge, 0.42))
	_pm.set_shader_parameter("chroma", _chroma)
	_pm.set_shader_parameter("focus_k", _focus)
	if _focus_j >= 0 and _focus_j < _slots.size():
		_pm.set_shader_parameter("focus_c", _uv_of((_slots[_focus_j] as Slot).rest))
	_pm.set_shader_parameter("wash", _wash)
	_pm.set_shader_parameter("wash_k", _wash_k)
