extends CanvasLayer
## Boss HUD（剑冢空战，见 boss_arena.gd）：
## · 登场题名：只在本局第一次踏进剑冢开战、魔啸那一刻出现一次，不常驻；
## · 顶部居中：Boss 血条 + 70% / 35% 两道阶段刻度，转阶段时中上方砸出新阶段名；
## · 底部居中：玩家「护体」条（中弹闪一下）和一行操作提示；
## · 胜负：屏幕中央一行大字「厉沧溟 伏诛」/「护体崩散」。
## 2026-12-08「晴空漫画」全游戏界面换风格（_tasks/vivid/STYLE.md，局内 = 暗）：
##   · 登场题名 2026-12-17 起是屏幕正中的立体大字（vivid/boss_title.gd，负责人给的参考图）；
##   · 阶段名 / 胜负大字换成 hud_kit_raid_nodes 的色带大字（墨色斜带擦进来、字一个个砸下来、实色硬投影），
##     原来的行楷竖排题字（RealmBanner）不用了；不再有横贯全屏的压暗条；
##   · 字：得意黑（标题 / 数字）+ 粗黑体（提示）。
## 2026-12-17 负责人参考图：Boss 血条 / 护体条换成 slim_bar（胶囊、深色细描边，和 boss_kit、底部状态条同款）：
##   名字居中写在条上方（护体时后面跟淡蓝「· 护体」），条红 → 橙、两道竖刻度 = 阶段血线，下面缩进一根白色细条 = 本阶段还剩多少；
##   护体条：蓝 → 粉细条，数字压在条正中，左边一个「护体」小字。
## 时间按真实时间走（慢动作里照常写字）。故意不写 class_name：用 preload 引用。

const Boss := preload("res://scripts/boss_demon.gd")
const UiStyle := preload("res://scripts/ink_style.gd")      # 2026-11-24 界面重做：墨玉样式（接口同 ui_style.gd）
const VK := preload("res://scripts/vivid/vk.gd")
const HK := preload("res://scripts/vivid/hud_kit_raid.gd")
const HKN := preload("res://scripts/vivid/hud_kit_raid_nodes.gd")
const SlimBar := preload("res://scripts/vivid/slim_bar.gd")
const BossTitle := preload("res://scripts/vivid/boss_title.gd")
const INK := Color(0.03, 0.02, 0.03)

## 登场题名本次运行里写过没有（静态：剑冢重建 / 再次进场都不再写）
static var name_shown := false

var font: Font
var arena                    # boss_arena.gd
var main_hud: Hud

var _c: Control              # 名签 / 刻度 / 提示（压在两条血条上面画）
var _bar: Control            # Boss 血条（slim_bar）
var _bar2: Control           # 本阶段还剩多少（白色细条）
var _pbar: Control           # 护体条（slim_bar）
var _banner: Control         # 登场题名（vivid/boss_title.gd；boss-test 读 .visible）
var _phase_fx: Control       # 阶段名（HKN.BandTitle）
var _res_fx: Control         # 胜负大字（HKN.BandTitle）
var _on := false
var _alpha := 0.0
var _roared := false         # 本场魔啸过了：血条开始灌满
var _fill := 0.0
var _hit_t := 0.0
var _result_t := -1.0
var _won := false
var _sig := ""


func _ready() -> void:
	layer = 11
	# 两条血条先加、画字的 _c 后加：刻度 / 名签压在条上面
	_bar = SlimBar.new()
	_bar.set("col", Color("e8323c"))
	_bar.set("col2", Color("ff8f2e"))
	_bar.set("tips", false)
	_bar.set("lag_col", Color(1.0, 0.93, 0.86, 0.9))
	var nt: Array[float] = []
	for t: float in Boss.PHASE_AT:
		nt.append(t)
	_bar.set("notches", nt)
	_bar.visible = false
	add_child(_bar)
	_bar2 = SlimBar.new()
	_bar2.set("col", Color(0.93, 0.94, 0.96))
	_bar2.set("tips", false)
	_bar2.set("gloss", false)
	_bar2.set("edge_tick", false)
	_bar2.visible = false
	add_child(_bar2)
	_pbar = SlimBar.new()
	_pbar.set("col", VK.BLUE)
	_pbar.visible = false
	add_child(_pbar)
	_c = Control.new()
	_c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_c.draw.connect(_draw)
	add_child(_c)
	_c.visible = false
	_banner = BossTitle.new()
	_banner.set("hold", 2.4)       # boss-test 在魔啸后约 2.9 秒查它还在不在
	add_child(_banner)
	_phase_fx = HKN.BandTitle.new()
	_phase_fx.set("y_frac", 0.27)
	_phase_fx.set("fs_base", 54.0)
	_phase_fx.set("hold", 1.4)
	_phase_fx.set("eng", "PHASE")
	add_child(_phase_fx)
	_res_fx = HKN.BandTitle.new()
	_res_fx.set("y_frac", 0.42)
	_res_fx.set("fs_base", 76.0)
	_res_fx.set("hold", 3.0)
	add_child(_res_fx)


