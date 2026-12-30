extends RefCounted
## 首次使用预热：把「打起来才第一次用到」的东西挪到载入幕布后面先用一遍，免得第一下出招、第一次放飞剑时卡住。
## 网页版 / 手机用的 Compatibility 渲染器，每种材质第一次被画到时才现编着色器（一个几十到几百毫秒，手机上更久），
## 而且同一个材质「附近有没有点光源」算两个版本、换一套环境（大厅 / 大世界，雾和阳光设置不同）又要重编。
## 所以这里每个环境做一次（run 的 tag），在镜头前面真的画出来，无光、有光各画两帧：
##   1 着色器：shaders/ 和 fx/ 下所有 .gdshader 各套一张小面片（粒子着色器套一个粒子系统，界面着色器套一个小色块）
##   2 主角身上平时藏着的部件（御剑、护体罩、遁光粒子……）：照原样的网格和材质复制一份摆出来
##   3 特效：vfx.gd 里各种命中 / 斩击 / 起落 / 雷火 / 碎块 …… 各放一次（放出来就定住，不等它自己播完）
##   4 文字：伤害数字、战斗题字、剑诀题字用到的字先写一遍（字形光栅化也是第一次用才做）
##   5 大世界：这一区的小怪 / 精英 / 首领模型和各种掉落物各摆一个
## 期间静音；做完全部清掉。音效库（sfx.gd 现合成的那一批）也在这里先合成好。
## 故意不写 class_name：用 preload 引用。

const Sfx := preload("res://scripts/sfx.gd")
const CombatWord := preload("res://scripts/combat_word.gd")
const Calligraphy := preload("res://scripts/skill_calligraphy.gd")
const RaidData := preload("res://scripts/raid_data.gd")
# 复用实战资源，避免预热样本的材质或曲面格式和实际绘制分叉。
const CapeCloth := preload("res://scripts/cape_cloth.gd")
const ComicHit := preload("res://scripts/comic_hit.gd")

## 单独点名要先编译的着色器文件。别把 shaders/ 整个扫一遍：网页版里每个着色器现编要一秒上下（实测 28 个花了 41 秒），
## 只列「打起来一定会用到、而下面几轮又画不到」的。
const SWEEP: Array = ["res://shaders/voxel_dissolve.gdshader",
		"res://shaders/glitch_death.gdshader", "res://shaders/glitch_cube.gdshader",      # 2026-12-15 角色死亡的彩色闪烁 + 电子分解、崩出来的立方体（glitch_death.gd；老的尸身压暗 creature_dead 不用了）
		"res://shaders/flight/fl_veil.gdshader", "res://shaders/flight/fl_trail.gdshader", "res://shaders/flight/fl_shock.gdshader",
		"res://shaders/flight/fl_warp.gdshader", "res://shaders/flight/fl_vapor.gdshader",      # 身周的空间扰动 / 音爆的水汽锥      # 2026-12-15 超能飞行：身前的光幕 / 流光拖尾 / 起飞蹬地的冲击波（不预编的话网页档第一次起飞现编，实测卡两秒多）
		"res://shaders/narmaya_slash.gdshader",      # 2026-12-04 剑武器的斩击刀光（narmaya_slash.gd）
		"res://shaders/fly_trail.gdshader"]      # PF-11a：飞扑时才创建拖尾，先在黑幕里画同款材质，避免实战首编卡顿
## 结婴演出（yuanying_cine.gd）的五个着色器。只在大世界、而且主角还没到元婴（这一局还可能结婴）时才编：
## 不然它们要等到剑气拔起、元婴现形的那一帧才现编，演出正好在最要紧的地方各卡一拍。
const CINE: Array = ["res://shaders/cine_sky.gdshader", "res://shaders/sword_qi.gdshader", "res://shaders/space_ripple.gdshader",
		"res://shaders/spirit_body.gdshader", "res://shaders/spirit_halo.gdshader", "res://shaders/spirit_rays.gdshader",
		"res://shaders/clash_beam.gdshader", "res://shaders/clash_core.gdshader", "res://shaders/clash_disc.gdshader"]
## 暴气觉醒的描边 / 空间波动（awaken_fx.gd）的三个着色器。空战从结丹起才有，所以到了结丹才在载入时编；
## 这一局里才突破到结丹的，由 awaken_fx.gd 在觉醒槽攒到一半时自己先垫一下（prime）
const AWAKE: Array = ["res://shaders/block_outline.gdshader", "res://shaders/cape_outline.gdshader", "res://shaders/aura_warp.gdshader",
		"res://shaders/hero_skin_outline.gdshader",      # 主角换了皮肤模型（hero_skin.gd）后，觉醒描边是这一个
		"res://shaders/trail.gdshader",      # 空战对手被打飞时身后的拖尾（网页版实测第一次打飞因此卡 0.4 秒）
		"res://shaders/manga_frame.gdshader"]      # 2026-11-25 觉醒演出的黑白漫画帧（awaken_cine.gd）：不预编的话第一次觉醒正好卡在切镜头那一下
## 神识（shen_shi.gd，2026-11-23）的五个着色器：只在大世界编，免得第一次点小地图扫的那一下卡住。
## 影子网格挂在带骨架的模型上那一种，在下面「怪和掉落」那一批里顺手挂一遍（warm_on）
const SHENSHI: Array = ["res://shaders/shenshi_ring.gdshader", "res://shaders/shenshi_ribbon.gdshader", "res://shaders/shenshi_xray.gdshader",
		"res://shaders/shenshi_line.gdshader", "res://shaders/shenshi_mark.gdshader"]
const AwakenFx := preload("res://scripts/awaken_fx.gd")
const Arc := preload("res://scripts/slash_arc.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const PixelSheet := preload("res://scripts/pixel_sheet.gd")      # PF-83：序列帧贴图按需读（关卡黑幕里 ensure、主城开机预热用替身）
## 2026-11-24 搜打撤 PvP 重构：新图（沙海古墟 / 天工秘所）多预热的几样（见 _ex_fx / _ex_mob_list）。
## 2026-11-25 W2b（主干解耦）：新图改挂老 raid_manager（修仙玩法），搜打撤管理器专用的那几样（撤离光柱、箱子、符、天工师）删了。
##   main 传 tag "ex"（或 "raid"，关卡带非空 map_id 就认成新图）都行；分层见 run() 的注释。
## 新图的脚本是别的实现者写的，运行时 load（不 preload，免得它们哪天编不过把 warmup / main 一起拖下水）
const EX_MOBS := "res://scripts/ex/ex_mobs.gd"
const RAID_MOB := "res://scripts/raid_mob.gd"
const KIT_CANGHONG := "res://scripts/kit_canghong.gd"
const BOSS_BULLET := "res://shaders/boss_bullet.gdshader"
const SPACE_GATE := "res://scripts/space_gate.gd"
const EX_PER_BATCH := 5      # 新图的怪一批摆几只
# NET-01：东京、旧金山的关卡没有 map_id，按关卡编号去 ex_mobs 里找自己的怪。纽约不刷怪
const LEVEL_MOBS: Dictionary[String, String] = {"tokyo_tower": "tokyo", "sfgate": "sf"}
const Models := preload("res://scripts/creature_model.gd")
## 新图档先编的两个着色器文件：怪 / 首领脚下的法阵光（mob_ring，raid_mob 和 ExBoss 都用）、掉落的轮廓泛光（creature_overlay）
const EX_SHADERS: Array = ["res://shaders/mob_ring.gdshader", "res://shaders/creature_overlay.gdshader",
		"res://shaders/loot_orb.gdshader", "res://shaders/loot_trail.gdshader", "res://shaders/extract_veil.gdshader"]      # 2026-12-14 拾取光团 / 拖尾、传送阵光幕（光柱 / 法阵圈由下面摆的掉落物带着编）

## 涩谷导演在本关遮罩内预热通用 Boss 着色器和巨像晶脉，避免大厅提前加载或首招才编译。
## PF-51b：补齐 bk_fx.gd 预载的全部 11 个（加 cb_veins 共 12 个）。bk_gring（地面波贴地圈）、bk_warn（预警筒）、bk_sweep（刀幕）
## 全档都用；bk_hull 是晶体墨描边（crystal_mat 的 next_pass），只有桌面档挂，手机 / 网页档导演跳过不画。
# PF-68：通用 Boss 程序继续随主包。晶脉和楼体必须等本图内容就绪，再按本图清单取用。
const CITY_PACK := "map_shibuya"
const CityPackDesc := preload("res://scripts/content/content_pack.gd")
const SHARED_BOSS_SHADERS: Array[String] = [
	"res://shaders/boss_kit/bk_tele.gdshader", "res://shaders/boss_kit/bk_cyl.gdshader",
	"res://shaders/boss_kit/bk_beam.gdshader", "res://shaders/boss_kit/bk_crack.gdshader",
	"res://shaders/boss_kit/bk_crystal.gdshader", "res://shaders/boss_kit/bk_rift.gdshader",
	"res://shaders/boss_kit/bk_petal.gdshader",
	"res://shaders/boss_kit/bk_gring.gdshader", "res://shaders/boss_kit/bk_warn.gdshader",
	"res://shaders/boss_kit/bk_sweep.gdshader", "res://shaders/boss_kit/bk_hull.gdshader",
]
# 保留旧导演 / 探针共用的接口和分批次顺序。楼体由 CityWorld 和 CityDk 按真实网格预热。
static var CITY_BOSS_SHADERS: Array[String]:
	get:
		var paths: Array[String] = SHARED_BOSS_SHADERS.duplicate()
		for path: String in city_warmup_paths():
			if path.get_file() == "cb_veins.gdshader":
				paths.insert(7, path)
		return paths


static func city_warmup_paths() -> PackedStringArray:
	var tree := Engine.get_main_loop() as SceneTree
	var content := tree.root.get_node_or_null("Content") if tree != null else null
	if content != null and bool(content.call("is_ready", CITY_PACK)):
		return content.call("warmup_paths", CITY_PACK)
	# 单独打开的本机预览与着色器自检没有场景门，仍读取同一份声明。远端不得绕过内容校验。
	var paths := PackedStringArray()
	if OS.has_feature("web") or (content != null and bool(content.get("_remote"))):
		return paths
	var parsed := CityPackDesc.load_desc(CITY_PACK)
	if parsed["ok"]:
		for rel: String in parsed["desc"]["warmup"]:
			paths.append(CityPackDesc.pack_dir(CITY_PACK).path_join(rel))
	return paths


# PF-182：弱显卡档在这里换成精简版，楼、破坏四边形和预热拿到的是同一份。
const CityLite := preload("res://scripts/city/city_lite.gd")


static func city_shader(file: String) -> Shader:
	# 已挂载的程序通过内容票复用，避免静态 Shader 引用跨回城继续占用内存。
	for path: String in city_warmup_paths():
		if path.get_file() != file:
			continue
		var tree := Engine.get_main_loop() as SceneTree
		var content := tree.root.get_node_or_null("Content") if tree != null else null
		if content != null and bool(content.call("is_ready", CITY_PACK)):
			return CityLite.pick(content.call("load_res", CITY_PACK, "shaders/" + file, "Shader") as Shader)
		return CityLite.pick(load(path) as Shader)
	push_error("涩谷着色器未就绪或缺少预热声明 " + file)
	return null


## PF-51b：Boss 战调用的通用特效里，涩谷通用预热不保证画到的三种（aura_warp 只在境界 ≥ 2 时随 AWAKE 编；comic_sfx 没人预热；
## comic_hit 已由 _spawn_world_combat 画过，这里再调一次只是兜底，命中缓存不花编译）。导演调实战函数本身各放一个，材质设置和实战一致。
const CITY_BOSS_SHARED_FX: Array[String] = [
	"res://shaders/aura_warp.gdshader", "res://shaders/comic_hit.gdshader", "res://shaders/comic_sfx.gdshader",
]

## PF-52c：涩谷 Web / 手机档的远景楼体变体（加这些 #define：只算平均色外墙、无程序窗户）。
## 2026-12-12 删涩谷老体素破坏：带裁切的楼体变体随老系统删掉，原来的 CITY_BUILDING_VARIANTS（裁切 / 完好两种样本）不再需要。
## 只在 lite 档进涩谷时由 city_world.gd 在同一遮罩里画一次样本（和上面两种同一批），桌面档不建、不编，大厅和其他关卡不受影响。
## PF-55h D（2026-12-10）：远景改用完好版 Shader + far_win 恒为 1（uniform 区分，画面不变），不再有单独的远景程序，也不再单独预热；
## 这张表只在对照开关 --pf55h-baseline / --pf55h-baseline-d 下用来拼旧的 CITY_FAR 源码。
const CITY_BUILDING_LITE_VARIANTS: Array[String] = ["CITY_FAR"]
## PF-55f：涩谷环境里不编的着色器文件（网页冷缓存进涩谷黑场 58 s 的一部分）。使用方都按源码核对过：
##   旧毛笔遮罩仅保留在对照档。掉落和搜点已改用独立光束，不能再把它们算在怪物圈的预热里。
## 涩谷没有小怪、掉落和搜点（Boss 走 boss_kit，只用 creature_overlay，照编）。涩谷单独记环境（见 run() 的 env_key），裁掉的不会算到沙海头上。
const CITY_SKIP_SHADERS: Array[String] = ["res://shaders/brush_reveal.gdshader", "res://shaders/creature_dead.gdshader",
		"res://shaders/mob_ring.gdshader"]
const CITY_LEVEL_PATH := "res://scripts/city/city_level.gd"
const CITY_ROOM_PATH := "res://scripts/net_v2/city_view.gd"      # PF-134：联机涩谷，环境和单机同一套
## PF-55f：着色器文件每批几个。桌面照旧 8 个；网页 / 手机档（Vfx.lite）每个首编 0.3–1.5 s，8 个挤一帧就是好几秒的单帧，改成一个一批。
## 总编译量不变，只是摊到多帧（每批多两帧，60 帧下约 30 ms）。
const SHADER_BATCH := 8
const SHADER_BATCH_LITE := 1
## PF-55f：`-- --warm-trace` 时每批打一行带时间戳的分段（[warm-trace] …），网页探针 city_web_probe.py --gl-trace 按控制台时刻把
## GL 编译 / 链接对到批次上。不带开关时只多一次布尔判断。
static var trace := OS.get_cmdline_user_args().has("--warm-trace")

static var done := false          # 至少做完过一轮
static var last_ms := 0           # 最近一轮花了多久
static var last_note := ""
static var _envs := {}
## 载入时把四周画一遍（_sweep）。探针 hitch_probe.gd 的 `--no-scene-warm` 会关掉它，量「没有这一步」的对照
static var scene_sweep := true

## ---------- PF-82：开机预热的内存峰值与大厅常驻 ----------
## 三项改动，`--pf82-baseline` 时都走旧路径（读数照打）：
##   H1 主城不编只有关卡才画得到的着色器文件（HALL_SKIP_SHADERS）；关卡环境照旧各编各的，关卡里的覆盖不变
##   H2 主城开机只在本机主角拿得到剑时才读娜露梅刀光的数据 / 网格 / 贴图（narmaya_slash.warm）；进关卡的预热照旧读
##   H3 低内存档（low_mem）不做主城停手后的后台补建（_hero_idle_warm）：其余技能脚本不在主城编、不常驻；进关卡的黑幕照旧按关卡需要建
## 分段读数：`--pf82-stages` 时每段打一行 `PF82 STAGE`（网页上另带 wasm 堆、活着的 GL 程序数 / 累计链接数，要 PF-80 或 web_probe 的页面钩子）；
## 探针 _tasks/perf/pf82_boot_mem.gd 改设 pf82_hook 收读数。两样都没开时每段只多一次判断。
# 共享参数解析结果，避免各入口在组合对照时选到不同路径。
const PerfFlags := preload("res://scripts/perf_flags.gd")
const FxBatch := preload("res://scripts/nova_fx/fx_batch.gd")
# 总开关与单项对照需共用PF-82 的取值。
static var pf82_base := PerfFlags.baseline("PF-82")
static var pf82_trace := OS.get_cmdline_user_args().has("--pf82-stages")
static var pf82_hook := Callable()
## 低内存档：PF-86 的档位判定做好之前先用 `--low-mem` 参数代替（`--no-low-mem` 强制关）；PF-86 开机时直接写这个静态变量即可
static var low_mem := OS.get_cmdline_user_args().has("--low-mem") and not OS.get_cmdline_user_args().has("--no-low-mem")
# 学院独有的空间和界面材质需要在黑幕内真正绘制。天空由昼夜环境直接绘制，不能套到预热面片上。
const ACADEMY_SKY := "res://shaders/academy/ac_sky.gdshader"
const ACADEMY_SHADERS: Array[String] = [
	"res://shaders/academy/ac_arena.gdshader", "res://shaders/academy/ac_build.gdshader",
	"res://shaders/academy/ac_glow.gdshader", "res://shaders/academy/ac_motes.gdshader",
	"res://shaders/academy/ac_npc.gdshader", "res://shaders/academy/ac_portal.gdshader",
	"res://shaders/academy/ac_screen.gdshader", "res://shaders/academy/ac_sign.gdshader",
	"res://shaders/academy/ac_warp.gdshader", "res://shaders/academy/ac_ring.gdshader",
	"res://shaders/academy/ac_meteor.gdshader", ACADEMY_SKY,
]

## H1：旧毛笔遮罩只在对照档插入，普通大厅不再需要单独过滤它。
const HALL_SKIP_SHADERS: Array[String] = ["res://shaders/creature_dead.gdshader"]
## 网页读数：wasm 堆（web_probe / PF-60 / PF-80 页面钩子抓到的 Memory）、活着的 GL 程序数、累计 linkProgram 次数（只有 PF-80 钩子有）
const PF82_JS := "(function(){try{var c=null,h=window.__xxmem;try{if(window.__mem&&window.__mem.wasm)c=window.__mem.wasm.buffer;}catch(e){}try{if(!c&&window.__pf60h&&window.__pf60h.wasm)c=window.__pf60h.wasm.buffer;}catch(e){}try{if(!c&&h&&h.wasm)c=h.wasm.buffer;}catch(e){}return (c?c.byteLength/1048576:-1).toFixed(2)+','+(h?h.prog:-1)+','+(h?h.link:-1);}catch(e){return '-1,-1,-1';}})()"


## PF-82：记一段读数。env = 环境名，step = 刚做完的那段；给了 host 就顺带数 main._keep 留住了几份材质
static func _pf82_stage(env: String, step: String, host: Node = null) -> void:
	if not pf82_trace and not pf82_hook.is_valid():
		return
	var mb := 1.0 / 1048576.0
	var d := {"env": env, "step": step, "t_ms": Time.get_ticks_msec(), "frame": Engine.get_process_frames(),
		"static_mb": float(OS.get_static_memory_usage()) * mb, "peak_mb": float(OS.get_static_memory_peak_usage()) * mb,
		"tex_mb": Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) * mb,
		"buf_mb": Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) * mb,
		"vid_mb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) * mb,
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), "objs": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"res": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"keep": -1, "wasm_mb": -1.0, "prog": -1, "link": -1}
	if host != null and is_instance_valid(host):
		var kp: Variant = host.get("_keep")
		if kp is Dictionary:
			d["keep"] = (kp as Dictionary).size()
	if OS.has_feature("web"):
		var parts := str(JavaScriptBridge.eval(PF82_JS, true)).split(",")
		if parts.size() >= 3:
			d["wasm_mb"] = float(parts[0])
			d["prog"] = int(parts[1])
			d["link"] = int(parts[2])
	if pf82_trace:
		print("PF82 STAGE %s｜%s｜t=%d ms 帧 %d｜静态 %.1f 峰值 %.1f MB｜贴图 %.1f 缓冲 %.1f 显存 %.1f MB｜节点 %d 对象 %d 资源 %d 孤儿 %d｜留住材质 %d｜wasm %.1f MB GL程序 %d 链接 %d" % [
			env, step, int(d["t_ms"]), int(d["frame"]), float(d["static_mb"]), float(d["peak_mb"]), float(d["tex_mb"]), float(d["buf_mb"]),
			float(d["vid_mb"]), int(d["nodes"]), int(d["objs"]), int(d["res"]), int(d["orphans"]), int(d["keep"]), float(d["wasm_mb"]),
			int(d["prog"]), int(d["link"])])
	if pf82_hook.is_valid():
		pf82_hook.call(d)


