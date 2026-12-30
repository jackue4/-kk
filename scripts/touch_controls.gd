extends CanvasLayer
## 手机触屏操作层：左半屏虚拟摇杆（按下处即摇杆中心）、右半屏空白处拖动转镜头、右下一组按钮。
## 按钮只是把对应的输入动作按下 / 松开（Input.parse_input_event + InputEventAction），
## 所以短按闪现 / 长按疾行这些逻辑和键盘完全一致，不另写一套。
## 按钮按场合显示：空战才有的（剑诀、飞剑、对波）落地后收起；冷却中的按钮画一圈进度。
## 触屏设备上自动启用；桌面调试加命令行参数 `-- --touch`（鼠标当手指用）。
## 触点怎么认：
##   · 每根手指按下时定角色（按钮 / 摇杆 / 镜头），之后只认它的序号；摇杆和镜头各跟各的手指，可以同时动。
##   · 转镜头的位移自己拿前后两次位置相减，不用引擎给的 relative（网页版多指同时动时那个值会串到另一根手指上，镜头乱跳）。
##   · 抬起事件丢了也能自己恢复：游戏暂停（择境门的菜单）/ 面板打开 / 窗口失焦时全部松开；同一个序号再次按下先当旧的已抬起；
##     左半屏再按下一根手指就接管摇杆；网页版另外每隔一小会儿向浏览器对一次「现在屏幕上到底有哪几根手指」。
##   · 引擎只替第一根手指补假鼠标，界面上的按钮全靠它。拇指推着摇杆时另一只手点界面，这一层照样补一份（_spare）。
##   · 这一层在暂停时照常收事件（PROCESS_MODE_ALWAYS）：否则暂停期间抬起的手指永远收不到「抬起」，摇杆就卡在那儿了。
## 故意不写 class_name：用 preload 引用。

# 共享参数解析结果，避免各入口在组合对照时选到不同路径。
const PerfFlags := preload("res://scripts/perf_flags.gd")
const UiStyle := preload("res://scripts/ink_style.gd")      # 2026-11-24 界面重做：换成墨玉样式（接口同 ui_style.gd，见那个文件头）
## 2026-12-08「晴空漫画」换风格（_tasks/vivid/STYLE.md；用户：「二游，漫画风，轻松明亮，简约，高饱和，有设计感……GUI 动效流畅」）：
##   摇杆 = 四段弧的准星环 + 推的方向一枚楔形；按下变蓝、下沉缩一下、松手回弹；冷却转完弹一下 + 一圈亮蓝往外扩。
## 2026-12-22「圆润胶囊」（docs/10_界面设计规范.md 第 5 节）：圆钮 = 半透深灰圆片 + 细白圈 + 外面一圈很淡的宽边 + 白色剪影图标；
##   冷却 = 暗扇形 + 亮蓝前沿弧 + 秒数（技能键的数字让到下沿的小胶囊里）；技能四能放时整颗蓝色发光；长按切换键 = 切换盘（vivid/pick_wheel.gd）。
## 画法改成「每颗按钮一个节点、样子变了才重画」（原来整层每帧全部重画）：每帧只算每颗键的 look（要画什么），和上一帧一样就不重画；
##   冷却在转 / 有闪烁提示的键才每帧重画；按下 / 弹一下改节点的 scale / position，呼吸的边改子节点的 modulate —— 都不用重画。
const VK := preload("res://scripts/vivid/vk.gd")
const PickWheel := preload("res://scripts/vivid/pick_wheel.gd")
const SwOpts := preload("res://scripts/switch_opts.gd")
const HK := preload("res://scripts/vivid/hud_pen.gd")      # 画进一支合批的笔（一个画布一次绘制调用，见那个文件头）
const LOOK_SENS := 0.0052
## 2026-11-21 QA BUG-08：手机上没法缩放镜头（桌面是滚轮 3~16 米）。已有一根手指在转镜头时，镜头区再按下第二根 = 双指缩放，
## 两指张开拉近、捏拢拉远，范围和 camera_rig.gd 的滚轮一样；缩放期间不转镜头，先抬起的那根如果是转镜头的，留下的那根接着转
const ZOOM_MIN := 3.0
const ZOOM_MAX := 16.0
## 普通界面控件（背包圆按钮、拾取卡片那一列、小地图）进这个分组：手指按在它们上面时这一层不接管，
## 不然点卡片 / 上下滑卡片的同时镜头也跟着转。控件自己靠触摸模拟出来的鼠标事件收点击。
const UI_GROUP := "touch_ui"
## 不暂停、又盖着整屏的界面（手机）开着时进这个分组：这一层整个让开，不然点手机底栏会按到底下的「闪」
const VEIL_GROUP := &"touch_veil"
const STICK_R := 110.0

## id | 字 | 动作 | 相对角的偏移 | 半径 | 场合 | 锚点（br 右下 / tr 右上）
## 2026-12-22 用户定（界面太复杂、按钮太多）：右下角只留 攻击 / 闪避 / 技能 1~4 / 武器切换 七颗，图标全游戏通用
##   （assets/ui/touch/，白色剪影，_tasks/vivid/touch_glyph_gen.py 画的），换武器、变身、觉醒都不换图；技能图标就是数字 1 2 3 4。
##   · 果实并进「切换」：长按切换展开切换盘（武器 / 传承 / 技能，滑着挑，12-28）；只开放了一把武器时这颗直接就是果实；变身中这颗写剩余秒数（_fruit_mode）
##   · 「降」「跳」两颗平时不露：down / move 两行只给开车（刹 / 下）、驭龙（降 / 升）、带跳跃招的传承（踏云、荡丝…）临时用，见 _ctx_on
##   · 觉醒槽满了才浮出觉醒键；能开车的地方才有载具键
## 背包不在这一层：画面右上角的圆按钮是普通按钮，触屏直接点。境± 是调试用的，只在大厅显示。
const BUTTONS := [
	{"id": "attack", "text": "攻", "action": "attack", "off": Vector2(-160, -158), "r": 86.0, "mode": "all", "anchor": "br"},
	{"id": "down", "text": "降", "action": "descend", "off": Vector2(-478, -158), "r": 50.0, "mode": "ctx", "anchor": "br"},
	{"id": "dash", "text": "闪", "action": "sprint", "off": Vector2(-336, -100), "r": 58.0, "mode": "all", "anchor": "br"},
	{"id": "shot", "text": "1", "action": "air_shot", "off": Vector2(-338, -238), "r": 56.0, "mode": "air", "anchor": "br"},
	{"id": "art", "text": "2", "action": "skill_next", "off": Vector2(-236, -334), "r": 56.0, "mode": "air", "anchor": "br"},
	{"id": "summon", "text": "3", "action": "summon", "off": Vector2(-100, -350), "r": 56.0, "mode": "all", "anchor": "br"},
	{"id": "ult", "text": "4", "action": "ult", "off": Vector2(-394, -372), "r": 60.0, "mode": "ult", "anchor": "br"},
	# 2026-11-25 觉醒键：觉醒槽满了才浮出来，点一下就觉醒（键盘 V）
	{"id": "awk", "text": "觉", "action": "awaken", "off": Vector2(-478, -158), "r": 52.0, "mode": "awk", "anchor": "br"},
	# 武器切换（键盘 1 2 3 / Tab）：点一下切下一把，长按出切换盘滑着挑；果实（键盘 X）也在这颗里
	{"id": "weapon", "text": "换", "action": "weapon_next", "off": Vector2(-92, -482), "r": 46.0, "mode": "weapon", "anchor": "br"},
	{"id": "move", "text": "跳", "action": "jump", "off": Vector2(-490, -278), "r": 46.0, "mode": "ctx", "anchor": "br"},
	{"id": "car", "text": "车", "action": "vehicle", "off": Vector2(-92, 282), "r": 42.0, "mode": "all", "anchor": "tr"},      # 2026-12-17 VH-01：召车（离停着的车近 = 上车）
	{"id": "rp", "text": "境-", "action": "realm_prev", "off": Vector2(-262, 58), "r": 36.0, "mode": "all", "anchor": "tr"},
	{"id": "rn", "text": "境+", "action": "realm_next", "off": Vector2(-172, 58), "r": 36.0, "mode": "all", "anchor": "tr"},
]
## 开车时没有技能键和切换键，刹车 / 下车挪到拇指够得着的空位上
const DRIVE_POS := {"down": [Vector2(-338, -238), 56.0], "move": [Vector2(-92, -482), 46.0]}
## 引导（unlocks.gd / 新手任务）里指的按钮已经并进别的键：圈到新的那颗上
const TIP_ALIAS := {"fruit": "weapon"}
## 联机房间里要用跳的传承（单机问 kit.btn_act("move")；房间里本机 kit 不跑，按本命认）
const JUMP_INHERITS := ["canghai_mingzhu", "feipu_ningshuang", "leishen_zeus", "tayun_bu", "tianluo_yinsi"]
## 四个技能键 = E / Z / Q / R
const HERO_SLOT := {"shot": 0, "art": 1, "summon": 2, "ult": 3}
## 按钮图标（白色剪影）：有图画图、没图退回字；键上换成临时字（追 / 反 / 脱 / 瞬、开车的漂 / 刹…）的时候写字
const ICON_DIR := "res://assets/ui/touch/"
const ICON_K := 1.6                          # 图标边长 = 半径 × 这个
static var _icons := {}                      # 路径 → Texture2D（没有这张图存 null，免得每帧问磁盘）

