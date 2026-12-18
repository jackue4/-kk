---
name: paper-xianxia-ui
description: 修仙游戏界面的定调 —— 素净宣纸面 + 细墨线 + 一点朱砂 / 远山 / 祥云；新界面一律走 ui_style.gd 的「纸片」样式
metadata:
  node_type: memory
  type: feedback
  originSessionId: d924f9a1-4c64-4839-af58-d048b46cb658
  modified: 2026-11-20T09:33:52.793Z
---

2026-11-20 用户要求（原话）：「重点优化整个游戏中的界面 ui，将背包，血条，关卡选择，等一下 ui 样式改为修仙风的 ui，
底图干净简单，类似纸面的效果，带一点简单的元素即可，整个审美要好看」，并指定用生图服务（见 [[image-gen-mcp]]）出素材。

**Why:** 原来是墨底金边的深色牌子 + 纯色块，用户觉得不够修仙、不好看；他要的是「干净的纸面」，装饰点到为止。

**How to apply:**
- 面板 / 按钮 / 背包格 / 条框都从 `scripts/ui_style.gd` 取（`scroll / plaque / slot / bar_frame / style_button / style_primary / seal / rule / deco / icon`），
  底层是 `scripts/ui_paper_box.gd`（自定义 StyleBox：一张宣纸底纹平铺 + 九宫格细墨线 + 投影 + 可选远山）。不要再各写各的 StyleBoxFlat。
- 素材在 `assets/ui/`，由 `_tasks/ui_kit/make_ui.py` 从 `_tasks/ui_kit/raw/` 的生图原图加工；要加新图标 / 新关卡画就照那个脚本加一项再重跑。
- 纸面上的字用墨色不描边（`TEXT_INK / TEXT_SOFT`）；直接压在 3D 场景上的字才用浅色 + 深描边。
- 纸底的条上，填充色要用压得住的重色（朱砂 / 石青 `QING` / 靛蓝 / 赭黄），近白、浅金、浅青在纸上看不见。
- 装饰克制：一方朱印、一笔枯墨、底边一抹淡墨远山就够，别堆花纹（这是我对「带一点简单的元素即可」的理解）。
- 调样式先跑小样页（几秒出图，不用进游戏）：`_tasks/ui_kit/gallery.gd`、`_tasks/ui_kit/select_test.gd`，用法写在文件头；流程见 [[xiuxian-godot-workflow]]。
- 网页 / 手机上字体不一样（随包的黑体 + 宋体粗体，行高更大、没有系统楷体）：纸条 / 卡片的高度要跟着文字算，别写死；
  加了新文字要补字。做法和导出前的检查见 [[web-mobile-deploy]]。
- 触屏按钮同一套：圆纸片 + 一笔墨圆（`enso`），按下变朱砂底；仍然遵守 [[mobile-first-block-style]]。
- **主界面布局**（2026-11-20 用户定，原话：「左上角玩家头像+血条蓝条，下方+当前境界+战力值的布局，然后右上角加入背包的按钮」）：
  - 左上角 = 玩家牌 `scripts/player_plate.gd`（`hud.gd` 建，大厅和大世界共用）：圆头像（同款方块人的头肩用 SubViewport 现拍一张，换境界才重拍；
    圈里的弧 = 修为进度，右下小朱印 = 修为等级）+ 气血 / 灵力条 + 一行「境界 · 战力」。战力是只给人看的总分（`power()`），不参与结算。
  - 右上角 = 圆按钮 `UiStyle.round_icon_button`（位置 `UiStyle.corner_pos`）：大厅里开洞府（`hud.gd` 的 `_open_abode`，开着时暂停），
    大世界里开背包（`raid_hud.gd`，纸签写格数）。触屏层里原来那颗「包」拿掉了。
  - 小地图放哪用户没说，是我定的：大世界里排在背包按钮左边，再左边一张两行的小纸条（区域 / 禁地倒计时）；
    空战目标面板在大世界里让到它们左下。底部居中不再放气血 / 灵力条（只剩地面近战的架势条）。
  - 小样页 `_tasks/ui_kit/plate_test.gd`（可加 `--web-fonts`）；大厅洞府按钮自检 `_tasks/ui_kit/abode_open_test.gd`（会起正常主场景、读真存档，只开关不改东西）。