## PF-82：分帧批次里「又做完了几项」时记一段（英雄招式逐项归因）。seen = [上次记到第几项]；order 是这一批的技能路径（common 时第 1 项是通用样本）
static func _pf82_units(env: String, tag: String, plan: Dictionary, seen: Array, common: bool, host: Node) -> void:
	if not pf82_trace and not pf82_hook.is_valid():
		return
	var ud := int(plan["units_done"])
	if ud == int(seen[0]):
		return
	seen[0] = ud
	var order: Array = plan["order"]
	var i := ud - (2 if common else 1)
	var what := "通用样本" if i < 0 else (str(order[i]).get_file() if i < order.size() else "?")
	_pf82_stage(env, "%s %d/%d 项（到 %s）" % [tag, ud, int(plan["units"]), what], host)


## PF-82 H2：主城开机要不要读娜露梅刀光。判断不了主角配装（_own_hero_kits 返回空）时照旧读
static func _pf82_hall_sword(player: Player) -> bool:
	var own := _own_hero_kits(player, false)
	# 苍鸿换用三代脚本后仍继承原来的斩击。按武器表查当前入口，避免有剑时漏掉首刀预热。
	var heroes := preload("res://scripts/hero_defs.gd")
	var sword := str(heroes.def_of(heroes.weapon_hero("sword")).get("kit", ""))
	return own.is_empty() or sword.is_empty() or own.has(sword)


static func _frames(tree: SceneTree, n: int) -> void:
	for i in n:
		await tree.process_frame


## PF-55f：--warm-trace 分段打印。t0 = 本轮开始的 msec；帧号用 Engine.get_process_frames()，和探针的 rAF 帧对得上先后。
static func _trace(env: String, step: String, t0: int) -> void:
	if trace:
		print("[warm-trace] %s %s +%d ms（帧 %d）" % [env, step, Time.get_ticks_msec() - t0, Engine.get_process_frames()])


## PF-55f：关卡是不是涩谷（按脚本路径认，同 _solo_hero_kits 的白名单口径）
static func _is_city(host: Node) -> bool:
	var lv: Variant = host.get("level")
	if lv == null or not is_instance_valid(lv):
		return false
	var scr := (lv as Node).get_script() as Script
	return scr != null and scr.resource_path in [CITY_LEVEL_PATH, CITY_ROOM_PATH]


# PF-156：扩城使用主包脚本预载的着色器和分片挂载后才绑定的纹理。只取已建的模块，
# 不按包名猜是否启用，也不查找整个关卡。看不见的气泡、看穿车、雨丝等同样需要首绘。
static func _city_variant(groups: Dictionary, src: GeometryInstance3D, mat: Material) -> void:
	var m := mat as ShaderMaterial
	if m == null or m.shader == null:
		return
	var flags := int(src.cast_shadow) << 3
	if src is MultiMeshInstance3D:
		var mm := (src as MultiMeshInstance3D).multimesh
		if mm == null:
			return
		flags |= 1 | (2 if mm.use_colors else 0) | (4 if mm.use_custom_data else 0)
	if not groups.has(m.shader):
		groups[m.shader] = {}
	# 同一程序的实例通道和投影路径可能不同。参数、贴图仍借实材质，不往关卡写入样本值。
	var variants: Dictionary = groups[m.shader]
	if not variants.has(flags):
		variants[flags] = m


static func _city_materials(groups: Dictionary, src: GeometryInstance3D, module: Node, field: String) -> void:
	var mat := src.material_override
	if mat != null:
		_city_variant(groups, src, mat)
		# 受损与看穿在第一次破坏或挡人时才替换，静态收集会漏掉。借用同一个绘制路径。
		if field == "hero_view" and mat == module.get("mat"):
			_city_variant(groups, src, module.get("mat_dk"))
		elif field == "life" and src is MultiMeshInstance3D and mat is ShaderMaterial:
			var sh := (mat as ShaderMaterial).shader
			if CityLite.file_of(sh) == "cl_prop.gdshader":
				_city_variant(groups, src, module.get("mat_car_see"))
		return
	# 外圈分区把材质写在网格表面，没有覆盖材质。
	if src is MeshInstance3D:
		var mi := src as MeshInstance3D
		if mi.mesh != null:
			for i in mi.mesh.get_surface_count():
				_city_variant(groups, src, mi.get_active_material(i))
	elif src is MultiMeshInstance3D:
		var mm := (src as MultiMeshInstance3D).multimesh
		if mm != null and mm.mesh != null:
			for i in mm.mesh.get_surface_count():
				_city_variant(groups, src, mm.mesh.surface_get_material(i))


# 一个三角形提供扩城公用顶点通道。楼号、骨号和动画帧都用合法的第零项。
# 不能借整张实景 MultiMesh 改可见数，也不能让空闲时零实例的批次漏编。
static func _city_probe_mesh() -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.08, -0.08, 0), Vector3(0, 0.08, 0), Vector3(0.08, -0.08, 0)])
	a[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
	a[Mesh.ARRAY_COLOR] = PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE])
	a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO, Vector2.UP, Vector2.RIGHT])
	a[Mesh.ARRAY_TEX_UV2] = PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return mesh


static func _city_sample(mesh: Mesh, mat: ShaderMaterial, flags: int) -> GeometryInstance3D:
	var sample: GeometryInstance3D
	if flags & 1:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = bool(flags & 2)
		mm.use_custom_data = bool(flags & 4)
		mm.mesh = mesh
		mm.instance_count = 1
		mm.set_instance_transform(0, Transform3D.IDENTITY)
		if mm.use_colors:
			mm.set_instance_color(0, Color.WHITE)
		if mm.use_custom_data:
			mm.set_instance_custom_data(0, Color(0, 0, 0, 1))
		var inst := MultiMeshInstance3D.new()
		inst.multimesh = mm
		sample = inst
	else:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		sample = mi
	sample.cast_shadow = flags >> 3
	sample.material_override = mat
	return sample


# 样本只属于本次装入的关卡。断线或交出相机就停止，不能挪动后来启用的镜头。
static func _city_active(level: Node, c3: Camera3D, cover: Callable) -> bool:
	return is_instance_valid(level) and level.is_inside_tree() and not level.is_queued_for_deletion() \
			and is_instance_valid(c3) and c3.is_inside_tree() and c3.is_current() \
			and (cover.is_null() or (cover.is_valid() and bool(cover.call())))


static func warm_city_views(level: Node, c3: Camera3D, room_cover := Callable()) -> int:
	if not is_instance_valid(level) or PerfFlags.baseline("PF-156", OS.get_cmdline_user_args()):
		return 0
	var total := 0
	var mesh: ArrayMesh
	for field: String in ["ext", "coast_view", "machi_view", "up", "life", "hero_view"]:
		var module := level.get(field) as Node
		if not is_instance_valid(module) or not module.is_inside_tree() or module.is_queued_for_deletion():
			continue
		if not _city_active(level, c3, room_cover):
			return -1
		var tree := level.get_tree()
		var t0 := Time.get_ticks_usec()
		var started := t0
		var cpu := 0
		var groups := {}
		var sources := module.find_children("*", "GeometryInstance3D", true, false)
		for i in sources.size():
			if is_instance_valid(sources[i]):
				_city_materials(groups, sources[i] as GeometryInstance3D, module, field)
			# 只在装入时遍历当前模块。特别大的海岸和街区每 64 件检查一次建样预算。
			if (i & 63) == 63 and Time.get_ticks_usec() - started >= 2000:
				cpu += Time.get_ticks_usec() - started
				await tree.process_frame
				if not _city_active(level, c3, room_cover) or not is_instance_valid(module) or not module.is_inside_tree():
					return -1
				started = Time.get_ticks_usec()
		cpu += Time.get_ticks_usec() - started
		if groups.is_empty():
			continue
		if mesh == null:
			mesh = _city_probe_mesh()
		var variants := []
		for shader: Shader in groups:
			for flags: int in groups[shader]:
				variants.append([groups[shader][flags], flags])
		if trace:
			print("[warm-trace] city ", field, " nodes=", sources.size(), " variants=", variants.size(), " collect_us=", cpu)
		# 按实际光照分无光与点光两轮。独立样本根随关卡退树，不向外缓存任何材质或内容票。
		# 和主清单共用首绘批量，遵守地图制作性能要求 MS-48 手机档每批一个程序。
		var limit := SHADER_BATCH_LITE if Vfx.lite else SHADER_BATCH
		for base in range(0, variants.size(), limit):
			var holder := Node3D.new()
			level.add_child(holder)
			holder.global_transform = c3.global_transform.translated_local(Vector3(0, 0, -5))
			var light: OmniLight3D
			if Vfx.lights:
				light = OmniLight3D.new()
				light.omni_range = 90.0
				light.light_energy = 0.002
				light.visible = false
				holder.add_child(light)
				light.position = Vector3(0, 0, 5)
			for i in range(base, mini(variants.size(), base + limit)):
				var g := _city_sample(mesh, variants[i][0], variants[i][1])
				holder.add_child(g)
				g.position.x = float(i - base) * 0.2 - 0.5
			# 房间低档同一材质要画两帧，但第二帧可以和下一件首绘共用。每帧只新增一个程序，
			# 保留末件的完整等待，让清场、换光和取消仍在本批内完成。
			var overlap := (light == null and limit == 1 and base + limit < variants.size()
					and OS.has_feature("web") and room_cover.is_valid())
			for frame in (1 if overlap else (4 if light != null else 2)):
				if frame == 2:
					light.visible = true
				await tree.process_frame
				if not _city_active(level, c3, room_cover) or not is_instance_valid(holder) \
						or not is_instance_valid(module) or not module.is_inside_tree() or module.is_queued_for_deletion():
					if is_instance_valid(holder):
						holder.queue_free()
					return -1
			if overlap:
				# 结束时只回收这一件，场景提前销毁则由节点自行断开监听。
				tree.process_frame.connect(holder.queue_free, CONNECT_ONE_SHOT)
			else:
				holder.queue_free()
		total += variants.size()
		if trace:
			_trace("city", field + " 试画完成", int(t0 / 1000))
	return total


## PF-55f：联机开着没有（开着就可能有别的玩家：皮肤、剑气、披风都可能出现，不裁）
static func _net_on(host: Node) -> bool:
	if bool(host.get("_server_room")):
		return true      # 正式房间不用老的 net 节点，它一直是没连上的样子
	var net := host.get("net") as Node
	if not is_instance_valid(net):
		return false
	var active: Variant = net.get("active")
	return not (active is bool) or bool(active)


## 把四周画一遍：场景里常驻的东西（大厅的剑冢 / 择境门 / 斗法台，大世界的海、远景、搜点……）同样是第一次进画面才现编着色器，
## 而载入时镜头只朝着一个方向 —— 不做这一步，玩家进场后头一回转镜头就卡（网页版实测：一圈现编十几个，最长的一帧好几秒）。
## 做法：临时放一台广角相机在镜头原位，朝六个水平方向、再朝上朝下各画两帧；跟随相机自己的朝向 / 视野一点不动。
## 只编得到「站在出生点看得见」的东西：远裁面之外的、之后才生成的，还是要等第一次看见。
static func _sweep(tree: SceneTree, holder: Node3D, c3: Camera3D, room_cover: Callable) -> bool:
	# PF-148：样本挂在主场景，断线回厅后仍会走到这里。旧轮次不能再借镜头，也不能顶替后来启用的相机。
	var room := not room_cover.is_null()
	if room and (not room_cover.is_valid() or not room_cover.call()):
		return false
	var vp := holder.get_viewport()
	var prev := vp.get_camera_3d() if vp != null else null
	if room and (not is_instance_valid(c3) or prev != c3):
		return false
	var eye := Camera3D.new()
	eye.fov = 110.0      # 竖直视野；横屏时水平约 137°，竖屏（9:16）也有 78°，六个方向都盖得满一圈
	eye.near = c3.near
	eye.far = c3.far
	eye.cull_mask = c3.cull_mask
	holder.add_child(eye)
	var views: Array[Basis] = []
	for i in 6:
		views.append(Basis(Vector3.UP, TAU * float(i) / 6.0))
	views.append(Basis(Vector3.RIGHT, 1.45))
	views.append(Basis(Vector3.RIGHT, -1.45))
	eye.make_current()
	var complete := true
	for b in views:
		eye.global_transform = Transform3D(b, c3.global_position)
		# 环视中也可能断线，不能等一个方向的两帧都结束才检查。正常仍是八向各两帧。
		for frame in 2:
			await tree.process_frame
			if room and (not room_cover.is_valid() or not room_cover.call()
					or not is_instance_valid(c3) or not is_instance_valid(eye) or not eye.is_current()):
				complete = false
				break
		if not complete:
			break
	# 只有临时镜头仍占用视口时才交回原相机，其他场景已经接管时只释放自己的节点。
	if is_instance_valid(eye):
		if eye.is_current() and is_instance_valid(prev) and prev.is_inside_tree() and not prev.is_queued_for_deletion():
			prev.make_current()
		eye.queue_free()
	return complete


