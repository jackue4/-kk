extends RefCounted
## Boss 受击的表现（2026-12-16，负责人：「攻击boss的时候，闪白效果太严重了，不要这种受击的表现，太不优雅美观了」）。
## 打中哪儿哪儿裂：命中点铺开一片晶裂纹 + 一圈细波纹（shaders/boss_kit/bk_hit.gdshaderinc），最多同时 4 处；身子轮廓柔和地亮着，不闪。
##   add(挂在谁身上, 命中点, 朝出手的人, 铺多大, 轻重)   挨一下调一次；隔得太近的并到上一处里（激光一秒十几下不会糊成一片）
##                                                      mine = 本机玩家打的：优先；助战 / 别人打的只占一处、画得小
##   tick(dt, 材质们)                                   每帧调：往前走 + 写着色器参数；没有受击时一个参数都不写
##   glow                                                轮廓亮度 0~1（平滑过），自己拿去写 flash
## 只画不判。故意不写 class_name：const BkHit := preload("res://scripts/boss_kit/bk_hit.gd")。

const MAX := 4
const LIFE := 0.46
const LIFE_HEAVY := 0.62
const GAP := 0.15               # 同一块地方隔多久才再裂一处

var glow := 0.0
var _want := 0.0
var _on: Array = []             # [挂谁, 相对它的位置, 朝向, 半径, 轻重, 种子, 走了多久, 活多久, 自己打的]
var _since := 9.0
var _dirty := false


func add(who: Node3D, at: Vector3, to: Vector3, rad: float, k: float, mine := true) -> void:
	_want = maxf(_want, lerpf(0.55, 1.0, k) if mine else 0.3)
	var most := 2 if Vfx.lite else MAX
	if mine:
		if _since < (GAP if k < 0.9 else GAP * 0.5):
			return
		_since = 0.0
		if _on.size() >= most:
			# 满了：先挤掉别人的，再挤最老的
			var drop := 0
			for j in _on.size():
				if not bool((_on[j] as Array)[8]):
					drop = j
					break
			_on.remove_at(drop)
	else:
		if _on.size() >= most - 1 or _on.any(func(h: Array) -> bool: return not bool(h[8])):
			return
		rad *= 0.7
	_on.append([who, at - who.global_position, to.normalized() if to.length_squared() > 1e-6 else Vector3.BACK, rad * randf_range(0.9, 1.1), clampf(k, 0.0, 1.0),
			randf() * 60.0, 0.03, lerpf(LIFE, LIFE_HEAVY, clampf(k, 0.0, 1.0)), mine])


## 只亮轮廓（别人打的、护体时打不动）
func warm(k: float) -> void:
	_want = maxf(_want, k)


func tick(dt: float, mats: Array) -> void:
	dt = minf(dt, 0.05)      # 卡了一帧也别把裂纹整个跳过去
	_since += dt
	glow = move_toward(glow, _want, dt * (9.0 if _want > glow else 3.0))
	_want = maxf(_want - dt * 2.5, 0.0)
	var i := 0
	while i < _on.size():
		var h: Array = _on[i]
		h[6] = float(h[6]) + dt
		if float(h[6]) >= float(h[7]) or not is_instance_valid(h[0]):
			_on.remove_at(i)
			continue
		i += 1
	if _on.is_empty() and not _dirty:
		return
	_dirty = not _on.is_empty()
	var p := PackedVector4Array()
	var d := PackedVector4Array()
	var s := PackedVector4Array()
	for h: Array in _on:
		var c: Vector3 = (h[0] as Node3D).global_position + (h[1] as Vector3)
		var n: Vector3 = h[2]
		p.append(Vector4(c.x, c.y, c.z, h[3]))
		d.append(Vector4(n.x, n.y, n.z, float(h[6]) / float(h[7])))
		s.append(Vector4(h[4], h[5], 0.0, 0.0))
	while p.size() < MAX:
		p.append(Vector4(0.0, 0.0, 0.0, 1.0))
		d.append(Vector4(0.0, 0.0, 1.0, 1.0))
		s.append(Vector4.ZERO)
	for m: ShaderMaterial in mats:
		m.set_shader_parameter("bh_n", _on.size())
		if _dirty:
			m.set_shader_parameter("bh_p", p)
			m.set_shader_parameter("bh_d", d)
			m.set_shader_parameter("bh_s", s)
