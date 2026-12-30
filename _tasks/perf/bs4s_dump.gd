extends SceneTree
## 把运行时拼出来的精简着色器整份写成文本，给真机「现换着色器」的对照用（pf182_room.gd 的 code=）。
## godot --headless --path . -s res://_tasks/perf/bs4s_dump.gd -- --out=<目录绝对路径>

const PACK := "res://content/map_shibuya/shaders/%s.gdshader"
const CityLite := preload("res://scripts/city/city_lite.gd")


func _initialize() -> void:
	var out := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	for file: String in CityLite.BODIES:
		if file.contains("_dk"):
			continue
		var code := CityLite.one(CityLite._body(CityLite.BODIES[file]))
		_put(out + "/" + file.get_basename() + "_lite.txt", code)
	_put(out + "/ground_mid.txt", (load("res://shaders/city/city_ground_mid.gdshader") as Shader).code)
	for row: Array in [
		["mc_plain", "city_machi/mc_surf", []], ["mc_isle", "city_machi/mc_surf", ["MC_ISLE"]],
		["ce_all", "city_ext/ce_surf", []], ["ce0", "city_ext/ce_surf", ["CE_WARD 0"]], ["ce1", "city_ext/ce_surf", ["CE_WARD 1"]], ["ce2", "city_ext/ce_surf", ["CE_WARD 2"]],
		["cs_plain", "city_coast/co_surf", []], ["cs_hama", "city_coast/co_surf", ["CO_HAMA"]],
		["cl_plain", "city_coast/co_land", []], ["cl_hama", "city_coast/co_land", ["CO_HAMA"]], ["cl_all", "city_coast/co_land", ["CO_HAMA", "CO_MEADOW", "CO_PATH", "CO_QUAY"]],
		["cr", "city_coast/co_road", []],
		["hm", PACK % "hb_hama", []], ["hm_s", PACK % "hb_hama", ["HB_SOLID"]], ["hm_c", PACK % "hb_hama", ["HB_CUT"]],
	]:
		var head := "#define HB_LITE\n"
		for part: String in row[2]:
			head += "#define %s\n" % part
		var path := str(row[1]) if str(row[1]).begins_with("res://") else "res://shaders/%s.gdshader" % row[1]
		_put(out + "/" + str(row[0]) + ".txt", CityLite.one(head + FileAccess.get_file_as_string(path)))
	quit()


func _open(code: String) -> String:
	var re := RegEx.create_from_string("(?m)^\\s*#include \"(res://[^\"]+)\"")
	while true:
		var hit := re.search(code)
		if hit == null:
			return code
		code = code.substr(0, hit.get_start()) + "\n" + FileAccess.get_file_as_string(hit.get_string(1)) + "\n" + code.substr(hit.get_end())
	return code


func _put(path: String, code: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(_open(code))
	print("写出 ", path)
