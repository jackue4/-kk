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
	{"id": "move", "text": "飞", "action": "fly", "off": Vector2(-80, 262), "r": 46.0, "mode": "all", "anchor": "tr"},
	{"id": "summon", "text": "阵", "action": "summon", "off": Vector2(-190, 262), "r": 40.0, "mode": "all", "anchor": "tr"},
	{"id": "rp", "text": "境-", "action": "realm_prev", "off": Vector2(-262, 58), "r": 36.0, "mode": "all", "anchor": "tr"},
	{"id": "rn", "text": "境+", "action": "realm_next", "off": Vector2(-172, 58), "r": 36.0, "mode": "all", "anchor": "tr"},
]
const MOVE_HOLD := 0.4     # 低境界：「飞」按住这么久 = 起飞（点按是跳）
## 2026-11-24 英雄档（搜打撤 PvP）：剑 / 诀 / 阵 / 罡 这四个按钮就是 E / Z / Q / R 四个技能键，字按英雄换（kit 的 touch_text：
## 御剑 剑 / 诀 / 阵 / 罡，苍鸿 瞬 / 回 / 月 / 刃，觉醒后 狱 / 域 / 天 / 归），腾空才露出来；阵 / 罡 挪到攻击键那一簇里（下面的位置）
const HERO_SLOT := {"shot": 0, "art": 1, "summon": 2, "ult": 3}
const HERO_POS := {"summon": [Vector2(-480, -130), 52.0], "ult": [Vector2(-395, -410), 52.0]}

var player: Player
var cam: CameraRig
var font: Font

## 正式关卡（搜打撤）：不摆满屏按钮。调试用的（阵、境±）收掉；空战的进阶按钮（波、聚、剑、三式剑诀）
## 只在腾空且附近有敌人时才浮出来，平时只有 摇杆 + 攻 / 御 / 闪 / 飞。
var compact := false
var _foe_near := false
var _foe_t := 0.0
var blocked := false    # 背包等面板打开时：不接管触摸（让面板上的按钮收到点击）
## 2026-11-23 灵田：农场里「攻」换成种植按钮，字由 farm_plots.gd 每帧写（整备 / 播种 / 收获；"" = 照常写「攻」）。按下发的还是 attack，农场那边接走
var attack_text := ""
## 农场这类不打架的地方：打架用的按钮（御 / 剑 / 诀 / 罡 / 阵）收起来
var peace := false
const PEACE_HIDE := ["guard", "shot", "art", "ult", "summon", "fruit", "weapon"]
var _pad: Control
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
const SKILL_STICK_R := 92.0    # 拖这么远（像素）= 打满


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
	_pad = Control.new()
	_pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pad.draw.connect(_draw_pad)
	add_child(_pad)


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
func _kit_btn(m: String, id: String) -> String:
	if not KIT_BTNS.has(id) or not _hero() or not player.kit.has_method(m):
		return ""
	return str(player.kit.call(m, id))


## 2026-12-03 灵阶批 A（离火火候）：传承 kit 给攻 / 御 / 闪 / 飞加一圈量条 —— btn_ring(id) 返回 [0~1, 颜色]，[] = 不画
func _kit_ring(id: String) -> Array:
	if not KIT_BTNS.has(id) or not _hero() or not player.kit.has_method("btn_ring"):
		return []
	var v: Variant = player.kit.call("btn_ring", id)
	return v as Array if v is Array and (v as Array).size() >= 2 else []


func _btn_r(b: Dictionary) -> float:
	if _hero() and HERO_POS.has(str(b["id"])):
		return float((HERO_POS[str(b["id"])] as Array)[1])
	return float(b["r"])


func _btn_on(b: Dictionary) -> bool:
	var air := player != null and player.st == Player.St.AIR
	if peace and PEACE_HIDE.has(str(b["id"])):
		return false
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


