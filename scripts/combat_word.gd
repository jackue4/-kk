extends Node3D
## 战斗字（弹反 / 破防 / 斩 / 架势崩溃 / 被弹开）：取代原来屏幕中部的平面 banner，
## 用技能题字（skill_calligraphy.gd）同一套发光毛笔字做法——SubViewport 里用行楷写好字，贴到几层面片上
## （skill_calligraphy.gdshader：后几层压暗错开叠出字身厚度、一层加色外发光、最前一层 HDR 近白字面）——
## 立在角色身边的场景空间里。和技能题字不同的是节奏与冲击：
## · 一行横排、字字错落；整组正对出字那一刻的镜头再侧转一点（看得出字身厚度），之后固定在世界里；
## · 从 1+SLAM 倍大小、离镜头更近处猛砸回原位（T_SLAM 内加速落下），落定瞬间身后炸开光环、
##   一圈放射状光线、一闪点光，字身短促震颤；笔势极快地写出（全句约 0.2s）；
## · 停留到 T_HOLD 后噪声消散、边缘烧成主色、光丝上飘；
## · 关掉深度测试，永远盖在角色、剑光之上，不会被身体挡住。
## 时间按真实时间走（不受顿帧 / 慢动作影响）。同一时间通常只留一个：新字出来时旧字立即消散；
## 但若旧字还在砸落 / 书写（STACK 秒内，如弹反当帧又破防），新字叠在旧字上方，两个都看得到。
## 故意不写 class_name：用 preload 引用。

const Calligraphy := preload("res://scripts/skill_calligraphy.gd")
const Banner := preload("res://scripts/realm_banner.gd")
const PX := 200             # 贴图里的字号
const CELL := 1.1           # 字格 = 字号 × CELL
const STEP := Vector2(0.84, 0.16)  # 横排：下一个字相对上一个右移、略下沉（按字格）
const PAD := 40.0
const CHAR_H := 1.2         # 场景里一个字格多高（米）
const LAYERS := 4           # 字身厚度层数
const THICK := 0.16         # 字身厚度（米）
const TURN := 0.3           # 正对镜头之后再侧转的角度（露出厚度）
const ROLL := 0.07          # 整行微微倾斜
const T_CHAR0 := 0.02
const T_GAP := 0.05
const T_WRITE := 0.1
const T_SLAM := 0.11        # 砸落用时
const SLAM := 1.3           # 砸落起始放大倍数 = 1 + SLAM
const SLAM_NEAR := 1.4      # 砸落起点离镜头更近多少米
const T_HOLD := 1.3
const INK := Color(0.035, 0.03, 0.04)  # 墨晕 / 字身厚度压暗用的墨色
const T_OUT := 0.45
const STACK := 0.35
## 2026-12-03 灵阶批 B 报的：冲刺类技能冲出去好几米，招名留在出招点、镜头追上来贴着它 → 糊半屏。
## 离镜头 NEAR_HIDE 米以内完全隐去、NEAR_FULL 米以外照常（中间渐变）；招名还能跟着出招的人走（pop 的 follow）
const NEAR_HIDE := 2.2
const NEAR_FULL := 4.5

static var _font: Font
static var _shaders: Array[Shader] = []  # [字身 / 字面, 外发光]：题字 shader 关掉深度测试的版本
static var _current = null
static var _side := 1.0                   # 侧转方向，每次换边
## 黑场把字形收成 RG8；游玩中的冷词临时直用视口贴图，避免 GPU 同步卡住战斗。
class Sheet:
	extends RefCounted

	var text: String
	var owner_id: int
	var size: Vector2
	var cell: float
	var rects: Array[Rect2] = []
	var cells := PackedVector4Array()
	var vp: SubViewport
	var tex: Texture2D
	var read_after := 0
	var users: Array[WeakRef] = []