func show_boss() -> void:
	_on = true
	_roared = false
	_fill = 0.0
	_result_t = -1.0
	_c.visible = true
	if not name_shown:
		_banner.call("prepare", Boss.NAME)
	_bar.call("snap", 0.0)
	_pbar.call("snap", 1.0)


func hide_boss() -> void:
	_on = false


## 魔啸：血条开始灌满；本次运行第一次开战时题名（转阶段的魔啸、之后再进场都不再写）
func reveal_name() -> void:
	if _roared:
		return
	_roared = true
	if name_shown:
		return
	name_shown = true
	_banner.call("show_realm", Boss.NAME, _col(), "%s · %s" % [Boss.TITLE, Boss.RANK])


func phase_flash() -> void:
	var b: Boss = arena.boss
	_phase_fx.call("play", b.phase_title(), _col(), "", "")


func player_hit() -> void:
	_hit_t = 1.0


func show_result(won: bool) -> void:
	_won = won
	_result_t = 0.0
	if won:
		_res_fx.call("play", "%s　伏诛" % Boss.NAME, VK.YELLOW, "超限者 · 血河剑魔　已斩", "胜")
	else:
		_res_fx.call("play", "护体崩散", VK.PINK, "退出剑冢 · 回入口重整再来", "")
		_on = false


func _process(delta: float) -> void:
	var dt := minf(delta / maxf(Engine.time_scale, 0.01), 0.05)
	_alpha = move_toward(_alpha, 1.0 if _on else 0.0, dt * (2.5 if _on else 1.2))
	if _result_t >= 0.0:
		_result_t += dt
		if _result_t > 4.5:
			_result_t = -1.0
			if _won:
				_on = false
	_hit_t = maxf(_hit_t - dt * 3.0, 0.0)
	var b: Boss = arena.boss
	if b.state == Boss.S.INTRO or b.state == Boss.S.DORMANT:
		_fill = move_toward(_fill, 1.0 if _roared else 0.0, dt / 1.4)
	else:
		_fill = 1.0
	if main_hud != null:
		main_hud._speed.visible = not _on  # 底部速度读数会压在护体条上：开打时先藏起来
	var vis := _alpha > 0.001
	_c.visible = vis
	_bar.visible = vis
	_bar2.visible = vis
	_pbar.visible = vis
	if not vis:
		return
	var vs := _c.size
	var k := vs.y / 900.0
	# Boss 条：顶部居中；比原来往下挪一点（名签在条上面，别顶到右上角那排入口圆钮）
	var w := 660.0 * k
	var h := maxf(roundf(10.0 * k), 7.0)
	_bar.size = Vector2(w, h)
	_bar.position = Vector2(roundf((vs.x - w) * 0.5), roundf(136.0 * k))      # 剑冢在主城：右上角那排入口圆钮压到 ~110，条放在它下面
	_bar.modulate.a = _alpha
	_bar.call("set_value", b.hp_ratio() * _fill)
	_bar.set("pulse", 1.0 if b.hp_ratio() < 0.2 and _fill >= 1.0 else 0.0)
	# 本阶段还剩多少：在两道阶段血线之间按比例
	var hk: float = b.hp_ratio()
	var top := 1.0
	var lo := 0.0
	for t: float in Boss.PHASE_AT:
		if t >= hk and t < top:
			top = t
		if t < hk and t > lo:
			lo = t
	var w2 := roundf(w * 0.9)
	_bar2.size = Vector2(w2, maxf(roundf(5.0 * k), 4.0))
	_bar2.position = Vector2(roundf((vs.x - w2) * 0.5), _bar.position.y + h + roundf(9.0 * k))
	_bar2.modulate.a = _alpha
	_bar2.call("set_value", clampf((hk - lo) / maxf(top - lo, 0.001), 0.0, 1.0) * _fill, false)
	# 护体条：底部居中；血少了从蓝变粉
	var pr: float = arena.hp_ratio()
	var pw := 420.0 * k
	var ph := maxf(roundf(9.0 * k), 7.0)
	_pbar.size = Vector2(pw, ph)
	_pbar.position = Vector2(roundf((vs.x - pw) * 0.5), roundf(vs.y - 160.0 * k))
	_pbar.modulate.a = _alpha
	_pbar.set("col", VK.BLUE.lerp(VK.PINK, clampf(1.0 - pr * 1.6, 0.0, 1.0)))
	_pbar.call("set_value", pr)
	_pbar.set("text", "%d" % int(ceil(pr * 100.0)))
	# 名签 / 刻度只在字或透明度变了时重画（中弹闪的那一下也重画）
	var sig := "%s|%s|%.2f|%.2f|%d" % [b.phase_title(), b.state == Boss.S.SHIFT, _alpha, _hit_t, int(vs.x)]
	if sig != _sig:
		_sig = sig
		_c.queue_redraw()