var player: Player
var cam: CameraRig
var font: Font

## 正式关卡（搜打撤）：不摆满屏按钮，调试用的（境±）收掉。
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
const ROOM_KEYS := ["attack", "awk", "shot", "art", "summon", "ult", "weapon"]
const ROOM_ACTS := ["attack", "awaken", "air_shot", "skill_next", "summon", "ult", "fruit"]
# 正按着放的是第几个技能，由主场景写。按着那颗键的手指拖动要能转视角，不然没手瞄。
var room_hold_slot := -1
var room_navigation_ready := false:
	set(value):
		room_navigation_ready = value
		if room_navigation and not value and _busy():
			_release_all()
var drive: Node = null      # 2026-12-17 VH-01 载具（vehicle/vh_ctl.gd）：开车时 攻 / 闪 / 御 / 飞 换成 漂 / 氮 / 刹 / 下，别的键收起来
var _pad: Control
var _stick_view: Control      # 摇杆（推着 / 位置变了才重画）
var _under: Control           # 技能摇杆 / 攻键摇杆（按着拖的时候才每帧重画）
var _top: Control             # 第一次用的引导（开着才每帧重画）
var _views: Array = []        # 每颗按钮一个 BtnView（下标同 BUTTONS）
var _cd_was: Array = []       # 上一帧的冷却比例（转完那一下弹一下）
var _stick_was := false        # 摇杆上次画的样子：有没有手指 / 圆心（没手指时看屏幕大小）/ 推到哪
var _stick_at := Vector2.INF
var _stick_shown := Vector2.INF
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
# 常驻网页对象只借浏览器原本保留的触点表，避免活跃期间反复求值脚本文本。轮询仍每 0.12 秒执行。
var _web_state: JavaScriptObject
var _web_snapshot := "?"
var _web_alive := {}
var _web_base := OS.get_cmdline_user_args().has("--pf167-web-baseline") or OS.get_cmdline_user_args().has("--pf167-baseline")
var _ui_base := OS.get_cmdline_user_args().has("--pf167-ui-baseline") or OS.get_cmdline_user_args().has("--pf167-baseline")
var _dbg := false            # 网页版地址带 ?ttdbg 时：把触控状态写到 window.__gds，方便在浏览器里用合成触摸事件自检
var _dbg_t := 0.0
var _dbg_rel := 0.0          # 引擎给的 relative 和自己算的位移差得最多的一次（像素）
var _held := {}          # 触点序号 → 按钮下标
var _down := {}          # 按钮下标 → true
## PF-98：按钮状态整套重算的频率上限。手机网页只有 20 来帧，20 次 / 秒等于每帧都算（真机这颗脚本每帧 2 ms），网页 / 手机档压到 8 次
static var RV_HZ := 8.0 if (OS.has_feature("web") or OS.get_cmdline_user_args().has("--web-tier")) else 20.0
# 总开关与单项对照需共用PF-98 的取值。
static var _rv_base := PerfFlags.baseline("PF-98")
var _rv_last := -1.0e9
var _rv_down_sig := 0
# 只在按键集合变动后重算签名，常驻帧无需分配 keys 数组。
# 总开关与单项对照需共用PF-98b 的取值。
static var _pf98b_base: bool = PerfFlags.baseline("PF-98b")
var _rv_down_dirty: bool = true
var _rv_live_views: Array[BtnView] = []
var _rv_todo := PackedInt32Array()      # 这一轮还没重算的键
# 算一遍各键样子的途中，果实那两问要问五六次，答案不会变，只真的查一次。按键处理不走这里
var _look_pass := false
var _pass_fruit := -1
var _pass_solo := -1
static var _calm := RV_HZ < 20.0      # 网页 / 手机：呼吸的那圈边隔一帧改一次
var _acts := {}          # 触点序号 → 实际按下的动作
var _ui_touch := {}      # 触点序号 → 按在上面、要收抬起的界面（有 ui_touch 方法的，如小地图）
var _fake_at := Vector2.INF      # 引擎刚补的假鼠标按在哪儿；紧跟着来的触点就是它跟的那根手指
var _first := 0                  # 引擎跟的是哪根
var _first_on := false           # 那根正按在这一层上（摇杆、镜头、战斗键），界面空着，可以替第二根补
var _tap := {}                   # 正替第二根手指补假鼠标：{idx, at 上一处}
var _faking := false             # 自己补的那份会从 _input 再过一遍，别当成引擎的
## 2026-12-28 切换盘（原来是围着切换键的四颗圆钮）：长按 / 按住往外滑展开。
##   一口气滑完松手 = 换成正中那一项；没滑就松手 = 盘留着，在盘上滑着看、点哪颗用哪颗，点盘外收起（那一下照常当攻击 / 转镜头用）。
## 按着切换键的那根手指 {idx 触点, t 按了多久, o 按下处, last 上一处, moved 滑了没有, open 盘开了}；空 = 没在按
var _wpn := {}
## 盘留着时按在盘上的那根手指 {idx, o, last, moved, vel 滑多快}
var _wh := {}
var wheel: PickWheel
var _others: Array = []      # 不是本命的那些传承：开盘时取一次
const WHEEL_HOLD := 0.3      # 按住这么久出盘（之前松手 = 切下一把）
const WHEEL_IDLE := 6.0      # 盘留着没人碰，这么久自己收
const WHEEL_OFF := Vector2(-370.0, 222.0)      # 盘心：离右边多远、离上边多远（盘和名字的下沿都在技能四上面，四颗技能键一颗不压）
const WHEEL_DRAG := 14.0     # 滑过这么多像素才算滑（不到 = 点）
const WHEEL_DIM := ["car", "rp", "rn"]      # 盘开着时变淡的键（挨着盘的；战斗键都不变，照样能按）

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
	add_to_group(&"drop_press")
	_web = OS.has_feature("web")
	if _web:
		JavaScriptBridge.eval(WEB_JS, true)
		if not _web_base:
			_web_state = JavaScriptBridge.get_interface("__gdt")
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
		v.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS      # 图标缩得很小（小胶囊里的数字），不带多级会毛
		_pad.add_child(v)
		v.halo = RingFx.new()
		v.halo.visible = false
		v.add_child(v.halo)
		v.flare = RingFx.new()
		v.flare.visible = false
		v.add_child(v.flare)
		_views.append(v)
		_cd_was.append(0.0)
	wheel = PickWheel.new()
	_pad.add_child(wheel)
	_top = _sub_layer(_draw_top)
	_top.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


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
	if DRIVE_POS.has(str(b["id"])) and _driving():
		return vs + ((DRIVE_POS[str(b["id"])] as Array)[0] as Vector2)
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


