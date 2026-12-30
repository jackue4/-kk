extends Control
## 上古传承 · 图鉴古卷的 3D 书案（2026-11-30，页 = scripts/inherit/page_codex3d.gd）。
## 用户原话：「我想你重构一下图鉴的交互流程，我希望所有的卡片式以3D场景的形式，放在一本书里面，有一种收集的感觉，玩家所有收集的传承都可以通过这本书去找到，
##   不同品阶的卡片可以通过左侧的书签去快速定位，定位其它类型的传承时，有个快速翻书的效果，书本上的卡片可以点击，点击后可以详细的把玩卡片，在屏幕上近距离的观摩，
##   整个场景风格美术表现可以由你来定义，注意艺术表现形式，一定要有高品质的艺术画面」
## 美术定调（我定的）：夜里的书案——檀木桌面、左上一盏暖灯、右下窗棂漏进来的一片冷月光、灯里的浮尘；一本摊开的古卷占满画面。
##   书页 = 做旧宣纸 + 文武栏版框，按品阶分卷（凡 → 神），每页最多四枚、神卷每页两枚大的；已得的 = 嵌在页上的真 3D 卡（有投影、灯的高光、天 / 神阶走色的箔光），
##   未得的 = 印在纸上的淡墨剪影。左边五条丝带书签（凡 灵 玄 天 神），点一下 = 一叠纸连着翻过去。点卡 = 卡从书里飞到眼前，书案压暗虚开，拖着转着看（正反面）。
##
## 搭法：一只 3D 小视口（书案）+ 一只叠在上面的透明 3D 小视口（拿在眼前的那张卡，镜头同步）；着色器全是不受光的，灯是自己算的（两种渲染器一个样，见 codex_bend.gdshaderinc）。
##   纸 = 一块细分面片，顶点里弯（turn 0 右 → 1 左）；卡 / 影 = 同一个弯法摆在纸面坐标里，所以翻页时卡跟着纸一起弯。
##   一「面」的内容（纸 + 最多四张卡）用一组离屏贴图（FaceRT：一只 2D 小视口画纸，卡画进共用的图集），一共四组轮着用：翻页前后各两面正好四面；
##   连翻时中间那几张纸用一张通用的「看不清的字」。
## 面的编号：对开 k 的左页 = 面 2k、右页 = 面 2k+1。对开 0 = 扉页 + 目录，之后各卷。
## 页用的接口：built / spread / spread_count() / chapter_spread / tier_of_spread() / spread_of(id) / flip_to(对开, 连翻) / step(±1) / busy() /
##   drag_begin(方向) drag_set(0..1) drag_end(翻不翻) / pick(页上的点) / hover(页上的点) / tab_rect(t) / corner_rect(±1) /
##   inspect_open(id) inspect_close() inspect_drag(位移) inspect_spin() inspect_swap(id, 方向) inspecting() inspect_id() ins_k / refresh() / to_ui(世界点)
## 故意不写 class_name。

signal built_done
signal spread_changed(k: int)
signal leaf_sound(kind: String, i: int, n: int)       # start（一张纸起来）/ land（落下）
signal inspect_closed(id: String)
signal card_entry(kind: String, id: String, tier: int)   # 新卡入册：start（开始凝出来）/ land（落进卡位）

const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")
const Card := preload("res://scripts/inherit/inherit_card.gd")
const Art := preload("res://scripts/inherit/codex_page_art.gd")
const Card3D := preload("res://scripts/inherit/card3d.gd")

const SH_LEAF := "res://shaders/codex_leaf.gdshader"
const SH_CARD := "res://shaders/codex_card.gdshader"
const SH_SOLID := "res://shaders/codex_solid.gdshader"
const SH_TAB := "res://shaders/codex_tab.gdshader"
const SH_DUST := "res://shaders/codex_dust.gdshader"
const SH_PRESENT := "res://shaders/codex_present.gdshader"
const SH_BACK := "res://shaders/codex_back.gdshader"
const BACK_ART := "res://assets/inherit/draw3d/back_art.png"
const BACK_MASK := "res://assets/inherit/draw3d/back_mask.png"
const NOISE_PATH := "res://fx/cine/cine_noise.png"
const STAR_PATH := "res://assets/inherit/draw3d/stars.png"      # 启灵星界的那张星点图（背景的星空用）

const W := 3.0                       # 一页多宽（和 codex_bend.gdshaderinc 的 PAGE_W 对着）
const H := 4.0
const GUT := 0.34
const PX := 240.0                    # 页贴图里多少像素 = 1 个单位（720 × 960）
const BOOK_Y := 0.09                 # 封皮上表面离桌面
const H_MIN := 0.07                  # 一叠纸最薄
const H_SPAN := 0.3                  # 整本书的纸一共多厚（两边分）
const EPS := 0.004                   # 连翻时一张压一张错开多少
const LIFT := 0.014                  # 卡比纸面高多少
const FOV := 27.0
const CELL := Vector2(360.0, 510.0)  # 图集里一格（卡 300 × 450 + 四周 30）
const HI_CELL := Vector2(450.0, 600.0)   # 拿在眼前的那张（卡 + 四周 75 的光晕）
const INS_W := 1.2                   # 拿在眼前时卡身多宽（世界单位）
const RT_N := 4
const BUILD_STEPS := 5
const FACE_HOLO := [0.0, 0.0, 0.12, 0.6, 1.0, 0.3]      # 第 6 项 = 帝阶（2026-12-07）：卡是珠光白，箔光是乘上去的——照神阶给 1.0 整张卡染成彩虹，收到三成
## 卡背原图里的四种颜色（底 / 深 / 线 / 米白）和各品阶换成什么、流光多亮（和启灵星界 draw_stage.gd 的同名表一样，自己带一份）
const BACK_SRC := [Color(0.82, 0.188, 0.094), Color(0.627, 0.137, 0.067), Color(0.914, 0.573, 0.243), Color(0.976, 0.816, 0.533)]
const BACK_PAL := [
	[Color(0.44, 0.47, 0.55), Color(0.306, 0.337, 0.416), Color(0.886, 0.84, 0.745), Color(0.976, 0.816, 0.533)],
	[Color(0.094, 0.54, 0.408), Color(0.055, 0.392, 0.314), Color(0.94, 0.77, 0.376), Color(0.976, 0.816, 0.533)],
	[Color(0.133, 0.376, 0.8), Color(0.086, 0.26, 0.612), Color(0.94, 0.77, 0.376), Color(0.976, 0.816, 0.533)],
	[Color(0.486, 0.22, 0.776), Color(0.345, 0.14, 0.588), Color(0.957, 0.745, 0.43), Color(0.976, 0.816, 0.533)],
	[Color(0.925, 0.627, 0.118), Color(0.77, 0.227, 0.094), Color(1.0, 0.91, 0.627), Color(1.0, 0.98, 0.91)],
	[Color(0.72, 0.75, 0.83), Color(0.54, 0.58, 0.69), Color(0.9, 0.74, 0.42), Color(1.0, 0.985, 0.95)],      # 帝阶：白金底、金线（素，不比神阶更闪）
]
const BACK_FOIL := [0.0, 0.2, 0.36, 0.7, 1.25, 0.8]      # 卡背上的流光 / 细闪（帝阶故意比神阶收着：哑光）
## 帝阶新卡入册的墨晕 / 凝卡前沿的光：白金在宣纸上洇不出颜色，换一道霜青
const ENT_APEX := Vector3(0.42, 0.56, 0.86)
## 新卡入册（_tick_entry）：一张接一张隔多久、凝多久、落多久、墨晕散多久、凝的时候悬在纸上多高
const ENT_GAP := 0.3
const ENT_FORM := 0.66
const ENT_FALL := 0.34
const ENT_RING := 0.8
const ENT_HI := 0.6

class Leaf:
	extends RefCounted
	var root: Node3D
	var mat: ShaderMaterial
	var turn := 0.0
	var prev := 0.0
	var bend := 0.0
	var skew := 0.0
	var b0 := 0.0                # 在右边时比那一叠高多少（连翻时一张压一张）
	var b1 := 0.0
	var face_f := -1             # 正面是哪一面（-1 = 通用的填充页）
	var face_b := -1
	var cards: Array = []        # CardObj

class CardObj:
	extends RefCounted
	var id := ""
	var face := 0
	var side := 1.0              # +1 = 纸的正面，-1 = 背面
	var mi: MeshInstance3D
	var mat: ShaderMaterial
	var sh: MeshInstance3D
	var sh_mat: ShaderMaterial
	var slot := Vector4.ZERO     # 纸面坐标：中心 (s, z)、宽、高（整格，连四周的光晕）
	var lift := LIFT
	var hot := 0.0
	var a := 1.0
	var ent := 0                 # 新卡入册：0 没有 / 1 等着（还没现身）/ 2 在演
	var ent_t := 0.0
	var ent_on := false          # 开始凝了（之前是排队的空当）
	var landed := false
	var tilt := 0.0
	var grow := 1.0
	var sh_a := 1.0              # 影子（入册时慢慢出来）
	var rip: MeshInstance3D      # 落位那一下的墨晕
	var rip_mat: ShaderMaterial

class FaceRT:
	extends RefCounted
	var vp: SubViewport
	var art: Control
	var face := -1
	var stamp := 0
	var cards: Array = []        # 图集里这一组的四张卡（控件）

var shell
var lite := false
var built := false
var hold_build := 0.0             # 分步搭之前先等几秒（2026-12-14，见 _build_rest）
var build_step := 0
var shown := false               # 页说「可以亮相了」（载入页盖够了时间）：书从星空里淡进来、镜头落位
var reveal := 0.0
var spread := 0
var faces: Array = []            # 每一面的内容（给 codex_page_art 的 spec）
var chapter_spread: Array = []   # 各卷从第几个对开起
var ins_k := 0.0                 # 把玩那张卡拿出来了多少（0 = 在书里，1 = 在眼前）
var content := Rect2(0, 0, 1600, 900)