## 放一批东西出来：新冒出来的节点当场定住（不让它自己播完消失），无光画两帧、有光画两帧，然后清掉
## phases = 2：无光、有光各画两帧（场景里常驻的东西：远处没有光、打起来身边有闪光，两种都会遇到）；
## phases = 1：只在有光的状态下画（战斗特效总是出现在主角身边 / 自带闪光，基本只会遇到有光的那一种，省一半编译时间）
static func _batch(tree: SceneTree, roots: Array, lights: Node3D, spawn: Callable, freeze := true, phases := 1) -> void:
	var before := {}
	for r: Node in roots:
		for c in r.get_children():
			before[c] = true
	spawn.call()
	var made: Array = []
	for r: Node in roots:
		for c in r.get_children():
			if not before.has(c) and c is Node3D:      # 只管画面上的东西；音效播放器、计时器这些别人新建的节点不碰
				if freeze:
					c.process_mode = Node.PROCESS_MODE_DISABLED
				made.append(c)
	if not Vfx.lights:
		# 手机档没有动态点光（main.gd 的 _apply_mobile_tier）：实际只会遇到「无光」这一种，就只编这一种
		lights.visible = false
		await _frames(tree, 2)
	else:
		if phases >= 2:
			lights.visible = false
			await _frames(tree, 2)
		lights.visible = true
		await _frames(tree, 2)
	for c in made:
		if is_instance_valid(c):
			c.queue_free()


# 涩谷光晕在放行导航后才更新。加色材质即使与默认画布的程序源码指纹相同，也会在
# 第一次画贴图和星芒时分别链接。只借用真实材质和贴图，不挪动光晕，也不触发遮挡检测。
class _RoomFlareSample extends Node2D:
	var glow: Texture2D

	func _draw() -> void:
		draw_texture_rect(glow, Rect2(0, 0, 4, 4), false)
		draw_colored_polygon(PackedVector2Array([Vector2(4, 0), Vector2(8, 0), Vector2(6, 4)]), Color.WHITE)


# PF-148：只隐藏城市几何的父节点，遮幕掀开、离树都会自行恢复。返回借用的城市节点，条件不满足时返回空。
static func _pause_room_city(view: Node, room_cover: Callable) -> Node3D:
	if not is_instance_valid(view) or not room_cover.is_valid() or not room_cover.call():
		return null
	var geometry := view.get("world") as Node3D
	if is_instance_valid(geometry):
		geometry.call("pause_room_draws", room_cover)
	return geometry


static func _room_flare_sample(host: Node, view: Node, epoch: int, layer: CanvasLayer) -> void:
	# 序列帧和音效会跨帧等待，旧轮次此时可能已取消。只在本轮原有的全黑画面里试画一次。
	if pf82_base or not is_instance_valid(view) or view.is_queued_for_deletion() or not view.is_inside_tree() \
			or host.get("level") != view or host.get("_room_round") != epoch or host.get("_room_state") != "ready" \
			or not host.get("_room_warming") or not host.get("_switching"):
		return
	var ui := host.get("level_ui") as Node
	var veil := ui.get("_fade") as ColorRect if is_instance_valid(ui) else null
	if not is_instance_valid(veil) or not veil.is_visible_in_tree() or veil.color.a < 0.999:
		return
	var flare := view.get("_flare") as Control
	if not is_instance_valid(flare) or not flare.is_inside_tree() or flare.is_queued_for_deletion():
		return
	var blend := flare.material as CanvasItemMaterial
	var glow := flare.get("_glow") as Texture2D
	if blend == null or blend.blend_mode != CanvasItemMaterial.BLEND_MODE_ADD or glow == null:
		return
	var sample := _RoomFlareSample.new()
	sample.material = blend
	sample.glow = glow
	layer.add_child(sample)
	# 不加入批次等待。正常下一帧释放，取消时也由原有遮幕样本容器兜底回收。
	layer.get_tree().process_frame.connect(sample.queue_free, CONNECT_ONE_SHOT)


## 一个着色器套到一个能画出来的东西上：空间着色器 → 小面片；粒子着色器 → 小粒子系统；界面着色器 → 小色块
static func _spawn_shader(path: String, holder: Node3D, layer: CanvasLayer, quad: Mesh, slot: Vector3) -> void:
	var sh := load(path) as Shader
	if sh == null:
		return
	var mat := ShaderMaterial.new()
	mat.shader = sh
	var mode := sh.get_mode()
	if mode == Shader.MODE_SPATIAL:
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(mi)
		mi.global_position = slot
		mi.scale = Vector3.ONE * 0.3
	elif mode == Shader.MODE_PARTICLES:
		var gp := GPUParticles3D.new()
		gp.amount = 4
		gp.lifetime = 1.0
		gp.process_material = mat
		gp.draw_pass_1 = quad
		holder.add_child(gp)
		gp.global_position = slot
	elif mode == Shader.MODE_CANVAS_ITEM:
		var cr := ColorRect.new()
		cr.size = Vector2(8.0, 8.0)
		cr.material = mat
		layer.add_child(cr)


## 主角身上此刻没在显示的网格 / 粒子（御剑、护体罩、遁光……）：照原样的网格和材质各复制一份摆出来
static func _spawn_hidden(player: Node3D, holder: Node3D, at: Vector3, right: Vector3, fwd: Vector3) -> void:
	var k := 0
	for n in player.find_children("*", "GeometryInstance3D", true, false):
		var gi := n as GeometryInstance3D
		var copy: Node3D = null
		if gi is GPUParticles3D:
			if (gi as GPUParticles3D).emitting and gi.is_visible_in_tree():
				continue
			copy = gi.duplicate(0) as Node3D
			(copy as GPUParticles3D).emitting = true
			(copy as GPUParticles3D).one_shot = false
		elif gi is MeshInstance3D:
			var src := gi as MeshInstance3D
			if gi.is_visible_in_tree() or src.mesh == null:
				continue
			var mi := MeshInstance3D.new()
			mi.mesh = src.mesh
			mi.material_override = src.material_override
			mi.material_overlay = src.material_overlay
			for si in src.get_surface_override_material_count():
				mi.set_surface_override_material(si, src.get_surface_override_material(si))
			copy = mi
		elif gi is MultiMeshInstance3D:
			if gi.is_visible_in_tree():
				continue
			copy = gi.duplicate(0) as Node3D
		if copy == null:
			continue
		copy.visible = true
		holder.add_child(copy)
		copy.global_position = at + right * (float(k % 9) - 4.0) * 0.6 + fwd * float(k / 9) * 0.6
		k += 1


## PF-14d：PF-00w 第二轮 Web 日志 hp2_1/2 中，默认皮肤的黑场没画到披风，首次飞扑也才画到星芒。
## PF-55f：with_cape / with_hit 让网页档把披风和星芒拆成两批（位置算法不变）
static func _spawn_world_combat(holder: Node3D, c3: Camera3D, col: Color, with_cape := true, with_hit := true) -> void:
	var shoulder := Node3D.new()
	holder.add_child(shoulder)
	# 放在镜头前的日光阴影范围内，复用入树建面来覆盖真实披风的颜色与投影通道。
	shoulder.global_transform = Transform3D(c3.global_basis, c3.global_position - c3.global_basis.z * 4.0)
	if with_cape:
		var cape := CapeCloth.new()
		cape.upper = shoulder
		cape.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		shoulder.add_child(cape)

	# 轻击和重手共用着色器；实战入口保留公告板、材质状态和墨线差异，_batch 会暂停绑定的补间。
	if with_hit:
		var hit_at := shoulder.global_position - c3.global_basis.z
		var right := c3.global_basis.x
		ComicHit.burst(hit_at - right, col, false, 1.5)
		ComicHit.burst(hit_at + right, col, true, 3.2)


## ---------- 新图（沙海古墟 / 天工秘所）----------

## 这张新图会刷的怪 / 精英 / 首领：[[ex_mobs 的 id, 精英?], …]，按实际用到的模型去重（ex_mobs.gd 的 MOBS 里 map 是这张图的）。
## 沙渊巨虫是程序拼的体节方块（model "-"），不在这里建
static func _ex_mob_list(map_id: String) -> Array:
	var out: Array = []
	if map_id == "" or not ResourceLoader.exists(EX_MOBS):
		return out
	var em: GDScript = load(EX_MOBS)
	if em == null:
		return out
	var mobs: Variant = em.get_script_constant_map().get("MOBS")
	if not (mobs is Dictionary):
		return out
	var seen := {}
	for id: String in (mobs as Dictionary):
		var d: Dictionary = mobs[id]
		if str(d.get("map", "")) != map_id or str(d.get("model", "-")) == "-":
			continue
		var forms: Array = []
		if not bool(d.get("elite_only", false)) or bool(d.get("boss", false)):
			forms.append([str(d["model"]), false])
		if not bool(d.get("boss", false)) and (d.has("elite_model") or bool(d.get("elite_only", false))):
			forms.append([str(d.get("elite_model", d["model"])), true])
		for f: Array in forms:
			if not seen.has(f[0]):
				seen[f[0]] = true
				out.append([id, f[1]])
	return out


## 东京 / 旧金山这一关要预热的怪和巢穴首领，同 _ex_mob_list 的格式。模型包还没到手的不算
static func _level_mobs(host: Node) -> Array:
	var map: String = LEVEL_MOBS.get(str(host.get("_level_id")), "")
	var content := host.get_node_or_null("/root/Content")
	return _ex_mob_list(map).filter(func(f: Array) -> bool:
		var key := _mob_model(f)
		return not Models.MODEL_PACK.has(key) or (content != null and bool(content.call("is_ready", Models.MODEL_PACK[key]))))


static func _mob_model(f: Array) -> String:
	var d: Dictionary = (load(EX_MOBS) as GDScript).get_script_constant_map()["MOBS"][f[0]]
	return str(d.get("elite_model", d["model"]) if bool(f[1]) else d["model"])


## 趁黑幕一帧读一种，顺带在镜头前画一帧把贴图传上去。模型随地图归还，再进来 _envs 还记着「热过」不会重摆，所以每次进图都读
static func _read_mobs(host: Node, c3: Camera3D, mobs: Array) -> void:
	await _read_models(host, c3, mobs.map(_mob_model))


## 搜点摆的保险柜、电脑、纸箱这些，走近才摆，头一次会现读
const SITE_PROPS: Array[String] = ["cprop_trash", "cprop_crate", "cprop_fridge", "cprop_medkit", "cprop_safe", "cprop_pc", "cprop_safe_big", "cprop_cone", "cprop_cargo"]


static func _read_models(host: Node, c3: Camera3D, keys: Array) -> void:
	var level := host.get("level") as Node
	for key: String in keys:
		var box := Node3D.new()
		level.add_child(box)
		box.global_position = c3.global_position - c3.global_basis.z * 12.0
		Models.place(key, box)
		await host.get_tree().process_frame
		if not is_instance_valid(level) or host.get("level") != level:
			return
		box.queue_free()


## 摆一只新图的怪（只为画一遍）：new 一只 raid_mob、ex_mobs.setup 填表（数值无所谓，只要造型），挂受击闪光层；_batch 会定住、清掉
static func _spawn_ex_mob(player: Player, holder: Node3D, id: String, elite: bool, q: Vector3) -> Node3D:
	if not ResourceLoader.exists(RAID_MOB):
		return null
	var m: Node3D = (load(RAID_MOB) as GDScript).new()
	m.set("player", player)
	(load(EX_MOBS) as GDScript).call("setup", m, id, elite)
	var fy := q.y
	m.set("floor_fn", func(_x: float, _z: float) -> float: return fy)
	m.position = q
	holder.add_child(m)
	if m.has_method("_set_overlay"):
		m.set("_flash", 1.0)
		m.call("_set_overlay", true)
	return m


## 新图里第一次出现才现编的几种材质（都照原处的写法；能拿到关卡里那一份就直接用那一份）：
##   首领弹幕（boss_bullet.gdshader，MultiMesh 带颜色 + 自定义数据，ex_boss.gd 的弹幕池）
##   边界：沙漠「沙暴幕」/ 研究所「禁制光幕」（grid_world._build_boundary：不受光 + 透明 + 不写深度 + 顶点色；沙漠开雾、研究所加法混合）
##   飘浮物（ex_level._build_motes：CPUParticles3D + 小方块 + 不受光顶点色）
##   苍鸿：新月剑气 / 天斩（kit_canghong.remote_wave 只画不判）、剑域光环（_domain_fx：环面 + 不受光 + 加法）
## PF-55f：remote = false 时不画「别人那边」的苍鸿剑气（单机涩谷没有别的玩家）；涩谷调用时 hero_only = true，
## 不摆首领弹幕 / 边界幕 / 飘浮物（这三样只有沙海、天工的 ex_boss / grid_world / ex_level 有，涩谷没有）。
static func _ex_fx(host: Node, holder: Node3D, at: Vector3, right: Vector3, up: Vector3, fwd: Vector3, col: Color, hero_only: bool, gates: bool, remote := true) -> void:
	var lv: Variant = host.get("level")
	var level: Node = lv if lv != null and is_instance_valid(lv) else null
	if not hero_only:
		# 首领弹幕
		var bsh: Shader = (load(BOSS_BULLET) as Shader) if ResourceLoader.exists(BOSS_BULLET) else null
		if bsh != null:
			for k in 2:
				var mat := ShaderMaterial.new()
				mat.shader = bsh
				mat.set_shader_parameter("stretch", 1.0 if k == 0 else 3.2)
				mat.set_shader_parameter("core", 0.4 if k == 0 else 0.3)
				mat.set_shader_parameter("max_ang", 0.05)
				var qm := QuadMesh.new()
				qm.size = Vector2.ONE
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.use_colors = true
				mm.use_custom_data = true
				mm.mesh = qm
				mm.instance_count = 3
				for j in 3:
					mm.set_instance_transform(j, Transform3D(Basis.IDENTITY, at + right * (float(j) - 1.0) * 0.8 + up * (1.2 + 0.8 * float(k))))
					mm.set_instance_color(j, col)
					mm.set_instance_custom_data(j, Color(fwd.x, fwd.y, fwd.z, 0.4))
				var mmi := MultiMeshInstance3D.new()
				mmi.multimesh = mm
				mmi.material_override = mat
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mmi.custom_aabb = AABB(Vector3(-3000, -300, -3000), Vector3(6000, 1200, 6000))
				holder.add_child(mmi)
		# 边界幕：关卡里那一份材质，套在一块同样顶点格式（位置 / 法线 / 颜色 / 索引）的小面片上
		var cm: Material = null
		var world: Variant = level.get("world") if level != null else null
		var bnd: Variant = (world as Node).get("boundary") if world != null and is_instance_valid(world) else null
		if bnd != null and is_instance_valid(bnd):
			var cur := (bnd as Node).get_node_or_null("Curtain") as MeshInstance3D
			if cur != null:
				cm = cur.material_override
		if cm == null:
			var sm := StandardMaterial3D.new()
			sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			sm.cull_mode = BaseMaterial3D.CULL_DISABLED
			sm.vertex_color_use_as_albedo = true
			sm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			if level != null and str(level.get("map_id")) == "lab":
				sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			else:
				sm.fog_enabled = true
			cm = sm
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		var c0 := at - right * 2.6 + up * 1.0
		arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([c0, c0 + right * 0.6, c0 + right * 0.6 + up * 0.6, c0 + up * 0.6])
		arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([-fwd, -fwd, -fwd, -fwd])
		arrays[Mesh.ARRAY_COLOR] = PackedColorArray([Color(0.88, 0.7, 0.46, 0.5), Color(0.88, 0.7, 0.46, 0.5), Color(0.88, 0.7, 0.46, 0.2), Color(0.88, 0.7, 0.46, 0.2)])
		arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var cmi := MeshInstance3D.new()
		cmi.mesh = am
		cmi.material_override = cm
		cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(cmi)
		# 飘浮物：关卡里那一个复制一份（共用网格和材质），摆到镜头前
		var mo: Variant = level.get("motes") if level != null else null
		var cp: CPUParticles3D = null
		if mo != null and is_instance_valid(mo) and mo is CPUParticles3D:
			cp = (mo as CPUParticles3D).duplicate(0) as CPUParticles3D
		if cp == null:
			cp = CPUParticles3D.new()
			cp.amount = 8
			var bm := BoxMesh.new()
			bm.size = Vector3.ONE * 0.16
			var mmat := StandardMaterial3D.new()
			mmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mmat.albedo_color = Color(2.4, 2.4, 2.4)
			mmat.vertex_color_use_as_albedo = true
			bm.material = mmat
			cp.mesh = bm
			cp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cp.local_coords = false
		cp.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		cp.emission_box_extents = Vector3(0.6, 0.6, 0.6)
		cp.emitting = true
		holder.add_child(cp)
		cp.global_position = at + right * 2.4 + up * 1.0
	# 苍鸿的新月剑气（小的断月、大的天斩）：别人那边画剑气走的就是这一个
	if remote and ResourceLoader.exists(KIT_CANGHONG):
		var kc: GDScript = load(KIT_CANGHONG)
		if kc != null:
			kc.call("remote_wave", at - up * 0.4 - right * 1.2, fwd, 0.3, false, col)
			kc.call("remote_wave", at - up * 0.4 + right * 1.2, fwd, -0.3, true, col)
	# 御剑的大罡剑阵（英雄档里觉醒就能放，以前只有大乘才有）：旋涡剑门（space_gate.gd：门口 / 旋涡 / 光锥 / 光环 + 两种粒子）、
	# 剑门里探出来的金剑（剑光样式 4，带 emerge）、四字题字。兼容渲染器第一次画剑门要现编七八个着色器，
	# 不预热的话演出开头会卡出好几秒的长帧（P_fix 第 4 项：--hero-test 网页档那一遍就是被这几帧拖得没打到木桩）。
	# 只在新图档、自己是御剑时摆（别人放的剑阵在本机不画剑门；主城开机预热不加，免得网页版开机再多等七八秒）
	if gates and ResourceLoader.exists(SPACE_GATE):
		var sg: GDScript = load(SPACE_GATE)
		var g: Node3D = sg.call("open", at + up * 1.8 + right * 1.6, -fwd, 0.6, 3.0) if sg != null else null
		if g != null and g.has_method("_apply"):
			g.call("_apply", 0.6)      # 直接摆成张开到最大的样子（定住以后不会自己张开）
		var gold := Color(1.0, 0.8, 0.34)
		Proj.launch(host.get("player") as Player, Proj.K.SWORD, at + up * 1.8 - right * 1.6, null, at + up * 1.8 - right * 1.6 + fwd * 4.0,
				{"dmg": 0.0, "color": gold, "speed": 120.0, "straight": true, "art": 6, "light": true, "style": 4, "tw": 0.2, "tl": 0.32,
				 "scale": 1.8, "life": 0.6, "sfx": false})
		Proj.launch(host.get("player") as Player, Proj.K.SWORD, at + up * 2.4, null, at + up * 2.4 + fwd * 4.0,
				{"dmg": 0.0, "color": gold, "speed": 120.0, "hold": 0.6, "straight": true, "art": 6, "light": true, "style": 4, "tw": 0.2, "tl": 0.32,
				 "scale": 1.8, "emerge": true, "emerge_t": 0.5, "life": 1.2, "sfx": false})
		Calligraphy.show_text("大罡剑阵", at + up * 0.6 + right * 3.0, gold, 1.35, 0.35)
	# 剑域光环
	var tm := TorusMesh.new()
	tm.inner_radius = 0.52
	tm.outer_radius = 0.6
	tm.rings = 16
	tm.ring_segments = 4
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	dm.albedo_color = Color(Color.WHITE.lerp(col, 0.5), 0.55)
	dm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var dmi := MeshInstance3D.new()
	dmi.mesh = tm
	dmi.material_override = dm
	dmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(dmi)
	dmi.global_position = at - up * 1.6


