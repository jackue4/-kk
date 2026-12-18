extends "res://scripts/boss_kit/bk_event.gd"
## 东京铁塔 Boss「烛阴」随机降临活动（2026-12-15 用户：「这关的 boss，也要跟涉谷一样，按时间随机出现」）。
## 时间线 / 播报 / 联机都在 boss_kit/bk_event.gd，和涩谷同一套数：进图 30 秒起每 40 秒掷一次、四成中 → 预警 60 秒 → 降临窗口 180 秒 → 冷却 240 秒。
## 上一场打断的塔、拆掉的楼在下一次预警开始时复原（导演的 event_clear），龙才有塔顶可踞。
## 试玩：`-- --tt-event[=秒]`（不能叫 --ttb-…：导演看到 --ttb 开头就进招式自检）；自检 `-- --tt-event-test`（tb_event_test.gd）。故意不写 class_name。


func _init() -> void:
	boss_name = "烛阴"
	where = "东京铁塔塔底"
	warn_tip = "前往迎战或远离塔底"
	flag = "--tt-event"
	test_path = "res://scripts/tt_boss/tb_event_test.gd"
	clear_on_warn = true