const SHEET_MAX := 40
# 给五个连续的冷词留出制图位，也限制过渡帧里尚未释放的视口总数。
const VIEWPORT_MAX := 5
static var _sheets: Dictionary[String, Sheet] = {}
static var _sheet_order: Array[String] = []
static var _pending: Array[Sheet] = []
static var _bake_frame := 0
static var _prewarm_words: Array[String] = []
static var _prewarm_owner := 0
static var _deferred_pop: Callable
static var _deferred_text := ""
static var _deferred_owner := 0
## 手机档（Vfx.lite）：字贴图分辨率打六折、字身厚度少叠两层（近处七层半透明面片很吃填充率）

var _t := 0.0
var _col := Color.WHITE
var _n := 0
var _sc := 1.0
var _text := ""                            # 写的是哪几个字（同一句不连着重复砸，见 pop）
var _mats: Array[ShaderMaterial] = []
var _root: Node3D
var _rest := Vector3.ZERO
var _to_cam := Vector3.BACK
var _centers: Array[Vector3] = []
var _size := Vector2.ONE                  # 面片尺寸（米）
var _done := 0
var _landed := false
var _scattered := false
var _follow: WeakRef = null              # 跟着谁走（pop 的 follow；null = 钉在原地）
var _foff := Vector3.ZERO


## 在 anchor 处立起 3D 战斗字 text（不含空格），col 为主色，size_k 整体放大（"斩"这类单字用大一号）
static func pop(text: String, anchor: Vector3, col: Color, size_k := 1.0, follow: Node3D = null) -> Node3D:
	text = text.replace(" ", "")
	# 视口要挂到在树中的特效根，才能收到完整的绘制帧。
	if text.is_empty() or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return null
	var host := Vfx.root
	var key := text.left(4)
	var sh := _sheet(key, host, true)
	if sh == null:
		# 五张都在显示时保住正在播的字；只保留最新待播请求，避免过载后补播一串旧反馈。
		var target: WeakRef = weakref(follow) if is_instance_valid(follow) else null
		var offset := anchor - follow.global_position if target != null else Vector3.ZERO
		_deferred_text = key
		_deferred_owner = host.get_instance_id()
		_deferred_pop = func(ready: Sheet) -> void:
			var who := target.get_ref() as Node3D if target != null else null
			var pos := who.global_position + offset if is_instance_valid(who) and who.is_inside_tree() else anchor
			_spawn(text, pos, col, size_k, who, ready)
		return null
	# 同词已成功显示就撤掉它的待播请求，普通缓存命中仍让之前的冷词继续排队。
	if _deferred_pop.is_valid() and _deferred_text == key and _deferred_owner == host.get_instance_id():
		_deferred_pop = Callable()
	return _spawn(text, anchor, col, size_k, follow, sh)


static func _spawn(text: String, anchor: Vector3, col: Color, size_k: float, follow: Node3D, sh: Sheet) -> Node3D:
	# 2026-12-08 用户截图里「架势崩溃」一口气砸了五遍连成一串：同一事件一帧内 / 连着几帧报了好几次，
	# 每次都按「旧字还在砸落」往旁边并排。同一句字还在场上（没到消散）就不再砸新的
	if is_instance_valid(_current) and _current._text == text and _current._t < T_HOLD:
		return _current
	if is_instance_valid(_current):
		if _current._t < STACK:
			# 旧字还在砸落 / 书写：两个字左右错开并排（旧字往镜头左侧让，新字落在右侧略低），都看得到
			var cam := Vfx.root.get_viewport().get_camera_3d()
			var right := cam.global_basis.x if cam != null else Vector3.RIGHT
			right = Vector3(right.x, 0.0, right.z).normalized()
			var wn := CHAR_H * size_k * (1.0 + STEP.x * (text.length() - 1))
			var shift := (float(_current._size.x) + wn) * 0.42
			var old: Node3D = _current
			if old._follow != null:
				old._foff -= right * shift      # 跟人走的字：直接挪相对量（补间会被每帧的跟随盖掉）
			old.create_tween().tween_property(old, "global_position", old.global_position - right * shift, 0.12) \
					.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			anchor = old.global_position + right * shift + Vector3.DOWN * 0.3
		else:
			_current.hurry()
	var w := new()
	w._sc = size_k
	w._text = text
	Vfx.root.add_child(w)
	w._setup(sh, anchor, col)
	if follow != null and is_instance_valid(follow):
		w._follow = weakref(follow)
		w._foff = w.global_position - follow.global_position
	_current = w
	return w


