extends CanvasLayer
## 破境定阶（2026-12-03）：渡劫成功后，场景虚化，屏幕正中一条竖着的「境界转轮」飞快地转过所有等级、越来越慢，最后停在新等级上。
## 用户原话：「突破成功后，游戏场景虚化，屏幕出现一个抽奖动画（类似cs的开箱，要有吊人胃口的抽卡效果，模拟那种要越级突破，
## 但是又没抽到的效果，跟抽卡那个效果类似）上下快速转动所有的等级，然后停留在玩家突破的新等级（用富文本表现），
## 突破这里，有非常小的概率越级突破1级，出现越级突破的时候，要有很强的动画交互表现」。
##
## 结果是雷劫那边先定好的（leap = 这次越不越级），这里只负责演：
##   1 入场：拍一张当前画面糊开当底（做法同 scripts/ex/meta_ui.gd，不读屏幕、不占每帧开销），压暗，转轮淡入
##   2 转：三次方缓出，一共走 TRAVEL 格（所有等级转两圈多），每过一格「咔」一声，越慢声音越沉
##   3 吊胃口：缓出的终点不在新等级上，而是冲过头、朝上面那格「越级」蹭过去（过头 0.44 ~ 0.70 格，每次不一样），悬住
##   4a 没越级（绝大多数）：悬一拍，滑回新等级，「嗒」一声落定
##   4b 越级：悬住发抖，「咔」地跳上去：金光放射、金色方块迸开、四个大字「越级突破」一个个砸下来（镜头跟着震、手机震动）
##   5 落定的等级用富文本（RichTextLabel + 逐字入场的 pop 动效）写出来，停一会儿，整层淡出、底图淡回实景
## 转的时候点一下屏幕：跳过前面那段快转，直接到最后一秒多（结果不变）。
## 等级表 = 炼气一层 … 合体三层、大乘（22 格），第 i 格的总等级是 i + 1（和 unlocks.gd 的 lv_name 一个口径）。
## 时间按真实时间走。故意不写 class_name：用 preload 引用。

signal landed(is_leap: bool)   # 落定的那一下（越级 = 跳上去的那一下）：调用方这时候真正换境界
signal closing                 # 开始淡出、场景要回来了
signal done                    # 整段放完

const UiStyle := preload("res://scripts/ui_style.gd")
const Sfx := preload("res://scripts/sfx.gd")
const DmgPop := preload("res://scripts/dmg_pop.gd")      # 借它的逐字入场动效 PopFx

const SUBS := ["一层", "二层", "三层"]
const TRAVEL := 54.0           # 一共转过多少格
const SPIN := 3.5              # 转多久（秒）
const SKIP_LEFT := 1.45        # 点一下屏幕：只留最后这么多秒
const HANG := 0.34
const BACK := 0.46
const TREMBLE := 0.62
const SNAP := 0.13
const HOLD := 1.7
const HOLD_LEAP := 3.0
const OUT := 0.45
const BG_H := 216
const GOLD := Color(1.0, 0.84, 0.42)
const CINNABAR := Color(0.86, 0.2, 0.12)
const INK := Color(0.05, 0.04, 0.05)
const PAPER := Color(1.0, 0.97, 0.9)

enum S { SPIN, HANG, BACK, TREMBLE, SNAP, LAND, OUT, END }

var realm_to := 1              # 突破到的境界（1 ~ 7）
var leap := false
var perfect := 0
var total := 0
var best := 0
var cam: Node = null           # CameraRig：越级时震一下（可以不给）