## 只对已经核对过战斗单位类型的单机关卡裁剪；ex 标签也可能是斗法场或教学，不能拿标签推断对手。
static func _solo_hero_kits(host: Node, player: Player, tag: String, raid: Variant) -> Dictionary:
	if tag not in ["raid", "meadow", "ex"]:
		return {}
	if bool(host.get("_server_room")):
		# 房间里别人可能用任何一套招式，全量预热要编三十多个脚本，手机黑幕等不起。只保证自己出招不卡，别人的首招照旧现编。
		# 已有但没绑定的传承也不预热：满级号十几套全编，黑鲨 4S 进涩谷从 21 秒涨到 33 秒
		return _own_hero_kits(player, false)
	var net := host.get("net") as Node
	if not is_instance_valid(net):
		return {}
	var active: Variant = net.get("active")
	if not active is bool or active:
		return {}
	var level := host.get("level") as Node
	if not is_instance_valid(level):
		return {}
	var scene := level.get_script() as Script
	if scene == null or scene.resource_path not in [
		"res://scripts/city/city_level.gd", # 只预读仍可进入的地图（木兰 / 沙海 / 天工 12-10 已下线）；旧金山 / 纽约 / 东京塔未核对战斗单位类型，走全量。
	]:
		return {}
	# 已核对的 RaidManager 道友 / 修士用 AirFoe 原生招式，怪和首领走 RaidMob / ExBoss；都不装英雄技能脚本。
	if raid != null:
		if not raid is Node or not is_instance_valid(raid):
			return {}
		var manager := (raid as Node).get_script() as Script
		if manager == null or manager.resource_path != "res://scripts/raid_manager.gd":
			return {}
	return _own_hero_kits(player, true)


## 本机主角自己会用到的技能钩子：当前英雄 + 能切的武器 + 法诀 + 本命 / 正在生效的传承；
## with_owned：再加上局内可能新绑定的已有传承（没开历练锁时）。判断不了返回空 = 调用方走全量。
## PF-11d 第 2 轮从 _solo_hero_kits 抽出来（主城黑幕只建这几项，其余挪到主城空闲后台），判定逻辑原样。
static func _own_hero_kits(player: Player, with_owned: bool) -> Dictionary:
	var hero_kit := str(player.hero_def.get("kit", ""))
	if hero_kit.is_empty() or not is_instance_valid(player.fruit):
		return {}
	var only := {hero_kit: true}
	# 换武器会连招式表一起换，法诀则借拳表，所以还得单独加法诀钩子。
	var hero_defs := preload("res://scripts/hero_defs.gd")
	for weapon: String in player.weapons_open():
		var path := str(hero_defs.def_of(hero_defs.weapon_hero(weapon)).get("kit", ""))
		if path.is_empty():
			return {}
		only[path] = true
		if weapon == "fajue":
			only["res://scripts/fajue/fj_cast.gd"] = true
	if player.fajue_mode():
		only["res://scripts/fajue/fj_cast.gd"] = true
	if not bool(player.fruit.get("enabled")):
		return only
	var store := preload("res://scripts/inherit/inherit_store.gd")
	var defs := preload("res://scripts/inherit/inherit_defs.gd")
	var bound_id := store.bound_id()
	var ids := PackedStringArray()
	if bound_id != "":
		ids.append(bound_id)
	if bool(player.fruit.get("active")):
		ids.append(str(player.fruit.get("cur_id")))
	if with_owned and not preload("res://scripts/raid_profile.gd").in_raid():
		# 没有开历练存档锁的地图能在局内重新绑定，预热进场时已有份数或永久可用的传承。
		for id: String in store.owned_ids():
			if id != bound_id and store.can_use(id) and defs.playable(id):
				ids.append(id)
	for id: String in ids:
		var path := str(defs.get_def(id).get("kit", ""))
		if path.is_empty():
			return {}
		only[path] = true
	return only


# PF-123：已有全量缓存的环境无需监听。裁剪过的关卡重进时即使本次黑幕提前返回，也要重新跟随新关卡。
static func _watch_unlocks(host: Node, player: Player, tag: String, warmed: Dictionary) -> void:
	if warmed.is_empty() or player.hero_id.is_empty():
		return
	# 主城只追踪本次真实解锁的剑，不能把登录后下发的已有武器当作新解锁，亦不补建大厅全表。
	var hall := tag == "hall"
	if hall and (PerfFlags.baseline("PF-158", OS.get_cmdline_user_args()) or warmed.has(_UnlockWarm.SWORD)):
		return
	var level := host if hall else host.get("level") as Node
	var key := "HallSwordWarm" if hall else "UnlockWarm"
	if not is_instance_valid(level) or level.has_node(key):
		return
	var watch := _UnlockWarm.new()
	watch.name = key
	watch.host = host
	watch.player = player
	watch.hall = hall
	watch.warmed = {} if hall else warmed
	if hall:
		# 大厅本身会被隐藏、停调度。挂在主场景才能在切图时及时清理分帧样本和借用脚本。
		watch.process_mode = Node.PROCESS_MODE_ALWAYS
	level.add_child(watch)


# 升阶信号不覆盖同境界内的 14 / 17 级，绑定也可能等服务端稍后确认。按果键相同的低频检查，
# 只认当前已开放的武器和已确认可用的本命；不调用吃下、装备、战斗或写档接口。
class _UnlockWarm extends Node:
	const SWORD := "res://scripts/heroes/kit_canghong3.gd"
	var hall := false
	var saw_locked := false
	const Unl := preload("res://scripts/unlocks.gd")
	const Profile := preload("res://scripts/raid_profile.gd")
	const Store := preload("res://scripts/inherit/inherit_store.gd")
	const Defs := preload("res://scripts/inherit/inherit_defs.gd")
	const Heroes := preload("res://scripts/hero_defs.gd")
	var host: Node
	var player: Player
	var warmed: Dictionary
	var done := {}
	var work := ""
	var plan := {}
	var fx: GDScript
	var vp: SubViewport
	var holder: Node3D
	var light: OmniLight3D
	# 一次 warm_nodes 可能交出几十种不同渲染变体。暂存在树外，逐帧只挂一个，避免首次绘制集中编译。
	var pending: Node3D
	var wait_frames := 0
	var trace := OS.get_cmdline_user_args().has("--pf123-trace")
	var poll := 0.0
	var idle_since := 0
	var camera_pose := Transform3D.IDENTITY
	var worst_us := 0
	var steps := 0

	# 每次只续做当前技能或选首个候选，避免反复构造整张表再复制键列表清除已完成项。
	func _prefer(first: String, path: String) -> String:
		if path.is_empty() or (not first.is_empty() and path != work):
			return first
		return first if warmed.has(path) or done.has(path) else path

	func _next_needed() -> String:
		if hall:
			return SWORD if saw_locked and not done.has(SWORD) and player.weapon_open("sword") else ""
		var first := ""
		# 与 Player.weapons_open 同序遍历原表，省去每步的映射和筛选数组。完成项不再查等级，候选仍由玩家判断开放。
		for entry: Dictionary in Heroes.WEAPONS:
			var weapon := str(entry["id"])
			var kit := str(Heroes.def_of(str(entry.get("hero", "yujian"))).get("kit", ""))
			var candidate := _prefer(first, kit)
			if weapon == "fajue":
				candidate = _prefer(candidate, "res://scripts/fajue/fj_cast.gd")
			if candidate != first and player.weapon_open(weapon):
				first = candidate
				# 在办项可能排在新武器之后，命中才可提前结束；空闲时首项已足够，不必再读本命账本。
				if work.is_empty() or first == work:
					return first
		if is_instance_valid(player.fruit) and bool(player.fruit.get("enabled")) and Unl.has("inherit"):
			var id := ""
			if Profile.is_remote():
				if Profile.has_remote_inherit():
					id = Store.bound_id()
			else:
				# 本地 Store.data 初次读取可能发见面礼和存盘，预热只看现有的本人账本。
				var book: Variant = Profile.data().get("inherit")
				if book is Dictionary:
					var bound := str(book.get("bound", ""))
					var owned: Variant = book.get("owned")
					if owned is Dictionary and owned.get(bound) is Dictionary and Defs.has(bound):
						id = bound
			if id != "" and Unl.tier_open(Defs.tier_of(id)):
				var path := str(Defs.get_def(id).get("kit", ""))
				first = _prefer(first, path)
		return first

	# 只有本席可操作后的同一段大厅停留才能判定锁转开。切图、掉线和补包重新采基线。
	func _hall_ready() -> bool:
		if host.get("level") != null or not is_instance_valid(host.get("hub")) or host.get("_switching"):
			return false
		if host.get("_server_room") and (host.get("_room_state") != "ready" or not Profile.remote_ready()):
			return false
		var ui := host.get("level_ui") as Node
		var fade := ui.get("_fade") as ColorRect if ui != null else null
		return fade != null and fade.color.a < 0.01


	func _sword_panel() -> bool:
		# 只借已确认的剑解锁提示自身暂停，不穿过其他遮罩、暂停菜单或主动切图。
		var hud := host.get("hud") as Node
		var panel := hud.get("_unl") as Node if is_instance_valid(hud) else null
		return is_instance_valid(panel) and panel.get("_paused_by_me") and panel.get("_layer") != null \
				and "w_sword" in panel.get("last_items")


	func _process(dt: float) -> void:
		if trace and has_meta("pf123_action"):
			remove_meta("pf123_action")
		# 没有候选时不逐帧查询档案或场景；节点随关卡离树销毁。
		poll -= dt
		if work.is_empty() and poll > 0.0:
			return
		if not is_instance_valid(host) or not is_instance_valid(player) or (not hall and host.get("level") != get_parent()) or get_parent().is_queued_for_deletion():
			queue_free()
			return
		var panel := false
		if hall:
			if not _hall_ready():
				saw_locked = false
				if work != "":
					_cancel()
				poll = 0.25
				return
			# 当帧已经换剑时不再补画，避免首招期间重复装入并保留一份样本。
			if player.weapon == "sword":
				_cancel()
				queue_free()
				return
			panel = get_tree().paused and _sword_panel()
			if not saw_locked and player.can_process() and not player.hero_id.is_empty():
				saw_locked = not player.weapon_open("sword")
				if not saw_locked:
					queue_free()
					return
			# 主脚本本身的编译仍可能超过两百毫秒。只有剑解锁卡自己暂停时才做，
			# 卡片一关就撤销，不能在玩家恢复操作后靠原战斗观察器的空闲条件重启。
			if not panel:
				if work != "":
					_cancel()
					queue_free()
				poll = 0.25
				return
		if bool(host.get("_switching")) or (not panel and not player.can_process()) or player.hero_id.is_empty() or not is_instance_valid(Vfx.root):
			if work != "":
				_cancel()
			poll = 0.25
			return
		# 同一帧轮询和空闲步骤之间没有让出点，沿用本帧结果，跨帧仍复查换绑和归属。
		var polled := poll <= 0.0
		if polled:
			poll = 0.25
			var wanted := _next_needed()
			if work != "" and wanted != work:
				_cancel()
			if work.is_empty() and not wanted.is_empty():
				work = wanted
				idle_since = Time.get_ticks_msec()
		if work.is_empty():
			return
		# 不接管输入。移动、触屏转镜头或正在操作时暂停，已经画过的样本及时清掉。
		var camera := host.get_viewport().get_camera_3d()
		var moved := false
		if camera != null:
			var pose := camera.global_transform
			moved = pose.origin.distance_squared_to(camera_pose.origin) > 0.0004 or pose.basis.z.dot(camera_pose.basis.z) < 0.99995
			camera_pose = pose
		var now := Time.get_ticks_msec()
		# 连段和演出可能在手指离开后继续播放，不能把这段时间当成停手。
		var casting := (player.melee != null and player.melee.engaged()) or (player.ult != null and player.ult.active)
		casting = casting or (player.air != null and player.air.busy()) or (player.caster != null and player.caster.busy())
		if casting or moved or Input.is_anything_pressed() or Vector2(player.velocity.x, player.velocity.z).length_squared() > 0.25:
			idle_since = now
		if wait_frames > 0:
			wait_frames -= 1
			if wait_frames > 0:
				light.visible = Vfx.lights
				vp.render_target_update_mode = SubViewport.UPDATE_ONCE
				if trace:
					set_meta("pf123_action", "light")
					set_meta("pf123_us", 0)
				return
			holder.queue_free()
			holder = null
		# 开放卡暂停了角色，沿用同一套离屏样本和每帧一步；按键时仍须让出本帧。
		if (not panel and now - idle_since < HERO_BG_IDLE_MS) or (panel and Input.is_anything_pressed()):
			if vp != null:
				vp.queue_free()
				vp = null
			return
		# 还在候选列表才能动下一步，防止换绑之后加载旧技能；一个空闲帧最多执行一个不可拆的子步骤。
		if not polled and _next_needed() != work:
			_cancel()
			return
		var start := Time.get_ticks_usec()
		var action := "plan"
		if plan.is_empty():
			# 观察器持有的入口脚本随关卡释放，后续解锁无需再按路径查找。
			if fx == null:
				fx = load("res://scripts/hero_fx.gd")
			plan = fx.call("unlock_plan", work)
			if plan.is_empty():
				done[work] = false
				_cancel()
		elif pending != null and pending.get_child_count() > 0:
			# 所有样本均需真画。离树构建和首次可见提交分开，保留原材质、实例格式与桌面点光变体。
			var sample := pending.get_child(0) as Node3D
			pending.remove_child(sample)
			_stage(camera)
			holder.add_child(sample)
			sample.position = Vector3.UP * 1.2
			wait_frames = 2 if Vfx.lights else 1
			if trace:
				action = "draw/" + sample.get_class()
				if sample is GeometryInstance3D:
					var mat := (sample as GeometryInstance3D).material_override as ShaderMaterial
					if mat != null and mat.shader != null:
						action += "/" + mat.shader.resource_path.get_file()
		elif bool(fx.call("warm_done", plan)):
			action = "complete"
			# 只做过安全子集的化龙、佛掌仍留给下次黑幕完整预热，不能提前标为全部完成。
			done[work] = true
			if (plan["skipped"] as Array).is_empty():
				warmed[work] = true
			_cancel()
			if hall:
				queue_free()  # 不把脚本或离屏视口常驻大厅，也不向其他环境冒报已完成。
		else:
			action = str(plan["queue"][0]["k"])
			if action in ["nodes", "part"] and pending == null:
				pending = Node3D.new()
				pending.process_mode = Node.PROCESS_MODE_DISABLED
			fx.call("warm_next", plan, pending, Vector3.ZERO, Vector3.RIGHT)
			steps += 1
		var spent := Time.get_ticks_usec() - start
		worst_us = maxi(worst_us, spent)
		if trace:
			set_meta("pf123_action", action)
			set_meta("pf123_us", spent)

	func _stage(camera: Camera3D) -> void:
		# 临时视口独立世界，沿用主镜头环境但不把样本挂到角色或共享特效根，避免打扰真实施放。
		if vp == null:
			vp = SubViewport.new()
			vp.size = Vector2i(128, 128)
			vp.own_world_3d = true
			vp.msaa_3d = host.get_viewport().msaa_3d
			vp.screen_space_aa = host.get_viewport().screen_space_aa
			vp.gui_disable_input = true
			add_child(vp)
			var eye := Camera3D.new()
			eye.position = Vector3(0, 1.2, 7)
			eye.environment = camera.environment if camera != null and camera.environment != null else player.get_world_3d().environment
			vp.add_child(eye)
			eye.current = true
			light = OmniLight3D.new()
			light.position = eye.position
			light.omni_range = 90.0
			light.light_energy = 0.002
			vp.add_child(light)
		light.visible = false
		holder = Node3D.new()
		holder.process_mode = Node.PROCESS_MODE_DISABLED
		vp.add_child(holder)
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE

	func _exit_tree() -> void:
		# 待画容器不在树内，关卡在中途被替换时也必须释放其中尚未提交的样本。
		_clear_pending()
		# 观察器即使被暂时摘下也不能再持有跨帧脚本，树内的视口由父子关系销毁。
		plan = {}
		work = ""

	func _clear_pending() -> void:
		if pending != null:
			pending.free()
			pending = null

	func _cancel() -> void:
		_clear_pending()
		if vp != null:
			vp.queue_free()
			vp = null
		holder = null
		light = null
		work = ""
		plan = {}
		wait_frames = 0