static func _shader(glow: bool) -> Shader:
	if _shaders.is_empty():
		for g: bool in [false, true]:
			var s := Shader.new()
			var code := Calligraphy.SHADER.code.replace("depth_draw_never", "depth_draw_never, depth_test_disabled")
			s.code = code.replace("blend_mix", "blend_add") if g else code
			_shaders.append(s)
	return _shaders[1 if glow else 0]


## 第一次用到就提交字形，供正在播的字立刻取视口贴图；画完才能脱离视口。
static func _sheet(text: String, host: Node3D, for_pop := false) -> Sheet:
	if _sheets.has(text):
		return _sheets[text]
	if _pending.size() >= VIEWPORT_MAX:
		# 游玩时实际出字优先于预约，黑场交给正常读回腾位。等释放完成再建，防止同帧越过上限。
		if for_pop and not _covered(host):
			for sh in _pending:
				if not sh.vp.is_queued_for_deletion() and not _has_users(sh):
					_forget(sh)
					_retire(sh)
					break
		return null
	if _font == null:
		_font = Banner._load_font()
	var sh := Sheet.new()
	sh.text = text
	sh.owner_id = host.get_instance_id()
	# 字贴图沿用原来特效根节点的生命周期，根节点退树时释放它名下的缓存和排队项。
	var cleanup := _drop_owner.bind(sh.owner_id)
	if not host.tree_exited.is_connected(cleanup):
		host.tree_exited.connect(cleanup, CONNECT_ONE_SHOT)

	var n := text.length()
	var k0 := 0.6 if Vfx.lite else 1.0
	var px := int(float(PX) * k0)
	var pad := PAD * k0
	var cell := float(px) * CELL
	var size := Vector2(cell * (1.0 + STEP.x * (n - 1)), cell * (1.0 + STEP.y * (n - 1))) + Vector2.ONE * pad * 2.0
	sh.size = size
	sh.cell = cell
	var vp := SubViewport.new()
	vp.size = Vector2i(ceili(size.x), ceili(size.y))
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	host.add_child(vp)
	sh.vp = vp
	sh.tex = vp.get_texture()

	var rots := PackedFloat32Array()
	for k in 4:
		if k < n:
			var p := Vector2(pad, pad) + STEP * cell * float(k) + Vector2(randf_range(-8.0, 8.0), randf_range(-10.0, 10.0)) * k0
			var r := Rect2(p, Vector2(cell, cell))
			sh.rects.append(r)
			rots.append(randf_range(-0.14, 0.08))
			sh.cells.append(Vector4(r.position.x / size.x, r.position.y / size.y, r.size.x / size.x, r.size.y / size.y))
		else:
			sh.cells.append(Vector4(0.0, 0.0, 1.0, 1.0))
	var cv := Control.new()
	cv.size = size
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vp.add_child(cv)
	var font := _font
	var outline := int(24.0 * k0)
	cv.draw.connect(func() -> void:
		var base := (font.get_ascent(px) - font.get_descent(px)) * 0.5
		for k in n:
			cv.draw_set_transform(sh.rects[k].get_center(), rots[k], Vector2.ONE)
			var p := Vector2(-cell * 0.5, base)
			cv.draw_string_outline(font, p, text[k], HORIZONTAL_ALIGNMENT_CENTER, cell, px, outline, Color(0.0, 1.0, 0.0))
			cv.draw_string(font, p, text[k], HORIZONTAL_ALIGNMENT_CENTER, cell, px, Color(1.0, 1.0, 0.0))
		cv.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# 留出一轮完整渲染，防止有独立渲染线程时误收上一帧迟到的完成信号。
		sh.read_after = _bake_frame + 2)

	_sheets[text] = sh
	_sheet_order.append(text)
	_pending.append(sh)
	if _sheet_order.size() > SHEET_MAX:
		var old: String = _sheet_order.pop_front()
		var evicted: Sheet = _sheets[old]
		_sheets.erase(old)
		# 被淘汰的成品交给引用计数回收；还在显示的临时贴图须等材质切换后再释放。
		if is_instance_valid(evicted.vp) and not _has_users(evicted):
			_retire(evicted)
	_connect_pump()
	return sh


