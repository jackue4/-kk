# 金刚佛掌 · 工作者 B：觉醒终结「如来神掌」

## 资源
- 源：`H:\游戏资源\miniw_assets\01_主角动画皮肤\红火金刚_140405\红火金刚_第三人称主体_PREFAB_body.glb`（18,168,864 字节，153 段动画）。资源库原件没动。
- 挑动画：先用 strip_glb 精简出 54 段候选（`_tasks/inherit/fozhang/preview/hhjg_prev.glb`），`preview/anim_prev.gd` 连拍（正 / 侧面七帧一排，
  图在 `preview/anim_*.jpg`、拼图 `preview/sheet_*.jpg`）。选：
  - `130040`（1.47 秒）：单臂抡到头顶（0.25 秒）→ 0.38 秒砸到地 → 0.85 秒起收 → 1.25 收完。砸下来的那只手骨骼叫 `Bip01 L Forearm`（转换出来左右名字是反的，按实测认）。
  - `100100` 站立待机（留着备用，演出里没用：开场直接停在 130040 的第 0 帧）。
  - `preview/probe.gd` 打印各时刻双手 / 头的骨骼位置（定落掌时刻用）。
  - 候选 GLB（7 MB）看完删了；要再挑：strip_glb 加 `--anims <一串编号>` 输出到 `preview/hhjg_prev.glb`、`--import`，再跑
    `python -I _tasks/trailer/run_hidden.py . <日志> --resolution 1600x900 -s res://_tasks/inherit/fozhang/preview/anim_prev.gd`。
- 网格：只留 `body,mao,beibao`（默认形态）；`body_long` / `body1`（龙形态，挂在 Long_* 骨骼下）和 `wuqi`（武器，Weapen_bone 待机全程缩到零）不要。
- 命令：
  ```
  python -I -X utf8 _tasks/hero_skin/strip_glb.py <源> <临时>.glb --name rulai --keep body,mao,beibao --anims 100100,130040 --merge
  python -I -X utf8 _tasks/inherit/fozhang/compact_glb.py <临时>.glb assets/inherit/fozhang/rulai.glb
  ```
  strip_glb 并完的两个表面各背着整份顶点（源文件各件网格共用一份顶点数组），8 万顶点只画 5 千多个三角形：
  `compact_glb.py`（新写，只动这一步）每个表面只留索引用到的顶点：80,653 → 14,117 顶点。
  **18.2 MB → 4.8 MB（strip）→ 1.39 MB（compact）**。贴图原本就是 256 / 128，没再缩。骨骼 118 → 46。
- 地面掌影遮罩 `assets/inherit/fozhang/palm_mask.png`（256×256，R 掌形、G 9 米圈，15 KB）：`python -I -X utf8 _tasks/inherit/fozhang/make_palm_mask.py`，
  掌形尺寸和 rulai_palm.gd 的 PALM / FINGERS / THUMB 是同一组数（改一处改两处）。

## 脚本 `scripts/inherit/fozhang/rulai_palm.gd`（extends Node3D，无 class_name）
```
signal finished
static func play(kit: Node, target_pos: Vector3, aw_col: Color) -> Node
static func remote_play(target_pos: Vector3, fwd: Vector3, aw_col: Color) -> Node
static func impact_fx(gp: Vector3, f: Vector3, c: Color) -> void     # 落掌那一下的画面（本机 / 远端共用）
static func palm_mesh() -> ArrayMesh                                  # 方块巨掌（缓存在 Vfx.root meta）
static func warm_nodes() -> Array                                     # 预热：交出一组节点，调用方摆到镜头前
static var played / last                                              # 自检
```
- 伤害：`kit.hit_area(g + UP, 9.0, {dmg: kit.units(3.0), kb 30, stun 1.3, launch "down", heavy, brk, ranged})` → kit_inherit._hit_one（熟练倍率）。
  kit 的 `_gen` 在 play 时记下，落掌时对不上（传承已结束）就只放画面。
