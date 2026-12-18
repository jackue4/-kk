extends RefCounted
## 打斗时把镜头定住（2026-12-14 先做在苍鸿 M1 上，2026-12-15 抽成单独一份）。剑一直用；拳只在打 Boss 的时候用（boss = true）。
## 负责人 2026-12-14：「战斗的时候，镜头不要跟随玩家晃来晃去，效果很不好，招式不管怎么动，镜头不要跟着晃」；
## 2026-12-15 拳也接过一版，当天负责人试玩后改回跟随：「拳武器的镜头还是要跟着动，这样战斗体验才爽，这点改回去」—— 平时别给拳接上。
## 2026-12-15 再一轮：「拳头武器打boss的时候，镜头不要跟随晃动，针对boss单独处理一下」→ boss = true：Boss 几十米大、瞄准点离人很远，
## 锚点只看人自己；推近 / 变焦 / 速度线 / 飞扑侧倾 / 高速拉远全按掉（settle），震屏压小。
##
## 招式打的时候取景中心钉在起手那一刻的位置（一个不动的锚点，经 kit.cam_req() 的 follow 交给 camera_rig）、
## 不自动转向 / 不自动抬压（duel_free，玩家自己拖镜头照常）。人绕身、后跃、腾空俯冲，镜头都不跟。
## 只有打斗整体挪远了（人和对手的中点离锚点超过 DEAD）锚点才慢慢跟过去；挨打 / 闪走 / 离开空战立刻放开。
##
## 技能脚本这样用：
##   var _lock := CamLock.new()
##   _tick 里：_lock.tick(self, player, dt, 这一帧在不在出招)
##   func cam_req() -> Dictionary: return _lock.req(player)
## 故意不写 class_name。

const Proj := preload("res://scripts/spell_projectile.gd")

const KEEP := 0.6             # 收招之后再定多久（连着打就一直定着）
const DEAD := 4.5             # 打斗的中点离锚点这么远以内：镜头一动不动
const DEAD_Y := 3.0
const FAR := 14.0             # 一下子离得这么远：直接放开
const CLOSE := 7.0            # 出手前追上去贴身的那几步，离对手这么近以内就已经算打斗了，镜头先定住

var anchor: Node3D = null     # 镜头钉在这个点上
var left := 0.0               # 还要定多久
var goal := Vector3.ZERO
var sep0 := 0.0               # 定住那一刻镜头的「两人相距伸缩」是多少（之后一直按它，见 req）
## true = 连招式自带的推镜 / 变焦 / 速度线也按掉（它们也是跟着招式一下一下晃）。震屏不管：打中要有劲
var steady := false
var boss := false             # 在打 Boss（技能脚本每帧给）
const BOSS_KEEP := 1.2        # 打 Boss 两下之间隔得久一点：接着定住，不来回松开
const BOSS_FAR := 30.0
const BOSS_DEAD := 18.0       # 拳绕着几十米的 Boss 打，一闪就到另一边，十几米；这时镜头离人二十来米，这么远以内人不会出画面
const BOSS_DEAD_Y := 7.0
const BOSS_SHAKE := 0.3       # 震屏最多到这么大


## 把跟着招式一下一下动的镜头量全按掉。要在 camera_rig 这一帧用到它们之前调 —— 放在 cam_req() 里正好
func settle(cam: CameraRig) -> void:
	for key: String in ["_hold", "_push", "_punch", "rush_k", "_k_target", "_fly_left", "_vz_peak"]:
		cam.set(key, 0.0)
	cam.set("_trauma", minf(float(cam.get("_trauma")), BOSS_SHAKE))


## 出手前贴上去的那几步（按了普攻、人正往对手身上吸）：近的算打斗的一部分，从这里就定住，镜头不跟着往前一冲。
## 远的是赶路，镜头照常跟
static func closing(player: Player) -> bool:
	var air := player.air
	if air.state != air.A.RUSH:
		return false
	var t: Node3D = air.target
	return t != null and is_instance_valid(t) and Proj.alive(t) and Proj.aim_of(t).distance_to(player.center()) < CLOSE


func live() -> bool:
	return left > 0.0 and is_instance_valid(anchor)


func drop() -> void:
	left = 0.0