## 2026-12-02 凡阶 3C 接口（.claude/skills/inherit-forge/references/framework.md 第十一节）：攻 / 闪 / 飞 三颗键，
## 传承 kit 可以换字（btn_text(id)）/ 换这一下按下发的动作（btn_act(id)，松开发同一个）；返回 "" = 照常。技能四键走 kit 的 touch_text
const KIT_BTNS := ["attack", "dash", "move"]
func _driving() -> bool:
	return drive != null and is_instance_valid(drive) and bool(drive.get("driving"))


func _kit_btn(m: String, id: String) -> String:
	if _driving():
		return str(drive.call("touch_text" if m == "btn_text" else "touch_act", id))
	if room_navigation or not KIT_BTNS.has(id) or not _hero() or not player.kit.has_method(m):
		return ""
	return str(player.kit.call(m, id))


## 2026-12-03 灵阶批 A（离火火候）：传承 kit 给攻 / 闪 / 飞加一圈量条 —— btn_ring(id) 返回 [0~1, 颜色]，[] = 不画
func _kit_ring(id: String) -> Array:
	if _driving():
		return drive.call("touch_ring", id)
	if room_navigation or not KIT_BTNS.has(id) or not _hero() or not player.kit.has_method("btn_ring"):
		return []
	var v: Variant = player.kit.call("btn_ring", id)
	return v as Array if v is Array and (v as Array).size() >= 2 else []


func _btn_r(b: Dictionary) -> float:
	if DRIVE_POS.has(str(b["id"])) and _driving():
		return float((DRIVE_POS[str(b["id"])] as Array)[1])
	return float(b["r"])


func _riding() -> bool:
	return room_riding or player != null and player.air.riding()


## 降 / 跳 这两颗平时不露，只在非用不可的时候借用：驭龙要升降，几枚传承变身后有跳跃招（踏云 / 荡丝 / 浪尖腾跃…）
func _ctx_on(id: String) -> bool:
	if _riding():
		return true
	if id != "move" or not _hero():
		return false
	if room_navigation:
		return room_combat and player.st == Player.St.AIR and room_inherit in JUMP_INHERITS
	return _kit_btn("btn_act", "move") != ""


## 果实并在切换键里：0 没有（没装 / 没开放 / 这会儿不给用）、1 能用或在冷却、2 等级锁着、3 变身中
func _fruit_mode() -> int:
	if not _look_pass:
		return _fruit_now()
	if _pass_fruit < 0:
		_pass_fruit = _fruit_now()
	return _pass_fruit


func _fruit_now() -> int:
	if not _hero() or player.fruit == null and not room_navigation:
		return 0
	var air := player.st == Player.St.AIR
	if room_navigation:
		if not room_combat or not air:
			return 0
		if room_meter != null and room_meter.active and room_inherit == room_meter.id:
			return 3
		return int(player.fruit.call("btn_mode")) if room_fruit and player.fruit != null else 0
	if not air and (not _ex_ground() or player.is_downed()):
		return 0
	return 3 if bool(player.fruit.get("active")) else int(player.fruit.call("btn_mode"))


## 只开放了一把武器、又有果实可用：切换键直接就是果实，点一下就吃
func _solo_fruit() -> bool:
	if not _look_pass:
		return _solo_now()
	if _pass_solo < 0:
		_pass_solo = int(_solo_now())
	return _pass_solo == 1


func _solo_now() -> bool:
	var fm := _fruit_mode()
	return (fm == 1 or fm == 2) and player.weapons_open().size() < 2


func _wheel_open() -> bool:
	return wheel != null and wheel.live


func _btn_on(b: Dictionary) -> bool:
	if _driving():
		return bool(drive.call("touch_on", str(b["id"])))
	if str(b["mode"]) == "ctx":
		return _ctx_on(str(b["id"]))
	if room_navigation and not (room_combat and str(b["id"]) in ROOM_KEYS):
		return str(b["id"]) == "dash"
	if str(b["id"]) == "car":
		# 切换盘开着时让开
		return drive != null and is_instance_valid(drive) and not _wheel_open() and str(drive.call("block")) == ""
	var air := player != null and player.st == Player.St.AIR
	if room_navigation and HERO_SLOT.has(str(b["id"])) and not (air and _hero()):
		return false      # 房间里技能只有腾空才放得出来
	if room_navigation:
		# 本人回执已确认形态时，不能让法诀或原兵器的显隐条件遮住传承四槽。
		if room_inherit != "" and HERO_SLOT.has(str(b["id"])):
			# 化龙人形四槽已由同一房间时钟验招，显示仍按本命解锁数，不跟本地假冷却。
			return true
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
		return _hero() and not player.is_downed() and not player.dead and (_fruit_mode() > 0 or player.weapons_open().size() >= 2)
	if str(b["mode"]) == "awk":
		return (air or _ex_ground()) and player != null and player.air.awaken_ready()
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
	if action in ["", "ride_up", "ride_down", "ride_dash"]:
		return
	# 触屏注入的 InputEventAction 不依赖键位，同样只能发飞行和导航动作。
	if room_navigation and action not in ["fly", "jump", "sprint"]:
		# 换个名字交给主场景发给房间。不能按原动作名发：本机的空战脚本还在跑，
		# 会在本地打出一拳、自己涨觉醒槽。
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
	return _stick_on or _look_on or _pinch_on or not _held.is_empty() or not _wh.is_empty() or not _ui_touch.is_empty()


## 这会儿屏幕归别的界面，这一层不接手指
func _away() -> bool:
	return blocked or get_tree().paused or get_tree().get_first_node_in_group(VEIL_GROUP) != null


## 断线层要盖上来收走输入（net_v2/auth.gd）：松手传不到这儿了，按着的先全放掉
func drop() -> void:
	_tap_end(false)
	_release_all()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		if is_inside_tree():
			drop()


func _input(e: InputEvent) -> void:
	if _faking:
		return
	if e is InputEventMouse:
		_fake_seen(e as InputEventMouse)
		return
	if e is InputEventScreenTouch:
		var ft := e as InputEventScreenTouch
		if ft.pressed and ft.position.is_equal_approx(_fake_at):
			_first = ft.index
			_first_on = true
		elif not ft.pressed and ft.index == _first:
			_first_on = false
	if _away() or (room_navigation and not room_navigation_ready):
		if _busy():
			_release_all()
		if _spare(e):
			get_viewport().set_input_as_handled()
		return
	if e is InputEventScreenTouch:
		var t := e as InputEventScreenTouch
		if t.pressed:
			_touch_down(t.index, t.position)
		elif not _spare(t):
			_touch_up(t.index)
		get_viewport().set_input_as_handled()
	elif _spare(e):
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
		elif not _wh.is_empty() and int(_wh["idx"]) == d.index:
			_wh_drag(d.position, d.velocity)
		elif _look_on and d.index == _look_idx:
			var dl := d.position - _look_last
			_look_last = d.position
			if _dbg:
				_dbg_rel = maxf(_dbg_rel, (d.relative - dl).length())
			_look_by(dl)
		get_viewport().set_input_as_handled()


