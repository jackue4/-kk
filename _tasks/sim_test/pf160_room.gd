extends RefCounted
## 沿用同一局真实的大厅和首入窗口。只问脚本缓存与现有对象，不预载、调用或创建任何待查模块。
const PATHS := [
	"main", "warmup", "hero_fx", "heroes/kit_zhenyue", "heroes/kit_canghong3",
	"net", "block_world", "destruct", "destruct_fx", "net_v2/motion",
	"net_v2/dragon_view", "heroes/kit_dragon", "heroes/dragon_rider", "heroes/dragon_cine",
	"net_v2/summon_view", "heroes/dragon_summon", "inherit/kit_inherit",
	"net_v2/fajue_view", "fajue/fj_array", "fajue/fj_bolt", "fajue/fj_proj", "fajue/fj_fx",
	"academy/ac_hall", "net_v2/city_view", "net_v2/sfgate_view", "net_v2/nyc_view",
	"net_v2/tokyo_view", "boss_arena"
]


static func run(main: Node, lv: Node, tree: SceneTree) -> Dictionary:
	var stamp := Time.get_ticks_usec()
	var cached := {}
	for path: String in PATHS:
		cached[path] = ResourceLoader.has_cached("res://scripts/" + path + ".gd")
	# 不以冷脚本的预期值作为通过条件。入口和当前场景必须可识别，才能区分未加载与资源重映射。
	var actual := str(main.get("_level_id"))
	var stage := "hub" if lv == null else actual
	var valid: bool = main.get_tree() == tree and main.get("_server_room") == true and cached["main"] \
			and (lv == null or is_instance_valid(lv) and lv == main.get("level") and lv.is_inside_tree())
	return {"valid": valid, "stage": stage, "room": str(main.get("_room_state")),
			"cached": cached, "ride": is_instance_valid(main.get("_room_ride_view")),
			"pets": is_instance_valid(main.get("_room_pets")), "fajue": is_instance_valid(main.get("_room_fajue")),
			"lan": is_instance_valid(main.get("net")), "elapsed_us": Time.get_ticks_usec() - stamp}
