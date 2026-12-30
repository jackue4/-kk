# 「晴空漫画」界面规范（2026-12-08 全游戏界面换风格）

> 2026-12-22 起被「圆润胶囊」取代：新做 / 重做的界面照 `docs/10_界面设计规范.md`。本文只用来维护还没换掉的老界面。
> 同日主题色定为蓝：下文写的亮粉 `PINK`、黄绿 `LIME` 在代码里已经是主题蓝 / 亮蓝，斜切形状也已画成圆角。

用户原话：「现在整体的游戏风格ui都不好看……将现在游戏整体的界面风格改为这种二游，漫画风，轻松明亮，简约，高饱和，有设计感，艺术感的风格……
发挥 godot 2D 的最大优势，优化整体的 ui 设计，动效，让整体游戏风格一致，GUI 动效流畅，有设计……除了启灵，图鉴，卡片这些 ui 先不改……
先用 godot 中的资源，自己程序化生产需要的素材，不要调用 mcp 生成资源……要有丰富的动效表现」

参考：CITY SIGNAL 那套（白底网格 + 皇家蓝 / 亮粉 / 荧光黄绿三色、斜切平行四边形、黑底斜角题签「▌基础属性 //」、大号斜体数字、
英文小字装饰「SECTOR A-01 // …」、「///」斜杠、「+」十字、三色小方块、粉色主按钮右下角一枚黄绿三角 + 箭头、背包是淡彩品阶卡 + 右侧详情栏）；
格斗 HUD（斜切分段血条、粗黑描边）；远光 84 动效（荧光平行四边形擦入、人物身后同心圆扩散、菱形全屏转场、大字逐个砸进来带描边残影）。

样张：`python _tasks/trailer/run_hidden.py . _shots/vk_gal --resolution 1600x900 -s res://_tasks/vivid/gallery.gd -- "D:/GodotProjects/修仙游戏/_shots/vivid" [--page=a|b]`
→ `_shots/vivid/vk_gallery_a_0.jpg`（组件）/ `_b_*.jpg`（转场）。动手前先看一眼这两张。

## 1. 两种底色（字色跟着底走，别混）

| | 用在哪 | 底 | 字 | 换皮库 |
|---|---|---|---|---|
| **亮** | 局外全屏页（境界 / 商店 / 备战 / 解锁卡 / 结算 / 入境 / 载入 / 教学卡） | `VK.BG` 浅灰蓝 + 网格（`vk_bg.gd`），白卡片 `VK.PAPER` + 硬投影 | 墨 `VK.INK`，次要 `VK.SOFT`，英文装饰 `VK.MUTE` | `vk_style.gd`（接口 = ui_style.gd）、`vk_meta.gd`（接口 = meta_kit.gd） |
| **暗** | 局内 HUD（压在 3D 画面上：血条、技能、小地图、提示、拾取卡、飘字） | 深色斜切片 `VK.GLASS` + 细白边 | 白，压在场景上的字加墨色描边 | `scripts/ink_style.gd`（已原地换成新风格，接口不变） |

## 2. 颜色语义（vk.gd 常量）

- `BLUE 2f5bff` 皇家蓝：结构 / 自己 / 主数据 / 灵力；`BLUE_L` 淡蓝底。
- `PINK ff3d8e` 亮粉：主操作按钮 / 选中 / 敌方 / 危险前兆；`PINK_L` 淡粉底。
- `LIME d4f53c` 荧光黄绿：强调、GO、进度条前沿、选中角标（**小面积**点缀，别大片铺）。
- `YELLOW ffd23c` 奖励 / 星 / 灵石；`ORANGE` 通天灵宝；`TEAL 17d7b6` 好消息 / 完成 / 回血；`RED ff3a4f` 掉血 / 失败；`VIOLET` 古宝。
- 品阶：`VK.q_col(tier)` / `VK.q_soft(tier)`（0 凡品灰 · 1 灵器绿 · 2 法宝蓝 · 3 古宝紫 · 4 通天灵宝橙）。境界色 `VK.realm_col(realm)`。
- 硬投影：`Color(VK.INK, 0.14)` 偏移 `(5, 6)`；强调件的投影用实色（墨 / 蓝 / 粉），像漫画贴纸。**不用糊的阴影 / 发光**。