## 引擎补的假鼠标路过。第二根手指正点着界面时，第一根的挪动和松开别传过去，会把那一下搅黄
func _fake_seen(m: InputEventMouse) -> void:
	if m.device != InputEvent.DEVICE_ID_EMULATION:
		return
	var b := m as InputEventMouseButton
	if b != null and b.pressed and b.button_index == MOUSE_BUTTON_LEFT:
		_tap_end(false)
		_fake_at = b.position
	elif not _tap.is_empty():
		get_viewport().set_input_as_handled()


## 一根手指按在界面上。第一根引擎自己会补假鼠标；第一根占着这一层时，另一根由这里补。返回 true = 替它补了
func _tap_begin(idx: int, at: Vector2) -> bool:
	if not _first_on or idx == _first:
		_first_on = false
		return false
	_tap_end(false)
	_tap = {"idx": idx, "at": at}
	_tap_send(at, true, false)
	return true


## 返回 true = 这个事件归补的那份假鼠标管
func _spare(e: InputEvent) -> bool:
	var t := e as InputEventScreenTouch
	if t != null and t.pressed:
		return _tap_begin(t.index, t.position)
	var d := e as InputEventScreenDrag
	if _tap.is_empty() or (t == null and d == null) or int(_tap["idx"]) != (t.index if t != null else d.index):
		return false
	if d != null:
		_tap_send(d.position, true, true)
		_tap["at"] = d.position
	else:
		_tap_end(not t.canceled)
	return true


## 收尾：click = 在原地松手，算点了一下；否则挪到屏幕外再松，按钮当没点
func _tap_end(click: bool) -> void:
	if _tap.is_empty():
		return
	var at: Vector2 = _tap["at"] if click else Vector2(-1.0e5, -1.0e5)
	_tap_send(at, true, true)
	_tap = {}
	_tap_send(at, false, false)


func _tap_send(at: Vector2, down: bool, move: bool) -> void:
	var m: InputEventMouse
	if move:
		var mv := InputEventMouseMotion.new()
		mv.relative = at - (_tap["at"] as Vector2)
		m = mv
	else:
		var b := InputEventMouseButton.new()
		b.button_index = MOUSE_BUTTON_LEFT
		b.pressed = down
		m = b
	m.device = InputEvent.DEVICE_ID_EMULATION
	m.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	m.position = at
	m.global_position = at
	_faking = true
	get_viewport().push_input(m, true)
	_faking = false


## 手指滑了 dl 像素 → 转视角
func _look_by(dl: Vector2) -> void:
	if cam != null and dl.length() < _size().x * 0.35:     # 一步跨过小半个屏幕的不是手指在滑
		var p0 := cam.pitch
		cam.yaw -= dl.x * LOOK_SENS
		cam.pitch = clampf(cam.pitch - dl.y * LOOK_SENS, CameraRig.PITCH_MIN, CameraRig.PITCH_MAX)
		cam.touch_look(-dl.x * LOOK_SENS, cam.pitch - p0)     # 画面按真实时间摊开播放（camera_rig.gd 的 TOUCH_W），yaw / pitch 本身当帧到位


func _touch_down(idx: int, pos: Vector2) -> void:
	_touch_up(idx)      # 这个序号上要是还挂着没收到「抬起」的旧触点，先当它抬起了
	if _wheel_open() and _wpn.is_empty():
		var wb := _wpn_btn()
		if wheel.has_point(_wheel_at(pos)):
			if _wh.is_empty():
				_wh = {"idx": idx, "o": pos, "last": pos, "moved": false, "vel": Vector2.ZERO}
			return
		_wheel_close()
		if pos.distance_to(_btn_pos(wb)) <= _btn_r(wb) * 1.15:
			return      # 再点一下切换键 = 收起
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
				_acts[idx] = ""
				if _solo_fruit():
					_acts[idx] = "fruit"
					_fire("fruit", true)
				elif _fruit_mode() != 3:      # 变身中这颗只写剩余时间，按了没反应
					# 不当场发动作：松手时看按了多久（点按 = 下一把、长按 = 切换盘上挑的那项）
					_wpn = {"idx": idx, "t": 0.0, "o": pos, "last": pos, "moved": false, "open": false}
				return
			var act: String = b["action"]
			# 只在按下的这一刻确定用途，不向原飞行控制器注入第二份事件。
			if room_riding and b["id"] in ["move", "down", "dash"]:
				act = "ride_up" if b["id"] == "move" else ("ride_down" if b["id"] == "down" else "ride_dash")
			var ka := _kit_btn("btn_act", str(b["id"]))
			if ka != "":
				act = ka      # 2026-12-02 凡阶 3C：传承 kit 换这一下发的动作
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
				if idx == _first:
					_first_on = false
			else:
				_tap_begin(idx, pos)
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
	if not _wh.is_empty() and int(_wh["idx"]) == idx:
		_wh_up()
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
			uc.call("drop")      # 断在半路不算点
	_ui_touch.clear()
	for idx: int in _held.keys():
		var ra := str(_acts.get(idx, BUTTONS[int(_held[idx])]["action"]))
		_fire(ra, false)
	_held.clear()
	_wpn = {}
	_wh = {}
	_wheel_close()
	_acts.clear()
	_sk_drag.clear()
	_hold_look.clear()
	_atk_drag = {}
	_atk_stick_out()
	for di: int in _down.keys():
		_press_fx(di, false)
	_down.clear()
	_rv_down_dirty = true
	_stick_on = false
	_look_on = false
	_pinch_on = false
	_set_stick(Vector2.ZERO)


## 网页版：和浏览器对一次账，屏幕上已经没有的手指就地松开（系统手势、弹窗、切后台把「抬起」吞掉的情况）
func _web_ids() -> Variant:
	if _web_state != null:
		return _web_state.ids
	return JavaScriptBridge.eval("window.__gdt?window.__gdt.ids:'?'", true)


func _unpack_ids(text: String) -> Dictionary:
	var alive := {}
	for part: String in text.split(",", false):
		alive[int(part)] = true
	return alive


func _sync_web() -> void:
	var raw: Variant = _web_ids()
	if not raw is String or raw == "?":
		return
	# 浏览器没有变化时仍核对本地触点。丢失的抬起事件、负序号和同号复用不能因为命中缓存被跳过。
	if _web_base or raw != _web_snapshot:
		_web_alive = _unpack_ids(raw)
		_web_snapshot = raw
	var alive := _web_alive
	for idx: int in _held.keys():
		if not alive.has(idx):
			_touch_up(idx)
	if not _wh.is_empty() and not alive.has(int(_wh["idx"])):
		_touch_up(int(_wh["idx"]))
	if _stick_on and not alive.has(_stick_idx):
		_touch_up(_stick_idx)
	# 两指一起失去抬起事件时，先去掉已消失的副指，防止主指抬起把它误接为下一根转向指。
	if not _web_base and _pinch_on and not alive.has(_pinch_idx):
		_touch_up(_pinch_idx)
	if _look_on and not alive.has(_look_idx):
		_touch_up(_look_idx)
	if _web_base and _pinch_on and not alive.has(_pinch_idx):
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
		if _away():
			_release_all()
		elif _web:
			_web_t -= dt
			if _web_t <= 0.0:
				_web_t = 0.12
				_sync_web()
	if not _wpn.is_empty() and not bool(_wpn["open"]):
		_wpn["t"] = float(_wpn["t"]) + dt
		if float(_wpn["t"]) >= WHEEL_HOLD:
			_wheel_show()
	if _wheel_open() and (blocked or get_tree().paused or not _btn_on(_wpn_btn()) or _fruit_mode() == 3
			or (_wpn.is_empty() and _wh.is_empty() and wheel.idle > WHEEL_IDLE)):
		_wheel_close()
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
		if _solo_fruit():
			return _btn_state("fruit")
		return Vector2(0.0, 1.0 if _fruit_mode() == 3 or player.swap_block() == "" else 0.0)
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
const F_BASE := 0       # 深灰半透
const F_DOWN := 1       # 按下：蓝
const F_HINT := 2       # 这一下有特殊用法（追 / 反 / 踏 / 弹 / 擒 / 雨）：亮蓝底墨字
const F_TEAL := 3       # 受身（脱）：青底墨字
const F_ACCEPT := 4     # 可以接波（对波）：蓝色一鼓一鼓（每帧重画）
const F_CLASH := 5      # 对波 / 拳劲对拼连点：黄色闪（每帧重画）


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
	var ink := true
	var tw: Tween
	const PenK := preload("res://scripts/vivid/hud_pen.gd")

	func _draw() -> void:
		var p := PenK.Pen.new()
		if ink:
			p.draw_arc(Vector2.ZERO, r, 0.0, TAU, 0, Color(0.02, 0.025, 0.05, col.a * 0.6), w + 3.0)
		p.draw_arc(Vector2.ZERO, r, 0.0, TAU, 0, col, w)
		p.flush(self)


