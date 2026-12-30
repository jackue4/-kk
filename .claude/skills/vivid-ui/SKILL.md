---
name: vivid-ui
description: 在修仙游戏（magnolia_games 仓库 `xiuxian-RPG/游戏源码`，Godot 4.7）里照「晴空漫画」规范新做或修改任何界面时用：全屏页 / 面板 / 弹窗 / 按钮 / 页签 / 进度条 / 局内 HUD 块 / 提示 / 结算 / 载入页 / 触屏按钮的样子和布局。用户说「做个界面 / 加个面板 / 改按钮样式 / UI 丑 / 换皮 / 手机上挤了 / HUD 挪个位置 / 弹个提示」时先用它；做传承卡、启灵、图鉴这几处例外页时也用它查边界。和 xiuxian-dev（通用开发流程）一起用。
---

# 照「晴空漫画」做界面（vivid-ui）

**2026-12-22 起新做 / 重做的界面一律照 `docs/10_界面设计规范.md`（圆润胶囊）**：配色、字体、画法用 `scripts/vivid/cap.gd`，倒计时用 `scripts/vivid/cap_timer.gd`，样张 `_tasks/vivid/cap_gallery.gd`。下面的配色、字体、按钮、形状写法只适用于还没换的老界面；做事顺序、手机尺寸、性能和防重叠规矩照旧有效。

总纲在 `docs/05_美术规范.md` 第 2 节，细则在 `_tasks/vivid/STYLE.md`。这里只讲做事顺序，不重复规范全文。

## 0. 三条先记住

1. **新做 / 重做的界面一律用圆润层**（`scripts/vivid/vk_soft.gd` + `vk_soft_button.gd`）：圆角、上亮下暗釉面、羽化软影、白卡淡边。不要尖角平行四边形、错位硬投影、墨色粗描边、硬边灰椭圆地影（12-08 被否）。只是给老的硬边页小修补时，跟着那页原来的硬边写法，别一页里混两套。
2. **素材程序化画**（多边形 / 样式盒 / 着色器 / `vk_icons`），不调生图服务；确实要美术图的，写进 `_tasks/art_requests/美术需求清单.md` 的格式，代码里「有图画图、没图退回字 / 程序图」。
3. **`scripts/vivid/` 下现有文件不改**（多人同时在用）。缺工具写在自己的页面脚本里，或新建 `scripts/vivid/<你的名字>.gd`。

## 1. 开工前读（按需，别全读）

| 要做的 | 读 |
|---|---|
| 任何界面 | `_tasks/vivid/STYLE.md` 第 1~3、5、7 节；`docs/05_美术规范.md` 2.1~2.7 |
| 养成 / 详情 / 名册类页 | `_tasks/vivid/ROSTER_PAGES.md`（轮盘 + 小页签版式，一次只给一个页签） |
| 局内 HUD（大世界、空战） | `docs/05_美术规范.md` 2.8 HUD 位置表；`scripts/raid_hud.gd` 的 `_tl_block()` / `_place_banner`；`scripts/touch_controls.gd` 的 `BUTTONS` |
| 备战 / 背包 / 养成 / 商店 / 都市计划，和以后新做的整页 | docs/10 第 11 节 + `scripts/metro/`（外壳 `mt_page.gd`、画法 `mt_kit.gd`、弹窗 `mt_deal.gd`），样张看 `scripts/loadout/lo_recal.gd` |
| 解锁卡 | `scripts/vivid/meta_pages_kit.gd` 头注释 |
| 结算 / 转轮 / 横幅 / 载入这类演出页 | `scripts/vivid/overlay_kit.gd` 头注释；`scripts/load_veil.gd` |
| 碰到突破 / 觉醒相关界面 | `docs/05_美术规范.md` 5.3（不许放射线 / 彩屑 / 彩带） |

再看一眼现有样张找感觉（见第 4 节的 gallery 命令），整屏页的实物看备战和商店（`scripts/loadout/`、`scripts/shop/`，套件 `scripts/metro/`，写法见 `docs/10_界面设计规范.md` §11）。

## 2. 选底：亮还是暗

- **局外全屏页**（菜单、商店、养成、结算、入境、载入、教学卡）= **亮**：底 `vk_bg.gd`（`VK.BG` 网格），白卡 `VK.PAPER`，字 `VK.INK` / 次要 `VK.SOFT` / 英文装饰 `VK.MUTE`。
- **局内 HUD**（压在 3D 上）= **暗**：`VK.GLASS` 深色片 + 白 0.12~0.2 细边，白字；直接压在场景上的字加墨描边（`VK.outlined` / `VK.text(... ow, oc)`）。
- 字色跟着底走，两边常量别混。
- 老界面整身换皮：把 `preload("res://scripts/ui_style.gd")` 换成 `scripts/vivid/vk_style.gd`（亮）或 `scripts/ink_style.gd`（暗）；`ex/meta_kit.gd` 换成 `scripts/vivid/vk_meta.gd`。

