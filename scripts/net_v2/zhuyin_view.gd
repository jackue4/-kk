extends Node3D
## 联机东京的烛阴镜像入口。节点由 tokyo_view.gd 挂在关卡下，收包后才搭导演和龙身。
## 按轮次、步号和出生代次过滤，时刻、位置、血量、招式和断塔只认服务端快照。

const Stage := preload("res://scripts/net_v2/zhuyin_stage.gd")
const Body := preload("res://scripts/net_v2/zhuyin_body.gd")
const Room := preload("res://scripts/net_v2/zhuyin_scene.gd")
const Director := preload("res://scripts/boss_kit/bk_director.gd")
const STEP := 0.05
const STALE := 1.5            # 断流多久隐藏

var level: Node = null
var version := ""             # 本图内容包版本，空 = 不核对（自检）
var stage: Stage = null
var body: Body = null
var _round := 0
var _tick := -1
var _birth := Vector2i(-1, -1)
var _age := STALE
var _now := 0.0               # 估计的服务端当前秒数
var _slack := INF             # 近两秒里最快到的消息比 _now 晚多少
var _slack_t := 0.0
var _cut := false
var _healed := false          # 楼况已换代复原，龙的尸体快照里仍写着断塔，不能再断一次
var _cut_gen := -1


# 候选图还没交给主角时塔和相机都不在，等首包再搭。
func _ensure() -> bool:
	if stage != null:
		return true
	if level == null or level.get("player") == null:
		return false
	stage = Stage.new()
	stage.name = "Stage"
	stage.level = level
	add_child(stage)
	return true


# 楼况接收器由 main 挂在关卡下，换代就是全城复原的那一步。
func _generation() -> int:
	for n: Node in level.get_children():
		if n.has_method("room_publish"):
			return int(n.get("_generation"))
	return -1


func _process(dt: float) -> void:
	_age += dt
	_now += dt
	_slack_t += dt
	if _slack_t >= 2.0:
		# 连最快的消息都晚，说明是服务端慢了，不是网络抖动，把钟拨回去。
		if _slack < INF:
			_now -= _slack
		_slack = INF
		_slack_t = 0.0
	if _age > STALE and is_instance_valid(body) and body.visible:
		# 停在半空的龙会被当成还能打，断流就收起，下一包接着显示。
		body.visible = false
	if _cut:
		var now := _generation()
		if _cut_gen < 0:
			_cut_gen = now
		elif now > _cut_gen:
			_restore()
			_healed = true


# 以路上最快的那条消息为准。晚到的消息不拖慢动作钟，预警才不会跟着网络抖动变晚。
func _heard(tick: int) -> void:
	var lag := _now - tick * STEP
	if lag < 0.0 or lag > 2.0:       # 差两秒以上不是路上耽搁，是换了房间或时钟重来
		_now = tick * STEP
		lag = 0.0
	_slack = minf(_slack, lag)


## 每个实体帧喂一次。龙也在实体名单里，150 米内约每 0.1 秒一个位置，比快照密一倍。positions 每四格一行 [id, x, y, z]。
func room_frame(tick: int, positions: PackedFloat32Array) -> void:
	if not is_instance_valid(body):
		return
	for i in range(0, positions.size() - 3, 4):
		if int(positions[i]) == _birth.x:
			var p := Vector3(positions[i + 1], positions[i + 2], positions[i + 3])
			if p.is_finite():
				_heard(tick)
				body.room_point(tick * STEP, p, Vector3.ZERO, _now)
			return


## packet = {recoveryId, timeline, dragon?}。actor(id) 返回该实体在本机的木偶或主角，给龙头盯人用。返回是否采用。
func receive(packet: Dictionary, actor := Callable()) -> bool:
	var line: Variant = packet.get("timeline")
	var turn := int(packet.get("recoveryId", 0))
	if not line is Dictionary or turn < _round or turn <= 0 or not _ensure():
		return false
	if version != "" and str(line.get("mapVersion", "")) != version:
		return false
	var clock: Node = stage.event
	if turn > _round:
		# 新一轮从自己的基线重新比步号。龙还是同一代就接着演，不重播登场。
		_round = turn
		_tick = -1
		clock.set("room_tick", -1)
	if int(line.get("tick", -1)) <= _tick or not bool(clock.call("room_apply", line)):
		return false
	_tick = int(line.tick)
	_heard(_tick)
	_age = 0.0
	var director := str(line.get("director", "WAIT"))
	var d: Variant = packet.get("dragon")
	if not d is Dictionary or str(d.state) == "removed":
		_drop("flee" if director == "WAIT" else "away")
		if director == "WAIT" or director == "OUT":
			_restore()
		return true
	var birth := Vector2i(int(d.id), int(d.incarnation))
	if is_instance_valid(body) and birth != _birth:
		_drop("away")
	if not bool(d.towerCut):
		_restore()
	if director == "OUT":
		_drop("away")
		_restore()
		return true
	if not is_instance_valid(body):
		if str(d.state) == "dead":
			return true
		_birth = birth
		_cut = false
		_healed = false
		stage.room_start(Room.v3(d.position), _now - float(d.started) * STEP, str(d.state) == "rise")
		body = stage.boss as Body
	var prey: Variant = null
	if actor.is_valid() and d.get("target") is Dictionary:
		prey = actor.call(int(d.target.id))
	body.room_sync(d, _tick, _now, prey as Node3D)
	if director == "FIGHT" and stage.state == Director.D.INTRO:
		stage.call("_begin_fight")
	if bool(d.towerCut) and not _cut and not _healed:
		_cut = true
		_cut_gen = _generation()
		# 切完 1.6 秒内龙还停在开炮点，塔背着它倒。更晚进来只能等 cutDir。
		var fresh := str(d.get("action", "")) == "cut" and (float(d.until) - _tick) * STEP > 3.5
		var dir := stage.center - Room.v3(d.position) if fresh else Vector3.RIGHT
		if d.get("cutDir") is Dictionary:
			dir = Room.v3(d.cutDir)
		stage.cut_tower(Vector3(dir.x, 0.0, dir.z).normalized(), not fresh)
	return true


func _drop(why: String) -> void:
	if not is_instance_valid(body):
		body = null
		return
	var old := body
	body = null
	stage.call("_retreat", why)
	# 特效根是全局单例，旧龙必须先收掉，下一代才能建自己的。
	old.free()


func _restore() -> void:
	if _cut:
		_cut = false
		stage.restore()
