extends CanvasLayer
## 手机触屏操作层：左半屏虚拟摇杆（按下处即摇杆中心）、右半屏空白处拖动转镜头、右下一组按钮。
## 按钮只是把对应的输入动作按下 / 松开（Input.parse_input_event + InputEventAction），
## 所以长按蓄力、按住护体、按住聚气、短按闪现 / 长按疾行这些逻辑和键盘完全一致，不另写一套。
## 按钮按场合显示：空战才有的（剑诀、飞剑、对波、聚气）落地后收起；冷却中的按钮画一圈进度。
## 触屏设备上自动启用；桌面调试加命令行参数 `-- --touch`（鼠标当手指用）。
## 触点怎么认：
##   · 每根手指按下时定角色（按钮 / 摇杆 / 镜头），之后只认它的序号；摇杆和镜头各跟各的手指，可以同时动。
##   · 转镜头的位移自己拿前后两次位置相减，不用引擎给的 relative（网页版多指同时动时那个值会串到另一根手指上，镜头乱跳）。
##   · 抬起事件丢了也能自己恢复：游戏暂停（择境门的菜单）/ 面板打开 / 窗口失焦时全部松开；同一个序号再次按下先当旧的已抬起；
##     左半屏再按下一根手指就接管摇杆；网页版另外每隔一小会儿向浏览器对一次「现在屏幕上到底有哪几根手指」。
##   · 这一层在暂停时照常收事件（PROCESS_MODE_ALWAYS）：否则暂停期间抬起的手指永远收不到「抬起」，摇杆就卡在那儿了。
## 故意不写 class_name：用 preload 引用。

const Unl := preload("res://scripts/unlocks.gd")
const HeroDefs := preload("res://scripts/hero_defs.gd")      # 2026-12-03 武器表（换 / 轮盘）      # 2026-12-02 按等级开放：没开放的按钮不露（unlocks.gd）
const UiStyle := preload("res://scripts/ink_style.gd")      # 2026-11-24 界面重做：换成墨玉样式（接口同 ui_style.gd，见那个文件头）
## 2026-12-08「晴空漫画」换风格（_tasks/vivid/STYLE.md；用户：「二游，漫画风，轻松明亮，简约，高饱和，有设计感……GUI 动效流畅」）：
##   圆钮 = 深色半透圆片 + 粗白圈（垫一圈墨）+ 得意黑白字墨描边；主攻击钮粉色粗描边 + 右下一枚黄绿小三角；
##   冷却 = 扇形遮罩 + 前沿黄绿线 + 大号斜体秒数；可用的技能键一圈黄绿边轻呼吸；按下变粉、下沉缩一下、松手回弹；冷却转完弹一下 + 一圈黄绿往外扩；
##   摇杆 = 四段斜切的准星环 + 推的方向一枚黄绿楔形；武器轮盘 = 斜切扇区，指着的那格粉色。
## 画法改成「每颗按钮一个节点、样子变了才重画」（原来整层每帧全部重画）：每帧只算每颗键的 look（要画什么），和上一帧一样就不重画；
##   冷却在转 / 有闪烁提示的键才每帧重画；按下 / 弹一下改节点的 scale / position，呼吸的边改子节点的 modulate —— 都不用重画。
const VK := preload("res://scripts/vivid/vk.gd")
const HK := preload("res://scripts/vivid/hud_pen.gd")      # 画进一支合批的笔（一个画布一次绘制调用，见那个文件头）
const LOOK_SENS := 0.0052
## 2026-11-21 QA BUG-08：手机上没法缩放镜头（桌面是滚轮 3~16 米）。已有一根手指在转镜头时，镜头区再按下第二根 = 双指缩放，
## 两指张开拉近、捏拢拉远，范围和 camera_rig.gd 的滚轮一样；缩放期间不转镜头，先抬起的那根如果是转镜头的，留下的那根接着转
const ZOOM_MIN := 3.0
const ZOOM_MAX := 16.0
## 普通界面控件（背包圆按钮、拾取卡片那一列、小地图）进这个分组：手指按在它们上面时这一层不接管，
## 不然点卡片 / 上下滑卡片的同时镜头也跟着转。控件自己靠触摸模拟出来的鼠标事件收点击。
const UI_GROUP := "touch_ui"
const STICK_R := 110.0

## id | 字 | 动作 | 相对角的偏移 | 半径 | 场合（all / air）| 锚点（br 右下 / tr 右上）
## 右下角打起来只有五个：攻 / 御 / 闪 常驻，剑 / 诀 腾空且附近有敌人时出现（见 _btn_on）。
##   · 御：按住护体；一直按着、没人在打自己时转成聚气（原来单独的「聚」）
##   · 诀：三式剑诀合成一个，每按一次按顺序放下一式
##   · 罡：大乘大招（大罡剑阵），只有大乘且灵力够时才浮出来
## 右上角：飞（原来的「腾」和「遁」合一：地面点一下起飞 / 低境界是跳、长按起飞；空中点一下转光遁 / 降落）。
## 　2026-12-17 起通用飞行注释掉了，这颗改成「跳」（结丹起地上点 = 腾空空战），见 BUTTONS 的 move。
## 背包不在这一层：画面右上角的圆按钮（大世界 raid_hud.gd 的背包 / 大厅 hud.gd 的洞府）是普通按钮，触屏直接点。
## 结丹起按「攻」会直接腾空进空战，所以不再需要单独的「腾空」键。境± 是调试用的，只在大厅显示。
## 阵（飞剑阵，键盘 Q）：大厅里常驻；大世界里附近有敌人、或者剑阵正开着时才浮出来（见 _btn_on）。
const BUTTONS := [
	{"id": "attack", "text": "攻", "action": "attack", "off": Vector2(-165, -165), "r": 86.0, "mode": "all", "anchor": "br"},
	{"id": "guard", "text": "御", "action": "guard", "off": Vector2(-335, -105), "r": 58.0, "mode": "all", "anchor": "br"},
	{"id": "dash", "text": "闪", "action": "sprint", "off": Vector2(-100, -335), "r": 54.0, "mode": "all", "anchor": "br"},
	{"id": "shot", "text": "剑", "action": "air_shot", "off": Vector2(-250, -330), "r": 56.0, "mode": "air", "anchor": "br"},
	{"id": "art", "text": "诀", "action": "skill_next", "off": Vector2(-390, -255), "r": 56.0, "mode": "air", "anchor": "br"},
	{"id": "ult", "text": "罡", "action": "ult", "off": Vector2(-520, -150), "r": 50.0, "mode": "ult", "anchor": "br"},
	# 2026-11-25 觉醒键（英雄档）：觉醒槽满了才浮出来，点一下就觉醒（键盘 V）
	{"id": "awk", "text": "觉", "action": "gather", "off": Vector2(-560, -290), "r": 50.0, "mode": "awk", "anchor": "br"},
	# 2026-11-26 化龙果实（英雄档，键盘 X）：化龙中画龙色底 + 外圈剩余时间、字写剩几秒；冷却中扫圈
	{"id": "fruit", "text": "果", "action": "fruit", "off": Vector2(-655, -215), "r": 50.0, "mode": "fruit", "anchor": "br"},
	# 2026-12-03 武器「换」（顶替原来法诀的「诀」那个位置；法诀成了武器，拿着法诀点「攻」放）：点一下切下一把，长按出小轮盘挑（键盘 1 2 3 / Tab）。
	# 字 = 手里那把（拳 / 剑 / 诀），底下一枚小「换」；开放了两把以上才露
	{"id": "weapon", "text": "换", "action": "weapon_next", "off": Vector2(-95, -465), "r": 54.0, "mode": "weapon", "anchor": "br"},
	# 2026-12-17 用户：通用的超能飞行先注释掉（见 Player._unhandled_input），这颗键改成「跳」：地上结丹起点一下 = 腾空空战，低境界 = 跳。
	# 原来：{"id": "move", "text": "飞", "action": "fly", ...}。开车时照旧由载具换成「下」（_kit_btn）
	{"id": "move", "text": "跳", "action": "jump", "off": Vector2(-80, 262), "r": 46.0, "mode": "all", "anchor": "tr"},
	{"id": "summon", "text": "阵", "action": "summon", "off": Vector2(-190, 262), "r": 40.0, "mode": "all", "anchor": "tr"},
	{"id": "car", "text": "车", "action": "vehicle", "off": Vector2(-190, 372), "r": 40.0, "mode": "all", "anchor": "tr"},      # 2026-12-17 VH-01：召车（离停着的车近 = 上车）
	{"id": "rp", "text": "境-", "action": "realm_prev", "off": Vector2(-262, 58), "r": 36.0, "mode": "all", "anchor": "tr"},
	{"id": "rn", "text": "境+", "action": "realm_next", "off": Vector2(-172, 58), "r": 36.0, "mode": "all", "anchor": "tr"},
]
const MOVE_HOLD := 0.4     # 低境界：「飞」按住这么久 = 起飞（点按是跳）
## 2026-11-24 英雄档（搜打撤 PvP）：剑 / 诀 / 阵 / 罡 这四个按钮就是 E / Z / Q / R 四个技能键，字按英雄换（kit 的 touch_text：
## 御剑 剑 / 诀 / 阵 / 罡，苍鸿 瞬 / 回 / 月 / 刃，觉醒后 狱 / 域 / 天 / 归），腾空才露出来；阵 / 罡 挪到攻击键那一簇里（下面的位置）
const HERO_SLOT := {"shot": 0, "art": 1, "summon": 2, "ult": 3}
## 2026-12-09 美术交的按钮图标（_tasks/art_requests/：只画图标本体，圆底 / 外圈 / 冷却扫圈照旧程序画）。
## 有图画图、没图退回字；键上换成临时字（脱 / 瞬 / 收 / 掷 / 遁 / 落、化龙剩几秒、锁）的时候照旧写字。
const ICON_DIR := "res://assets/ui/touch/"
const SLOT_KEY := ["e", "z", "q", "r"]       # 技能四键 = E / Z / Q / R（HERO_SLOT 的下标）
const ICON_K := 1.32                         # 图标边长 = 半径 × 这个（256 的图里主体约占 200）
static var _icons := {}                      # 路径 → Texture2D（没有这张图存 null，免得每帧问磁盘）
const HERO_POS := {"summon": [Vector2(-480, -130), 52.0], "ult": [Vector2(-395, -410), 52.0]}

var player: Player
var cam: CameraRig
var font: Font

## 正式关卡（搜打撤）：不摆满屏按钮。调试用的（阵、境±）收掉；空战的进阶按钮（波、聚、剑、三式剑诀）
## 只在腾空且附近有敌人时才浮出来，平时只有 摇杆 + 攻 / 御 / 闪 / 飞。
var compact := false
var _foe_near := false
var _foe_t := 0.0
## PF-07e（R-19）：空战按钮提示里「瞬身提示圈」「弹开气弹」两个判断（air_melee.vanish_cue / swat_cue）各要
## get_nodes_in_group("air_foes") 遍历一遍。原来 _btn_look 每颗露出来的键都问一遍 vanish_cue（交战中一帧十来次取组）；
## 同一帧里答案不会变，改成按帧缓存：一帧最多各问一次（见 _vanish_cue / _swat_cue）
var _vanish_f := -1
var _vanish_v := false
var _swat_f := -1
var _swat_v := false
var blocked := false    # 背包等面板打开时：不接管触摸（让面板上的按钮收到点击）
# 联机场景只保留镜头导航按钮，断线和切图时立刻释放仍按住的导航动作。
var room_navigation := false
# 房间给了战斗席位才放出「攻」「觉」、四个技能键和「换」。什么时候露、冷却怎么画都照单机那一套。
# 果键只在支持独立变身的房间转交服务端，不能触发单机吃果或退出。
var room_combat := false
var room_fruit := false
var room_inherit := ""
# 复用同步器确认的本人面板。按钮显示不得给客户端增加开招或提前重置的能力。
const RoomMeter := preload("res://scripts/net_v2/inherit_view.gd")
var room_meter: RoomMeter
const RoomDefs := preload("res://scripts/inherit/inherit_defs.gd")
const RoomStore := preload("res://scripts/inherit/inherit_store.gd")
var room_guard := false
# 正式房硬直和被擒只由本席回执开启，不能用旧单机状态猜提示。
var room_captive := false
var room_escape := false
# 房间接管位移后这三颗键只提供方向状态。退座时清掉旧触点，不能把仍按着的「升」解释成落地。
var room_riding := false:
	set(value):
		if room_riding == value:
			return
		room_riding = value
		_rv_last = -1.0e9
		if not value:
			for idx: int in _acts.keys():
				if _acts[idx] in ["ride_up", "ride_down", "ride_dash"]:
					_touch_up(idx)