func _fire(action: String, pressed: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	ev.strength = 1.0 if pressed else 0.0
	Input.parse_input_event(ev)


func _busy() -> bool:
	return _stick_on or _look_on or _pinch_on or not _held.is_empty()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		if is_inside_tree() and _busy():
			_release_all()


func _input(e: InputEvent) -> void:
	if blocked or get_tree().paused:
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
		elif _sk_drag.has(d.index):
			_skill_drag(d.index, d.position)
		elif not _wpn.is_empty() and int(_wpn["idx"]) == d.index:
			_wpn_drag(d.position)
		elif _look_on and d.index == _look_idx:
			var dl := d.position - _look_last
			_look_last = d.position
			if _dbg:
				_dbg_rel = maxf(_dbg_rel, (d.relative - dl).length())
			if cam != null and dl.length() < _size().x * 0.35:     # 一步跨过小半个屏幕的不是手指在滑
				var p0 := cam.pitch
				cam.yaw -= dl.x * LOOK_SENS
				cam.pitch = clampf(cam.pitch - dl.y * LOOK_SENS, CameraRig.PITCH_MIN, CameraRig.PITCH_MAX)
				cam.touch_look(-dl.x * LOOK_SENS, cam.pitch - p0)     # 画面按真实时间摊开播放（camera_rig.gd 的 TOUCH_W），yaw / pitch 本身当帧到位
		get_viewport().set_input_as_handled()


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
			if str(b["id"]) == "weapon":
				# 「换」不当场发动作：松手时看按了多久（点按 = 下一把、长按 = 轮盘上挑的那把）
				_wpn = {"idx": idx, "t": 0.0, "o": pos, "open": false, "pick": ""}
				_acts[idx] = ""
				return
			var act: String = b["action"]
			if str(b["id"]) == "move" and player != null and player.st == Player.St.GROUND and not player.is_light_mode():
				act = "jump"      # 炼气 / 筑基在地面：点一下是跳，按住才起飞
				_move_t = 0.0
			elif str(b["id"]) == "move" and player != null and player.air.riding():
				act = "jump"      # 2026-11-27 觉醒驭龙：右上角这颗按住 = 龙往上升（字写「升」）
			var ka := _kit_btn("btn_act", str(b["id"]))
			if ka != "":
				act = ka      # 2026-12-02 凡阶 3C：传承 kit 换这一下发的动作（踏云 / 荡丝 / 冲浪：「飞」= 跳）
				_move_t = -1.0
			_acts[idx] = act
			if _hero() and HERO_SLOT.has(str(b["id"])) and player.kit.has_method("steer_input"):
				_sk_drag[idx] = {"slot": int(HERO_SLOT[str(b["id"])]), "o": pos, "v": Vector2.ZERO}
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
	if _held.has(idx):
		var i: int = _held[idx]
		_held.erase(idx)
		_down.erase(i)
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


## 这一槽的技能摇杆是哪根手指在拖（没有 → {}）
func _skill_drag_of(slot: int) -> Dictionary:
	for k: Variant in _sk_drag.keys():
		var e: Dictionary = _sk_drag[k]
		if int(e["slot"]) == slot:
			return e
	return {}


## 按住技能键时的技能摇杆（2026-11-27 化龙二期，像 MOBA 技能轮盘）：键外一圈半透明的轮盘 + 上方 ±75° 的可转扇面 +
## 火流现在朝哪（扇面上的亮针 + 小三角）+ 手指拖到哪（跟着手指的小圆钮）+ 键外圈 = 剩余火量（龙色，喷完前一直在缩）
func _draw_skill_stick(c: Vector2, r: float, slot: int, ss: Dictionary) -> void:
	var aw := bool(ss.get("aw", false))
	var col := Color(1.0, 0.62, 0.22) if aw else Color(0.36, 0.82, 1.0)
	if player.fruit != null and player.fruit.has_method("pal"):
		col = player.fruit.call("pal", "btn_aw" if aw else "btn", col)
	var R := r + 46.0
	_pad.draw_circle(c, R, Color(UiStyle.SURF, 0.28), true, -1.0, true)
	_pad.draw_arc(c, R, 0.0, TAU, 56, Color(UiStyle.LINE, 0.45), 2.0, true)
	# 扇面：屏幕上方 ±75°（拖到头 = 转到头）
	var span := deg_to_rad(75.0)
	var up := -PI * 0.5
	var fan := PackedVector2Array([c])
	for k in 17:
		var a := up - span + span * 2.0 * float(k) / 16.0
		fan.append(c + Vector2(cos(a), sin(a)) * (R - 4.0))
	_pad.draw_colored_polygon(fan, Color(col, 0.26))
	_pad.draw_arc(c, R - 2.0, up - span, up + span, 24, Color(col, 0.85), 5.0, true)
	# 火流现在的朝向（右正）
	var off := clampf(float(ss.get("off", 0.0)), -1.0, 1.0)
	var fa := up + off * span
	var fd := Vector2(cos(fa), sin(fa))
	_pad.draw_line(c + fd * (r + 6.0), c + fd * (R + 10.0), Color(col.lightened(0.45), 0.95), 5.0, true)
	var tip := c + fd * (R + 18.0)
	var sd := Vector2(-fd.y, fd.x)
	_pad.draw_colored_polygon(PackedVector2Array([tip, tip - fd * 14.0 + sd * 9.0, tip - fd * 14.0 - sd * 9.0]), Color(col.lightened(0.5), 0.95))
	# 手指：跟着拖的小圆钮（只用横向那一截，竖向压扁一点）
	var dr := _skill_drag_of(slot)
	if not dr.is_empty():
		var v: Vector2 = dr["v"]
		var kn := c + Vector2(clampf(v.x / SKILL_STICK_R, -1.0, 1.0) * (R - 18.0), clampf(v.y / SKILL_STICK_R, -1.0, 1.0) * 14.0 - (R - 18.0) * 0.25)
		_pad.draw_circle(kn, 17.0, Color(UiStyle.SURF, 0.9), true, -1.0, true)
		_pad.draw_arc(kn, 17.0, 0.0, TAU, 24, Color(col, 0.95), 3.0, true)
	# 火量：键外圈（剩多少画多少）
	var fu := clampf(float(ss.get("fuel", 1.0)), 0.0, 1.0)
	_pad.draw_arc(c, r + 9.0, 0.0, TAU, 40, Color(col.darkened(0.55), 0.5), 7.0, true)
	if fu > 0.0:
		_pad.draw_arc(c, r + 9.0, -PI * 0.5, -PI * 0.5 + TAU * fu, 40, Color(col.lightened(0.2), 0.98), 7.0, true)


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
	_move_t = -1.0
	_down.clear()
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
	_pad.queue_redraw()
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


## 一笔墨圆（assets/ui/enso.png）：圆心 c、压在半径 r 的圆边上；rot 让每个按钮的起笔位置不一样
func _ring(c: Vector2, r: float, col: Color, rot := 0.0) -> void:
	var enso := UiStyle.tex("enso")
	if enso == null:
		_pad.draw_arc(c, r, 0.0, TAU, 48, col, 3.0, true)
		return
	var er := r * 1.19
	_pad.draw_set_transform(c, rot, Vector2.ONE)
	_pad.draw_texture_rect(enso, Rect2(-er, -er, er * 2.0, er * 2.0), false, col)
	_pad.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 画法：每个按钮是一张圆纸片（半透的纸色）外面一笔墨圆、墨字；按下变朱砂底、纸色字。
func _draw_pad() -> void:
	if blocked:
		return
	var lc := Realm.line_color(player.realm) if player != null else Color(0.4, 0.7, 1.0)
	# 摇杆
	var vs := _size()
	var base := _stick_origin if _stick_on else Vector2(210.0, vs.y - 210.0)
	var paper := UiStyle.SURF          # 圆片的底：深色（原来是纸色）
	var line := UiStyle.LINE
	_pad.draw_circle(base, STICK_R * 0.97, Color(paper, 0.4), true, -1.0, true)
	_ring(base, STICK_R, Color(line, 0.72), 0.6)
	for i in 8:   # 八个方位的小刻度
		var a := TAU * float(i) / 8.0
		var d := Vector2(cos(a), sin(a))
		_pad.draw_line(base + d * (STICK_R - 20.0), base + d * (STICK_R - 11.0), Color(line, 0.45), 2.0, true)
	var knob := base + _stick_vec * STICK_R * 0.75
	_pad.draw_circle(knob, 44.0, Color(paper, 0.96 if _stick_on else 0.84), true, -1.0, true)
	_pad.draw_arc(knob, 44.0, 0.0, TAU, 40, Color(line, 0.9 if _stick_on else 0.6), 2.2, true)
	var air_duel := player != null and player.st == Player.St.AIR and player.air.engaged()
	var vanish_now := air_duel and player.air.vanish_cue()
	# 按钮
	for i in BUTTONS.size():
		var b: Dictionary = BUTTONS[i]
		if not _btn_on(b):
			continue
		var c := _btn_pos(b)
		var r: float = _btn_r(b)
		var st := _btn_state(str(b["id"]))
		var on := _down.has(i)
		var clash: bool = str(b["id"]) == "attack" and player != null and player.air.mash_prompt()    # 对波 / 拳劲对拼 / 被擒：连点
		# 可以接波：「剑」按钮变成闪烁的「对波」，预警窗口里外圈画剩余时间
		var accept: bool = str(b["id"]) == "shot" and player != null and player.air.can_accept_clash() and not _hero()
		if accept:
			r *= 1.25 + 0.08 * sin(Time.get_ticks_msec() * 0.03)
		var usable := st.y > 0.5
		var fill := Color(UiStyle.CINNABAR, 0.92) if on else Color(paper, 0.86 if usable else 0.5)
		var dark := on        # 底色是深的（朱砂）：字用纸色
		if clash:
			fill = Color(0.96, 0.76, 0.3, 0.8 + 0.18 * sin(Time.get_ticks_msec() * 0.03))
			dark = false
		if accept:
			fill = Color(UiStyle.CINNABAR.lightened(0.12), 0.8 + 0.18 * sin(Time.get_ticks_msec() * 0.04))
			dark = true
			var wk: float = player.air.warn_k()
			if wk > 0.0:
				_pad.draw_arc(c, r + 13.0, -PI * 0.5, -PI * 0.5 + TAU * wk, 40, Color(1.0, 0.86, 0.42, 0.95), 6.0, true)
		# 空战里按钮按场合换字、亮起来（逻辑都在 air_melee.gd，这里只是提示）：
		#   攻 → 「追」有被打飞的对手可以瞬身追击 · 「反」刚瞬身、可以反击
		#   御 → 「脱」挨打硬直中可以挣脱；按钮上方两个小点是罡气格数
		#   御 / 闪 → 对手的攻击马上到（现在按就是瞬身）时外圈亮一圈金光，字换成「瞬」
		var hint := ""
		var bid := str(b["id"])
		if air_duel and not clash and not accept:
			var pa := player.air
			var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.03)
			if bid == "attack":
				if pa.counter_ready():
					hint = "反"
				elif pa.otg_ready():
					hint = "踏"       # 对手被砸进地里了：俯冲补一脚
				elif pa.swat_cue():
					hint = "弹"       # 气弹马上到：这一下是抽回去
				elif pa.chase_ready():
					hint = "追"
				elif pa.throw_ready():
					hint = "擒"       # 摇杆后拉着、目标就在跟前：这一下是投技
				if hint != "":
					fill = Color(0.96, 0.76, 0.3, 0.72 + 0.24 * pulse)
					dark = false
			elif (bid == "shot" or bid == "art") and pa.counter_ready() and not _hero():
				# 刚瞬身到对手背后：按「剑」/「诀」= 贴脸一轮飞剑
				fill = Color(0.96, 0.76, 0.3, 0.72 + 0.24 * pulse)
				dark = false
			elif bid == "shot" and pa.otg_ready() and not _hero():
				# 对手趴在坑里：按「剑」= 往坑里灌一轮剑雨
				hint = "雨"
				fill = Color(0.96, 0.76, 0.3, 0.72 + 0.24 * pulse)
				dark = false
			elif bid == "guard":
				if pa.can_burst():
					hint = "脱"
					fill = Color(0.5, 0.85, 0.92, 0.72 + 0.24 * pulse)
					dark = false
				for k in int(pa.Moves.BURST_MAX):
					var pc := c + Vector2((float(k) - 0.5) * 22.0, -r - 20.0)
					_pad.draw_circle(pc, 7.5, line, true, -1.0, true)
					_pad.draw_circle(pc, 6.0, paper, true, -1.0, true)
					if pa.burst >= float(k + 1):
						_pad.draw_circle(pc, 4.4, Color(0.2, 0.62, 0.7), true, -1.0, true)
			if (bid == "guard" or bid == "dash") and hint == "" and vanish_now:
				hint = "瞬"
				_pad.draw_arc(c, r + 13.0, 0.0, TAU, 40, Color(1.0, 0.86, 0.42, 0.6 + 0.4 * pulse), 6.0, true)
			if bid == "dash" and hint == "" and pa.tech_ready():
				# 2026-11-23 真人对打：被打飞了，这会儿按「闪」就是受身脱身（字用「脱」：按钮字体是按用到的字裁的，不另加字）
				hint = "脱"
				fill = Color(0.5, 0.85, 0.92, 0.72 + 0.24 * pulse)
				dark = false
			if bid == "dash" and hint == "" and pa.state == pa.A.DASH:
				hint = "御"
		if bid == "dash" and _hero() and player.st == Player.St.AIR:
			# 2026-11-25 英雄档：闪现按次数算，按钮上方两个小点 = 还剩几次
			for k in int(Player.DASH_MAX):
				var dc := c + Vector2((float(k) - 0.5) * 22.0, -r - 20.0)
				_pad.draw_circle(dc, 7.5, line, true, -1.0, true)
				_pad.draw_circle(dc, 6.0, paper, true, -1.0, true)
				if player.dash_n >= float(k + 1):
					var weak := player.fruit != null and float(player.fruit.get("weak_t")) > 0.0      # 化龙后的虚弱：闪不了，小点变暗
					_pad.draw_circle(dc, 4.6, Color(0.45, 0.45, 0.48) if weak else Color(0.98, 0.95, 0.86), true, -1.0, true)
		if bid == "awk":
			# 2026-11-25 觉醒槽满了：金色的一颗，外面一圈呼吸的光
			var ap := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.012)
			fill = Color(0.98, 0.78, 0.3, 0.78 + 0.2 * ap)
			dark = false
			_pad.draw_arc(c, r + 11.0 + 4.0 * ap, 0.0, TAU, 40, Color(1.0, 0.86, 0.42, 0.55 + 0.4 * ap), 5.0, true)
		if bid == "fruit" and player.fruit != null and bool(player.fruit.get("active")):
			# 2026-11-26 化龙中：龙色底（觉醒中金赤），外圈 = 剩余时间（觉醒中停走）
			var fp := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008)
			var aw_on := player.air.awake_t > 0.0 and bool(player.fruit.call("any_awakened"))
			var dcol: Color = player.fruit.call("pal", "btn_aw" if aw_on else "btn", Color(0.3, 0.68, 0.95))      # 传承的配色（def.palette）
			# 2026-11-26 审查：底改成半透的深色（原来近乎不透明的浅蓝 / 橙底上白字看不清），龙色只上在外圈；外圈收到 r + 7（别贴着下面的觉醒条）
			fill = Color(dcol.darkened(0.62), 0.55 + 0.1 * fp)
			dark = true
			_pad.draw_arc(c, r + 7.0, 0.0, TAU, 40, Color(dcol.darkened(0.5), 0.45), 6.0, true)
			_pad.draw_arc(c, r + 7.0, -PI * 0.5, -PI * 0.5 + TAU * float(player.fruit.call("ratio")), 40, Color(dcol.lightened(0.35), 0.95), 6.0, true)
		_pad.draw_circle(c, r * 0.97, fill, true, -1.0, true)
		_ring(c, r, Color(line, 0.94 if usable else 0.4), float(i) * 1.7)
		var kring := _kit_ring(bid)
		if not kring.is_empty():
			var rf := clampf(float(kring[0]), 0.0, 1.0)
			var rcol: Color = kring[1]
			_pad.draw_arc(c, r + 9.0, 0.0, TAU, 40, Color(rcol.darkened(0.55), 0.5), 7.0, true)
			if rf > 0.0:
				_pad.draw_arc(c, r + 9.0, -PI * 0.5, -PI * 0.5 + TAU * rf, 40, Color(rcol.lightened(0.15), 0.98), 7.0, true)
		if _hero() and HERO_SLOT.has(bid) and player.kit != null and player.kit.has_method("_aw") and player.fruit != null \
				and bool(player.kit.call("_aw", int(HERO_SLOT[bid]))):
			# 2026-11-26 上古传承：觉醒中，这一槽是觉醒版（按槽觉醒）—— 外面一圈呼吸的传承觉醒色（化龙 = 金赤），没觉醒的槽不画
			var gp := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.01 + float(i))
			var gcol: Color = player.fruit.call("pal", "btn_aw", Color(1.0, 0.62, 0.22))
			_pad.draw_arc(c, r + 5.0 + 2.0 * gp, 0.0, TAU, 40, Color(gcol, 0.5 + 0.4 * gp), 4.0, true)
		var sk_ss: Dictionary = {}
		if _hero() and HERO_SLOT.has(bid) and player.kit.has_method("steer_state"):
			sk_ss = player.kit.call("steer_state", int(HERO_SLOT[bid]))
		if not sk_ss.is_empty():
			_draw_skill_stick(c, r, int(HERO_SLOT[bid]), sk_ss)      # 2026-11-27 化龙二期：按住喷火 = 技能摇杆 + 火量外圈（不画冷却）
		elif st.x > 0.0:
			_pad.draw_arc(c, r - 9.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(st.x, 0.0, 1.0), 40, Color(lc.darkened(0.25), 0.95), 6.0, true)
		if sk_ss.is_empty() and _hero() and HERO_SLOT.has(bid) and player.kit.has_method("skill_energy"):
			# 2026-11-30 化龙三期：能量制的技能（龙息）—— 没在喷、能量没满时键外圈画剩余能量（松手不进冷却；喷光了进冷却，外圈空着、冷却扫圈照画）
			var en := float(player.kit.call("skill_energy", int(HERO_SLOT[bid])))
			if en >= 0.0 and en < 0.995:
				var ecol := Color(0.36, 0.82, 1.0)
				if player.fruit != null and player.fruit.has_method("pal"):
					ecol = player.fruit.call("pal", "btn_aw" if bool(player.kit.call("_aw", int(HERO_SLOT[bid]))) else "btn", ecol)
				_pad.draw_arc(c, r + 9.0, 0.0, TAU, 40, Color(ecol.darkened(0.55), 0.5), 7.0, true)
				if en > 0.0:
					_pad.draw_arc(c, r + 9.0, -PI * 0.5, -PI * 0.5 + TAU * en, 40, Color(ecol.lightened(0.2), 0.98), 7.0, true)
		if _hero() and HERO_SLOT.has(bid) and player.kit != null and player.kit.has_method("skill_charges"):
			# 2026-12-01 佛掌第三版：段数制的技能（佛光掌三段 / 伏魔印五段）—— 键的上沿一排小圆点，亮的是还能放几段
			var chg: Vector2i = player.kit.call("skill_charges", int(HERO_SLOT[bid]))
			if chg.y > 1:
				var ccol := Color(1.0, 0.8, 0.45)
				if player.fruit != null and player.fruit.has_method("pal"):
					ccol = player.fruit.call("pal", "btn_aw" if bool(player.kit.call("_aw", int(HERO_SLOT[bid]))) else "btn", ccol)
				for k in chg.y:
					var ang := -PI * 0.5 + (float(k) - float(chg.y - 1) * 0.5) * 0.2
					var dp := c + Vector2(cos(ang), sin(ang)) * (r + 10.0)
					_pad.draw_circle(dp, 5.0, Color(0.08, 0.06, 0.04, 0.7), true, -1.0, true)
					if k < chg.x:
						_pad.draw_circle(dp, 3.6, Color(ccol.lightened(0.35), 0.98), true, -1.0, true)
		if font != null:
			var txt: String = "连点" if clash else ("对波" if accept else str(b["text"]))
			if hint != "":
				txt = hint
			if str(b["id"]) == "attack" and attack_text != "":
				txt = attack_text
			if str(b["id"]) == "move" and player != null:
				# 地面：低境界是「跳」，结丹起是「飞」；空战里是转光遁的「遁」；光遁飞行中是「落」
				if player.st == Player.St.GROUND:
					txt = "飞" if player.is_light_mode() or not player.is_on_floor() else "跳"      # 低境界跳起来后再点一下 = 起飞
				elif player.st == Player.St.AIR:
					txt = "遁"
				else:
					txt = "落"
			if str(b["id"]) == "guard" and player != null and player.st == Player.St.AIR and player.air.state == player.air.A.GATHER:
				txt = "聚"
			if player != null and player.air.riding():
				# 2026-11-27 觉醒驭龙：右上角「升」（按住往上）、御 =「降」（按住往下）、闪 =「疾」（按住疾游）
				match str(b["id"]):
					"move":
						txt = "升"
					"guard":
						txt = "降"
					"dash":
						txt = "疾"
			if str(b["id"]) == "summon" and player != null and player.mp_busy:
				txt = "收"      # 飞剑阵开着：再点一下收起
			var kbt := _kit_btn("btn_text", str(b["id"]))
			if kbt != "":
				txt = kbt      # 2026-12-02 凡阶 3C：传承 kit 换攻 / 御 / 闪 / 飞的字（踏 / 丝 / 跃 / 拔 / 回 / 旋 / 影）
			if _hero() and HERO_SLOT.has(str(b["id"])) and hint == "" and not accept:
				txt = str(player.kit.call("touch_text", int(HERO_SLOT[str(b["id"])])))
			if str(b["id"]) == "attack" and player != null and player.fajue_mode() and player.fajue != null and hint == "" and not clash and attack_text == "":
				txt = str(player.fajue.call("next_glyph"))      # 2026-12-03 拿着法诀：「攻」上写下一道是什么（剑 / 冰）；诀链空着写「诀」
				if txt == "":
					txt = "诀"
			if str(b["id"]) == "weapon" and player != null:
				txt = str(HeroDefs.weapon(player.weapon).get("glyph", "换"))      # 手里那把；底下另写一枚小「换」
			if str(b["id"]) == "fruit" and player != null and player.fruit != null:
				txt = str(player.fruit.call("glyph"))      # 2026-11-26 晚 上古传承：本命那枚的字（化龙 =「龙」）
			if str(b["id"]) == "fruit" and player != null and player.fruit != null and bool(player.fruit.get("active")):
				txt = str(int(ceilf(float(player.fruit.get("fruit_t")))))      # 化龙中：剩几秒
			var fs := int(r * (0.7 if txt.length() <= 1 else 0.46))
			if str(b["id"]) == "fruit" and player != null and player.fruit != null and bool(player.fruit.get("active")):
				fs = int(r * 0.62)      # 化龙剩余秒数：两位数也写大
			var bf := UiStyle.brush()   # 按钮上的字用行楷
			var tc := UiStyle.PAPER if dark else UiStyle.TEXT_INK
			# 2026-11-26 上古传承：熟练没到的技能键 = 压暗的圆片上一把锁 + 「LvN」（字不写：按了也放不出来）
			var lock_lv := 0
			if _hero() and HERO_SLOT.has(bid) and player.kit != null and player.kit.has_method("slot_locked") \
					and bool(player.kit.call("slot_locked", int(HERO_SLOT[bid]))):
				lock_lv = int(player.kit.call("unlock_lv", int(HERO_SLOT[bid])))
			if lock_lv > 0:
				_lock_glyph(c, r, lock_lv, tc)
				continue
			if bid == "fruit" and player.fruit != null and int(player.fruit.call("btn_mode")) == 2:
				var fl := str(player.fruit.call("lv_block"))
				_lock_glyph(c, r, 0, tc, fl.get_slice("·", 1).strip_edges().left(2) if fl.contains("·") else "")
				continue
			var ts := bf.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			_pad.draw_string(bf, c + Vector2(-ts.x * 0.5, ts.y * 0.3), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
					Color(tc, 0.98 if usable else 0.45))
			if bid == "weapon":
				_draw_wpn_tag(c, r, tc, usable)
			# §十四（本命传承）：化龙不花份数——果键只写本命那枚的字 + 冷却扫过的暗扇（_btn_state 的 cd_ratio），不再画份数角标
	_draw_wheel()
	_draw_tip()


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
	if not bool(w["open"]):
		player.next_weapon()
	elif str(w["pick"]) != "":
		player.set_weapon(str(w["pick"]))


