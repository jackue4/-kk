---
name: notify-feed-top-right
description: 12-09 大世界 HUD 改版：击败 / 获得 = 右上角富文本 + 图标队列；手机端小地图 + 背包 / 法诀去左上、玩家牌改成底部正中状态条（血蓝拼一根）；自检 --note-test
metadata:
  node_type: memory
  type: project
  originSessionId: bcf76e49-508b-4f2b-9def-a0cb85cd7705
  modified: 2026-12-09T02:58:01.116Z
---

**一、提示队列**（2026-12-09 用户：「击败敌人，跟资源获取的提示，改为右上角显示，用富文本+icon的形式显示，不要底图，排成对列，显示完依次向上移动消失」）
- `scripts/vivid/notify_feed.gd`（RichTextLabel + 图标、粗墨描边 + 软投影、没底板）；raid_hud 的 `feed()` / `kill_note()`（骷髅图标）/ `note()` 都进这一列；顶部正中老「获得」卡（loot_feed_row.gd）不用了。
- 新的接在最下面；亮 3.2 秒后最老的先往上飘走、一条一条走（隔 0.26 秒）；同 key 并成 ×N；超上限（桌面 6 / 手机 4）提前挤走。
- 桌面：贴小地图右沿、排在小地图下面。手机：右上、右沿离屏幕右边 244（让开「阵 / 飞」按钮列），杂项提示条（toast）接在它下面、也从右边滑进来。
- 首领被击败的顶部大字播报（banner）还在。

**二、手机大世界 HUD 布局**（同日，用户照一张二游截图提的：地图左上、神识按钮放大、左上那行 UI 简化挪到底部居中、血 / 蓝一排、最底下经验、觉醒条在血条上面动态显示，右侧留给播报）
- 小地图左上 (16,12)，「识」字签放大 1.4 倍（minimap.big_tag）；背包 + 法诀两颗圆按钮竖着排在小地图右边（用户追加要求）。
- 玩家牌 `player_plate.set_bottom(true)`（hud.gd `_place_plate`，条件 = 手机且 plate.raid 有效；主城照旧左上角）：头像 / 境界签 / 战力藏起来，境界写进修为条的字。
- 血条 + 蓝条：**同高、同斜率、共用一道斜接缝拼成一整根**；用户两次纠正：别分开、别大小不一，接缝上**不要**宝石之类遮挡，**不要**黑底外框，和底下经验条**留间距**（12 像素）。
- 觉醒条（hud._awk_vb）摆在血条正上方，有蓄力 / 觉醒中才浮出来，空槽收掉。
- 左上占位用 raid_hud `_tl_block()`（手机 = 小地图 + 按钮列），播报 / Boss 条都按它让。

**自检**：`-- --note-test [--touch]`（note_feed_selftest.gd，手机多两项：底部状态条位置、觉醒条浮出）；tsb_show 的 fdrop 碎片合并检查读 `_note.text_of("inh_shard")`。

相关：[[hud-target-hp-tag]] [[vivid-comic-ui]] [[mobile-first-block-style]]

12-09 下午：斗法场 / 教学场也接上了（brawl_level 自建 NoteFeed、hud.plate_bottom 在任何非大厅关卡的手机档都摆底部），随 `1ddb4dd` 上线。

**12-10 用户：「左上角不要玩家牌，要做成地图，所有大世界的关卡都一样，只有大厅才用角色牌，pc 端也是一样的」**：电脑 / 手机所有关卡 = 左上小地图 + 底部正中状态条；没有搜打撤管理器的关卡由 scripts/vivid/level_minimap.gd 补小地图（俯视正交相机拍底图）。线上 50f9e3e。