const ROOM_KEYS := ["attack", "guard", "awk", "shot", "art", "summon", "ult", "weapon", "fruit"]
const ROOM_ACTS := ["attack", "guard", "gather", "air_shot", "skill_next", "summon", "ult", "fruit"]
# 正按着放的是第几个技能，由主场景写。按着那颗键的手指拖动要能转视角，不然没手瞄。
var room_hold_slot := -1
var room_navigation_ready := false:
	set(value):
		room_navigation_ready = value
		if room_navigation and not value and _busy():
			_release_all()
## 2026-11-23 灵田：农场里「攻」换成种植按钮，字由 farm_plots.gd 每帧写（整备 / 播种 / 收获；"" = 照常写「攻」）。按下发的还是 attack，农场那边接走
var attack_text := ""
## 农场这类不打架的地方：打架用的按钮（御 / 剑 / 诀 / 罡 / 阵）收起来
var peace := false
const PEACE_HIDE := ["guard", "shot", "art", "ult", "summon", "fruit", "weapon"]
var drive: Node = null      # 2026-12-17 VH-01 载具（vehicle/vh_ctl.gd）：开车时 攻 / 闪 / 御 / 飞 换成 漂 / 氮 / 刹 / 下，别的键收起来
var _pad: Control
var _stick_view: Control      # 摇杆（推着 / 位置变了才重画）
var _under: Control           # 技能摇杆 / 攻键摇杆（按着拖的时候才每帧重画）
var _top: Control             # 武器轮盘 / 第一次用的引导（开着才每帧重画）
var _views: Array = []        # 每颗按钮一个 BtnView（下标同 BUTTONS）
var _cd_was: Array = []       # 上一帧的冷却比例（转完那一下弹一下）
var _stick_sig := []
var _under_was := false
var _top_was := false
var _stick_on := false   # 有手指在摇杆上（序号可能是任意整数，网页版在苹果手机上还会是负的，所以不拿序号 < 0 当「没有」）
var _stick_idx := 0
var _stick_origin := Vector2.ZERO
var _stick_vec := Vector2.ZERO
var _look_on := false
var _look_idx := 0
var _look_last := Vector2.ZERO
var _pinch_on := false     # QA BUG-08：第二根镜头手指（双指缩放）
var _pinch_idx := 0
var _pinch_pos := Vector2.ZERO
var _pinch_d := 0.0        # 上一次两指间距（像素）
var _web := false
var _web_t := 0.0
var _dbg := false            # 网页版地址带 ?ttdbg 时：把触控状态写到 window.__gds，方便在浏览器里用合成触摸事件自检
var _dbg_t := 0.0
var _dbg_rel := 0.0          # 引擎给的 relative 和自己算的位移差得最多的一次（像素）
var _held := {}          # 触点序号 → 按钮下标
var _down := {}          # 按钮下标 → true
## PF-98：按钮状态整套重算的频率上限。手机网页只有 20 来帧，20 次 / 秒等于每帧都算（真机这颗脚本每帧 2 ms），网页 / 手机档压到 8 次
static var RV_HZ := 8.0 if (OS.has_feature("web") or OS.get_cmdline_user_args().has("--web-tier")) else 20.0
static var _rv_base := OS.get_cmdline_user_args().has("--pf98-baseline")
var _rv_last := -1.0e9
var _rv_down_sig := 0
# 只在按键集合变动后重算签名，常驻帧无需分配 keys 数组。
static var _pf98b_base: bool = OS.get_cmdline_user_args().has("--pf98b-baseline")
var _rv_down_dirty: bool = true
var _rv_live_views: Array[BtnView] = []
var _acts := {}          # 触点序号 → 实际按下的动作（「飞」按钮按场合发 jump 或 fly）
var _ui_touch := {}      # 触点序号 → 按在上面、要收抬起的界面（有 ui_touch 方法的，如小地图）
var _move_t := -1.0      # 「飞」按钮以「跳」按下后已按住多久（<0 = 没在按 / 已经转成起飞）
## 2026-12-03 武器「换」：按下的那根手指 {idx 触点, t 按了多久, o 按下处, open 轮盘开了, pick 轮盘上指着的武器 id}；空 = 没在按
var _wpn := {}
const WHEEL_HOLD := 0.3      # 按住这么久出轮盘（之前松手 = 切下一把）
const WHEEL_R := 132.0       # 轮盘上三枚离「换」多远
const WHEEL_ANG := [165.0, 210.0, 255.0]      # 三枚的方位（度；屏幕坐标 y 朝下：180 = 正左、270 = 正上）。「换」贴着右边，轮盘往左上展开
## 2026-11-27 化龙二期：英雄技能键按住后是技能摇杆（MOBA 式轮盘）：手指按下处为原点，左右拖 → kit.steer_input(槽, -1 … 1)（龙息 = 喷火左右转向）。
## 触点序号 → {slot 槽, o 按下的位置, v 拖了多少（像素）}；轮盘 / 方向指示 / 火量外圈按 kit.steer_state(槽) 画（{} = 这一槽没在用摇杆，不画）
var _sk_drag := {}
## 2026-12-15 按住持续、跟准星走的技能（拳的热视线 / 极寒吐息）：按着技能键的那根手指拖动 = 转视角（不然按着键就没手瞄了）。触点序号 → [槽, 按下的位置, 上一次的位置, 拖开了没有]；kit.hold_aim(槽) 说了算
var _hold_look := {}
const SKILL_STICK_R := 92.0    # 拖这么远（像素）= 打满
## 2026-12-07 攻键摇杆（雷神蓄力调角度，用户：「长按蓄力的时候我希望可以通过攻击摇杆调整角度」）：按住「攻」的那根手指 {idx, o 按下处, v 拖了多少}；
## 每帧把 v / ATK_STICK_R（长度 ≤ 1）写进 player 的 meta "atk_stick"（kit_inherit.atk_stick() 读）；kit 的 atk_stick_on() 为 true 时在攻键外画轮盘
var _atk_drag := {}
const ATK_STICK_R := 90.0
const ATK_STICK_DEAD := 10.0   # 拖不到这么多像素 = 没拖（按键时手指的自然抖动）


## 网页版：记下浏览器眼里「此刻还按在屏幕上的手指」。挂在 window 的捕获阶段，先于引擎自己的监听。
const WEB_JS := """(function(){
if(window.__gdt)return;
var s=window.__gdt={ids:'',seq:0};
function upd(e){var a=[];for(var i=0;i<e.touches.length;i++)a.push(e.touches[i].identifier|0);s.ids=a.join(',');s.seq++;}
['touchstart','touchmove','touchend','touchcancel'].forEach(function(k){window.addEventListener(k,upd,{capture:true,passive:true});});
function clr(){s.ids='';s.seq++;}
window.addEventListener('blur',clr);window.addEventListener('pagehide',clr);
document.addEventListener('visibilitychange',function(){if(document.hidden)clr();});
})();"""


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_web = OS.has_feature("web")
	if _web:
		JavaScriptBridge.eval(WEB_JS, true)
		_dbg = str(JavaScriptBridge.eval("location.search", true)).contains("ttdbg")
		if _dbg:
			# 网页自检：window.__ttraw = true 时走改之前的转镜头（画面当帧转到位）；每画完一帧把 时间 / yaw / 画面朝向 / 镜头距离 记进 window.__gdf，量滑屏顺不顺
			RenderingServer.frame_post_draw.connect(_dbg_frame)
	# _pad 只当容器（面板打开 / blocked 时整个藏起来）：摇杆一层、技能摇杆一层（压在键下面）、每颗键一个节点、轮盘 / 引导一层（压在最上面）
	_pad = Control.new()
	_pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_pad)
	_stick_view = _sub_layer(_draw_stick)
	_under = _sub_layer(_draw_under)
	for i in BUTTONS.size():
		var v := BtnView.new()
		v.tc = self
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.visible = false
		_pad.add_child(v)
		v.halo = RingFx.new()
		v.halo.visible = false
		v.add_child(v.halo)
		v.flare = RingFx.new()
		v.flare.visible = false
		v.add_child(v.flare)
		_views.append(v)
		_cd_was.append(0.0)
	_top = _sub_layer(_draw_top)


func _dbg_frame() -> void:
	if cam == null or not is_inside_tree():
		return
	var e := cam.global_transform.basis.get_euler()
	JavaScriptBridge.eval("(function(a){a.push([performance.now(),%.6f,%.6f,%.6f,%.6f,%d,%.3f,%d,%.6f]);if(a.length>8000)a.splice(0,2000);})(window.__gdf=window.__gdf||[])"
			% [cam.yaw, e.y, cam.pitch, e.x, int(_look_on), cam.zoom, int(_pinch_on), get_process_delta_time() / maxf(Engine.time_scale, 0.05)], true)


func _size() -> Vector2:
	return get_viewport().get_visible_rect().size


func _btn_pos(b: Dictionary) -> Vector2:
	var vs := _size()
	var off: Vector2 = b["off"]
	if _hero() and HERO_POS.has(str(b["id"])):
		return vs + ((HERO_POS[str(b["id"])] as Array)[0] as Vector2)
	if str(b["anchor"]) == "tr":
		return Vector2(vs.x + off.x, off.y)
	return vs + off


## 英雄技能键落地也露的场合：任何关卡里（2026-11-25 主干解耦 W4：同 hud.gd 的 _ground_skills，主城里不露；自检里没有 main 时为 false）
func _ex_ground() -> bool:
	var m := get_parent()
	return m != null and m.get("level") != null


## 英雄档（有技能脚本）
func _hero() -> bool:
	return player != null and player.hero_id != "" and player.kit != null and is_instance_valid(player.kit)


## 2026-12-02 凡阶 3C 接口（.claude/skills/inherit-forge/references/framework.md 第十一节）：攻 / 御 / 闪 / 飞 四颗键，
## 传承 kit 可以换字（btn_text(id)）/ 换这一下按下发的动作（btn_act(id)，松开发同一个）；返回 "" = 照常。技能四键走 kit 的 touch_text
const KIT_BTNS := ["attack", "guard", "dash", "move"]
func _driving() -> bool:
	return drive != null and is_instance_valid(drive) and bool(drive.get("driving"))


func _kit_btn(m: String, id: String) -> String:
	if _driving():
		return str(drive.call("touch_text" if m == "btn_text" else "touch_act", id))
	if room_navigation or not KIT_BTNS.has(id) or not _hero() or not player.kit.has_method(m):
		return ""
	return str(player.kit.call(m, id))


## 2026-12-03 灵阶批 A（离火火候）：传承 kit 给攻 / 御 / 闪 / 飞加一圈量条 —— btn_ring(id) 返回 [0~1, 颜色]，[] = 不画
func _kit_ring(id: String) -> Array:
	if _driving():
		return drive.call("touch_ring", id)
	if room_navigation or not KIT_BTNS.has(id) or not _hero() or not player.kit.has_method("btn_ring"):
		return []
	var v: Variant = player.kit.call("btn_ring", id)
	return v as Array if v is Array and (v as Array).size() >= 2 else []


func _btn_r(b: Dictionary) -> float:
	if _hero() and HERO_POS.has(str(b["id"])):
		return float((HERO_POS[str(b["id"])] as Array)[1])
	return float(b["r"])


