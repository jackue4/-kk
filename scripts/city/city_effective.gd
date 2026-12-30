extends RefCounted
## 联机与离线几何统一从同一份原始 CityData 开始，和 city_level._load_city 保持一致。
## 本地单机关卡允许关闭分区做对照；联机缺少任何默认层都不能切到另一张同名地图。

const CityData := preload("res://scripts/city/city_data.gd")
const CeZones := preload("res://scripts/city_ext/ce_zones.gd")
const CePatch := preload("res://scripts/city_ext/ce_patch.gd")
const CoData := preload("res://scripts/city_coast/co_data.gd")
const McData := preload("res://scripts/city_machi/mc_data.gd")
const McPatch := preload("res://scripts/city_machi/mc_patch.gd")
const HrPatch := preload("res://scripts/city_hero/hr_patch.gd")
const CuSkin := preload("res://scripts/city_up/cu_skin.gd")


static func apply(d: CityData, tree: SceneTree, trace := Callable()) -> Dictionary:
	# 补丁会追加楼号。已处理过、处理中断或关闭地类修补的实例都要求调用方丢弃重建。
	if d.has_meta("city_patch_started") or d.meta.has("ce") or d.coast != null or d.has_meta(HrPatch.META) \
			or not d.layered_grid or d.ground_stride != 4 or d.period != 1920.0 or d.n != 2048 \
			or not CeZones.enabled() or not CoData.enabled() or not McData.enabled() or not HrPatch.enabled() \
			or HrPatch.file_name() != HrPatch.FILE or not CuSkin.enabled() or OS.get_cmdline_user_args().has("--city-hero-trim=off"):
		return {}
	d.set_meta("city_patch_started", true)
	# 只给离线工具抓层摘要。房间加载不遍历大数组，也不在运行时保留第二份地形。
	await CePatch.apply(d, tree)
	if trace.is_valid():
		trace.call("ce", d)
	var co := CoData.new()
	if not co.open(d.package_dir + "coast.bin"):
		return {}
	d.coast = co
	var mc := McData.new()
	if not mc.open(d.package_dir + "machi.bin"):
		return {}
	await McPatch.apply(d, mc, tree)
	if trace.is_valid():
		trace.call("mc", d)
	var hr := await HrPatch.apply(d, tree)
	if hr == null or not d.has_meta("hero_trim"):
		return {}
	if trace.is_valid():
		trace.call("hr", d)
	return {"coast": co, "machi": mc}
