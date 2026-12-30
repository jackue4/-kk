---
name: inherit-forge
description: 在修仙游戏（magnolia_games 仓库 `xiuxian-RPG/游戏源码`，Godot 4.7）里做一枚新的可玩「上古传承」（Blox Fruits 式果实技能：吃下去 15 秒四招换成传承招式、按槽觉醒、觉醒 R 终结）的完整流水线 —— 选名录、写设计、脚手架生成骨架、做招式和特效、走查验收、交付。用户说「做一个传承 / 新传承 / 果实技能 / 水果传承 / 批量生成传承 / 把某某传承做成可玩 / 照化龙 / 佛掌再做几个」时一定要用；改已有传承（化龙、金刚佛掌）的招式、或给传承补特效 / 走查时也用它查约定。
---

# 上古传承锻造（inherit-forge）

一枚「上古传承」= 名录 `scripts/inherit/inherit_defs.gd` 的 ROSTER 里一条（49 枚，含帝阶雷神宙斯 `APEX_TIER 5`、不进启灵池；id / 名字 / 品阶 / 类型 / 图标都已定好）+ 一套招式。
框架（吃 / 计时 / 熟练门控 / 按槽觉醒 / 虚弱冷却 / 存档 / 界面 / 联机状态位）已经通用，**新做一枚只是写它自己的五个脚本 + 资源**。
已做好的标杆：化龙（`scripts/heroes/def|kit|poses_dragon.gd`，神阶 · 兽）、金刚佛掌（`scripts/inherit/fozhang/`，天阶 · 武）、雷神宙斯（`scripts/inherit/leishen_zeus/`，帝阶）；截至 2026-12-09 `scripts/inherit/` 下已有 28 枚可玩（熔岩崩拳、飞瀑凝霜等），开工前挑同品阶 / 同类型的一枚对照。全项目文档见 `docs/04_技能设计规范.md`。

> **视觉美术表现是重点打磨项**（用户 2026-12-02 原话：「给现在跟后续要做的传承……要注意视觉美术表现，重点打磨！」）。
> 走查 PASS 只是及格线：画面花的时间不少于机制；常驻外形、每个大招的压迫六段、独有 3C 时刻（滑翔 / 冲浪 / 荡丝 / 隐身……）的画面都要逐帧拼图、
> 和化龙 / 苍鸿 / 佛掌同一时刻并排比，白格子地 + 沙地 / 草地各拍一次、两种渲染器都看；交付报告里逐招写打磨了什么、附 3~5 张最好的帧。细则见 `references/quality-bar.md`。

## 特效统一风格：动漫渲染风，先复用

用户 2026-12-02：「游戏特效尽量统一风格，用动漫渲染风去做，多复用以前的效果，例如场景波动等效果」。所有传承的特效看起来要像同一部番里的招式。

**动漫渲染风长什么样**（照化龙 / 苍鸿刀光的路子）：
- **色块分阶、硬边**：每样东西 2~3 个色阶（亮芯 / 本色 / 暗部），阶与阶之间是硬边，不是写实的柔和渐变、不是一团高斯光晕。
- **墨线勾边**：形体外缘一道深色描边（`dragon_half_outline` / `blade_wave` 的 `ink` / `HeroFx.outline_mat` / `block_outline`），白地、沙地上都靠它读形。
- **造型语言**：新月弧、针芒、速度线、断续气浪弧、冲击帧、拉长的残影（smear），而不是写实烟雾、写实火焰粒子、PBR 金属反光。
- **颜色**：高饱和的本色 + 白芯 + 墨色暗部；觉醒换整套色相。不用灰扑扑的半透明，也不用纯加色发光糊成一片。