func _btn_on(b: Dictionary) -> bool:
	if _driving():
		return bool(drive.call("touch_on", str(b["id"])))
	if room_navigation and not (room_combat and str(b["id"]) in ROOM_KEYS):
		return str(b["id"]) in ["move", "dash"]
	if str(b["id"]) == "car":
		return drive != null and is_instance_valid(drive) and not peace and str(drive.call("block")) == ""
	var air := player != null and player.st == Player.St.AIR
	if room_navigation and HERO_SLOT.has(str(b["id"])) and not (air and _hero()):
		return false      # 房间里技能只有腾空才放得出来
	if peace and PEACE_HIDE.has(str(b["id"])):
		return false
	if room_navigation:
		# 本人回执已确认形态时，不能让法诀或原兵器的显隐条件遮住传承四槽。
		# 正式房御沿用原动作的解锁检查，只有本轮支持护体的空中真人才显示。
		# 驭龙的「降」只认本人已上座，不能要求本机空战控制器也启动驭龙。
		if b["id"] == "guard" and room_riding:
			return true
		if b["id"] == "guard" and (not room_guard or not air):
			return false
		if b["id"] == "fruit":
			return room_fruit and air and _hero() and player.fruit != null and int(player.fruit.call("btn_mode")) > 0
		if room_inherit != "" and HERO_SLOT.has(str(b["id"])):
			# 化龙人形四槽已由同一房间时钟验招，显示仍按本命解锁数，不跟本地假冷却。
			return true
	if str(b["id"]) == "guard" and not Unl.has("guard") and not (player != null and player.air.riding()):
		return false      # 2026-12-02：护体炼气二层开放（驭龙时这颗是「降」，照露）
	if _hero():
		var bid := str(b["id"])
		if HERO_SLOT.has(bid):
			# 英雄档：四个技能键腾空（空战）才有；御剑的「罡」只在觉醒中
			# 2026-11-24 REG（F_ui 请求，gap-skills-hidden-ground 触屏那一半）：关卡里地上也露，同 hud.gd 的桌面技能框（2026-11-25 起任何关卡）
			# 2026-12-03 拿着法诀：四个技能键收起来（法诀只有「攻」）
			return (air or (_ex_ground() and not player.is_downed())) and not player.fajue_mode() and bool(player.kit.call("btn_visible", int(HERO_SLOT[bid])))
		if bid == "rp" or bid == "rn":
			return false
	if str(b["mode"]) == "weapon":
		return _hero() and player.weapons_open().size() >= 2 and not player.is_downed() and not player.dead
	if str(b["mode"]) == "awk":
		return _hero() and air and player.air.awaken >= 100.0 and player.air.awake_t <= 0.0 and not player.fajue_mode()
	if str(b["mode"]) == "fruit":
		# 只英雄档（别的档 match 末尾会 return true，所有人都看得到）；同技能键：腾空 / 关卡里地上才露
		# 2026-11-26 晚 上古传承：装配了能用的传承才露（没装配 = 不显示；字是那枚传承的字形，见下面画字处）
		# 2026-12-02 按等级开放：btn_mode 0 不露 / 1 能用 / 2 锁着（本命品阶高过境界，露着让人知道几层开放）
		return _hero() and player.fruit != null and int(player.fruit.call("btn_mode")) > 0 and (air or (_ex_ground() and not player.is_downed()))
	if str(b["mode"]) == "ult":
		# 大招：大乘、能放、灵力够时才浮出来
		return player != null and Realm.art(player.realm) == 6 and player.can_ult() and not player.ult.active \
				and player.mp >= player.mp_max() * player.ult.COST
	if compact:
		var id := str(b["id"])
		if id == "summon":
			# 飞剑阵（键盘 Q）：附近有敌人时才浮出来；开着的时候一直留着（好点一下收起）
			return player != null and (_foe_near or player.mp_busy)
		if id == "rp" or id == "rn":
			return false
		if id == "shot" and player != null and player.air.can_accept_clash():
			return air
		if str(b["mode"]) == "air":
			return air and _foe_near
	match str(b["mode"]):
		"air":
			return air
		"ground":
			return not air
	return true


# 手指编号与抬起沿沿用同一张表，避免新建按住状态漏掉失焦、面板或指针复用。
func ride_held(action: String) -> bool:
	return room_riding and _acts.find_key(action) != null


func _fire(action: String, pressed: bool) -> void:
	if action in ["ride_up", "ride_down", "ride_dash"]:
		return
	# 触屏注入的 InputEventAction 不依赖键位，同样只能发飞行和导航动作。
	if room_navigation and action not in ["fly", "jump", "sprint"]:
		# 换个名字交给主场景发给房间。不能按原动作名发：本机的空战脚本还在跑，
		# 会当成长按蓄力或聚气，在本地打出一记重击、自己涨蓝涨觉醒槽。
		# 松手也要报，热视线、寒气、剑气都是按住才放。席位没了也照报，主场景没按着就当没事。
		if action in ROOM_ACTS and (room_combat or not pressed):
			_room_fire(action, pressed)
		return
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	ev.strength = 1.0 if pressed else 0.0
	Input.parse_input_event(ev)


func _room_fire(action: String, pressed: bool) -> void:
	var tap := InputEventAction.new()
	tap.action = "room_" + action
	tap.pressed = pressed
	tap.strength = 1.0 if pressed else 0.0
	Input.parse_input_event(tap)


func _busy() -> bool:
	return _stick_on or _look_on or _pinch_on or not _held.is_empty()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		if is_inside_tree() and _busy():
			_release_all()


func _input(e: InputEvent) -> void:
	if blocked or get_tree().paused or (room_navigation and not room_navigation_ready):
		if _busy():
			_release_all()
		return
	if e is InputEventScreenTouch:
		var t := e as InputEventScreenTouch
		if t.pressed:
			_touch_down(t.index, t.position)
		else:
			_touch_up(t.index)
		get_viewport().set_input_as_handled()
	elif e is InputEventScreenDrag:
		var d := e as InputEventScreenDrag
		if _stick_on and d.index == _stick_idx:
			_set_stick((d.position - _stick_origin) / STICK_R)
		elif _pinch_on and (d.index == _pinch_idx or (_look_on and d.index == _look_idx)):
			# 双指缩放：两指间距变大 = 拉近（zoom 变小）；用前后位置自己算，不用引擎给的 relative（网页多指时会串）
			if d.index == _pinch_idx:
				_pinch_pos = d.position
			else:
				_look_last = d.position
			var nd := maxf(_pinch_pos.distance_to(_look_last), 1.0)
			if cam != null and _pinch_d > 1.0:
				cam.zoom = clampf(cam.zoom * _pinch_d / nd, ZOOM_MIN, ZOOM_MAX)
				cam.touch_look()
			_pinch_d = nd
		elif _hold_look.has(d.index):
			var hl: Array = _hold_look[d.index]      # [槽, 按下的位置, 上一次的位置, 拖开了没有]
			var hd := d.position - (hl[2] as Vector2)
			hl[2] = d.position
			if not bool(hl[3]) and d.position.distance_to(hl[1]) > ATK_STICK_DEAD:
				hl[3] = true      # 手指自然抖那几像素不算在瞄
			var aiming := room_hold_slot == int(hl[0]) if room_navigation \
					else _hero() and player.kit.has_method("hold_aim") and bool(player.kit.call("hold_aim", int(hl[0])))
			if bool(hl[3]) and aiming:
				_look_by(hd)
		elif _sk_drag.has(d.index):
			_skill_drag(d.index, d.position)
		elif not _atk_drag.is_empty() and int(_atk_drag["idx"]) == d.index:
			_atk_drag["v"] = (d.position - (_atk_drag["o"] as Vector2)).limit_length(ATK_STICK_R * 1.2)
			_atk_stick_out()
		elif not _wpn.is_empty() and int(_wpn["idx"]) == d.index:
			_wpn_drag(d.position)
		elif _look_on and d.index == _look_idx:
			var dl := d.position - _look_last
			_look_last = d.position
			if _dbg:
				_dbg_rel = maxf(_dbg_rel, (d.relative - dl).length())
			_look_by(dl)
		get_viewport().set_input_as_handled()


## 手指滑了 dl 像素 → 转视角
func _look_by(dl: Vector2) -> void:
	if cam != null and dl.length() < _size().x * 0.35:     # 一步跨过小半个屏幕的不是手指在滑
		var p0 := cam.pitch
		cam.yaw -= dl.x * LOOK_SENS
		cam.pitch = clampf(cam.pitch - dl.y * LOOK_SENS, CameraRig.PITCH_MIN, CameraRig.PITCH_MAX)
		cam.touch_look(-dl.x * LOOK_SENS, cam.pitch - p0)     # 画面按真实时间摊开播放（camera_rig.gd 的 TOUCH_W），yaw / pitch 本身当帧到位


func _touch_down(idx: int, pos: Vector2) -> void:
	_touch_up(idx)      # 这个序号上要是还挂着没收到「抬起」的旧触点，先当它抬起了
	for i in BUTTONS.size():
		var b: Dictionary = BUTTONS[i]
		if _btn_on(b) and pos.distance_to(_btn_pos(b)) <= _btn_r(b) * 1.15:
			if _down.has(i):
				# 这个按钮上还压着一根（多半是丢了抬起的死触点）：换成新按下的这根
				for old: int in _held.keys():
					if int(_held[old]) == i:
						_touch_up(old)
			_held[idx] = i
			_down[i] = true
			_rv_down_dirty = true
			_press_fx(i, true)
			if str(b["id"]) == "weapon":
				# 「换」不当场发动作：松手时看按了多久（点按 = 下一把、长按 = 轮盘上挑的那把）
				_wpn = {"idx": idx, "t": 0.0, "o": pos, "open": false, "pick": ""}
				_acts[idx] = ""
				return
			var act: String = b["action"]
			# 只在按下的这一刻确定用途，不向原飞行和护体控制器注入第二份事件。
			if room_riding and b["id"] in ["move", "guard", "dash"]:
				act = "ride_up" if b["id"] == "move" else ("ride_down" if b["id"] == "guard" else "ride_dash")
			elif str(b["id"]) == "move" and player != null and player.st == Player.St.GROUND and not player.is_light_mode():
				act = "jump"      # 炼气 / 筑基在地面：点一下是跳（2026-12-17 起按住也不再起飞）
				#_move_t = 0.0
			elif str(b["id"]) == "move" and player != null and player.air.riding():
				act = "jump"      # 2026-11-27 觉醒驭龙：右上角这颗按住 = 龙往上升（字写「升」）
			var ka := _kit_btn("btn_act", str(b["id"]))
			if ka != "":
				act = ka      # 2026-12-02 凡阶 3C：传承 kit 换这一下发的动作（踏云 / 荡丝 / 冲浪：「飞」= 跳）
				_move_t = -1.0
			_acts[idx] = act
			# 松手仍归按下的槽，不能进入当前兵器的单机转向回调。
			if room_navigation and room_inherit != "" and HERO_SLOT.has(str(b["id"])):
				_hold_look[idx] = [int(HERO_SLOT[str(b["id"])]), pos, pos, false]
			elif _hero() and HERO_SLOT.has(str(b["id"])) and player.kit.has_method("steer_input"):
				_sk_drag[idx] = {"slot": int(HERO_SLOT[str(b["id"])]), "o": pos, "v": Vector2.ZERO}
			elif _hero() and HERO_SLOT.has(str(b["id"])) and player.kit.has_method("hold_aim"):
				_hold_look[idx] = [int(HERO_SLOT[str(b["id"])]), pos, pos, false]
			if str(b["id"]) == "attack":
				_atk_drag = {"idx": idx, "o": pos, "v": Vector2.ZERO}
				_atk_stick_out()
			_fire(act, true)
			return
	for n: Node in get_tree().get_nodes_in_group(UI_GROUP):
		var c := n as Control
		if c != null and c.is_visible_in_tree() and c.get_global_rect().has_point(pos):
			# 2026-11-23 神识：要认点按 / 长按的界面（小地图）自己收按下 / 抬起——第二根手指不会被系统当成鼠标，只靠鼠标事件收不到
			if c.has_method("ui_touch"):
				c.call("ui_touch", idx, true)
				_ui_touch[idx] = c
			return
	var vs := _size()
	if pos.x < vs.x * 0.42 and pos.y > vs.y * 0.25:
		# 左半屏 = 摇杆。已经有一根手指在摇杆上时由新按下的这根接管（两根手指同时放在摇杆区的情况基本只有旧的那根是死触点）
		_stick_on = true
		_stick_idx = idx
		_stick_origin = pos
		_set_stick(Vector2.ZERO)
	else:
		if _look_on and not _pinch_on and idx != _look_idx:
			# 已经有一根手指在转镜头：第二根 = 双指缩放（QA BUG-08）
			_pinch_on = true
			_pinch_idx = idx
			_pinch_pos = pos
			_pinch_d = maxf(pos.distance_to(_look_last), 1.0)
			return
		_look_on = true
		_look_idx = idx
		_look_last = pos