## 一层满屏的画布（摇杆 / 技能摇杆 / 引导）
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


## 弹一下（冷却转完 / 键刚浮出来）；flare = 再放一圈亮蓝往外扩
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


## 每帧：算每颗键的 look，变了才重画；摇杆 / 技能摇杆 / 引导层按需重画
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
	if full and _calm and not _rv_base and not _pf98b_base and down_sig == _rv_down_sig and _rv_last <= now:
		if _rv_todo.is_empty():      # 上一轮还没做完就等它，免得老轮到同一半
			_rv_last = now
			_vf += 1
			if _vf % 2 == 0 or not _down.is_empty() or _stick_on or _look_on or not _wpn.is_empty():
				for i in BUTTONS.size():
					var v: BtnView = _views[i]
					if v.look.size() == 0 or (i + (_vf >> 1)) % 2 == 0 or _down.has(i) or bool(v.look.get("anim", false)):
						_rv_todo.append(i)
		full = false
	if not full:
		if not _rv_todo.is_empty():
			_look_some(breath)
		# 显隐只在整套刷新时切换，中间帧可直接遍历在画的按钮。
		var active: Array = _views if _pf98b_base else _rv_live_views
		var breathe := not _calm or Engine.get_process_frames() % 2 == 0
		for v: BtnView in active:
			if _pf98b_base and not v.visible:
				continue
			# 下沉补间仍逐帧跟踪，静止位置无需再次写控件。
			var at: Vector2 = v.at + Vector2(0.0, v.sink)
			if _pf98b_base or v.position != at:
				v.position = at
			if breathe and v.halo.visible:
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
	var under_live := false
	_vf += 1
	if _vf % 2 != 0 and _down.is_empty() and not _stick_on and not _look_on and _wpn.is_empty():
		return      # 手指没按着：一秒刷 30 次就够
	# 真要重排了才清，松手那一下提前返回时清掉的话，键会沉着不弹回来
	if not _pf98b_base:
		_rv_live_views.clear()
	_look_pass = true
	_pass_fruit = -1
	_pass_solo = -1
	for i in BUTTONS.size():
		var v: BtnView = _views[i]
		# 2026-12-11 PK-01：键的样子（能不能用 / 冷却 / 提示字）三帧算一遍就够，错开；按着的、一鼓一鼓的照旧每帧
		if v.look.size() > 0 and (i + (_vf >> 1)) % 2 != 0 and not _down.has(i) and not bool(v.look.get("anim", false)):
			if v.visible:
				v.position = _btn_pos(BUTTONS[i]) + Vector2(0.0, v.sink)
				if v.halo.visible:
					v.halo.modulate.a = 0.3 + 0.6 * breath
					v.halo.scale = Vector2.ONE * (1.0 + 0.035 * breath)
				if not _pf98b_base:
					_rv_live_views.append(v)
			under_live = under_live or (v.visible and bool(v.look.get("under", false)))
			continue
		_look_one(i, breath)
		under_live = under_live or (v.visible and bool(v.look.get("under", false)))
	_look_pass = false
	if under_live or _under_was:
		_under.queue_redraw()
	_under_was = under_live
	_refresh_top()


## 第 i 颗键整套重算一遍，样子变了才重画
func _look_one(i: int, breath: float) -> void:
	var v: BtnView = _views[i]
	var lk := _btn_look(i)
	if not bool(lk["v"]):
		if v.visible:
			v.visible = false
		_cd_was[i] = 0.0
		_rv_live_views.erase(v)
		return
	var c: Vector2 = lk["c"]
	lk.erase("c")
	var appeared := not v.visible
	if _pf98b_base or appeared:
		v.visible = true
	if not _pf98b_base and not _rv_live_views.has(v):
		_rv_live_views.append(v)
	v.at = c
	var at: Vector2 = c + Vector2(0.0, v.sink)
	if _pf98b_base or v.position != at:
		v.position = at
	if appeared or bool(lk.get("anim", false)) or lk != v.look:
		v.look = lk
		v.queue_redraw()
	# 可用时那圈呼吸的边
	var hc: Variant = lk.get("halo")
	if hc is Color:
		var glow := bool(lk["glow"])
		var hr := float(lk["r"]) * (1.24 if glow else 1.1)      # 发光的键：外面一圈细线；别的：贴着白圈
		if not v.halo.visible or v.halo.r != hr or v.halo.col != (hc as Color):
			v.halo.r = hr
			v.halo.col = hc
			v.halo.w = 1.8 if glow else 3.0
			v.halo.ink = not glow
			v.halo.queue_redraw()
		v.halo.visible = true
		v.halo.modulate.a = 0.3 + 0.6 * breath
		v.halo.scale = Vector2.ONE * (1.0 + 0.035 * breath)
	elif v.halo.visible:
		v.halo.visible = false
	# 刚浮出来：轻轻弹一下；冷却刚转完：弹一下 + 一圈亮蓝往外扩
	var cdn := float(lk["cd"])
	if appeared:
		_pop(i, 1.14, false)
	elif float(_cd_was[i]) > 0.0 and cdn <= 0.0 and bool(lk["use"]):
		_pop(i, 1.24, true)
	_cd_was[i] = cdn


## 手机上没有手指起落时，整套重算摊到后面几帧，每帧两颗（没露出来的不算数，一问就完），不全挤在一帧
func _look_some(breath: float) -> void:
	_look_pass = true
	_pass_fruit = -1
	_pass_solo = -1
	var n := 0
	while n < 2 and not _rv_todo.is_empty():
		var i := _rv_todo[-1]
		_rv_todo.remove_at(_rv_todo.size() - 1)
		_look_one(i, breath)
		n += int((_views[i] as BtnView).visible)
	_look_pass = false
	if _rv_todo.is_empty():
		var live := false
		for v: BtnView in _rv_live_views:
			live = live or bool(v.look.get("under", false))
		if live or _under_was:
			_under.queue_redraw()
		_under_was = live


