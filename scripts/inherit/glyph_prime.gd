extends Control
## 上古传承（fix 轮，2026-11-26）：主城里提前把传承页要用的字（按 字号 / 描边 分组）排一遍。
## 为什么：网页 / 手机用的是随包的毛笔字体，每个「字号 × 描边」第一次画到时现场光栅化——第一次开传承页、第一次换页时，
## 桌面上一下卡两三百毫秒，手机网页估计一秒上下（review_mobile_probe 的 hub / glyph 两档量的）。
## 怎么做：hud._inh_prime 在主城建好后挂一个这个；开机先等 DELAY 秒，之后每帧只排一小段（一组里最多 CHUNK 个字），
## 排完自己删掉。几乎透明、1×1、不挡点击。表在 glyph_table.gd（_tasks/inherit/ui_test.gd 的 glyphs 档倒出来、
## _tasks/inherit/make_glyph_table.py 生成）：只列界面真用到的 字号 / 描边 / 字，别多排（多排一种字号 = 多开一页字库贴图）。
## 只在用随包字体时排（桌面版用的是系统字体，表对不上，也不缺这点内存）。故意不写 class_name。
##
## PF-182（2026-12-22）起分三种用法（mode），都是 hud.gd 挂的，--pf182-baseline 走回上面那套：
##   boot   开机：黑幕盖着时算圆润粗体的大字（连击数、倒计时、怪名）、走一遍手机界面；揭幕后人在大厅里，每帧抽几毫秒排毛笔小字。
##   city   进涩谷的黑幕里把开机没轮到的怪名补齐，揭幕就停。
##   phone  回大厅清过字库（PF-104）以后，趁黑幕还没淡掉再走一遍手机界面。
##   表里 ≥ 48 号的毛笔字不排了：一个字的距离场在黑鲨网页上要 111 毫秒，一百七十多个字占掉开机十几秒，只有图鉴右侧那行名字用
##   （那行字改用位图字库，见 vk.gd 的 _pf10d_label2d）。圆润粗体一个字约 20 毫秒，挤在打到一半时算就是一顿，所以挪进黑幕。

# 共享参数解析结果，避免各入口在组合对照时选到不同路径。
const PerfFlags := preload("res://scripts/perf_flags.gd")
const FontCache := preload("res://scripts/pf104_font_cache.gd")
const Sfx := preload("res://scripts/sfx.gd")
const UiStyle := preload("res://scripts/ui_style.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const TABLE_PATH := "res://scripts/inherit/glyph_table.gd"
const DELAY := 2.5
const CHUNK := 24
const PHONE := "res://scripts/phone/ph_phone.gd"
const MOB_TABLE := "res://scripts/ex/ex_mobs.gd"
const BIG_MS := 12.0           # 黑幕里一帧最多算多久大字（至少一个）
const IDLE_MS := 3.0           # 大厅里一帧最多排多久小字
const SLICE := 4               # 小字一次画几个再看表
const COMBO := "0123456789连击"                  # 连击数、倒计时（标题字体）
const PLATE := "0123456789'\"敌对修士精英·"      # 名牌、倒计时（正文字体）
const ELITE := "精英·Lv.0123456789"              # 单机精英牌（标题字体），后面接怪名

## 传承页的壳开机时（hud._ready 里，本来就在载入）就先载好、一直拿着：第一次点开时现编要一百多毫秒（手机网页更久）
const SCRIPTS := ["res://scripts/inherit/inherit_ui.gd"]
static var _keep: Array = []

var mode := "boot"             # boot / city / phone，进树前给
var _old := false              # PF-182 对照：开机把整张表排完
var _main: Node
var _big: Array = []           # [距离场字体, 字]
var _big_i := 0
var _big_us := 0
var _upload := false           # 大字算完画一次，把字形贴图传上显卡
var _ph: Control
var _ph_n := 0                 # 手机界面走到第几帧（0 = 还没走）
var _clr: Dictionary = {}      # 进图时的清字库记录（hud.gd 给），换了一份 = 清完了
var _idle := 0.0

var _rows: Array = []          # [size, outline, text]
var _row := 0
var _pos := 0
var _wait := DELAY
var _font: Font
var _done_n := 0
var _t0 := 0
# 总开关与单项对照需共用PF-106 的取值。
var _pf106_base: bool = PerfFlags.baseline("PF-106")


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(1, 1)
	modulate = Color(1, 1, 1, 0.01)
	process_mode = Node.PROCESS_MODE_ALWAYS
	if _keep.is_empty():
		for p: String in SCRIPTS:
			if ResourceLoader.exists(p):
				_keep.append(load(p))
	# city / phone 只有 hud 按开机时的取值判过才会挂。调试面板中途切换不能让它们掉进旧路，在打到一半时把整张毛笔字表排一遍
	_old = mode == "boot" and PerfFlags.baseline("PF-182", OS.get_cmdline_user_args())
	if not _old:
		_setup()
		return
	if UiStyle.system_fonts() or not ResourceLoader.exists(TABLE_PATH):
		queue_free()
		return
	_font = UiStyle.kai()
	var tab: Variant = (load(TABLE_PATH) as GDScript).get_script_constant_map().get("TABLE")
	if tab is Array:
		_rows = tab
	if _rows.is_empty() or _font == null:
		queue_free()


func _process(dt: float) -> void:
	if not _old:
		_step(dt)
		return
	if _wait > 0.0:
		_wait -= dt
		if _wait <= 0.0:
			_t0 = Time.get_ticks_msec()
		return
	if _row >= _rows.size():
		if OS.get_cmdline_user_args().has("--inh-prime-log"):
			print("[inh-prime] 排完 %d 组 / %d 段，%.1f 秒" % [_rows.size(), _done_n, float(Time.get_ticks_msec() - _t0) * 0.001])
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	if not _old:
		_draw_step()
		return
	if _wait > 0.0 or _row >= _rows.size():
		return
	_seg(CHUNK)


## 表里往下画一段（最多 n 个字）
func _seg(n: int) -> void:
	var r: Array = _rows[_row]
	var fs := int(r[0])
	var ow := int(r[1])
	var txt := str(r[2])
	var seg := txt.substr(_pos, n)
	# PF-106（2026-12-11）：≥ VK.BIG_FS 号的字在页面上实际用的是 PF-10d 的 MSDF 孪生体（vk._pf10d_label2d），
	# 这里也排孪生体：MSDF 一套距离场管所有字号 / 描边，不再给 52 号等大字各排一套位图字库（--pf106-baseline 走旧路）。
	var f := _font
	if fs >= VK.BIG_FS and not _pf106_base:
		f = VK.msdf(_font)
	if ow > 0:
		draw_string_outline(f, Vector2(0, float(fs)), seg, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ow, Color(0, 0, 0, 1))
	else:
		draw_string(f, Vector2(0, float(fs)), seg, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 1))
	_done_n += 1
	_pos += n
	if _pos >= txt.length():
		_pos = 0
		_row += 1