func tick(host: Node, player: Player, dt: float, on: bool) -> void:
	if not on and left <= 0.0:
		return
	var cam := player.cam
	if cam == null:
		return
	var air := player.air
	var st: int = air.state
	# Boss 战里被杂兵 / 弹幕蹭一下很常见：轻的不放开，被轰飞 / 倒地才放
	var hurt := (st == air.A.HURT and not boss) or st == air.A.BLOWN or st == air.A.CRUSH or st == air.A.DOWN or st == air.A.DEAD or st == air.A.GRABBED
	if hurt or player.st != Player.St.AIR or player.is_dashing():
		left = 0.0
		return
	if on:
		if left <= 0.0 or not is_instance_valid(anchor):
			_begin(host, player, cam)
		left = BOSS_KEEP if boss else KEEP
	elif player.velocity.length() > (9.0 if boss else 4.5):
		left = 0.0      # 收了招自己飞走了：立刻放开，镜头照常跟人
	else:
		left -= dt
	if not live():
		return
	cam.duel_free(0.2)
	# camera_rig 判到「换位」（绕身、冲过去都算）会把取景中心再往对手那边挪一截（_hold → _mix_k）：也是跟着招式晃，按掉。
	# camera_rig.gd 别的会话也在改，这里不动它的代码，只把它的计时清零（没有这个变量时 set 什么也不做）
	cam.set("_hold", 0.0)
	if steady:
		cam.set("_push", 0.0)
		cam.set("_punch", 0.0)
		cam.set("rush_k", 0.0)
	var mid := player.global_position
	var t: Node3D = air.target
	if not boss and t != null and is_instance_valid(t) and Proj.alive(t):
		mid = mid.lerp(Proj.aim_of(t) - Vector3(0.0, 1.0, 0.0), 0.5)
	var off := mid - goal
	if off.length() > (BOSS_FAR if boss else FAR):
		left = 0.0      # 一下子离得很远（被带走 / 瞬移了）：不拖着镜头，直接放开
		return
	var h := Vector3(off.x, 0.0, off.z)
	var move := Vector3.ZERO
	var dz := BOSS_DEAD if boss else DEAD
	var dy := BOSS_DEAD_Y if boss else DEAD_Y
	if h.length() > dz:
		move = h.normalized() * (h.length() - dz)
	if absf(off.y) > dy:
		move.y = signf(off.y) * (absf(off.y) - dy)
	if move != Vector3.ZERO:
		goal += move * (1.0 - exp(-(1.5 if boss else 3.0) * dt))
	anchor.global_position = anchor.global_position.lerp(goal, 1.0 - exp(-5.0 * dt))


func _begin(host: Node, player: Player, cam: CameraRig) -> void:
	if not is_instance_valid(anchor):
		anchor = Node3D.new()
		anchor.top_level = true
		host.add_child(anchor)
	# 锚点从镜头这一刻正看着的地方起步、平滑收到人起手的位置：刚冲刺追过来镜头还落在后面，直接钉到人身上会跳一下
	goal = player.global_position + Vector3(0.0, 0.35, 0.0)
	# 对手和我不在一个高度（从半空打地上的、从地上打天上的）：贴身会把人带到对手那个高度去打，
	# 取景高度起手就定在两人中间，一次到位；不然打着打着锚点出了死区还得慢慢往那边挪
	var t0: Node3D = player.air.target
	if not boss and t0 != null and is_instance_valid(t0) and Proj.alive(t0):
		var ty := Proj.aim_of(t0).y - 1.0
		goal.y += clampf(ty - player.global_position.y, -8.0, 8.0) * 0.5
	var pv: Variant = cam.get("_req_piv")
	var p0: Vector3 = (pv as Vector3) - Vector3(0.0, 1.45, 0.0) if pv is Vector3 else goal
	anchor.global_position = p0 if p0.distance_to(goal) < 6.0 else goal
	var s0: Variant = cam.get("_air_sep")
	sep0 = float(s0) if s0 != null else 0.0


## 镜头的软请求（camera_rig._req_tick 每帧问）：取景中心交给不动的锚点，距离 / 视野 / 角度都不动。
## camera_rig 的空战取景会按「我和对手相距多远」伸缩跟随距离（_air_sep）：后跃、腾空、绕身的时候两人一远一近，镜头就跟着一进一出 ——
## 这里用 dist 把它抵掉（一直按定住那一刻的伸缩量），所以整套打下来镜头离得一样远
func req(player: Player) -> Dictionary:
	if not live():
		return {}
	var rq := {"follow": anchor, "rate": 30.0}
	var sv: Variant = player.cam.get("_air_sep") if player.cam != null else null
	if sv != null:
		rq["dist"] = (1.0 + sep0) / (1.0 + float(sv))
	return rq
