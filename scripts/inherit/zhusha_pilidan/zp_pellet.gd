extends Node3D
## 朱砂霹雳弹（2026-12-02）的一颗弹 / 一颗雷：画面 + 运动（飞弧线 / 粘在人身上跟着走 / 悬停 / 布雷飘到位、上膛、一闪一闪）。
## 本机：kit_zhusha_pilidan.gd 建，判定（粘上谁、引信到点、地雷触发、被闪现甩掉）在 kit 的 _tick 里看这里的状态算；
## 远端（remote = true）：remote_fx 建，只画 —— 飞完就收（粘上由 FX_STICK 另建一颗），粘着的引信烧完再多留 0.35 秒自己收（爆炸由 FX_BOOM 画）。
## 挂 Vfx.root（top_level 世界坐标）。延时回调都认 is_instance_valid。故意不写 class_name。

const ZpFx := preload("res://scripts/inherit/zhusha_pilidan/zp_fx.gd")
const Proj := preload("res://scripts/spell_projectile.gd")

enum S {FLY, STUCK, HOVER, MINE, DEAD}

# ---------- 配置（make 时给）----------
var aw := false
var kind := 0             # 0 朱砂弹 · 1 地雷（带刺）· 2 大雷（觉醒 Z 种的 / 觉醒 R 的巨雷）
var size := 0.42          # 画面直径（米）
var remote := false

# ---------- 状态 ----------
var state := S.HOVER
var age := 0.0
# 飞
var p0 := Vector3.ZERO
var p1 := Vector3.ZERO
var fly_T := 0.5
var fly_t := 0.0
var arc_h := 1.5
var home_wr: WeakRef = null      # 追人（觉醒 E）
var home_k := 0.0
var landed := false              # 飞到头了（本机 kit 看：没粘上人 → 悬停 / 落地）
# 粘
var host_wr: WeakRef = null
var host_off := Vector3.ZERO
var host_last := Vector3.INF     # 上一帧宿主在哪（kit 拿它量宿主的速度：闪现 / 被打飞 = 甩掉）
var _vh := 0.0                   # 宿主速度（平滑过，米 / 秒；kit 写）
# 引信
var fuse := 1.6
var fuse_t := 0.0
var fuse_on := false
# 地雷
var arm := 0.5
var life := 8.0
var trig := -1.0                 # ≥ 0：咔，trig 秒后炸
var seek := false                # 觉醒地雷：飘向最近的敌人
var mine_to := Vector3.ZERO
var mine_from := Vector3.ZERO

# ---------- kit 记账（本机）----------
var dmg := 0.35
var rad := 2.4
var lit := false                 # 已经排进连爆队列 / 炸过了
var cast_id := 0                 # 同一次出手的一批（觉醒地雷的连环、每人吃几颗的上限）
var pull := false                # 觉醒 Z 的大雷：炸的时候把人拽回来
var tag := ""                    # 走查 / 统计用（"e" / "ae" / "mine" / "big"）

var _mesh: MeshInstance3D = null
var _ring: MeshInstance3D = null
var _rmat: ShaderMaterial = null
var _dot: MeshInstance3D = null
var _dmat: ShaderMaterial = null
var _spin := Vector3.ZERO
var _rot := Basis.IDENTITY
var _grow := 0.0


static func make(k: int, a: bool, s: float, is_remote := false) -> Node3D:
	if not ZpFx.ok():
		return null
	var me: Node3D = (load("res://scripts/inherit/zhusha_pilidan/zp_pellet.gd") as GDScript).new()
	me.set("kind", k)
	me.set("aw", a)
	me.set("size", s)
	me.set("remote", is_remote)
	Vfx.root.add_child(me)
	if is_remote:
		_reg(me)
	return me


## 远端画着的弹 / 雷登记一下（远端的爆炸清掉半径里的）
static func _reg(n: Node3D) -> void:
	var arr: Array = Vfx.root.get_meta("zp36_remote", [])
	var keep: Array = []
	for w: Variant in arr:
		var o: Variant = (w as WeakRef).get_ref() if w is WeakRef else null
		if o != null and is_instance_valid(o):
			keep.append(w)
	keep.append(weakref(n))
	Vfx.root.set_meta("zp36_remote", keep)


## 远端：pos 半径 r 里画着的弹 / 雷都收掉（那边已经炸了）
static func clear_remote(pos: Vector3, r: float) -> void:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.has_meta("zp36_remote"):
		return
	for w: Variant in Vfx.root.get_meta("zp36_remote", []):
		var o: Variant = (w as WeakRef).get_ref() if w is WeakRef else null
		if o != null and is_instance_valid(o) and (o as Node3D).global_position.distance_to(pos) <= r + 0.6:
			(o as Node3D).queue_free()


