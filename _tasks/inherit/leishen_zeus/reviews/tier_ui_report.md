# 帝阶（第 6 档）界面 / 卡面 / 自检 / 字体补全 —— 接手报告

帝阶这条线已补完并全套回归通过：凡 → 神五档的卡面逐像素没变，名录多了雷神宙斯后各传承界面不崩、显示正确。上一个代理留下的半成品我逐项核对过，大部分可用，我补了 4 处、修了 1 条自检，其余只做验证。没提交、没推送、没部署、没开游戏窗口。

## 一、接手时的现状

- 第 4 节第 4~13 项的代码上一个代理基本写完了，中断在 11:39 前后。
- 它没做完的是：改完之后的整套回归、手机档 / 兼容渲染器的帝阶截图、最后几处改动（11:32~11:39）之后的老五阶逐像素对照。
- 基线它已经留好：HEAD 快照在 scratchpad 的 `base_head`，基线日志在 `_tasks/inherit/leishen_zeus/tier_ui/logs/base_*` 和 `tier_ui/base_sim_out.txt`。

## 二、这一轮我改的

1. **`shaders/inherit_card.gdshader`**：加了帝阶卡背分支（`tier > 4.5 && back_tint.a > 0`）。原来融合 / 合成揭晓时翻出来的是一张炭黑的卡（灰度卡背 × 近白的本阶色）。现在是白金底、金线、米白云纹，和图鉴古卷里帝阶卡背一个配色；箔光和辉光各只留一点。另把「神阶：卡缘的金辉」那行注释挪回神阶分支上面。
2. **`scripts/inherit/page_forge.gd` `_pick_defaults`**：融合台默认停哪一阶改回老行为。上一个代理留下的写法会让手里有闲神阶的玩家一开融合页就默认停在神阶（神 ×3 → 帝）。现在照旧只在凡 → 天里挑；这四阶都没有闲份数、神阶有，才停神阶。神 → 帝要自己点神阶片，或从帝阶传承的「去融合」进（`fuse:4`）。
3. **`scripts/inherit/glyph_table.gd`**：名字那 8 档补了「宙斯王霆」，写品阶的 7 档补了「帝」。这是脚本追加，不是整张重做（原因见第五节）。
4. **`_tasks/codex3d/book_test.gd`**：`apex` 档「说明里写神阶融合」那条断言改成只在桌面档查。触屏档各阶的笺里本来就不写这一行，上一个代理写的断言在手机档必挂。
5. **字体**：三步补字重跑了一遍再 `--import`。别的代理这期间新写了字，补字字体 317 → 321 字，毛笔 subset 1563 → 1568 字。
6. **新增工具**（都在 `_tasks/inherit/leishen_zeus/tier_ui/`）：
   - `load_check.gd`：headless 逐个 load 这条线的 27 个脚本。
   - `run_tail.sh`：古卷、立体卡、逐像素对照、闪烁帧一把跑。
   - `sheet.py`：连拍拼总览。

## 三、上一个代理做的（已核对，保留）

| 文件 | 内容 |
|---|---|
| `codex_page_art.gd` | 六张表各加第 6 项；帝印是白金底墨字 + 棱彩细线；目录进度、书签边线、页眉栏线用棱彩；`_draw_tabs` 按 `TIERS.size()` |
| `codex_book.gd` | 帝卷按大卡排，空的那页写「卷终」；目录六行收行距；书签视口 / 面片 / 间距改成 6 条；`BACK_PAL` / `BACK_FOIL` / `FACE_HOLO` 第 6 项；入册墨晕用霜青 |
| `page_codex3d.gd` / `page_codex.gd` | 书签点击区 6 条；帝阶来源文案「神阶传承 ×3 融合可得，或花帝阶碎片 ×80 合成」；「去启灵」换成「去融合」并开在融合台神阶档 |
| `page_grow.gd` / `page_forge.gd` | `clampi(…, 0, 4)` 全换；`fuse:<阶>` 入参；文案改成按 `tier_name` 取 |
| `inherit_ui.gd` | 顶栏帝阶碎片格数量为 0 时隐藏、有了才露出；`no_draw` / `fuse_src` / `shard_src` / `get_hint` / `apex_chip` 几个静态函数 |
| `inherit_card.gdshader` | 帝阶：白金卡身、深空画窗、框里慢漂的棱彩细线、卡缘一线棱彩、墨青章底、棱彩觉醒珠；没有金粉、扫光、绕框光点 |
| `card3d.gd` 及三个 card3d 着色器 | `LOOK` 第 6 套；珠光流光、卡缘棱彩、章和珠的帝阶配色 |
| `dissolve_fx.gd` / `reveal_fx.gd` | `PAL` / `TIER_SPEED` / `FLIP_DUR` 第 6 项；揭晓的霜白 + 冰青 / 绯爆光（不用金） |
| 工具 | `roster.json` 第 49 条；`sim.gd` / `ui_test.gd` / `check_assets.gd` 里写死的 48 / 5 和新断言；`font_title_patch.py` 跳过已删脚本；`shard_5.png`、浮雕图 |

`inherit_defs.gd` 里的帝阶数值我没动。

## 四、验证

渲染测试都经 `gpu_run.py` 排队；日志在 `tier_ui/logs/`。

