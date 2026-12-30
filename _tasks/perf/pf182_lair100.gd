extends SceneTree
## PF-182 百人房：镇守一轮给场内每人一发，两轮重叠时客户端要一发不少地画出来。
## 服务端照常判中，少画就是看不见的伤害。人数按 Sync.PLAYERS 走，上限再改也不用动这里。
## 跑法：godot --headless --path . -s res://_tasks/perf/pf182_lair100.gd
const Lair := preload("res://scripts/net_v2/lair_view.gd")
const Sync := preload("res://scripts/net_v2/sync.gd")
const CHUNK := 40        # 服务端 ex_boss.ts 每四十发转向弹拆一段

var _bad := 0


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	for kind: String in ["tk_warden", "field_trex", "field_stego", "field_dilo"]:
		for n: int in [12, 40, 41, Sync.PLAYERS]:
			var view := Lair.new()
			root.add_child(view)
			var bent := Lair.GUIDED.has(kind)
			var rows: Array = []
			for born: int in [80, 100]:
				rows.append_array(_bent(born, n) if bent else [_straight(born, n)])
			view.update_state({"kind": kind, "scene": 2 if kind == "tk_warden" else 1, "id": Sync.PLAYERS + 20,
					"incarnation": 7, "hp": 50, "maxHp": 100, "level": 12, ("guided" if bent else "shots"): rows}, 101)
			if view._count != n * 2:
				_bad += 1
				printerr("镇守弹少画 ", kind, " 每轮 ", n, " 应有 ", n * 2, " 实画 ", view._count)
			view.free()
	print("PF182 LAIR100 ", "FAIL" if _bad else "PASS", " 错误=", _bad)
	quit(1 if _bad else 0)


func _straight(born: int, n: int) -> Array:
	var row: Array = [born, 0, 300, 0]
	for i in n:
		row.append_array([1000, 0, 0])
	return row


func _bent(born: int, n: int) -> Array:
	var rows: Array = []
	for first in range(0, n, CHUNK):
		var raw := PackedByteArray()
		var m := mini(n - first, CHUNK)
		raw.resize(m * 12)
		for i in m:
			raw.encode_s16(i * 12 + 6, 1000)
		rows.append([born, 0, 300, 0, Marshalls.raw_to_base64(raw)])
	return rows
