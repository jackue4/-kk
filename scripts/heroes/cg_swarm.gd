extends Node3D
## 苍鸿（剑）技能重构（2026-12-14，_tasks/sword_skills/DESIGN.md）：一群飞剑。负责人原话：
## 「给角色加超多飞剑的特写，剑的数量随着玩家等级递增，技能满级后，飞剑数量要足够震撼，注意性能表现……
##   飞出来的剑可以插在地上或 boss 上，过 1 秒后有个消融的表现释放掉」。
## 性能：所有剑在一张 MultiMesh 里画（shaders/cg_swarm.gdshader，一次绘制）；每柄的位置在这里用 Packed 数组推进、每帧整块写回 buffer
## （做法照 boss_bullets.gd）。M1 的十几柄是一柄一个节点，这里两百多柄不能那么做。
## 这里只管画和动：一柄剑的一生 = 等着 → 凝出来悬在阵位上 → 射出去 → 钉住 → 消融。射到了回调 on_land（谁挨打、掉多少血在技能脚本里）。
## 也能手摆（MANUAL：剑盾那几柄绕身转的大剑、开天门的巨剑）。别人机器上建同样的一群、不给回调 = 只画。
## 故意不写 class_name：用 preload 引用。

const SHADER := preload("res://shaders/cg_swarm.gdshader")
const TRAIL_SH := preload("res://shaders/cg_swarm_trail.gdshader")
const Batch := preload("res://scripts/nova_fx/fx_batch.gd")

const LEN := 1.9             # 一柄剑多长（米，k = 1 时）
const HW := 0.23             # 半宽
const STRIDE := 20           # 每实例：变换 12 + 颜色 4 + 自定义 4
const APPEAR := 0.2          # 凝出来用多久
const DISSOLVE := 0.5        # 消融用多久
const TAIL := 4.4            # 射出去时光尾多长（米，k = 1 时）
const TRAIL_T := 0.36        # 轨迹线留多久（秒）：剑飞过去之后，身后这么久以内走过的路都亮着
const TRAIL_W := 0.3         # 轨迹线头上的半宽（米，k = 1 时）
const TRAIL_SEG := 18        # 一条轨迹线沿路分几段

enum S { WAIT, HOVER, FLY, STUCK, FADE, DEAD, MANUAL }

## 配色 [亮脊, 亮边, 剑身, 勾边, 柔光, 异色剑]：平时冰蓝晶剑；觉醒「赤霄」赤红 + 墨黑
const PAL := [Color(1.0, 1.0, 1.0), Color(0.8, 0.96, 1.0), Color(0.27, 0.64, 1.0), Color(0.06, 0.15, 0.5), Color(0.42, 0.78, 1.0), Color(0.72, 0.5, 1.0)]
const PAL_AW := [Color(1.0, 0.96, 0.9), Color(1.0, 0.72, 0.6), Color(1.0, 0.16, 0.12), Color(0.2, 0.0, 0.03), Color(1.0, 0.3, 0.22), Color(1.0, 0.62, 0.2)]
## 开天门的巨剑：白金的天光
const PAL_SKY := [Color(1.0, 1.0, 1.0), Color(0.92, 0.98, 1.0), Color(0.5, 0.8, 1.0), Color(0.1, 0.2, 0.62), Color(0.6, 0.86, 1.0), Color(1.0, 0.86, 0.5)]

var anchor := Vector3.ZERO      # 阵位是相对它的（技能脚本每帧给：跟着人走）
var on_land: Callable           # func(i: int, tgt: Variant, tip: Vector3, dir: Vector3)：第 i 柄射到了
var auto_free := true           # 全部散完之后自己释放
var clock := 0.0

