---
name: vivid-comic-ui
description: 2026-12-08 全游戏界面换成「晴空漫画」风（二游 / 漫画 / 明亮高饱和 / 斜切色块 + 墨描边 + 得意黑），取代纸面 / 墨玉 / 漫画样张三套；规范 _tasks/vivid/STYLE.md、套件 scripts/vivid/、没换的页面、踩到的坑
metadata:
  node_type: memory
  type: project
  originSessionId: bcf76e49-508b-4f2b-9def-a0cb85cd7705
  modified: 2026-12-08T06:59:06.915Z
---

2026-12-08 用户原话（带 7 张参考图 + 一段录屏）：「将现在游戏整体的界面风格改为这种二游，漫画风，轻松明亮，简约，高饱和，有设计感，艺术感的风格……
除了启灵，图鉴，卡片这些ui先不改之外，其它用到ui的地方，你都需要改动……先用godot中的资源，自己程序化生产需要的素材，不要调用mcp生成资源」。
**所以 [[paper-xianxia-ui]]（宣纸）、[[meta-ui-overhaul]]（墨玉金线）、[[comic-ui-direction]]（武侠分镜样张）都过时了**，新界面一律走这一套。

**Why:** 用户嫌整体界面丑、风格不统一；参考是明亮的二游漫画 UI（斜切色块、粗墨描边、高饱和撞色、大量弹跳动效）。

**How to apply:**
- 规范：`_tasks/vivid/STYLE.md`（配色 / 字体 / 形状 / 动效 / 明暗两极 / 自检）。开工新界面前先读。
- 套件 `scripts/vivid/`：`vk.gd`（色板 INK/WHITE/PINK/LIME/SKY/BLUE/YELLOW…、`title()` 得意黑 / `body()`、para / fill / outline / text、`sbox()` 缓存样式）、
  `skew_box.gd`（斜切 StyleBox）、`vk_button / vk_bar / vk_icons / vk_fx / vk_bg / vk_tabs`、`overlay_kit`（结算 / 突破 / 载入）、`meta_pages_kit`、
  `hud_kit_raid(_nodes)`、`hud_pen`、`cine_title`、`target_tag`。老入口 vk_style / vk_meta / ink_style 是转接层。
- 两极：主城 / 备战 / 坊市等 meta 页 = 亮底白卡；局内 HUD = 深色玻璃 + 白字墨描边（压在 3D 上要读得清）。
- **没换的**（用户点名先不改 / 本轮没碰）：启灵（draw 3D）、图鉴（codex book）、传承卡片本身、fest_kit、meta_kit.gd、ui_style.gd 本身。
- **12-08 晚传承壳 + 养成页 + 法诀页也换了**（版式 `_tasks/vivid/ROSTER_PAGES.md`）：壳 inherit_ui.gd 页签挪到顶上、白签计数、`set_lite()` 亮底；
  养成第一版（胶片竖列名册 + 同心圆展台 + 蓝斜块 + 右栏一屏全摆）被用户打回「**养成做的太花了**」→ 第二版照绝区零式角色页：
  **左边深色轮盘选卡（圆头像沿弧排开、正中的放大带粉名签、拖转 / 点头像）+ 右边白面板用小页签切「属性 / 技能 / 觉醒」**，卡后只留淡水印。
  以后这类养成 / 详情页：一次只给一个页签的内容，别把所有信息平铺；装饰（同心圆 / 网点 / 大色块）能省就省。
- **12-08 晚第三轮：「质感不够，不要用这种直角，做点倒角，圆润一点，卡片地下的投影也很假……将整体质感提升一下」**
  → 新层 `scripts/vivid/vk_soft.gd` + `vk_soft_button.gd`（圆角 + 釉面渐变 + 羽化软影 + 径向接触影），规则写在 STYLE.md 第 7 节。
  **新做 / 重做的界面别再用尖角平行四边形、错位硬投影、墨色粗描边、边缘清楚的灰椭圆地影。** 已换：传承外壳 / 养成 / 法诀页；其余晴空漫画界面还是硬边，等用户点头再铺。
  线上 `4caee1c`（12-08 晚，叠在别的会话的 9caea5a 上）。**坑：圆角渐变别逐三角形画**（VK.fill_vgrad >4 点就是逐片），法诀页每帧整页重画，网页单线程上会把自检拖超时；用 `VKSoft.fill_v`（一次 draw_polygon）。
- 素材全是代码画的（多边形 + 着色器），没用生图服务。
- 得意黑网页随包：`assets/fonts/SmileySans-Oblique.subset.ttf`，加了新字要重跑 `PYTHONIOENCODING=utf-8 python -I _tasks/vivid/font_smiley_subset.py --write`，
  正文补字 `python -I _tasks/ui_kit/font_check.py --patch`，再 `--import`。
- 坑：**SkewBox 的属性必须 @export**——`Resource.duplicate()` 只复制存储属性，没 export 的会变回默认（之前复制出来是一条白底）；
  `VK.fill` 的 aa 折线会出毛边，要硬边就 aa=false；3D 头顶的东西要藏用 `layers = 0`，别抢 `visible`（别处每帧在设）。
- 局内 HUD 的用户反馈见 [[hud-target-hp-tag]]；突破 / 觉醒特效仍只许空间波动（[[qi-fx-space-wave-only]]）。