var _n := 0
var _names: Array = []         # [{name, sub, col, wn, ws}]
var _ti := 0                   # 新等级在哪一格
var _x := 0.0                  # 转轮走到哪了（格）
var _xe := 0.0                 # 缓出的终点（新等级 + 过头的量）
var _v := 0.0                  # 这一帧的速度（格 / 秒）
var _st: int = S.SPIN
var _t := 0.0                  # 这一段走了多久
var _age := 0.0
var _in := 0.0                 # 入场 0..1
var _out := 0.0                # 退场 0..1
var _last_i := 0
var _tick_at := 0.0
var _kick := 0.0               # 指针被拨了一下
var _land_k := 0.0             # 落定后 0..1
var _lt := 0.0                 # 落定后过了多久
var _slams := 0
var _motes: Array = []         # [pos, vel, rot, spin, size, col]
var _rings: Array = []         # [t, dur, r1, col]
var _root: Control
var _bg: TextureRect
var _dim: ColorRect
var _warm: ColorRect
var _title: RichTextLabel
var _big: RichTextLabel
var _sub: Label
var _snd: AudioStreamPlayer
var _snd_slow: AudioStreamPlayer
var _snd_land: AudioStreamPlayer
var _bf: Font
var _kf: Font
var _k := 1.0
var _fs := 84
var _fs2 := 46


func _ready() -> void:
	layer = 31
	_bf = UiStyle.brush()
	_kf = UiStyle.kai()
	for r in 7:
		for l in 3:
			_names.append({"name": str(Realm.LIST[r]["name"]), "sub": str(SUBS[l]), "col": _realm_col(r)})
	_names.append({"name": str(Realm.LIST[7]["name"]), "sub": "", "col": _realm_col(7)})
	_n = _names.size()
	_ti = clampi(realm_to * 3, 0, _n - 1)
	if _ti >= _n - 1:
		leap = false          # 大乘上面没有格子了
	var over := randf_range(0.44, 0.7) if _ti < _n - 1 else 0.14
	# 圈数取整：最后一圈正好从低往高一格格数上来，停在新等级
	_xe = float(_n * 6 + _ti) + over
	_x = _xe - TRAVEL
	_last_i = roundi(_x)
	_bg = TextureRect.new()
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_SCALE
	_bg.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg.modulate.a = 0.0
	add_child(_bg)
	_dim = ColorRect.new()
	_dim.color = Color(INK, 0.0)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)
	_warm = ColorRect.new()
	_warm.color = Color(1.0, 0.7, 0.25, 0.0)
	_warm.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_warm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_warm)
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP      # 转轮在的时候底下的按钮点不到
	_root.draw.connect(_draw)
	_root.gui_input.connect(_on_input)
	add_child(_root)
	_snd = _player("res://assets/audio/inherit/reel_tick.ogg", 4)
	_snd_slow = _player("res://assets/audio/inherit/reel_slow.ogg", 2)
	_snd_land = _player("", 2)
	_capture()


func _realm_col(r: int) -> Color:
	var c: Color = Realm.LIST[clampi(r, 0, 7)]["col_b"]
	return Color.WHITE.lerp(c, 0.62)


func _player(path: String, poly: int) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.max_polyphony = poly
	if path != "" and ResourceLoader.exists(path):
		p.stream = load(path)
	add_child(p)
	return p


func _play_file(path: String, vol := 0.0, pitch := 1.0) -> void:
	if not ResourceLoader.exists(path):
		return
	_snd_land.stream = load(path)
	_snd_land.volume_db = vol
	_snd_land.pitch_scale = pitch
	_snd_land.play()


## 拍一张当前画面糊开当底（一个小离屏视口、只拍一帧；缩两次再放大就是虚化）。没有渲染（--headless）时不拍，只压暗
func _capture() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var rv := get_viewport()
	var c3 := rv.get_camera_3d() if rv != null else null
	if c3 == null:
		return
	var vs := rv.get_visible_rect().size
	var w := clampi(int(roundf(float(BG_H) * vs.x / maxf(vs.y, 1.0))), 64, 1024)
	var sv := SubViewport.new()
	sv.size = Vector2i(w, BG_H)
	sv.world_3d = rv.find_world_3d()
	sv.msaa_3d = Viewport.MSAA_DISABLED
	sv.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(sv)
	var c := Camera3D.new()
	c.fov = c3.fov
	c.near = c3.near
	c.far = c3.far
	c.environment = c3.environment
	c.attributes = c3.attributes
	c.cull_mask = c3.cull_mask
	sv.add_child(c)
	c.global_transform = c3.global_transform
	c.current = true
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if not is_instance_valid(sv) or not is_inside_tree():
		return
	var img := sv.get_texture().get_image()
	sv.queue_free()
	if img != null and not img.is_empty():
		img.convert(Image.FORMAT_RGB8)
		img.shrink_x2()
		img.shrink_x2()
		img.resize(w, BG_H, Image.INTERPOLATE_CUBIC)
		_bg.texture = ImageTexture.create_from_image(img)