var _n := 0
var _mm: MultiMesh
var _mat: ShaderMaterial
var _buf := PackedFloat32Array()
var _st := PackedByteArray()
var _slot := PackedVector3Array()     # 阵位（相对 anchor）
var _sdir := PackedVector3Array()     # 悬着时剑尖朝哪
var _spin := PackedFloat32Array()     # 阵位绕 anchor 的竖轴转多快（弧度 / 秒）
var _show := PackedFloat32Array()     # 什么时候凝出来
var _k := PackedFloat32Array()        # 大小倍数
var _pos := PackedVector3Array()      # 剑柄末端
var _dir := PackedVector3Array()      # 剑尖朝哪
var _t := PackedFloat32Array()        # 这个状态过了多久
var _hot := PackedFloat32Array()
var _tail := PackedFloat32Array()
var _dis := PackedFloat32Array()
var _seed := PackedFloat32Array()
var _alt := PackedByteArray()
var _gnd := PackedByteArray()         # 钉在地上（脚下一团光）
var _p0 := PackedVector3Array()       # 飞行：起点（剑尖）
var _p1 := PackedVector3Array()       # 控制点
var _p2 := PackedVector3Array()       # 终点（剑尖）
var _d0 := PackedVector3Array()       # 起飞时剑尖的朝向
var _dur := PackedFloat32Array()
var _stick := PackedFloat32Array()    # 钉住多久再消融（< 0 = 射到就散）
var _depth := PackedFloat32Array()    # 钉进去多深（占剑长）
var _tgt: Array = []                  # 射向谁（节点或 null）
var _att: Array = []                  # 钉在谁身上（跟着它走）
var _off := PackedVector3Array()      # 钉在它身上时相对它的位置
var _home := PackedByteArray()        # 飞的途中终点跟着目标挪（_off = 终点相对它的位置）
var _live := 0
var _wide := 1.0                      # 剑身加宽多少倍（开天门的巨剑）
# 乱舞（launch 的 wild）：路线是三次贝塞尔 _p0 → _p1 → _p2 + _pc → _p2，身后拖一条沿着路线弯的轨迹线
var _cub := PackedByteArray()         # 这一柄走的是三次曲线
var _pc := PackedVector3Array()       # 第二个控制点（相对终点：终点跟着目标挪的时候它一起挪）
var _trs := PackedByteArray()         # 轨迹线亮着
var _trt := PackedFloat32Array()      # 轨迹线：射出去之后过了多久
var _tr_live := 0
var _tmm: MultiMesh
var _tbuf := PackedFloat32Array()