## 3. 形状和字

- 斜切统一 `VK.SKEW`（≈12°，往右倾）：按钮、签、条、页签、题签都是平行四边形（`VK.para(rect)`），卡片右上切角（`VK.cut(rect, 0, 切角, 0, 0)`）。
- 字体：标题 / 数字 / 按钮字 / 英文装饰 = **得意黑** `VK.title()`（斜体粗）；正文 = 粗黑体 `VK.body()`。数字要大（主数值 40~64 号）。
- 手机优先：正文 ≥ 21 号、可点的东西 ≥ 58 像素高、格子 ≥ 98；别满屏按钮 / 键位提示（见记忆 mobile-first-block-style）。
- 装饰（每屏挑两三样，克制）：`VK.head_tab`（黑底斜角题签 + 蓝竖条 + 粉 / 黄绿两道斜块）、`VK.slashes`（///）、`VK.cross`（+）、`VK.tri_squares`（三色块）、
  `VK.halftone`（网点）、`VK.dots`、`VK.tag`（实心斜签）、英文小字（如 `REALM // 04`，`VK.MUTE` 14~16 号，只当装饰不承载信息）。
- 老的水墨装饰（云纹 / 远山 / 枯笔 / 金线 / 莲花 / 印章贴图 / meta_ring / meta_corner）一律不要了。

## 4. 组件（scripts/vivid/，都不写 class_name，用 preload）

- `vk.gd`：配色、字体、几何、`text(ci, font, s, x, y_mid, fs, col, align 0/1/2, outline_w, outline_col) -> 宽`、`fill / outline / fill_clip / fill_vgrad / fill_hgrad`、
  `card(ci, rect, opt)` / `sbox(opt)`（样式盒，opt 字段见 skew_box.gd：fill fill_b line line_w skew skew_left skew_right cut cut_bl shadow shadow_off stripe stripe_w stripe2 top top_w grow + margin / margin_h / margin_v；**有缓存，要改先 duplicate()**；skew_box.gd 的属性都是 @export，duplicate 能带上——12-08 之前不是，复制出来会变回白底）、
  `label / outlined / para_label`、`fit_fs`、`fmt_int`。
- `skew_box.gd`：StyleBox 子类（斜切 / 切角 / 硬投影 / 左色条 / 顶线 / 竖直渐变）。注意它不是 StyleBoxFlat：老代码里 `as StyleBoxFlat` 再改 bg_color / border_* 的地方要改成 `.set("fill", …)` / `.set("line", …)`。
- `vk_button.gd`：`VKButton.make(text, w, h, kind, fs)`，kind = pink（主操作）/ blue / white / ink / lime / glass（局内暗底）；属性 `icon_name`（vk_icons 名）、`arrow`（→）、`sub`（英文小字）、`shine`（扫光）、`badge`、`dot`（红点）、`selected`。
  `.text` 照常可读写（自检按字找按钮），按下有厚度下沉。
- `vk_icons.gd`：`VKIcons.draw(ci, name, rect, 主色, 点缀色)`，两色扁平图标：bag prep shop realm inherit draw codex fajue back arrow close plus check settings mail lingshi power heart drop sword shield lock star map exit skull clock chest user flag eye trophy gift fist flame wave list up pill seed。
  **物品本身的图标照旧用 assets/ui/icon_*.png**（UiStyle.icon / MetaKit.icon），界面功能图标用 vk_icons。