func _touch_up(idx: int) -> void:
	if _ui_touch.has(idx):
		var uc: Variant = _ui_touch[idx]
		_ui_touch.erase(idx)
		if is_instance_valid(uc):
			uc.call("ui_touch", idx, false)
	_sk_drag.erase(idx)
	_hold_look.erase(idx)
	if not _atk_drag.is_empty() and int(_atk_drag["idx"]) == idx:
		_atk_drag = {}
		_atk_stick_out()
	if _held.has(idx):
		var i: int = _held[idx]
		_held.erase(idx)
		_down.erase(i)
		_rv_down_dirty = true
		_press_fx(i, false)
		if not _wpn.is_empty() and int(_wpn["idx"]) == idx:
			_wpn_up()
		else:
			_fire(str(_acts.get(idx, BUTTONS[i]["action"])), false)
		_acts.erase(idx)
		if str(BUTTONS[i]["id"]) == "move":
			_move_t = -1.0
	if _stick_on and idx == _stick_idx:
		_stick_on = false
		_set_stick(Vector2.ZERO)
	if _pinch_on and idx == _pinch_idx:
		_pinch_on = false
	if _look_on and idx == _look_idx:
		_look_on = false
		if _pinch_on:
			# 双指里转镜头的那根先抬起：留下的那根接着转镜头
			_pinch_on = false
			_look_on = true
			_look_idx = _pinch_idx
			_look_last = _pinch_pos


## 技能摇杆：手指拖到哪（横向为主，竖向只画不用）→ kit.steer_input(槽, -1 … 1)
func _skill_drag(idx: int, pos: Vector2) -> void:
	var e: Dictionary = _sk_drag[idx]
	var v := (pos - (e["o"] as Vector2)).limit_length(SKILL_STICK_R * 1.15)
	e["v"] = v
	if _hero() and player.kit.has_method("steer_input"):
		player.kit.call("steer_input", int(e["slot"]), clampf(v.x / SKILL_STICK_R, -1.0, 1.0))


## 攻键摇杆的读数写到 player 上（长度 0~1；死区内 = ZERO）
func _atk_stick_out() -> void:
	if player == null or not is_instance_valid(player):
		return
	var v := Vector2.ZERO
	if not _atk_drag.is_empty():
		var px: Vector2 = _atk_drag["v"]
		if px.length() > ATK_STICK_DEAD:
			v = (px / ATK_STICK_R).limit_length(1.0)
	player.set_meta("atk_stick", v)


## kit 这会儿要不要攻键摇杆（雷神蓄力中 = true）：要的话攻键外画轮盘
func _atk_stick_on() -> bool:
	return _hero() and player.kit.has_method("atk_stick_on") and bool(player.kit.call("atk_stick_on"))


## 攻键摇杆的轮盘：键外一圈半透明的盘 + 四段斜切的准星环 + 跟着手指的小圆钮 + 从中心指过去的一根亮针（= 现在往哪偏）
## 2026-12-08 晴空漫画：画在 _under 层（压在键下面，不盖住键）；准星环同左边的移动摇杆，颜色还是传承的配色
func _draw_atk_stick(ci: HK.Pen, c: Vector2, r: float) -> void:
	var col := Color(0.62, 0.84, 1.0)
	if player.fruit != null and player.fruit.has_method("pal"):
		col = player.fruit.call("pal", "btn", col)
	var R := r + 50.0
	ci.draw_arc(c, (R + r) * 0.5, 0.0, TAU, 56, Color(HK.FACE, 0.34), R - r, true)      # 一圈盘面（不盖住键本身）
	for k in 4:
		var mid := PI * 0.25 + PI * 0.5 * float(k)
		HK.band(ci, c, R - 2.0, R + 3.0, mid - PI * 0.25 + 0.2, mid + PI * 0.25 - 0.2, Color(col, 0.8), 0.06)
	var v := Vector2.ZERO
	if not _atk_drag.is_empty():
		var px: Vector2 = _atk_drag["v"]
		if px.length() > ATK_STICK_DEAD:
			v = (px / ATK_STICK_R).limit_length(1.0)
	var kn := c + v * (R - 16.0)
	if v.length() > 0.01:
		ci.draw_line(c, kn, Color(VK.INK, 0.6), 8.0, true)
		ci.draw_line(c, kn, Color(col.lightened(0.45), 0.95), 4.0, true)
		HK.wedge(ci, c, R, v, v.length())
	HK.disc(ci, kn, 18.0, Color(HK.FACE, 0.92))
	HK.ring(ci, kn, 18.0, Color(col.lightened(0.2), 0.98), 3.0, 1.5)


## 这一槽的技能摇杆是哪根手指在拖（没有 → {}）
func _skill_drag_of(slot: int) -> Dictionary:
	for k: Variant in _sk_drag.keys():
		var e: Dictionary = _sk_drag[k]
		if int(e["slot"]) == slot:
			return e
	return {}


## 按住技能键时的技能摇杆（2026-11-27 化龙二期，像 MOBA 技能轮盘）：键外一圈半透明的轮盘 + 上方 ±75° 的可转扇面 +
## 火流现在朝哪（扇面上的亮针 + 小三角）+ 手指拖到哪（跟着手指的小圆钮）+ 键外圈 = 剩余火量（龙色，喷完前一直在缩）
## 2026-12-08 晴空漫画：画在 _under 层（压在键下面）；盘面深色、白细边，扇面两头斜切，颜色还是传承的配色
func _draw_skill_stick(ci: HK.Pen, c: Vector2, r: float, slot: int, ss: Dictionary) -> void:
	var aw := bool(ss.get("aw", false))
	var col := Color(1.0, 0.62, 0.22) if aw else Color(0.36, 0.82, 1.0)
	if player.fruit != null and player.fruit.has_method("pal"):
		col = player.fruit.call("pal", "btn_aw" if aw else "btn", col)
	var R := r + 46.0
	HK.disc(ci, c, R, Color(HK.FACE, 0.32))
	ci.draw_arc(c, R, 0.0, TAU, 56, Color(1, 1, 1, 0.4), 2.0, true)
	# 扇面：屏幕上方 ±75°（拖到头 = 转到头）
	var span := deg_to_rad(75.0)
	var up := -PI * 0.5
	var fan := PackedVector2Array([c])
	for k in 17:
		var a := up - span + span * 2.0 * float(k) / 16.0
		fan.append(c + Vector2(cos(a), sin(a)) * (R - 4.0))
	ci.draw_colored_polygon(fan, Color(col, 0.24))
	HK.band(ci, c, R - 6.0, R + 1.0, up - span, up + span, Color(col, 0.9), 0.08)
	# 火流现在的朝向（右正）
	var off := clampf(float(ss.get("off", 0.0)), -1.0, 1.0)
	var fa := up + off * span
	var fd := Vector2(cos(fa), sin(fa))
	ci.draw_line(c + fd * (r + 6.0), c + fd * (R + 10.0), Color(VK.INK, 0.6), 9.0, true)
	ci.draw_line(c + fd * (r + 6.0), c + fd * (R + 10.0), Color(col.lightened(0.45), 0.95), 5.0, true)
	var tip := c + fd * (R + 20.0)
	var sd := Vector2(-fd.y, fd.x)
	var tri := PackedVector2Array([tip, tip - fd * 16.0 + sd * 10.0, tip - fd * 16.0 - sd * 10.0])
	ci.fill(VK.inset(tri, -2.5), VK.INK)
	ci.fill(tri, col.lightened(0.5))
	# 手指：跟着拖的小圆钮（只用横向那一截，竖向压扁一点）
	var dr := _skill_drag_of(slot)
	if not dr.is_empty():
		var v: Vector2 = dr["v"]
		var kn := c + Vector2(clampf(v.x / SKILL_STICK_R, -1.0, 1.0) * (R - 18.0), clampf(v.y / SKILL_STICK_R, -1.0, 1.0) * 14.0 - (R - 18.0) * 0.25)
		HK.disc(ci, kn, 17.0, Color(HK.FACE, 0.92))
		HK.ring(ci, kn, 17.0, Color(col, 0.95), 3.0, 1.5)
	# 火量：键外圈（剩多少画多少）
	HK.meter(ci, c, r + 9.0, clampf(float(ss.get("fuel", 1.0)), 0.0, 1.0), col)


func _release_all() -> void:
	for uidx: int in _ui_touch.keys():
		var uc: Variant = _ui_touch[uidx]
		if is_instance_valid(uc):
			uc.call("ui_touch", uidx, false)
	_ui_touch.clear()
	for idx: int in _held.keys():
		var ra := str(_acts.get(idx, BUTTONS[int(_held[idx])]["action"]))
		if ra != "":
			_fire(ra, false)
	_held.clear()
	_wpn = {}
	_acts.clear()
	_sk_drag.clear()
	_hold_look.clear()
	_atk_drag = {}
	_atk_stick_out()
	_move_t = -1.0
	for di: int in _down.keys():
		_press_fx(di, false)
	_down.clear()
	_rv_down_dirty = true
	_stick_on = false
	_look_on = false
	_pinch_on = false
	_set_stick(Vector2.ZERO)


## 网页版：和浏览器对一次账，屏幕上已经没有的手指就地松开（系统手势、弹窗、切后台把「抬起」吞掉的情况）
func _sync_web() -> void:
	var raw = JavaScriptBridge.eval("window.__gdt?window.__gdt.ids:'?'", true)
	if not (raw is String) or str(raw) == "?":
		return
	var alive := {}
	for part: String in str(raw).split(",", false):
		alive[int(part)] = true
	for idx: int in _held.keys():
		if not alive.has(idx):
			_touch_up(idx)
	if _stick_on and not alive.has(_stick_idx):
		_touch_up(_stick_idx)
	if _look_on and not alive.has(_look_idx):
		_touch_up(_look_idx)
	if _pinch_on and not alive.has(_pinch_idx):
		_touch_up(_pinch_idx)


## 摇杆 → 四个移动动作的力度
func _set_stick(v: Vector2) -> void:
	_stick_vec = v.limit_length(1.0)
	var s := _stick_vec if _stick_vec.length() > 0.16 else Vector2.ZERO
	_axis("move_right", maxf(s.x, 0.0))
	_axis("move_left", maxf(-s.x, 0.0))
	_axis("move_back", maxf(s.y, 0.0))
	_axis("move_forward", maxf(-s.y, 0.0))


func _axis(action: String, v: float) -> void:
	if v > 0.0:
		Input.action_press(action, v)
	elif Input.is_action_pressed(action):
		Input.action_release(action)


func _process(dt: float) -> void:
	_refresh_views()
	if _dbg:
		_dbg_t -= dt
		if _dbg_t <= 0.0 and cam != null and player != null:
			_dbg_t = 0.08
			JavaScriptBridge.eval("window.__gds='%d|%d|%.2f|%.2f|%.4f|%.4f|%d|%d|%.1f|%.1f|%.1f'" % [int(_stick_on), int(_look_on), _stick_vec.x, _stick_vec.y,
					cam.yaw, cam.pitch, _held.size(), int(Input.is_action_pressed("attack")), player.global_position.x, player.global_position.z, _dbg_rel], true)
			CameraRig.touch_raw = bool(JavaScriptBridge.eval("!!window.__ttraw", true))     # 同一页里交替比 改之前 / 现在
	if _busy():
		if blocked or get_tree().paused:
			_release_all()
		elif _web:
			_web_t -= dt
			if _web_t <= 0.0:
				_web_t = 0.12
				_sync_web()
	if not _wpn.is_empty() and not bool(_wpn["open"]):
		_wpn["t"] = float(_wpn["t"]) + dt
		if float(_wpn["t"]) >= WHEEL_HOLD:
			_wpn["open"] = true
	if _move_t >= 0.0:
		_move_t += dt
		if _move_t >= MOVE_HOLD:
			_move_t = -1.0
			# 2026-11-20：已经靠「跳起来再点一下」起飞了（人不在地面状态）就不再发，不然长按等于紧接着又点了一下「落」
			if player == null or player.st == Player.St.GROUND:
				_fire("fly", true)
				_fire("fly", false)
	if compact and player != null:
		_foe_t -= dt
		if _foe_t <= 0.0:
			_foe_t = 0.3
			_foe_near = false
			var p := player.global_position
			for n: Node in get_tree().get_nodes_in_group("air_foes"):
				var n3 := n as Node3D
				if n3 != null and n3.global_position.distance_to(p) < 42.0 and n3.has_method("is_alive") and bool(n3.call("is_alive")):
					_foe_near = true
					break


