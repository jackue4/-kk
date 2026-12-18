extends "res://scripts/content/content.gd"

var version_case := ""

func get_desc(pack: String) -> Dictionary:
	# 测试只替换几何版本；挂载、数据读取、下载、校验和引用仍经实际 Content。
	var desc := super.get_desc(pack)
	if version_case == "empty":
		desc["map_version"] = ""
	elif version_case == "old":
		desc["map_version"] = "0000000000000000"
	return desc
