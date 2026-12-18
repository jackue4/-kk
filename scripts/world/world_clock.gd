extends RefCounted
## 常驻世界的公共时钟和种子（2026-12-10，用户：「所有关卡常驻，没有所谓房主进去的概念，也没有一关存留多久的概念 …… 相当于大世界游戏」）。
## 同一张图不管谁先进、谁撑着联机、撑着的人走没走，世界都是同一个：
##   · 种子按图 id 算（map_seed）：传送阵轮换、空间裂隙落点每个人算出来一样，不再由房主随机定；
##   · 世界时间用系统时钟（now）：传送阵每 5 分钟轮换、裂隙每 10 分钟开合，按真实时间走，没人在图里也照走，换人撑联机也不跳。
## net.gd（建房时的 seed_v / room_t）和 raid_manager.gd（单人时的 world_t / _room_seed）都从这里取，单人和联机对得上。
## 故意不写 class_name：用 preload 引用。

const EPOCH := 1.7e9      # 减掉一个大数，秒数小一点好看（2023-11 起算）；各机器一样就行
## 常驻世界的图（main.gd 进图 / net.gd 换人撑联机 / raid_manager.gd 不限时、陨落再起都认这一份）
const WORLD_MAPS := ["city", "sfgate", "tokyo_tower", "nyc"]      # 2026-12-11 学院大厅的传送门接了东京铁塔 / 纽约


## 世界时间（秒）：局域网里的机器一般都对过时，差个一两秒不影响 5 分钟一轮的东西
static var _room_ms := -1
static var _sample_ms := 0


# 授权房只在两次服务器采样之间推进显示，不允许改本机日期提前轮换阵法。
static func sync_room(ms: int) -> void:
	_room_ms = ms
	_sample_ms = Time.get_ticks_msec()


static func now() -> float:
	if _room_ms >= 0:
		return (_room_ms + clampi(Time.get_ticks_msec() - _sample_ms, 0, 1000)) * 0.001
	return Time.get_unix_time_from_system() - EPOCH


## 图 id → 固定种子（FNV-1a，不依赖引擎的 hash 实现，各版本 / 各机器算出来一样）
static func map_seed(map_id: String) -> int:
	var h := 2166136261
	for b: int in map_id.to_utf8_buffer():
		h = ((h ^ b) * 16777619) & 0xffffffff
	return h & 0x7fffffff
