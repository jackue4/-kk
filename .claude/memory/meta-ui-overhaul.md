---
name: meta-ui-overhaul
description: 2026-11-24 主城界面整套重做：用户嫌旧界面丑 / 老套 / 没动画，定了四个独立入口（英雄 / 备战 / 坊市 / 段位）和备战页的版式；新的视觉调子、文件、接线、自检、生图预算被拦
metadata:
  node_type: memory
  type: project
  originSessionId: d924f9a1-4c64-4839-af58-d048b46cb658
  modified: 2026-11-24T14:03:49.832Z
---

2026-11-24 用户原话（看过英雄选择界面之后）：「现在游戏的整体的ui都不够艺术，没有什么设计感，交互体验也很老套，ui切换的时候也没动画，
你现在做的这个英雄选择界面挺好的，但是通用的ui背景元素很丑，排版布局也不好看，我希望你按照自己的审美，重构现在的ui交互界面，包括交互体验，美术资源」；
「英雄的入口单独领出来，仓库跟备战的入口我觉得可以合并成一个入口（备战），左侧是玩家形象，周围是装备的武器，右侧就是仓库类似图一这样的效果」
（图一 = 左人物 + 装备格、中间物品格子、右边选中物品说明的那种背包版式）；「商店也独立成一个单独的入口，重构这块的交互布局，美术，段位也单独独立一个入口」；
「都要适配手机端的用户体验，发挥你的最大审美表现，重点改造这一期的ui整体系统」。

**Why:** 他否掉的是「一整张宣纸大面板 + 一排页签」那套（[[paper-xianxia-ui]] 里 11-20 定的纸片样式用在大面板上他觉得丑）；认可的是英雄选择界面那种
「虚化场景做底、东西直接浮在上面、会动」的路子。成品他还没看过，下面的调子是我定的，可能还要调。

**How to apply（新调子，以后主城 / 大厅类界面照这个做）：**
- 不铺整张纸面板。底 = 虚化压暗的场景（开界面时小离屏视口拍一张糊开，拍完主视口 `disable_3d`）；要圈一块地方用「墨玉片」（半透明深色圆角片 + 细金线）。
- 金线 = 结构 / 装饰，朱砂 = 主操作 / 选中，青玉 = 好消息，品质色只给物品；题字行楷、正文暖白。纸片只留给英雄选择界面里那几张要读的小纸条。
- 要有动画：进场各块错开滑入、格子一格格冒出来、按下缩一点、选中弹一下、数字滚动、图标飞过去、换页淡出滑走。都在 `scripts/ex/meta_kit.gd` 里有现成的小函数。
- 手机：字 ≥ 21 号，格子 ≥ 98，按钮高 58~66；画面窄于 1500 宽 / 820 高整块缩小不放大。

**做成的东西：**
- `scripts/ex/meta_kit.gd` 样式库（色、墨玉片、按钮、页签、物品格子 `Tile`、货币牌、圆片按钮、段位徽记 `draw_crest`、动画）。
- `scripts/ex/meta_ui.gd` 壳（虚化背景、顶栏、换页 / 进退场、提示条、二次确认、飞图标、音效）；接口照 `ex_lobby_ui.gd`（`closed / _set_tab / _tab / _close`），
  `_set_tab` 认老编号（0 仓库 → 备战页的仓库、1 坊市、2 商人 → 坊市的出售、4 黑市、5 英雄、6 段位）和页名。
- 三张页：`meta_prep.gd`（左 3D 小像 `hero_doll.gd` + 两列装备栏 + 数值条；中 背包 / 仓库切换 + 筛选 + 格子；右 说明 + 操作）、
  `meta_shop.gd`（左分类：兵刃 / 法衣 / 丹药 / 符箓 / 法宝 / 黑市 / 出售；原来的坊市 + 黑市 + 商人并在一起）、`meta_rank.gd`（大徽记 + 进度 + 战绩 + 十四档横路）。
- 主城右上角四个入口（`hud.gd` 末尾的 `_build_dock / _layout_dock / _open_meta`；`_bag_btn` 仍是「备战」那一颗）。
- `level_select.open_abode()` 现在开 `meta_ui.gd`；命令行带 `--old-lobby` 或 `--lobby-test`（老大厅的自检）时仍开 `ex_lobby_ui.gd`（没删）。
  主城的仓库 / 商店建筑（`hub_hall.open_abode(0 / 1)`）没改代码，自然落到备战页的仓库 / 坊市页。