## 建 n 柄。o：aw 觉醒配色 · sky 巨剑配色 · detail 1 = 巨剑的刻纹 · halo 柔光倍数（缺省手机档 0、桌面 1）· wide 剑身加宽几倍 ·
##    trail 带轨迹线（launch 给了 wild 的那些柄才画）· far 离镜头超过这么多米的剑 / 轨迹线按距离放大（远处也看得见；0 = 不放大）·
##    far_max 最多放大几倍 · far_pow 放大得多快（1 = 超过 far 之后在屏幕上一样大）
func setup(n: int, o := {}) -> void:
	_n = maxi(n, 1)
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	var pal: Array = PAL_SKY if bool(o.get("sky", false)) else (PAL_AW if bool(o.get("aw", false)) else PAL)
	_mat.set_shader_parameter("col_core", pal[0])
	_mat.set_shader_parameter("col_edge", pal[1])
	_mat.set_shader_parameter("col_body", pal[2])
	_mat.set_shader_parameter("col_deep", pal[3])
	_mat.set_shader_parameter("col_glow", pal[4])
	_mat.set_shader_parameter("col_alt", pal[5])
	_mat.set_shader_parameter("detail", float(o.get("detail", 0.0)))
	_wide = float(o.get("wide", 1.0))
	_mat.set_shader_parameter("halo_k", float(o.get("halo", 0.0 if Vfx.lite else 1.0)))
	_mat.set_shader_parameter("far_ref", float(o.get("far", 0.0)))
	_mat.set_shader_parameter("far_max", float(o.get("far_max", 3.5)))
	_mat.set_shader_parameter("far_pow", float(o.get("far_pow", 1.0)))
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.use_custom_data = true
	_mm.mesh = sword_mesh()
	_mm.instance_count = _n
	_mm.visible_instance_count = _n
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _mm
	mmi.material_override = _mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 剑在顶点着色器里才展开：包围盒给大，别被视锥剔掉
	mmi.custom_aabb = AABB(Vector3(-4000, -500, -4000), Vector3(8000, 2000, 8000))
	mmi.top_level = true
	add_child(mmi)
	mmi.global_transform = Transform3D.IDENTITY
	_buf.resize(_n * STRIDE)
	_buf.fill(0.0)
	_st.resize(_n)
	_slot.resize(_n)
	_sdir.resize(_n)
	_spin.resize(_n)
	_show.resize(_n)
	_k.resize(_n)
	_pos.resize(_n)
	_dir.resize(_n)
	_t.resize(_n)
	_hot.resize(_n)
	_tail.resize(_n)
	_dis.resize(_n)
	_seed.resize(_n)
	_alt.resize(_n)
	_gnd.resize(_n)
	_p0.resize(_n)
	_p1.resize(_n)
	_p2.resize(_n)
	_d0.resize(_n)
	_dur.resize(_n)
	_stick.resize(_n)
	_depth.resize(_n)
	_off.resize(_n)
	_home.resize(_n)
	_tgt.resize(_n)
	_att.resize(_n)
	_cub.resize(_n)
	_pc.resize(_n)
	_trs.resize(_n)
	_trt.resize(_n)
	if bool(o.get("trail", false)):
		var tm := ShaderMaterial.new()
		tm.shader = TRAIL_SH
		tm.render_priority = -1       # 先画：剑压在自己的轨迹线上面
		tm.set_shader_parameter("col_core", pal[0])
		tm.set_shader_parameter("col_body", pal[2])
		tm.set_shader_parameter("col_deep", pal[3])
		tm.set_shader_parameter("col_glow", pal[4])
		tm.set_shader_parameter("col_alt", pal[5])
		tm.set_shader_parameter("far_ref", float(o.get("far", 0.0)))
		tm.set_shader_parameter("far_max", float(o.get("far_max", 3.5)))
		tm.set_shader_parameter("far_pow", float(o.get("far_pow", 1.0)))
		_tmm = MultiMesh.new()
		_tmm.transform_format = MultiMesh.TRANSFORM_3D
		_tmm.use_colors = true
		_tmm.use_custom_data = true
		_tmm.mesh = trail_mesh()
		_tmm.instance_count = _n
		_tmm.visible_instance_count = _n
		var tmi := MultiMeshInstance3D.new()
		tmi.multimesh = _tmm
		tmi.material_override = tm
		tmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tmi.custom_aabb = AABB(Vector3(-4000, -500, -4000), Vector3(8000, 2000, 8000))
		tmi.top_level = true
		add_child(tmi)
		tmi.global_transform = Transform3D.IDENTITY
		_tbuf.resize(_n * STRIDE)
		_tbuf.fill(0.0)
		_tmm.buffer = _tbuf
	# 剑海最多同时建 240 柄，四项初值整批相同。用原生填充省去逐柄写入，随机数仍按原序逐柄取。
	_st.fill(S.DEAD)
	_k.fill(1.0)
	_dir.fill(Vector3.UP)
	_sdir.fill(Vector3.UP)
	for i in _n:
		_seed[i] = randf()
	_live = 0
	_mm.buffer = _buf


## 一柄剑的网格：柔光 / 光尾 / 剑身三片（按这个顺序画，剑压在光上面）
static func sword_mesh() -> ArrayMesh:
	var key := "cg_swarm_mesh"
	if Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.has_meta(key):
		return Vfx.root.get_meta(key)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part: int in [2, 1, 0]:
		for q: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			st.set_normal(Vector3.BACK)
			st.set_uv(q)
			st.set_uv2(Vector2(float(part), 0.0))
			st.add_vertex(Vector3(q.x - 0.5, q.y, 0.0))
	var m := st.commit()
	if Vfx.root != null and is_instance_valid(Vfx.root):
		Vfx.root.set_meta(key, m)
	return m