## 3. 用现成控件搭（全部 `const X := preload(...)`，不写 class_name）

| 要的东西 | 用 |
|---|---|
| 色板 / 字体 | `scripts/vivid/vk.gd`：`VK.INK / PAPER / BG / ACCENT（主题蓝，旧名 PINK）/ LIME（现在是亮蓝，黑底上用）/ YELLOW 奖励 / TEAL 好消息 / RED 危险和敌方 / GLASS`，品阶 `VK.q_col(t)`，境界 `VK.realm_col(r)`；`VK.title()` 圆润粗体（标题 / 数字 / 按钮字）、`VK.body()` 正文粗黑体 |
| 圆润面板 / 卡 | `VKSoft.shadow()` 先画软影 → `VKSoft.face()` / `panel()` 画面；格子底 `VKSoft.TILE`；地影 `VKSoft.soft()`；圆珠 `orb()` |
| 按钮 | `VKSoftButton.make("文字", w, h, "pink")`（kind：pink = 主操作，画出来是主题蓝实底 / blue 淡蓝 / white / ink / lime / glass 局内）；属性 `icon_name / arrow / sub / badge / dot / selected / shine` |
| 页签 | 圆润：`VKSoft.well()` 凹槽 + 自画蓝色胶囊；整屏页的页签由 `metro/mt_page.gd` 管 |
| 进度条 | `slim_bar.gd`（圆润描边细条，2026-12-17 起全游戏统一；`set_value`、`col / col2`、`mirror`、`centered`、`notches`、`text`；别的画布里 `SlimBar.paint()`）；头顶 3D 小血条 `slim_bar_3d.gd`。老的斜切 `vk_bar.gd` 删了 |
| 功能图标 | `VKIcons.draw(ci, "bag", rect, 主色, 点色)`；物品本身用 `assets/ui/icon_*.png` |
| 画字 | `VK.text(ci, font, s, x, y_mid, fs, col, align, ow, oc)`、`VK.fit_fs()` 自动缩字 |
| 装饰（每屏两三样） | `VK.head_tab / tag / slashes / cross / tri_squares / halftone / dots`，英文小字只当装饰 |
| 动效 | `scripts/vivid/vk_fx.gd`：`tween / pop / slide_in / fade_in / cascade / roll / stamp / wipe / rings / kinetic / transition` |
| 物品格 | `scripts/item_view.gd` 的 `tile()`（大图标 + 一行名字）；`vk_meta.gd` 的 `Tile` |
| 局外页部件 | `meta_pages_kit.gd`：`Hero / NameTag / Attr / Price / RailTab / BagChip / Head / TipBubble` |
| 局内 HUD 零件 | `hud_kit_raid.gd`（`glass / name_tag / chip`）、`hud_kit_raid_nodes.gd`（`Strip` 提示条、`BandTitle` 顶部播报、`InfoCard`）、`notify_feed.gd`（右上提示队列）、`target_tag.gd`（敌人身边血条） |
| 演出页 | `overlay_kit.gd`（`stamp_draw / kinetic_draw / rings_draw / plate / photo / Confetti`）、`cine_title.gd`（竖排演出题字） |
| 重 3D 页的载入 | `LoadVeil.make(页, "题名", "副字")` → `progress` → `finish()`；页的 `_ready` 里别当帧搭重东西 |

写法要点：
- 动效走 `VKFx.tween(node)`（界面开着时树是暂停的）；自写 `_process` 的节点设 `process_mode = PROCESS_MODE_ALWAYS`，动完关掉。
- 圆角渐变一形一次：`VKSoft.fill_v`；别用 `VK.fill_vgrad` 画 >4 点的形（逐三角形，网页拖垮）。软影别每帧 new 样式盒。
- `VK.sbox()` 有缓存，要改先 `duplicate()`；SkewBox 不是 StyleBoxFlat，改色用 `.set("fill", …)`。
- 按钮字照样写在 `Button.text`（自检按字找按钮）；节点名别随手改。
- 可点的控件加进 `touch_ui` 分组；右侧新东西先对 `touch_controls.gd` 的 `BUTTONS` 避让。
- 字下面紧跟的条 / 框按 `get_minimum_size()` 算位置（网页字体行高更大）。
- 3D 头顶的东西要藏用 `layers = 0`，别抢 `visible`。
- 新脚本：不写 class_name、变量写类型、LF 行尾、中文注释写为什么。

## 4. 手机尺寸怎么验