**先复用，后新写**：下面这些都已经在预热里、手机档调过，招式的画面先从这里拼（参数和用法见 `_tasks/vfx/传承特效手册.md` 第四节）：
- 空间波动（项目招牌）：`CgFx.ring_warp`（立着 = 破空，躺着 = 震地）· `QiFx.wave`（以人为中心收气 / 荡开）· `Vfx.space_ring`（朝镜头的命中圈）· `Vfx.space_crack`（大招落点的黑缝）· `Vfx.warp_pos / warp_k`（零点几秒的屏幕扭曲）· `cam.impact`（局部空间破碎）。
- 刀光 / 气浪：`CgFx.slash` · `cg_wave.gd` 飞行刀光 · `CgFx.tear` / `air_split` · `CgFx.needles` · `CgFx.cut` · `Vfx.place_streak` 拖尾 · `Vfx.shockwave`。
- 场景破坏：`kit.blast` / `kit.trench` · `HeroFx.block_ring` · `Vfx.dust / debris / crater / ground_break`。
- 常驻外形：`dragon_half` + `dragon_half_outline` 换配色（不用新写着色器）。
- 镜头：`fov_punch / add_trauma / kick_rush / impact`；觉醒终结用 `AwakenCine` 分镜 + `manga_frame` 冲击帧。
**例外**：用户给了参考图时照图做，不拿上面的规矩去改造参考图（雷神宙斯就是照参考图走电影感白炽雷光、不走动漫硬边）。
其它近期规矩：冲刺 / 追击要问 `CameraRig.fly_worth()` 才给飞扑运镜（目标远或大幅爬高时）；拟声字一律 `ComicSfx.pop`（场景里的 3D 公告板，不上屏幕层）；网页兼容渲染器里常驻光效别靠 `instance uniform`（会串位不画），用材质参数。
只有现成的都表达不了时才写新着色器，而且新的也要守上面的动漫风（色阶硬边 + 墨线），进 `warm_nodes()`。交付报告里列出「复用了哪些现成效果、新写了哪些、为什么非新写不可」。

## 约定：一枚传承一个文件夹，不碰共用文件

```
scripts/inherit/<id>/def_<id>.gd     技能表 DEF（名字 / 冷却 / 招式表 moves / 技能说明 skills / 触屏字 / 配色）
scripts/inherit/<id>/kit_<id>.gd     技能脚本，extends kit_inherit.gd：出招、判定、画面、联机画面、预热
scripts/inherit/<id>/poses_<id>.gd   姿势包（DEF 关键姿势 / SEQ 时间轴），名字一律 <前缀>_ 打头
scripts/inherit/<id>/look_<id>.gd    外形接口（常驻外形 attach_half / detach_half / set_half_aw / set_form）
scripts/inherit/<id>/walk_<id>.gd    走查（TAGS + run(tsb_show)），tsb_show 按标签自动调
scripts/inherit/<id>/*.gd            其余画面件随便加（fz_palm.gd 那样）
assets/inherit/<id>/                 模型 / 贴图 / 音效
_tasks/inherit/<id>/DESIGN.md        设计文档（先写这个）
```

`scripts/inherit/inherit_registry.gd` 按这个约定自动登记：名录里 `def` 留空 + 文件夹在 = 能装配；姿势包进 `combat_poses._all_packs()`；
联机画面号段 = `inherit_defs.fx_range(id)`（1000 + 30 × 名录下标，名录定死不会撞）进 `hero_fx._all_kits()`；走查标签进 `tsb_show`；
题字补字（`_tasks/ui_kit/font_title_patch.py`）自动扫 `scripts/inherit/*/def_*.gd` 和 `kit_*.gd`。
所以 **别为了新传承去改 inherit_defs / combat_poses / hero_fx / tsb_show / air_melee / remote_player**。真缺通用接口时，先在 DESIGN.md 写清楚为什么，改的时候只加不改、对化龙 / 佛掌跑回归（见「验收」）。

## 流程

### 1. 选哪枚、定位

`python -I .claude/skills/inherit-forge/scripts/new_inherit.py --list` 列名录：哪些空着、品阶、类型、号段。
用户没点名时推荐两三枚让他挑（品阶 / 类型和已有的拉开，图标在 `assets/inherit/icons/<id>.png`，看图定玩法）。

### 2. 写设计（先给用户过目再动代码）

`new_inherit.py <id>` 会生成 `_tasks/inherit/<id>/DESIGN.md` 模板，按节填：对标的 Blox 果实、一句话定位、三档颜色 + 常驻外形、
四招表（**每招写 PvP 怎么破**：闪现躲 / 打空惩罚 / 被抓破架；**招式之间怎么串**，像佛掌的「佛印」）、觉醒四招、画面方案、联机 kind 表、走查断言。
用户的硬要求（历次原话，详见 `references/quality-bar.md`）：考虑实际 PvP 和招式串联；资源去 `H:\游戏资源\miniw_assets` 找（`碧蓝游戏特效` 是别家解包，不用）；
「一定要有视觉盛宴」；平时看得出开了传承。批量做时可以一次交一批设计给用户挑、改，再分头实现。