## 摇杆和引导层（每帧都跑，很轻）
func _refresh_top() -> void:
	# 摇杆：推着 / 换了位置才重画
	# PF-182：分开比，不再每帧建一个数组；推着的时候也用不着问屏幕大小
	var at := _stick_origin if _stick_on else _size()
	var shown := _stick_vec.snapped(Vector2(0.01, 0.01))
	if _stick_on != _stick_was or at != _stick_at or shown != _stick_shown:
		_stick_was = _stick_on
		_stick_at = at
		_stick_shown = shown
		_stick_view.queue_redraw()
	# 引导：开着时每帧画（有呼吸），关掉那一帧再画一次清掉；切换盘开着时让开
	var top_live := tip_btn != "" and not _wheel_open() and tip_visible(tip_btn)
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
	var bid := str(b["id"])
	if not _btn_on(b):
		return {"v": false}
	var meter_on := room_navigation and room_combat and room_meter != null and room_meter.active and room_inherit == room_meter.id
	# 切换键里的果实：变身中整颗换成剩余时间；只有一把武器时整颗就是果实
	var fmode := _fruit_mode() if bid == "weapon" else 0
	var solo := bid == "weapon" and fmode != 3 and _solo_fruit()
	var c := _btn_pos(b)
	var r: float = _btn_r(b)
	# 同步表的槽在一次绘制内不会换代。只借到本次返回，避免比例、觉醒、秒数、能量重复取同一槽。
	var meter_skill := meter_on and HERO_SLOT.has(bid)
	var snapshot: Variant = room_meter.skill_info(int(HERO_SLOT[bid])) if meter_skill and not _ui_base else null
	var st := Vector2(float(snapshot.cd_ratio), 1.0 if snapshot.ready else 0.0) if snapshot != null else _btn_state(bid)
	var on := _down.has(i)
	var usable := st.y > 0.5
	var face := F_DOWN if on else F_BASE
	var anim := false
	var halo: Variant = null
	var glow := false
	var arcs: Array = []           # [离圈多远, 0~1, 颜色]：量条
	var flash: Array = []          # [离圈多远, 颜色]：一鼓一鼓的提示圈（每帧重画）
	var pips: Array = []           # [几格, 亮几格, 颜色]：键上方一排小块
	var air_duel := player != null and player.st == Player.St.AIR and player.air.engaged()
	# 只有闪避键会显示瞬身圈。没有消费者的帧省掉取组，仍使用 PF-07e 的帧内缓存。
	var vanish_now: bool = _pf98b_base and air_duel and _vanish_cue()
	var clash: bool = bid == "attack" and player != null and not room_navigation and player.air.mash_prompt()    # 对波 / 拳劲对拼：连点（联机不用单机状态猜提示）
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
	#   闪 → 对手的攻击马上到（现在按就是瞬身）时外圈一鼓一鼓的黄圈，字换成「瞬」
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
		if bid == "dash" and (vanish_now if _pf98b_base else _vanish_cue()):
			hint = "瞬"
			flash.append([13.0, VK.YELLOW])
			anim = true
		if bid == "dash" and hint == "" and pa.tech_ready():
			# 2026-11-23 真人对打：被打飞了，这会儿按「闪」就是受身脱身
			hint = "脱"
			if not on:
				face = F_TEAL
	if bid == "dash" and _hero() and player.st == Player.St.AIR:
		# 2026-11-25 英雄档：闪现按次数算，按钮下沿两段弧 = 还剩几次（化龙后的虚弱：闪不了，变灰）
		# 正式房的虚弱窗口与龙息都只能取当前轮的资源。
		var weak := player.fruit != null and float(player.fruit.get("weak_t")) > 0.0
		if room_navigation and room_meter != null:
			weak = room_meter.weak_t > 0.0
		pips.append([int(Player.DASH_MAX), int(floorf(float(player.dash_n))), Color(0.55, 0.57, 0.62) if weak else VK.WHITE])
	if fmode == 3:
		# 变身中：外圈 = 剩余时间（觉醒中停走）
		arcs.append([r * 0.13, snappedf(room_meter.ratio() if meter_on else float(player.fruit.call("ratio")), 0.004), VK.LIME])
	var kring := _kit_ring(bid)
	if not kring.is_empty():
		arcs.append([r * 0.13, snappedf(clampf(float(kring[0]), 0.0, 1.0), 0.004), kring[1] as Color])
	var atk_stick := bid == "attack" and on and _atk_stick_on()      # 2026-12-07 雷神蓄力：按住「攻」拖 = 调出手角度（画在 _under）
	# 资源显示与技能摇杆隔离，不能让当下兵器的特有状态盖住本命。
	if meter_skill and bool(snapshot.aw if snapshot != null else room_meter.skill_info(int(HERO_SLOT[bid])).aw):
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
		var sv := float(snapshot.left) if snapshot != null else _cd_secs("fruit" if solo else bid)
		if sv >= 0.95:
			secs = int(ceilf(sv))
	if meter_skill:
		var slot_id: int = HERO_SLOT[bid]
		var amount := float((snapshot if snapshot != null else room_meter.skill_info(slot_id)).get("energy", -1.0))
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
	if _riding():
		# 2026-11-27 觉醒驭龙：「升」（按住往上）、「降」（按住往下）、「疾」（按住疾游）。联机按本席回执认，不依赖本地骑乘标记
		txt = str({"move": "升", "down": "降", "dash": "疾"}.get(bid, txt))
	var kbt := _kit_btn("btn_text", bid)
	if kbt != "":
		txt = kbt      # 2026-12-02 凡阶 3C：传承 kit 换攻 / 闪 / 跳的字（踏 / 丝 / 跃 / 拔 / 回 / 旋 / 影）
	# 图标：键上是本字（没换成临时字）才用图。全游戏通用，不跟武器 / 传承 / 觉醒换（2026-12-22 用户定）
	var img := ""
	var num := str(secs) if secs > 0 else ""      # 盖在图标上的大号秒数
	if hint == "" and not accept and not clash and kbt == "":
		if HERO_SLOT.has(bid):
			img = "skill%d" % (int(HERO_SLOT[bid]) + 1)
		elif bid == "weapon":
			img = "w_fruit" if solo or fmode == 3 else "swap"
			if fmode == 3:
				num = str(int(ceilf(room_meter.fruit_t if meter_on else float(player.fruit.get("fruit_t")))))
		elif bid == "awk":
			img = "awaken"
		elif bid == "car" or bid == "attack" and txt == "攻" or bid == "dash" and txt == "闪":
			img = bid
		if img != "":
			img = ICON_DIR + img + ".png"
			if _icon_tex(img) == null:
				img = ""
	var fs := int(r * (0.72 if txt.length() <= 1 else 0.46))
	# 2026-11-26 上古传承：熟练没到的技能键 = 压暗的圆片上一把锁 + 「LvN」（字不写：按了也放不出来）
	var lock: Array = []
	if room_navigation and room_inherit != "" and HERO_SLOT.has(bid):
		var skill_slot: int = HERO_SLOT[bid]
		if not RoomStore.skill_unlocked(room_inherit, skill_slot):
			lock = ["Lv%d" % RoomStore.unlock_lv(room_inherit, skill_slot)]
	elif _hero() and HERO_SLOT.has(bid) and player.kit != null and player.kit.has_method("slot_locked") \
			and bool(player.kit.call("slot_locked", int(HERO_SLOT[bid]))):
		lock = ["Lv%d" % int(player.kit.call("unlock_lv", int(HERO_SLOT[bid])))]
	elif solo and fmode == 2:
		lock = [_fruit_lock_text()]
	var ready := not on and lock.is_empty() and cd <= 0.0 and usable
	if ready and sk_ss.is_empty() and (bid == "ult" or bid == "awk") and hint == "":
		glow = true      # 技能四能放 / 觉醒槽满：整颗蓝色发光，外面一圈细线呼吸
		if halo == null:
			halo = VK.LIME
	elif halo == null and (face == F_HINT or ready and bid == "weapon" and fmode == 1 and _fruit_ready()):
		halo = VK.LIME      # 切换键外面这圈 = 果实可以用了
	return {"v": true, "c": c, "r": snappedf(r, 0.5), "face": face, "use": usable, "txt": txt, "img": img, "num": num, "fs": fs,
			"lock": lock, "cd": cd, "slot": int(HERO_SLOT.get(bid, -1)), "arcs": arcs, "flash": flash, "pips": pips,
			"pips_dn": bid == "dash", "glow": glow, "halo": halo, "anim": anim, "under": atk_stick or not sk_ss.is_empty()}