func _on_input(e: InputEvent) -> void:
	var press := (e is InputEventScreenTouch and (e as InputEventScreenTouch).pressed) \
			or (e is InputEventMouseButton and (e as InputEventMouseButton).pressed)
	if press and _st == S.SPIN and _t < SPIN - SKIP_LEFT - 0.1:
		_t = SPIN - SKIP_LEFT


# ---------- 每帧 ----------

func _process(delta: float) -> void:
	var dt := minf(delta / maxf(Engine.time_scale, 0.05), 0.05)
	_age += dt
	_t += dt
	_in = clampf(_age / 0.4, 0.0, 1.0)
	_kick = maxf(_kick - dt * 5.0, 0.0)
	var x0 := _x
	match _st:
		S.SPIN:
			var u := clampf(_t / SPIN, 0.0, 1.0)
			_x = _xe - TRAVEL * pow(1.0 - u, 3.0)
			if u >= 1.0:
				_go(S.HANG)
		S.HANG:
			_x = _xe + 0.02 * sin(_t / HANG * PI * 0.5)
			if _t >= HANG:
				_go(S.TREMBLE if leap else S.BACK)
				if leap:
					_play_file("res://assets/audio/inherit/reveal_build.ogg", -2.0, 1.25)
		S.BACK:
			# 滑回去：先快后慢，到位时轻轻过一点再回正
			var u2 := clampf(_t / BACK, 0.0, 1.0)
			var e := 1.0 - pow(1.0 - u2, 3.0)
			_x = lerpf(_xe + 0.02, float(_n * 6 + _ti), e) - 0.06 * sin(u2 * PI) * (1.0 - u2)
			if u2 >= 1.0:
				_x = float(_n * 6 + _ti)
				_land()
		S.TREMBLE:
			var u3 := clampf(_t / TREMBLE, 0.0, 1.0)
			_x = _xe + 0.02 + (0.05 * u3) + sin(_t * 62.0) * 0.022 * (0.3 + u3)
			if u3 >= 1.0:
				_go(S.SNAP)
		S.SNAP:
			var u4 := clampf(_t / SNAP, 0.0, 1.0)
			_x = lerpf(_xe + 0.07, float(_n * 6 + _ti + 1), 1.0 - pow(1.0 - u4, 2.0))
			if u4 >= 1.0:
				_x = float(_n * 6 + _ti + 1)
				_land()
		S.LAND:
			_lt += dt
			_land_k = clampf(_lt / 0.35, 0.0, 1.0)
			_tick_land()
			if _lt >= (HOLD_LEAP if leap else HOLD):
				_go(S.OUT)
				closing.emit()
		S.OUT:
			_out = clampf(_t / OUT, 0.0, 1.0)
			if _out >= 1.0:
				_st = S.END
				done.emit()
		S.END:
			pass
	_v = (_x - x0) / maxf(dt, 0.001)
	# 每过一格「咔」一声（转得飞快时隔一小会儿才响一次）
	var ci := roundi(_x)
	if ci != _last_i and _st != S.LAND:
		_last_i = ci
		_kick = 1.0
		if _age - _tick_at > 0.03:
			_tick_at = _age
			var sp := absf(_v)
			var p := _snd_slow if sp < 5.0 and _snd_slow.stream != null else _snd
			if p.stream != null:
				p.pitch_scale = clampf(0.82 + sp * 0.012, 0.8, 1.35)
				p.volume_db = -6.0 if sp > 12.0 else -3.0
				p.play()
			else:
				Sfx.play("chip", -10.0, 0.9 + sp * 0.01)
	_tick_fx(dt)
	var show := _in * (1.0 - _out)
	_bg.modulate.a = show if _bg.texture != null else 0.0
	_dim.color.a = (0.46 if _bg.texture != null else 0.62) * show
	_root.queue_redraw()


func _go(s: int) -> void:
	_st = s
	_t = 0.0