- 英雄选择界面的返回键换成同一颗圆片；其余没动（见 [[hero-select-ui]]）。

**第二轮（2026-11-24 晚，用户看过第一版之后）**，原话：「额度提高了，你可以换了，然后备战的界面，简化一下，现在有太多废话文字了，备战标题可以不要，
穿在身上的...不掉落，这些提示词也不用（商店也是一样），然后备战的界面我不希望能跳到换角色的入口，角色下面不用说明打怪，打人的伤害值，
我希望是一个战力值在这里，玩家穿脱装备这里的数值实时更新，让玩家看的更爽」；紧接着又补：「不只是局外的ui系统，局内的UI系统也都要重构，
玩家血条，拾取卡片等这些所有用到ui的地方」。
- **少写字**是硬要求：三张页的题头（朱印 / 题目 / 那句话）全去掉，顶栏只剩返回和货币；备战 / 坊市里的说明句、空状态提示、操作后的提示条都删了
  （只留报错和「+N 灵石」）；能入境时不写字，不能时才一行红字。以后给这套界面加东西，先想能不能不写字。
- 备战页不再能进英雄选择（人物只能拖着转）。人物脚下是**战力**：`meta_kit.power(装备)` = 一万 × 出手倍率（打怪档）÷（1 − 法衣减伤）+ 法宝回气血 × 4000 + 护体 × 400，
  只给人看、不参与结算；穿脱时数字滚过去、弹一下、变色、旁边冒「+N / -N」；右边说明里也写这件穿上 / 卸下后战力变多少。
  一进来 / 换边 / 做完一件事都自动选中一件，右边不空着（一件都没有才收起来）。
- **局内换皮**：新建 `scripts/ink_style.gd`（「墨玉」样式，接口和 `ui_style.gd` 一一对应，返回 StyleBoxFlat），局内 / 主城的界面脚本把顶上的
  `const UiStyle := preload(ui_style.gd)` 换成它就整身换皮，结构和文字不动（别的会话的自检照旧过：ex_hud_selftest 81 项、`--level-test=desert` 78 项）。
  已换：ex_hud / ex_item_view / player_plate / hud / touch_controls / minimap / boss_hud / hub_hall / level_select / arena_duel / realm_broadcast / hall_pills（+ ex_hud_selftest）。
  换的时候要改的只有两类：把 `PAPER` 当底面画的改成 `SURF`；给纸面压暗的品质墨色 `ExData.q_ink` 改成本色 `q_color`；用到纸片样式专有字段（frame_col / paper_col）的两处改成 border_color / bg_color。
  另加两处小动效：拾取卡片冒出来弹一下（ex_hud `_make_card`）、掉血时血条闪白数字弹一下（player_plate `_hit_flash`）。
  **没换的**：旧版大世界那套（raid_hud / item_view / abode_ui）、老大厅 ex_lobby_ui、渡劫 tribulation、灵田 farm_plots —— 还是纸片；
  它们里头的品质字用的是压暗的墨色，换之前要先改。局内的版式 / 交互没重排（只换了皮 + 两处动效），用户要是还嫌局内不够，下一步是重排版式。
  改前备份在 `_tasks/backup_20261124_inkhud/`。

**字体（2026-11-24 晚第三轮）**，用户原话：「所有的文字太素了，能不能来点风格化的字体，比如毛笔字这种效果」。
- 桌面版：正文字体（按钮 / 标签 / 格子名字 / 说明 / 数字，`ui_style.gd` 的 `kai()`）从普通楷体换成本机的**华文新魏**（魏碑味毛笔楷书，粗、小字认得清），
  找不到依次退到华文行楷 / 华文楷体；题字 `brush()` 仍是华文行楷。`main.gd` 的全局界面字体改成直接用 `UiStyle.kai()`。
  对比别的款：命令行 `--body-font=xinwei|xingkai|shuti|liti|kaiti`（我选新魏是因为行楷小字偏细、数字是斜的；用户还没表态）。