## 「换」底下一枚小字「换」（主字是手里那把）
func _draw_wpn_tag(c: Vector2, r: float, tc: Color, usable: bool) -> void:
	var tp := c + Vector2(0.0, r * 0.82)
	_pad.draw_circle(tp, 15.0, Color(UiStyle.SURF, 0.95), true, -1.0, true)
	_pad.draw_arc(tp, 15.0, 0.0, TAU, 24, Color(UiStyle.LINE, 0.9), 1.6, true)
	var bf := UiStyle.brush()
	var ts := bf.get_string_size("换", HORIZONTAL_ALIGNMENT_LEFT, -1, 18)
	_pad.draw_string(bf, tp + Vector2(-ts.x * 0.5, ts.y * 0.3), "换", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(tc, 0.95 if usable else 0.45))


## 长按「换」出来的小轮盘：三枚圆片（拳 / 剑 / 诀），手里那把描金边、指着的那把放大填朱砂，没开放的压暗带锁
func _draw_wheel() -> void:
	if _wpn.is_empty() or not bool(_wpn["open"]) or player == null:
		return
	var b := _wpn_btn()
	if b.is_empty() or not _btn_on(b):
		return
	var c := _btn_pos(b)
	var bf := UiStyle.brush()
	var ids: Array = HeroDefs.weapon_ids()
	var lc := Realm.line_color(player.realm)
	var blocked_why := player.swap_block()
	for k in ids.size():
		var id := str(ids[k])
		var p := _wheel_pos(c, k)
		var open := player.weapon_open(id)
		var cur := id == player.weapon
		var hot := id == str(_wpn["pick"]) and open and blocked_why == ""
		var rr := 50.0 if hot else 42.0
		_pad.draw_line(c, p, Color(UiStyle.LINE, 0.25), 2.0, true)
		_pad.draw_circle(p, rr, Color(UiStyle.CINNABAR, 0.92) if hot else Color(UiStyle.SURF, 0.9 if open else 0.55), true, -1.0, true)
		_pad.draw_arc(p, rr, 0.0, TAU, 40, Color(1.0, 0.84, 0.42, 0.95) if cur else Color(UiStyle.LINE, 0.8 if open else 0.35), 4.0 if cur else 2.0, true)
		var tc := UiStyle.PAPER if hot else UiStyle.TEXT_INK
		if not open:
			var e := Unl.entry(str(HeroDefs.weapon(id).get("unl", "")))
			_lock_glyph(p, rr, int(e.get("lv", 0)), tc)
			continue
		var g := str(HeroDefs.weapon(id).get("glyph", "?"))
		var fs := int(rr * 0.78)
		var ts := bf.get_string_size(g, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		_pad.draw_string(bf, p + Vector2(-ts.x * 0.5, ts.y * 0.3), g, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(tc, 0.98))
	if blocked_why != "" and blocked_why.length() > 4 and font != null:
		# 传承 / 觉醒之中换不了：轮盘上方一行小字说为什么
		var ts2 := font.get_string_size(blocked_why, HORIZONTAL_ALIGNMENT_LEFT, -1, 22)
		var tp := _wheel_pos(c, 2) + Vector2(-ts2.x * 0.5, -64.0)
		_pad.draw_string(font, tp, blocked_why, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(lc.lightened(0.4), 0.95))


## 2026-12-02 第一次用的引导（hud.gd 每帧写 tip_btn / tip_text）：那颗按钮外面一圈呼吸的金光 + 旁边一张小纸条写怎么用。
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


func _draw_tip() -> void:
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
	var gold := Color(1.0, 0.84, 0.4)
	# 一圈呼吸的金光（外扩的那圈越扩越淡）
	_pad.draw_arc(c, r + 8.0 + 4.0 * p, 0.0, TAU, 48, Color(gold, 0.75 + 0.25 * p), 5.0, true)
	var k := fmod(t * 0.9, 1.0)
	_pad.draw_arc(c, r + 10.0 + 34.0 * k, 0.0, TAU, 48, Color(gold, 0.55 * (1.0 - k)), 3.0, true)
	if tip_text == "":
		return
	# 纸条：放在按钮朝屏幕中间的那一边（右下角那簇放左边、右上角那颗放下边）
	var f := UiStyle.kai()
	var fs := 26
	var ts := f.get_string_size(tip_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var pad := Vector2(18.0, 12.0)
	var box := Rect2(Vector2.ZERO, ts + pad * 2.0)
	var vs := _size()
	if c.y < vs.y * 0.4:
		box.position = Vector2(c.x - box.size.x + r * 0.6, c.y + r + 22.0)
	else:
		box.position = Vector2(c.x - r - 26.0 - box.size.x, c.y - box.size.y * 0.5)
	box.position.x = clampf(box.position.x, 12.0, vs.x - box.size.x - 12.0)
	box.position.y = clampf(box.position.y, 12.0, vs.y - box.size.y - 12.0)
	box.position.y += -4.0 * p
	_pad.draw_rect(box, Color(UiStyle.SURF, 0.94), true)
	_pad.draw_rect(box, Color(gold, 0.9), false, 2.0)
	_pad.draw_string(f, box.position + Vector2(pad.x, pad.y + f.get_ascent(fs)), tip_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UiStyle.TEXT, 1.0))


## 锁着的技能键：一把小锁（锁身圆角块 + 锁梁弧 + 锁孔）压在圆心偏上，下面一行「LvN」（数字和字母，随包字体都有）
func _lock_glyph(c: Vector2, r: float, lv: int, tc: Color, label := "") -> void:
	var col := Color(tc, 0.62)
	var w := r * 0.5
	var h := r * 0.38
	var top := c + Vector2(0.0, -r * 0.2)
	_pad.draw_arc(top + Vector2(0.0, -h * 0.05), w * 0.3, PI, TAU, 18, col, maxf(r * 0.075, 3.0), true)
	var body := Rect2(top + Vector2(-w * 0.5, -h * 0.05), Vector2(w, h))
	_pad.draw_rect(body, col, true)
	_pad.draw_circle(body.get_center() + Vector2(0.0, -h * 0.08), r * 0.055, Color(UiStyle.SURF, 0.9), true, -1.0, true)
	_pad.draw_rect(Rect2(body.get_center() + Vector2(-r * 0.018, -h * 0.05), Vector2(r * 0.036, h * 0.28)), Color(UiStyle.SURF, 0.9), true)
	var lf := UiStyle.kai()
	var t := label if label != "" else "Lv%d" % lv      # 2026-12-02：锁着的果键写境界（化神 / 元婴）
	var fs := int(r * 0.34)
	var ts := lf.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	_pad.draw_string(lf, c + Vector2(-ts.x * 0.5, r * 0.56), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(tc, 0.82))