## PF-11d：英雄招式分帧建样的单批预算（规范 §2.5：分帧批 ≤ 40 ms）
const HERO_SLICE_US := 40000
## PF-11d：最近一次英雄招式批次的统计（探针 pf11d_hero_warm_frames.gd 读）：env / mode / batches / worst_build_ms / ms
static var hero_stats := {}


## PF-11d 第 2 轮：主城黑幕只建本机主角的几项，其余技能挪到主城可玩之后的空闲帧（_hero_idle_warm）。
## 最近一次后台预热的统计（探针读）：done / ms / batches / worst_build_ms / log
static var hero_bg_stats := {}
## 后台预热要求玩家停手这么久才动（每枚 kit_*.gd 首次编译 0.4–0.65 s 拆不开，只能放在没人操作的时候）
const HERO_BG_IDLE_MS := 800
## 后台样本摆在离主角这么远的地下（主镜头看不到；离屏小视口共用同一个世界，雾 / 日光和主城一致）
const HERO_BG_OFFSET := Vector3(3000.0, -200.0, 3000.0)


## PF-11d：英雄招式逐项分帧（流水线）。原来整段在一次 _batch 的 spawn 回调里建完，手机档单帧 7.5–8.5 s（PF-55c）。
## step.call() 做一个子步骤，返回 0 = 做完了、1 = 还有、2 = 还有但下一步要单独成批（化龙 / 佛掌的整段 warm）。
## 每帧开头连做若干步，累计接近 HERO_SLICE_US 就停（按「下一步和刚做的这步一样贵」估），本帧新冒出来的画面节点记成一批、定住。
## 每批留 2 帧再清掉（第 2 轮：桌面由 4 帧降到 2 帧）：手机档没有动态点光，两帧都无光（= 旧 _batch 的无光两帧）；
## 桌面开点光时点光逐帧开关，每个样本无光、有光各画一遍。批与批首尾相叠，每批只多占一帧。
## 冻住和清理的口径同 _batch：只管 roots 下新冒出来的 Node3D（觉醒剪影的 SubViewport 跟 holder 走，和以前一样）。
## 第 2 轮加给后台用的两个参数：
##   near / near_r：near_r > 0 时只收离 near 不到 near_r 的节点（主城里别人的特效也挂 Vfx.root，不能当成样本冻住）
##   gate.call() -> int：1 = 这帧可以建；0 = 这帧不建（玩家在操作 / 在切场）；-1 = 放弃（主场景没了），清掉在画的样本退出
static func _hero_sliced(tree: SceneTree, roots: Array, lights: Node3D, step: Callable, on_batch: Callable,
		gate := Callable(), near := Vector3.ZERO, near_r := 0.0) -> Dictionary:
	var life := 2
	var live: Array = []      # [[本批节点, 已画帧数], …]
	var more := true
	var batches := 0
	var worst_us := 0
	var lit := false
	var aborted := false
	while more or not live.is_empty():
		# 跨帧后根节点可能已随场景销毁，必须先检查 Variant，不能直接把失效节点传给类型化循环或回调。
		if gate.is_valid():
			for r: Variant in roots:
				if not _hero_live(r):
					aborted = true
					break
			if aborted or not _hero_live(lights):
				aborted = true
				break
		var g := 1 if not gate.is_valid() else int(gate.call())
		if g < 0:
			aborted = true
			break
		if more and g > 0:
			var before := {}
			for r: Node in roots:
				for c in r.get_children():
					before[c] = true
			var t0 := Time.get_ticks_usec()
			while more:
				var s0 := Time.get_ticks_usec()
				var code := int(step.call())
				more = code != 0
				var now := Time.get_ticks_usec()
				# 下一步单独成批、刚做的是单独成批的那步（已超预算）、或估计再做一步会超预算：留到下一帧
				if code == 2 or now - t0 + (now - s0) > HERO_SLICE_US:
					break
			var spent := Time.get_ticks_usec() - t0
			var made: Array = []
			for r: Node in roots:
				for c in r.get_children():
					if not before.has(c) and c is Node3D:
						if near_r > 0.0 and (c as Node3D).global_position.distance_to(near) > near_r:
							continue
						c.process_mode = Node.PROCESS_MODE_DISABLED
						made.append(c)
			live.append([made, 0])
			batches += 1
			worst_us = maxi(worst_us, spent)
			on_batch.call()
		if Vfx.lights:
			lights.visible = lit
			lit = not lit
		else:
			lights.visible = false
		await tree.process_frame
		for b: Array in live:
			b[1] = int(b[1]) + 1
		while not live.is_empty() and int(live[0][1]) >= life:
			for c: Variant in live[0][0]:
				if is_instance_valid(c):
					(c as Node).queue_free()
			live.pop_front()
	for b: Array in live:
		for c: Variant in b[0]:
			if is_instance_valid(c):
				(c as Node).queue_free()
	if is_instance_valid(lights):
		lights.visible = Vfx.lights      # 收尾和旧 _batch 一致：桌面档停在有光、手机档无光
	return {"batches": batches, "worst_us": worst_us, "aborted": aborted}


# 退树、排队删除和已经释放都不能继续绘制。类型化 Node 形参会在函数体运行前拒绝已释放实例。
static func _hero_live(value: Variant) -> bool:
	return is_instance_valid(value) and (value as Node).is_inside_tree() and not (value as Node).is_queued_for_deletion()


## PF-11d 第 2 轮：主城开机黑幕只建本机主角用得到的几项后，其余技能在主城可玩之后的空闲帧里补完。
## - 什么时候做：主角解冻、黑幕揭开、没有关卡、不在切场，且玩家停手（没按键 / 没触屏、主角没在移动）满 HERO_BG_IDLE_MS；
##   一有操作就停，进关卡就暂停（关卡自己的黑幕预热会照常建它需要的全部招式，脚本读过的直接命中缓存）。
## - 画在哪：样本摆在离主角 HERO_BG_OFFSET 的地下，主镜头看不到；一个 128×128 的离屏小视口共用主城的世界（同一套雾、日光、环境），
##   镜头对着样本画，着色器照样按实战的场景状态编进缓存。视口的抗锯齿 / HDR 设置照抄主视口。
## - 不做什么：kit.warm()（化龙 / 金刚佛掌的整段建样会给主角挂半龙挂件、出声、拿主镜头），这两枚在主城里首次被别人用时仍可能现编；
##   它们的脚本读取和 warm_nodes 照做。通用样本黑幕里已经建过。
## - 每帧预算同黑幕（40 ms），但单个 kit_*.gd 首次编译 0.4–0.65 s 拆不开，只能放在玩家停手的时候。
static func _hero_idle_warm(host: Node, player: Player, rest: Dictionary, cache_key: String) -> void:
	var tree := host.get_tree()
	hero_bg_stats = {"done": false}
	# 等主城可玩：主角解冻、黑幕揭开
	while true:
		await tree.process_frame
		# 尚未建样就换主场景时同样报告中止，避免旧协程访问下一场景的特效根。
		if not _hero_live(host) or not _hero_live(player) or not _hero_live(Vfx.root):
			hero_bg_stats = {"done": false, "aborted": true}
			return
		if player.process_mode != Node.PROCESS_MODE_DISABLED and not _hero_bg_busy(host):
			break
	var t_start := Time.get_ticks_msec()
	_pf82_stage("hall-bg", "后台开始", host)
	var hero_gd: GDScript = load("res://scripts/hero_fx.gd")
	var plan: Dictionary = hero_gd.call("warm_begin", rest, {"common": false, "skip_warm": true})
	var main_vp := host.get_viewport()
	var sv := SubViewport.new()
	sv.name = "WarmBg"
	sv.size = Vector2i(128, 128)
	sv.own_world_3d = false
	sv.world_3d = player.get_world_3d()
	sv.msaa_3d = main_vp.msaa_3d
	sv.use_hdr_2d = main_vp.use_hdr_2d
	sv.screen_space_aa = main_vp.screen_space_aa
	sv.positional_shadow_atlas_size = main_vp.positional_shadow_atlas_size
	sv.render_target_update_mode = SubViewport.UPDATE_DISABLED
	host.add_child(sv)
	var main_cam := main_vp.get_camera_3d()
	var anchor := player.global_position + HERO_BG_OFFSET
	var eye := Camera3D.new()
	if main_cam != null:
		eye.fov = main_cam.fov
		eye.near = main_cam.near
		eye.far = main_cam.far
		eye.environment = main_cam.environment
		eye.attributes = main_cam.attributes
	sv.add_child(eye)
	var fwd := Vector3.FORWARD
	var right := Vector3.RIGHT
	eye.global_transform = Transform3D(Basis.looking_at(fwd, Vector3.UP), anchor - fwd * 7.0)
	eye.current = true
	var holder := Node3D.new()
	holder.name = "WarmBgSamples"
	host.add_child(holder)
	var lights := Node3D.new()
	holder.add_child(lights)
	var ol := OmniLight3D.new()
	ol.omni_range = 90.0
	ol.light_energy = 0.002
	ol.shadow_enabled = false
	lights.add_child(ol)
	lights.global_position = anchor - fwd * 7.0
	var last_active := [Time.get_ticks_msec()]
	# 主控（2026-12-10 审查）：鼠标 / 触屏转视角不算「按着」，Input.is_anything_pressed 抓不到，
	# 桌面上站着转镜头会撞上后台 0.4–0.55 s 的建样帧；镜头位姿有变化也算在操作
	var last_cam := [Transform3D()]
	# Lambda 会先还原捕获的值，再执行函数体；等进了函数才检查已释放的节点已经太迟。这里只捕获弱引用。
	var host_ref: WeakRef = weakref(host)
	var player_ref: WeakRef = weakref(player)
	var view_ref: WeakRef = weakref(sv)
	var holder_ref: WeakRef = weakref(holder)
	var gate := func() -> int:
		var scene := host_ref.get_ref() as Node
		var avatar := player_ref.get_ref() as Player
		var view := view_ref.get_ref() as SubViewport
		if not _hero_live(scene) or not _hero_live(avatar) or not _hero_live(view):
			return -1
		var now := Time.get_ticks_msec()
		var v: Variant = avatar.get("velocity")
		# 只看水平速度：站在地上时竖直方向可能一直带着贴地速度
		var moving := v is Vector3 and Vector2((v as Vector3).x, (v as Vector3).z).length() > 0.5
		var cam := scene.get_viewport().get_camera_3d()
		var cam_moved := false
		if cam != null:
			var ct := cam.global_transform
			var lt: Transform3D = last_cam[0]
			cam_moved = not ct.origin.is_equal_approx(lt.origin) and ct.origin.distance_squared_to(lt.origin) > 0.0004 					or ct.basis.z.dot(lt.basis.z) < 0.99995
			last_cam[0] = ct
		if _hero_bg_busy(scene) or avatar.process_mode == Node.PROCESS_MODE_DISABLED or moving or cam_moved or Input.is_anything_pressed():
			last_active[0] = now
		var ok := now - int(last_active[0]) >= HERO_BG_IDLE_MS
		# 不建的时候视口也不画（进了关卡、玩家在操作时零开销）；在画的样本照旧按帧数到期清掉
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if ok else SubViewport.UPDATE_DISABLED
		return 1 if ok else 0
	var pf82_seen := [0]
	var step := func() -> int:
		var scene := host_ref.get_ref() as Node
		var samples := holder_ref.get_ref() as Node3D
		if not _hero_live(scene) or not _hero_live(samples):
			return 0
		# PF-83：主城后台建样只为编着色器，序列帧缺图给替身，不在主城读真图
		var pf83_hold := PixelSheet.hold_stub
		PixelSheet.hold_stub = true
		hero_gd.call("warm_next", plan, samples, anchor, right)
		PixelSheet.hold_stub = pf83_hold
		_pf82_units("hall-bg", "后台", plan, pf82_seen, false, scene)
		return 0 if bool(hero_gd.call("warm_done", plan)) else 1
	var st: Dictionary = await _hero_sliced(tree, [Vfx.root, holder], lights, step, func() -> void: pass,
			gate, anchor, 60.0)
	# 最后一批节点可能恰好在最后一次 await 时退树。先核对原持有者，再清场，已销毁的场景不能交给统计接口。
	var remaining_host := host_ref.get_ref() as Node
	var active := _hero_live(remaining_host) and _hero_live(player) and _hero_live(sv) and _hero_live(holder)
	if is_instance_valid(sv):
		sv.queue_free()
	if is_instance_valid(holder):
		holder.queue_free()
	if not active or bool(st["aborted"]) or not bool(hero_gd.call("warm_done", plan)):
		hero_bg_stats = {"done": false, "aborted": true}
		_pf82_stage("hall-bg", "后台中止", remaining_host if _hero_live(remaining_host) else null)
		return
	var result: Dictionary = hero_gd.call("warm_result", plan)
	var skipped: Array = plan["skipped"]
	var warmed: Dictionary = _envs.get(cache_key, {})
	warmed.merge(rest)
	if skipped.is_empty():
		_envs.erase(cache_key)
	else:
		_envs[cache_key] = warmed
	var ms := Time.get_ticks_msec() - t_start
	hero_bg_stats = {"done": true, "ms": ms, "batches": st["batches"], "worst_build_ms": float(st["worst_us"]) * 0.001,
		"log": result["log"]}
	print("[warm] hero_fx 后台：%s｜%s" % [cache_key.trim_prefix("hero_fx:"), result["log"]])
	print("[warm] hero_fx 后台分帧：可玩后 %d ms 做完｜%d 批，单批建样最长 %.1f ms｜%s" % [ms, int(st["batches"]),
		float(st["worst_us"]) * 0.001, hero_gd.call("warm_split_log", plan)])
	_pf82_stage("hall-bg", "后台完成", remaining_host)


