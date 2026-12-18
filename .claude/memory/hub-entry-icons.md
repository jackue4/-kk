---
name: hub-entry-icons
description: 2026-12-08 主城右上七颗入口 = 用户出的漫画徽章（第二版：魔法 / 技能 / 图鉴 / 抽卡 / 备战 / 商店 单张 + 等级从总图切），图里自带中英文字签；对应关系、文件、按钮按徽章大小排 + 窄屏整排缩小
metadata:
  type: project
---

2026-12-08 用户先给了 game_ui_icons.zip（第一版七张竖长徽章），接上后又发了第二版：「重新用这几个icon，其中等级的icon在图集里面，你自己切出来，重新替换一下，icon要做布局适配，你自己调整一下」。
第二版：六张单图 1254×1254 透明 webp（魔法 MAGIC 书 / 技能 SKILLS 卷轴 / 图鉴 CODEX / 抽卡 SUMMON / 备战 LOADOUT / 商店 SHOP）+ 一张 2000×667 七颗总图（只从里面切了「等级 LEVEL」，第 1720~1992 列；总图里的魔法是水晶，不用）。

**对应（我定的，按图里字签）：** 魔法 → 法诀、技能 → 传承、图鉴 → 图鉴、抽卡 → 启灵、备战 → 备战、商店 → 坊市、等级 → 境界。
图里的字是「魔法 / 技能 / 抽卡 / 商店 / 等级」，和游戏入口名不一样，没另加游戏名（免得两套字）——用户要改字就得重出图。

**文件：** 原图存 `_tasks/vivid/hub_icons_src/`（不进包）；处理后 `assets/ui/hub_icons/hub_<fajue|inherit|codex|draw|prep|shop|rank>.png`
= 按内容外框裁、等比塞进同一张 240×250 透明画布（水平居中、底边对齐 → 七条字签一条线），导入开 mipmap。

**怎么画 / 排：** `scripts/vivid/vk_meta.gd` 的 `DOCK_ART` / `dock_art()` / `ART_K`：有图的入口 `dock_tile` 按钮 = 徽章大小（d × 1.19 / 1.24 ≈ 100×104），整张画图，
不画白方块和底下的字签（meta `art` / `base_size`）；悬停上抬、按下下沉压暗。`hud.gd` `_layout_dock`：靠右、从右往左按各颗实际宽度排（DOCK_GAP_ART 2），
七颗放不下（会压到左上玩家牌）就整排等比缩小（改 size 不动 scale——press_fx 松手会把 scale 设回 1），最小 0.7；红点 / 锁按按钮 size 定位。
**取代了** [[celestial-icons]] 里的主城入口七颗（法诀修饰那 23 条 celestial 图不变）；风格总纲见 [[vivid-comic-ui]]。
