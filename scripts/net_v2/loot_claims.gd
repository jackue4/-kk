extends RefCounted
## NET-01 奖励申报的队列：打死的怪、搜完的点、倒下，按 q 从 1 连续编号交给服务端，服务端回掉落。
## 没收到回答的一直留着：断线重连换了轮次就整段重发，同一局服务端按 q 去重。
## 每条带着申报时的现场（ctx：在哪炸开、叫什么），回答到了 room_raid.gd 按它摆画面。
## 倒下之后打死的归下一条命：seal() 之后的先扣着，等新一局的编号来了再从 1 编起。故意不写 class_name。

const MAX_EV := 16             # 一条最多装几件
const RATE := 4.0              # 房间一秒收 5 条、最多攒 10 条，留一点余量
const BURST := 8.0
const SILENT_MS := 6000        # 发出去这么久没回答就再发一遍

var send := Callable()         # (msg: Dictionary) -> bool，msg = {raid, ev}
var raid: Variant = null       # 服务端给的这一局编号；没来之前只攒不发
var acked := 0
var _q := 0
var _wait: Array = []          # 这一局没答完的 {q, ev, ctx, born, sent}
var _next: Array = []          # 倒下以后的，归下一局
var _sealed := false
var _hold := {}                # q → ctx：答了但还没写进档（等 commit / void）
var _tokens := BURST
var _at := 0


func file(ev: Dictionary, ctx := {}) -> Dictionary:
	var e := {"q": 0, "ev": ev, "ctx": ctx, "born": Time.get_ticks_msec(), "sent": 0}
	if _sealed:
		_next.append(e)
	else:
		_q += 1
		e["q"] = _q
		_wait.append(e)
	return e


## 人倒下了：前面的照常等回答，后面的归下一条命
func seal() -> void:
	_sealed = true


## 房间一直没给新的一局（没认这次倒下）：扣着的接着往这一局报
func unseal() -> void:
	if not _sealed:
		return
	_sealed = false
	for e: Dictionary in _next:
		_q += 1
		e["q"] = _q
		_wait.append(e)
	_next = []


## 每轮第一条状态：这一局的编号和服务端答到哪了
func open(id: Variant, ack: int) -> void:
	if raid != null and str(raid) == str(id):
		acked = maxi(acked, ack)
		return
	# 换了一局。封过口 = 上一条命已经结了，没答完的作废；没封口 = 房间那边重开了，打死的怪照样补报
	var keep: Array = _next if _sealed else _wait + _next
	raid = id
	acked = ack
	_sealed = false
	_next = []
	_hold.clear()
	_wait = keep
	_q = ack
	for e: Dictionary in _wait:
		_q += 1
		e["q"] = _q
		e["sent"] = 0


## 换了轮次：没答完的全部重发
func resend() -> void:
	for e: Dictionary in _wait:
		e["sent"] = 0


func waiting(t: String, key := "", val: Variant = null) -> bool:
	for list: Array in [_wait, _next]:
		for e: Dictionary in list:
			var ev: Dictionary = e["ev"]
			if ev["t"] == t and (key == "" or ev.get(key) == val):
				return true
	return false


func size() -> int:
	return _wait.size() + _next.size()


func tick() -> void:
	var now := Time.get_ticks_msec()
	_tokens = minf(BURST, _tokens + float(now - _at) * 0.001 * RATE)
	_at = now
	if raid == null or _wait.is_empty() or not send.is_valid():
		return
	if int(_wait[0]["sent"]) > 0 and now - int(_wait[0]["sent"]) > SILENT_MS:
		resend()
	while _tokens >= 1.0:
		var list: Array = []
		var out: Array = []
		for e: Dictionary in _wait:
			if int(e["sent"]) > 0:
				continue
			var ev: Dictionary = (e["ev"] as Dictionary).duplicate()
			ev["q"] = int(e["q"])
			if ev.has("p"):
				ev["a"] = mini(now - int(e["born"]), 3600000)
			list.append(e)
			out.append(ev)
			if out.size() >= MAX_EV:
				break
		if out.is_empty() or not bool(send.call({"raid": raid, "ev": out})):
			return
		_tokens -= 1.0
		for e: Dictionary in list:
			e["sent"] = now


## 服务端的回答。返回 [[回答, 当时的现场], ...]；重发引来的重复回答、别的局的回答都滤掉
func answer(d: Dictionary) -> Array:
	var out: Array = []
	if raid == null or str(d.get("raid", "")) != str(raid) or not d.get("res") is Array:
		return out
	acked = maxi(acked, int(d.get("ack", 0)))
	for r: Variant in d["res"]:
		if not r is Dictionary:
			continue
		var row: Dictionary = r
		if row.has("commit") or row.has("void"):
			var h := int(row.get("commit", row.get("void", 0)))
			if _hold.has(h):
				out.append([row, _hold[h]])
				_hold.erase(h)
			elif row.has("void"):
				# 直接作废、没先给过掉落的（重发时会这样）
				var gone := _take(h)
				if not gone.is_empty():
					out.append([row, gone["ctx"]])
			continue
		if not row.has("q"):
			out.append([row, {}])      # 不是我申报的（首领遗藏）
			continue
		var q := int(row["q"])
		var e := _take(q)
		if e.is_empty():
			continue
		if row.has("ok") and (row.get("drops", []) as Array).any(func(x: Variant) -> bool: return x is Dictionary and bool((x as Dictionary).get("hold", 0))):
			_hold[q] = e["ctx"]
		out.append([row, e["ctx"]])
	return out


func _take(q: int) -> Dictionary:
	for i in _wait.size():
		if int(_wait[i]["q"]) == q:
			var e: Dictionary = _wait[i]
			_wait.remove_at(i)
			return e
	return {}