var _T := 0.0
var _frame := 0
var _vp: SubViewport
var _vp2: SubViewport
var _atlas: SubViewport
var _hi: SubViewport
var _hi_card: Control
var _fill_vp: SubViewport
var _tab_vp: SubViewport
var _tab_art: Control
var _world: Node3D
var _book: Node3D
var _cam: Camera3D
var _cam2: Camera3D
var _view: ColorRect
var _pm: ShaderMaterial
var _view2: TextureRect
var _noise: Texture2D
var _leaf_mesh: PlaneMesh
var _card_mesh: PlaneMesh
var _blk_mat: Array = []         # [右, 左]
var _tabs: Array = []            # [{mi, mat, out, hot}]
var _rts: Array = []
var _stamp := 0
var _needed: Array = []          # 现在要用的面
var _atlas_dirty := 2
var _where := {}                 # id → {face, slot}
var _leaves: Array = []
var _L: Leaf
var _R: Leaf
var _flips: Array = []           # {leaf, from, to, t, delay, dur, manual, want, landed}
var _target := 0
var _new_L: Leaf
var _new_R: Leaf
var _sp_f := 0.0
var _hR := 0.2
var _hL := 0.2
var _cam_rest := Transform3D.IDENTITY
var _cam_look := Vector3.ZERO
var _cam_d := 12.0
var _pitch := 62.0               # 镜头俯多少度（触屏更陡一点：屏幕矮，少一点近大远小，卡能大些）
var _par := Vector2.ZERO
var _intro := 0.0
var _hover_id := ""
var _hover_tab := -1
# 把玩
var _ins: Node3D
## 2026-12-02 立体卡（card3d.gd）：拿在眼前的那张不再是一张贴了 2D 卡面的面片，而是真的分层（陷进去的画窗 / 浮雕卡框 / 鼓出来的灵丹 / 浮着的名牌宝石）。
## 用户：「现在传承卡片整体3d感很弱，我想让你做类似漫威snap、炉石传说那种卡牌展示效果」。带 --card2d 启动 = 老的平面卡（对照用）。
var _ins3d: Node3D
var _ins_fq: MeshInstance3D
var _ins_edge_nodes: Array = []
var card3d := true
var _ins_front: ShaderMaterial
var _ins_back: ShaderMaterial
var _ins_edges: Array = []
var _ins_id := ""
var _ins_state := ""             # "" / out / open / back
var _ins_from := Transform3D.IDENTITY
var _ins_at := Vector2(560, 450)
var _ins_yaw := 0.0
var _ins_pitch := 0.0
var _ins_vy := 0.0
var _ins_vp := 0.0
var _ins_held := false
var _ins_spin := 0.0             # 换一张时转过去的那半圈（-1..1，过 0 的那一下换卡面）
var _ins_spin_dir := 0.0
var _ins_next := ""
var _ins_hot := 0.0
var _ins_scale0 := 0.72
var _ins_tilt := Vector2.ZERO    # 把玩时卡跟着指针歪过去多少（-1..1；触屏没有指针 = 0）
var ptr := Vector2(-1.0, -1.0)   # 指针在哪（页从鼠标移动事件里给；没动过 = 负的）
var _idle_t := 0.0               # 书摊着不动多久了（新卡等书翻稳了再入册）


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_priority = -10


func _ready() -> void:
	_noise = load(NOISE_PATH) as Texture2D
	_build_faces()
	_build_rest()


## 一步步搭（每步之间出一帧）：网页 / 手机上每个着色器第一次画到都要现编，分开搭不至于一口气卡住
func _build_rest() -> void:
	var steps: Array = [_build_world, _build_rts, _build_book, _build_extras, _build_inspect]
	for i in steps.size():
		if i == 1:
			# 2026-12-14：页的载入页（load_veil.gd）改成斜条扫入，扫的那半秒别抢帧——等 hold_build 秒再搭重的（页在载入页盖严时清零、提前放行）。
			# 第一步（视口 / 镜头）一定要在 _ready 当帧搭完：页紧跟着就要按屏幕大小给视口定尺寸，等到后面再搭书就画不出来了（12-14 当天踩过）
			var hb0 := Time.get_ticks_msec()
			while hold_build > 0.0 and float(Time.get_ticks_msec() - hb0) * 0.001 < hold_build:
				await get_tree().process_frame
				if not is_inside_tree():
					return
		(steps[i] as Callable).call()
		build_step = i + 1
		await get_tree().process_frame
		if not is_inside_tree():
			return
	_fit_cam()
	_apply_cam(0.0)
	# 整套东西先在载入页后面真画几帧（网页 / 手机上每个着色器第一次画到才现编），再告诉页「搭好了」
	for _i in 3:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	build_step = BUILD_STEPS + 1
	built = true
	built_done.emit()


# ====================================================================
# 内容：哪一面放什么
# ====================================================================

static func _slot_rects(n: int, big: bool, side: int) -> Array:
	var sx := -8.0 if side == 0 else 8.0          # 往外沿让一点（躲开中缝）
	var out: Array = []
	if big:
		var sz := Vector2(268.0, 402.0)
		var cs: Array = [Vector2(360, 470)] if n <= 1 else [Vector2(204, 470), Vector2(516, 470)]
		for c: Vector2 in cs:
			out.append(Rect2(c + Vector2(sx, 0) - sz * 0.5, sz))
		return out
	var s2 := Vector2(208.0, 312.0)
	var pts: Array = []
	match n:
		1:
			pts = [Vector2(360, 300)]
		2:
			pts = [Vector2(226, 300), Vector2(494, 300)]
		3:
			pts = [Vector2(226, 300), Vector2(494, 300), Vector2(360, 676)]
		_:
			pts = [Vector2(226, 300), Vector2(494, 300), Vector2(226, 676), Vector2(494, 676)]
	for c2: Vector2 in pts:
		out.append(Rect2(c2 + Vector2(sx, 0) - s2 * 0.5, s2))
	return out


func _build_faces() -> void:
	faces.clear()
	chapter_spread.clear()
	_where.clear()
	var rows: Array = []
	faces.append({"kind": "title", "side": 0, "no": 0, "got": Store.collect_count(), "total": Defs.ROSTER.size()})
	faces.append({"kind": "toc", "side": 1, "no": 1, "rows": rows})
	for t in Defs.TIERS.size():
		var ids: Array = Defs.ids_by_tier(t)
		var n := ids.size()
		var big := t >= 4                # 神卷、帝卷：每页 2 张大卡
		var per := 2 if big else 4
		var pages := maxi(int(ceil(float(n) / float(per))), 1)
		if pages % 2 == 1:
			pages += 1
		var got := 0
		for id: Variant in ids:
			if Store.is_owned(str(id)):
				got += 1
		# 目录行：五卷时一行 108 高、行距 124（196 起）；多了帝卷（六行）收成 96 高、行距 104（184 起）——最后一行的底边还在 800，不压底下的祥云和页码
		var six := Defs.TIERS.size() > 5
		var row_r := Rect2(96.0, 184.0 + 104.0 * float(t), 528.0, 96.0) if six else Rect2(96.0, 196.0 + 124.0 * float(t), 528.0, 108.0)
		rows.append({"tier": t, "got": got, "total": n, "rect": row_r, "spread": faces.size() / 2})
		chapter_spread.append(faces.size() / 2)
		var base := n / pages
		var rem := n % pages
		var at := 0
		for p in pages:
			var cnt := base + (1 if p < rem else 0)
			var fi := faces.size()
			var side := fi % 2
			var rects := _slot_rects(cnt, big, side)
			var slots: Array = []
			for j in cnt:
				var id2 := str(ids[at + j])
				slots.append({"id": id2, "rect": rects[j], "owned": Store.is_owned(id2), "bound": Store.is_bound(id2), "new": Store.is_new(id2), "big": big})
				_where[id2] = {"face": fi, "slot": j}
			at += cnt
			var deco: Array = []
			if big:
				deco = [{"kind": "motto", "at": Vector2(360, 842)}]
				if cnt == 0:
					deco = [{"kind": "end", "at": Vector2(360, 452)}]      # 帝卷只有一枚：对面那页是空的，写「卷终」
			if not big:
				if cnt == 3:
					deco = [{"kind": "cloud", "at": Vector2(118, 700), "k": 0.72}, {"kind": "cloud", "at": Vector2(596, 700), "k": 0.72}]
				elif cnt <= 2:
					deco = [{"kind": "end", "at": Vector2(360, 650)}]
			faces.append({"kind": "page", "tier": t, "side": side, "first": p == 0, "part": p + 1, "got": got, "total": n, "slots": slots, "deco": deco, "no": fi})


func spread_count() -> int:
	return faces.size() / 2


## 这个对开是哪一卷（扉页 = -1）
func tier_of_spread(k: int) -> int:
	var t := -1
	for i in chapter_spread.size():
		if k >= int(chapter_spread[i]):
			t = i
	return t


func spread_of(id: String) -> int:
	if not _where.has(id):
		return -1
	return int(_where[id]["face"]) / 2


## 书里的顺序（凡 → 神，卷里按名录）
func order() -> Array:
	var out: Array = []
	for f: Dictionary in faces:
		for sl: Dictionary in f.get("slots", []):
			out.append(str(sl["id"]))
	return out


# ====================================================================
# 搭
# ====================================================================

func _sub2d(sz: Vector2, k: float, transparent: bool) -> SubViewport:
	var v := SubViewport.new()
	v.disable_3d = true
	v.transparent_bg = transparent
	v.gui_disable_input = true
	v.render_target_update_mode = SubViewport.UPDATE_ONCE
	v.size_2d_override = Vector2i(int(sz.x), int(sz.y))
	v.size_2d_override_stretch = true
	v.size = Vector2i(maxi(int(roundf(sz.x * k)), 16), maxi(int(roundf(sz.y * k)), 16))
	add_child(v)
	return v


func _build_world() -> void:
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true        # 书悬在星空里：星空在成片着色器里画（codex_present），这里只拍书
	_vp.msaa_3d = Viewport.MSAA_DISABLED if lite else Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.gui_disable_input = true
	_vp.size = Vector2i(320, 180)
	add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.016, 0.012, 0.012)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 1.0
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	_world = Node3D.new()
	_vp.add_child(_world)
	_cam = Camera3D.new()
	_cam.near = 1.0
	_cam.far = 90.0
	_cam.fov = FOV
	_world.add_child(_cam)
	_cam.current = true
	# （2026-11-30 第三轮：檀木书案、笔、砚台都拿掉了——用户：「不需要书桌背景……在一个类似宇宙空间的地方即可」）
	_view = ColorRect.new()
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pm = ShaderMaterial.new()
	_pm.shader = load(SH_PRESENT) as Shader
	_pm.set_shader_parameter("scene_tex", _vp.get_texture())
	_pm.set_shader_parameter("noise_tex", _noise)
	_pm.set_shader_parameter("star_tex", load(STAR_PATH) as Texture2D)
	_pm.set_shader_parameter("scene_k", 0.0)
	_view.material = _pm
	add_child(_view)