## 一条轨迹线的网格：沿路 TRAIL_SEG 段的一条带子（UV.y 0 尾 → 1 头），在顶点着色器里才沿曲线展开
static func trail_mesh() -> ArrayMesh:
	var key := "cg_swarm_trail_mesh"
	if Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.has_meta(key):
		return Vfx.root.get_meta(key)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in TRAIL_SEG:
		var v0 := float(j) / float(TRAIL_SEG)
		var v1 := float(j + 1) / float(TRAIL_SEG)
		for q: Vector2 in [Vector2(0, v0), Vector2(1, v0), Vector2(1, v1), Vector2(0, v0), Vector2(1, v1), Vector2(0, v1)]:
			st.set_normal(Vector3.BACK)
			st.set_uv(q)
			st.add_vertex(Vector3(q.x - 0.5, q.y, 0.0))
	var m := st.commit()
	if Vfx.root != null and is_instance_valid(Vfx.root):
		Vfx.root.set_meta(key, m)
	return m


## 飞行的快慢：先慢后快（转身、蓄一下、射出去）
static func fly_u(e: float) -> float:
	return e * e * (0.6 + 0.4 * e)


func count() -> int:
	return _n


func state_of(i: int) -> int:
	return _st[i]


## 还没散完的有几柄
func live() -> int:
	return _live


func tip_of(i: int) -> Vector3:
	return _pos[i] + _dir[i] * LEN * _k[i]


func hilt_of(i: int) -> Vector3:
	return _pos[i]


## 第 i 柄的阵位：local 相对 anchor，dir 悬着时剑尖朝哪，show_at 群的时钟到这一刻凝出来，spin 阵位绕竖轴转多快，k 大小，alt 异色剑
func slot(i: int, local: Vector3, dir: Vector3, show_at: float, spin := 0.0, k := 1.0, alt := false) -> void:
	_slot[i] = local
	_sdir[i] = dir.normalized() if dir.length_squared() > 1e-8 else Vector3.UP
	_spin[i] = spin
	_show[i] = show_at
	_k[i] = k
	_alt[i] = 1 if alt else 0
	_st[i] = S.WAIT
	_t[i] = 0.0
	_hot[i] = 0.0
	_tail[i] = 0.0
	_dis[i] = 0.0
	_gnd[i] = 0
	_att[i] = null
	_tgt[i] = null


## 阵位现在在世界里的哪（剑柄末端）
func slot_pos(i: int) -> Vector3:
	var p := _slot[i]
	if _spin[i] != 0.0:
		p = p.rotated(Vector3.UP, _spin[i] * clock)
	return anchor + p


func _slot_dir(i: int) -> Vector3:
	var d := _sdir[i]
	if _spin[i] != 0.0:
		d = d.rotated(Vector3.UP, _spin[i] * clock)
	return d


