extends CanvasLayer
## Boss HUD（剑冢空战，见 boss_arena.gd）：
## · 登场题名：只在本局第一次踏进剑冢开战、魔啸那一刻出现一次，不常驻；
## · 顶部居中：Boss 血条 + 70% / 35% 两道阶段刻度，转阶段时中上方砸出新阶段名；
## · 底部居中：玩家「护体」条（中弹闪一下）和一行操作提示；
## · 胜负：屏幕中央一行大字「厉沧溟 伏诛」/「护体崩散」。
## 2026-12-08「晴空漫画」全游戏界面换风格（_tasks/vivid/STYLE.md，局内 = 暗）：
##   · 登场题名 / 阶段名 / 胜负大字都换成 hud_kit_raid_nodes 的色带大字（墨色斜带擦进来、字一个个砸下来、实色硬投影），
##     原来的行楷竖排题字（RealmBanner）不用了；不再有横贯全屏的压暗条；
##   · Boss 血条、护体条换成 vk_bar.gd（斜切、粗墨边、白色掉血残影、黄绿前沿、分格）；名字写在黑底斜签上，
##     阶段 / 境界是两枚小签，阶段刻度是两道黄绿斜杠；
##   · 字：得意黑（标题 / 数字）+ 粗黑体（提示）。
## 时间按真实时间走（慢动作里照常写字）。故意不写 class_name：用 preload 引用。

const Boss := preload("res://scripts/boss_demon.gd")
const UiStyle := preload("res://scripts/ink_style.gd")      # 2026-11-24 界面重做：墨玉样式（接口同 ui_style.gd）
const VK := preload("res://scripts/vivid/vk.gd")
const HK := preload("res://scripts/vivid/hud_kit_raid.gd")
const HKN := preload("res://scripts/vivid/hud_kit_raid_nodes.gd")
const VKBar := preload("res://scripts/vivid/vk_bar.gd")
const INK := Color(0.03, 0.02, 0.03)

## 登场题名本次运行里写过没有（静态：剑冢重建 / 再次进场都不再写）
static var name_shown := false

var font: Font
var arena                    # boss_arena.gd
var main_hud: Hud

var _c: Control              # 名签 / 刻度 / 提示（压在两条血条上面画）
var _bar: Control            # Boss 血条（vk_bar）
var _pbar: Control           # 护体条（vk_bar）
var _banner: Control         # 登场题名（HKN.AreaTitle；boss-test 读 .visible）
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
	_bar = VKBar.new()
	_bar.set("col", VK.PINK)
	_bar.set("segs", 10)
	_bar.visible = false
	add_child(_bar)
	_pbar = VKBar.new()
	_pbar.set("col", VK.BLUE)
	_pbar.set("segs", 8)
	_pbar.visible = false
	add_child(_pbar)
	_c = Control.new()
	_c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_c.draw.connect(_draw)
	add_child(_c)
	_c.visible = false
	_banner = HKN.AreaTitle.new()
	_banner.set("eng", "BOSS // SWORD TOMB")
	_banner.set("y_frac", 0.34)
	_banner.set("hold", 3.2)       # boss-test 在魔啸后约 2.9 秒查它还在不在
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
	_banner.call("show_realm", Boss.NAME, _col(), Boss.TITLE, Boss.RANK)


func phase_flash() -> void:
	var b: Boss = arena.boss
	_phase_fx.call("play", b.phase_title(), _col(), "", "")


func player_hit() -> void:
	_hit_t = 1.0