### 3. 生成骨架

```
python -I .claude/skills/inherit-forge/scripts/new_inherit.py <id>
"D:/ugc-ai/tools/godot/Godot_v4.7.2-stable_win64_console.exe" --headless --path . --import      # 给新脚本登记 .uid（偶尔退出时段错误，重跑）
```

骨架立刻可玩：四招 = 前方 / 身周一圈判定 + 冲击波，觉醒 R 是终结（放完 `finish_all()`），走查 6 个标签全 PASS。
之后一招一招把占位换成设计里的招。前缀（如 `xb3_`）、号段、kit 节点名脚本会打印出来，也写在生成文件的头注释里。

### 4. 做招式

框架接口、DEF 每个字段、kit 回调、联机画面、状态位、数值单位见 **`references/framework.md`**（动手前读）。要点：
- 招式表里的招基本都是 `"show": true`：没有拳脚判定，出手那一刻（`_layer_fx` 的 phase `"hit"`）由 kit 自己 `hit_area` / `hit_line` / `_hit_one` 算，伤害用 `units(单位)`；熟练倍率框架会乘，别自己乘。
- 本机画面和联机画面共用一个 static 函数：本机放完 `HeroFx.send(player, FX_x, pos, dir, roll)`，`remote_fx` 里 match 同一个 kind 调同一个函数。
- 延时回调（tween / timer / await）里一律先 `is_instance_valid`，并认 `_gen`（结束后过期的不再判伤害）—— **网页发布版碰已释放对象会整页崩**（`table index is out of bounds`）。
- 每个新着色器 / 新材质都在 `warm_nodes()` 里摆一份，不然手机网页第一次放卡一两秒。
- 常量表达式里不能调方法（`Color.darkened()` 之类）：DEF 是 const，脚本检查查不出来、跑起来才炸。
- 写画面前读 `_tasks/vfx/传承特效手册.md`（化龙 / 苍鸿做得好的手法、佛掌被打回的坑），对照 `references/quality-bar.md` 的清单。
- **变身后的独有 3C**（用户点名要「变身之后能拿到一些独有的 3C 体验」）：用 `references/framework.md` 第十一节的可选接口做，不改共用文件 ——
  `drive_move`（接管移动：滑翔 / 冲浪 / 重力 / 钟摆 / 站桩 / 回放）· `jump_press` · `blink_press`（瞬移 / 拔根）· `cam_req`（软镜头：距离 / 高度 / 侧倾 / 俯视 / 慢跟 / 双人取景 / 跟随别的节点，平滑不切）·
  `btn_text` / `btn_act`（触屏攻 / 御 / 闪 / 飞换字换动作）· 状态位第 18 位隐身。每一枚的 3C 和别的不重样（凡阶那批的分配见 `_tasks/inherit/batch_fan/PLAN.md`），走查里加 `<前缀>_3c` 标签量化它。

### 5. 验收

```
python -I _tasks/trailer/run_hidden.py . _shots/<tag> --resolution 1280x720 -- --tsb-show=yujian --tsb-only=<前缀>_e,<前缀>_z,<前缀>_q,<前缀>_r,<前缀>_aw,<前缀>_end --touch
```
看 `_shots/<tag>_out.txt` 的 `[tsb]` 行（全 PASS）和 `_shots/<tag>_err.txt`（0 个 `SCRIPT ERROR`）。连拍在 `_shots/preview/tsb_yujian_<前缀>_*.jpg`（只看 preview 里的 jpg）。
- 招式改了就把 walk 里对应的断言改成新的量（伤害单位、射程、冷却、串联效果、联机画面），**加断言，别删**。
- 每招拼逐帧总览，和化龙 / 佛掌同类招并排看；往远处飞的招在空地上单独拍一次飞行段。
- 动过任何共用文件时，回归：`--tsb-only=fruit,fe,fz,fq,fr,fawk,far,fz_e,fz_z,fz_r`（化龙 + 佛掌，0 FAIL）。
- 数值别超过同品阶标杆（`references/framework.md` 的数值表）。
- **每一枚都要实测 PvP**（用户 2026-12-02：「做了所有的传承，都要实测 pvp 的表现」）：木桩走查不算数。用两个实例真联机对打（一边用传承、一边是真人号 / AI 陪练），
  量：每招打中对面真人后对面那边真的掉了多少血、硬直 / 击飞 / 控制在对面那边生效没、远端看到的画面（`remote_fx` / 状态位 / 外形）对不对、
  每招写在 DESIGN 里的「怎么破」真的破得了（闪现躲开 / 走位拉开 / 打空有惩罚，主角没有防御键）、连段有没有无限控（PvP 规则：连段上限、起身保护，memory pvp-fight-rules）、
  隐身 / 换攻击方式 / 3C 这些状态在对面那边看起来对不对。双开测试用隔离端口、别抢鼠标（memory lan-presence）。
  **工具**：剧本写进 `_tasks/inherit/<id>/pvp_spec.gd`（范例：引魂铃 / 朱砂霹雳弹的），然后
  ```
  python -I _tasks/inherit/pvp/run_inh_pvp.py <id> [--only=e,z] [--shots]
  ```
  两个隐藏窗口真联机（a 用传承、b 是真人号：站 / 护体 / 闪现 / 横移 / 高飞 / 还手），量在 b 那一边；要两边 RESULT 全 PASS、0 SCRIPT ERROR，数字抄进 DESIGN。
  用法、剧本字段、实测得出的规矩（**写「闪现躲」的招从出手到判定至少 0.4 秒**：判定按 a 那一端落后 0.1~0.2 秒的木偶算）见 `references/framework.md` 第十三节。