## 把第 i 柄射出去：剑尖飞到 to（tgt = 射向谁，回调里原样给回去；可以是 null）。
## o：dur 飞多久 · bend 控制点额外偏多少（Vector3，弧线往哪拱）· stick 钉住多久再消融（缺省 1 秒，< 0 = 射到就散）·
##    attach 钉在 tgt 身上跟着它走 · depth 钉进去多深（占剑长，缺省 0.35）· ground 钉在地上（脚下一团光）
##    home 飞的途中终点跟着 tgt 挪（它躲开了剑也追过去）
##    wild 乱舞（0 = 不乱，1 = 正常）：先顺着悬着的方向蹿出去、往随机的一侧甩一个大弯、再扎向终点，每柄的弯和快慢都不一样，身后拖轨迹线 ·
##    from 乱舞时从终点的哪一侧扎进去（指向来路的方向；不给 = 斜上方随便一侧）
func launch(i: int, tgt: Node3D, to: Vector3, o := {}) -> void:
	if i < 0 or i >= _n:
		return
	if _st[i] == S.WAIT:
		_pos[i] = slot_pos(i)
		_dir[i] = _slot_dir(i)
	var ln := LEN * _k[i]
	var tip0 := _pos[i] + _dir[i] * ln
	var dist := tip0.distance_to(to)
	_p0[i] = tip0
	_p2[i] = to
	_d0[i] = _dir[i]
	var bend: Vector3 = o.get("bend", Vector3.ZERO)
	_p1[i] = tip0 + _dir[i] * minf(dist * 0.4, 9.0) + bend
	_dur[i] = float(o.get("dur", 0.2 + dist / 95.0))
	_stick[i] = float(o.get("stick", 1.0))
	_depth[i] = float(o.get("depth", 0.35))
	_gnd[i] = 1 if bool(o.get("ground", false)) else 0
	_tgt[i] = tgt
	_att[i] = tgt if bool(o.get("attach", false)) else null
	_home[i] = 1 if tgt != null and bool(o.get("home", false)) else 0
	if _home[i] == 1:
		_off[i] = to - tgt.global_position
	var wild := float(o.get("wild", 0.0))
	_cub[i] = 0
	if wild > 0.0:
		_cub[i] = 1
		var inc: Vector3 = o.get("from", Vector3.ZERO)
		if inc.length_squared() < 1e-6:
			var a0 := randf() * TAU
			inc = Vector3(cos(a0) * 0.6, 1.0, sin(a0) * 0.6)
		inc = inc.normalized()
		var fw := (to - tip0) / dist if dist > 0.01 else _dir[i]
		var sd := fw.cross(Vector3.UP)
		sd = sd.normalized() if sd.length_squared() > 1e-4 else Vector3.RIGHT
		var upv := sd.cross(fw).normalized()
		var a1 := randf() * TAU
		var swirl := sd * cos(a1) + upv * sin(a1)
		var reach := clampf(dist * 0.45, 5.0, 18.0)
		_p1[i] = tip0 + _dir[i] * randf_range(3.0, 7.0) + (swirl * reach * randf_range(0.5, 1.3) + Vector3.UP * randf_range(0.0, 5.0)) * wild
		_pc[i] = inc * reach * randf_range(0.7, 1.2) - swirl * reach * randf_range(0.0, 0.3) * wild
		if not o.has("dur"):
			_dur[i] = randf_range(0.5, 0.85) + dist / 160.0
		if _tmm != null:
			if _trs[i] == 0:
				_tr_live += 1
			_trs[i] = 1
			_trt[i] = 0.0
	_st[i] = S.FLY
	_t[i] = 0.0
	_hot[i] = 1.0


## 手摆（剑盾的大剑 / 开天门的巨剑）：剑柄末端 hilt、剑尖朝 dir、大小 k、白热 hot、光尾 tail（米）
func place(i: int, hilt: Vector3, dir: Vector3, k := 1.0, hot := 0.0, tail := 0.0) -> void:
	if i < 0 or i >= _n:
		return
	_st[i] = S.MANUAL
	_pos[i] = hilt
	_dir[i] = dir.normalized() if dir.length_squared() > 1e-8 else Vector3.UP
	_k[i] = k
	_hot[i] = hot
	_tail[i] = tail
	_dis[i] = 0.0


## 第 i 柄原地钉住 hold 秒之后消融（手摆的、悬着的都行）。ground = 脚下一团光
func settle(i: int, hold := 1.0, ground := false) -> void:
	if i < 0 or i >= _n or _st[i] == S.DEAD or _st[i] == S.FADE:
		return
	if _st[i] == S.WAIT:
		_st[i] = S.DEAD
		return
	_st[i] = S.STUCK
	_t[i] = 0.0
	_stick[i] = hold
	_gnd[i] = 1 if ground else 0
	_att[i] = null
	_tail[i] = 0.0