func show_result(won: bool) -> void:
	_won = won
	_result_t = 0.0
	if won:
		_res_fx.call("play", "%s　伏诛" % Boss.NAME, VK.YELLOW, "元婴初期 · 血河剑魔　已斩", "胜")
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
	_pbar.visible = vis
	if not vis:
		return
	var vs := _c.size
	var k := vs.y / 900.0
	# Boss 条：顶部居中；比原来往下挪一点（名签在条上面，别顶到右上角那排入口圆钮）
	var w := 640.0 * k
	var h := maxf(22.0 * k, 16.0)
	_bar.size = Vector2(w, h)
	_bar.position = Vector2(roundf((vs.x - w) * 0.5), roundf(132.0 * k))
	_bar.modulate.a = _alpha
	_bar.call("set_value", b.hp_ratio() * _fill)
	_bar.set("text_r", "%d%%" % int(ceil(b.hp_ratio() * 100.0)))
	_bar.set("pulse", 1.0 if b.hp_ratio() < 0.2 and _fill >= 1.0 else 0.0)
	# 护体条：底部居中；血少了从蓝变粉
	var pr: float = arena.hp_ratio()
	var pw := 420.0 * k
	var ph := maxf(18.0 * k, 14.0)
	_pbar.size = Vector2(pw, ph)
	_pbar.position = Vector2(roundf((vs.x - pw) * 0.5), roundf(vs.y - 160.0 * k))
	_pbar.modulate.a = _alpha
	_pbar.set("col", VK.BLUE.lerp(VK.PINK, clampf(1.0 - pr * 1.6, 0.0, 1.0)))
	_pbar.call("set_value", pr)
	_pbar.set("text_r", "%d" % int(ceil(pr * 100.0)))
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


## 顶部 Boss 血条上面的名签：黑底斜签「厉沧溟」+ 阶段小签（阶段色）+ 境界小签（粉）；条上两道黄绿阶段刻度
func _draw_bar(vs: Vector2, k: float) -> void:
	var a := _alpha
	if a <= 0.0:
		return
	var b: Boss = arena.boss
	var r := Rect2(_bar.position, _bar.size)
	var fs := maxi(int(24.0 * k), 18)
	var th := float(fs) + 14.0 * k
	var x := r.position.x + 6.0 * k
	var y := r.position.y - th - 8.0 * k
	x += HK.name_tag(_c, Vector2(x, y), Boss.NAME, fs, th, VK.INK, VK.WHITE, a) + 8.0 * k
	var cfs := maxi(int(17.0 * k), 14)
	var ch := float(cfs) + 10.0 * k
	var cy := y + (th - ch) * 0.5
	var ptxt: String = b.phase_title() + ("　护体" if b.state == Boss.S.SHIFT else "")
	x += HK.chip(_c, Vector2(x, cy), ptxt, HK.vivid(_col()), cfs, ch, a) + 6.0 * k
	HK.chip(_c, Vector2(x, cy), str(Boss.RANK), VK.PINK, cfs, ch, a)
	# 阶段刻度：黄绿斜杠 + 墨边，探出条的上下沿
	for t: float in Boss.PHASE_AT:
		var tx := r.position.x + r.size.x * t
		var tr := Rect2(Vector2(tx - 3.0 * k, r.position.y - 5.0 * k), Vector2(6.0 * k, r.size.y + 10.0 * k))
		var pts := VK.para(tr, 0.3)
		VK.fill(_c, pts, Color(VK.LIME, a))
		VK.outline(_c, pts, Color(VK.INK, a), maxf(1.5 * k, 1.0))


## 底部护体条左边的「护体」深色签 + 条上方一行操作提示
func _draw_player(vs: Vector2, k: float) -> void:
	var a := _alpha
	if a <= 0.0:
		return
	var r := Rect2(_pbar.position, _pbar.size)
	var fs := maxi(int(19.0 * k), 16)
	var th := float(fs) + 12.0 * k
	var tag := "护体"
	var tw := HK.chip_w(tag, fs, th)
	var col := VK.BLUE.lerp(VK.PINK, clampf(1.0 - float(arena.hp_ratio()) * 1.6, 0.0, 1.0))
	HK.chip(_c, Vector2(r.position.x - tw - 10.0 * k, r.get_center().y - th * 0.5), tag, col.lerp(Color.WHITE, _hit_t * 0.6), fs, th, a)
	var tip := "镜头自动锁定 · 左键法术自动索敌 · Shift 闪现全程无敌可穿弹 · 往外飞出剑冢即脱战"
	# 提示写在护体条上方：条下面是主 HUD 的操作说明
	var hs := maxi(int(16.0 * k), 14)
	VK.text(_c, VK.body(), tip, vs.x * 0.5, r.position.y - 20.0 * k, hs, Color(1, 1, 1, 0.88 * a), 1, maxi(int(4.0 * k), 3), Color(HK.OUT, 0.85 * a))
