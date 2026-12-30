extends Node
## NQ-01 新手任务 · 开机入口：没毕业的号建一个任务总控（qs_ctl.gd）；还在第一章的，等开机载入完直接落在涩谷。
## main.gd 在建好大厅后挂上（联机房间不挂）。任务总控毕业 / 跳过后自己拆掉。故意不写 class_name：用 load 引用。

const QStore := preload("res://scripts/quest/qs_store.gd")

var main: Node
var boot_ch := ""          # 开机要直接进的图（"" = 留在学院；"city" = 涩谷）：main 靠它决定黑幕留不留
var quest: Node = null     # 新手任务总控


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if QStore.active():
		quest = (load("res://scripts/quest/qs_ctl.gd") as GDScript).new()
		quest.set("main", main)
		add_child(quest)
		if bool(quest.call("boot_city")):
			boot_ch = "city"
	set_process(boot_ch != "")


func _process(_dt: float) -> void:
	var pl: Node = main.get("player")
	# 开机载入（手机 / 网页的预热）跑完、主角能动了再进
	if pl != null and pl.process_mode != Node.PROCESS_MODE_DISABLED and not bool(main.get("_switching")) and main.get("level") == null:
		var ch := boot_ch
		boot_ch = ""
		set_process(false)
		main.call("enter_from_gate", ch)