## 果实现在按下去就能吃
func _fruit_ready() -> bool:
	var st := _btn_state("fruit")
	return st.x <= 0.0 and st.y > 0.5


## 果实锁着时写在锁下面的字：几级开放，和旁边技能键的锁字一个写法
func _fruit_lock_text() -> String:
	var s := str(player.fruit.call("lv_block"))
	return "Lv%d" % s.get_slice("·", 1).to_int() if s.contains("·") else ""


## 图标贴图（缓存；路径不存在 = null）
static func _icon_tex(path: String) -> Texture2D:
	if path == "":
		return null
	if not _icons.has(path):
		_icons[path] = load(path) if ResourceLoader.exists(path) else null
	return _icons[path]


## 画一颗键（原点 = 圆心）
func _draw_btn(node: CanvasItem, lk: Dictionary) -> void:
	if lk.is_empty() or not bool(lk.get("v", false)):
		return
	var ci := HK.Pen.new()      # 整颗键画进一支笔，最后一次画到 node 上
	_paint_btn(ci, Vector2.ZERO, lk)
	ci.flush(node)


const DISC := Color(0.173, 0.196, 0.267)      # 圆片的深灰蓝
const GLOW_IN := Color(0.086, 0.18, 0.5)      # 发光那颗圆片的暗芯


## 一颗圆钮：发光 → 圆片 → 圈 → 冷却 → 图标 / 字 → 次数弧
func _paint_btn(ci: HK.Pen, o: Vector2, lk: Dictionary) -> void:
	var r := float(lk["r"])
	var face := int(lk["face"])
	var usable := bool(lk["use"])
	var glow := bool(lk["glow"])
	var plain := face == F_BASE
	var now := float(Time.get_ticks_msec()) * 0.001
	var pulse := 0.5 + 0.5 * sin(now * 30.0)
	if face == F_ACCEPT:
		r *= 1.0 + 0.064 * sin(now * 30.0)
	# 外圈：量条（火量 / 剩余时间 / 传承量条 / 接波预警）、一鼓一鼓的提示圈
	for a: Array in lk["arcs"]:
		HK.meter(ci, o, r + float(a[0]), float(a[1]), a[2] as Color, 4.5)
	for fl: Array in lk["flash"]:
		ci.draw_arc(o, r + float(fl[0]), 0.0, TAU, 48, Color(VK.INK, 0.5), 8.0, true)
		ci.draw_arc(o, r + float(fl[0]), 0.0, TAU, 48, Color(fl[1] as Color, 0.55 + 0.45 * pulse), 5.0, true)
	# 圆片
	var fg := Color(1, 1, 1, 1.0 if usable or not plain else 0.4)
	if glow:
		ci.radial(o, r * 0.94, r * 1.42, Color(VK.ACCENT, 0.72), Color(VK.ACCENT, 0.0))
		ci.radial(o, 0.0, r, Color(GLOW_IN, 0.86), Color(VK.ACCENT, 0.86))
	else:
		var fill := Color(DISC, 0.5 if usable else 0.34)
		match face:
			F_DOWN:
				fill = Color(VK.ACCENT, 0.94)
				ci.radial(o, r * 0.98, r * 1.24, Color(VK.ACCENT, 0.5), Color(VK.ACCENT, 0.0))
			F_HINT:
				fill = Color(VK.LIME, 0.95)
				fg = VK.INK
			F_TEAL:
				fill = Color(VK.TEAL, 0.95)
				fg = VK.INK
			F_ACCEPT:
				fill = Color(VK.ACCENT.lightened(0.12), 0.8 + 0.18 * pulse)
			F_CLASH:
				fill = Color(VK.YELLOW, 0.8 + 0.18 * pulse)
				fg = VK.INK
		ci.circle(o, r, fill)
		if plain:
			ci.radial(o, r * 0.72, r, Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.13 if usable else 0.05))      # 圆片边缘微微亮，像一层薄玻璃
	# 圈
	ci.draw_arc(o, r * 1.075, 0.0, TAU, 0, Color(1, 1, 1, 0.1 if usable else 0.05), r * 0.15)
	if glow:
		ci.draw_arc(o, r, 0.0, TAU, 0, VK.LIME, 5.0)
		ci.draw_arc(o, r, 0.0, TAU, 0, VK.WHITE, 2.4)
	else:
		ci.draw_arc(o, r, 0.0, TAU, 0, Color(1, 1, 1, (0.62 if usable else 0.28) if plain else 0.95), 2.2)
	# 锁 / 冷却 / 图标 / 字
	var lock: Array = lk["lock"]
	var cd := float(lk["cd"])
	var num := str(lk["num"])
	var slot := int(lk["slot"])
	if not lock.is_empty():
		HK.lock(ci, o, r, str(lock[0]), VK.WHITE)
	else:
		if cd > 0.0:
			HK.cd_sector(ci, o, r * 0.98, cd, Color(0.04, 0.047, 0.086, 0.5), Color(0, 0, 0, 0))
			if cd < 0.995:
				ci.draw_arc(o, r, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - cd), maxi(int(40.0 * (1.0 - cd)), 3), VK.LIME, 3.0)
		var tex := _icon_tex(str(lk["img"]))
		if tex == null:
			HK.glyph(ci, o, str(lk["txt"]), int(lk["fs"]), Color(fg, fg.a * (0.25 if num != "" else 1.0)), -1 if fg.v > 0.5 else 0)
		elif num == "":
			ci.icon(tex, o + Vector2(0.0, r * 0.035), r * ICON_K * 1.03, Color(0.04, 0.055, 0.12, 0.3 * fg.a))      # 垫一层很轻的暗影，亮地面上也看得清
			ci.icon(tex, o, r * ICON_K, Color(fg, fg.a * (0.55 if cd > 0.0 else 1.0)))
		elif slot < 0:
			ci.icon(tex, o, r * ICON_K, Color(1, 1, 1, 0.3))
		else:
			# 技能图标本身就是数字：冷却时让到下沿的小胶囊里，中间只留秒数
			var kr := Rect2(o + Vector2(-0.34, 0.75) * r, Vector2(0.68, 0.46) * r)
			ci.fill(VK.rr(kr, kr.size.y * 0.5), Color(1, 1, 1, 0.6))
			ci.fill(VK.rr(kr.grow(-1.4), kr.size.y * 0.5 - 1.4), Color(0.078, 0.094, 0.15, 1.0))
			ci.icon(tex, kr.get_center(), r * 0.56)
		if num != "":
			HK.glyph(ci, o + Vector2(0.0, 1.0), num, int(r * 0.86), VK.LIME if slot >= 0 else VK.WHITE, maxi(int(r * 0.1), 4))
	# 次数（闪现 / 段数）：圈外一段一段的短弧，闪避在下沿、技能在上沿（下沿要留给小胶囊）
	for p: Array in lk["pips"]:
		var n := int(p[0])
		if n <= 0:
			continue
		var mid := PI * 0.5 if bool(lk["pips_dn"]) else -PI * 0.5
		var gap := 0.09
		var span := minf(0.46, 1.9 / float(n) - gap)
		var a0 := mid - (span * float(n) + gap * float(n - 1)) * 0.5
		var pr := r * 1.075 + (9.0 if not (lk["arcs"] as Array).is_empty() else 0.0)
		for k in n:
			var s0 := a0 + (span + gap) * float(k)
			ci.band(o, pr - 4.0, pr + 4.0, s0 - 0.02, s0 + span + 0.02, Color(HK.INK_EDGE, 0.7))
			ci.band(o, pr - 2.5, pr + 2.5, s0, s0 + span, p[2] as Color if k < int(p[1]) else Color(1, 1, 1, 0.2))