## 都排完了没有（自检用）
func finished() -> bool:
	return _row >= _rows.size() and _big_i >= _big.size()


# ====================================================================
# PF-182：黑幕里算大字、走手机界面，空闲时排小字
# ====================================================================

func _setup() -> void:
	modulate.a = 0.004      # 再淡一点：渲染器整块跳过不画，字形在记录绘制命令时就已经排好
	var hud := get_parent()
	_main = hud.get_parent() if hud != null else null
	if mode == "phone":
		return
	if mode == "boot":
		_queue(VK.title(), COMBO)
		_queue(VK.body(), PLATE)
		if not UiStyle.system_fonts() and ResourceLoader.exists(TABLE_PATH):
			_font = UiStyle.kai()
			var tab: Variant = (load(TABLE_PATH) as GDScript).get_script_constant_map().get("TABLE")
			if tab is Array and _font != null:
				for r: Array in tab:
					if int(r[0]) < VK.BIG_FS:
						_rows.append(r)
	# 头顶名牌：联机用正文字体写怪名；单机只有精英 / 首领挂牌，标题字体写「精英·精英名  Lv.几」（raid_mob.gd）
	var room: bool = is_instance_valid(_main) and _main.has_method("room_sim") and bool(_main.call("room_sim"))
	if room:
		_queue(VK.body(), _mob_names(false))
	else:
		_queue(VK.title(), ELITE + _mob_names(true))


## 涩谷怪名里的字（怪物表是现成常驻的，直接读，改名不用两边改）
static func _mob_names(elite: bool) -> String:
	var out := ""
	if not ResourceLoader.exists(MOB_TABLE):
		return out
	var mobs: Variant = (load(MOB_TABLE) as GDScript).get_script_constant_map().get("MOBS")
	if mobs is Dictionary:
		for id: Variant in (mobs as Dictionary):
			var d: Dictionary = mobs[id]
			if str(d.get("map", "")) == "city":
				out += str(d.get("name", ""))
				if elite:
					out += str(d.get("elite_name", ""))
	return out


func _queue(src: Font, text: String) -> void:
	var f := VK.msdf(src)
	if f == src:      # 距离场关着（--pf10d-baseline）：大字走位图，不用提前算
		return
	var seen := {}
	for ch: String in text:
		if not seen.has(ch):
			seen[ch] = true
			_big.append([f, ch])


## 黑幕有多黑（0..1）；没有黑幕这回事（自检单独挂）时算 0
func _shade() -> float:
	var ui: Variant = _main.get("level_ui") if is_instance_valid(_main) else null
	if not is_instance_valid(ui):
		return 0.0
	var veil: Variant = (ui as Object).get("_fade")
	if not is_instance_valid(veil) or not (veil is ColorRect) or not (veil as ColorRect).is_visible_in_tree():
		return 0.0
	return (veil as ColorRect).color.a


