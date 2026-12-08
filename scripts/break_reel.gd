extends CanvasLayer
## 破境定阶（2026-12-03）：渡劫成功后，场景虚化，屏幕正中一条竖着的「境界转轮」飞快地转过所有等级、越来越慢，最后停在新等级上。
## 用户原话：「突破成功后，游戏场景虚化，屏幕出现一个抽奖动画（类似cs的开箱，要有吊人胃口的抽卡效果，模拟那种要越级突破，
## 但是又没抽到的效果，跟抽卡那个效果类似）上下快速转动所有的等级，然后停留在玩家突破的新等级（用富文本表现），
## 突破这里，有非常小的概率越级突破1级，出现越级突破的时候，要有很强的动画交互表现」。
## 2026-12-08 换成「晴空漫画」风格（规范 _tasks/vivid/STYLE.md）：
##   · 转轮 = 屏幕正中一条从上面砸下来的斜切皇家蓝竖带（斜纹滚动、左缘粉 / 右缘黄绿），一格格白色斜切格子（左边境界色竖条 + 得意黑境界名 + 层数 + 「LV.07」英文小字）往下滚；
##     正中一个墨色粗框取景（悬住时框变粉、两边黄绿指针被拨一下就往外弹）；「越级」那一格是粉底白字 + 黄绿「越级」签，悬住时一闪一闪
##   · 落定（没越级）：竖带往中间收掉、一条横贯全屏的蓝色斜块从中间展开，新境界名逐字砸下来（境界色描边残影），层数盖在一块境界色斜签上弹出来，
##     身后白圈扩散 + 境界色漫画放射线 + 三色斜片；底下墨签写「完美 x / y · 最高 n 连」
##   · 越级：一条粉色斜块先横过来，「越级突破」四个黄字一个个砸下来（每砸一个镜头震一下、斜片迸开），身后黄色放射线一直慢慢转、黄白圈往外荡；
##     等四个字砸完，下面再展开蓝色斜块写新境界
##   · 老的墨带 / 金线 / 朱砂印 / 金色光晕 / 暖色全屏滤镜 / 富文本（DmgPop.PopFx）都不要了：全部在一个节点的 _draw 里画，按这里的时钟走
##
## 结果是雷劫那边先定好的（leap = 这次越不越级），这里只负责演：
##   1 入场：拍一张当前画面糊开当底（做法同 scripts/ex/meta_ui.gd，不读屏幕、不占每帧开销），压暗，蓝带从上面砸下来
##   2 转：三次方缓出，一共走 TRAVEL 格（所有等级转两圈多），每过一格「咔」一声，越慢声音越沉
##   3 吊胃口：缓出的终点不在新等级上，而是冲过头、朝上面那格「越级」蹭过去（过头 0.44 ~ 0.70 格，每次不一样），悬住
##   4a 没越级（绝大多数）：悬一拍，滑回新等级，「嗒」一声落定
##   4b 越级：悬住发抖，「咔」地跳上去（镜头跟着震、手机震动）
##   5 落定的等级逐字砸出来，停一会儿，整层淡出、底图淡回实景
## 转的时候点一下屏幕：跳过前面那段快转，直接到最后一秒多（结果不变）。
## 等级表 = 炼气一层 … 合体三层、大乘（22 格），第 i 格的总等级是 i + 1（和 unlocks.gd 的 lv_name 一个口径）。
## 时间按真实时间走。故意不写 class_name：用 preload 引用。自检 `-- --hub-shot --break-test`（break_selftest.gd 读 _st / _lt）。

signal landed(is_leap: bool)   # 落定的那一下（越级 = 跳上去的那一下）：调用方这时候真正换境界
signal closing                 # 开始淡出、场景要回来了
signal done                    # 整段放完

