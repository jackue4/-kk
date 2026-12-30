extends RefCounted
## PF-76 统一游戏侧对照。只依赖启动参数，避免各业务脚本互相预载，正式包也无需调试面板。

const NOW := "即时"
const LEVEL := "需重进关卡"
const BOOT := "需重启"
const PREFIX := "--perf-baseline="
# 按最早读取点归类。主场景、静态成员及预热缓存都可能跨图保留，不能按新关卡重建算。
const ITEMS := {
	"PF-104": [NOW, "回城清理字形缓存"],
	"PF-125": [NOW, "网页回城保留限额内的距离场字形"],  # 只在回城读取，便于单独对照全清。
	"PF-14h": [LEVEL, "小地图烘焙底图及标记扫描"],
	"PF-52a": [LEVEL, "完好楼材质、镜像和碎块绘制"],
	"PF-52b": [LEVEL, "道具表筛选和路面标线"],
	"PF-52c": [LEVEL, "手机远楼合批、行道树及碎块上限"],
	"PF-53d": [LEVEL, "爆炸附近招牌及道具索引"],
	"PF-55": [LEVEL, "涩谷分层栅格及分帧建城"],
	"PF-55b": [LEVEL, "道具分帧建场"],
	"PF-55h": [LEVEL, "远楼及小地图着色器复用"],
	"PF-55i": [LEVEL, "合并平涂着色器"],
	"PF-55k": [LEVEL, "单面绘制及平涂材质"],
	"PF-55m": [LEVEL, "预烘广告和店招图集"],
	"PF-55n": [LEVEL, "地面图双通道上传"],
	"PF-63": [LEVEL, "分层栅格分段读取"],
	"PF-89": [LEVEL, "涩谷烘焙层与道具暂存回收"],
	"PF-89b": [LEVEL, "优先读筛选后的道具副本"],
	"PF-96": [LEVEL, "手机小道具合批和投影试验"],
	"PF-100": [LEVEL, "瓦砾稀疏格和读屏缓冲回收"],
	"PF-109b": [LEVEL, "学院建筑及人群分帧生成"],
	# 四次绘制只在入图遮幕内安排，切换后不能给已经开始游玩的场景补画。
	"PF-111": [LEVEL, "涩谷移动网页楼体破坏预绘"],
	"PF-113a": [LEVEL, "纽约高度层及盒子分列读入"],
	"PF-113b": [LEVEL, "旧金山桥体分帧绘制"],
	"PF-113c": [LEVEL, "东京塔霓虹建场"],
	"PF-182": [LEVEL, "涩谷专项：弱显卡精简着色器、道具筛选、破坏整帧预算等"],
	"PF-168": [LEVEL, "三图边界雾与减速提示"],  # 随房间地形装配，回退只还原显示，不改变移动预算。
	"PF-10c": [BOOT, "主城、试剑台与斗法场按需建场"],
	"PF-10d": [BOOT, "大字号使用距离场字体"],
	"PF-10e": [BOOT, "离场清理本图新增缓存"],
	"PF-11d": [BOOT, "主角特效分帧预热"],
	"PF-14e": [BOOT, "界面文本按变化更新"],
	"PF-14f": [BOOT, "玩家牌及解锁信息缓存"],
	"PF-14g": [BOOT, "技能栏及进度条缓存"],
	"PF-51c": [BOOT, "首领特效对象池"],
	"PF-52d": [BOOT, "每帧查找和界面写入去重"],
	"PF-52f": [BOOT, "手机内部渲染分辨率下限"],
	"PF-82": [BOOT, "开机预热批次和常驻资源"],
	"PF-83": [BOOT, "像素特效序列帧按需读取"],
	"PF-84": [BOOT, "隐藏视口收缩及低内存门"],
	"PF-85": [BOOT, "网页音效按需解码"],
	"PF-86": [BOOT, "低内存及低画质档识别"],
	"PF-88": [BOOT, "关卡和首领脚本按需装载"],
	"PF-92": [BOOT, "远处碎块及扬尘精简"],
	"PF-93": [BOOT, "手机视距和雾效"],
	"PF-97b": [BOOT, "运行时画质档覆盖"],
	"PF-98": [BOOT, "手机端逐帧采样精简"],
	"PF-98b": [BOOT, "人物、相机等同帧去重"],
	"PF-101": [BOOT, "序列帧预取及离场回收"],
	"PF-102": [BOOT, "大厅起飞拖尾预热"],
	"PF-106": [BOOT, "大字号预排匹配实际字体"],
	"PF-109a": [BOOT, "学院招牌与贴图复用"],
	"PF-124": [BOOT, "首领碎晶实例复用"],
	"PF-184": [BOOT, "Windows 原生客户端：后台备好界面、招式、音效和大字，十连分帧，首领名字先描好，地面和楼的着色器整理"],
}

static var _startup := parse(OS.get_cmdline_user_args())
static var _wanted: Dictionary = _startup.duplicate()
static var _live := {}


static func _old_arg(id: String) -> String:
	return "--" + id.to_lower().replace("-", "") + "-baseline"


static func parse(args: PackedStringArray) -> Dictionary:
	var result := {}
	# 迁包后的涩谷、斗法场等依赖入口持包。只接受显式旧参数，禁止总开关绕过取包。
	if args.has("--pf62b-baseline"):
		result["PF-62b"] = true
	for id: String in ITEMS:
		if args.has(_old_arg(id)):
			result[id] = true
	for arg in args:
		if not arg.begins_with(PREFIX):
			continue
		for item in arg.trim_prefix(PREFIX).split(",", false):
			var key := item.strip_edges().to_lower().replace("pf-", "PF-")
			if key == "all":
				for id: String in ITEMS:
					result[id] = true
			elif ITEMS.has(key):
				result[key] = true
	return result


static func baseline(id: String, args := PackedStringArray()) -> bool:
	# 个别素材构建自检会直接传入模拟参数，保留该入口；面板显式修改优先于启动值。
	if _live.has(id):
		return _live[id]
	return _startup.has(id) or (not args.is_empty() and args.has(_old_arg(id)))


static func room_dk_draw(mobile_web: bool, args: PackedStringArray) -> bool:
	# 黑鲨实测首击会编译五个变体。保留显式回退和旧池对照，避免两种预热同时执行。
	return (mobile_web or args.has("--pf111-draw")) and not args.has("--pf111-warm") and not baseline("PF-111", args)


static func wanted(id: String) -> bool:
	return _wanted.has(id)


static func choose(id: String, value: bool) -> void:
	if not ITEMS.has(id):
		return
	if value:
		_wanted[id] = true
	else:
		_wanted.erase(id)
	if ITEMS[id][0] == NOW:
		_live[id] = value


static func apply_level() -> void:
	# 旧图建场和材质预热不能混用两套配置，仅在图外或旧关卡销毁时切换。
	for id: String in ITEMS:
		if ITEMS[id][0] == LEVEL:
			_live[id] = wanted(id)


static func command() -> String:
	# 输出完整独立启动参数，避免写入本地配置污染下次独立采样。
	var selected := PackedStringArray()
	for id: String in ITEMS:
		if wanted(id):
			selected.append(id)
	if selected.size() == ITEMS.size():
		return PREFIX + "all"
	return PREFIX + ("none" if selected.is_empty() else ",".join(selected))


static func allows_prebuild(arg: String) -> bool:
	# 旧预建白名单只接受这两项参与总开关，其余优化对照仍按各自参数的行为跳过预建。
	if not arg.begins_with(PREFIX):
		return false
	for id: String in parse(PackedStringArray([arg])):
		if id != "PF-10c" and id != "PF-10e":
			return false
	return true