static func _connect_pump() -> void:
	if not RenderingServer.frame_post_draw.is_connected(_bake_step):
		RenderingServer.frame_post_draw.connect(_bake_step)


static func _covered(host: Node3D) -> bool:
	var scene := host.get_parent()
	if scene == null or not "level_ui" in scene:
		# 独立场景显式调用 prewarm() 时由调用方负责遮罩；主场景每帧核对实际遮挡状态。
		return _prewarm_owner == host.get_instance_id()
	var ui := scene.get("level_ui") as CanvasLayer
	var fade := ui.get("_fade") as ColorRect if is_instance_valid(ui) else null
	if is_instance_valid(fade) and fade.is_visible_in_tree() and fade.color.a >= 1.0:
		return true
	return false


static var _bake_dark := false


static func _bake_step() -> void:
	_bake_frame += 1
	# PF-182：有字待烘时这里一直挂着，局内等下一次黑幕可能要好几分钟。上次没盖黑就每四帧看一次
	if not _bake_dark and _bake_frame & 3 != 0:
		return
	var host := Vfx.root
	var covered := is_instance_valid(host) and host.is_inside_tree() and not host.is_queued_for_deletion() and _covered(host)
	_bake_dark = covered
	if covered:
		# 退场到一半就暂停读回；黑场只用现有帧，每帧最多同步一张，不阻塞转场结束。
		for sh in _pending:
			if sh.owner_id == host.get_instance_id() and sh.read_after > 0 and sh.read_after <= _bake_frame and not sh.vp.is_queued_for_deletion():
				_readback(sh)
				break

		if _prewarm_owner == host.get_instance_id():
			# 已由实际出字生成的词直接跳过，留出这帧唯一的预热建图机会。
			while not _prewarm_words.is_empty():
				var text := _prewarm_words.front() as String
				if _sheets.has(text):
					_prewarm_words.pop_front()
					continue
				if _sheet(text, host) != null:
					_prewarm_words.pop_front()
				break
			if _prewarm_words.is_empty() and _pending.is_empty():
				_prewarm_owner = 0
	if _pending.is_empty() and (_prewarm_words.is_empty() or not covered):
		RenderingServer.frame_post_draw.disconnect(_bake_step)


static func _readback(sh: Sheet) -> void:
	var vp := sh.vp
	if not is_instance_valid(vp) or not vp.is_inside_tree() or vp.is_queued_for_deletion():
		return
	var img := sh.tex.get_image()
	if img == null or img.is_empty():
		# 读回失败时让已出场的字播完，并允许这个词下次重新制图。
		push_warning("战斗字贴图读回失败：" + sh.text)
		sh.read_after = -1
		_forget(sh)
		for user in sh.users:
			var word := user.get_ref() as Node3D
			if word != null and word.is_inside_tree():
				word.tree_exited.connect(_release_if_unused.bind(sh), CONNECT_ONE_SHOT)
		_release_if_unused(sh)
		return
	# 题字着色器只读 R（字芯）和 G（描边），RG8 保留这两个遮罩并把每像素从 4 字节降到 2 字节。
	img.convert(Image.FORMAT_RG8)
	sh.tex = ImageTexture.create_from_image(img)
	for user in sh.users:
		var word = user.get_ref()
		if is_instance_valid(word) and word.is_inside_tree():
			for mat: ShaderMaterial in word._mats:
				mat.set_shader_parameter("tex", sh.tex)
	sh.users.clear()
	_retire(sh)