## 全部散掉（被打断 / 技能脚本卸掉）：没出来的不出了，其余的当场消融
func scatter() -> void:
	for i in _n:
		var s := _st[i]
		if s == S.WAIT:
			_st[i] = S.DEAD
		elif s != S.DEAD and s != S.FADE:
			if s == S.FLY:
				_pos[i] = tip_of(i) - _dir[i] * LEN * _k[i]
			_st[i] = S.FADE
			_t[i] = 0.0
			_tail[i] = 0.0


func _process(dt: float) -> void:
	if _mm == null:
		return
	clock += dt
	var live := 0
	var wid := HW * _wide
	# 百人放剑海时这个循环一帧要走上千柄（2026-12-25 剖析：占特效逐帧脚本的四成）。钉住冷透的那些一动不动，
	# 只数时间不重写；整群都没动就连缓冲也不传
	var thrift := Batch.thrift()
	var dirty := not thrift
	for i in _n:
		var s := _st[i]
		var o := i * STRIDE
		if s == S.DEAD:
			if _buf[o + 5] != 0.0 or _buf[o + 19] != 0.0:
				dirty = true
				for j in STRIDE:
					_buf[o + j] = 0.0
			continue
		live += 1
		# _t 是 0 的是这一帧才钉上的，位置还没写过
		if s == S.STUCK and thrift and _buf[o + 16] == 0.0 and _buf[o + 17] == 0.0 and _hot[i] == 0.0 and _tail[i] == 0.0 and _t[i] > 0.0 \
				and _t[i] + dt < _stick[i] and _att[i] == null:
			_t[i] += dt
			continue
		var k := _k[i]
		var ln := LEN * k
		var alpha := 1.0
		var sc := 1.0
		match s:
			S.WAIT:
				if clock < _show[i]:
					# 初建或清空的行已经全零。可见行的第 10 槽恒为 1，与剑尖方向和随机种子无关，
					# 因此只有重新排回等待的旧剑需要清一次，不能在每个等待帧重复写整行。
					if _buf[o + 10] != 0.0:
						dirty = true
						for j in STRIDE:
							_buf[o + j] = 0.0
					continue
				_st[i] = S.HOVER
				_t[i] = 0.0
				_hot[i] = 1.0
				_pos[i] = slot_pos(i)
				_dir[i] = _slot_dir(i)
				_buf[o + 10] = 0.0      # 重新排过的剑可能换了异色，下面照新的一行写
				sc = 0.05
			S.HOVER:
				_t[i] += dt
				var u := clampf(_t[i] / APPEAR, 0.0, 1.0)
				# 凝出来：从一个点顺着剑身弹开（略过头再收回）
				sc = u * (1.5 - 0.5 * u)
				_hot[i] = maxf(_hot[i] - dt * 3.2, 0.12)
				# 同 _slot_dir 和 slot_pos，两样绕竖轴转的是同一个角，正余弦只算一次
				var d := _sdir[i]
				var sp := _slot[i]
				var turn := _spin[i]
				if turn != 0.0:
					var cs := cos(turn * clock)
					var sn := sin(turn * clock)
					d = Vector3(d.x * cs + d.z * sn, d.y, d.z * cs - d.x * sn)
					sp = Vector3(sp.x * cs + sp.z * sn, sp.y, sp.z * cs - sp.x * sn)
				_dir[i] = d
				_pos[i] = anchor + sp + d * (sin(clock * 2.6 + _seed[i] * 17.0) * 0.07 * k)
			S.FLY:
				_t[i] += dt
				if _home[i] == 1:
					var hv: Variant = _tgt[i]
					if is_instance_valid(hv) and (hv as Node3D).is_inside_tree():
						_p2[i] = (hv as Node3D).global_position + _off[i]
					else:
						_home[i] = 0
				var e := clampf(_t[i] / maxf(_dur[i], 0.01), 0.0, 1.0)
				var uu := fly_u(e)
				var tip: Vector3
				var tan: Vector3
				if _cub[i] == 1:
					var iu := 1.0 - uu
					var c2 := _p2[i] + _pc[i]
					tip = _p0[i] * (iu * iu * iu) + _p1[i] * (3.0 * iu * iu * uu) + c2 * (3.0 * iu * uu * uu) + _p2[i] * (uu * uu * uu)
					tan = (_p1[i] - _p0[i]) * (iu * iu) + (c2 - _p1[i]) * (2.0 * iu * uu) + (_p2[i] - c2) * (uu * uu)
				else:
					var a := _p0[i].lerp(_p1[i], uu)
					var b := _p1[i].lerp(_p2[i], uu)
					tip = a.lerp(b, uu)
					tan = b - a
				tan = tan.normalized() if tan.length_squared() > 1e-8 else _d0[i]
				var d2 := _d0[i].lerp(tan, clampf(e * (6.0 if _cub[i] == 1 else 3.5), 0.0, 1.0))
				d2 = d2.normalized() if d2.length_squared() > 1e-8 else tan
				_dir[i] = d2
				_pos[i] = tip - d2 * ln
				# 乱舞的那些身后有轨迹线：剑自己的直尾巴留短短一截
				_tail[i] = (TAIL * (0.3 if _cub[i] == 1 and _tmm != null else 1.0)) * k * clampf(e * 3.0, 0.0, 1.0)
				_hot[i] = maxf(_hot[i] - dt * 2.6, 0.3)
				if e >= 1.0:
					_arrive(i, tan)
			S.STUCK:
				_t[i] += dt
				_hot[i] = maxf(_hot[i] - dt * 3.4, 0.0)
				_tail[i] = maxf(_tail[i] - dt * 60.0 * k, 0.0)
				var an: Variant = _att[i]
				if an != null:
					if is_instance_valid(an) and (an as Node3D).is_inside_tree():
						_pos[i] = (an as Node3D).global_position + _off[i]
					else:
						_att[i] = null
						_t[i] = maxf(_t[i], _stick[i])
				if _t[i] >= _stick[i]:
					_st[i] = S.FADE
					_t[i] = 0.0
			S.FADE:
				_t[i] += dt
				var f := clampf(_t[i] / DISSOLVE, 0.0, 1.0)
				_dis[i] = f
				_hot[i] = maxf(_hot[i], 0.35 * (1.0 - f))
				_pos[i] += Vector3(0.0, dt * 0.5 * k, 0.0)
				var an2: Variant = _att[i]
				if an2 != null and is_instance_valid(an2) and (an2 as Node3D).is_inside_tree():
					_pos[i] = (an2 as Node3D).global_position + _off[i]
				if f >= 1.0:
					_st[i] = S.DEAD
					dirty = true
					for j in STRIDE:
						_buf[o + j] = 0.0
					continue
			S.MANUAL:
				pass
		dirty = true
		var p := _pos[i]
		var y := _dir[i] * (ln * sc)
		# 变换和颜色中偏移 2、4、6、8、14 的槽只有初建和清行会写零，活跃帧无需重复写。
		# 偏移 10 是固定的第三轴分量，也让等待分支能识别重用前的可见行。
		_buf[o] = wid * k * minf(sc * 1.2, 1.0)
		_buf[o + 1] = y.x
		_buf[o + 3] = p.x
		_buf[o + 5] = y.y
		_buf[o + 7] = p.y
		_buf[o + 9] = y.z
		_buf[o + 11] = p.z
		_buf[o + 12] = 1.0 if (_gnd[i] == 1 and (s == S.STUCK or s == S.FADE)) else 0.0
		_buf[o + 16] = _hot[i]
		_buf[o + 17] = _tail[i]
		_buf[o + 18] = _dis[i]
		if _buf[o + 10] == 0.0 or not thrift:
			# 这四格一柄剑从头到尾不变
			_buf[o + 10] = 1.0
			_buf[o + 13] = float(_alt[i])
			_buf[o + 15] = alpha
			_buf[o + 19] = _seed[i]
	_live = live
	if dirty:
		_mm.buffer = _buf
	# 轨迹线：头跟着剑尖，尾巴落后 TRAIL_T 秒；剑到了以后尾巴接着收，收完才灭
	if _tmm != null and _tr_live > 0:
		var tn := 0
		for i in _n:
			if _trs[i] == 0:
				continue
			var o2 := i * STRIDE
			_trt[i] += dt
			var dur := maxf(_dur[i], 0.01)
			var e1 := _trt[i] / dur
			var e0 := e1 - TRAIL_T / dur
			if e0 >= 1.0:
				_trs[i] = 0
				for j in STRIDE:
					_tbuf[o2 + j] = 0.0
				continue
			tn += 1
			var q0 := _p0[i]
			var q1 := _p1[i]
			var q3 := _p2[i]
			var q2 := q3 + _pc[i]
			_tbuf[o2] = q0.x
			_tbuf[o2 + 1] = q1.x
			_tbuf[o2 + 2] = q2.x
			_tbuf[o2 + 3] = q3.x
			_tbuf[o2 + 4] = q0.y
			_tbuf[o2 + 5] = q1.y
			_tbuf[o2 + 6] = q2.y
			_tbuf[o2 + 7] = q3.y
			_tbuf[o2 + 8] = q0.z
			_tbuf[o2 + 9] = q1.z
			_tbuf[o2 + 10] = q2.z
			_tbuf[o2 + 11] = q3.z
			_tbuf[o2 + 12] = float(_alt[i])
			_tbuf[o2 + 13] = 0.0
			_tbuf[o2 + 14] = 0.0
			_tbuf[o2 + 15] = 1.0
			_tbuf[o2 + 16] = fly_u(minf(e1, 1.0))
			_tbuf[o2 + 17] = fly_u(clampf(e0, 0.0, 1.0))
			_tbuf[o2 + 18] = TRAIL_W * _k[i]
			_tbuf[o2 + 19] = _seed[i]
		_tr_live = tn
		_tmm.buffer = _tbuf
	if auto_free and live == 0 and _tr_live == 0 and clock > 0.1 and not _any_wait():
		queue_free()