func _land() -> void:
	_go(S.LAND)
	_lt = 0.0
	_last_i = roundi(_x)
	landed.emit(leap)
	_build_result()
	var c := _root.size * 0.5
	if leap:
		_play_file("res://assets/audio/inherit/reveal_4.ogg", 0.0, 1.0)
		Sfx.play("slam", -2.0, 0.7)
		Sfx.play("perfect", -3.0, 0.8)
		for i in 3:
			_rings.append([-0.12 * float(i), 0.7, _root.size.length() * (0.5 + 0.12 * float(i)), GOLD])
		_burst(c, 54, 1.0)
		Input.vibrate_handheld(260)
		if cam != null and is_instance_valid(cam):
			cam.call("add_trauma", 0.7)
	else:
		_play_file("res://assets/audio/inherit/reveal_1.ogg", -3.0, 1.0)
		Sfx.play("block", -8.0, 0.7)
		_rings.append([0.0, 0.5, 300.0 * _k, Color.WHITE.lerp(_win()["col"], 0.6)])
		_burst(c, 14, 0.45)


func _win() -> Dictionary:
	return _names[(_ti + (1 if leap else 0)) % _n]


## 越级：四个大字一个个砸下来，每砸一个震一下
func _tick_land() -> void:
	if not leap:
		return
	while _slams < 4 and _lt >= 0.16 + 0.13 * float(_slams):
		_slams += 1
		Sfx.play("hit_heavy", -4.0, 0.8 + 0.08 * float(_slams))
		if cam != null and is_instance_valid(cam):
			cam.call("add_trauma", 0.32)
		_burst(_root.size * Vector2(0.5 + (float(_slams) - 2.5) * 0.09, 0.4), 8, 0.5)
	_warm.color.a = (0.16 * exp(-_lt * 1.6) + 0.05 * smoothstep(0.0, 0.5, _lt)) * (1.0 - _out)
	# 大字落下来的那一阵整块抖一抖
	if _big != null:
		var sh := 9.0 * _k * exp(-maxf(_lt - 0.16, 0.0) * 5.0) if _lt > 0.16 else 0.0
		_big.position = _big.get_meta("home") + Vector2(randf_range(-sh, sh), randf_range(-sh, sh))


# ---------- 落定后的富文本 ----------

func _rtl(font: Font, fs: int, outline: int) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.scroll_active = false
	r.fit_content = true
	r.clip_contents = false
	r.autowrap_mode = TextServer.AUTOWRAP_OFF
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for key: String in ["normal_font", "bold_font"]:
		r.add_theme_font_override(key, font)
	r.add_theme_font_size_override("normal_font_size", fs)
	r.add_theme_constant_override("outline_size", outline)
	r.add_theme_color_override("font_outline_color", Color(INK, 0.95))
	r.add_theme_color_override("default_color", PAPER)
	_root.add_child(r)
	return r


func _pop(n: int, delay: float, drop: float, ca: Color, cb: Color, shine: bool) -> RichTextEffect:
	var fx: RichTextEffect = DmgPop.PopFx.new()
	fx.set("delay", delay)
	fx.set("drop", drop)
	fx.set("dur", 0.14)
	fx.set("grad", true)
	fx.set("ca", ca)
	fx.set("cb", cb)
	fx.set("n", n)
	fx.set("shine", shine)
	return fx


