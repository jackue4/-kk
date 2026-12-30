extends RefCounted
## 走查脚本用：`--ws=<id>` 这一趟换成哪套剑光（只改内存里的测试存档，不落盘）。

const WS := preload("res://scripts/weapon_skin/ws.gd")


static func from_args() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--ws=") and WS.known(a.get_slice("=", 1)):
			var id := a.get_slice("=", 1)
			var b := WS._store()
			b["own"] = [] if id == WS.DEFAULT else [id]
			b["on"] = id
			print("[ws] 用 ", WS.worn())