## 摇杆：四段弧的准星环；推着时环外一段亮蓝 + 一枚楔形指方向；钮上一枚蓝点（自己）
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


## 压在最上面的一层：第一次用的引导
func _draw_top() -> void:
	if blocked:
		return
	var ci := HK.Pen.new()
	if not _wheel_open():
		_draw_tip(ci)
	ci.flush(_top)


# ---------- 武器切换：点按 = 下一把；长按 = 切换盘（2026-12-28，画和滑在 vivid/pick_wheel.gd，可选项在 switch_opts.gd）----------

func _wpn_btn() -> Dictionary:
	for b: Dictionary in BUTTONS:
		if str(b["id"]) == "weapon":
			return b
	return {}


## 切换盘上这会儿有哪些可选项
func _wheel_opts() -> Array:
	return SwOpts.build({"player": player, "room": room_navigation,
			"room_fruit": room_fruit and _fruit_mode() > 0, "meter": room_meter, "others": _others})


func _wheel_show() -> void:
	if _wpn.is_empty() or bool(_wpn["open"]) or player == null:
		return
	_wpn["open"] = true
	_others = SwOpts.other_inherits(room_navigation or _ex_ground())
	wheel.open(_wheel_opts, Vector2(_size().x + WHEEL_OFF.x, WHEEL_OFF.y))
	_wheel_dim(0.22)


func _wheel_close() -> void:
	if not _wheel_open():
		return
	wheel.close()
	_wh = {}
	_wheel_dim(1.0)


## 挨着盘的那几颗先淡下去
func _wheel_dim(a: float) -> void:
	for i in BUTTONS.size():
		if str((BUTTONS[i] as Dictionary)["id"]) in WHEEL_DIM:
			(_views[i] as BtnView).modulate.a = a


func _wheel_at(pos: Vector2) -> Vector2:
	return pos - wheel.position


## 用这一项；收盘那一刻已经不能用了就不动，只说原因
func _wheel_use(id: String) -> void:
	wheel.refresh()
	if id == "" or not wheel.is_ok(id) or room_navigation and not room_combat:
		if id != "":
			wheel.say_why(id)
		return
	_wheel_close()
	SwOpts.run(player, id, room_navigation)


## 按着切换键的那根手指在滑
func _wpn_drag(pos: Vector2) -> void:
	if not bool(_wpn["open"]):
		if pos.distance_to(_wpn["o"] as Vector2) <= 26.0:
			return
		_wheel_show()      # 按下去就往外滑：不用等满 WHEEL_HOLD
		_wpn["last"] = _wpn["o"]
	if not _wheel_open():
		return
	if not bool(_wpn["moved"]) and pos.distance_to(_wpn["o"] as Vector2) > WHEEL_DRAG:
		_wpn["moved"] = true
	if bool(_wpn["moved"]):
		wheel.drag(pos - (_wpn["last"] as Vector2))
		_wpn["last"] = pos


## 松手：没出盘 = 切下一把；滑过 = 用正中那一项；没滑 = 盘留着
func _wpn_up() -> void:
	var w := _wpn
	_wpn = {}
	if player == null or not _hero():
		_wheel_close()
		return
	if bool(w["open"]):
		if _wheel_open() and bool(w["moved"]):
			var id := wheel.focus
			wheel.flick()
			_wheel_use(id)
			if wheel.live and not wheel.is_ok(wheel.focus):
				_wheel_close()
		return
	if room_navigation:
		# 手里那把由房间确认以后再换，这里只报想换哪把。
		var ids := player.weapons_open()
		if ids.size() > 1 and room_combat:
			_room_fire("weapon_" + str(ids[(ids.find(player.weapon) + 1) % ids.size()]), true)
		return
	player.next_weapon()


## 盘留着时在盘上滑
func _wh_drag(pos: Vector2, vel: Vector2) -> void:
	if not bool(_wh["moved"]) and pos.distance_to(_wh["o"] as Vector2) > WHEEL_DRAG:
		_wh["moved"] = true
	_wh["vel"] = vel
	if bool(_wh["moved"]):
		wheel.drag(pos - (_wh["last"] as Vector2))
		_wh["last"] = pos


## 在盘上松手：滑的 = 停到最近那一项；点的 = 用点中的那一项
func _wh_up() -> void:
	var w := _wh
	_wh = {}
	if not _wheel_open():
		return
	if bool(w["moved"]):
		wheel.flick(w["vel"])
		return
	var id := wheel.tap(_wheel_at(w["o"]))
	if id != "":
		_wheel_use(id)


## 2026-12-02 第一次用的引导（hud.gd 每帧写 tip_btn / tip_text）：那颗按钮外面一圈呼吸的亮蓝边 + 旁边一枚深色胶囊写怎么用。
## 按钮这会儿不在屏幕上就不画（hud 那边改用屏幕上方的横条）
var tip_btn := ""
var tip_text := ""


## 引导要圈的那颗按钮现在露着吗（hud 判断用纸条还是横条）
# 引导动画逐帧刷新时按钮定义固定。只记住刚查过的定义，每次仍即时判断解锁、场合与遮罩。
var _tip_def := {}


func _find_tip(id: String) -> Dictionary:
	for b: Dictionary in BUTTONS:
		if str(b["id"]) == id:
			return b
	return {}


func tip_visible(id: String) -> bool:
	if blocked or not visible:
		return false
	var want := str(TIP_ALIAS.get(id, id))
	if _ui_base or _tip_def.get("id", "") != want:
		_tip_def = _find_tip(want)
	return not _tip_def.is_empty() and _btn_on(_tip_def)


func _draw_tip(ci: HK.Pen) -> void:
	if tip_btn == "" or not tip_visible(tip_btn):
		return
	var b := _find_tip(str(TIP_ALIAS.get(tip_btn, tip_btn))) if _ui_base else _tip_def
	var c := _btn_pos(b)
	var r := _btn_r(b)
	var t := Time.get_ticks_msec() * 0.001
	var p := 0.5 + 0.5 * sin(t * 5.0)
	# 一圈呼吸的亮蓝边 + 一圈往外扩的（越扩越淡）
	ci.draw_arc(c, r + 8.0 + 4.0 * p, 0.0, TAU, 56, Color(VK.INK, 0.55), 9.0, true)
	ci.draw_arc(c, r + 8.0 + 4.0 * p, 0.0, TAU, 56, Color(VK.LIME, 0.75 + 0.25 * p), 5.0, true)
	var k := fmod(t * 0.9, 1.0)
	ci.draw_arc(c, r + 10.0 + 34.0 * k, 0.0, TAU, 56, Color(VK.LIME, 0.55 * (1.0 - k)), 3.0, true)
	if tip_text == "":
		return
	# 胶囊：放在按钮朝屏幕中间的那一边（右下角那簇放左边、右上角那颗放下边）；深色底 + 左边亮蓝条 + 白字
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
	ci.fill(VK.rr(Rect2(box.position + Vector2(h * 0.34, h * 0.28), Vector2(5.0, h * 0.44)), 2.5), VK.LIME)
	ci.text(f, tip_text, box.position.x + h * VK.SKEW + 26.0, box.get_center().y, fs, VK.WHITE)