func _build_result() -> void:
	var vs := _root.size
	var cy := vs.y * 0.5
	if leap:
		# 「越级突破」四个大字：金 → 朱砂渐变，一个个砸下来，带一道扫过去的高光
		var f1 := int(150.0 * _k)
		_big = _rtl(_bf, f1, int(18.0 * _k))
		_big.install_effect(_pop(4, 0.13, 190.0 * _k, GOLD.lightened(0.25), Color(1.0, 0.5, 0.2), true))
		_big.text = "[center][pop]越级突破[/pop][/center]"
		_big.size = Vector2(vs.x, float(f1) * 1.4)
		_big.position = Vector2(0.0, cy - float(f1) * 1.28)
		_big.set_meta("home", _big.position)
	var f2 := _title_fs()
	_sub = Label.new()
	_sub.add_theme_font_override("font", _kf)
	_sub.add_theme_font_size_override("font_size", int(26.0 * _k))
	_sub.add_theme_color_override("font_color", Color(0.86, 0.82, 0.72))
	_sub.add_theme_color_override("font_outline_color", Color(INK, 0.9))
	_sub.add_theme_constant_override("outline_size", int(6.0 * _k))
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var stat := "完美 %d / %d　·　最高 %d 连" % [perfect, total, best] if total > 0 else ""
	_sub.text = ("天道垂青 · 连破一层" + ("　·　" + stat if stat != "" else "")) if leap else stat
	_sub.size = Vector2(vs.x, 40.0 * _k)
	_sub.position = Vector2(0.0, cy + (float(f2) * 1.5 + 30.0 * _k if leap else float(f2) * 0.78))
	_sub.modulate.a = 0.0
	_root.add_child(_sub)


func _title_fs() -> int:
	return int((96.0 if leap else 124.0) * _k)


## 落定的等级（富文本，逐字砸下来）。越级时等「越级突破」四个字砸完才出，所以轮到它了再建（逐字动效的钟从建好那一刻起算）
func _build_title() -> void:
	var vs := _root.size
	var w := _win()
	var col: Color = w["col"]
	var nm := str(w["name"])
	var sb := str(w["sub"])
	var f2 := _title_fs()
	_title = _rtl(_bf, f2, int(14.0 * _k))
	_title.install_effect(_pop(nm.length(), 0.09, 90.0 * _k, Color.WHITE.lerp(col, 0.35), col, true))
	var t := "[center][pop]%s[/pop]" % nm
	if sb != "":
		t += "[font_size=%d][color=#%s]　%s[/color][/font_size]" % [int(float(f2) * 0.56), (GOLD if leap else PAPER).to_html(false), sb]
	_title.text = t + "[/center]"
	_title.size = Vector2(vs.x, float(f2) * 1.4)
	_title.position = Vector2(0.0, vs.y * 0.5 + (26.0 * _k if leap else -float(f2) * 0.72))


# ---------- 画 ----------

func _burst(at: Vector2, n: int, power: float) -> void:
	for i in n:
		var a := randf() * TAU
		var sp := randf_range(220.0, 900.0) * _k * power
		var col := GOLD.lerp(Color.WHITE, randf() * 0.5) if randf() < 0.75 else Color(1.0, 0.55, 0.25)
		_motes.append([at, Vector2(cos(a), sin(a) * 0.8 - 0.25) * sp, randf() * TAU, randf_range(-7.0, 7.0), randf_range(5.0, 13.0) * _k, col, 0.0,
				randf_range(0.7, 1.3)])


func _tick_fx(dt: float) -> void:
	var i := 0
	while i < _motes.size():
		var m: Array = _motes[i]
		m[6] = float(m[6]) + dt
		if float(m[6]) >= float(m[7]):
			_motes.remove_at(i)
			continue
		m[1] = (m[1] as Vector2) * (1.0 - 1.6 * dt) + Vector2(0.0, 620.0 * _k * dt)
		m[0] = (m[0] as Vector2) + (m[1] as Vector2) * dt
		m[2] = float(m[2]) + float(m[3]) * dt
		i += 1
	i = 0
	while i < _rings.size():
		var r: Array = _rings[i]
		r[0] = float(r[0]) + dt
		if float(r[0]) >= float(r[1]):
			_rings.remove_at(i)
			continue
		i += 1
	if _sub != null:
		var d := 0.66 if leap else 0.0
		if _title == null and _lt >= d:
			_build_title()
		if _title != null:
			_title.modulate.a = 1.0 - _out
		_sub.modulate.a = smoothstep(d + 0.35, d + 0.7, _lt) * (1.0 - _out)
		if _big != null:
			_big.modulate.a = 1.0 - _out


