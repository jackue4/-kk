extends RefCounted
## 端内自检与模拟快照共用同一排空条件，独立后无需为量帧加载拍照和百人压测脚本。

## 塌的还没完（DK 排队 / 下落动画 / 演出）。city_boot 的 --city-perf / --city-web-perf 也用它等塌完
static func collapsing(lv: Node) -> bool:
	var dk: Node = lv.get("dk")
	var glue: Node = lv.get("dk_city")
	return int(dk.call("collapses_pending")) > 0 or not (dk.get("_falls") as Array).is_empty() or not (glue.get("_live") as Dictionary).is_empty()


## DK 积压清完、也没有在塌的楼（city_boot 的 --city-perf / --city-web-perf 等破坏排空用）
static func idle(lv: Node) -> bool:
	return int((lv.get("dk") as Node).call("backlog")) == 0 and not collapsing(lv)