- **编译**：`load_check.gd` 27 个脚本 bad=0；`_tasks/tsb/check_load.gd` bad=0。
- **数据 / 经济**：`sim.gd` 223 PASS、bad=7。基线是 217 PASS、bad=7，7 条失败逐条相同，都是改动前就有的。新断言全过：10 万抽不出帝阶；神 ×3 融合只出雷神宙斯；帝阶不能再融合。
- **资源**：`check_assets.gd` 图标 49 / 49 带 mipmap，FAIL 1（`meta_icon_inherit.png`），基线同样这 1 条。
- **界面回归**（`run_ui.sh new desk|mob`，13 档）：
  - 桌面 12 档全过（各 0~25 项），与基线逐档一致。
  - 手机档（1600×720、兼容渲染器、触屏、随包字体）同样 12 档全过。
  - `hub` 两档都有 1 项不通过（主城右上角按钮位置），基线同样不过，和帝阶无关。
- **帝阶专项**，桌面 + 手机档全过：`apexcards` 2、`apexgrow` 7、`apexcodex` 3、`fuseapex` 8、`decompapex` 8、`synthapex` 5。
- **古卷**：`--codex-test=all` 桌面和手机档各 54 项通过，和基线只差有意改的两条（10 个对开 / 49 枚卡位）；`apex` 档桌面 6 项、手机 5 项全过。
- **老五阶逐像素对照**（`card_cmp.gd`，HEAD 快照对工作区，在我最后的着色器改动之后重跑）：2D 卡三组 + 立体卡四组，桌面最大差 0；兼容渲染器 2D 最大差 0，立体卡最大差 1/255（平均 0.0001，接手前那轮也是这个数）。
- **闪烁**（`lab.gd --flick` + `flick_check.py`，300px）：
  - 超 24 的像素：宙斯 0.67%，化龙 1.27%，帝阶更低。
  - 超 48 的像素：宙斯 0.37%，化龙 0.12%，帝阶更高。热力图上全在白灵丹对深色画窗的轮廓边，是视差运动，卡框和流光上没有。
  - 120px 同一规律：超 24 是 2.30% 对 3.20%，超 48 是 1.02% 对 0.25%。
- **脚手架**：`new_inherit.py --list` 49 行，`leishen_zeus 帝阶 号段 2440~2469`。
- **字体**：`雷神宙斯帝` 在毛笔 subset 里全有；正文缺的进了补字字体。唯一仍显示方块的是 `✗`（`shenshi_selftest.gd`，老问题）。

能看的图（`_shots/preview/`，`t6` = 桌面，`t6m` = 手机档）：

- 六阶 2D 卡对照：`inh_ui_apexcards_t6_1.jpg`、`inh_ui_apexcards_t6m_1.jpg`
- 立体卡（神 / 帝并排）：`card3d_labt6pair_1.jpg`、`card3d_labt6pair_3.jpg`（倾斜）、`card3d_labt6pairgl_1.jpg`（兼容渲染器）
- 古卷：`codex3d_apex_t6_1.jpg`（帝卷）、`_2`（目录六行 + 六条书签）、`_6`（把玩正面）、`_10`（帝阶卡背）；手机档 `codex3d_apex_t6m_2.jpg`、`_3`
- 养成：`inh_ui_apexgrow_t6_1.jpg`、`inh_ui_apexgrow_t6m_1.jpg`（顶栏第 6 格）
- 融合神 ×3 → 帝：`inh_ui_fuseapex_t6m_3.jpg`（融合台）、`inh_ui_fuseapex_t6_50.jpg`（新卡背）、`_62`（揭晓）、总览 `t6_sheet_fuseapex.jpg`（上一个代理 11:36 拼的，卡背还是改之前的炭黑）
- 分解消融：`t6_sheet_decompapex.jpg`
- 炼化页六片品阶：`inh_ui_forge_t6_1.jpg`
- 闪烁热力图：`t6_flick_zeus_300.jpg`、`t6_flick_hualong_300.jpg`

## 五、没做完 / 要负责人知道的

1. **图标还是占位图**。换正式图后要重跑 `python -I _tasks/inherit/make_hd_icons.py`、`python -I _tasks/card3d/make_relief.py leishen_zeus`，再 `--import`。
2. **字体要在宙斯本体定稿后再补一遍**。def / kit 的招式名还在变（现在是「壹式 / 二式…」占位），三步补字 + `--import` 到时重跑。
3. **`glyph_table.gd` 没整张重做**。拿 11-27 的老倒出文件重跑 `make_glyph_table.py` 会让 (34, 5) 那档丢 40 多个字，说明库里那张表不是这版脚本生成的。我恢复了原表，只用脚本追加帝阶的字。要整张重做得先重跑 `ui_test` 的 `glyphs` 档。
4. **`unlocks.gd` 没加 `tier5`**：帝阶和神阶同一个开放门槛（Lv13）。要另设再说。
5. **触屏档图鉴里没得到的帝阶，笺里不写来源说明**，只有「去融合」和「合成 0/80」两颗钮。这是各阶的既有行为，我没改。
6. **别人的文件正在报错**：`scripts/inherit/leishen_zeus/` 下的 `kit_leishen_zeus.gd`、`look_leishen_zeus.gd`、`lz_spear.gd` 在我跑 `hub` 档时有 47~169 条解析错误，看着是改到一半。主城预热会 load 它们，所以 `hub` 档 err 里全是这些；我没碰。

## 六、踩到的坑

- `lab.gd` 的 `--tag` 是直接拼在文件名后面的，要自己带下划线，否则出来是 `card3d_labt6pair_1.jpg` 这种名字。
- 显卡锁不是先来先得：两个后台批次会交替抢到，结果不受影响，但日志时间是穿插的。
- `inherit_card.gdshader` 和 `check_assets.gd` 在工作区是 CRLF（库里是 LF），用脚本改时要按原换行写回。
- Git Bash 的 heredoc 喂给 python 时 `\\` 会被吃成 `\`，正则别写在 heredoc 里。
- 控制台是 GBK，三个字体工具的中文输出直接看是乱码，要读它们写到 `_shots/font_*.txt` 的 UTF-8 结果。