const Sfx := preload("res://scripts/sfx.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const OKit := preload("res://scripts/vivid/overlay_kit.gd")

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
const PITCH := 104.0           # 格距（720 高的屏幕上；按 _k 缩放）
const CELL_W := 392.0
const CELL_H := 78.0
const BAND_W := 520.0
const BAND_SKEW := 0.07        # 竖带的斜度（整屏高，斜太多会歪出去）
const DIM := Color(0.05, 0.07, 0.17)
const LEAP_D := 0.66           # 越级：四个大字砸完、新境界那一条才出

enum S { SPIN, HANG, BACK, TREMBLE, SNAP, LAND, OUT, END }

var realm_to := 1              # 突破到的境界（1 ~ 7）
var leap := false
var perfect := 0
var total := 0
var best := 0
var cam: Node = null           # CameraRig：越级时震一下（可以不给）

var _n := 0
var _names: Array = []         # [{name, sub, r, lv}]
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
var _shake := Vector2.ZERO     # 越级大字砸下来时整条抖
var _root: Control
var _bg: TextureRect
var _dim: ColorRect
var _fx: OKit.Confetti
var _snd: AudioStreamPlayer
var _snd_slow: AudioStreamPlayer
var _snd_land: AudioStreamPlayer
var _tf: Font                  # 得意黑（境界名 / 数字 / 签）
var _bf: Font                  # 粗黑体（正文）
var _k := 1.0


func _ready() -> void:
	layer = 31
	_tf = VK.title()
	_bf = VK.body()
	for r in 7:
		for l in 3:
			_names.append({"name": str(Realm.LIST[r]["name"]), "sub": str(SUBS[l]), "r": r, "lv": r * 3 + l + 1})
	_names.append({"name": str(Realm.LIST[7]["name"]), "sub": "", "r": 7, "lv": 22})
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
	_dim.color = Color(DIM, 0.0)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP      # 转轮在的时候底下的按钮点不到
	_root.draw.connect(_draw)
	_root.gui_input.connect(_on_input)
	add_child(_root)
	_fx = OKit.Confetti.new()
	add_child(_fx)
	_snd = _player("res://assets/audio/inherit/reel_tick.ogg", 4)
	_snd_slow = _player("res://assets/audio/inherit/reel_slow.ogg", 2)
	_snd_land = _player("", 2)
	_capture()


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
			_lt += dt
			_out = clampf(_t / OUT, 0.0, 1.0)
			if _out >= 1.0:
				_st = S.END
				done.emit()
		S.END:
			pass
	_v = (_x - x0) / maxf(dt, 0.001)
	# 每过一格「咔」一声（转得飞快时隔一小会儿才响一次）
	var ci := roundi(_x)
	if ci != _last_i and _st < S.LAND:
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
	_fx.step(dt)
	# 退场：整层（字、带、粒子）一起淡，底图淡回实景
	var show := _in * (1.0 - _out)
	_bg.modulate.a = show if _bg.texture != null else 0.0
	_dim.color.a = (0.5 if _bg.texture != null else 0.64) * show
	_root.modulate.a = 1.0 - _out
	_fx.modulate.a = 1.0 - _out
	if _st != S.END:
		_root.queue_redraw()


func _go(s: int) -> void:
	_st = s
	_t = 0.0


func _land() -> void:
	_go(S.LAND)
	_lt = 0.0
	_last_i = roundi(_x)
	landed.emit(leap)
	var c := _root.size * 0.5
	var rc := VK.realm_col(int(_win()["r"]))
	if leap:
		_play_file("res://assets/audio/inherit/reveal_4.ogg", 0.0, 1.0)
		Sfx.play("slam", -2.0, 0.7)
		Sfx.play("perfect", -3.0, 0.8)
		# 2026-12-08 主控：落定不撒彩屑 / 火花（用户否过突破时的彩带、射线；突破只要空间波动 = 外扩白圈）
		Input.vibrate_handheld(260)
		if cam != null and is_instance_valid(cam):
			cam.call("add_trauma", 0.7)
	else:
		_play_file("res://assets/audio/inherit/reveal_1.ogg", -3.0, 1.0)
		Sfx.play("block", -8.0, 0.7)


func _win() -> Dictionary:
	return _names[(_ti + (1 if leap else 0)) % _n]


## 越级：四个大字一个个砸下来，每砸一个震一下、迸一把斜片
func _tick_land() -> void:
	if not leap:
		return
	while _slams < 4 and _lt >= 0.16 + 0.13 * float(_slams):
		_slams += 1
		Sfx.play("hit_heavy", -4.0, 0.8 + 0.08 * float(_slams))
		if cam != null and is_instance_valid(cam):
			cam.call("add_trauma", 0.32)
		# 砸字不迸碎片（2026-12-08：突破演出只许空间波动，彩屑 / 白碎片都不要）
	var sh := 9.0 * _k * exp(-maxf(_lt - 0.16, 0.0) * 5.0) if _lt > 0.16 and _lt < 1.0 else 0.0
	_shake = Vector2(randf_range(-sh, sh), randf_range(-sh, sh))


func _leap_y() -> float:
	return -112.0 * _k


# ---------- 画 ----------

## 一格：斜切白格（悬着的「越级」格是粉底白字）+ 左边境界色竖条 + 境界名 + 层数 + 右边「LV.07」/「越级」签。at = 格子中心
func _cell(e: Dictionary, at: Vector2, s: float, sy: float, a: float, near: float, is_leap: bool, bait: float, ghost: bool) -> void:
	if a <= 0.01:
		return
	var k := _k
	var w := CELL_W * k
	var h := CELL_H * k
	_root.draw_set_transform(at, 0.0, Vector2(s, s * sy))
	var r := Rect2(Vector2(-w * 0.5, -h * 0.5), Vector2(w, h))
	var pts := VK.para(r)
	if ghost:
		VK.fill(_root, pts, Color(1, 1, 1, 0.22 * a))
		_root.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	var fillc := VK.PINK if is_leap else VK.WHITE.lerp(Color("d9e2ff"), 1.0 - near)
	VK.fill(_root, VK.shift(pts, Vector2(6.0, 7.0) * k), Color(VK.INK if is_leap else VK.BLUE_D, 0.85 * a))
	VK.fill(_root, pts, Color(fillc, a))
	# 左边境界色竖条
	VK.fill(_root, VK.para(Rect2(r.position, Vector2(16.0 * k + h * VK.SKEW, h))), Color(VK.realm_col(int(e["r"])), a))
	var tc := VK.WHITE if is_leap else VK.INK
	var x := r.position.x + h * VK.SKEW + 36.0 * k
	var nw := VK.text(_root, _tf, str(e["name"]), x, 0.0, int(46.0 * k), Color(tc, a))
	if str(e["sub"]) != "":
		VK.text(_root, _tf, str(e["sub"]), x + nw + 12.0 * k, 3.0 * k, int(28.0 * k), Color(VK.WHITE if is_leap else VK.SOFT, a))
	if is_leap:
		# 「越级」黄绿签，悬住的时候跟着一闪一闪变大
		var ts := 1.0 + 0.16 * bait
		var tw := VK.text_w(_bf, "越级", int(22.0 * k)) + 34.0 * k
		var tcx := r.end.x - h * VK.SKEW * 0.5 - tw * 0.5 - 14.0 * k
		_root.draw_set_transform_matrix(Transform2D(0.0, Vector2(s, s * sy), 0.0, at) * Transform2D(-0.06, Vector2(ts, ts), 0.0, Vector2(tcx, 0.0)))
		var tr := Rect2(Vector2(-tw * 0.5, -17.0 * k), Vector2(tw, 34.0 * k))
		OKit.plate(_root, tr, Color(VK.LIME, a), Color(VK.INK, a), Vector2(3.0, 4.0) * k)
		VK.text(_root, _bf, "越级", 0.0, 0.0, int(22.0 * k), Color(VK.INK, a), 1)
		_root.draw_set_transform(at, 0.0, Vector2(s, s * sy))
		if bait > 0.5:
			VK.outline(_root, VK.para(r.grow(5.0 * k)), Color(VK.LIME, a), 4.0 * k)
	else:
		VK.text(_root, _tf, "LV.%02d" % int(e["lv"]), r.end.x - h * VK.SKEW * 0.5 - 22.0 * k, 0.0, int(18.0 * k), Color(VK.MUTE, a), 2)
	_root.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 一条横贯全屏的斜块，从中间往两边展开（e 0..1，带过冲）；上缘一道 top 色、下缘一道 bot 色
func _hband(cy: float, h: float, col: Color, e: float, top: Color, bot: Color) -> void:
	var vs := _root.size
	var w := (vs.x + h) * e
	if w < h * VK.SKEW * 2.0 + 4.0:
		return      # 太窄了平行四边形会自交（画出一道歪条）
	var r := Rect2(Vector2(vs.x * 0.5 - w * 0.5, cy - h * 0.5), Vector2(w, h))
	var pts := VK.para(r)
	VK.fill(_root, VK.shift(pts, Vector2(0.0, 10.0) * _k), Color(VK.INK, 0.5))
	VK.fill(_root, pts, col)
	OKit.stripes(_root, pts, r, 30.0 * _k, _lt * 40.0 * _k, Color(1, 1, 1, 0.07), 2.0 * _k)
	var d := 6.0 * _k
	VK.fill(_root, VK.para(Rect2(r.position + Vector2(h * VK.SKEW, 0.0), Vector2(w - h * VK.SKEW, d)), 0.0), top)
	VK.fill(_root, VK.para(Rect2(Vector2(r.position.x, r.end.y - d), Vector2(w - h * VK.SKEW, d)), 0.0), bot)


## 慢慢转的放射线（越级落定后一直在）：硬边实色细三角
func _rays(c: Vector2, r1: float, n: int, rot: float, col: Color) -> void:
	for i in n:
		var a0 := TAU * float(i) / float(n) + rot
		var wd := 0.045 + 0.03 * sin(float(i) * 2.4)
		_root.draw_colored_polygon(PackedVector2Array([c, c + Vector2.from_angle(a0 - wd) * r1, c + Vector2.from_angle(a0 + wd) * r1]), col)


## 新境界：境界名逐字砸下（境界色描边残影），层数盖在一块境界色斜签上弹出来
func _draw_realm(cy: float, fs: int, lt: float) -> void:
	if lt < 0.0:
		return
	var k := _k
	var w := _win()
	var rc := VK.realm_col(int(w["r"]))
	var nm := str(w["name"])
	var sb := str(w["sub"])
	var c := _root.size * 0.5
	var nw := VK.text_w(_tf, nm, fs)
	var sfs := int(float(fs) * 0.42)
	var sw := (VK.text_w(_tf, sb, sfs) + 44.0 * k) if sb != "" else 0.0
	var gap := 22.0 * k if sb != "" else 0.0
	var x0 := c.x - (nw + gap + sw) * 0.5
	OKit.kinetic_draw(_root, _tf, nm, Vector2(x0 + nw * 0.5, cy), fs, VK.WHITE, VK.INK, int(float(fs) * 0.11), lt, 0.07, rc, 2.2)
	if sb != "":
		var st := lt - OKit.kinetic_len(nm, 0.07) + 0.04
		if st > 0.0:
			var e := clampf(st / 0.26, 0.0, 1.0)
			var sc := lerpf(1.9, 1.0, OKit.out_back(e, 2.2))
			var bh := float(sfs) + 26.0 * k
			var bc := Vector2(x0 + nw + gap + sw * 0.5, cy + float(fs) * 0.12)
			_root.draw_set_transform(bc, -0.05, Vector2(sc, sc))
			OKit.plate(_root, Rect2(Vector2(-sw * 0.5, -bh * 0.5), Vector2(sw, bh)), rc, VK.INK, Vector2(4.0, 5.0) * k)
			VK.text(_root, _tf, sb, 0.0, 0.0, sfs, VK.WHITE, 1, int(5.0 * k), VK.INK)
			_root.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 底下一枚墨签：「完美 x / y · 最高 n 连」（越级时前面加「天道垂青 · 连破一层」）；从下面滑上来
func _draw_stat(cy: float, lt: float) -> void:
	var stat := "完美 %d / %d　·　最高 %d 连" % [perfect, total, best] if total > 0 else ""
	var s := ("天道垂青 · 连破一层" + ("　·　" + stat if stat != "" else "")) if leap else stat
	if s == "":
		return
	var u := clampf((lt - 0.35) / 0.35, 0.0, 1.0)
	if u <= 0.0:
		return
	var k := _k
	var fs := int(22.0 * k)
	var w := VK.text_w(_bf, s, fs) + 64.0 * k
	var h := 44.0 * k
	var cx := _root.size.x * 0.5
	var y := cy + 24.0 * k * (1.0 - OKit.out_cubic(u))
	var r := Rect2(Vector2(cx - w * 0.5, y - h * 0.5), Vector2(w, h))
	OKit.plate(_root, r, Color(VK.INK, u), Color(VK.BLUE, u), Vector2(5.0, 6.0) * k)
	_root.draw_rect(Rect2(r.position + Vector2(h * VK.SKEW, 0.0), Vector2(6.0 * k, h)), Color(VK.LIME, u))
	VK.text(_root, _bf, s, cx + 6.0 * k, y, fs, Color(VK.WHITE, u), 1)


func _draw() -> void:
	var vs := _root.size
	if vs.y < 8.0:
		return
	_k = vs.y / 720.0
	var k := _k
	var c := vs * 0.5
	var pitch := PITCH * k
	var landed_now := _st >= S.LAND
	var rc := VK.realm_col(int(_win()["r"]))
	# ---- 落定后的背景：只留往外扩的白圈（像空间波动）。
	# 2026-12-08 主控：不要放射线 / 旋转光芒——用户两次否过突破时的彩带、射线（记忆 qi-fx-space-wave-only），突破只要空间波动
	if landed_now:
		if leap:
			OKit.rings_draw(_root, c + Vector2(0.0, _leap_y()), 90.0 * k, vs.x * 0.62, _lt / 1.1, Color(VK.WHITE, 0.95), 9.0 * k, 3, 0.18)
		else:
			OKit.rings_draw(_root, c, 70.0 * k, vs.y * 0.6, _lt / 0.85, Color(VK.WHITE, 0.95), 7.0 * k, 2, 0.22)
	# ---- 竖着的蓝带：入场从上面砸下来（带回弹），落定时往中间收掉
	var colw := (1.0 - OKit.out_cubic(_land_k)) if landed_now else 1.0
	if colw > 0.01:
		var bw := BAND_W * k * colw
		var bh := vs.y + 120.0
		var yoff := -bh * (1.0 - OKit.out_back(_in, 1.3))
		var br := Rect2(Vector2(c.x - bw * 0.5 - bh * BAND_SKEW * 0.5, -60.0 + yoff), Vector2(bw + bh * BAND_SKEW, bh))
		var pts := VK.para(br, BAND_SKEW)
		VK.fill(_root, VK.shift(pts, Vector2(12.0, 0.0) * k), VK.BLUE_D)
		VK.fill(_root, pts, VK.BLUE)
		OKit.stripes(_root, pts, br, 34.0 * k, _age * 70.0 * k, Color(1, 1, 1, 0.07), 2.0 * k)
		# 左缘一道粉、右缘一道黄绿
		VK.fill(_root, VK.para(Rect2(Vector2(br.position.x - 18.0 * k, br.position.y), Vector2(9.0 * k + bh * BAND_SKEW, bh)), BAND_SKEW), VK.PINK)
		VK.fill(_root, VK.para(Rect2(Vector2(br.end.x + 10.0 * k, br.position.y), Vector2(5.0 * k + bh * BAND_SKEW, bh)), BAND_SKEW), VK.LIME)
		if colw > 0.6:
			# 题签 + 英文小字
			var hy := 26.0 * k + yoff
			var hx := c.x - 150.0 * k
			VK.head_tab(_root, Vector2(hx, hy), "天道定阶", int(26.0 * k), 46.0 * k)
			VK.text(_root, _tf, "REALM // ROLL %02d" % _n, hx + 4.0 * k, hy + 66.0 * k, int(16.0 * k), Color(1, 1, 1, 0.6))
			VK.text(_root, _tf, "TIANDAO // RANK", c.x + 80.0 * k, vs.y - 30.0 * k, int(16.0 * k), Color(1, 1, 1, 0.5))
	# ---- 一格格等级
	var sp := absf(_v)
	var sy2 := 1.0 + clampf(sp * 0.02, 0.0, 0.85)
	var fast := clampf(sp / 30.0, 0.0, 1.0)
	var i0 := floori(_x) - 3
	var leap_i := _n * 6 + _ti + 1
	var win_i := roundi(_x)
	var hang := _st == S.HANG or _st == S.TREMBLE
	var drop := -(vs.y + 120.0) * (1.0 - OKit.out_back(_in, 1.3))
	for i in range(i0, i0 + 8):
		var rel := float(i) - _x
		var dist := absf(rel)
		if dist > 3.1:
			continue
		var e: Dictionary = _names[posmod(i, _n)]
		var y := c.y - rel * pitch + drop
		var s := lerpf(1.0, 0.7, smoothstep(0.0, 2.2, dist))
		var a := (1.0 - smoothstep(1.6, 3.0, dist)) * (1.0 - 0.2 * fast)
		var near := 1.0 - clampf(dist * 2.0, 0.0, 1.0)
		var is_leap := i == leap_i and _ti < _n - 1
		var bait := 0.0
		if is_leap and hang:
			bait = 0.5 + 0.5 * sin(_age * 16.0)
			s *= 1.0 + 0.05 * bait
		if landed_now:
			# 落定：中间那格交给大字，别的格跟着竖带一起收掉
			if i == win_i:
				continue
			a *= 1.0 - _land_k
			s *= colw
		if fast > 0.25:
			_cell(e, Vector2(c.x, y + signf(_v) * pitch * 0.22 * fast), s, sy2, a * 0.6, near, false, 0.0, true)
		_cell(e, Vector2(c.x, y), s, sy2, a, near, is_leap, bait, false)
	# ---- 正中的取景框：墨色粗框（悬着时变粉）+ 左右两枚黄绿指针（每过一格往外弹一下）
	if colw > 0.25:
		var fw := (CELL_W + 30.0) * k * colw
		var fh := (CELL_H + 22.0) * k
		var fr := Rect2(Vector2(c.x - fw * 0.5, c.y - fh * 0.5 + drop), Vector2(fw, fh))
		var hot := (0.5 + 0.5 * sin(_age * 20.0)) if hang else 0.0
		VK.outline(_root, VK.para(fr), VK.PINK if hot > 0.5 else VK.INK, 6.0 * k)
		for sx: float in [-1.0, 1.0]:
			var px := c.x + sx * (fw * 0.5 + (22.0 + 14.0 * _kick) * k)
			var tri := PackedVector2Array([Vector2(px - sx * 24.0 * k, c.y + drop), Vector2(px + sx * 8.0 * k, c.y - 17.0 * k + drop),
					Vector2(px + sx * 8.0 * k, c.y + 17.0 * k + drop)])
			_root.draw_colored_polygon(VK.shift(tri, Vector2(4.0, 5.0) * k), VK.INK)
			_root.draw_colored_polygon(tri, VK.LIME)
	# ---- 落定：横条 + 大字
	if not landed_now:
		return
	if leap:
		var e1 := OKit.out_back(clampf(_lt / 0.3, 0.0, 1.0), 1.3)
		var ly := c.y + _leap_y()
		_hband(ly + _shake.y, 196.0 * k, VK.PINK, e1, VK.LIME, VK.INK)
		VK.text(_root, _tf, "BREAKTHROUGH // LEAP", c.x - 300.0 * k, ly - 82.0 * k, int(16.0 * k), Color(1, 1, 1, 0.75 * e1))
		OKit.kinetic_draw(_root, _tf, "越级突破", Vector2(c.x, ly) + _shake, int(124.0 * k), VK.YELLOW, VK.INK, int(15.0 * k), _lt - 0.06, 0.13, VK.WHITE, 2.4)
		var lt2 := _lt - LEAP_D
		var e2 := OKit.out_back(clampf(lt2 / 0.3, 0.0, 1.0), 1.3)
		var by := c.y + 104.0 * k
		_hband(by, 150.0 * k, VK.BLUE, e2, VK.PINK, VK.LIME)
		_draw_realm(by, int(84.0 * k), lt2 - 0.08)
		_draw_stat(by + 116.0 * k, lt2)
	else:
		var e3 := OKit.out_back(clampf((_lt - 0.04) / 0.3, 0.0, 1.0), 1.3)
		_hband(c.y, 182.0 * k, VK.BLUE, e3, VK.PINK, VK.LIME)
		# 「破境」墨签 + 英文小字
		var ta := clampf((_lt - 0.12) / 0.15, 0.0, 1.0)
		if ta > 0.0:
			var tp := Vector2(c.x - 300.0 * k + 30.0 * k * (1.0 - OKit.out_cubic(ta)), c.y - 124.0 * k)
			var tw := VK.head_tab(_root, tp, "破境", int(24.0 * k), 42.0 * k)
			VK.text(_root, _tf, "BREAKTHROUGH // LV.%02d" % int(_win()["lv"]), tp.x + tw + 8.0 * k, tp.y + 21.0 * k, int(16.0 * k), Color(1, 1, 1, 0.8 * ta))
		_draw_realm(c.y, int(104.0 * k), _lt - 0.06)
		_draw_stat(c.y + 146.0 * k, _lt)