static func _forget(sh: Sheet) -> void:
	if _sheets.get(sh.text) == sh:
		_sheets.erase(sh.text)
		_sheet_order.erase(sh.text)


static func _has_users(sh: Sheet) -> bool:
	# 冷词可能跨多场战斗复用，顺手清掉退场的字效引用，避免名单随游玩时间增长。
	for i in range(sh.users.size() - 1, -1, -1):
		var word := sh.users[i].get_ref() as Node3D
		if not is_instance_valid(word) or not word.is_inside_tree():
			sh.users.remove_at(i)
	return not sh.users.is_empty()


static func _retire(sh: Sheet) -> void:
	var vp := sh.vp
	if not is_instance_valid(vp) or vp.is_queued_for_deletion():
		return
	# 把已排队删除的视口也计入上限，直到真正退树才腾出槽。
	vp.tree_exited.connect(func() -> void:
		_pending.erase(sh)
		sh.vp = null, CONNECT_ONE_SHOT)
	vp.queue_free()


static func _release_if_unused(sh: Sheet) -> void:
	if not _has_users(sh):
		_retire(sh)


static func _drop_owner(owner_id: int) -> void:
	if _prewarm_owner == owner_id:
		_prewarm_words.clear()
		_prewarm_owner = 0
	if _deferred_owner == owner_id:
		_deferred_pop = Callable()
		_deferred_owner = 0
	# 倒序删除，连已经淘汰出缓存但仍等待读回的视口一起回收。
	for i in range(_pending.size() - 1, -1, -1):
		var sh := _pending[i]
		if sh.owner_id == owner_id:
			if is_instance_valid(sh.vp):
				sh.vp.queue_free()
			_pending.remove_at(i)
	for i in range(_sheet_order.size() - 1, -1, -1):
		var text := _sheet_order[i]
		if _sheets[text].owner_id == owner_id:
			_sheets.erase(text)
			_sheet_order.remove_at(i)


## 把常用的词先画好（载入黑幕后面调，见 warmup.gd）
const COMMON: Array[String] = ["弹反", "破防", "斩", "架势崩溃", "被弹开", "崩", "挑", "陨", "瞬身追击", "瞬身", "破", "坠",
		"飞剑来袭", "飞剑对波", "溃", "觉醒", "败", "瞬身反击", "追身", "挣脱", "被震开", "受身", "入门", "进阶", "高手", "压制", "被压制", "擒拿", "被擒", "连点挣脱", "挣开", "拳劲对拼", "胜", "瞬身剑诀", "坠星踏", "剑雨灌顶", "弹回"]

static func prewarm() -> void:
	if not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return
	# 复用黑场原有的常用词预算，不把各境界和法诀的低频词全塞进开机预热。
	var cleanup := _drop_owner.bind(Vfx.root.get_instance_id())
	if not Vfx.root.tree_exited.is_connected(cleanup):
		Vfx.root.tree_exited.connect(cleanup, CONNECT_ONE_SHOT)
	_prewarm_owner = Vfx.root.get_instance_id()
	_prewarm_words.assign(COMMON)
	_connect_pump()


## 之后会用到的词（换了境界后的三式剑诀名）：排个队，隔几帧画一张，不挤在同一帧
static var _todo: Array[String] = []

static func queue_words(words: Array) -> void:
	for w: Variant in words:
		var t := str(w).replace(" ", "").left(4)
		if not t.is_empty() and not _sheets.has(t) and not _todo.has(t):
			_todo.append(t)