func _entry_w(e: Dictionary) -> float:
	if not e.has("wn"):
		e["wn"] = _bf.get_string_size(str(e["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, _fs).x
		e["ws"] = _bf.get_string_size(str(e["sub"]), HORIZONTAL_ALIGNMENT_LEFT, -1, _fs2).x if str(e["sub"]) != "" else 0.0
	return float(e["wn"]) + (float(e["ws"]) + 18.0 * _k if float(e["ws"]) > 0.0 else 0.0)


func _draw_entry(e: Dictionary, at: Vector2, s: float, sy: float, a: float, col: Color, outline: bool) -> void:
	if a <= 0.01:
		return
	var tw := _entry_w(e)
	_root.draw_set_transform(at, 0.0, Vector2(s, s * sy))
	var base := (_bf.get_ascent(_fs) - _bf.get_descent(_fs)) * 0.5
	var p := Vector2(-tw * 0.5, base)
	var nm := str(e["name"])
	if outline:
		_root.draw_string_outline(_bf, p, nm, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs, int(10.0 * _k), Color(INK, 0.9 * a))
	_root.draw_string(_bf, p, nm, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs, Color(col, a))
	if str(e["sub"]) != "":
		var p2 := p + Vector2(float(e["wn"]) + 18.0 * _k, -2.0 * _k)
		if outline:
			_root.draw_string_outline(_bf, p2, str(e["sub"]), HORIZONTAL_ALIGNMENT_LEFT, -1, _fs2, int(8.0 * _k), Color(INK, 0.9 * a))
		_root.draw_string(_bf, p2, str(e["sub"]), HORIZONTAL_ALIGNMENT_LEFT, -1, _fs2, Color(col.lerp(PAPER, 0.45), a * 0.92))
	_root.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _quad(a: Vector2, b: Vector2, ca: Color, cb: Color, half: float) -> void:
	# 一条竖 / 横的渐变带：a → b 是长边方向，half 是半宽
	var d := (b - a).normalized()
	var nrm := Vector2(-d.y, d.x) * half
	_root.draw_polygon(PackedVector2Array([a - nrm, a + nrm, b + nrm, b - nrm]), PackedColorArray([ca, ca, cb, cb]))


func _draw() -> void:
	var vs := _root.size
	if vs.y < 8.0:
		return
	_k = vs.y / 720.0
	_fs = int(84.0 * _k)
	_fs2 = int(46.0 * _k)
	var show := _in * (1.0 - _out)
	var c := vs * 0.5
	var pitch := 124.0 * _k
	var landed_now := _st == S.LAND or _st == S.OUT or _st == S.END
	var strip := show * (1.0 - _land_k) if landed_now else show
	# 越级的金光：从正中放射的一圈光芒，慢慢转
	if leap and landed_now:
		var ra := (0.2 * exp(-_lt * 0.9) + 0.07) * (1.0 - _out)
		var rl := vs.length() * 0.62
		for i in 16:
			var a0 := TAU * float(i) / 16.0 + _lt * 0.22
			var wd := 0.085 + 0.05 * sin(float(i) * 2.4)
			_root.draw_polygon(PackedVector2Array([c, c + Vector2.from_angle(a0 - wd) * rl, c + Vector2.from_angle(a0 + wd) * rl]),
					PackedColorArray([Color(GOLD, ra), Color(GOLD, 0.0), Color(GOLD, 0.0)]))
	# 转轮的底：一条竖着的墨带，上下两头淡出，两边各一道细金线
	if strip > 0.01:
		var bw := 300.0 * _k
		var top := c.y - vs.y * 0.46
		var bot := c.y + vs.y * 0.46
		var ink0 := Color(INK, 0.0)
		var ink1 := Color(INK, 0.66 * strip)
		_quad(Vector2(c.x, top), Vector2(c.x, c.y - pitch * 1.2), ink0, ink1, bw)
		_quad(Vector2(c.x, c.y - pitch * 1.2), Vector2(c.x, c.y + pitch * 1.2), ink1, ink1, bw)
		_quad(Vector2(c.x, c.y + pitch * 1.2), Vector2(c.x, bot), ink1, ink0, bw)
		for sx: float in [-1.0, 1.0]:
			var lx := c.x + sx * bw
			_quad(Vector2(lx, top), Vector2(lx, c.y), Color(GOLD, 0.0), Color(GOLD, 0.7 * strip), 1.2 * _k)
			_quad(Vector2(lx, c.y), Vector2(lx, bot), Color(GOLD, 0.7 * strip), Color(GOLD, 0.0), 1.2 * _k)
		# 题头
		var head := "天 道 定 阶"
		var hf := int(28.0 * _k)
		var hs := _kf.get_string_size(head, HORIZONTAL_ALIGNMENT_LEFT, -1, hf)
		var hp := Vector2(c.x - hs.x * 0.5, top + 34.0 * _k)
		_root.draw_string_outline(_kf, hp, head, HORIZONTAL_ALIGNMENT_LEFT, -1, hf, int(6.0 * _k), Color(INK, 0.9 * strip))
		_root.draw_string(_kf, hp, head, HORIZONTAL_ALIGNMENT_LEFT, -1, hf, Color(GOLD, strip))
		# 中间的取景框：一条淡金的亮带 + 上下两道两头尖的金线 + 左右两枚往里指的指针
		var lh := pitch * 0.5
		var hot := 0.0
		if _st == S.HANG or _st == S.TREMBLE:
			hot = 0.5 + 0.5 * sin(_age * 20.0)
		_quad(Vector2(c.x - bw, c.y), Vector2(c.x + bw, c.y), Color(GOLD, (0.07 + 0.08 * hot) * strip), Color(GOLD, (0.07 + 0.08 * hot) * strip), lh)
		for sy: float in [-1.0, 1.0]:
			var ly := c.y + sy * lh
			_quad(Vector2(c.x - bw * 1.12, ly), Vector2(c.x, ly), Color(GOLD, 0.0), Color(GOLD, strip), 1.6 * _k)
			_quad(Vector2(c.x, ly), Vector2(c.x + bw * 1.12, ly), Color(GOLD, strip), Color(GOLD, 0.0), 1.6 * _k)
		for sx2: float in [-1.0, 1.0]:
			var px := c.x + sx2 * (bw + (16.0 + 9.0 * _kick) * _k)
			var tri := PackedVector2Array([Vector2(px - sx2 * 20.0 * _k, c.y), Vector2(px + sx2 * 8.0 * _k, c.y - 13.0 * _k),
					Vector2(px + sx2 * 8.0 * _k, c.y + 13.0 * _k)])
			_root.draw_colored_polygon(tri, Color(GOLD, strip))
	# 一格格等级
	var sp := absf(_v)
	var sy2 := 1.0 + clampf(sp * 0.02, 0.0, 0.85)
	var fast := clampf(sp / 30.0, 0.0, 1.0)
	var i0 := floori(_x) - 3
	var leap_i := _n * 6 + _ti + 1
	var win_i := roundi(_x)
	for i in range(i0, i0 + 8):
		var rel := float(i) - _x
		var dist := absf(rel)
		if dist > 3.1:
			continue
		var e: Dictionary = _names[posmod(i, _n)]
		var y := c.y - rel * pitch
		var s := lerpf(1.0, 0.58, smoothstep(0.0, 2.2, dist))
		var a := (1.0 - smoothstep(1.5, 2.9, dist)) * (1.0 - 0.4 * fast)
		var col: Color = e["col"]
		var near := 1.0 - clampf(dist * 2.0, 0.0, 1.0)
		col = col.lerp(Color.WHITE, 0.45 * near)
		var is_leap := i == leap_i and _ti < _n - 1
		if is_leap:
			# 上面那格「越级」：金字，悬住的时候一闪一闪
			var bait := 0.5 + 0.5 * sin(_age * 16.0) if (_st == S.HANG or _st == S.TREMBLE) else 0.0
			col = GOLD.lerp(Color.WHITE, 0.2 + 0.5 * bait)
			s *= 1.0 + 0.06 * bait
		if landed_now:
			# 落定：中间那格交给富文本，别的格淡掉
			a *= 0.0 if i == win_i else 1.0 - _land_k
		a *= show
		if fast > 0.25:
			_draw_entry(e, Vector2(c.x, y + signf(_v) * pitch * 0.2 * fast), s, sy2, a * 0.3, col, false)
		_draw_entry(e, Vector2(c.x, y), s, sy2, a, col, fast < 0.6)
		if is_leap and a > 0.02 and not landed_now:
			# 「越级」朱砂小印，盖在那一格右边
			var sx3 := c.x + _entry_w(e) * 0.5 * s + 54.0 * _k * s
			_root.draw_set_transform(Vector2(sx3, y - 8.0 * _k), -0.1, Vector2(s, s))
			var seal_f := int(24.0 * _k)
			var ss := _kf.get_string_size("越级", HORIZONTAL_ALIGNMENT_LEFT, -1, seal_f)
			var box := Rect2(Vector2(-ss.x * 0.5 - 9.0 * _k, -19.0 * _k), Vector2(ss.x + 18.0 * _k, 38.0 * _k))
			_root.draw_rect(box, Color(CINNABAR, 0.92 * a))
			_root.draw_rect(box.grow(-3.0 * _k), Color(PAPER, 0.55 * a), false, 1.2 * _k)
			_root.draw_string(_kf, Vector2(-ss.x * 0.5, 9.0 * _k), "越级", HORIZONTAL_ALIGNMENT_LEFT, -1, seal_f, Color(PAPER, a))
			_root.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# 落定：字后面垫一团境界色的光（一圈扇面，中间浓、边上透明）
	if landed_now:
		var gc: Color = _win()["col"]
		var ga := 0.26 * _land_k * (1.0 - _out)
		var gr := Vector2(430.0, 150.0) * _k
		var gp := c + Vector2(0.0, (60.0 if leap else -8.0) * _k)
		var gcols := PackedColorArray([Color(gc, ga), Color(gc, 0.0), Color(gc, 0.0)])
		for gi in 24:
			var a0 := TAU * float(gi) / 24.0
			var a1 := TAU * float(gi + 1) / 24.0
			_root.draw_polygon(PackedVector2Array([gp, gp + Vector2(cos(a0) * gr.x, sin(a0) * gr.y), gp + Vector2(cos(a1) * gr.x, sin(a1) * gr.y)]), gcols)
	# 落定：「破 境」小题 + 字底下一道两头尖的金线
	if landed_now and not leap:
		var la := _land_k * (1.0 - _out)
		var t2 := "破　境"
		var f3 := int(30.0 * _k)
		var s3 := _kf.get_string_size(t2, HORIZONTAL_ALIGNMENT_LEFT, -1, f3)
		var p3 := Vector2(c.x - s3.x * 0.5, c.y - 124.0 * _k)
		_root.draw_string_outline(_kf, p3, t2, HORIZONTAL_ALIGNMENT_LEFT, -1, f3, int(6.0 * _k), Color(INK, 0.9 * la))
		_root.draw_string(_kf, p3, t2, HORIZONTAL_ALIGNMENT_LEFT, -1, f3, Color(GOLD, la))
		var lw := 260.0 * _k * (1.0 - pow(1.0 - _land_k, 3.0))
		var ly2 := c.y + 62.0 * _k
		_quad(Vector2(c.x - lw, ly2), Vector2(c.x, ly2), Color(GOLD, 0.0), Color(GOLD, la), 1.8 * _k)
		_quad(Vector2(c.x, ly2), Vector2(c.x + lw, ly2), Color(GOLD, la), Color(GOLD, 0.0), 1.8 * _k)
	# 往外荡的圈
	for r: Array in _rings:
		var u := float(r[0]) / float(r[1])
		if u <= 0.0:
			continue
		var rc: Color = r[3]
		_root.draw_arc(c, float(r[2]) * (1.0 - pow(1.0 - u, 2.0)), 0.0, TAU, 72, Color(rc, (1.0 - u) * 0.8 * (1.0 - _out)), (7.0 - 5.0 * u) * _k, true)
	# 迸开的小方块
	for m: Array in _motes:
		var life := 1.0 - float(m[6]) / float(m[7])
		var h := float(m[4]) * (0.5 + 0.5 * life)
		_root.draw_set_transform(m[0], float(m[2]), Vector2.ONE)
		_root.draw_rect(Rect2(-h, -h, h * 2.0, h * 2.0), Color(m[5] as Color, minf(life * 2.0, 1.0) * (1.0 - _out)))
	_root.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