## 按钮上的冷却比例（0 = 可用）和是否可用
func _btn_state(id: String) -> Vector2:
	if player == null:
		return Vector2(0.0, 1.0)
	if room_navigation and room_inherit != "":
		# 新服按本人实际槽位显示，旧服只画已解锁槽，不借用英雄的时钟。
		if HERO_SLOT.has(id):
			if room_meter != null and room_meter.active and room_meter.id == room_inherit:
				var slot := room_meter.skill_info(int(HERO_SLOT[id]))
				return Vector2(float(slot.cd_ratio), 1.0 if slot.ready else 0.0)
			return Vector2(0.0, 1.0 if RoomStore.skill_unlocked(room_inherit, int(HERO_SLOT[id])) else 0.0)
		if id == "attack":
			return Vector2(0.0, 1.0)
	if room_navigation and id == "fruit" and room_meter != null and room_meter.id != "":
		return Vector2(room_meter.cd_ratio(), 0.0)
	if id == "weapon":
		return Vector2(0.0, 1.0 if player.swap_block() == "" else 0.0)
	if id == "attack" and player.fajue_mode() and player.fajue != null:
		# 2026-12-03 拿着法诀：「攻」上画诀链的出手间隔 / 回气（原来画在「诀」上）
		return Vector2(float(player.fajue.call("cd_ratio")), 1.0 if bool(player.fajue.call("usable")) else 0.0)
	if id == "fruit" and _hero() and player.fruit != null:
		var fr: Node = player.fruit
		if bool(fr.get("active")):
			return Vector2(0.0, 1.0)
		return Vector2(float(fr.call("cd_ratio")), 1.0 if bool(fr.call("can_eat")) else 0.0)
	if _hero() and HERO_SLOT.has(id):
		var si := int(HERO_SLOT[id])
		if player.kit.has_method("steer_state") and not (player.kit.call("steer_state", si) as Dictionary).is_empty():
			return Vector2(0.0, 1.0)      # 按住喷火中：键是亮的（冷却从停火才开始转）
		return Vector2(float(player.kit.call("cd_ratio", si)), 1.0 if bool(player.kit.call("skill_ready", si)) else 0.0)
	var a := player.air
	match id:
		"art":
			return Vector2(a.art_cd(), 1.0 if a.skill_ready(a.next_skill()) else 0.0)
		"shot":
			return Vector2(0.0, 1.0 if player.mp >= a.SHOT_MP else 0.0)
	return Vector2(0.0, 1.0)


## 冷却还剩几秒（键上写大号斜体数字）：拿得到的几种（技能键 / 果 / 法诀）；拿不到 = -1（只画扇形）
func _cd_secs(id: String) -> float:
	if player == null:
		return -1.0
	# 同步包已经给出实际剩余步，数字不能再查本地技能脚本。
	if room_navigation and room_meter != null:
		if id == "fruit" and room_meter.id != "":
			return room_meter.cd_t
		if room_meter.active and room_meter.id == room_inherit and HERO_SLOT.has(id):
			return float(room_meter.skill_info(int(HERO_SLOT[id])).left)
	if id == "fruit" and _hero() and player.fruit != null:
		var fv: Variant = player.fruit.get("cd_t")
		return float(fv) if fv != null else -1.0
	if id == "attack" and player.fajue_mode() and player.fajue != null:
		var jv: Variant = player.fajue.get("cd")
		return float(jv) if jv != null else -1.0
	if _hero() and HERO_SLOT.has(id) and player.kit.has_method("_cd_left"):
		var si := int(HERO_SLOT[id])
		var aw := false
		if player.kit.has_method("_aw"):
			aw = bool(player.kit.call("_aw", si))
		elif player.kit.has_method("_awake"):
			aw = bool(player.kit.call("_awake"))
		return float(player.kit.call("_cd_left", si, aw))
	return -1.0


# ---------- 2026-12-08 晴空漫画：每颗键一个节点，样子变了才重画 ----------

## 圆片的几种底（look["face"]）
const F_BASE := 0       # 深色半透
const F_DOWN := 1       # 按下：粉
const F_HINT := 2       # 这一下有特殊用法（追 / 反 / 踏 / 弹 / 擒 / 雨）：黄绿底墨字
const F_TEAL := 3       # 挣脱 / 受身（脱）：青底墨字
const F_ACCEPT := 4     # 可以接波（对波）：粉色一鼓一鼓（每帧重画）
const F_CLASH := 5      # 对波 / 拳劲对拼连点：黄色闪（每帧重画）
const F_AWK := 6        # 觉醒槽满：黄底墨字
const F_FRUIT := 7      # 传承变身中：传承色压暗的底


## 一颗键的画面：节点原点 = 键的圆心（position 每帧跟着 _btn_pos 走，不重画）；look 是这一帧要画什么，变了才 queue_redraw
class BtnView extends Control:
	var tc: Object
	var look := {}
	var halo: RingFx              # 可用时那圈呼吸的边（只改 modulate / scale）
	var flare: RingFx             # 冷却转完那一下往外扩的一圈
	var sink := 0.0               # 按下沉多少像素（补间改）
	var at := Vector2.ZERO        # PF-98：上次整套重算时的位置（中间帧只加 sink）
	var tw: Tween

	func _draw() -> void:
		tc.call("_draw_btn", self, look)


## 一个圆环（呼吸的边 / 往外扩的那圈）：只在半径 / 颜色变了时重画
## 2026-12-11 PK-01：用 Node2D 不用 Control —— Control 的 scale 每改一次整块重画一遍，这圈边每帧都在缩放
class RingFx extends Node2D:
	var r := 50.0
	var col := Color.WHITE
	var w := 4.0
	var tw: Tween
	const PenK := preload("res://scripts/vivid/hud_pen.gd")

	func _draw() -> void:
		var p := PenK.Pen.new()
		p.draw_arc(Vector2.ZERO, r, 0.0, TAU, 0, Color(0.02, 0.025, 0.05, col.a * 0.6), w + 3.0)
		p.draw_arc(Vector2.ZERO, r, 0.0, TAU, 0, col, w)
		p.flush(self)


## 一层满屏的画布（摇杆 / 技能摇杆 / 轮盘）
func _sub_layer(fn: Callable) -> Control:
	var c := Control.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(fn)
	_pad.add_child(c)
	return c


