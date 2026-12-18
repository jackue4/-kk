extends "res://scripts/boss_kit/bk_event.gd"
## 金门大桥 Boss「渊瞳」随机降临活动（2026-12-15 用户：「改成随机降临」；原来是打倒断桥南头的寒雾巨卫唤醒）。
## 时间线 / 播报 / 联机都在 boss_kit/bk_event.gd，和涩谷、东京铁塔同一套数：进图 30 秒起每 40 秒掷一次、四成中 → 预警 60 秒 → 降临窗口 180 秒 → 冷却 240 秒。
## 桥的复原不归这里：打完 / 退场当场就复原（导演的 _restore）。
## 试玩：`-- --sf-event[=秒]`（不能叫 --sfb-…：导演看到 --sfb 就进招式自检）；自检 `-- --sf-event-test`（_tasks/sf_boss/se_event_test.gd）。故意不写 class_name。


func _init() -> void:
	boss_name = "渊瞳"
	where = "金门大桥断口"
	warn_tip = "前往迎战或远离断口"
	flag = "--sf-event"
	test_path = "res://_tasks/sf_boss/se_event_test.gd"