隐藏窗口跑（别起可见窗口、别杀别人的 Godot），只看 `_shots/preview/*.jpg`，别读 `_shots/*.png`：

```
python _tasks/trailer/run_hidden.py . <日志前缀> --resolution 1701x900 [--rendering-method gl_compatibility] -s res://<小样脚本> -- <参数>
```

| 看什么 | 小样 / 自检 |
|---|---|
| 组件 / 转场 | `_tasks/vivid/gallery.gd -- <输出目录> [--web-fonts] [--page=a|b]` |
| 触屏键 / 摇杆 / 演出题字 | `_tasks/vivid/ctrl_gallery.gd -- [--web-fonts]`（打印触屏层绘制调用数） |
| 横幅 / 播报 / 载入页 | `_tasks/vivid/overlay_gallery.gd -- <输出目录> [--page=fx|veil|load] [--web-fonts]` |
| 大世界 HUD 互相压没压 | `_tasks/ui_kit/raid_hud_test.gd -- <输出目录> [前缀] [--desktop] [--web-fonts]` |
| 备战 / 商店 / 境界 | `_tasks/ui_kit/meta_game_test.gd -- <输出目录> --qa-metaui [--touch]`；备战、商店各屏 `python -I _tasks/metro/run.py _tasks/metro/<屏>_test.gd`（见 docs/06） |
| 传承壳 / 养成 | `_tasks/inherit/ui_test.gd -- --inherit-ui-test=grow [--touch] [--web-fonts]` |
| 法诀页 | 游戏里 `-- --fj-show=page`（含 `ui_boxes / ui_overlaps` 重叠检查） |
| 局内提示队列 / 底部状态条 | 游戏里 `-- --note-test [--touch]` |
| 新手任务卡 | `_tasks/newbie/card_shot`（用法见 `_tasks/newbie/DESIGN.md`） |

- 分辨率至少看三档：**1701×900（手机）**、1600×900（桌面）、一个窄屏（1280×720 或 740×360）。
- 两档渲染器：桌面 + `--rendering-method gl_compatibility`（放在 `-s` 前面）；手机字体加 `--web-fonts`。
- **防重叠**：复杂页照法诀页的做法，写一个 `ui_boxes() -> Array`（各块占的框）+ `ui_overlaps()`，自检里断言为空；简单页至少在 1701×900 截图上肉眼查和触屏按钮 / 玩家牌 / 小地图有没有压。
- 字号对照：正文 ≥ 21、物品名 21~24、可点 ≥ 58 高、格子 ≥ 98；放不下整块缩、不放大。
- 写完马上语法检查：`<Godot console exe> --headless --path . --check-only --script res://<文件>`，grep `SCRIPT ERROR|Parse Error`（exe 路径见 `docs/06`，负责人本机是 `D:/ugc-ai/tools/godot/Godot_v4.7.2-stable_win64_console.exe`）。

## 5. 交付前自查

- [ ] 用的是圆润层（或明确是在老硬边页上小修）；没有尖角 / 错位硬影 / 粗墨边 / 硬边灰椭圆。
- [ ] 亮 / 暗底选对了，字色跟底；颜色语义对（主题蓝 = 选中 / 主操作，红 = 危险 / 敌方，黄 = 奖励，不要粉色）。
- [ ] 标题 / 数字 / 按钮字用 `VK.title()`，正文 `VK.body()`；新字已记下要补字（得意黑 `_tasks/vivid/font_smiley_subset.py --write`、正文 `_tasks/ui_kit/font_check.py --patch`，统一做的话交差时说明）。
- [ ] 少写字：没有可删的说明句 / 空状态提示；详情页一次只显示一个页签。
- [ ] 局内没有新加常驻条 / 牌子；敌人信息挂在敌人身边；没碰 `xp_pop.gd`。
- [ ] 突破 / 觉醒相关界面里没有放射线、彩屑、彩带、全屏闪。
- [ ] 没改例外页：启灵、图鉴、传承卡片本身、`ex/meta_kit.gd`、`ui_style.gd`（除非任务就是改它们）。
- [ ] 没改 `scripts/vivid/` 现有文件；没调生图服务。
- [ ] 1701×900 + 桌面 + 窄屏截过图，两档渲染器都看过；没压住触屏按钮 / 小地图 / 玩家牌。
- [ ] 动效走 `VKFx.tween`，不动时不 `_process`、不每帧 `queue_redraw`。
- [ ] 现有自检照过（按钮按 `.text` 找、节点名没改）；语法检查 0 错误。
- [ ] 交差写清：改了哪些文件、每个界面改成什么样（布局 / 配色 / 动效逐条）、截图路径、跑了哪些自检和结果、拿不准的地方。不提交、不部署（除非负责人要）。