- **换攻击方式（M1）**：只给真的适合的几枚（远程化 / 换兵器 / 按住类），接口 `m1_chain` / `m1_press` / `m1_release`，见 `references/framework.md` 第十二节；
  换了的要在走查里加 `<前缀>_m1` 标签、在 PvP 剧本里加一步看 `pose`（对面木偶放的是不是新 M1 的姿势）。

### 6. 交付

- 开游戏窗口给用户试（测试存档，不碰正式档）：`Start-Process <godot GUI exe> -ArgumentList '--path','.','--','--inherit-grant=<id>:30:4:99'`（满级满觉醒 99 份，装配成本命）。
- 报告：做了哪几招、每招 PvP 怎么破、走查结果、截图里能看的几张、还没做的。
- **部署 / 提交 / 推送**：都要负责人明确授权才做（见 `docs/07_构建部署与性能.md`、`docs/08_协作约定.md`）。批量并行时各会话**不要自己推** gh-pages，做完通知负责部署的会话（叠包只换自己文件夹的 .gdc + 资源）。
- 把用户对这一枚的定调写进 `_tasks/inherit/<id>/DESIGN.md`（同事的 agent 看不到你的 memory），踩到的通用坑补进 `references/quality-bar.md`。

## 批量做

一枚一个会话（或一个子代理），各自只写自己的文件夹，所以能并行：
1. 先在一个会话里把这一批的 DESIGN.md 都写好、给用户挑 / 改（设计是最容易被打回的一步，别并行做完再一起被否）。
2. 每枚开一个会话，brief 里给：名录 id、它的 DESIGN.md 路径、「按 .claude/skills/inherit-forge 做，只写 scripts/inherit/<id>/ 和 assets/inherit/<id>/，不推 gh-pages、不提交」。
3. 跑走查用隐藏窗口；同时跑的会话多了机器会慢（计时类断言会抖、显卡可能被重置），抖的那条复跑一遍再判。
4. 全部回来后由一个会话统一：补字三步 + `--import` + 整包导出 + 网页探针（每枚的走查标签在网页正式包里跑一遍）。推 gh-pages 是原修仙仓库的流程，magnolia_games 不部署 gh-pages（07 §5）；网页出包只走 `../网页出包/export_web.py`（出包后再跑同目录 `patch_e06_blit.py`，性能开发规范 §3.11 第 21 条），要发包先问负责人。

## 参考

- `references/framework.md` —— DEF 字段、kit_inherit 回调、联机画面 / 状态位、外形接口、数值表、存档开关。动手写代码前读。
- `references/quality-bar.md` —— 用户历次打回 / 认可的原话和验收清单。写设计和做画面时读。
- `scripts/new_inherit.py` —— 脚手架（`--list` / `<id>` / `--force` / `--dry`）。
- 项目里的：`_tasks/inherit/DESIGN.md`（框架设计）、`_tasks/inherit/fozhang/DESIGN.md`（一枚完整设计的样子）、`_tasks/vfx/传承特效手册.md`、`scripts/inherit/fozhang/fz_walk.gd`（写得最全的走查）。