- **网页 / 手机（当晚落地并部署，用户：「可以下载，做完后部署网页端」）**：随包带开源的 **Ma Shan Zheng**（马善政毛笔楷书，SIL OFL 1.1）裁剪版
  `assets/fonts/MaShanZheng-Regular.subset.ttf`（1435 字、1.08 MB，只有汉字和全角标点）。`ui_style.gd` 的 `BRUSH_WEB_FILE`：非 Windows 上
  `kai()` / `brush()` 都先用它，缺的落到原来的 Noto / 补字字体 —— **数字、字母故意不进这款**（手写体 1 像 l、7 像 1，价钱 / 战力要一眼认清）；
  它是 GB2312 字库，「箓」「〇」这类没有，显示成黑体。对照：`--body-font=plain`。
  改了界面文字、导出前：`python -I _tasks/ui_kit/font_brush_subset.py --write` 再 `--import`（不跑不会缺字，新字只是黑体）。
  原字体放在 `_tasks/ui_fonts/donor_mashanzheng/`（那个目录有 .gdignore，不进包）；许可写在 `assets/fonts/OFL-NOTICE.txt`。
  先看效果不落盘：两份小样自检的 `--brush-font=<字体绝对路径>`。
- 真浏览器里点界面：`_tasks/web_probe/web_click_probe.py`（无头 Edge，可带 `mobile` = 844×390 触屏模拟；步骤表里 `vclick` 用游戏画布坐标、`R` 从右边量），
  走查步骤 `steps_meta_walk.json`（主城 → 英雄 → 划一下 → 备战 → 坊市 → 段位）。开始标记用 `[warm] hall`：开头一分多钟在预热，这期间截图请求要等二十多秒才回。

**美术**：`assets/ui/meta_*.png`（白 + 透明度，游戏里染色）。第二轮用户提高预算后换成了生图的水墨图腾（gpt-image-2，五张原图在 `_tasks/ui_meta/raw/`，
提示词记在 `_tasks/ui_meta/make_meta_art.py` 的 PROMPTS 里，加工也在那个脚本：按亮度转透明度、按格裁切）：四个入口图标、六个空装备栏的淡影（meta_slot_*）、
六枚段位徽记（meta_crest_0..5，`draw_crest` 里染成档位色）、云纹角花、祥云、莲花分隔线、星盘；顶栏那道长线 meta_rule 和返回尖角还是程序画的。
第一版是全套程序画的矢量线稿（脚本加 `--vector` 还能出）。
本来要用生图服务出水墨图腾，五张全被拒：`PROVIDER_QUOTA_EXCEEDED … Budget has been exceeded! Key=team-Magnolia项目团队 … Current cost: 112.39, Max budget: 100.0`
（这是团队预算，不是 [[image-gen-mcp]] 里那个每日 GPU 额度）。用户提高预算后可以出同名文件原位替换；提示词我没存，要重写。
物品图标还是按类别共用（七种兵刃一张剑图），所以格子里留了名字。

**自检**：`_tasks/ui_kit/meta_ui_test.gd`（小样，必须带 `--meta-ui-test`，可加 `--touch --lite --web-fonts`，约 40 项操作 + 22 张图 `_shots/preview/metaui*_*.jpg`）、
`_tasks/ui_kit/meta_game_test.gd`（真游戏：四个入口 + 两座建筑，必须带 `--qa-metaui`；`--old-lobby` 验回退）。隐藏窗口里第一下鼠标点击偶尔被真鼠标打断，自检里会重点。
字体：新题字要跑 `font_title_patch.py --patch`（FILES 里已加上 ex_data 和 meta_*），正文缺字跑 `font_check.py --patch`，再 `--import`。

**没做**：局内只换了皮（ink_style）、版式没重排（问过用户要不要重排，没答复）；入境页（level_select 的卡片页）没动；真机没测；源码没提交。已上线（见上面字体一节）。主城提示里「右上角洞府里备战、换英雄」的旧措辞，重构会话当晚已改成指向「英雄」「备战」入口（gh-pages `3e88abc`）。
重构的修复代理（F_ui）同时在改 `hud.gd` / `level_select.gd` / `ex_lobby_ui.gd`，我都是锚点式小补丁，改前备份在 `_tasks/backup_20261124_heroui/`。

相关：[[extraction-pvp-pivot]] [[mobile-first-block-style]] [[concurrent-writers-check]] [[hub-hall]]