func _col() -> Color:
	var b: Boss = arena.boss
	return (Boss.PAL[b.phase] as Array)[0]


func _draw() -> void:
	var vs := _c.size
	var k := vs.y / 900.0
	_draw_bar(vs, k)
	_draw_player(vs, k)


## 顶部 Boss 血条上面的名字（居中、白字墨描边；护体时跟一个淡蓝「· 护体」）
func _draw_bar(vs: Vector2, k: float) -> void:
	var a := _alpha
	if a <= 0.0:
		return
	var b: Boss = arena.boss
	var r := Rect2(_bar.position, _bar.size)
	var fs := maxi(int(27.0 * k), 19)
	var ny := r.position.y - float(fs) * 0.62 - 6.0 * k
	var guard := b.state == Boss.S.SHIFT
	var nm := Boss.NAME
	var nf := SlimBar.name_font()
	var tw := VK.text_w(nf, nm, fs)
	var gw := VK.text_w(VK.title(), "  · 护体", fs - 6) if guard else 0.0
	var x := vs.x * 0.5 - (tw + gw) * 0.5
	VK.text(_c, nf, nm, x, ny, fs, Color(1, 1, 1, a), 0, maxi(int(6.0 * k), 4), Color(VK.INK, a))
	if guard:
		VK.text(_c, VK.title(), "  · 护体", x + tw, ny, fs - 6, Color(0.6, 0.85, 1.0, a), 0, 4, Color(VK.INK, a))


## 底部护体条左边的「护体」深色签 + 条上方一行操作提示
func _draw_player(vs: Vector2, k: float) -> void:
	var a := _alpha
	if a <= 0.0:
		return
	var r := Rect2(_pbar.position, _pbar.size)
	var fs := maxi(int(19.0 * k), 16)
	var th := float(fs) + 12.0 * k
	var col := VK.BLUE.lerp(VK.PINK, clampf(1.0 - float(arena.hp_ratio()) * 1.6, 0.0, 1.0))
	VK.text(_c, VK.title(), "护体", r.position.x - 14.0 * k, r.get_center().y, fs, Color(col.lerp(Color.WHITE, 0.55 + _hit_t * 0.45), a), 2,
			maxi(int(5.0 * k), 3), Color(VK.INK, a))
	var tip := "镜头自动锁定 · 左键法术自动索敌 · Shift 闪现全程无敌可穿弹 · 往外飞出剑冢即脱战"
	# 提示写在护体条上方：条下面是主 HUD 的操作说明
	var hs := maxi(int(16.0 * k), 14)
	VK.text(_c, VK.body(), tip, vs.x * 0.5, r.position.y - 20.0 * k, hs, Color(1, 1, 1, 0.88 * a), 1, maxi(int(4.0 * k), 3), Color(HK.OUT, 0.85 * a))