static func step() -> void:
	if _todo.is_empty() and _prewarm_words.is_empty() and not _deferred_pop.is_valid():
		return
	var host := Vfx.root
	if not is_instance_valid(host) or not host.is_inside_tree() or host.is_queued_for_deletion():
		return
	var queue_frame := Engine.get_process_frames() % 8 == 0
	if _deferred_pop.is_valid() and (_pending.size() < VIEWPORT_MAX or queue_frame):
		if _deferred_owner != host.get_instance_id():
			_deferred_pop = Callable()
		else:
			var sh := _sheet(_deferred_text, host, true)
			if sh != null:
				var spawn := _deferred_pop
				_deferred_pop = Callable()
				spawn.call(sh)
			return
	if not _prewarm_words.is_empty() and _covered(host):
		_connect_pump()
	# 预约词仍每八帧最多制一张；让显示中的词和黑场原有预热先使用视口预算。
	if queue_frame and not _todo.is_empty() and not _covered(host):
		var text := _todo.back() as String
		if _sheet(text, host) != null:
			_todo.pop_back()


## 立即转入消散
func hurry() -> void:
	if _t < T_HOLD:
		_t = T_HOLD
		_done = _n


func _setup(sh: Sheet, anchor: Vector3, col: Color) -> void:
	_col = col
	_n = sh.text.length()
	var cam := get_viewport().get_camera_3d()
	var cam_pos := cam.global_position if cam != null else anchor + Vector3.BACK * 6.0
	var d := cam_pos - anchor
	_to_cam = d.normalized() if d.length_squared() > 1e-4 else Vector3.BACK
	var flat := Vector3(_to_cam.x, 0.0, _to_cam.z)
	flat = flat.normalized() if flat.length_squared() > 1e-4 else Vector3.BACK
	_side = -_side
	var z := (Basis(Vector3.UP, TURN * _side) * flat).normalized()
	_rest = anchor
	global_position = anchor

	var size := sh.size
	var cell := sh.cell
	# 冷词可能反复播放，登记仍在场的使用者，读回时一起切换材质而不重启动画。
	if sh.tex is ViewportTexture:
		_has_users(sh)
		sh.users.append(weakref(self))

	var qm := QuadMesh.new()
	_size = size * (CHAR_H * _sc / cell)
	qm.size = _size
	_root = Node3D.new()
	add_child(_root)
	_root.global_transform = Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z).rotated(z, -ROLL * _side), anchor)
	var layers := 2 if Vfx.lite else LAYERS
	for L0 in range(-1, layers + 2):
		# 手机档只叠最里和最外两层厚度
		var L := L0 if not Vfx.lite or L0 < 1 else (LAYERS - 1 if L0 == 1 else L0 + LAYERS - layers)
		var mat := ShaderMaterial.new()
		mat.shader = _shader(L == LAYERS)
		mat.set_shader_parameter("tex", sh.tex)
		mat.set_shader_parameter("col", _col.lerp(INK, 0.6) if L < LAYERS else _col)
		mat.set_shader_parameter("idx0", 0.0)
		mat.set_shader_parameter("count", _n)
		mat.set_shader_parameter("cells", sh.cells)
		mat.set_shader_parameter("texel", Vector2.ONE / size)
		mat.set_shader_parameter("t_char0", T_CHAR0)
		mat.set_shader_parameter("t_gap", T_GAP)
		mat.set_shader_parameter("t_write", T_WRITE)
		var mi := MeshInstance3D.new()
		mi.mesh = qm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_root.add_child(mi)
		# 不做深度测试，靠 render_priority 定先后：墨晕衬底 → 厚度层由深到浅 → 外发光 → 字面
		if L < 0:
			# 墨晕：外发光同款模糊字形，但用普通混合、染成近黑，浅色场景里也压得住字
			mat.set_shader_parameter("layer", 1)
			mat.set_shader_parameter("col", INK)
			mi.position.z = -THICK * _sc - 0.03
			mi.scale = Vector3.ONE * 1.04
			mat.render_priority = 99
		elif L < LAYERS:
			var dk := 1.0 - float(L) / float(LAYERS - 1)
			mat.set_shader_parameter("layer", 0)
			mat.set_shader_parameter("depth_k", dk)
			mi.position.z = -THICK * _sc * dk
			mat.render_priority = 100 + L
		elif L == LAYERS:
			mat.set_shader_parameter("layer", 1)
			mi.position.z = -0.02
			mat.render_priority = 100 + LAYERS
		else:
			mat.set_shader_parameter("layer", 2)
			mat.render_priority = 101 + LAYERS
		_mats.append(mat)
	for k in _n:
		var c := sh.rects[k].get_center()
		_centers.append(_root.transform * Vector3((c.x / size.x - 0.5) * qm.size.x, (0.5 - c.y / size.y) * qm.size.y, 0.0))
	_place(0.0)