func _any_wait() -> bool:
	for i in _n:
		if _st[i] == S.WAIT:
			return true
	return false


func _arrive(i: int, tan: Vector3) -> void:
	var ln := LEN * _k[i]
	var tip := _p2[i]
	_dir[i] = tan
	_hot[i] = 1.0
	var tv: Variant = _tgt[i]
	_tgt[i] = null
	if _stick[i] < 0.0:
		_pos[i] = tip - tan * ln
		_st[i] = S.FADE
		_t[i] = 0.0
		_tail[i] = 0.0
	else:
		# 钉进去一截
		_pos[i] = tip + tan * ln * _depth[i] - tan * ln
		_st[i] = S.STUCK
		_t[i] = 0.0
		var an: Variant = _att[i]
		if an != null and is_instance_valid(an) and (an as Node3D).is_inside_tree():
			_off[i] = _pos[i] - (an as Node3D).global_position
		else:
			_att[i] = null
	if on_land.is_valid():
		on_land.call(i, tv if is_instance_valid(tv) else null, tip, tan)


## 载入时预热：飞剑群的材质摆一柄（新着色器）
static func warm_nodes() -> Array:
	var out: Array = []
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return out
	for kind in 2:
		var mi := MeshInstance3D.new()
		mi.mesh = sword_mesh()
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("detail", float(kind))
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 4.0
		out.append(mi)
	var ti := MeshInstance3D.new()
	ti.mesh = trail_mesh()
	var tm := ShaderMaterial.new()
	tm.shader = TRAIL_SH
	ti.material_override = tm
	ti.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ti.extra_cull_margin = 4.0
	out.append(ti)
	return out