## 主城后台预热要暂停的状态：进了关卡、在切场、黑幕没揭开
static func _hero_bg_busy(host: Node) -> bool:
	if host.get("level") != null or bool(host.get("_switching")):
		return true
	var ui: Variant = host.get("level_ui")
	if ui != null and is_instance_valid(ui):
		var shade: Variant = (ui as Node).get("_fade")
		if shade is ColorRect and (shade as ColorRect).color.a > 0.01:
			return true
	return false


## tag：环境名（每个环境只做一次）；note：进度回调（文字）；raid：大世界管理器（有就把这一区的怪和掉落也摆一遍）
## extra：除主角之外还要翻一遍「藏着的部件」的节点（飞剑阵）
## 2026-11-24 F_ui（uxperf-3）：新图分两层记：
##   "ex" —— 和图无关的（着色器文件、特效、文字、法器 / 法术弹、神识、老管理器的掉落物）每个会话一次；
##   "ex:<图>:<英雄>" —— 这张图的怪 / 首领、边界幕 / 飘浮物 / 首领弹幕 / 剑气 / 剑门、四周环视，换了图或换了英雄再做一遍；
##   "ex:hero:<英雄>" —— 主角身上藏着的部件（御剑的飞剑 / 苍鸿的剑），换了英雄再做。
## 以前整个 "ex" 只做一次：先进沙漠、再进研究所，研究所的怪 / 光幕都没预热（网页上现编一个约一秒）
## 2026-11-25 W2b（主干解耦）：新图的管理器换成老 raid_manager。认新图：tag 是 "ex"，或 tag 是 "raid" 且关卡（host.level）带非空 map_id
##   （木兰草原的关卡没有 map_id → 照旧走 "raid"）。新图不刷老区域表的怪（那些怪不会出现），改摆本图 ex_mobs 的怪；
##   老管理器的掉落物 / 储物袋、神识的着色器和影子网格照 "raid" 档一样预热（新图上 raid_manager 一样会画）
static func run(host: Node, player: Player, cam: CameraRig, tag: String, note := Callable(), raid: Variant = null, extra: Array = [], room_cover := Callable()) -> void:
	if Vfx.root == null:
		return
	# PF-83：序列帧贴图在进关卡的黑幕里读齐（一帧一张；回主城随关卡节点离树放掉）。放在下面的「只补英雄」提前返回之前：
	# 第二次进同类关卡时环境已预热过、可能直接返回，但上次回城已放掉了贴图，这里照样要读
	# 仅联机涩谷会在遮幕里借用本轮控件，跨等待前先固定视图和轮次，不能借到重连后的新图。
	var room_city := tag == "ex" and bool(host.get("_server_room")) and bool(host.get("_room_warming")) and _is_city(host)
	var flare_view := host.get("level") as Node if room_city else null
	var flare_epoch := int(host.get("_room_round")) if room_city else 0
	_pf82_stage(tag, "开始", host)
	if tag != "hall":
		await PixelSheet.ensure(host.get_tree(), host.get("level") as Node)
		_pf82_stage(tag, "序列帧", host)
	var ex_map := ""
	if tag == "ex" or tag == "raid":
		var lv0: Variant = host.get("level")
		if lv0 != null and is_instance_valid(lv0):
			var mid: Variant = (lv0 as Node).get("map_id")
			ex_map = str(mid) if mid != null else ""
	var is_ex := tag == "ex" or ex_map != ""
	if is_ex:
		tag = "ex"
	# 老管理器（raid_manager）在场：有 _spawn_mob / _drop_item（extract_manager 那边也有 region，但主干不再挂它）
	var xiu: bool = raid != null and is_instance_valid(raid) and raid.has_method("_drop_item") and raid.has_method("_spawn_mob")
	# NET-01：要放在下面几处提前返回之前，再进图时也得读
	if is_ex and xiu:
		# 涩谷的搜点换成了自己那套（city_geo.gd 的 site_props）
		await _read_models(host, cam.cam, SITE_PROPS.map(func(k: String) -> String: return "map_shibuya/hb_stock_" + k.trim_prefix("cprop_")) if _is_city(host) else SITE_PROPS)
	var level_mobs: Array = _level_mobs(host) if is_ex and xiu else []
	if not level_mobs.is_empty():
		var t_mobs := Time.get_ticks_msec()
		await _read_mobs(host, cam.cam, level_mobs)
		print("[warm] 本图的怪：%d 种，读模型 %d ms" % [level_mobs.size(), Time.get_ticks_msec() - t_mobs])
	# PF-55f：涩谷单独记环境（雾 / 天空 / 日光和沙海、天工不同，兼容渲染器按环境特化），并只在涩谷裁掉用不到的样本。
	# 不记成 "ex" 档：否则先进涩谷、再进沙海时，沙海会以为 mob_ring 这些都编过了（游玩中途现编）。反过来先沙海再涩谷，涩谷也按自己的环境重画一遍。
	var city := _is_city(host)
	# PF-156：核心环境和英雄缓存不能代表新挂载的分片。重进读新材质，未挂模块的房间直接跳过。
	if city:
		var view := host.get("level") as Node
		var count := await warm_city_views(view, cam.cam, room_cover)
		if count < 0 or not is_instance_valid(view) or host.get("level") != view:
			return
		# 后续可能仅补英雄或命中缓存提前返回，新增程序必须在揭幕前等编译完成。
		if count > 0:
			await (load("res://scripts/perf_kit/pk_gl.gd") as GDScript).call("settle", host.get_tree())
			if not _city_active(view, cam.cam, room_cover):
				return
	var city_solo := city and not _net_on(host)      # 单机涩谷：没有别的玩家（皮肤、剑气），不画那几样
	# 学院的天空和光照与通用大厅不同，单独缓存环境；英雄批次仍按大厅共享。
	var hall := host.get("hub") as Node if tag == "hall" else null
	var academy := hall != null and hall.get("campus") != null
	var env_key := "academy" if academy else ("city" if city else tag)
	if bool(host.get("_server_room")) and is_ex and not city:
		# 三张图的雾、天空、日光级联各不相同，共用一个环境名的话，第二张图会被当成已经预热过
		env_key = "room:" + str(host.get("_level_id"))
	# PF-113c：东京塔单机与其他观光图曾共用 ex，先去别图会跳过夜景预热。房间保留自己的环境键。
	if is_ex and not bool(host.get("_server_room")) and str(host.get("_level_id")) == "tokyo_tower":
		env_key = "tokyo_tower"
	var part_key := ("ex:%s:%s" % [("city" if city else (ex_map if ex_map != "" else env_key)), player.hero_id]) if is_ex else ""
	var base_new := not _envs.has(env_key)
	var part_new := part_key != "" and not _envs.has(part_key)
	# 环境缓存仍按旧规则复用；只追踪被裁剪过的英雄批次，避免后续联机或换了配装重进时漏掉钩子。
	var hero_only := not base_new and not part_new
	var hero_cache_key := "hero_fx:" + (part_key if is_ex else tag)
	var warmed: Dictionary = _envs.get(hero_cache_key, {})
	if hero_only and warmed.is_empty():
		return
	var hero_fx := (is_ex and part_new) or (not is_ex and player.hero_id != "") or hero_only
	var only := _solo_hero_kits(host, player, tag, raid) if hero_fx else {}
	if hero_only and not only.is_empty():
		for path: String in warmed:
			only.erase(path)
		if only.is_empty():
			_watch_unlocks(host, player, tag, warmed)
			return
	var hero_key := ("city:hero:" if city else "ex:hero:") + player.hero_id
	var hidden_new := base_new or (is_ex and not _envs.has(hero_key))
	_envs[env_key] = true
	if is_ex:
		_envs[part_key] = true
		_envs[hero_key] = true
	if tag == "hall":
		PixelSheet.hold_stub = true      # PF-83：主城开机预热只编序列帧的着色器，缺图给替身、不读真图（主城不打架）
	var t0 := Time.get_ticks_msec()
	var tree := host.get_tree()
	var c3: Camera3D = cam.cam
	var was_mute := AudioServer.is_bus_mute(0)
	AudioServer.set_bus_mute(0, true)
	var prog := [0, 1]      # [做完几批, 一共几批]
	var stage := [""]
	var say := func(text: String) -> void:
		if text != "":
			stage[0] = text
		last_note = "%s %d%%" % [stage[0], int(100.0 * float(prog[0]) / float(maxi(int(prog[1]), 1)))]
		if note.is_valid():
			note.call(last_note)
	var tick := func() -> void:
		prog[0] = int(prog[0]) + 1
		say.call("")
		if trace:
			_trace(env_key, "%s 批%d/%d" % [stage[0], int(prog[0]), int(prog[1])], t0)
	say.call("凝练音律")
	await _frames(tree, 1)
	if Sfx._bank.is_empty():
		Sfx._build()
	Sfx.play("thud", -80.0)      # 顺手把播放器池建好（它挂在主场景下面，得赶在下面记「新冒出来的节点」之前）
	var marks: Array = ["音效 %d" % (Time.get_ticks_msec() - t0)]
	_pf82_stage(env_key, "音效", host)
	var tm := Time.get_ticks_msec()
	await _frames(tree, 1)
	var fwd := -c3.global_basis.z
	var right := c3.global_basis.x
	var up := c3.global_basis.y
	var at := c3.global_position + fwd * 7.0
	var holder := Node3D.new()
	holder.name = "Warm"
	host.add_child(holder)
	var lights := Node3D.new()
	holder.add_child(lights)
	var ol := OmniLight3D.new()
	ol.omni_range = 90.0
	ol.light_energy = 0.002
	ol.shadow_enabled = false
	lights.add_child(ol)
	lights.visible = Vfx.lights
	lights.global_position = c3.global_position
	var body: Node3D = player.visual if player.visual != null else player
	var roots: Array = [Vfx.root, host, holder, player, body]
	var col: Color = Realm.line_color(player.realm)

	# 两条入口共用同一批次：配装变化或联机重进只补英雄钩子，避免再建地图样本。
	# PF-11d：英雄招式改成逐项分帧建样（HeroFx.warm_begin / warm_next，按 HERO_SLICE_US 一批），进度条按「通用样本 + 每枚技能」推进；
	# `--pf11d-baseline` 走旧的一次建完（_batch + HeroFx.warm），供探针对照。
	# 总开关与单项对照需共用PF-11d 的取值。
	var hero_base := PerfFlags.baseline("PF-11d")
	var hero_gd: GDScript = load("res://scripts/hero_fx.gd")
	# PF-11d 第 2 轮：主城开机（全量、对手不确定）黑幕里只建本机主角用得到的几项（_own_hero_kits），
	# 其余技能在主城可玩后的空闲帧补（_hero_idle_warm）。原因：每枚 kit_*.gd 首次编译 0.4–0.65 s 拆不开，
	# 全量 32 项留在黑幕里单帧过不了 100 ms、总时长也比基线长。判断不了主角配装时照旧全量；`--pf11d-nobg` 关掉这条（对照用）。
	var hero_rest := {}
	if hero_fx and not hero_base and not hero_only and tag == "hall" and only.is_empty() 			and not OS.get_cmdline_user_args().has("--pf11d-nobg"):
		var core := _own_hero_kits(player, false)
		if not core.is_empty():
			for k: Array in hero_gd.call("_all_kits"):
				if not core.has(str(k[2])):
					hero_rest[str(k[2])] = true
			only = core
	# 只在出战黑幕分摊已选中剑的冷编译。开机、大厅后台与未解锁武器保持原路径。
	var sword_entry := is_ex and not only.is_empty() and not PerfFlags.baseline("PF-158", OS.get_cmdline_user_args())
	var hero_plan: Dictionary = hero_gd.call("warm_begin", only, {"sword_entry": sword_entry}) if hero_fx and not hero_base else {}
	var hero_units := 0
	if hero_fx:
		hero_units = 1 if hero_base else int(hero_plan["units"])
	var hero_batch := func() -> void:
		var full := [false]
		var hero_t0 := Time.get_ticks_msec()
		var prog0 := int(prog[0])
		var env := part_key if is_ex else tag
		if hero_base:
			await _batch(tree, roots, lights, func() -> void:
				if not hero_only:
					_ex_fx(host, holder, at, right, up, fwd, col, not is_ex or city, false, not city_solo)
				var result: Dictionary = hero_gd.call("warm", holder, at - up * 0.6, right, only)
				full[0] = result["full"]
				print("[warm] hero_fx：%s｜%s" % [env, result["log"]])
				if not hero_only:
					# 觉醒用剪影视口的特化只有真的画过才会进缓存，第一次进图仍照旧预热。
					(load("res://scripts/awaken_cine.gd") as GDScript).call("warm", player, holder), true, 2)
			hero_stats = {"env": env, "mode": "baseline", "batches": 1, "ms": Time.get_ticks_msec() - hero_t0}
		else:
			# 和旧批次同样的顺序：先场景样本（_ex_fx），再通用样本和各技能，最后觉醒剪影视口；每次调用只做一步。
			var pre := [not hero_only]
			var post := [not hero_only]
			var step := func() -> int:
				if bool(pre[0]):
					pre[0] = false
					_ex_fx(host, holder, at, right, up, fwd, col, not is_ex or city, false, not city_solo)
				elif not bool(hero_gd.call("warm_done", hero_plan)):
					hero_gd.call("warm_next", hero_plan, holder, at - up * 0.6, right)
					if bool(hero_gd.call("warm_done", hero_plan)):
						var result: Dictionary = hero_gd.call("warm_result", hero_plan)
						full[0] = result["full"]
						print("[warm] hero_fx：%s｜%s" % [env, result["log"]])
				elif bool(post[0]):
					post[0] = false
					(load("res://scripts/awaken_cine.gd") as GDScript).call("warm", player, holder)
				if bool(pre[0]) or bool(post[0]) or not bool(hero_gd.call("warm_done", hero_plan)):
					return 2 if bool(hero_gd.call("warm_solo", hero_plan)) else 1
				return 0
			var pf82_seen := [0]
			var on_batch := func() -> void:
				prog[0] = prog0 + int(hero_plan["units_done"])
				say.call("")
				_pf82_units(env_key, "英雄招式", hero_plan, pf82_seen, true, host)
				if trace:
					_trace(env_key, "英雄招式 %d/%d 项" % [int(hero_plan["units_done"]), int(hero_plan["units"])], t0)
			var st: Dictionary = await _hero_sliced(tree, roots, lights, step, on_batch)
			hero_stats = {"env": env, "mode": "sliced", "batches": st["batches"], "worst_build_ms": float(st["worst_us"]) * 0.001,
				"ms": Time.get_ticks_msec() - hero_t0}
			print("[warm] hero_fx 分帧：%s｜%d 批，单批建样最长 %.1f ms｜%s" % [env, int(st["batches"]),
				float(st["worst_us"]) * 0.001, hero_gd.call("warm_split_log", hero_plan)])
		prog[0] = prog0 + hero_units
		say.call("")
		if full[0]:
			_envs.erase(hero_cache_key)
		else:
			warmed.merge(only)
			_envs[hero_cache_key] = warmed
			_watch_unlocks(host, player, tag, warmed)
		if not hero_rest.is_empty():
			# 不 await：后台协程自己等主城可玩、玩家停手再动，跑完更新 _envs[hero_cache_key] 和 hero_bg_stats
			# PF-93（2026-12-11，用户确认）：网页 / 手机档也默认不在主城后台补建（PF-91b 真机：主城 p99 351 → 50 ms、23 → 29 帧），
			# --pf93-baseline 或 --pf93-bg-warm 恢复
			# PF-182：原生安卓和 iOS 同属手机档，原先漏了。每枚招式脚本首编零点几秒且拆不开，站着不动就一直掉帧
			var pf93_args := OS.get_cmdline_user_args()
			# 总开关与单项对照需共用PF-93 的取值。
			var pf93_web := (OS.has_feature("web") or OS.has_feature("android") or OS.has_feature("ios") or pf93_args.has("--web-tier")) and not PerfFlags.baseline("PF-93", pf93_args) 					and not pf93_args.has("--pf93-bg-warm")
			if (low_mem or pf93_web) and not pf82_base:
				# PF-82 H3：低内存档不在主城补建其余技能（每枚 kit 脚本编完就常驻到退出，主城里多半用不到）；进关卡的黑幕照旧按关卡需要建
				hero_bg_stats = {"done": false, "skipped": true, "rest": hero_rest.size()}
				print("[warm] PF-82 / PF-93：%s，主城后台补建关闭（%d 项留到用时 / 进关卡的黑幕）" % ["低内存档" if low_mem else "网页 / 手机档", hero_rest.size()])
			else:
				_hero_idle_warm(host, player, hero_rest, hero_cache_key)
	if hero_only:
		prog[1] = maxi(hero_units, 1)
		say.call("推演新招")
		var hero_start := Time.get_ticks_msec()
		await hero_batch.call()
		var hero_ms := Time.get_ticks_msec() - hero_start
		holder.queue_free()
		await _frames(tree, 2)
		# 化龙等建样会延迟摘挂件，补预热也在黑幕后留出和首轮一样的实际收尾时间。
		var settle_until := Time.get_ticks_msec() + 1400
		while Time.get_ticks_msec() < settle_until:
			await _frames(tree, 1)
		AudioServer.set_bus_mute(0, was_mute)
		PixelSheet.hold_stub = false      # PF-83
		last_ms = Time.get_ticks_msec() - t0
		_pf82_stage(env_key, "补预热完", host)
		print("[warm] %s：预热 %d ms（着色器文件 0 个）｜英雄招式 %d（补预热）" % [part_key if is_ex else tag, last_ms, hero_ms])
		return

	# ---- 1 着色器 ----
	say.call("淬炼灵光")
	var files: Array = []
	AwakenFx.primed = player.realm_idx >= 2
	# PF-82 H2：主城开机只在本机主角拿得到剑时读（着色器在 SWEEP 里照编；别人在主城挥剑时第一刀现读：7 张小图 + 2 个网格）
	if tag != "hall" or pf82_base or _pf82_hall_sword(player):
		(load("res://scripts/narmaya_slash.gd") as GDScript).call("warm")      # 刀光的数据 / 网格 / 贴图先读进来
	if base_new:
		if academy:
			# 天空在场景环视和每批预热时已由真实环境覆盖，备战页的星空不在学院加载。
			for f: String in ACADEMY_SHADERS:
				# 传送门已改用 transit_scene，普通开机无需编旧隧道。保留完整目录清单和原对照批次。
				if f != ACADEMY_SKY and (pf82_base or f != "res://shaders/academy/ac_warp.gdshader"):
					files.append(f)
		# 境界题字已由控件直接绘制，普通关卡不再为旧毛笔遮罩单独建样。
		# 对照档仍按原顺序放在通用名单第二位，避免学院前缀改变旧批次。
		var sweep_start := files.size()
		files.append_array(SWEEP)
		if pf82_base:
			files.insert(sweep_start + 1, "res://shaders/brush_reveal.gdshader")
		if AwakenFx.primed:
			for f: String in AWAKE:
				files.append(f)
		if tag == "raid" or (is_ex and xiu):      # 神识：新图上 raid_manager 一样能扫
			for f: String in SHENSHI:
				files.append(f)
		if is_ex:
			for f: String in EX_SHADERS:
				files.append(f)
	if city:
		files = files.filter(func(f: Variant) -> bool: return not CITY_SKIP_SHADERS.has(str(f)))
	if tag == "hall" and not pf82_base:      # PF-82 H1：只有关卡才画得到的不在主城编
		files = files.filter(func(f: Variant) -> bool: return not HALL_SKIP_SHADERS.has(str(f)))
	var sh_batch: int = SHADER_BATCH_LITE if Vfx.lite else SHADER_BATCH
	var layer := CanvasLayer.new()
	layer.layer = -50
	holder.add_child(layer)
	# 复用首次环境预热的着色器批次，重进补英雄技能时不重复试画。
	if room_city and base_new and city and is_instance_valid(flare_view):
		_room_flare_sample(host, flare_view, flare_epoch, layer)
	var quad := QuadMesh.new()
	var n_sh := 0
	var cine_on: bool = tag == "raid" and (player.realm_idx < 3 or OS.get_cmdline_user_args().has("--warm-cine"))      # 后一个是自检用的开关
	# 新图：老区域表的怪（第 5 步前五批）不刷 —— 新图上刷的是 ex_mobs 的怪，改摆这张图的怪（ex_mobs 表）几批；
	# 掉落物 / 储物袋那一批（第 5 步最后一批，raid_manager 的 _drop_item / _drop_chest）新图照做，按 "ex" 档每个会话一次。
	# 英雄档的主城（hall）也摆一遍苍鸿的剑气 / 剑域（擂台上对手可能是苍鸿）
	var solo: bool = raid != null and is_instance_valid(raid) and raid.has_method("net_on") and bool(raid.net_on()) == false
	var legacy_mobs: bool = not is_ex and xiu and solo
	# NET-01：联机野外的怪和掉落也在本机（net_v2/room_raid.gd），一样要摆，不然打架打到一半才现读模型、现编着色器
	var field_raid: bool = xiu and raid.has_method("xp_pending")
	var raid_drops: bool = legacy_mobs or (is_ex and xiu and (solo or field_raid) and base_new)
	var ex_list: Array = []
	if is_ex and part_new:
		ex_list = _ex_mob_list(ex_map) if level_mobs.is_empty() else level_mobs
		if city and ex_map == "":
			# NET-01：涩谷的关卡没有 map_id，这张表一直是空的，精英头一次出场才现读模型（黑鲨停 0.45 秒）。首领在城外，不在这里摆
			var defs: Dictionary = (load(EX_MOBS) as GDScript).get_script_constant_map()["MOBS"]
			ex_list = _ex_mob_list("city").filter(func(f: Array) -> bool: return not bool((defs[f[0]] as Dictionary).get("boss", false)))
			if (load("res://scripts/city_raid/wild_pack.gd") as GDScript).call("ready_now", tree):
				for id: String in ["sf_scorp", "sf_panther", "sf_fox", "sf_bat", "sf_wisp", "sf_claw", "sf_hunter", "sf_giant"]:
					var d: Dictionary = defs[id]
					ex_list.append([id, bool(d.get("elite_only", false))])
	# 按大世界和新图的环境批次补画，主城预热不承担关卡里的日光特化编译。
	var world_combat_new := (tag == "raid" and base_new) or (is_ex and part_new)
	# 第 2 步三批：藏着的部件（换了英雄要再做）+ 兵刃 / 法术弹（和图、英雄都无关）；第 3 步特效五批、第 4 步文字一批：只在 base_new
	prog[1] = int(ceil(float(files.size()) / float(sh_batch))) + (1 if hidden_new else 0) + (8 if base_new else 0) + (5 if legacy_mobs else 0) \
			+ (1 if raid_drops else 0) + (1 if cine_on else 0) + (1 if scene_sweep else 0) + hero_units \
			+ (1 if world_combat_new else 0) + int(ceil(float(ex_list.size()) / float(EX_PER_BATCH)))
	var pf182 := not PerfFlags.baseline("PF-182", OS.get_cmdline_user_args())
	var pause_city: bool = (room_city and base_new and scene_sweep and OS.has_feature("web")
			and not PerfFlags.baseline("PF-148", OS.get_cmdline_user_args()))
	var room_geometry: Node3D
	for i0 in range(0, files.size(), sh_batch):
		# PF-182：楼体、碎块和破坏样本要的四帧，音效两帧加前两批就够了。后面每批只需画自己的样本，不再陪画整座城。
		# 城市自己的程序照旧在前几帧开编，并由末尾的环视完整画一圈，没有挪到揭幕之后。
		if pf182 and pause_city and room_geometry == null and i0 >= sh_batch * 2:
			room_geometry = _pause_room_city(flare_view, room_cover)
		await _batch(tree, roots, lights, func() -> void:
			for i in range(i0, mini(i0 + sh_batch, files.size())):
				_spawn_shader(str(files[i]), holder, layer, quad, at + right * (float(i % 8) - 3.5) * 0.5 + up * (float(i / 8 % 5) - 2.0) * 0.5))
		n_sh = mini(i0 + sh_batch, files.size())
		tick.call()
	marks.append("着色器 %d" % (Time.get_ticks_msec() - tm))
	_pf82_stage(env_key, "着色器文件 %d 个" % files.size(), host)
	tm = Time.get_ticks_msec()
	if cine_on:
		await _batch(tree, roots, lights, func() -> void:
			for i in CINE.size():
				_spawn_shader(str(CINE[i]), holder, layer, quad, at + right * (float(i) - 2.0) * 0.5 - up * 2.4))
		(load("res://scripts/yuanying_cine.gd") as GDScript).call("prebake", Vfx.lite)      # 围观修士的整身网格
		tick.call()
		marks.append("结婴演出 %d" % (Time.get_ticks_msec() - tm))
		_pf82_stage(env_key, "结婴演出", host)
		tm = Time.get_ticks_msec()

	# PF-148：音效两帧和着色器批次已给楼体、碎块和破坏样本留出至少四帧。
	# 之后的样本挂在主场景、主角和特效根上，保持相机、天空和光照，只省掉重复的整城绘制。
	if pause_city and room_geometry == null:
		room_geometry = _pause_room_city(flare_view, room_cover)

	# ---- 2 主角身上藏着的部件 ----
	say.call("温养法器")
	if hidden_new:      # 2026-11-24 F_ui：换了英雄（新图档）才再做；老环境照旧每档一次
		await _batch(tree, roots, lights, func() -> void:
			_spawn_hidden(player, holder, at - up * 1.2, right, fwd)
			# PF-127：隐藏部件遍历不含飞行星点的 CPU 粒子。只给学院主角补样，随本批画完两帧就释放。
			if academy and is_instance_valid(player.flight) and is_instance_valid(player.flight.fx):
				player.flight.fx.call("warm_embers", holder, at)
				# 飞行描边不受觉醒境界限制。开机未编觉醒组时，只补当前皮肤实际用的描边。
				if not AwakenFx.primed and is_instance_valid(player.hero) and is_instance_valid(player.hero.skin):
					_spawn_shader(AwakenFx.LINE_C.resource_path, holder, layer, quad, at + right)
			for ex: Variant in extra:
				if is_instance_valid(ex):
					_spawn_hidden(ex, holder, at - up * 1.8, right, fwd)
			# AI 道友 / 其他修士 / 陪练会用到的几个皮肤模型（hero_skin.gd 的 AI_SKINS）：趁现在读进来、摆一下，第一个 AI 出场时不用现读盘、现传贴图
			# PF-55f：单机涩谷没有 AI / 别的修士，不读这几套皮肤（主角自己的模型就在画面里，照常编到）
			var skins: Array = []
			if not city_solo:
				skins = (load("res://scripts/hero_skin.gd") as GDScript).call("warm_nodes")
			for i in skins.size():
				var sm: Node3D = skins[i]
				holder.add_child(sm)
				sm.global_position = at - up * 2.6 + right * (float(i) - 1.0) * 1.6
				sm.scale = Vector3.ONE * 0.5
			# 觉醒时背后的境界光环（realm_halo.gd）：三个着色器在这里先编好。摆一个元婴那档的小光环（三种图元都有）
			if AwakenFx.primed and AwakenFx.halo_on:
				var halo: Node3D = (load("res://scripts/realm_halo.gd") as GDScript).call("make", 3)
				if halo != null:
					holder.add_child(halo)
					halo.global_transform = Transform3D(Basis.looking_at(-fwd, up).scaled(Vector3.ONE * 0.2), at - up * 1.9 - right * 2.4)
					halo.call("set_power", 0.6))
		tick.call()
		_pf82_stage(env_key, "藏着的部件和皮肤", host)
	if base_new:
		# 兵刃：近战的刀光弧（两种材质）、飞剑（实体剑 / 光剑，带拖尾和剑光）
		await _batch(tree, roots, lights, func() -> void:
			var mats: Array = [Arc.make_material(col, Color.WHITE), Arc.make_tex_material(col)]
			for i in mats.size():
				var mi := MeshInstance3D.new()
				mi.mesh = quad
				mi.material_override = mats[i]
				holder.add_child(mi)
				mi.global_position = at + right * (float(i) - 0.5) + up * 1.5
				mi.scale = Vector3.ONE * 0.3
			Proj.launch(player, Proj.K.SWORD, at + up, null, at + up + fwd * 4.0, {"sfx": false, "color": col, "life": 0.3, "dmg": 0.0})
			Proj.launch(player, Proj.K.SWORD, at + up + right, null, at + up + right + fwd * 4.0, {"sfx": false, "color": col, "life": 0.3, "dmg": 0.0, "light": true, "scale": 2.2}))
		tick.call()
		# 法术弹：火球 / 大火球（连同炸开的那一下）、法球、法轮 —— 各境界剑诀里会放出来的
		await _batch(tree, roots, lights, func() -> void:
			var kinds: Array = [Proj.K.FIRE, Proj.K.BIG_FIRE, Proj.K.ORB, Proj.K.WHEEL]
			for i in kinds.size():
				var from := at + right * (float(i) - 1.5) * 1.2 + up * 0.5
				var pj: Node3D = Proj.launch(player, int(kinds[i]), from, null, from + fwd * 4.0, {"sfx": false, "color": col, "life": 0.3, "dmg": 0.0})
				if pj != null and i < 2:
					pj._fireball_impact(from + up * 1.5, fwd))
		tick.call()
		_pf82_stage(env_key, "兵刃和法术弹", host)

	marks.append("藏着的部件 %d" % (Time.get_ticks_msec() - tm))
	tm = Time.get_ticks_msec()
	if world_combat_new:
		say.call("推演交锋")
		if Vfx.lite:
			# PF-55f：网页 / 手机档披风（6 个变体）和漫画星芒分两批画，不挤在同一帧编译；样本、位置和材质都不变
			await _batch(tree, roots, lights, func() -> void:
				_spawn_world_combat(holder, c3, col, true, false), true, 2)
			await _batch(tree, roots, lights, func() -> void:
				_spawn_world_combat(holder, c3, col, false, true), true, 2)
		else:
			await _batch(tree, roots, lights, func() -> void:
				_spawn_world_combat(holder, c3, col), true, 2)
		tick.call()
		marks.append("披风和星芒 %d" % (Time.get_ticks_msec() - tm))
		_pf82_stage(env_key, "披风和星芒", host)
		tm = Time.get_ticks_msec()

	# PF-182：爆炸那套合批特效平时要等首领来了才第一次建。弱显卡手机上拼着色器加头一次绘制要卡一百多毫秒，挪到黑幕里先炸一次
	var nova: GDScript = load("res://scripts/nova_fx/nv.gd")
	if room_city and FxBatch.on() and not bool(nova.call("ok")):
		await _batch(tree, roots, lights, func() -> void:
			nova.call("setup", holder, true)
			nova.call("explosion", at + fwd * 2.0, 0.6), true, 2)
		tick.call()
		marks.append("爆炸 %d" % (Time.get_ticks_msec() - tm))
		_pf82_stage(env_key, "爆炸", host)
		tm = Time.get_ticks_msec()
	# 黑鲨 4S 一轮：刀光、飞剑、光带、火星这些合批的池子也各画一次。英雄样本画的是逐个节点的版本，和合批的不是同一个程序；
	# 别人的招也走这些池子，所以不看本机开了哪把武器。--bs-no-fx-warm 关掉（对照用）
	if is_ex and FxBatch.on() and not OS.get_cmdline_user_args().has("--bs-no-fx-warm"):
		for pools: String in ["fx_blade", "fx_ember", "fx_piece"]:
			await _batch(tree, roots, lights, func() -> void:
				(load("res://scripts/nova_fx/%s.gd" % pools) as GDScript).call("warm", at + fwd * 2.0))
		marks.append("合批的池子 %d" % (Time.get_ticks_msec() - tm))
		_pf82_stage(env_key, "合批的池子", host)
		tm = Time.get_ticks_msec()

	# ---- 3 特效 ----
	say.call("推演招式")
	var d := fwd
	var rock: Array = [Color(0.42, 0.43, 0.47), Color(0.32, 0.33, 0.37), Color(0.55, 0.55, 0.58)]
	var lines: Array = Realm.lines(player.realm)
	var calls: Array = [
		func() -> void:
			Vfx.hit(at, d, col)
			# 2026-11-23：伤害飘字改短写（1.234万 / 5.6亿），把会用到的字形都画一遍；2026-11-30 起每档字号不同（dmg_pop.gd），各档都画
			for tr in range(-1, 4):
				Vfx.damage_text(at + up * 0.3 * float(tr), "0123456789.万亿", col, tr)
			Vfx.damage_number(at + up, 88.0, Color(1.0, 0.3, 0.25), {"tier": 3, "kill": true, "crit": true})      # 2026-12-14：「暴击」签的字形 / 多边形也在这里先画一遍
			Vfx.takeoff_burst(at, col, 1.0)
			# PF-102：正常起飞至少有一条拖尾，但开机时它挂在 Vfx.root 下且还没有曲面，「藏着的部件」批次画不到。
			# 沿用实战材质和曲面格式并在这批画两帧，兼顾低境界还没进 AWAKE 清单的情况。
			# 总开关与单项对照需共用PF-102 的取值。
			if tag == "hall" and Vfx.lite and not PerfFlags.baseline("PF-102"):
				var trail: Trail3D = Trail3D.new()
				trail.width = 0.4
				trail.material_override = MeshLib.trail_material(Color.WHITE, col, 0)
				trail._pts = PackedVector3Array([at - right * 0.6, at, at + right * 0.6])
				trail._born = PackedFloat32Array([-0.32, -0.16, -0.02])
				holder.add_child(trail)
				trail._redraw()
			Vfx.launch_ring(at, d, col, 1.0)
			Vfx.dash_start(at, d, col, 1.0)
			Vfx.dash_end(at, d, col, 1.0)
			Vfx.breakthrough(at, col, 1.0)
			Vfx.reappear(at, col)
			Vfx.line_sparks(at, d, col, 6, 12.0)
			Vfx.ribbon_burst(at, d, col, 6, 8.0)
			Vfx.flash_light(at, col, 0.5, 4.0, 0.2),
		func() -> void:
			# 剑影 / 身形残影：用完就扔的半透明材质，先放一次，让 main.gd 的「留住着色器」记下这种组合
			Vfx.blade_ghost(Transform3D(Basis.IDENTITY, at + up * 0.5), MeshLib.blade_mesh(), col)
			Vfx.body_ghost(body, col)
			Vfx.blade_hit(at, d, col)
			Vfx.blade_clash(at, d)
			Vfx.ground_slam(at, col)
			Vfx.glint(at, col)
			Vfx.step_ring(at, col)
			Vfx.deathblow(at, d)
			for tier in 3:
				Vfx.impact(at + right * float(tier), d, col, tier)
			Vfx.debris(at, d, rock, 6)
			Vfx.dust(at, 6)
			Vfx.launch_lines(at, col)
			Vfx.slam_impact(at, col)
			Vfx.dun_slam(at, col),
		func() -> void:
			Vfx.death_burst(at, col)
			Vfx.death_implode(at, col)
			# 大厅开机时主角暂停，上一批已按同一皮肤、材质和灯光画过残影。避免再次复制可见网格及整副骨架。
			# 关卡、非暂停入口和旧烘焙对照仍按原批次取样，保留其姿势和缓存时序。
			if tag != "hall" or pf82_base or player.process_mode != Node.PROCESS_MODE_DISABLED or not Vfx.ghost_skin:
				Vfx.body_ghost(body, col)
			Vfx.perfect_dodge(at, at + d * 2.0, col)
			Vfx.warp_line(at, at + d * 3.0, col)
			Vfx.cast_flash(at, col)
			Vfx.cast_charge(at, col, 0.4)
			Vfx.fire_explode(at, d, false)
			Vfx.fire_explode(at + right, d, true)
			Vfx.lightning(at + up * 3.0, at, col)
			Vfx.thunder(at, col),
		func() -> void:
			Vfx.rift(at, -d, col)
			Vfx.rift_collapse(at, col, 2.0)
			Vfx.pentagram(at, Vector3.UP, 2.0)
			Vfx.fire_lotus(at)
			Vfx.sky_ring(at, col, 2.0)
			Vfx.halo(at, -d, col, 1.5)
			Vfx.halo(at + right, -d, col, 1.5, 0.3, 1.0)
			Vfx.crescent(at, d, col)
			Vfx.heaven_strike(at, lines)
			for art in 7:
				Vfx.art_hit(at + right * (float(art) - 3.0) * 0.6, d, col, art)
				Vfx.art_hit(at + right * (float(art) - 3.0) * 0.6 + up, d, col, art, true)
			Vfx.shockwave(at, d, col)
			Vfx.vanish(at, col)
			Vfx.wall_crash(at, -d)
			# 2026-12-15 超能飞行：起飞蹬地 / 砸地 / 落地的冲击环、尘浪、地裂（头一回用那一帧卡 0.1 ~ 0.45 秒，--flight-test=cold 量的）
			var fl_imp := load("res://scripts/flight/fl_impact_fx.gd") as GDScript
			fl_imp.call("takeoff", at, 4, true)
			fl_imp.call("takeoff", at + right, 4, false, 1.0)
			fl_imp.call("slam", at - right, 2, 1.0)      # 段位 2：不挖真坑
			fl_imp.call("land", at, 2, 0.6)
			Vfx.ground_break(at - up * 2.0, 1.0, 0.5),
		func() -> void:
			for idx in Realm.count():
				Vfx.realm_ascend(body, idx, Realm.lines(Realm.LIST[idx]), float(Realm.LIST[idx]["fx"]))
			var gs := Vfx.persistent_sprite(col, 0)
			Vfx.place_streak(gs, at, d, 2.0, 0.2)
			for mode in 4:
				var ms := Vfx.marker_sprite(col, mode, 0.5)
				ms.global_position = at + right * float(mode) * 0.5
			var ws := Vfx.wind_stream(col)
			if ws != null:      # 2026-12-09 PF-07b：lite 下御风风丝也不建 GPU 粒子，返回 null
				holder.add_child(ws)
				ws.global_position = at
				ws.emitting = true,
	]
	if base_new:      # 2026-11-24 F_ui：新图第二张图 / 换英雄时不再重放（和图无关）
		for ci in calls.size():
			var cb: Callable = calls[ci]
			await _batch(tree, roots, lights, cb)
			tick.call()
			_pf82_stage(env_key, "特效 %d/%d" % [ci + 1, calls.size()], host)

	marks.append("特效 %d" % (Time.get_ticks_msec() - tm))
	tm = Time.get_ticks_msec()
	# ---- 4 文字 ----
	if base_new:
		say.call("研墨题字")
		CombatWord.prewarm()      # 常用的战斗字先各画一张贴图留着（之后每次蹦字只是摆几层面片）
		await _batch(tree, roots, lights, func() -> void:
			CombatWord.pop("破防", at + up, col)
			CombatWord.pop("斩", at + up * 2.0, Color(1.0, 0.3, 0.25), 1.6)
			Calligraphy.show_text("万剑归宗", at + right * 2.0, col)
			Calligraphy.show_text("天地", at - right * 2.0, col, 1.0, 1.0), false)
		tick.call()
		_pf82_stage(env_key, "文字", host)

	marks.append("文字 %d" % (Time.get_ticks_msec() - tm))
	tm = Time.get_ticks_msec()
	# ---- 5 大世界：这一区的怪和掉落 ----
	if legacy_mobs:
		say.call("探查妖踪")
		var ri: int = int(raid.region)
		var reg: Dictionary = RaidData.REGIONS[ri]
		var defs: Array = [[int(reg["mobs"][0]), false], [int(reg["mobs"][1]), false], [int(reg["mobs"][0]), true], [int(reg["mobs"][1]), true], [int(reg["boss"]), false]]
		for i in defs.size():
			var made_mob := [null]
			await _batch(tree, roots, lights, func() -> void:
				var q := at + right * (float(i) - 2.0) * 2.0 + fwd * 6.0
				var m: Node3D = raid._spawn_mob(int(defs[i][0]), ri, q, bool(defs[i][1]), 1)
				m.set_process(false)
				m.process_mode = Node.PROCESS_MODE_DISABLED
				if m.has_method("_set_overlay"):
					m._flash = 1.0
					m._set_overlay(true)
				if i == 0 and raid.get("shenshi") != null:
					raid.shenshi.warm_on(m, "mob")      # 神识的透视 / 描边挂在带骨架的模型上
				made_mob[0] = m, true, 2)
			tick.call()
			var mm: Variant = made_mob[0]
			if is_instance_valid(mm):
				raid._mobs.erase(mm)
				mm.queue_free()
	# 老管理器的掉落物 / 储物袋：大世界跟着上面那几只怪做，新图（"ex" 档）每个会话做一次
	if raid_drops:
		if not legacy_mobs:
			say.call("探查妖踪")
		var n_pick: int = raid._pickups.size()
		await _batch(tree, roots, lights, func() -> void:
			var rng := RandomNumberGenerator.new()
			rng.seed = 7
			for t in 5:
				var q := at + right * (float(t) - 2.0) * 1.2 - up * 1.5 + fwd * 12.0
				raid._drop_item(q, RaidData.make_gear(t, rng) if t % 3 == 0 else (RaidData.make_herb(t) if t % 3 == 1 else RaidData.make_mat(t)), 999.0)
			# 地上的传承是图标公告板 + 光晕（两个着色器，raid_pickup 里建）
			var inh_d: GDScript = load("res://scripts/inherit/inherit_defs.gd")
			raid._drop_item(at + right * 3.0 - up * 1.5 + fwd * 10.0, inh_d.call("copy_item", "hualong"), 999.0)
			raid._drop_chest(at + right * 4.0 - up * 1.5 + fwd * 12.0, [RaidData.make_herb(1)], "精英的遗物", "", false)      # 只摆箱子（2026-11-30 起本机箱子默认当场炸开）
			raid._drop_chest(at - right * 4.0 - up * 1.5 + fwd * 12.0, [RaidData.make_herb(1)], "预热 的储物袋", "", false)
			# 摆出来只为画一遍：定住、不让捡
			for j in range(n_pick, raid._pickups.size()):
				raid._pickups[j].grace = 999.0
				raid._pickups[j].process_mode = Node.PROCESS_MODE_DISABLED, true, 2)
		tick.call()
		while raid._pickups.size() > n_pick:
			var pk: Variant = raid._pickups.pop_back()
			if is_instance_valid(pk):
				pk.queue_free()
		await (load("res://scripts/raid_pickup.gd") as GDScript).call("stock", holder)
	elif is_ex and xiu and base_new:
		await (load("res://scripts/raid_pickup.gd") as GDScript).call("stock", holder)      # 局域网开着时真摆会同步给别人，只读模型
	marks.append("怪和掉落 %d" % (Time.get_ticks_msec() - tm))
	if legacy_mobs or raid_drops:
		_pf82_stage(env_key, "怪和掉落", host)
	tm = Time.get_ticks_msec()
	# ---- 5b 新图：首领弹幕 / 边界幕 / 飘浮物 / 苍鸿剑气，再把这张图的怪和首领各摆一只（2026-11-24）----
	if hero_fx:
		say.call("推演新招")
		await hero_batch.call()      # PF-11d：进度在批次里逐项推进，不再整段记一格
		_pf82_stage(env_key, "英雄招式", host)
	if not ex_list.is_empty():
		say.call("探查妖踪")
		var shen: Variant = raid.get("shenshi") if xiu else null
		for i0 in range(0, ex_list.size(), EX_PER_BATCH):
			await _batch(tree, roots, lights, func() -> void:
				for i in range(i0, mini(i0 + EX_PER_BATCH, ex_list.size())):
					var q := at + right * (float(i - i0) - float(EX_PER_BATCH - 1) * 0.5) * 2.4 + fwd * 6.0 - up * 1.0
					var em: Node3D = _spawn_ex_mob(player, holder, str(ex_list[i][0]), bool(ex_list[i][1]), q)
					# 神识的透视 / 描边挂在带骨架的模型上（同大世界那批的第一只）
					if i == 0 and em != null and shen != null and is_instance_valid(shen) and (shen as Object).has_method("warm_on"):
						(shen as Object).call("warm_on", em, "mob"), true, 2)
			tick.call()
		_pf82_stage(env_key, "新图的怪", host)
	if is_ex:
		marks.append("新图 %d（怪 %d 种）" % [Time.get_ticks_msec() - tm, ex_list.size()])
		tm = Time.get_ticks_msec()
	elif hero_fx:
		marks.append("英雄招式 %d" % (Time.get_ticks_msec() - tm))
		tm = Time.get_ticks_msec()

	# PF-148：环视的第一个方向就要画到整座城市，不能等揭幕后才补编环境变体。
	if is_instance_valid(room_geometry):
		room_geometry.call("resume_room_draws")

	# PF-182：收尾的静置是等最后一批样本晚冒出来的碎块播完，环视不再放新样本，手机档从这里就开始计时。
	# 总长取 60 帧机器原来的环视加静置，慢机环视本身已超过它，不用再对着整座城空等。
	var t_settle := Time.get_ticks_msec()
	var settle_ms := 1700

	# ---- 6 场景：把四周画一遍 ----
	if scene_sweep:
		say.call("环顾四方")
		lights.visible = false      # 场景平时的样子：身边没有点光
		if await _sweep(tree, holder, c3, room_cover):
			tick.call()
			marks.append("环视 %d" % (Time.get_ticks_msec() - tm))
			_pf82_stage(env_key, "环视", host)
		else:
			# PF-148：中断的环境不能算热完。重连后重做环视，本轮仍走下方样本清理和静音复原。
			_envs.erase(env_key)

	holder.queue_free()
	await _frames(tree, 2)
	# 2026-11-30（星球飞行会话）：有些特效的碎块 / 地面环 / 粒子是晚几帧才冒出来的，躲过了上面 _batch 的清理，
	# 伤害飘字（dmg_pop.gd，挂在根节点下的屏幕层）也不在 roots 里——载入黑幕 / 跳跃隧道一撤，它们会在主城 / 关卡里露出来。
	# 多等一会儿让它们自己播完，伤害飘字直接收掉（按真实时间等：网页上一帧可能很久）
	if not pf182 or not Vfx.lite:
		t_settle = Time.get_ticks_msec()
		settle_ms = 1400
	while Time.get_ticks_msec() - t_settle < settle_ms:
		await _frames(tree, 1)
	await (load("res://scripts/perf_kit/pk_gl.gd") as GDScript).call("settle", tree)      # 2026-12-11 PK-01：网页版着色器在后台编，编完再算热好
	var dp: Node = tree.root.get_node_or_null("DmgPop")
	if dp != null and dp.has_method("_recycle") and dp.get("_live") is Array:
		for i in range((dp.get("_live") as Array).size() - 1, -1, -1):
			dp.call("_recycle", i)
	AudioServer.set_bus_mute(0, was_mute)
	PixelSheet.hold_stub = false      # PF-83：收尾等过 1.4 s（晚冒出来的特效也用的替身）再放开
	_pf82_stage(env_key, "收尾", host)
	done = true
	last_ms = Time.get_ticks_msec() - t0
	print("[warm] %s：预热 %d ms（着色器文件 %d 个）｜%s" % [tag if base_new or part_key == "" else part_key, last_ms, n_sh, " · ".join(marks)])
	if tag == "hall":
		(load("res://scripts/perf_kit/pk_gl.gd") as GDScript).call("idle", tree, "city")      # PF-182：电脑浏览器趁站在大厅先编涩谷的