## 摆位（相对 _rest 的局部量都随整组一起动）：砸落 → 震颤 → 缓缓上浮
func _place(t: float) -> void:
	var u := clampf(t / T_SLAM, 0.0, 1.0)
	var e := u * u  # 加速砸下
	var s := 1.0 + SLAM * (1.0 - e)
	var off := _to_cam * SLAM_NEAR * (1.0 - e)
	if u >= 1.0:
		# 落定：先压扁一下再弹回，伴随衰减的抖动
		var k := t - T_SLAM
		s *= 1.0 - 0.08 * exp(-k * 18.0) * cos(k * 40.0)
		var amp := 0.07 * _sc * exp(-k * 14.0)
		off = Vector3(sin(k * 97.0), cos(k * 83.0), 0.0) * amp + Vector3.UP * 0.22 * maxf(k - 0.2, 0.0)
	_root.scale = Vector3.ONE * s
	_root.position = off


func _process(delta: float) -> void:
	var dt := minf(delta / maxf(Engine.time_scale, 0.01), 0.05)
	_t += dt
	var out := clampf((_t - T_HOLD) / T_OUT, 0.0, 1.0)
	if _follow != null:
		var f := _follow.get_ref() as Node3D
		if f != null and f.is_inside_tree():
			global_position = f.global_position + _foff
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		var dd := cam.global_position.distance_to(global_position)
		out = maxf(out, 1.0 - clampf((dd - NEAR_HIDE) / (NEAR_FULL - NEAR_HIDE), 0.0, 1.0))
	for m in _mats:
		m.set_shader_parameter("t", _t)
		m.set_shader_parameter("fade", out)
	_place(_t)
	if not _landed and _t >= T_SLAM:
		_landed = true
		_land()
	while _done < _n and _t >= T_CHAR0 + T_GAP * _done + T_WRITE:
		var c := global_transform * _centers[_done]
		Vfx.glint(c, Color.WHITE.lerp(_col, 0.3), 0.9 * _sc)
		Vfx.ribbon_burst(c, Vector3.UP, Color.WHITE.lerp(_col, 0.5), 6, 6.0, 120.0, 0.55, Vector3(0, -2.0, 0))
		_done += 1
	if not _scattered and _t >= T_HOLD:
		_scattered = true
		for c in _centers:
			Vfx.ribbon_burst(global_transform * c, Vector3.UP, Color.WHITE.lerp(_col, 0.6), 8, 4.5, 150.0, 0.8, Vector3(0, 1.5, 0))
	if _t >= T_HOLD + T_OUT + 0.05:
		if _current == self:
			_current = null
		queue_free()


## 落定那一下：身后光环 + 放射状光线 + 一闪点光
func _land() -> void:
	var c := global_position
	var r := maxf(_size.x, _size.y) * 0.5
	Vfx.halo(c - _to_cam * 0.2, _to_cam, _col, r * 0.75, 0.35)
	Vfx._burst_lines(c, 14, Color.WHITE.lerp(_col, 0.35), r * 0.9, 0.05 * _sc, r * 0.8, 0.26)
	Vfx.flash_light(c + _to_cam * 0.8, _col, 5.0, 6.0 * _sc, 0.3)