func _solid(mode: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(SH_SOLID) as Shader
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("noise_tex", _noise)
	m.set_shader_parameter("book_half", Vector2(W + 0.2, H * 0.5 + 0.17))
	return m


## 四组「面」的离屏贴图 + 卡的图集 + 填充页 + 书签
func _build_rts() -> void:
	var k := 0.72 if lite else 1.0
	_atlas = _sub2d(Vector2(CELL.x * 4.0, CELL.y * float(RT_N)), 0.56 if lite else 0.78, true)
	for r in RT_N:
		var rt := FaceRT.new()
		rt.vp = _sub2d(Vector2(Art.PW, Art.PH), k, false)
		rt.art = Art.new()
		rt.vp.add_child(rt.art)
		for j in 4:
			var c: Control = Card.new()
			c.size = Vector2(Card.W0, Card.H0)
			c.set("hover_tilt", false)
			c.set("idle", false)
			c.set("shadow", 0.0)
			c.call("set_margin", 0.1)
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE
			c.visible = false
			_atlas.add_child(c)
			c.position = Vector2(CELL.x * float(j), CELL.y * float(r)) + (CELL - c.size) * 0.5
			rt.cards.append(c)
		_rts.append(rt)
	_fill_vp = _sub2d(Vector2(Art.PW, Art.PH), 0.5, false)
	var fa: Control = Art.new()
	_fill_vp.add_child(fa)
	fa.call("set_spec", {"kind": "filler", "no": 3, "side": 1})
	var tab_n := float(Defs.TIERS.size())      # 一阶一条书签（凡 → 神 + 帝）
	_tab_vp = _sub2d(Vector2(Art.TAB_CELL.x, Art.TAB_CELL.y * tab_n), 0.8 if lite else 1.0, true)
	_tab_art = Art.new()
	_tab_art.size = Vector2(Art.TAB_CELL.x, Art.TAB_CELL.y * tab_n)
	_tab_vp.add_child(_tab_art)
	_refresh_tabs()


func _tab_rows() -> Array:
	var rows: Array = []
	for t in Defs.TIERS.size():
		var got := 0
		var fresh := false
		var ids: Array = Defs.ids_by_tier(t)
		for id: Variant in ids:
			if Store.is_owned(str(id)):
				got += 1
			if Store.is_new(str(id)):
				fresh = true
		rows.append([got, ids.size(), fresh])
	return rows


func _refresh_tabs() -> void:
	if _tab_art == null:
		return
	_tab_art.call("set_spec", {"kind": "tabs", "sel": tier_of_spread(_target if not _flips.is_empty() else spread), "rows": _tab_rows()})
	_tab_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _build_book() -> void:
	_book = Node3D.new()
	_book.position = Vector3(0.0, BOOK_Y, 0.0)
	_world.add_child(_book)
	# 封皮
	var cover := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(W * 2.0 + 0.4, BOOK_Y, H + 0.34)
	cover.mesh = cm
	cover.position = Vector3(0.0, -BOOK_Y * 0.5, 0.0)
	cover.material_override = _solid(1)
	_book.add_child(cover)
	# 两边的书口（一叠纸的侧面）
	var bm := _block_mesh()
	for i in 2:
		var mi := MeshInstance3D.new()
		mi.mesh = bm
		var m := _solid(2)
		m.set_shader_parameter("side", 1.0 if i == 0 else -1.0)
		mi.material_override = m
		mi.custom_aabb = AABB(Vector3(-W - 0.5, -0.2, -H), Vector3(W * 2.0 + 1.0, 2.0, H * 2.0))
		_book.add_child(mi)
		_blk_mat.append(m)
	# 纸 / 卡的面片
	_leaf_mesh = PlaneMesh.new()
	_leaf_mesh.size = Vector2(W, H)
	_leaf_mesh.center_offset = Vector3(W * 0.5, 0.0, 0.0)
	_leaf_mesh.subdivide_width = 18 if lite else 30
	_leaf_mesh.subdivide_depth = 5 if lite else 8
	_card_mesh = PlaneMesh.new()
	_card_mesh.size = Vector2(1.0, 1.0)
	_card_mesh.subdivide_width = 5
	_card_mesh.subdivide_depth = 2
	spread = clampi(spread, 0, spread_count() - 1)
	_target = spread
	_sp_f = float(spread)
	var hh := _heights(_sp_f)
	_hR = hh.x
	_hL = hh.y
	_set_spread_now(spread)


## 书口：x = 0..W（离书脊）、y = 0..1（这一叠从底到顶，高度在着色器里按中缝的弧给）、z = ±H/2。只有三面：近、远、外沿
func _block_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x1 := W - 0.014
	var z1 := H * 0.5 - 0.014
	var seg := 22
	for s2: float in [1.0, -1.0]:
		st.set_normal(Vector3(0, 0, s2))
		for i in seg:
			var xa := x1 * float(i) / float(seg)
			var xb := x1 * float(i + 1) / float(seg)
			var a := Vector3(xa, 0.0, z1 * s2)
			var b := Vector3(xb, 0.0, z1 * s2)
			var c := Vector3(xb, 1.0, z1 * s2)
			var d := Vector3(xa, 1.0, z1 * s2)
			for v: Vector3 in [a, b, c, a, c, d]:
				st.add_vertex(v)
	st.set_normal(Vector3(1, 0, 0))
	for v2: Vector3 in [Vector3(x1, 0, -z1), Vector3(x1, 0, z1), Vector3(x1, 1, z1), Vector3(x1, 0, -z1), Vector3(x1, 1, z1), Vector3(x1, 1, -z1)]:
		st.add_vertex(v2)
	return st.commit()


## 书签、浮尘
func _build_extras() -> void:
	var tm := PlaneMesh.new()
	tm.size = Vector2(0.96, 0.6)
	# 五条时从 -1.42 起、隔 0.71；多了帝阶（六条）：一条还是 0.6 高，改从 -1.6 起、均分到 +1.6（隔 0.64，不互相压，也不出书页 ±2.0）
	var tn := Defs.TIERS.size()
	var z0 := -1.42 if tn <= 5 else -1.6
	var dz := 0.71 if tn <= 5 else 3.2 / float(tn - 1)
	for t in tn:
		var mi := MeshInstance3D.new()
		mi.mesh = tm
		var m := ShaderMaterial.new()
		m.shader = load(SH_TAB) as Shader
		m.set_shader_parameter("tex", _tab_vp.get_texture())
		m.set_shader_parameter("cell", Vector4(0.0, float(t) / float(tn), 1.0, 1.0 / float(tn)))
		mi.material_override = m
		_book.add_child(mi)
		_tabs.append({"mi": mi, "mat": m, "out": 0.0, "hot": 0.0, "z": z0 + dz * float(t)})
	# （灯光里的浮尘也拿掉了：没有灯了；而且不写透明度的叠加面片在透明底的小视口里会留下一块块黑方块）


## 案头小物（都只露一部分在画面边上，给书案一点人气）：右边一支笔、右上一方砚台，各自底下一团软影。
## （试过左上再摆一盒印泥 + 一方玉印：几何体太素、又正好压在返回钮和书签边上，显得廉价，拿掉了）
func _prop(mesh: Mesh, col: Color, xf: Transform3D, gloss := 24.0, spec_k := 0.3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var m := _solid(5)
	m.set_shader_parameter("tint", Vector3(col.r, col.g, col.b))
	m.set_shader_parameter("gloss", gloss)
	m.set_shader_parameter("spec_k", spec_k)
	mi.material_override = m
	mi.transform = xf
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world.add_child(mi)
	return mi


func _blob(at: Vector3, sz: Vector2, yaw := 0.0, a := 0.6, soft := 0.3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _card_mesh
	var m := _card_mat(1)
	m.set_shader_parameter("slot", Vector4(2.0, 0.0, sz.x, sz.y))
	m.set_shader_parameter("lift", 0.0)
	m.set_shader_parameter("soft", soft)
	m.set_shader_parameter("alpha", a)
	mi.material_override = m
	var b := Basis(Vector3(0, 1, 0), yaw)
	mi.transform = Transform3D(b, Vector3(at.x, 0.004, at.z) - b * Vector3(2.0, 0.0, 0.0))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world.add_child(mi)


func _cyl(r0: float, r1: float, h: float, seg := 20) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r0
	c.bottom_radius = r1
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c


func _build_props() -> void:
	# ---- 笔：斜搁在书右边（笔杆竹色、笔斗深褐、笔头墨黑带一点白根）----
	var yaw := 0.2
	var lay := Basis(Vector3(0, 1, 0), yaw) * Basis(Vector3(1, 0, 0), PI * 0.5)      # 圆柱的轴躺到 z 上，再转个角度
	var bp := Vector3(W + 1.12, 0.062, 0.55)
	var dir := lay * Vector3(0, 1, 0)                 # 笔尖朝哪儿（+y 那头）
	_blob(bp + Vector3(0.1, 0, 0.08), Vector2(0.34, 3.1), yaw, 0.5, 0.42)
	_prop(_cyl(0.05, 0.056, 2.1), Color(0.6, 0.44, 0.22), Transform3D(lay, bp - dir * 0.3), 30.0, 0.35)
	_prop(_cyl(0.07, 0.058, 0.3), Color(0.2, 0.11, 0.07), Transform3D(lay, bp + dir * 0.86), 40.0, 0.5)
	_prop(_cyl(0.0, 0.074, 0.52, 16), Color(0.06, 0.055, 0.06), Transform3D(lay, bp + dir * 1.26), 18.0, 0.25)
	_prop(_cyl(0.074, 0.07, 0.07, 16), Color(0.82, 0.78, 0.7), Transform3D(lay, bp + dir * 1.03), 20.0, 0.2)
	_prop(_cyl(0.035, 0.05, 0.05), Color(0.72, 0.16, 0.1), Transform3D(lay, bp - dir * 1.37), 20.0, 0.3)
	# ---- 砚台：右上角（石青黑的一方，里面一汪墨）----
	var ip := Vector3(W + 1.75, 0.0, -2.05)
	var ib := Basis(Vector3(0, 1, 0), -0.12)
	_blob(ip + Vector3(0.16, 0, 0.14), Vector2(2.1, 2.7), -0.12, 0.62, 0.2)
	var stone := BoxMesh.new()
	stone.size = Vector3(1.7, 0.2, 2.3)
	_prop(stone, Color(0.2, 0.2, 0.235), Transform3D(ib, ip + Vector3(0, 0.1, 0)), 12.0, 0.3)
	var pool := PlaneMesh.new()
	pool.size = Vector2(1.26, 1.78)
	_prop(pool, Color(0.012, 0.012, 0.016), Transform3D(ib, ip + Vector3(0, 0.203, 0)), 60.0, 1.6)


## 拿在眼前的那张卡：另一只透明的 3D 小视口（镜头和书案那只同步），卡面 = 一只小 2D 视口里的真卡（活的：品阶的火 / 流光都在动）
func _build_inspect() -> void:
	_hi = _sub2d(HI_CELL, 1.15 if lite else 1.7, true)
	_hi.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_hi_card = Card.new()
	_hi_card.size = Vector2(Card.W0, Card.H0)
	_hi_card.set("hover_tilt", false)
	_hi_card.set("idle", false)
	_hi_card.set("shadow", 0.0)
	_hi_card.set("hd", true)
	_hi_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hi.add_child(_hi_card)
	_hi_card.position = (HI_CELL - _hi_card.size) * 0.5
	_vp2 = SubViewport.new()
	_vp2.own_world_3d = true
	_vp2.transparent_bg = true
	_vp2.msaa_3d = Viewport.MSAA_DISABLED if lite else Viewport.MSAA_4X
	_vp2.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_vp2.gui_disable_input = true
	_vp2.size = _vp.size
	add_child(_vp2)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	var we := WorldEnvironment.new()
	we.environment = env
	_vp2.add_child(we)
	_cam2 = Camera3D.new()
	_cam2.near = 0.5
	_cam2.far = 90.0
	_cam2.fov = FOV
	_vp2.add_child(_cam2)
	_cam2.current = true
	_ins = Node3D.new()
	_ins.visible = false
	_vp2.add_child(_ins)
	var body := Vector2(INS_W * HI_CELL.x / Card.W0, INS_W * 1.5 * HI_CELL.y / Card.H0)
	# 侧边：几层叠起来当厚度
	for i in 4:
		var e := MeshInstance3D.new()
		e.mesh = _card_mesh
		var em := _card_mat(3)
		em.set_shader_parameter("tex", _hi.get_texture())
		em.set_shader_parameter("slot", Vector4(0.0, 0.0, body.x, body.y))
		em.set_shader_parameter("lift", -0.011 + 0.0055 * float(i))
		em.render_priority = 0
		e.material_override = em
		e.custom_aabb = AABB(Vector3(-2, -1, -2), Vector3(4, 2, 4))
		_ins.add_child(e)
		_ins_edges.append(em)
		_ins_edge_nodes.append(e)
	var fq := MeshInstance3D.new()
	fq.mesh = _card_mesh
	_ins_front = _card_mat(2)
	_ins_front.set_shader_parameter("tex", _hi.get_texture())
	_ins_front.set_shader_parameter("slot", Vector4(0.0, 0.0, body.x, body.y))
	_ins_front.set_shader_parameter("lift", 0.012)
	_ins_front.render_priority = 1
	fq.material_override = _ins_front
	fq.custom_aabb = AABB(Vector3(-2, -1, -2), Vector3(4, 2, 4))
	_ins.add_child(fq)
	_ins_fq = fq
	card3d = not OS.get_cmdline_user_args().has("--card2d")
	if card3d:
		# 立体卡顶替正面那张面片和叠出来的侧边（卡背照旧）
		fq.visible = false
		for en: MeshInstance3D in _ins_edge_nodes:
			en.visible = false
		_ins3d = Card3D.new()
		_ins.add_child(_ins3d)
		_ins3d.call("setup", lite)
		_ins3d.scale = Vector3(INS_W, INS_W, INS_W)
	var bq := MeshInstance3D.new()
	var bpm := PlaneMesh.new()
	bpm.size = Vector2(INS_W, INS_W * 1.5)
	bq.mesh = bpm
	bq.transform = Transform3D(Basis(Vector3(0, 0, 1), PI), Vector3(0.0, -(Card3D.THICK * INS_W + 0.001) if card3d else -0.012, 0.0))
	_ins_back = ShaderMaterial.new()
	_ins_back.shader = load(SH_BACK) as Shader
	_ins_back.set_shader_parameter("tex", load(BACK_ART) as Texture2D)
	_ins_back.set_shader_parameter("mask_tex", load(BACK_MASK) as Texture2D)
	_ins_back.set_shader_parameter("premult", 0.0)
	_ins_back.set_shader_parameter("back_k", 1.0)
	_ins_back.set_shader_parameter("sheen_k", 0.45)
	_ins_back.render_priority = 1
	bq.material_override = _ins_back
	_ins.add_child(bq)
	_view2 = TextureRect.new()
	_view2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view2.texture = _vp2.get_texture()
	_view2.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view2.stretch_mode = TextureRect.STRETCH_SCALE
	var pmat := CanvasItemMaterial.new()
	pmat.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	_view2.material = pmat
	_view2.visible = false
	add_child(_view2)
	_view2.size = size
	# 先在镜头里画一小块：卡 / 卡背的着色器别等到第一次点卡才现编
	_prime()


func _prime() -> void:
	_hi_card.call("set_card", str(Defs.ROSTER[0]["id"]), false)
	_hi.render_target_update_mode = SubViewport.UPDATE_ONCE
	if _ins3d != null:
		_ins3d.call("set_card", str(Defs.ROSTER[0]["id"]), false)
		_ins3d.call("tick", 0.016, Vector3(0, 9, 0))
	_ins.visible = true
	_ins.transform = Transform3D(Basis.from_scale(Vector3(0.02, 0.02, 0.02)), Vector3(0, 3, 0))
	_cam2.transform = Transform3D(Basis.looking_at(Vector3(0, -1, 0.001), Vector3(0, 0, -1)), Vector3(0, 9, 0))
	_set_back(0)
	_vp2.render_target_update_mode = SubViewport.UPDATE_ONCE
	get_tree().create_timer(0.3, true, false, true).timeout.connect(_prime_done)


func _prime_done() -> void:
	if _ins_state == "":
		_ins.visible = false


func _card_mat(mode: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(SH_CARD) as Shader
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("noise_tex", _noise)
	return m


func _set_back(tier: int) -> void:
	var pal: Array = BACK_PAL[clampi(tier, 0, BACK_PAL.size() - 1)]
	var names := ["field_d", "dark_d", "line_d", "cream_d"]
	for i in 4:
		var a: Color = pal[i]
		var b: Color = BACK_SRC[i]
		_ins_back.set_shader_parameter(names[i], Vector3(a.r - b.r, a.g - b.g, a.b - b.b))
	_ins_back.set_shader_parameter("foil", float(BACK_FOIL[clampi(tier, 0, BACK_FOIL.size() - 1)]))


# ====================================================================
# 面的贴图（四组轮着用）
# ====================================================================

func _rt_of(face: int) -> FaceRT:
	for rt: FaceRT in _rts:
		if rt.face == face:
			return rt
	return null


## 给这一面找一组贴图（已经有就用原来的；没有就占一组现在用不着的）
func _rt_assign(face: int, force := false) -> FaceRT:
	if face < 0 or face >= faces.size():
		return null
	var rt := _rt_of(face)
	if rt == null:
		for r: FaceRT in _rts:
			if _needed.has(r.face) and r.face >= 0:
				continue
			if rt == null or r.stamp < rt.stamp:
				rt = r
		if rt == null:
			rt = _rts[0]
		rt.face = face
		force = true
	_stamp += 1
	rt.stamp = _stamp
	if force:
		var spec: Dictionary = faces[face]
		rt.art.call("set_spec", spec)
		rt.vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		var slots: Array = spec.get("slots", [])
		for j in rt.cards.size():
			var c: Control = rt.cards[j]
			var on := j < slots.size() and bool(slots[j]["owned"])
			if on:
				c.call("set_card", str(slots[j]["id"]))
				c.set("is_new", false)          # 「新」的小章印在纸上（页眉下的题签），卡上不再叠一枚
				c.call("set_state", false, Store.aw(str(slots[j]["id"])), false, Store.is_bound(str(slots[j]["id"])), Store.perfect(str(slots[j]["id"])))
			c.set_meta("on", on)
		_atlas_dirty = 3
	return rt


func _face_tex(face: int) -> Texture2D:
	var rt := _rt_of(face)
	if rt == null:
		return _fill_vp.get_texture()
	return rt.vp.get_texture()


# ====================================================================
# 纸
# ====================================================================

func _heights(sp: float) -> Vector2:
	var f := clampf(sp / float(maxi(spread_count() - 1, 1)), 0.0, 1.0)
	return Vector2(H_MIN + H_SPAN * (1.0 - f), H_MIN + H_SPAN * f)


func _new_leaf(face_f: int, face_b: int, turn: float) -> Leaf:
	var lf := Leaf.new()
	lf.root = Node3D.new()
	lf.root.position = Vector3(0.0, 0.006, 0.0)
	_book.add_child(lf.root)
	var mi := MeshInstance3D.new()
	mi.mesh = _leaf_mesh
	lf.mat = ShaderMaterial.new()
	lf.mat.shader = load(SH_LEAF) as Shader
	mi.material_override = lf.mat
	mi.custom_aabb = AABB(Vector3(-W - 0.5, -0.5, -H), Vector3(W * 2.0 + 1.0, W + 1.5, H * 2.0))
	lf.root.add_child(mi)
	lf.turn = turn
	lf.prev = turn
	_leaf_face(lf, 1, face_f)
	_leaf_face(lf, -1, face_b)
	_leaves.append(lf)
	_push_leaf(lf)
	return lf


## 换这张纸某一面的内容（side +1 正面 / -1 背面；face = -1 → 填充页）：贴图 + 这一面上的卡
func _leaf_face(lf: Leaf, side: int, face: int) -> void:
	if side > 0:
		lf.face_f = face
	else:
		lf.face_b = face
	for i in range(lf.cards.size() - 1, -1, -1):
		var co: CardObj = lf.cards[i]
		if int(co.side) == side:
			co.mi.queue_free()
			co.sh.queue_free()
			lf.cards.remove_at(i)
	lf.mat.set_shader_parameter("front_tex" if side > 0 else "back_tex", _face_tex(face))
	if face < 0 or face >= faces.size():
		return
	var rt := _rt_of(face)
	if rt == null:
		return
	var ri := _rts.find(rt)
	var slots: Array = faces[face].get("slots", [])
	for j in slots.size():
		var sl: Dictionary = slots[j]
		if not bool(sl["owned"]):
			continue
		var r: Rect2 = sl["rect"]
		var c := r.get_center()
		var s := c.x / PX if side > 0 else (Art.PW - c.x) / PX
		var z := c.y / PX - H * 0.5
		var body := r.size / PX
		var co2 := CardObj.new()
		co2.id = str(sl["id"])
		co2.face = face
		co2.side = float(side)
		co2.slot = Vector4(s, z, body.x * CELL.x / Card.W0, body.y * CELL.y / Card.H0)
		# 影：比卡身大一圈，往右下（背着灯）偏一点
		co2.sh = MeshInstance3D.new()
		co2.sh.mesh = _card_mesh
		co2.sh_mat = _card_mat(1)
		co2.sh_mat.set_shader_parameter("face", float(side))
		co2.sh_mat.render_priority = -1
		co2.sh.material_override = co2.sh_mat
		co2.sh.custom_aabb = AABB(Vector3(-W - 0.5, -0.5, -H), Vector3(W * 2.0 + 1.0, W + 1.5, H * 2.0))
		lf.root.add_child(co2.sh)
		co2.mi = MeshInstance3D.new()
		co2.mi.mesh = _card_mesh
		co2.mat = _card_mat(0)
		co2.mat.set_shader_parameter("tex", _atlas.get_texture())
		co2.mat.set_shader_parameter("cell", Vector4(float(j) / 4.0, float(ri) / float(RT_N), 0.25, 1.0 / float(RT_N)))
		co2.mat.set_shader_parameter("slot", co2.slot)
		co2.mat.set_shader_parameter("face", float(side))
		co2.mat.set_shader_parameter("holo", float(FACE_HOLO[clampi(Defs.tier_of(co2.id), 0, FACE_HOLO.size() - 1)]))
		co2.mi.material_override = co2.mat
		co2.mi.custom_aabb = co2.sh.custom_aabb
		lf.root.add_child(co2.mi)
		if not Store.is_shelved(co2.id):
			# 新得、还没在书里落过位：先不现身，等书翻稳了演入册（_tick_entry）
			co2.ent = 1
			co2.sh_a = 0.0
			co2.mat.set_shader_parameter("ent", 0.0)
			co2.mat.set_shader_parameter("ent_col", _ent_col(co2.id))
		lf.cards.append(co2)


func _free_leaf(lf: Leaf) -> void:
	_leaves.erase(lf)
	if is_instance_valid(lf.root):
		lf.root.queue_free()


## 把这张纸现在的姿态推给它的材质和它上面的卡
func _push_leaf(lf: Leaf) -> void:
	var h0 := _hR + lf.b0
	var h1 := _hL + lf.b1
	lf.mat.set_shader_parameter("turn", lf.turn)
	lf.mat.set_shader_parameter("bend", lf.bend)
	lf.mat.set_shader_parameter("skew", lf.skew)
	lf.mat.set_shader_parameter("h0", h0)
	lf.mat.set_shader_parameter("h1", h1)
	for co: CardObj in lf.cards:
		var ms: Array = [co.mat, co.sh_mat]
		if co.rip_mat != null:
			ms.append(co.rip_mat)
		for m: ShaderMaterial in ms:
			m.set_shader_parameter("turn", lf.turn)
			m.set_shader_parameter("bend", lf.bend)
			m.set_shader_parameter("skew", lf.skew)
			m.set_shader_parameter("h0", h0)
			m.set_shader_parameter("h1", h1)
		var up := clampf((co.lift - LIFT) / 0.06, 0.0, 1.0)
		var air := clampf((co.lift - LIFT - 0.06) / ENT_HI, 0.0, 1.0)      # 新卡入册：卡还悬在半空
		var hide := 1.0 if co.id != _ins_id or _ins_state == "" else 0.0
		co.mat.set_shader_parameter("lift", co.lift)
		co.mat.set_shader_parameter("hot", co.hot)
		co.mat.set_shader_parameter("alpha", co.a * hide)
		co.mat.set_shader_parameter("t", _T)
		co.mat.set_shader_parameter("tilt", co.tilt)
		co.mat.set_shader_parameter("grow", co.grow)
		# 影：卡抬起来 → 影子往外偏、散开、变淡
		var off := 0.035 + 0.1 * up + 0.3 * air
		var grow := 1.0 + 0.1 * up + 0.24 * air
		# 背面那一页（躺在左边）的 s 是反的：世界里的「右」= s 变小
		co.sh_mat.set_shader_parameter("slot", Vector4(co.slot.x + off * co.side, co.slot.y + off * 0.9, co.slot.z * 0.9 * grow, co.slot.w * 0.92 * grow))
		co.sh_mat.set_shader_parameter("lift", 0.004)
		co.sh_mat.set_shader_parameter("soft", 0.1 + 0.08 * up + 0.22 * air)
		co.sh_mat.set_shader_parameter("alpha", (0.62 - 0.22 * up - 0.18 * air) * co.a * hide * co.sh_a)


## 不翻，直接摊到某个对开（开页 / 重建）
func _set_spread_now(k: int) -> void:
	for lf: Leaf in _leaves.duplicate():
		_free_leaf(lf)
	_flips.clear()
	spread = k
	_target = k
	_needed = [2 * k, 2 * k + 1]
	_rt_assign(2 * k)
	_rt_assign(2 * k + 1)
	_L = _new_leaf(-1, 2 * k, 1.0)
	_R = _new_leaf(2 * k + 1, -1, 0.0)
	_new_L = null
	_new_R = null


func busy() -> bool:
	return not _flips.is_empty()


## 往前 / 往后翻一个对开（到头了 = 纸角抬一下又落回去）
func step(dir: int) -> bool:
	var m := (_target if busy() else spread) + dir
	if m < 0 or m >= spread_count():
		return false
	flip_to(m, false)
	return true


## 翻到某个对开。riffle = 连翻（书签 / 目录：一叠纸一张赶一张地翻过去）
func flip_to(m: int, riffle := false) -> void:
	m = clampi(m, 0, spread_count() - 1)
	if busy():
		_finish_flips()
	if m == spread:
		return
	_entry_snap()
	var k := spread
	var dir := 1 if m > k else -1
	var d := absi(m - k)
	var n := d
	if riffle:
		n = clampi(d + 3, 5, 9)
	elif d > 1:
		n = mini(d, 9)
	_target = m
	_needed = [2 * k, 2 * k + 1, 2 * m, 2 * m + 1]
	_rt_assign(2 * m)
	_rt_assign(2 * m + 1)
	var dur := 0.64 if n == 1 else (0.5 if n <= 3 else 0.46)
	var gap := 0.0 if n == 1 else (0.085 if n <= 3 else 0.062)
	for i in n:
		var lf: Leaf
		var last := i == n - 1
		if dir > 0:
			if i == 0:
				lf = _R
				_leaf_face(lf, -1, 2 * m if last else -1)
			else:
				lf = _new_leaf(-1, 2 * m if last else -1, 0.0)
			lf.b0 = float(n - i) * EPS
			lf.b1 = float(i + 1) * EPS
		else:
			if i == 0:
				lf = _L
				_leaf_face(lf, 1, 2 * m + 1 if last else -1)
			else:
				lf = _new_leaf(2 * m + 1 if last else -1, -1, 1.0)
			lf.b1 = float(n - i) * EPS
			lf.b0 = float(i + 1) * EPS
		_flips.append({"leaf": lf, "from": 0.0 if dir > 0 else 1.0, "to": 1.0 if dir > 0 else 0.0, "t": 0.0, "delay": 0.05 + gap * float(i), "dur": dur,
				"manual": false, "want": 0.0, "landed": false, "started": false, "i": i, "n": n})
		if last:
			if dir > 0:
				_new_L = lf
			else:
				_new_R = lf
	if dir > 0:
		_new_R = _new_leaf(2 * m + 1, -1, 0.0)
	else:
		_new_L = _new_leaf(-1, 2 * m, 1.0)
	_refresh_tabs()


## 正在翻的直接翻完（又来了新的翻页）
func _finish_flips() -> void:
	for f: Dictionary in _flips:
		var lf: Leaf = f["leaf"]
		lf.turn = float(f["to"])
		lf.prev = lf.turn
		lf.bend = 0.0
		lf.skew = 0.0
	_flips.clear()
	_settle()


func _settle() -> void:
	var keep: Array = [_new_L, _new_R]
	for lf: Leaf in _leaves.duplicate():
		if not keep.has(lf):
			_free_leaf(lf)
	_L = _new_L
	_R = _new_R
	_new_L = null
	_new_R = null
	for lf2: Leaf in [_L, _R]:
		lf2.b0 = 0.0
		lf2.b1 = 0.0
		lf2.bend = 0.0
		lf2.skew = 0.0
	spread = _target
	_needed = [2 * spread, 2 * spread + 1]
	_refresh_tabs()
	spread_changed.emit(spread)


## 手拖着翻：dir = +1 往后（拖右页往左）/ -1 往前。到头了返回 false
func drag_begin(dir: int) -> bool:
	if busy():
		_finish_flips()
	var m := spread + dir
	if m < 0 or m >= spread_count():
		return false
	flip_to(m, false)
	var f: Dictionary = _flips[0]
	f["manual"] = true
	f["want"] = 0.0
	f["delay"] = 0.0
	return true


## 拖了多少（0 = 没动，1 = 翻过去了）
func drag_set(frac: float) -> void:
	if _flips.is_empty() or not bool(_flips[0]["manual"]):
		return
	_flips[0]["want"] = clampf(frac, 0.0, 1.0)


## 松手：commit = 翻过去，否则落回原处
func drag_end(commit: bool) -> void:
	if _flips.is_empty() or not bool(_flips[0]["manual"]):
		return
	var f: Dictionary = _flips[0]
	var lf: Leaf = f["leaf"]
	f["manual"] = false
	var from := float(f["from"])
	var to := float(f["to"])
	var cur := lf.turn
	if not commit:
		# 落回去：这一页原样躺回原处，翻完后还是原来那个对开
		f["to"] = from
		f["cancel"] = true
		to = from
	f["from"] = cur
	f["t"] = 0.0
	f["delay"] = 0.0
	f["dur"] = maxf(0.16, 0.5 * absf(to - cur))
	f["ease_out"] = true


func _tick_flips(dt: float) -> void:
	if _flips.is_empty():
		return
	var all_done := true
	for f: Dictionary in _flips:
		var lf: Leaf = f["leaf"]
		if bool(f["manual"]):
			var from := float(f["from"])
			var to := float(f["to"])
			var want := lerpf(from, to, float(f["want"]))
			lf.turn = lerpf(lf.turn, want, 1.0 - exp(-22.0 * dt))
			all_done = false
			if not bool(f["started"]):
				f["started"] = true
				leaf_sound.emit("start", 0, 1)
		else:
			f["t"] = float(f["t"]) + dt
			var u := clampf((float(f["t"]) - float(f["delay"])) / float(f["dur"]), 0.0, 1.0)
			if u > 0.0 and not bool(f["started"]):
				f["started"] = true
				leaf_sound.emit("start", int(f["i"]), int(f["n"]))
			var e := 1.0 - pow(1.0 - u, 3.0) if bool(f.get("ease_out", false)) else (u * u * (3.0 - 2.0 * u))
			lf.turn = lerpf(float(f["from"]), float(f["to"]), e)
			if u < 1.0:
				all_done = false
			elif not bool(f["landed"]):
				f["landed"] = true
				leaf_sound.emit("land", int(f["i"]), int(f["n"]))
	if all_done:
		var cancel := bool(_flips[0].get("cancel", false))
		_flips.clear()
		if cancel:
			# 没翻过去：回到原来的对开（新垫的那张不要了）
			_target = spread
			var keep: Array = [_L, _R]
			for lf3: Leaf in _leaves.duplicate():
				if not keep.has(lf3):
					_free_leaf(lf3)
			_new_L = null
			_new_R = null
			_L.b0 = 0.0
			_L.b1 = 0.0
			_R.b0 = 0.0
			_R.b1 = 0.0
			_needed = [2 * spread, 2 * spread + 1]
			_refresh_tabs()
		else:
			_settle()


func _tick_leaves(dt: float) -> void:
	var goal := float(_target)
	_sp_f = lerpf(_sp_f, goal, 1.0 - exp(-5.0 * dt))
	var hh := _heights(_sp_f)
	_hR = hh.x
	_hL = hh.y
	# 正在翻的纸落在两边那页上的影
	var lo := 2.0
	var hi := -1.0
	for lf: Leaf in _leaves:
		var v := (lf.turn - lf.prev) / maxf(dt, 0.001)
		lf.prev = lf.turn
		var moving := lf.turn > 0.002 and lf.turn < 0.998
		var want := clampf(-v * 0.42, -1.25, 1.25) if moving else 0.0
		lf.bend = lerpf(lf.bend, want, 1.0 - exp(-13.0 * dt))
		lf.skew = lerpf(lf.skew, clampf(v * 0.3, -0.42, 0.42) if moving else 0.0, 1.0 - exp(-10.0 * dt))
		if moving:
			lo = minf(lo, lf.turn)
			hi = maxf(hi, lf.turn)
	for lf2: Leaf in _leaves:
		var sh := Vector2.ZERO
		if lf2.turn <= 0.002 and lo < 1.5:
			var a := lo * PI
			sh = Vector2(clampf(W * cos(a) + W * sin(a) * 0.95, 0.0, W * 1.5), 0.4 * smoothstep(0.0, 0.12, lo) * (1.0 - smoothstep(0.55, 0.98, lo)))
		elif lf2.turn >= 0.998 and hi > -0.5:
			var a2 := (1.0 - hi) * PI
			sh = Vector2(clampf(W * cos(a2) - W * sin(a2) * 0.5, 0.0, W * 1.5), 0.3 * smoothstep(0.0, 0.12, 1.0 - hi) * (1.0 - smoothstep(0.5, 0.95, 1.0 - hi)))
		lf2.mat.set_shader_parameter("sh", sh)
		for co: CardObj in lf2.cards:
			if co.ent != 0:
				continue      # 入册中的卡：高度 / 亮度归 _tick_entry 管
			var on := co.id == _hover_id and _ins_state == "" and _flips.is_empty()
			co.lift = lerpf(co.lift, 0.06 if on else LIFT, 1.0 - exp(-12.0 * dt))
			co.hot = lerpf(co.hot, 1.0 if on else 0.0, 1.0 - exp(-10.0 * dt))
		_push_leaf(lf2)
	for i in _blk_mat.size():
		(_blk_mat[i] as ShaderMaterial).set_shader_parameter("hh", (_hR if i == 0 else _hL) + 0.004)


func _tick_tabs(dt: float) -> void:
	var cur := tier_of_spread(_target)
	for t in _tabs.size():
		var tb: Dictionary = _tabs[t]
		var on := t == cur
		tb["out"] = lerpf(float(tb["out"]), 1.0 if on else 0.0, 1.0 - exp(-9.0 * dt))
		tb["hot"] = lerpf(float(tb["hot"]), 1.0 if t == _hover_tab else 0.0, 1.0 - exp(-12.0 * dt))
		var o := float(tb["out"])
		var mi: MeshInstance3D = tb["mi"]
		var x := -W - 0.2 - 0.2 * o - 0.05 * float(tb["hot"])
		# 压得很平、很低：书翻在扉页时左边那叠纸只有 H_MIN 厚，原来翘着摆（0.05 弧度、最高 0.078）里头那一截会从纸面上戳出来（用户：「左侧的页签有穿帮」）
		mi.transform = Transform3D(Basis(Vector3(0, 0, 1), 0.012), Vector3(x, 0.014 + 0.007 * float(t), float(tb["z"])))
		(tb["mat"] as ShaderMaterial).set_shader_parameter("sel", o)
		(tb["mat"] as ShaderMaterial).set_shader_parameter("hot", float(tb["hot"]))


## 卡的图集：内容变了就重画；平时桌面每帧画（卡上的火 / 流光是活的），手机档隔几帧
func _tick_atlas() -> void:
	var live := false
	for rt: FaceRT in _rts:
		var need := _needed.has(rt.face)
		for c: Control in rt.cards:
			var on := need and bool(c.get_meta("on", false))
			c.visible = on
			live = live or on
	if _atlas_dirty > 0:
		_atlas_dirty -= 1
		_atlas.render_target_update_mode = SubViewport.UPDATE_ONCE
	elif live and ins_k < 0.98 and _frame % (5 if lite else 2) == 0:
		_atlas.render_target_update_mode = SubViewport.UPDATE_ONCE


# ====================================================================
# 镜头 / 投影
# ====================================================================

func layout_stage(us: Vector2, rect: Rect2) -> void:
	size = us
	content = rect
	if _view == null:
		return
	_view.size = us
	if _view2 != null:
		_view2.size = us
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
	if _vp2 != null and _vp2.size != want:
		_vp2.size = want
	_pm.set_shader_parameter("aspect", us.x / maxf(us.y, 1.0))
	_pm.set_shader_parameter("px", Vector2(1.0 / maxf(us.x, 1.0), 1.0 / maxf(us.y, 1.0)))
	if built:
		_fit_cam()


func _cam_xf(d: float, look: Vector3, pitch_deg: float) -> Transform3D:
	var p := deg_to_rad(pitch_deg)
	var pos := look + Vector3(0.0, sin(p), cos(p)) * d
	return Transform3D(Basis.looking_at(look - pos, Vector3(0, 1, 0)), pos)


func _proj(xf: Transform3D, w: Vector3) -> Vector2:
	var v := xf.affine_inverse() * w
	var th := tan(deg_to_rad(FOV) * 0.5)
	var asp := size.x / maxf(size.y, 1.0)
	var z := maxf(-v.z, 0.01)
	return Vector2((v.x / z / (th * asp) * 0.5 + 0.5) * size.x, (0.5 - v.y / z / th * 0.5) * size.y)


## 把整本书（连左边的书签）框进页给的那块区域里
func _fit_cam() -> void:
	if size.x < 10.0 or size.y < 10.0:
		return
	var pts: Array = []
	for x: float in [-W - 0.9, W + 0.42]:
		for z: float in [-H * 0.5 - 0.2, H * 0.5 + 0.2]:
			pts.append(Vector3(x, 0.0, z))
			pts.append(Vector3(x, BOOK_Y + H_MIN + H_SPAN, z))
	var touch := shell != null and bool(shell.get("touch"))
	_pitch = 67.0 if touch else 62.0
	# 书可以伸到顶栏 / 页签底下一点（顶栏只有两头有东西，页签只压到封皮的边）；触屏屏幕矮，多伸一些
	var allow := content.grow_individual(-14.0, 44.0 if touch else 10.0, -14.0, 22.0 if touch else 0.0)
	var d := 12.0
	var look := Vector3(-0.2, 0.2, 0.1)
	for _i in 5:
		var xf := _cam_xf(d, look, _pitch)
		var bb := Rect2(_proj(xf, pts[0]), Vector2.ZERO)
		for p: Vector3 in pts:
			bb = bb.expand(_proj(xf, p))
		var s := maxf(bb.size.x / allow.size.x, bb.size.y / allow.size.y)
		d *= s
		var wpp := 2.0 * d * tan(deg_to_rad(FOV) * 0.5) / size.y
		var delta := (allow.get_center() - bb.get_center()) / s
		look -= xf.basis.x * delta.x * wpp
		look += xf.basis.y * delta.y * wpp
	_cam_d = d
	_cam_look = look
	_cam_rest = _cam_xf(d, look, _pitch)


func _apply_cam(dt: float) -> void:
	# 亮相时镜头从远一点、平一点的地方落到位，之后就不动了。
	# （原来镜头跟着指针 / 自己慢慢漂，看着像书在晃——2026-11-30 用户：「书现在会晃动，我不需要给书加这种效果」）
	_intro = minf(_intro + dt / 1.1, 1.0) if shown else 0.0
	var e := 1.0 - pow(1.0 - _intro, 3.0)
	var xf := _cam_xf(_cam_d * lerpf(1.26, 1.0, e), _cam_look + Vector3(0.0, 0.0, lerpf(0.9, 0.0, e)), lerpf(_pitch - 15.0, _pitch, e))
	# 把玩一张卡时才有视差（用户：「预览卡片的时候，那种3D视差的感觉怎么没了」——去掉书的晃动时连这个一起拿掉了）：
	# 卡钉在屏幕上不动，镜头绕着它挪一点，后面的书跟着错开，纵深就出来了。有指针 = 跟指针；触屏 / 正拖着转 = 跟卡转过去的角度（转卡时背景跟着错位）
	var want := Vector2.ZERO
	if ins_k > 0.001:
		var pointer := shell != null and not bool(shell.get("touch")) and size.x > 1.0 and not _ins_held
		if pointer:
			want = ((ptr if ptr.x >= 0.0 else size * 0.5) / size - Vector2(0.5, 0.5)).clamp(Vector2(-0.6, -0.6), Vector2(0.6, 0.6)) * 1.6
		else:
			want = Vector2(sin(_ins_yaw) * 0.6 + sin(_T * 0.9) * 0.22, clampf(_ins_pitch, -0.8, 0.8) * 0.7 + cos(_T * 0.7) * 0.14)
		want *= ins_k
	_par = _par.lerp(want, 1.0 - exp(-5.0 * dt))
	if _par.length_squared() > 0.0000001:
		xf.origin += xf.basis.x * _par.x * 0.5 + xf.basis.y * -_par.y * 0.32
		xf = Transform3D(Basis.looking_at(_cam_look - xf.origin, Vector3(0, 1, 0)), xf.origin)
	_cam.transform = xf
	if _cam2 != null:
		_cam2.transform = xf


## 世界点 → 这个控件里的坐标
func to_ui(w: Vector3) -> Vector2:
	return _proj(_cam.transform, w)


func _ray(p: Vector2) -> Array:
	var th := tan(deg_to_rad(FOV) * 0.5)
	var asp := size.x / maxf(size.y, 1.0)
	var nx := (p.x / size.x - 0.5) * 2.0
	var ny := (0.5 - p.y / size.y) * 2.0
	var dir := (_cam.transform.basis * Vector3(nx * th * asp, ny * th, -1.0)).normalized()
	return [_cam.transform.origin, dir]


## 页上的一点落在摊开的书的哪儿：{side 0 左 1 右, px 这一页贴图里的坐标}；没落在书上 = {}
func _page_hit(p: Vector2) -> Dictionary:
	var r := _ray(p)
	var o: Vector3 = r[0]
	var dir: Vector3 = r[1]
	if dir.y > -0.01:
		return {}
	var side := 1
	var hit := Vector3.ZERO
	for _i in 2:
		var y := BOOK_Y + (_hR if side == 1 else _hL) + LIFT
		hit = o + dir * ((y - o.y) / dir.y)
		side = 1 if hit.x >= 0.0 else 0
	if absf(hit.x) > W or absf(hit.z) > H * 0.5:
		return {}
	var px := Vector2(hit.x * PX if side == 1 else Art.PW + hit.x * PX, (hit.z + H * 0.5) * PX)
	return {"side": side, "px": px}


## 点到了什么：{kind: card / slot（没得到的那格）/ toc（目录的一行）, id, tier, spread}；什么都没点到 = {}
func pick(p: Vector2) -> Dictionary:
	if not built or busy():
		return {}
	var h := _page_hit(p)
	if h.is_empty():
		return {}
	var spec: Dictionary = faces[2 * spread + int(h["side"])]
	var px: Vector2 = h["px"]
	for sl: Dictionary in spec.get("slots", []):
		if (sl["rect"] as Rect2).grow(10.0).has_point(px):
			return {"kind": "card" if bool(sl["owned"]) else "slot", "id": str(sl["id"])}
	for row: Dictionary in spec.get("rows", []):
		if (row["rect"] as Rect2).has_point(px):
			return {"kind": "toc", "tier": int(row["tier"]), "spread": int(row["spread"])}
	return {"kind": "page", "side": int(h["side"])}


## 指针指着哪张卡（桌面：卡抬起来一点）
func hover(p: Vector2) -> void:
	var id := ""
	if built and not busy() and _ins_state == "" and p.x >= 0.0:
		var h := pick(p)
		if str(h.get("kind", "")) == "card":
			id = str(h["id"])
	_hover_id = id


func hover_tab(t: int) -> void:
	_hover_tab = t


## 第 t 条书签在页上的框（给页摆点击区）
func tab_rect(t: int) -> Rect2:
	if t < 0 or t >= _tabs.size() or not built:
		return Rect2()
	var mi: MeshInstance3D = _tabs[t]["mi"]
	var xf := _book.transform * mi.transform
	var bb := Rect2(to_ui(xf * Vector3(-0.48, 0, -0.3)), Vector2.ZERO)
	for c: Vector3 in [Vector3(0.1, 0, -0.3), Vector3(0.1, 0, 0.3), Vector3(-0.48, 0, 0.3)]:
		bb = bb.expand(to_ui(xf * c))
	return bb


## 书的外下角（点一下翻页）：dir = +1 右下角 / -1 左下角
func corner_rect(dir: int) -> Rect2:
	if not built:
		return Rect2()
	var x0 := W - 0.75 if dir > 0 else -W
	var y := BOOK_Y + (_hR if dir > 0 else _hL)
	var bb := Rect2(to_ui(Vector3(x0, y, H * 0.5 - 0.7)), Vector2.ZERO)
	for c: Vector3 in [Vector3(x0 + 0.75, y, H * 0.5 - 0.7), Vector3(x0 + 0.75, y, H * 0.5), Vector3(x0, y, H * 0.5)]:
		bb = bb.expand(to_ui(c))
	return bb


## 书在页上占的框（拖着翻页时算拖了多少用）
func book_rect() -> Rect2:
	var bb := Rect2(to_ui(Vector3(-W, BOOK_Y, -H * 0.5)), Vector2.ZERO)
	for c: Vector3 in [Vector3(W, BOOK_Y, -H * 0.5), Vector3(W, BOOK_Y, H * 0.5), Vector3(-W, BOOK_Y, H * 0.5)]:
		bb = bb.expand(to_ui(c))
	return bb


## 这枚传承的卡位在世界里的位置（只认摊开的这个对开）：{ok, xf（卡身的姿态，缩到书里那么大）}
func _slot_xf(id: String) -> Dictionary:
	if not _where.has(id):
		return {"ok": false}
	var w: Dictionary = _where[id]
	var face := int(w["face"])
	if face / 2 != spread:
		return {"ok": false}
	var sl: Dictionary = faces[face]["slots"][int(w["slot"])]
	var r: Rect2 = sl["rect"]
	var c := r.get_center()
	var side := face % 2
	var s := c.x / PX if side == 1 else (Art.PW - c.x) / PX
	var hh := _hR if side == 1 else _hL
	var y := BOOK_Y + 0.006 + hh * (1.0 - exp(-s / GUT)) + LIFT
	var k := r.size.x / PX / INS_W
	return {"ok": true, "xf": Transform3D(Basis.from_scale(Vector3(k, k, k)), Vector3(s if side == 1 else -s, y, c.y / PX - H * 0.5))}


# ====================================================================
# 把玩
# ====================================================================

func inspecting() -> bool:
	return _ins_state != ""


func inspect_id() -> String:
	return _ins_id


## 卡在眼前时摆在页上的哪儿（页按自己的版式给：右边要留给批注）
func set_inspect_at(p: Vector2) -> void:
	_ins_at = p


## 眼前那张卡在页上占的框（页判「点在卡上还是卡外」）
func inspect_rect() -> Rect2:
	if _ins_state == "":
		return Rect2()
	var xf := _ins.transform
	var hw := INS_W * 0.5
	var hh := INS_W * 0.75
	var bb := Rect2(to_ui(xf * Vector3(-hw, 0, -hh)), Vector2.ZERO)
	for c: Vector3 in [Vector3(hw, 0, -hh), Vector3(hw, 0, hh), Vector3(-hw, 0, hh)]:
		bb = bb.expand(to_ui(xf * c))
	return bb


func _ins_load(id: String) -> void:
	_ins_id = id
	if _ins3d != null:
		_ins3d.call("set_card", id)
	else:
		_hi_card.call("set_card", id)
		_hi_card.set("is_new", false)
		_hi_card.queue_redraw()
	var tier := clampi(Defs.tier_of(id), 0, FACE_HOLO.size() - 1)
	_set_back(tier)
	_ins_front.set_shader_parameter("holo", float(FACE_HOLO[tier]) if Store.is_owned(id) else 0.0)


func inspect_open(id: String) -> bool:
	if not built or _ins_state != "" or busy() or not _where.has(id):
		return false
	var sx := _slot_xf(id)
	if not bool(sx["ok"]):
		return false
	_entry_snap(id)
	_ins_load(id)
	_ins_from = sx["xf"]
	_ins_state = "out"
	_ins_yaw = 0.0
	_ins_pitch = 0.0
	_ins_vy = 0.0
	_ins_vp = 0.0
	_ins_spin = 0.0
	_ins_hot = 1.0
	_ins.visible = true
	_view2.visible = true
	if _ins3d != null:
		_ins3d.call("pop_in")          # 从页上起来时还是一张平卡，飞到半路弹成立体（_tick_inspect 里按进度放开）
		_ins3d.set("pop", 0.0)
	else:
		_hi.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp2.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_hover_id = ""
	return true


func inspect_close() -> void:
	if _ins_state == "" or _ins_state == "back":
		return
	_ins_state = "back"
	var sx := _slot_xf(_ins_id)
	if bool(sx["ok"]):
		_ins_from = sx["xf"]


## 拖着转（rel = 手指 / 指针挪了多少，页的单位）
func inspect_drag(rel: Vector2) -> void:
	if _ins_state != "open":
		return
	_ins_held = true
	var k := 0.011
	_ins_yaw -= rel.x * k
	_ins_pitch = clampf(_ins_pitch + rel.y * k * 0.8, -0.95, 0.95)
	var dt := maxf(get_process_delta_time(), 0.004)
	_ins_vy = lerpf(_ins_vy, -rel.x * k / dt, 0.5)
	_ins_vp = lerpf(_ins_vp, rel.y * k * 0.8 / dt, 0.5)


func inspect_release() -> void:
	_ins_held = false


## 点一下卡：转一圈给你看（背面也看一眼）
func inspect_spin() -> void:
	if _ins_state != "open":
		return
	_ins_vy += 15.0
	_ins_hot = 1.0


## 换成另一枚（上一枚 / 下一枚）：眼前这张转过半圈，转到侧面那一下换成新的；书在后面翻到它那页
func inspect_swap(id: String, dir: int) -> void:
	if _ins_state != "open" or id == _ins_id or not _where.has(id) or _ins_spin_dir != 0.0:
		return
	_ins_next = id
	_ins_spin_dir = float(signi(dir)) if dir != 0 else 1.0
	_ins_spin = 0.0
	var sp := spread_of(id)
	if sp != spread:
		flip_to(sp, absi(sp - spread) > 1)


func _tick_inspect(dt: float) -> void:
	var want := 1.0 if (_ins_state == "out" or _ins_state == "open") else 0.0
	if _ins_state == "":
		ins_k = 0.0
	else:
		var sp := 1.0 / 0.46 if want > ins_k else 1.0 / 0.36
		ins_k = move_toward(ins_k, want, dt * sp)
	_pm.set_shader_parameter("focus", smoothstep(0.0, 1.0, ins_k) * (0.9 if lite else 0.82))      # 手机档不虚化，多压暗一点把卡托出来
	_pm.set_shader_parameter("blur", 0.0 if lite else smoothstep(0.0, 1.0, ins_k) * 7.0)
	if _ins_state == "":
		return
	if _ins_state == "out" and ins_k >= 1.0:
		_ins_state = "open"
	if _ins_state == "back" and ins_k <= 0.0:
		var id := _ins_id
		_ins_state = ""
		_ins.visible = false
		_view2.visible = false
		_hi.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_vp2.render_target_update_mode = SubViewport.UPDATE_DISABLED
		# 落回卡位：那张卡亮一下
		for lf: Leaf in _leaves:
			for co: CardObj in lf.cards:
				if co.id == id:
					co.hot = 1.0
					co.lift = 0.05
		_ins_id = ""
		inspect_closed.emit(id)
		return
	# 转：松手后带着惯性，慢慢正回来（转过了半圈就停在背面）
	if not _ins_held:
		_ins_yaw += _ins_vy * dt
		_ins_pitch += _ins_vp * dt
		_ins_vy *= exp(-3.2 * dt)
		_ins_vp *= exp(-5.0 * dt)
		if absf(_ins_vy) < 2.2:
			var rest := roundf(_ins_yaw / PI) * PI
			_ins_yaw = lerpf(_ins_yaw, rest, 1.0 - exp(-4.5 * dt))
			_ins_pitch = lerpf(_ins_pitch, 0.0, 1.0 - exp(-4.5 * dt))
		_ins_pitch = clampf(_ins_pitch, -0.95, 0.95)
	else:
		_ins_vy *= exp(-8.0 * dt)
		_ins_vp *= exp(-8.0 * dt)
	# 换一张：转半圈，过侧面那一下换卡面
	var swap_yaw := 0.0
	if _ins_spin_dir != 0.0:
		var before := _ins_spin
		_ins_spin = minf(_ins_spin + dt / 0.34, 1.0)
		if before < 0.5 and _ins_spin >= 0.5:
			_ins_load(_ins_next)
			_ins_yaw = 0.0
			_ins_pitch = 0.0
			_ins_vy = 0.0
			_ins_hot = 1.0
		var u := _ins_spin
		swap_yaw = (u * PI if u < 0.5 else (u - 1.0) * PI) * _ins_spin_dir
		if _ins_spin >= 1.0:
			_ins_spin_dir = 0.0
			_ins_spin = 0.0
	_ins_hot = maxf(_ins_hot - dt * 1.6, 0.0)
	# 眼前的姿态：正对镜头，在页给的那一点上
	var ct := _cam.transform
	var th := tan(deg_to_rad(FOV) * 0.5)
	var frac := 0.72 * content.size.y / maxf(size.y, 1.0)
	var dist := INS_W * 1.5 / (2.0 * th * frac)
	var r := _ray(_ins_at)
	var fwd := -ct.basis.z
	var pos: Vector3 = (r[0] as Vector3) + (r[1] as Vector3) * (dist / maxf((r[1] as Vector3).dot(fwd), 0.2))
	var face := Basis(ct.basis.x, ct.basis.z, -ct.basis.y)
	# 卡自己也有立体感：有指针时朝指针那边歪过去（箔光跟着走）；触屏没有指针，自己缓缓地摆大一点
	var touch := shell != null and bool(shell.get("touch"))
	var tw := Vector2.ZERO
	if _ins_state == "open" and not _ins_held and not touch and size.y > 1.0:
		tw = (((ptr if ptr.x >= 0.0 else _ins_at) - _ins_at) / (size.y * 0.42)).clamp(Vector2(-1.0, -1.0), Vector2(1.0, 1.0))
	_ins_tilt = _ins_tilt.lerp(tw, 1.0 - exp(-8.0 * dt))
	var idle_y := sin(_T * 0.9) * (0.12 if touch else 0.06)
	var idle_p := cos(_T * 0.7) * (0.07 if touch else 0.04)
	var b := face * Basis(Vector3(1, 0, 0), _ins_pitch + idle_p + _ins_tilt.y * 0.2) * Basis(Vector3(0, 0, 1), _ins_yaw + idle_y + swap_yaw - _ins_tilt.x * 0.3)
	pos += ct.basis.y * sin(_T * 1.3) * 0.02
	var to := Transform3D(b, pos)
	# 从卡位飞出来 / 飞回去
	var e := ins_k * ins_k * (3.0 - 2.0 * ins_k)
	var from := _ins_from
	var k0 := from.basis.get_scale().x
	var q := from.basis.orthonormalized().get_rotation_quaternion().slerp(to.basis.get_rotation_quaternion(), e)
	var mid := from.origin.lerp(to.origin, 0.5) + Vector3(0.0, 1.1, 0.0)
	var p01 := from.origin.lerp(mid, e)
	var p12 := mid.lerp(to.origin, e)
	var sc := lerpf(k0, 1.0, e)
	_ins.transform = Transform3D(Basis(q).scaled(Vector3(sc, sc, sc)), p01.lerp(p12, e))
	if _ins3d != null:
		# 立体卡：离开页面一半路程后弹成立体，往回放时先收平；主灯跟着指针走；点卡 / 换卡那一下亮一亮
		_ins3d.set("pop", 1.0 if (_ins_state == "open" or (_ins_state == "out" and ins_k > 0.5)) else 0.0)
		_ins3d.set("light", _ins_tilt)
		_ins3d.set("hot", _ins_hot)
		_ins3d.call("tick", dt, _cam2.global_position)
	_ins_front.set_shader_parameter("t", _T)
	_ins_front.set_shader_parameter("hot", _ins_hot)
	_ins_back.set_shader_parameter("t", _T)


# ====================================================================
# 新卡入册
# ====================================================================
## 2026-11-30 用户：「补充新卡加入的动画」。新得、还没在书里落过位的卡（Store.is_shelved = false），翻到它那一页、书摊稳了以后一张接一张地演：
##   凝——悬在卡位上方，歪着身子，从卡心往外凝出来（前沿一道本阶颜色的光，刚凝出来的地方还烫着），纸上的影子慢慢出来；
##   落——越落越快，一边摆正、收到原大；
##   印——压进卡托又微微弹起：卡亮一下，本阶的颜色在宣纸上洇开一圈墨晕、淡掉。
## 落位那一下记进存档（下次开书不再演）。演到一半翻页 / 把卡拿出来：已经现身的当场落定，还在排队的留到下次。「新」字小章照旧留到把玩过。

func _ent_col(id: String) -> Vector3:
	if Defs.tier_of(id) > Defs.DRAW_TOP:
		return ENT_APEX
	var c: Color = BACK_PAL[clampi(Defs.tier_of(id), 0, 4)][0]
	return Vector3(c.r, c.g, c.b)


## 还有没入册的新卡时开书该先翻到哪：品阶最高的那一枚所在的对开（同阶取书里靠前的）；没有 = -1
func pending_spread() -> int:
	var best := -1
	var best_t := -1
	for id: Variant in order():
		var s := str(id)
		if Store.is_owned(s) and not Store.is_shelved(s) and Defs.tier_of(s) > best_t:
			best_t = Defs.tier_of(s)
			best = spread_of(s)
	return best


## 现在摊开的这两页上还有几张没演完（等着的 + 在演的）
func entry_left() -> int:
	var n := 0
	for lf: Leaf in _leaves:
		for co: CardObj in lf.cards:
			if co.ent != 0:
				n += 1
	return n


func _entry_end(co: CardObj) -> void:
	co.ent = 0
	co.ent_on = false
	co.a = 1.0
	co.sh_a = 1.0
	co.tilt = 0.0
	co.grow = 1.0
	co.lift = LIFT
	co.mat.set_shader_parameter("ent", 1.0)
	co.mat.render_priority = 0
	if co.rip != null:
		co.rip.queue_free()
		co.rip = null
		co.rip_mat = null
	if not co.landed:
		co.landed = true
		Store.mark_shelved([co.id])


## 要翻页 / 要把卡拿出来了：已经现身的当场落定；还在排队的退回去等下次（also = 这一枚不管排没排到都落定：它要被拿出来了）
func _entry_snap(also := "") -> void:
	for lf: Leaf in _leaves:
		for co: CardObj in lf.cards:
			if co.ent == 2 and not co.ent_on and co.id != also:
				co.ent = 1
			elif co.ent == 2 or (co.ent == 1 and co.id == also):
				_entry_end(co)


func _entry_ripple(lf: Leaf, co: CardObj) -> void:
	co.rip = MeshInstance3D.new()
	co.rip.mesh = _card_mesh
	co.rip_mat = _card_mat(4)
	co.rip_mat.set_shader_parameter("face", co.side)
	# co.slot 的宽高是图集里的整格（卡身 300 × 450 + 四周 30）；墨晕的面片 = 卡身的 2.3 倍
	co.rip_mat.set_shader_parameter("slot", Vector4(co.slot.x, co.slot.y, co.slot.z * Card.W0 / CELL.x * 2.3, co.slot.w * Card.H0 / CELL.y * 2.3))
	co.rip_mat.set_shader_parameter("lift", 0.005)
	co.rip_mat.set_shader_parameter("ent_col", _ent_col(co.id))
	co.rip_mat.set_shader_parameter("ring", 0.0)
	co.rip_mat.render_priority = -1
	co.rip.material_override = co.rip_mat
	co.rip.custom_aabb = co.sh.custom_aabb
	lf.root.add_child(co.rip)


func _tick_entry(dt: float) -> void:
	var still := _flips.is_empty() and _ins_state == "" and _intro >= 1.0
	_idle_t = _idle_t + dt if still else 0.0
	# 书摊稳了：这两页上等着的卡排好队开演
	if _idle_t > 0.28:
		var k := 0
		for lf: Leaf in [_L, _R]:
			if lf == null:
				continue
			for co: CardObj in lf.cards:
				if co.ent == 2 and not co.ent_on:
					k += 1
				elif co.ent == 1:
					co.ent = 2
					co.ent_on = false
					co.ent_t = -ENT_GAP * float(k)
					k += 1
	for lf2: Leaf in _leaves:
		for co2: CardObj in lf2.cards:
			if co2.ent != 2:
				continue
			co2.ent_t += dt
			var t := co2.ent_t
			if t < 0.0:
				continue
			var tier := clampi(Defs.tier_of(co2.id), 0, Defs.TIERS.size() - 1)
			if not co2.ent_on:
				co2.ent_on = true
				co2.mat.render_priority = 1      # 悬在半空时会压到旁边的卡：画在它们上面
				card_entry.emit("start", co2.id, tier)
			var u := clampf(t / ENT_FORM, 0.0, 1.0)
			var v := clampf((t - ENT_FORM) / ENT_FALL, 0.0, 1.0)
			var w := t - ENT_FORM - ENT_FALL
			var fall := v * v * v
			var up := 1.0 - smoothstep(0.0, 1.0, v)
			co2.a = 1.0
			co2.sh_a = smoothstep(0.05, 0.7, u)
			co2.mat.set_shader_parameter("ent", u * (2.0 - u) if u < 1.0 else 1.0)
			co2.lift = lerpf(ENT_HI + 0.03 * sin(t * 4.6), LIFT, fall)
			co2.tilt = (0.44 - 0.26 * smoothstep(0.0, 1.0, u) + 0.05 * sin(t * 3.7 + 0.6)) * up * co2.side
			co2.grow = lerpf(1.12, 1.0, fall)
			if w < 0.0:
				continue
			if not co2.landed:
				co2.landed = true
				co2.hot = 1.0
				co2.mat.render_priority = 0
				_entry_ripple(lf2, co2)
				Store.mark_shelved([co2.id])
				card_entry.emit("land", co2.id, tier)
			# 压进卡托，又微微弹起来
			co2.lift = LIFT * (1.0 - 0.7 * exp(-w * 16.0)) + 0.022 * exp(-w * 7.0) * sin(w * 20.0)
			co2.grow = 1.0 + 0.035 * exp(-w * 11.0)
			co2.tilt = 0.0
			co2.hot = maxf(co2.hot - dt * 1.5, 0.0)
			if co2.rip_mat != null:
				var r := clampf(w / ENT_RING, 0.0, 1.0)
				co2.rip_mat.set_shader_parameter("ring", 1.0 - (1.0 - r) * (1.0 - r))
			if w >= ENT_RING:
				_entry_end(co2)


# ====================================================================
# 每帧
# ====================================================================

func _process(dt: float) -> void:
	if not built:
		return
	dt = minf(dt, 0.05)
	_T += dt
	_frame += 1
	if shown and reveal < 1.0:
		reveal = minf(reveal + dt / 0.55, 1.0)
		_pm.set_shader_parameter("scene_k", reveal * reveal * (3.0 - 2.0 * reveal))
	_apply_cam(dt)
	_tick_flips(dt)
	_tick_entry(dt)
	_tick_leaves(dt)
	_tick_tabs(dt)
	_tick_inspect(dt)
	_tick_atlas()


## 存档变了（绑定 / 新得 / 「新」消掉）：重排内容、重画现在摊开的两面、书签
func refresh() -> void:
	if not built:
		return
	if busy():
		_finish_flips()
	_build_faces()
	for rt: FaceRT in _rts:
		rt.face = -1
	_set_spread_now(spread)
	_refresh_tabs()
	if _ins_state != "":
		_hi_card.call("sync_store")
		_hi_card.set("is_new", false)
		_hi_card.queue_redraw()