func _step(dt: float) -> void:
	if _ph != null:
		_phone_step()
		return
	var shade := _shade()
	if mode == "phone":
		# 清完那一帧就走；半天没清（断线重连又回到关卡）就算了
		_idle += dt
		if not is_same(FontCache.last, _clr):
			if shade < 0.5 or not _phone_start():
				queue_free()
		elif _idle > 20.0:
			queue_free()
		return
	if shade >= 0.999:
		_idle = 0.0
		if mode == "boot" and _ph_n == 0 and _phone_start():
			return
		if _big_i < _big.size():
			_big_step()
		elif _upload:
			_upload = false
			queue_redraw()
		elif mode == "city":
			queue_free()
		return
	# 揭幕以后不再碰大字：一个字几十毫秒，没排到的留给进图那次黑幕
	if mode == "city":
		queue_free()
		return
	_upload = false
	var lv: Variant = _main.get("level") if is_instance_valid(_main) else null
	if is_instance_valid(lv):      # 进关卡了：小字只有大厅的传承页用，回城也会清掉
		_row = _rows.size()
	elif is_instance_valid(_main) and _main.get("_switching") == true:
		_idle = 0.0
		return
	_idle += dt
	if _idle < DELAY:
		return
	if _row >= _rows.size():
		if OS.get_cmdline_user_args().has("--inh-prime-log"):
			print("[inh-prime] 小字排完 %d 组 / %d 段" % [_rows.size(), _done_n])
		queue_free()
		return
	queue_redraw()


func _draw_step() -> void:
	if _upload:
		for i in _big.size():
			draw_char(_big[i][0] as Font, Vector2(0.0, float(VK.MSDF_SIZE)), str(_big[i][1]), VK.MSDF_SIZE)
		return
	if _idle < DELAY or mode != "boot":
		return
	var t0 := Time.get_ticks_usec()
	while _row < _rows.size():
		_seg(SLICE)
		if float(Time.get_ticks_usec() - t0) >= IDLE_MS * 1000.0:
			return


## 只算字形、不画：排一个字拿到字形号，让文字服务把距离场算出来。算过的立刻返回
func _big_step() -> void:
	var t0 := Time.get_ticks_usec()
	var ts := TextServerManager.get_primary_interface()
	while _big_i < _big.size():
		var line := TextLine.new()
		line.add_string(str(_big[_big_i][1]), _big[_big_i][0] as Font, VK.MSDF_SIZE)
		_big_i += 1
		for g: Dictionary in ts.shaped_text_get_glyphs(line.get_rid()):
			var rid: RID = g["font_rid"]
			if rid.is_valid() and ts.font_is_multichannel_signed_distance_field(rid) and int(g["index"]) > 0:
				ts.font_render_glyph(rid, Vector2i(VK.MSDF_SIZE, 0), int(g["index"]))
		if float(Time.get_ticks_usec() - t0) >= BIG_MS * 1000.0:
			break
	_big_us += Time.get_ticks_usec() - t0
	if _big_i >= _big.size():
		_upload = true
		queue_redraw()
		if OS.get_cmdline_user_args().has("--inh-prime-log"):
			print("[inh-prime] %s 大字 %d 个，%.0f 毫秒" % [mode, _big.size(), float(_big_us) * 0.001])


## 手机界面全是代码画的，第一次打开要现排一百多个字（二十来种字号）、现读头像。在黑幕底下真画一遍，字号跟着屏幕走，不用另抄一张表。
## 几乎透明、不挡点击，数据照 ph_ctl.info() 读，不碰手机的开关状态
func _phone_start() -> bool:
	_ph_n = 1
	var ctl: Node = _main.get_node_or_null("Phone") if is_instance_valid(_main) else null
	if ctl == null or is_instance_valid(ctl.get("phone")) or not ResourceLoader.exists(PHONE):
		return false
	_ph = (load(PHONE) as GDScript).new()
	_ph.set("ctl", ctl)
	_ph.set("touch", ctl.get("touch"))
	_ph.set("_t", 2.0)      # 进场动画放完的样子
	Sfx._last["ui_page_open"] = Time.get_ticks_msec() + 60000      # 这一遍不出声
	add_child(_ph)
	Sfx._last.erase("ui_page_open")
	_ph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return true


func _phone_step() -> void:
	_ph_n += 1
	if mode == "boot" and _ph_n == 3:      # 再走一遍里面的画质页
		_ph.set("_page_to", 1)
		_ph.set("_page", 1.0)
		_ph.set("_dirty", true)
	elif _ph_n >= (5 if mode == "boot" else 3):
		_ph.queue_free()
		_ph = null
		if mode == "phone":
			queue_free()