- `slim_bar.gd`：圆润描边细条（2026-12-17 起全游戏的进度条 / 血条都用它，老的斜切 `vk_bar.gd` 删了）：`set_value(v)` / `snap(v)`、`col` / `col2` 渐变、`mirror` 右往左、`centered` 中间往两边、`notches` 竖刻度、`text` 压条正中；别的画布里画同款用 `SlimBar.paint(pen, 矩形, 选项)`。头顶 3D 小血条用 `slim_bar_3d.gd`。
- `vk_bg.gd`：局外页底（网格慢漂、十字、`block` 蓝色斜块 + 水印大字、`code` 右上英文、`dim` 压暗）。
- `vk_fx.gd`（全部补间都是暂停时照走）：`tween / pop / slide_in（带回弹）/ fade_in / cascade / stretch_in / roll（数字滚）/ stamp（大字砸下 + 描边残影）/
  wipe（荧光平行四边形擦过）/ rings（同心圆扩散）/ burst（漫画放射）/ kinetic（一行大字逐个砸进来）/ transition（菱形全屏转场，盖满时回调）`。
- 换皮库：`vk_style.gd`（亮，ui_style 接口）、`ink_style.gd`（暗，已原地换好）、`vk_meta.gd`（亮，meta_kit 接口，含 Tile 物品卡、境界徽记 draw_realm_crest、money、round_button、tab、tag）。

## 5. 动效（要「丰富、流畅、有设计」，但不吵）

- 进场：面板 `slide_in` 带回弹 + 依次错开 0.04~0.06 秒；格子 `cascade`；标题题签 `wipe`；数字 `roll`；大事件（突破、结算、解锁）用 `kinetic` / `stamp` + `rings` / `burst`。
- 常驻微动：主按钮隔几秒扫一道光（shine）、网格底慢漂、角标 / 红点轻轻上下浮、选中卡片的粉色错位投影弹一下。
- 交互：按下下沉（VKButton 自带）、悬停描边变墨、选中弹一下。
- 全屏切换（开 / 关整页）可以用 `VKFx.transition`（菱形转场）。
- 禁止：全屏黑白闪屏 / 大面积闪白（记忆 no-flashing-screen-filters）、彩带旋涡、半透明糊成一片的光。
- 性能（手机网页）：别让几十个节点每帧 queue_redraw；只有在动的东西开 _process，动完关掉；别现算全屏着色器。
- 局外页面开着时树是暂停的：补间一律 `VKFx.tween(node)`（= TWEEN_PAUSE_PROCESS），自己写 _process 的节点设 `process_mode = PROCESS_MODE_ALWAYS`。

## 6. 工作规矩

- 不改：启灵（page_draw3d / draw_stage / card3d）、图鉴（page_codex3d / codex_book / page_codex）、卡片页（page_grow / page_forge / inherit_card / reveal_fx / jackpot_fx / dissolve_fx）、
  inherit_ui.gd 外壳、fj_page.gd、`scripts/ex/meta_kit.gd`（上面这些页还在用它）、`scripts/ui_style.gd`。
  杀怪修为飘字 `xp_pop.gd`（12-08 用户：「修为不要背景，只需要字体，字体保持之前的q弹风格，这块不用改」——已退回 12-04 原版，换皮版存档 `xp_pop_vivid_1208.gd.txt`）。
- 局内大字播报（raid_hud 的 banner：Boss 现身 / 击败 / 禁制…）贴屏幕顶部正中（12-08 用户点名），别再挪回画面中间。
- **scripts/vivid/ 下现有文件别改**（几个人同时在用）；缺工具就写在自己的文件里，或者新建 `scripts/vivid/<自己的名字>.gd`。
- 只改分给自己的文件；任何时候脚本都要能编译（别的人在跑游戏 / 自检）。每次写完马上
  `"/d/ugc-ai/tools/godot/Godot_v4.7.2-stable_win64_console.exe" --headless --path . --check-only --script res://<文件>`，grep `SCRIPT ERROR|Parse Error`。