func _ready() -> void:
	top_level = true
	# 大雷要自己一闪一闪（pulse）：用自己的材质，别刷到共用那份上
	_mesh = ZpFx.pellet_node(1 if kind == 1 else 0, aw, size, ZpFx.half_mat(aw, 0.02) if kind == 2 else null)
	add_child(_mesh)
	if kind == 2:
		# 大雷 / 巨雷：本体再压深一档（几米大的一整块亮面在白地上就是一团粉）
		var m2 := _mesh.material_override as ShaderMaterial
		var p := ZpFx.pal(aw)
		m2.set_shader_parameter("col_hi", (p["hi"] as Color).darkened(0.4))
		m2.set_shader_parameter("col_lo", (p["lo"] as Color).darkened(0.3))
		m2.set_shader_parameter("glow_k", 2.6)
	_spin = Vector3(randf_range(-1.0, 1.0), randf_range(2.0, 4.0), randf_range(-1.0, 1.0))
	_rot = Basis(Vector3.UP, randf() * TAU)
	# 引信头的火星（朝镜头的软光点）
	_dot = ZpFx.ring_node(aw, true, 1, size * 0.5, self)
	_dmat = _dot.material_override as ShaderMaterial
	_dot.top_level = true


func _exit_tree() -> void:
	if is_instance_valid(_ring):
		_ring.queue_free()


# ---------- 对外 ----------

func flying() -> bool:
	return state == S.FLY and not landed


func world_pos() -> Vector3:
	return global_position


## 抛出去：from → to，T 秒，弧顶比直线高 h；home = 追的目标（觉醒 E）
func launch(from: Vector3, to: Vector3, t: float, h: float, home: Node3D = null, hk := 0.0) -> void:
	state = S.FLY
	p0 = from
	p1 = to
	fly_T = maxf(t, 0.08)
	fly_t = 0.0
	arc_h = h
	landed = false
	home_wr = weakref(home) if home != null else null
	home_k = hk
	global_position = from


## 粘在 host 身上（at = 碰上的那一点；贴在体表、朝扔过来的那一侧）
func stick_to(host: Node3D, at: Vector3) -> void:
	state = S.STUCK
	landed = false
	host_wr = weakref(host)
	var c := Proj.aim_of(host)
	var off := at - c
	var br := maxf(Proj.body_r(host), 0.35)
	if off.length() > br * 0.85:
		off = off.normalized() * br * 0.85
	elif off.length() < 0.15:
		off = Vector3.UP * br * 0.6
	host_off = off
	host_last = c
	global_position = c + off
	_kick(1.5)


## 悬停在原地（没粘上人 / 被甩掉 / 宿主没了）
func hover(at: Vector3) -> void:
	state = S.HOVER
	landed = false
	host_wr = null
	global_position = at


## 布雷：从 from 飘到 to（0.3 秒），arm 秒后上膛，存在 life 秒
func set_mine(from: Vector3, to: Vector3, arm_s: float, life_s: float, seeking := false) -> void:
	state = S.MINE
	mine_from = from
	mine_to = to
	arm = arm_s
	life = life_s
	seek = seeking
	age = 0.0
	trig = -1.0
	global_position = from


func armed() -> bool:
	return state == S.MINE and age >= arm and trig < 0.0


## 地雷被碰到：咔一声，sec 秒后炸
func trigger(sec: float) -> void:
	if trig >= 0.0:
		return
	trig = sec
	_ensure_ring(rad * 0.55)
	_kick(1.2)


func start_fuse(sec: float) -> void:
	fuse = maxf(sec, 0.05)
	fuse_t = 0.0
	fuse_on = true
	_ensure_ring(size * 2.1 if kind != 2 else size * 1.3)


func fuse_left() -> float:
	return fuse - fuse_t if fuse_on else INF


func host() -> Node3D:
	var h: Variant = host_wr.get_ref() if host_wr != null else null
	return h as Node3D if h != null and is_instance_valid(h) else null


## 炸了 / 收掉：直接删（爆炸画面由 kit / remote_fx 画）
func pop_out() -> void:
	state = S.DEAD
	queue_free()


## 没炸就散了（传承结束 / 地雷到时）：一小团烟 + 火星，缩掉
func fizzle() -> void:
	if state == S.DEAD:
		return
	state = S.DEAD
	ZpFx.pop(global_position, aw, 0.8)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE * 0.05, 0.18).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)


