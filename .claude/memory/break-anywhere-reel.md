---
name: break-anywhere-reel
description: 2026-12-03 渡劫突破改版：第一次瓶颈送筑基丹、底部「渡劫突破」按钮 + 材料行、任何地方就地起劫、打坐 + 灵气旋涡演出、定阶转轮（CS 开箱式）和越级突破；文件、我定的取舍、自检、坑
metadata:
  node_type: memory
  type: project
  originSessionId: 43e478f1-ebcf-4df4-8a37-275a5622b1cf
  modified: 2026-12-03T07:13:54.567Z
---

**2026-12-03 用户原话**（他在手机上玩「都不知道如何突破」）：「第一次直接送，然后渡劫呢，不需要去修仙阵，任何地方都可以突破，当可以突破的时候，
底部的一键吃丹，改为渡劫突破，上限显示需要的材料，材料如果都足够，点击后进入突破渡劫流程」；
演出照他给的参考视频（`C:\Users\chenyahan\Downloads\20261123-192531.mp4`：人悬空打坐，青白灵气带子绕着人一波波转，爆开后四个金色毛笔字飞出来）：
「玩家飞到半空中打坐，镜头正对着突破的玩家，周围有灵气波动，随着突破等级越高，这个特效越强，然后天劫落下，（注意美术表现）走正常的玩法流程，
突破成功后，游戏场景虚化，屏幕出现一个抽奖动画（类似 cs 的开箱，要有吊人胃口的抽卡效果，模拟那种要越级突破，但是又没抽到的效果……）
上下快速转动所有的等级，然后停留在玩家突破的新等级（用富文本表现），……有非常小的概率越级突破 1 级，出现越级突破的时候，要有很强的动画交互表现」。

**文件**
- `scripts/tribulation.gd`：开场 4.4 秒（升空打坐 → 镜头绕到正面 → 三拍聚气 → 劫云）→ 原来的挡雷玩法 → 成功：四个金字 → `_start_reel()` → 落地。
  `leap`（越级）在 `_finish` 里掷，`demo_leap` / 命令行 `--force-leap` 强制；`dim_k` = 自己压暗画面上半的力度（大世界给 0.3）。
  `finished` 信号在转轮开始淡出时才发（升阶的 3D 特效要等虚化底图让开才看得见）。
- `scripts/qi_vortex.gd`：身周的空间波动（**12-03 晚用户：「我不要那种漫画风的彩带特效，我只需要有空间波动的视觉效果即可」**→ 旋臂面片和 qi_vortex.gdshader 全删）。
  现在只有常驻几层 space_wave 片（脚下 / 腰上 / 头顶 / 外圈，按档位加层加强）+ 自己一口口「吸」的波前 + pulse()。`tier` / `power` / `tick(dt)` 由外面喂。
  起劫的 takeoff_burst、成功 / 越级的天环 + Vfx.breakthrough、升阶的 `Vfx.realm_ascend`（原来的细环 / 射线 / 彩丝 / 各境界专属金丹剑轮等）都换成了
  空间波动：`QiFx.swell`（桌面鼓气罩 + 波动；手机档气罩是乳白膜、镜头在里面等于整屏白一下，只放波动）+ `Vfx.warp_k`。劫云 / 天雷 / 法相是渡劫玩法本身，没动。
- `scripts/break_reel.gd`：定阶转轮（CanvasLayer 31），信号 `landed / closing / done`。
- `scripts/hall_pills.gd`：底部条。瓶颈时主按钮「渡劫突破」，上面一行「渡劫所需」（破境丹 有 / 1、灵石 有 / 要）；旁边留一颗小的「服丹 ×N」。
- `scripts/hub_hall.gd`：`start_break_here()`（返回 "" 或起不了的原因）；`Prog.gift_first_key()` 在 progression.gd。
- 自检 `scripts/break_selftest.gd`：`-- --hub-shot --break-test [--break-quick] [--touch]`，打印 `[brk]`，截图 `_shots/preview/brk_*.jpg`；
  大世界回归 `-- --raid-shot --raid-trib`。

**我定的取舍（用户还没表态，他说了再改）**
- 「越级 1 级」= 多升一层（筑基一层 → 筑基二层），`LEAP_P = 3%`，大乘不越级。
- 送的筑基丹放洞府仓库；筑基丹（只这一种）在仓库里大世界也算数（`raid_manager._find_key`）。
- 转轮可以点屏幕跳过快转；老大厅（试剑台）那套没动。

**坑**
- 旋涡第一版高档位（化神 / 大乘）是一片发灰发白的橄榄绿糊满屏：雷色往青玉里 RGB 混会发灰；`fill` 乘进场强会让白芯跟着涨。
  现在主体永远青玉色、雷色单独给外圈 / 气碗 / 灵气柱（提到高饱和），`fill` 只放低起显门槛、白芯门槛不动；正面机位 `_front_r()` 要退到最大那张盘外面。
- 蒙皮主角 `set_glow` 会染成一片白 → 用 `set_outline`；升层那一下的整身发光会被 process_mode = DISABLED 定格，起劫时先 `set_glow(0)`。
- 主角停掉时蒙皮骨骼要手动 `hero.skin._body_tick(dt)`。
- 网页字体缺「赐」，文案写成「天道降下」；新文案先跑 font_check / font_title_patch / font_brush_subset 三个核对（不带 --patch）看缺不缺，能换字就别动字体包。

**部署**：`gh-pages 3277c44`（底 17fd789，叠包 17 项），记录 `_tasks/deploy_records/gh-pages_3277c44_from_17fd789.txt`。
线上 hub_hall = HEAD + 只这次的块（万仙斗法场会话的两处 brawl_gate 没带；它叠包时要以这次的上线版为底，记录里写了）。源码没提交。见 [[web-mobile-deploy]]、[[brawl-level]]。