- 新脚本不写 class_name；变量写类型（Variant 推断会被当错误）；LF 行尾；注释用中文，写清楚为什么。
- 不调用任何生图 MCP；素材全部程序化画（_draw / 多边形 / 样式盒 / 着色器）或用项目里现成的图。
- 截图走 run_hidden（隐藏窗口）：`python _tasks/trailer/run_hidden.py . <日志前缀> --resolution 1600x900 [-s res://<样张脚本>] -- <参数>`；
  **别直接读 _shots/*.png**，用 PIL 缩成 ≤1200 宽的 JPG 存 `_shots/preview/` 再看。报错看 `<日志前缀>_err.txt`。
- 画面两档都要看：桌面档 + `--rendering-method gl_compatibility`（网页 / 手机）；手机布局加 `--touch`。
- 现有自检要照样过（按钮按 .text 找、节点名别改）；改了布局就跑对应的自检。
- 别起可见的游戏窗口、别杀别人的 Godot 进程；挂住的测试按自己的 PID 杀。
- 不提交、不部署、不改记忆文件；字体子集（得意黑 / 网页正文）最后统一重做，你不用跑。
- 交差时写：改了哪些文件、每个界面改成什么样（布局 / 配色 / 动效逐条）、截图路径、跑了哪些自检和结果、没做完 / 拿不准的地方。

## 7. 圆润质感（2026-12-08 晚追加，新做 / 重做的界面一律照这条）

用户原话（看了传承养成第二版）：「质感不够，不要用这种直角，做点倒角，圆润一点，卡片地下的投影也很假，你不觉得吗？将整体质感提升一下」。

- **形状**：不再用尖角平行四边形 / 切角。一律圆角（面板 22–26、格子 12–14、签 / 胶囊 = 半高），斜度降到 `VKSoft.K`（0.1）或不斜。
- **面**：竖直渐变（上亮下略深）+ 上半一层很淡的釉光（`VKSoft.face` 的 gloss 0.14–0.22，白卡不加）。
- **投影**：羽化软影（`VKSoft.shadow`，偏蓝的墨色 a 0.16 左右、往下 5–14 像素），不要错位硬投影、不要粉 / 蓝色块影；选中态用一团柔光（`VKSoft.soft`）或同色软影。
- **描边**：白卡只描一圈很淡的边（`VKSoft.EDGE`），不用墨色粗描边；暗底玻璃用白 0.12–0.2 的细边。
- **地影**：物体（卡 / 角色）下面的影子 = 径向羽化的接触影（`VKSoft.soft`），中心深边缘化开，跟着物体浮起变淡变宽、翻面变窄；别画一块边缘清楚的灰椭圆。
- **页签**：凹槽（`VKSoft.well`）里滑动的粉色胶囊；顶栏页签 = 圆角胶囊，选中墨色 + 底下一颗黄绿小点。
- **按钮**：`vk_soft_button.gd`（接口同 VKButton）：圆角、釉面、同色压深的底座、软影。
- 套件：`scripts/vivid/vk_soft.gd`（rr / rr_in / fill_v / shadow / face / panel / well / soft / orb）。已换：传承外壳 inherit_ui.gd、传承养成 page_grow.gd、法诀页 fj_page.gd。
  主城 / 备战 / 坊市 / 局内 HUD 等其余晴空漫画界面还是硬边版，等用户点头再铺开。
- **性能（网页单线程）**：圆角渐变一形一次 `draw_polygon(pts, cols)`（`VKSoft.fill_v` 已是这样），别在脚本里三角化再一片片画（`VK.fill_vgrad` 多边形 > 4 点就是逐三角形）——
  法诀页每帧整页重画，第一版这么画在网页上把「眼睛恢复 / 实测数字」两条自检拖超时。软影走 StyleBoxFlat 缓存（按 0.02 一档的 alpha 取样式盒），别每帧 new。