## 按下：缩到 0.88、往下沉 4 像素（快）；松手：弹回原样（TRANS_BACK 过冲一点 = 回弹）
func _press_fx(i: int, down: bool) -> void:
	if i < 0 or i >= _views.size():
		return
	var v: BtnView = _views[i]
	if v.tw != null and v.tw.is_valid():
		v.tw.kill()
	v.tw = v.create_tween().set_parallel(true)
	if down:
		v.tw.tween_property(v, "scale", Vector2.ONE * 0.88, 0.06).set_ease(Tween.EASE_OUT)
		v.tw.tween_property(v, "sink", 4.0, 0.06)
	else:
		v.tw.tween_property(v, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		v.tw.tween_property(v, "sink", 0.0, 0.18).set_ease(Tween.EASE_OUT)


## 弹一下（冷却转完 / 键刚浮出来）；flare = 再放一圈黄绿往外扩
func _pop(i: int, k: float, flare: bool) -> void:
	var v: BtnView = _views[i]
	if _down.has(i):
		return
	if v.tw != null and v.tw.is_valid():
		v.tw.kill()
	v.sink = 0.0
	v.scale = Vector2.ONE * k
	v.tw = v.create_tween()
	v.tw.tween_property(v, "scale", Vector2.ONE, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if not flare:
		return
	var f: RingFx = v.flare
	if f.tw != null and f.tw.is_valid():
		f.tw.kill()
	f.r = float(v.look.get("r", 50.0)) + 3.0
	f.col = VK.LIME
	f.w = 5.0
	f.queue_redraw()
	f.visible = true
	f.scale = Vector2.ONE
	f.modulate.a = 1.0
	f.tw = f.create_tween().set_parallel(true)
	f.tw.tween_property(f, "scale", Vector2.ONE * 1.55, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	f.tw.tween_property(f, "modulate:a", 0.0, 0.42).set_ease(Tween.EASE_IN)
	f.tw.chain().tween_callback(f.hide)


## 每帧：算每颗键的 look，变了才重画；摇杆 / 技能摇杆 / 轮盘层按需重画
var _vf := 0


func _refresh_views() -> void:
	if _pf98b_base or _pad.visible == blocked:
		_pad.visible = not blocked
	if blocked:
		return
	var now := float(Time.get_ticks_msec()) * 0.001
	var breath := 0.5 + 0.5 * sin(now * 3.4)
	# PF-98（2026-12-11）：每颗键的状态（_btn_look：冷却、可用、提示字……）原来每帧整套重算再比字典，手机网页上是每帧脚本开销第一名。
	# 改成最多每秒 RV_HZ 次整套重算；手指按下 / 松开（_down 变了）立刻整套重算；中间帧只做呼吸边和动态提示圈的重画。--pf98-baseline 回到每帧整套
	var down_sig: int = _rv_down_sig
	if _pf98b_base or _rv_down_dirty:
		down_sig = hash(_down.keys())
		_rv_down_dirty = false
	var full := _rv_base or down_sig != _rv_down_sig or now - _rv_last >= 1.0 / RV_HZ or _rv_last > now
	if not full:
		# 显隐只在整套刷新时切换，中间帧可直接遍历在画的按钮。
		var active: Array = _views if _pf98b_base else _rv_live_views
		for v: BtnView in active:
			if _pf98b_base and not v.visible:
				continue
			# 下沉补间仍逐帧跟踪，静止位置无需再次写控件。
			var at: Vector2 = v.at + Vector2(0.0, v.sink)
			if _pf98b_base or v.position != at:
				v.position = at
			if v.halo.visible:
				v.halo.modulate.a = 0.3 + 0.6 * breath
				v.halo.scale = Vector2.ONE * (1.0 + 0.035 * breath)
			if bool((v.look as Dictionary).get("anim", false)):
				v.queue_redraw()
		if _under_was:
			_under.queue_redraw()
		_refresh_top()
		return
	_rv_last = now
	_rv_down_sig = down_sig
	if not _pf98b_base:
		_rv_live_views.clear()
	var under_live := false
	_vf += 1
	if _vf % 2 != 0 and _down.is_empty() and not _stick_on and not _look_on and _wpn.is_empty():
		return      # 手指没按着：一秒刷 30 次就够
	for i in BUTTONS.size():
		var v: BtnView = _views[i]
		# 2026-12-11 PK-01：键的样子（能不能用 / 冷却 / 提示字）三帧算一遍就够，错开；按着的、一鼓一鼓的照旧每帧
		if v.look.size() > 0 and (i + (_vf >> 1)) % 2 != 0 and not _down.has(i) and not bool(v.look.get("anim", false)):
			if v.visible:
				v.position = _btn_pos(BUTTONS[i]) + Vector2(0.0, v.sink)
				if v.halo.visible:
					v.halo.modulate.a = 0.3 + 0.6 * breath
					v.halo.scale = Vector2.ONE * (1.0 + 0.035 * breath)
			under_live = under_live or (v.visible and bool(v.look.get("under", false)))
			continue
		var lk := _btn_look(i)
		if not bool(lk["v"]):
			if v.visible:
				v.visible = false
			_cd_was[i] = 0.0
			continue
		var c: Vector2 = lk["c"]
		lk.erase("c")
		var appeared := not v.visible
		if _pf98b_base or appeared:
			v.visible = true
		if not _pf98b_base:
			_rv_live_views.append(v)
		v.at = c
		var at: Vector2 = c + Vector2(0.0, v.sink)
		if _pf98b_base or v.position != at:
			v.position = at
		if appeared or bool(lk.get("anim", false)) or lk != v.look:
			v.look = lk
			v.queue_redraw()
		under_live = under_live or bool(lk.get("under", false))
		# 可用时那圈呼吸的边
		var hc: Variant = lk.get("halo")
		if hc is Color:
			var hr := float(lk["r"]) + 7.0
			if not v.halo.visible or v.halo.r != hr or v.halo.col != (hc as Color):
				v.halo.r = hr
				v.halo.col = hc
				v.halo.w = 4.0
				v.halo.queue_redraw()
			v.halo.visible = true
			v.halo.modulate.a = 0.3 + 0.6 * breath
			v.halo.scale = Vector2.ONE * (1.0 + 0.035 * breath)
		elif v.halo.visible:
			v.halo.visible = false
		# 刚浮出来：轻轻弹一下；冷却刚转完：弹一下 + 一圈黄绿往外扩
		var cdn := float(lk["cd"])
		if appeared:
			_pop(i, 1.14, false)
		elif float(_cd_was[i]) > 0.0 and cdn <= 0.0 and bool(lk["use"]):
			_pop(i, 1.24, true)
		_cd_was[i] = cdn
	if under_live or _under_was:
		_under.queue_redraw()
	_under_was = under_live
	_refresh_top()


## 摇杆和轮盘 / 引导层（每帧都跑，很轻）
func _refresh_top() -> void:
	# 摇杆：推着 / 换了位置才重画
	var vs := _size()
	var sig := [_stick_on, _stick_origin if _stick_on else vs, _stick_vec.snapped(Vector2(0.01, 0.01))]
	if sig != _stick_sig:
		_stick_sig = sig
		_stick_view.queue_redraw()
	# 轮盘 / 引导：开着时每帧画（有呼吸 / 跟手指），关掉那一帧再画一次清掉
	var top_live := (not _wpn.is_empty() and bool(_wpn["open"])) or (tip_btn != "" and tip_visible(tip_btn))
	if top_live or _top_was:
		_top.queue_redraw()
	_top_was = top_live


## PF-07e：瞬身提示圈（air_melee.vanish_cue，遍历 air_foes 组），按帧缓存。只在交战中被 _btn_look 问到
func _vanish_cue() -> bool:
	var f := Engine.get_process_frames()
	if _vanish_f != f:
		_vanish_f = f
		_vanish_v = player.air.vanish_cue()
	return _vanish_v


## PF-07e：弹开气弹提示（air_melee.swat_cue，遍历 air_foes 组），按帧缓存
func _swat_cue() -> bool:
	var f := Engine.get_process_frames()
	if _swat_f != f:
		_swat_f = f
		_swat_v = player.air.swat_cue()
	return _swat_v


## 这颗键这一帧要画什么（逻辑照原来 _draw_pad 的那一大段；画在 _draw_btn）。{"v": false} = 不露
func _btn_look(i: int) -> Dictionary:
	var b: Dictionary = BUTTONS[i]
	# 已变身时果键只保留读条。触点命中仍走原 _btn_on，不能再发第二次吃果。
	var bid := str(b["id"])
	var meter_on := room_navigation and room_combat and room_meter != null and room_meter.active and room_inherit == room_meter.id
	var meter_fruit := bid == "fruit" and meter_on and not peace and player != null and player.st == Player.St.AIR
	if not meter_fruit and not _btn_on(b):
		return {"v": false}
	var c := _btn_pos(b)
	var r: float = _btn_r(b)
	var st := _btn_state(bid)
	var on := _down.has(i)
	var usable := st.y > 0.5
	var face := F_DOWN if on else F_BASE
	var anim := false
	var halo: Variant = null
	var fcol := Color.WHITE
	var arcs: Array = []           # [离圈多远, 0~1, 颜色]：量条
	var flash: Array = []          # [离圈多远, 颜色]：一鼓一鼓的提示圈（每帧重画）
	var pips: Array = []           # [几格, 亮几格, 颜色]：键上方一排小块
	var air_duel := player != null and player.st == Player.St.AIR and player.air.engaged()
	# 一共只有御、闪两键会显示瞬身圈。没有消费者的帧省掉取组，仍使用 PF-07e 的帧内缓存。
	var vanish_now: bool = _pf98b_base and air_duel and _vanish_cue()
	var clash: bool = bid == "attack" and player != null and (room_captive if room_navigation else player.air.mash_prompt())    # 对波 / 拳劲对拼 / 被擒：连点
	# 可以接波：「剑」按钮变成一鼓一鼓的「对波」，预警窗口里外圈画剩余时间
	var accept: bool = bid == "shot" and player != null and player.air.can_accept_clash() and not _hero()
	if clash:
		face = F_CLASH
		anim = true
	if accept:
		face = F_ACCEPT
		anim = true
		r *= 1.25
		var wk: float = player.air.warn_k()
		if wk > 0.0:
			arcs.append([13.0, snappedf(wk, 0.004), VK.YELLOW])
	# 空战里按钮按场合换字、亮起来（逻辑都在 air_melee.gd，这里只是提示）：
	#   攻 → 「追」有被打飞的对手可以追上去（真人斗法：拳打进连段以后才有）· 「反」刚瞬身、可以反击
	#   御 → 「脱」挨打硬直中可以挣脱；按钮上方两格是罡气格数
	#   御 / 闪 → 对手的攻击马上到（现在按就是瞬身）时外圈一鼓一鼓的黄圈，字换成「瞬」
	var hint := ""
	if air_duel and not clash and not accept:
		var pa := player.air
		if bid == "attack":
			if pa.counter_ready():
				hint = "反"
			elif pa.otg_ready():
				hint = "踏"       # 对手被砸进地里了：俯冲补一脚
			elif _swat_cue():
				hint = "弹"       # 气弹马上到：这一下是抽回去（PF-07e：按帧缓存）
			elif pa.chase_ready():
				hint = "追"
			elif pa.throw_ready():
				hint = "擒"       # 摇杆后拉着、目标就在跟前：这一下是投技
			if hint != "" and not on:
				face = F_HINT
		elif (bid == "shot" or bid == "art") and pa.counter_ready() and not _hero():
			# 刚瞬身到对手背后：按「剑」/「诀」= 贴脸一轮飞剑
			if not on:
				face = F_HINT
		elif bid == "shot" and pa.otg_ready() and not _hero():
			# 对手趴在坑里：按「剑」= 往坑里灌一轮剑雨
			hint = "雨"
			if not on:
				face = F_HINT
		elif bid == "guard":
			if (room_escape if room_navigation else pa.can_burst()):
				hint = "脱"
				if not on:
					face = F_TEAL
			pips.append([int(pa.Moves.BURST_MAX), int(floorf(float(pa.burst))), VK.TEAL])
		if (bid == "guard" or bid == "dash") and hint == "" and (vanish_now if _pf98b_base else _vanish_cue()):
			hint = "瞬"
			flash.append([13.0, VK.YELLOW])
			anim = true
		if bid == "dash" and hint == "" and pa.tech_ready():
			# 2026-11-23 真人对打：被打飞了，这会儿按「闪」就是受身脱身
			hint = "脱"
			if not on:
				face = F_TEAL
		if bid == "dash" and hint == "" and pa.state == pa.A.DASH:
			hint = "御"
	if bid == "dash" and _hero() and player.st == Player.St.AIR:
		# 2026-11-25 英雄档：闪现按次数算，按钮上方两格 = 还剩几次（化龙后的虚弱：闪不了，格子变灰）
		# 正式房的虚弱窗口与龙息都只能取当前轮的资源。
		var weak := player.fruit != null and float(player.fruit.get("weak_t")) > 0.0
		if room_navigation and room_meter != null:
			weak = room_meter.weak_t > 0.0
		pips.append([int(Player.DASH_MAX), int(floorf(float(player.dash_n))), Color(0.55, 0.57, 0.62) if weak else VK.WHITE])
	if bid == "awk":
		# 2026-11-25 觉醒槽满了：黄底的一颗，外面一圈黄边呼吸
		if not on:
			face = F_AWK
		halo = VK.YELLOW
	if meter_fruit:
		face = F_FRUIT
		fcol = Color(1.0, 0.62, 0.22) if room_meter.any_awakened() else Color(0.3, 0.68, 0.95)
		arcs.append([7.0, snappedf(room_meter.ratio(), 0.004), fcol])
	elif bid == "fruit" and player.fruit != null and bool(player.fruit.get("active")):
		# 2026-11-26 化龙中：传承色压暗的底，外圈 = 剩余时间（觉醒中停走）
		var aw_on := player.air.awake_t > 0.0 and bool(player.fruit.call("any_awakened"))
		fcol = player.fruit.call("pal", "btn_aw" if aw_on else "btn", Color(0.3, 0.68, 0.95))      # 传承的配色（def.palette）
		if not on:
			face = F_FRUIT
		arcs.append([7.0, snappedf(float(player.fruit.call("ratio")), 0.004), fcol])
	var kring := _kit_ring(bid)
	if not kring.is_empty():
		arcs.append([9.0, snappedf(clampf(float(kring[0]), 0.0, 1.0), 0.004), kring[1] as Color])
	var atk_stick := bid == "attack" and on and _atk_stick_on()      # 2026-12-07 雷神蓄力：按住「攻」拖 = 调出手角度（画在 _under）
	# 资源显示与技能摇杆隔离，不能让当下兵器的特有状态盖住本命。
	var meter_skill := meter_on and HERO_SLOT.has(bid)
	if meter_skill and bool(room_meter.skill_info(int(HERO_SLOT[bid])).aw):
		halo = Color(1.0, 0.62, 0.22)
	elif not meter_skill and _hero() and HERO_SLOT.has(bid) and player.kit != null and player.kit.has_method("_aw") and player.fruit != null \
			and bool(player.kit.call("_aw", int(HERO_SLOT[bid]))):
		# 2026-11-26 上古传承：觉醒中，这一槽是觉醒版（按槽觉醒）—— 外面一圈呼吸的传承觉醒色（化龙 = 金赤），没觉醒的槽不画
		halo = player.fruit.call("pal", "btn_aw", Color(1.0, 0.62, 0.22))
	var sk_ss: Dictionary = {}
	if not meter_skill and _hero() and HERO_SLOT.has(bid) and player.kit.has_method("steer_state"):
		sk_ss = player.kit.call("steer_state", int(HERO_SLOT[bid]))
	var cd := 0.0
	var secs := 0
	if sk_ss.is_empty() and st.x > 0.0:
		cd = snappedf(clampf(st.x, 0.0, 1.0), 0.004)
		var sv := _cd_secs(bid)
		if sv >= 0.95:
			secs = int(ceilf(sv))
	if meter_skill:
		var slot_id: int = HERO_SLOT[bid]
		var amount := float(room_meter.skill_info(slot_id).get("energy", -1.0))
		if amount >= 0.0 and amount < 0.995:
			arcs.append([9.0, snappedf(amount, 0.004), Color(0.36, 0.82, 1.0)])
		var stack := room_meter.skill_charges(slot_id)
		if stack.y > 1:
			pips.append([stack.y, stack.x, Color(1.0, 0.8, 0.45)])
	elif meter_on and bid == "attack" and room_meter.attack_ring >= 0.0:
		# 雷神与离火量条仅换绘制来源，仍由原触点分流点按或持续施法。
		arcs.append([9.0, snappedf(room_meter.attack_ring, 0.004), room_meter.ring_color()])
	elif meter_on and bid == "attack" and room_meter.attack_ticks >= 0:
		# 长按攻键的火量独立于 E，耗尽只改变外圈，不锁住点击攻击。
		arcs.append([9.0, room_meter.attack_ticks / 48.0, Color(1.0, 0.62, 0.22)])
	elif sk_ss.is_empty() and _hero() and HERO_SLOT.has(bid) and player.kit.has_method("skill_energy"):
		# 2026-11-30 化龙三期：能量制的技能（龙息）—— 没在喷、能量没满时键外圈画剩余能量
		var en := float(player.kit.call("skill_energy", int(HERO_SLOT[bid])))
		if en >= 0.0 and en < 0.995:
			var ecol := Color(0.36, 0.82, 1.0)
			if player.fruit != null and player.fruit.has_method("pal"):
				ecol = player.fruit.call("pal", "btn_aw" if bool(player.kit.call("_aw", int(HERO_SLOT[bid]))) else "btn", ecol)
			arcs.append([9.0, snappedf(en, 0.004), ecol])
	if not meter_skill and _hero() and HERO_SLOT.has(bid) and player.kit != null and player.kit.has_method("skill_charges"):
		# 2026-12-01 佛掌第三版：段数制的技能（佛光掌三段 / 伏魔印五段）—— 键上方一排小块，亮的是还能放几段
		var chg: Vector2i = player.kit.call("skill_charges", int(HERO_SLOT[bid]))
		if chg.y > 1:
			var ccol := Color(1.0, 0.8, 0.45)
			if player.fruit != null and player.fruit.has_method("pal"):
				ccol = player.fruit.call("pal", "btn_aw" if bool(player.kit.call("_aw", int(HERO_SLOT[bid]))) else "btn", ccol)
			pips.append([chg.y, chg.x, ccol])
	# 字
	var txt: String = "连点" if clash else ("对波" if accept else str(b["text"]))
	if hint != "":
		txt = hint
	if bid == "attack" and attack_text != "":
		txt = attack_text
	# 2026-12-17：通用飞行注释掉了，这颗键一直写「跳」（字在 BUTTONS 里）。原来按场合写 飞 / 跳 / 遁 / 落：
	#if bid == "move" and player != null:
	#	if player.st == Player.St.GROUND:
	#		txt = "飞" if player.is_light_mode() or not player.is_on_floor() else "跳"
	#	elif player.st == Player.St.AIR:
	#		txt = "遁"
	#	else:
	#		txt = "落"
	if bid == "guard" and player != null and player.st == Player.St.AIR and player.air.state == player.air.A.GATHER:
		txt = "聚"
	# 联机时用本席回执来选字，本机空战已停，不能依赖本地骑乘标记。
	if room_riding or player != null and player.air.riding():
		# 2026-11-27 觉醒驭龙：右上角「升」（按住往上）、御 =「降」（按住往下）、闪 =「疾」（按住疾游）
		match bid:
			"move":
				txt = "升"
			"guard":
				txt = "降"
			"dash":
				txt = "疾"
	if bid == "summon" and player != null and player.mp_busy:
		txt = "收"      # 飞剑阵开着：再点一下收起
	var kbt := _kit_btn("btn_text", bid)
	if kbt != "":
		txt = kbt      # 2026-12-02 凡阶 3C：传承 kit 换攻 / 御 / 闪 / 飞的字（踏 / 丝 / 跃 / 拔 / 回 / 旋 / 影）
	if _hero() and HERO_SLOT.has(bid) and hint == "" and not accept:
		txt = str(player.kit.call("touch_text", int(HERO_SLOT[bid])))
	if bid == "attack" and player != null and player.fajue_mode() and player.fajue != null and hint == "" and not clash and attack_text == "":
		txt = str(player.fajue.call("next_glyph"))      # 2026-12-03 拿着法诀：「攻」上写下一道是什么（剑 / 冰）；诀链空着写「诀」
		if txt == "":
			txt = "诀"
	if bid == "weapon" and player != null:
		txt = str(HeroDefs.weapon(player.weapon).get("glyph", "换"))      # 手里那把；底下另写一枚小「换」
	# 同一个槽的字和图都服从本人的本命与觉醒数，不能让原英雄的技能名误导选招。
	var remote_slot := room_navigation and room_inherit != "" and HERO_SLOT.has(bid)
	if remote_slot:
		var remote_index: int = HERO_SLOT[bid]
		var remote_awake := player.air.awake_t > 0.0 and RoomStore.skill_awakened(room_inherit, remote_index)
		txt = RoomDefs.skill_glyph(room_inherit, remote_index, remote_awake)
		if txt == "":
			txt = str(SLOT_KEY[remote_index]).to_upper()
	elif room_navigation and room_inherit != "" and bid == "attack" and player.fajue_mode():
		txt = "攻"
	var fr_active := bid == "fruit" and player != null and player.fruit != null and bool(player.fruit.get("active"))
	if bid == "fruit" and player != null and player.fruit != null:
		txt = str(player.fruit.call("glyph"))      # 2026-11-26 晚 上古传承：本命那枚的字（化龙 =「龙」）
	# 变身倒计时只占用原果键位置，不创建另一个可按控件。
	if meter_fruit:
		fr_active = true
		txt = str(int(ceilf(room_meter.fruit_t)))
	elif fr_active:
		txt = str(int(ceilf(float(player.fruit.get("fruit_t")))))      # 化龙中：剩几秒
	# 2026-12-09 图标：键上是本字（没换成临时字）才用图
	var img := ""
	if hint == "" and not accept and not clash and player != null:
		if _hero() and HERO_SLOT.has(bid):
			if remote_slot:
				var index: int = HERO_SLOT[bid]
				var suffix := "_aw" if player.air.awake_t > 0.0 and RoomStore.skill_awakened(room_inherit, index) else ""
				img = ICON_DIR + "inherit/%s_%s%s.png" % [room_inherit, SLOT_KEY[index], suffix]
			else:
				img = _skill_icon(int(HERO_SLOT[bid]), txt)
		else:
			match bid:
				"attack":
					if txt == "攻":
						img = ICON_DIR + "weapon_%s.png" % str(player.weapon)
				"guard":
					if txt == "御":
						img = ICON_DIR + "guard.png"
				"dash":
					if txt == "闪":
						img = ICON_DIR + "dash.png"
				"awk":
					if txt == "觉":
						img = ICON_DIR + "awaken.png"
				"move":
					if txt == "飞" or txt == "跳":
						img = ICON_DIR + "fly.png"
				"weapon":
					img = ICON_DIR + "weapon_%s.png" % str(player.weapon)
				"fruit":
					if not fr_active and player.fruit != null:
						img = "res://assets/inherit/icons/%s.png" % str(player.fruit.call("_sel_id"))
		if _icon_tex(img) == null:
			img = ""
	var fs := int(r * (0.72 if txt.length() <= 1 else 0.46))
	if fr_active:
		fs = int(r * 0.66)      # 化龙剩余秒数：两位数也写大
	# 2026-11-26 上古传承：熟练没到的技能键 = 压暗的圆片上一把锁 + 「LvN」（字不写：按了也放不出来）
	var lock: Array = []
	if remote_slot:
		var skill_slot: int = HERO_SLOT[bid]
		if not RoomStore.skill_unlocked(room_inherit, skill_slot):
			lock = ["Lv%d" % RoomStore.unlock_lv(room_inherit, skill_slot)]
	elif _hero() and HERO_SLOT.has(bid) and player.kit != null and player.kit.has_method("slot_locked") \
			and bool(player.kit.call("slot_locked", int(HERO_SLOT[bid]))):
		lock = ["Lv%d" % int(player.kit.call("unlock_lv", int(HERO_SLOT[bid])))]
	elif bid == "fruit" and player.fruit != null and int(player.fruit.call("btn_mode")) == 2:
		var fl := str(player.fruit.call("lv_block"))
		lock = [fl.get_slice("·", 1).strip_edges().left(2) if fl.contains("·") else ""]      # 2026-12-02：锁着的果键写境界（化神 / 元婴）
	# 可用的技能键：一圈黄绿边轻呼吸（攻 / 御 / 闪 / 飞这几颗常驻的不呼吸，免得满屏都在动）
	if halo == null and not on and lock.is_empty() and cd <= 0.0 and usable and sk_ss.is_empty():
		var skillish := (_hero() and HERO_SLOT.has(bid)) or (bid == "fruit" and not fr_active) or bid == "ult" or (bid == "art" and not _hero())
		if skillish or face == F_HINT:
			halo = VK.LIME
	return {"v": true, "c": c, "r": snappedf(r, 0.5), "face": face, "fcol": fcol, "use": usable, "main": bid == "attack",
			"txt": txt, "img": img, "fs": fs, "lock": lock, "cd": cd, "secs": secs, "arcs": arcs, "flash": flash, "pips": pips,
			"wtag": bid == "weapon", "halo": halo, "anim": anim, "under": atk_stick or not sk_ss.is_empty()}


## 图标贴图（缓存；路径不存在 = null）
static func _icon_tex(path: String) -> Texture2D:
	if path == "":
		return null
	if not _icons.has(path):
		_icons[path] = load(path) if ResourceLoader.exists(path) else null
	return _icons[path]


## 技能四键的图标路径：键上写的正是这一套招的本字（touch / touch_awake）时才用图。
## 吃了传承（传承 kit 带 def）= assets/ui/touch/inherit/<传承 id>_<e|z|q|r>[_aw].png；平时按武器 = fist_ / sword_
func _skill_icon(slot: int, txt: String) -> String:
	if player == null or player.kit == null or slot < 0 or slot > 3:
		return ""
	var d: Dictionary = {}
	var pre := ""
	var kd: Variant = player.kit.get("def")
	if kd is Dictionary and not (kd as Dictionary).is_empty() and player.fruit != null:
		d = kd
		pre = "inherit/%s_" % str(player.fruit.get("cur_id"))
	else:
		d = player.hero_def
		pre = "sword_" if str(player.hero_id) == "canghong" else "fist_"
	var ta: Array = d.get("touch_awake", [])
	var tn: Array = d.get("touch", [])
	var path := ""
	if slot < ta.size() and txt == str(ta[slot]):
		path = ICON_DIR + pre + SLOT_KEY[slot] + "_aw.png"
	elif slot < tn.size() and txt == str(tn[slot]):
		path = ICON_DIR + pre + SLOT_KEY[slot] + ".png"
	return path if _icon_tex(path) != null else ""


## 画一颗键（原点 = 圆心）
func _draw_btn(node: CanvasItem, lk: Dictionary) -> void:
	if lk.is_empty() or not bool(lk.get("v", false)):
		return
	var ci := HK.Pen.new()      # 整颗键画进一支笔，最后一次画到 node 上
	var o := Vector2.ZERO
	var r := float(lk["r"])
	var face := int(lk["face"])
	var usable := bool(lk["use"])
	var now := float(Time.get_ticks_msec()) * 0.001
	var pulse := 0.5 + 0.5 * sin(now * 30.0)
	if face == F_ACCEPT:
		r *= 1.0 + 0.064 * sin(now * 30.0)
	# 外圈：量条（火量 / 剩余时间 / 传承量条 / 接波预警）、一鼓一鼓的提示圈
	for a: Array in lk["arcs"]:
		HK.meter(ci, o, r + float(a[0]), float(a[1]), a[2] as Color)
	for fl: Array in lk["flash"]:
		ci.draw_arc(o, r + float(fl[0]), 0.0, TAU, 48, Color(VK.INK, 0.5), 9.0, true)
		ci.draw_arc(o, r + float(fl[0]), 0.0, TAU, 48, Color(fl[1] as Color, 0.55 + 0.45 * pulse), 6.0, true)
	# 圆片
	var fg := Color(1, 1, 1, 0.98 if usable else 0.5)
	var fill := Color(HK.FACE, 0.72 if usable else 0.46)
	match face:
		F_DOWN:
			fill = Color(VK.PINK, 0.95)
			fg = VK.WHITE
		F_HINT:
			fill = Color(VK.LIME, 0.95)
			fg = VK.INK
		F_TEAL:
			fill = Color(VK.TEAL, 0.95)
			fg = VK.INK
		F_ACCEPT:
			fill = Color(VK.PINK.lightened(0.12), 0.8 + 0.18 * pulse)
			fg = VK.WHITE
		F_CLASH:
			fill = Color(VK.YELLOW, 0.8 + 0.18 * pulse)
			fg = VK.INK
		F_AWK:
			fill = Color(VK.YELLOW, 0.96)
			fg = VK.INK
		F_FRUIT:
			fill = Color((lk["fcol"] as Color).darkened(0.62), 0.7)
			fg = VK.WHITE
	HK.disc(ci, o, r * 0.97, fill)
	if face == F_BASE and usable:
		# 圆片上半一道很淡的亮面（漫画高光，别糊）
		HK.band(ci, o, r * 0.62, r * 0.9, -PI * 0.86, -PI * 0.5, Color(1, 1, 1, 0.07), 0.0)
	# 圈：主攻击 = 粉色粗描边 + 里面一道白细线 + 右下黄绿小三角；其余 = 粗白圈（垫墨）
	var ra := 0.96 if (usable or face != F_BASE) else 0.42
	if bool(lk["main"]):
		ci.draw_arc(o, r, 0.0, TAU, 72, Color(HK.INK_EDGE, 0.9 * ra), 11.0, true)
		ci.draw_arc(o, r, 0.0, TAU, 72, Color(VK.PINK if face != F_DOWN else VK.WHITE, ra), 6.5, true)
		ci.draw_arc(o, r - 7.5, 0.0, TAU, 72, Color(1, 1, 1, 0.75 * ra), 2.0, true)
		if usable:
			HK.corner_tri(ci, o, r + 3.0)
	else:
		HK.ring(ci, o, r, Color(1, 1, 1, ra), 3.5 if r >= 50.0 else 3.0, 2.0)
	# 字 / 锁 / 冷却
	var lock: Array = lk["lock"]
	if not lock.is_empty():
		HK.disc(ci, o, r * 0.92, Color(0, 0, 0, 0.32))
		HK.lock(ci, o, r, str(lock[0]), Color(1, 1, 1, 1))
	else:
		var cd := float(lk["cd"])
		var secs := int(lk["secs"])
		var txt := str(lk["txt"])
		var fs := int(lk["fs"])
		var tex := _icon_tex(str(lk.get("img", "")))
		if tex != null:
			# 美术图标：冷却 / 不可用时压淡，冷却秒数照旧写在上面
			var isz := r * ICON_K
			if cd > 0.0:
				HK.cd_sector(ci, o, r * 0.95, cd)
				ci.icon(tex, o, isz, Color(1, 1, 1, 0.3 if secs > 0 else 0.55))
				if secs > 0:
					HK.glyph(ci, o + Vector2(r * 0.03, 2.0), str(secs), int(r * 0.86), VK.WHITE, maxi(int(r * 0.12), 5))
			else:
				ci.icon(tex, o, isz, Color(1, 1, 1, 1.0 if usable else 0.45))
		elif cd > 0.0:
			HK.cd_sector(ci, o, r * 0.95, cd)
			if secs > 0:
				# 冷却：字压淡，上面写大号斜体秒数
				HK.glyph(ci, o, txt, fs, Color(fg, 0.22), 0)
				HK.glyph(ci, o + Vector2(r * 0.03, 2.0), str(secs), int(r * 0.86), VK.WHITE, maxi(int(r * 0.12), 5))
			else:
				HK.glyph(ci, o, txt, fs, Color(fg, 0.55))
		else:
			HK.glyph(ci, o, txt, fs, fg, -1 if fg.v > 0.5 else 0)
	# 键上方一排小块（闪现次数 / 罡气 / 段数）
	for p: Array in lk["pips"]:
		HK.pips(ci, o + Vector2(0.0, -r - 16.0), int(p[0]), int(p[1]), p[2] as Color)
	# 「换」左下角贴一枚小签「换」（主字是手里那把）；偏左一点，别压到正下方「闪」头顶那排次数小块
	if bool(lk["wtag"]):
		HK.tag_c(ci, o + Vector2(-r * 0.55, r * 0.72), "换", 18, Color(VK.INK, 0.95), Color(1, 1, 1, 0.95 if usable else 0.45), VK.LIME, 26.0)
	ci.flush(node)


## 摇杆：四段斜切的准星环；推着时环外一段黄绿 + 一枚楔形指方向；钮上一枚蓝点（自己）
func _draw_stick() -> void:
	var vs := _size()
	var base := _stick_origin if _stick_on else Vector2(210.0, vs.y - 210.0)
	var ci := HK.Pen.new()
	HK.reticle(ci, base, STICK_R, 1.0 if _stick_on else 0.62)
	if _stick_on and _stick_vec.length() > 0.16:
		HK.wedge(ci, base, STICK_R, _stick_vec, _stick_vec.length())
	HK.knob(ci, base + _stick_vec * STICK_R * 0.75, 44.0, _stick_on)
	ci.flush(_stick_view)


## 压在键下面的一层：技能摇杆（化龙龙息）/ 攻键摇杆（雷神蓄力）
func _draw_under() -> void:
	if player == null or blocked:
		return
	var ci := HK.Pen.new()
	for i in BUTTONS.size():
		var b: Dictionary = BUTTONS[i]
		var bid := str(b["id"])
		if not _btn_on(b):
			continue
		var c := _btn_pos(b)
		var r := _btn_r(b)
		if bid == "attack" and _down.has(i) and _atk_stick_on():
			_draw_atk_stick(ci, c, r)
		if _hero() and HERO_SLOT.has(bid) and player.kit.has_method("steer_state"):
			var ss: Dictionary = player.kit.call("steer_state", int(HERO_SLOT[bid]))
			if not ss.is_empty():
				_draw_skill_stick(ci, c, r, int(HERO_SLOT[bid]), ss)
	ci.flush(_under)


## 压在最上面的一层：武器轮盘 + 第一次用的引导
func _draw_top() -> void:
	if blocked:
		return
	var ci := HK.Pen.new()
	_draw_wheel(ci)
	_draw_tip(ci)
	ci.flush(_top)


# ---------- 2026-12-03 武器「换」：点按 / 长按轮盘 ----------

## 轮盘上第 k 枚的位置（围着「换」往左上展开）
func _wheel_pos(c: Vector2, k: int) -> Vector2:
	var a := deg_to_rad(float(WHEEL_ANG[clampi(k, 0, WHEEL_ANG.size() - 1)]))
	return c + Vector2(cos(a), sin(a)) * WHEEL_R


func _wpn_btn() -> Dictionary:
	for b: Dictionary in BUTTONS:
		if str(b["id"]) == "weapon":
			return b
	return {}


## 手指拖到哪：轮盘开着时指着离手指最近的那一枚（离按下处太近 = 不挑）
func _wpn_drag(pos: Vector2) -> void:
	var b := _wpn_btn()
	if b.is_empty() or player == null:
		return
	if not bool(_wpn["open"]) and pos.distance_to(_wpn["o"] as Vector2) > 26.0:
		_wpn["open"] = true      # 按下去就往外拖：不用等满 WHEEL_HOLD
	if not bool(_wpn["open"]):
		return
	var c := _btn_pos(b)
	_wpn["pick"] = ""
	if pos.distance_to(c) < _btn_r(b) * 0.9:
		return
	var ids: Array = HeroDefs.weapon_ids()
	var best := 1e9
	for k in ids.size():
		var d := pos.distance_to(_wheel_pos(c, k))
		if d < best:
			best = d
			_wpn["pick"] = str(ids[k])


## 松手：没出轮盘 = 切下一把；出了轮盘 = 换成指着的那把（没指着 / 没开放 = 不换）
func _wpn_up() -> void:
	var w := _wpn.duplicate()
	_wpn = {}
	if player == null or not _hero():
		return
	if room_navigation:
		# 手里那把由房间确认以后再换，这里只报想换哪把。
		var ids := player.weapons_open()
		var want := str(w["pick"]) if bool(w["open"]) else (str(ids[(ids.find(player.weapon) + 1) % ids.size()]) if ids.size() > 1 else "")
		if want != "" and room_combat:
			_room_fire("weapon_" + want, true)
		return
	if not bool(w["open"]):
		player.next_weapon()
	elif str(w["pick"]) != "":
		player.set_weapon(str(w["pick"]))


## 长按「换」出来的轮盘：三格两头斜切的扇区（拳 / 剑 / 诀），围着「换」往左上展开；
## 手指指着的那格填粉、往外弹出一截；手里那把外沿一道黄绿；没开放的压暗带锁
func _draw_wheel(ci: HK.Pen) -> void:
	if _wpn.is_empty() or not bool(_wpn["open"]) or player == null:
		return
	var b := _wpn_btn()
	if b.is_empty() or not _btn_on(b):
		return
	var c := _btn_pos(b)
	var ids: Array = HeroDefs.weapon_ids()
	var blocked_why := player.swap_block()
	var span := deg_to_rad(20.5)
	var ri := WHEEL_R - 46.0
	for k in ids.size():
		var id := str(ids[k])
		var a := deg_to_rad(float(WHEEL_ANG[clampi(k, 0, WHEEL_ANG.size() - 1)]))
		var open := player.weapon_open(id)
		var cur := id == player.weapon
		var hot := id == str(_wpn["pick"]) and open and blocked_why == ""
		var ro := WHEEL_R + 50.0 + (14.0 if hot else 0.0)
		var fill := Color(VK.PINK, 0.96) if hot else Color(HK.FACE, 0.9 if open else 0.62)
		HK.wheel_cell(ci, c, a, ri, ro, span, fill, Color(1, 1, 1, 0.9 if open else 0.3), 2.5 if hot else 2.0)
		if cur:
			HK.band(ci, c, ro - 8.0, ro - 2.0, a - span * 0.78, a + span * 0.78, VK.LIME, 0.09)
		var p := c + Vector2.from_angle(a) * (ri + ro) * 0.5
		if not open:
			var e := Unl.entry(str(HeroDefs.weapon(id).get("unl", "")))
			HK.lock(ci, p, 40.0, "Lv%d" % int(e.get("lv", 0)), Color(1, 1, 1, 0.9))
			continue
		var wt := _icon_tex(ICON_DIR + "weapon_%s.png" % id)
		if wt != null:
			ci.icon(wt, p, 88.0 if hot else 74.0)
		else:
			HK.glyph(ci, p, str(HeroDefs.weapon(id).get("glyph", "?")), int(50.0 if hot else 42.0), VK.WHITE)
	# 轮盘外沿一行英文小字（装饰）
	var tp := c + Vector2.from_angle(deg_to_rad(float(WHEEL_ANG[WHEEL_ANG.size() - 1]))) * (WHEEL_R + 74.0)
	ci.text(VK.title(), "WEAPON //", tp.x, tp.y, 15, Color(1, 1, 1, 0.55), 1, 3, VK.INK)
	if blocked_why != "" and blocked_why.length() > 4:
		# 传承 / 觉醒之中换不了：轮盘上方一枚深色斜签说为什么
		var bp := _wheel_pos(c, 2) + Vector2(0.0, -96.0)
		var fb := VK.body()
		var tw := VK.text_w(fb, blocked_why, 22)
		var box := Rect2(Vector2(bp.x - tw * 0.5 - 22.0, bp.y - 21.0), Vector2(tw + 44.0, 42.0))
		box.position.x = clampf(box.position.x, 12.0, _size().x - box.size.x - 12.0)
		ci.fill(VK.shift(VK.para(box), Vector2(3.0, 4.0)), Color(0, 0, 0, 0.35))
		ci.fill(VK.para(box), Color(HK.FACE, 0.95))
		ci.fill(VK.para(Rect2(box.position, Vector2(14.0, box.size.y))), VK.PINK)
		ci.text(fb, blocked_why, box.get_center().x + 6.0, box.get_center().y, 22, VK.WHITE, 1)


## 2026-12-02 第一次用的引导（hud.gd 每帧写 tip_btn / tip_text）：那颗按钮外面一圈呼吸的黄绿边 + 旁边一张深色斜签写怎么用。
## 按钮这会儿不在屏幕上就不画（hud 那边改用屏幕上方的横条）
var tip_btn := ""
var tip_text := ""


## 引导要圈的那颗按钮现在露着吗（hud 判断用纸条还是横条）
func tip_visible(id: String) -> bool:
	if blocked or not visible:
		return false
	for b: Dictionary in BUTTONS:
		if str(b["id"]) == id:
			return _btn_on(b)
	return false


func _draw_tip(ci: HK.Pen) -> void:
	if tip_btn == "" or not tip_visible(tip_btn):
		return
	var b: Dictionary = {}
	for x: Dictionary in BUTTONS:
		if str(x["id"]) == tip_btn:
			b = x
	var c := _btn_pos(b)
	var r := _btn_r(b)
	var t := Time.get_ticks_msec() * 0.001
	var p := 0.5 + 0.5 * sin(t * 5.0)
	# 一圈呼吸的黄绿边 + 一圈往外扩的（越扩越淡）
	ci.draw_arc(c, r + 8.0 + 4.0 * p, 0.0, TAU, 56, Color(VK.INK, 0.55), 9.0, true)
	ci.draw_arc(c, r + 8.0 + 4.0 * p, 0.0, TAU, 56, Color(VK.LIME, 0.75 + 0.25 * p), 5.0, true)
	var k := fmod(t * 0.9, 1.0)
	ci.draw_arc(c, r + 10.0 + 34.0 * k, 0.0, TAU, 56, Color(VK.LIME, 0.55 * (1.0 - k)), 3.0, true)
	if tip_text == "":
		return
	# 斜签：放在按钮朝屏幕中间的那一边（右下角那簇放左边、右上角那颗放下边）；深色底 + 左边黄绿条 + 白字
	var f := VK.body()
	var fs := 26
	var tw := VK.text_w(f, tip_text, fs)
	var h := 52.0
	var box := Rect2(Vector2.ZERO, Vector2(tw + 56.0 + h * VK.SKEW, h))
	var vs := _size()
	if c.y < vs.y * 0.4:
		box.position = Vector2(c.x - box.size.x + r * 0.6, c.y + r + 22.0)
	else:
		box.position = Vector2(c.x - r - 26.0 - box.size.x, c.y - box.size.y * 0.5)
	box.position.x = clampf(box.position.x, 12.0, vs.x - box.size.x - 12.0)
	box.position.y = clampf(box.position.y, 12.0, vs.y - box.size.y - 12.0)
	box.position.y += -4.0 * p
	ci.fill(VK.shift(VK.para(box), Vector2(4.0, 5.0)), Color(0, 0, 0, 0.35))
	ci.fill(VK.para(box), Color(HK.FACE, 0.95))
	ci.outline(VK.para(box), Color(1, 1, 1, 0.22), 1.5)
	ci.fill(VK.para(Rect2(box.position, Vector2(h * VK.SKEW + 8.0, h))), VK.LIME)
	ci.text(f, tip_text, box.position.x + h * VK.SKEW + 26.0, box.get_center().y, fs, VK.WHITE)