- 坑：`kit.blast`（掌心 4.6 米、2.4）+ 五道从掌心张开的指沟 `kit.trench`（DIG_FINGERS：拇指 −86°、四指 −42 / −14 / 14 / 42°，宽 3.4、2.4），
  都走 destruct.gd（新图真挖、别的图只叠表现、联机它自己同步）。新图地形 2 米一格，并排的五指会并成一片，所以坑里的指沟是扇形张开的；
  俯拍（`rulai_desert_crater_top.jpg`）看得出中间深坑 + 往外的沟，但沙海的台阶地形上「五指」不算清楚 —— 平地上会好些，没再细抠。
- 落点永远是 target_pos 正下方的地面（目标飞在 9 米以上就打不到：这是一掌拍地）。
- 镜头 / 漫画帧只给本机放招的人（`AwakenCine.enabled` 且不是 headless 且 player.cam 有 cine_k）：
  落掌前侧后高处框住法相 + 掌影；落掌 0.16 秒反白冲击帧（manga_frame.gdshader）+ 竖排「如来神掌」，顿帧 FRAME；停 0.45；0.7 秒混回。界面走 AwakenCine.ui_hide。
  没有全屏闪白。
- 着色器（新）：`shaders/rulai_faxiang.gdshader`（法相：贴图明暗映射到深赤 → 赤金、边缘光、深度预写、按世界高度从脚往头烧掉）、
  `shaders/rulai_mark.gdshader`（掌影 + 预警圈）、`shaders/rulai_cloud.gdshader`（云团 / 光柱两用）。颜色参数都带 source_color。

## 给工作者 A（kit_fozhang.gd）
- R 觉醒终结：锁定 40 米内最近敌人 → `var n := RulaiPalm.play(self, pos, pal_col(true))`；`HeroFx.send(player, FX_xxx, pos, fwd, 0.0)`；
  等 `n.finished`（节点被提前释放也会发）→ `finish_all()`。放招期间人要不要无敌 / 定住由 kit 定（演出本身不碰 player）。
- remote_fx 里：`RulaiPalm.remote_play(pos, dir, col)`。
- warm：kit 的 `static func warm_nodes()` 里把 `RulaiPalm.warm_nodes()` 接进去（hero_fx.warm 会把它们摆到镜头前）。

## 自检 `_tasks/inherit/fozhang/rulai_check.gd`
见文件头的跑法。拼图：`python -I -X utf8 _tasks/inherit/fozhang/sheet.py <tag>` → `_shots/preview/rulai_<tag>_sheet.jpg`。
2026-11-30 结果（三遍都是 RESULT PASS、stderr 0 行）：
- 试剑台 forward_plus（--tag=hall）、沙海（--level=desert --tag=desert）、试剑台 gl_compatibility + --touch（--tag=hallgl）。
- 0 / 6 / 12 米木桩：掉血 [3.0 单位, 3.0 单位, 0]（试剑台基数 8 → 24；沙海元婴基数 26 → 78）；hit_area 打中 2；finished 发了；
  冲击帧 8~10 帧；cine_k 回到 0；remote_play 不掉血、finished 发了；warm_nodes 5 个节点。
- 沙海那遍 destruct 统计：blasts 2、trenches 5、cells 50。
- 两档渲染：兼容渲染器下法相更饱和、更实一点（ALBEDO 按 sRGB 解释），都读得出是赤金。

## 和工作者 A 的对接（已对上）
kit_fozhang.gd 的 `_rulai_begin` 调 `play(self, pos, CHIJIN)`、连 `finished` → `_rulai_finish`（没有 `landed` 信号 = 伤害由本脚本判，不补判）；
`remote_fx` 的 FX_RULAI 调 `remote_play(pos, dir, CHIJIN)`；`warm_nodes()` 原样转交。

## 没做 / 可以再做
- 远端玩家用自己的跟随镜头看：20 米的法相上半身常出画面（本机放招的人有专门机位）。
- 网页发布版没跑探针（没部署）；预热只验了 warm_nodes 能摆出来、没量网页首放卡顿。
- 掌影网格 17×17（1.2 米一格）贴地形：沙海 2 米台阶的直角边上掌形会折一下（读得出，不完美）。