func _ensure_ring(r: float) -> void:
	if not is_instance_valid(_ring):
		_ring = ZpFx.ring_node(aw, true, 0, r)
		_rmat = _ring.material_override as ShaderMaterial
	_ring.set_meta("r0", r)


func _kick(v: float) -> void:
	_grow = v


# ---------- 每帧 ----------

func _process(dt: float) -> void:
	age += dt
	match state:
		S.FLY:
			if not landed:
				fly_t += dt
				var home: Variant = home_wr.get_ref() if home_wr != null else null
				if home != null and is_instance_valid(home) and Proj.alive(home as Node3D):
					p1 = p1.lerp(Proj.aim_of(home as Node3D), minf(1.0, dt * home_k))
				var u := clampf(fly_t / fly_T, 0.0, 1.0)
				global_position = p0.lerp(p1, u) + Vector3.UP * arc_h * 4.0 * u * (1.0 - u)
				if u >= 1.0:
					landed = true
					if remote:
						pop_out()
						return
		S.STUCK:
			var h := host()
			if h == null or not Proj.alive(h):
				if remote:
					pop_out()
					return
				hover(global_position)
			else:
				global_position = Proj.aim_of(h) + host_off
		S.MINE:
			var u2 := clampf(age / 0.3, 0.0, 1.0)
			if u2 < 1.0:
				var e := 1.0 - (1.0 - u2) * (1.0 - u2)
				global_position = mine_from.lerp(mine_to, e) + Vector3.UP * sin(u2 * PI) * 0.5
			else:
				global_position = mine_to + Vector3.UP * sin(age * 2.6 + float(get_instance_id() % 7)) * 0.12
			if trig >= 0.0:
				trig = maxf(trig - dt, 0.0)      # 停在 0：kit 看到 0 就炸（别减成负的 —— 那样又被当成「上膛了」再咔一遍）
			if remote and age > life + 0.4:
				pop_out()
				return
	if remote and fuse_on and fuse_t > fuse + 0.35:
		pop_out()
		return
	# 自转 + 鼓一下
	_rot = _rot.rotated(_spin.normalized(), _spin.length() * dt * (2.5 if state == S.FLY else 1.0)).orthonormalized()
	_grow = move_toward(_grow, 0.0, dt * 6.0)
	var sc := size * (1.0 + 0.35 * _grow)
	if state == S.MINE and age < 0.3:
		sc *= clampf(age / 0.3, 0.2, 1.0)
	_mesh.transform = Transform3D(_rot * Basis.from_scale(Vector3.ONE * sc), Vector3.ZERO)
	# 引信头火星：一跳一跳
	var tip := global_position + _rot * Vector3(0.06, 0.8, 0.0) * sc
	_dot.global_position = tip
	var fl := 0.75 + 0.25 * sin(age * 31.0 + 1.7) * sin(age * 17.0)
	var hot := 0.0
	if fuse_on:
		fuse_t += dt
		hot = clampf(fuse_t / fuse, 0.0, 1.0)
	elif state == S.MINE:
		hot = 1.0 if age >= arm else 0.0
	_dot.scale = Vector3.ONE * size * (0.6 + 0.5 * hot) * fl * 1.6
	_dmat.set_shader_parameter("alpha", 0.55 + 0.45 * fl if (state != S.MINE or age >= arm) else 0.2)
	# 倒计时圈：越烧越小、闪得越快（地雷：咔之后 0.2 秒内收拢）
	if is_instance_valid(_ring):
		var r0 := float(_ring.get_meta("r0", size * 2.0))
		var prog := 0.0
		var rr := r0
		if trig >= 0.0 and state == S.MINE:
			prog = 1.0 - clampf(trig / 0.2, 0.0, 1.0)
			rr = r0 * (1.0 - 0.45 * prog)
		elif fuse_on:
			prog = clampf(fuse_t / fuse, 0.0, 1.0)
			rr = r0 * (1.0 - 0.45 * prog)
		var freq := lerpf(5.0, 24.0, prog)
		var bl := 0.5 + 0.5 * sin(age * freq * TAU * 0.5)
		_ring.global_position = global_position
		_ring.scale = Vector3.ONE * rr * 2.0
		_rmat.set_shader_parameter("progress", prog)
		_rmat.set_shader_parameter("blink", bl)
	# 粘着 / 快炸了：本体一闪（鼓亮不超过 0.9，别把整颗刷成柠檬黄）
	var mat := _mesh.material_override as ShaderMaterial
	if mat != null and kind == 2:
		mat.set_shader_parameter("pulse", 0.05 + 0.3 * hot * (0.5 + 0.5 * sin(age * 18.0)))
