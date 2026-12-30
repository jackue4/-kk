# NovaFx —— Boss 战特效的新标杆

2026-12-14 立项（VFX-01）。起因：负责人拿一段《崩坏 3》Boss 大招特效的录屏当标杆，要求把游戏特效重做到「细腻、有细节，不要大色块」。
第一个落地对象：东京铁塔飞龙 Boss「烛阴」（TB-01，`scripts/tt_boss/`）。

这套东西**不依赖**老的 `BkFx` / `DragonFx` 特效件，可以单独拿去给别的 Boss、传承、招式用。

## 一句话原则

一个特效 = **形**（噪声溶出来的手绘轮廓）+ **色**（五段色温梯度，白只留在最芯上一丝）+ **动**（纹理一直在流）+ **碎**（火星 / 碎片 / 余烬这些小东西）+ **余**（焦痕、残火、热浪这些收尾）。
五样缺一样就会掉回「一个发光的色块」。

具体的做法：

| 老做法（不要再用） | 新做法 |
|---|---|
| 纯色球 / 纯色圆盘 / 纯色圆柱 + 透明度淡出 | 噪声流动 + 阈值溶解：形状从里往外「烧」出来、从边上「蚀」掉 |
| 一个颜色从头亮到尾 | `nv_ramp(x)`：深红 → 橙 → 金 → 亮黄 → 白芯 五段色温，x 由「离芯多近 + 噪声 + 寿命」决定 |
| 靠 glow 后处理发光（网页档没有） | 光晕自己画（`nv_flare` / `nv_light`），两档渲染器一个样 |
| 加色混合（叠多了一片白） | 预乘 alpha（`blend_premul_alpha`）：同一张片既能挡住后面又能发光，烟和火一个池子 |
| 每个爆点一个 GPUParticles3D | 一个无状态粒子池（MultiMesh 环形缓冲，顶点着色器里算运动），整场一个 draw call |
| 爆点 = 一个闪光 | 爆点 = 闪光 + 火舌 + 火星 + 碎片 + 冲击环 + 余烬 + 焦痕 + 烟，各有各的寿命 |
| 全屏闪白 | **禁止**。闪光有尺寸上限；离镜头近的大粒子 / 火墙 / 火球自动淡掉 |

## 文件

- `scripts/nova_fx/nv.gd` —— 工具箱，全是静态函数。`const Nv := preload("res://scripts/nova_fx/nv.gd")`
- `shaders/nova_fx/nv_inc.gdshaderinc` —— 公共：噪声采样、`nv_ramp` 色温梯度、`nv_tone` 压高光。**包含它的着色器里别再起名叫 `band` 的局部变量**
- `shaders/nova_fx/nv_*.gdshader` —— part（粒子）、flare（星芒闪光）、light（地面 / 空气里的一团光）、shell（火球 / 爆心壳）、ring（贴地冲击环）、wall（火墙 / 火浪）、beam（光炮 / 喷流 / 光柱）、sigil（法阵预警）、warn（立体预警圈）、crack（熔岩地裂）、burn（焦痕）、slash（月牙刀光）、line（瞄准线）
- `assets/nova_fx/nv_noise_a.png` / `nv_noise_b.png` —— 可平铺噪声（`_tasks/nova_fx/bake_tex.py` 烤的）
- `_tasks/nova_fx/lab.gd` —— 实验场，一个个效果单独看
- `_tasks/nova_fx/_orig/` —— 烛阴四个脚本改之前的备份（`scripts/tt_boss/` 没进 git）

## 怎么用

```gdscript
const Nv := preload("res://scripts/nova_fx/nv.gd")

Nv.setup(parent_node, is_lite, Nv.PAL_FIRE)   # 开场一次；is_lite = 手机 / 网页档（粒子减半）
Nv.explosion(pos, 6.0)                         # 一个完整的爆点
Nv.clear()                                     # 退场
```

调色板：`PAL_FIRE`（橙金火）、`PAL_DUSK`（三阶的暗红紫火）、`PAL_GOLD`（金羽）、`PAL_CRIMSON`（危险预警）、`PAL_SAFE`（安全区）、`PAL_VOID`（虚空）。整套换色 `Nv.set_palette(...)`，单个效果在 opts 里传 `"pal"`。

小件（粒子）：`sparks` 火星、`embers` 余烬、`shards` 碎片、`glints` 星芒点、`puff` 一口火、`emit` 直接发一颗。

大件（返回 `Fx` 节点，到寿命自己收）：

| 函数 | 是什么 |
|---|---|
| `flare` / `light` | 星芒闪光 / 一团柔光 |
| `ring` | 贴地冲击环 |
| `wall` / `wave` | 火墙 / 往外推的火浪（带贴地环、扬起的火舌和碎片） |
| `explosion` | 完整爆点 |
| `sigil` / `warn_cyl` / `line` | 法阵预警 / 立体预警圈 / 瞄准线 |
| `beam` / `pillar` | 光炮（`taper < 1` = 喇叭口喷流，`heat < 1` = 偏橙的火）/ 光柱 |
| `crack` / `burn_disc` / `burn_strip` | 熔岩地裂（火沿着裂口跑）/ 焦痕 |
| `slash` / `claw` | 月牙刀光 / 三道爪痕 |
| `fireball` / `bolt` | 火球弹体 / 金羽弹体（跟着节点走，自己拖尾） |
| `gather` | 聚气（流光往一点收） |

## 写新效果时的坑

- GDScript 的 lambda **在创建那一刻按值捕获局部变量**：tick 闭包里要用的材质 / 节点必须在 lambda 之前建好（火浪的贴地环曾经因为这个整圈停在最大半径，把地染成一片橙）。
- 闪光的尺寸别跟着效果的粗细等比放大：粗喷流 × 5 倍的炮口光 = 全屏白。给上限（`minf(r * k, 上限)`），power 压在 0.3 ~ 0.6。
- 大粒子、火墙、火球从镜头身上穿过去时要淡掉（`nv_part` 的 `v_near`、`nv_wall` / `nv_shell` 的近裁淡出已经带了，新着色器照抄）。
- 白色只给最芯上一丝。壳的 `heat` 超过 1 整个球就白了，0.85 ~ 0.9 才看得见层次。
- 网页档没有 glow、半浮点精度低：出生时间放在实例变换里，别放 COLOR / CUSTOM。

## 验收命令

```bash
# 实验场（出 _shots/preview/nv_lab_<效果>.jpg）；网页档在 -s 前加 --rendering-method gl_compatibility
python -I -X utf8 _tasks/trailer/run_hidden.py . _shots/nv_lab -s res://_tasks/nova_fx/lab.gd -- --fx=explosion,wave,claw

# 烛阴单招联系表（出 _shots/preview/ttb_nv_<招>_sheet.jpg）
bash _tasks/tt_boss/mv.sh slam 12 4 --view=play --tag=nv --dt=0.2
```

## 烛阴怎么接的

`scripts/tt_boss/tb_fx.gd` 整个重写成 Nv 上面的一层薄壳，老接口签名不变；`tb_boss.gd` / `tb_tower.gd` 只做了定点替换（把 `BkFx.*` / `DragonFx.*` 的调用换成 `TbFx.*`），**判定、数值、时间轴都没动**。
基类 `bk_boss.gd` 里的破部位 / 落地碎晶还是老的 `BkFx`，没碰。

## 漫画风（NovaComic，2026-12-14 晚）

负责人看完烛阴：「漫画的感觉不够，有点太写实了」，给了第二段标杆录屏（一段逐帧鉴赏的蓄力飞矛），先拿**雷神 · 蓄力飞矛**做视觉还原。
这一路和上面的 Nv 不是一个画法 —— Nv 是噪声火 + 色温渐变（偏写实），Nvc 是**画出来的**：

| 从录屏逐帧拆出来的 | 在哪 |
|---|---|
| 平涂色块 + 硬档线，一套七色（墨 / 深 / 本色 / 亮 / 白 / 白的淡紫阴影 / 品红点缀） | `nvc_inc.gdshaderinc`，`Nvc.PAL_BOLT`（雷蓝）/ `PAL_GOLD`（觉醒金赤）/ `PAL_WIND`（白气浪） |
| 黑是「墨」：墨芯线、细黑线上串着带品红光晕的黑四角星、墨方块 / 墨点 | `nvc_lance`、`nvc_star` mode 1、`nvc_part` 种类 0 / 3 |
| 飞矛 = 弹头形的锥 + 毛边笔触尾 + 外面断开的笔触 + 出膛时背后一扇白气浪 | `nvc_lance`（沿轴公告板）；从正背后看会被压扁，`Nvc.lance` 自己在矛尖补一朵迎面星芒 |
| 命中 = 锯齿白爆花（淡紫阴影面、青描边、中心墨星）+ 品红十字闪 + 色散四角星 + 墨方块 | `nvc_burst`、`nvc_star` mode 0 / 2，`Nvc.hit` |
| 光晕 = 软团 + 横向拉丝 + 彩虹环 + 放射光束，**垫在色块后面**（盖上去就又糊成写实了） | `nvc_star` mode 3，`Nvc.halo` |
| 材质消融 = **方格消融**：一格格先变成墨块、再没 | 各着色器的 `dis`；菱形雷印 `nvc_gate`（白斜边框 → 变墨 → 掉像素） |
| 地面 = 深蓝墨池（青色手绘湍流线）+ 两头尖的赛璐璐火丝 | `nvc_pool`、`nvc_wisp` |
| 有限动画：形状一拍二（12 fps 跳），流动连续 | `nc_tick()` |

- 工具箱 `scripts/nova_fx/nvc.gd`（自己一个根，`Nvc.ensure(父节点, lite)` 懒建，不依赖 `Nv.root`）：单件 `burst / glint / ink_star / cross / halo / flame / wisp / pool / gate / bolt / lance`，粒子 `cubes / motes / dashes / stars / dots / pixels`，组合 `charge / tier_up / launch / hit / land`。
- 雷神接线 `scripts/inherit/leishen_zeus/lz_comic.gd`：`lz_charge.gd` 里每个老画面前问一句 `Comic.xxx(...)`，返回 true = 漫画版画过了、老的（电影感白炽 flare / ring / sparks / impact / 雷柱 / 尘墙烟柱）不画。**判定 / 数值 / 镜头 / 联机包都没动**；裂隙、雷桩、拟声字、空间波动、镜头后处理（只把出膛的过曝发灰压低）照旧。启动参数 `-- --lz-real` 切回老画面对比。
- 小样：`--fx=c_lance,c_lance_still,c_burst,c_stars,c_ground,c_gate,c_charge,c_land,c_pov`（加 `--gold` 看觉醒配色）。`c_pov` = 玩家视角（背后偏 24°）看矛飞远。
- 坑：别在 `tree_exiting` 回调里放特效（根节点正忙，`add_child` 失败）；地面火丝离镜头近时很占画面，尺寸按米收着给；光晕 `power` 过 0.4 就开始盖细节。
- 没做：飞矛模型本体（`lz_spear.gd` 的白炽材质）还是老的；雷神别的招（普攻 / 四招 / 终结）和别的传承没换；远端玩家没有蓄力气焰（只有升档那一下）。

## 参考

- 负责人给的标杆录屏：《崩坏 3》Boss 大招特效（B 站）；漫画风那一路：一段逐帧鉴赏的蓄力飞矛录屏（B 站）
- https://zenn.dev/kurie/articles/2f3fc9e7879e58
- https://godotshaders.com/shader/stylized-fire-3d/
- https://realtimevfx.com/t/most-common-bread-butter-shaders-and-materials-techniques/19127
- https://vfxdoc.readthedocs.io/en/latest/shaders/texcoord/
- https://80.lv/articles/creating-stylized-combat-vfx-in-the-zelda-style/
- https://juejin.cn/post/7526988860901474330

## 去尖刺：羽状光流（nv_plume，2026-12-15）

负责人：「游戏内存在很多三角形像刺一样的爆炸特效，太丑……周围爆开的特效可以细腻一点」，点名剑大招结尾爆炸、拳激光眼、觉醒大招。

- 来源：这三处的「刺」都是拿 `shaders/cg_gate_wave.gdshader` 画的根宽梢尖实心三角（`w1 = 0`、`w0 ≥ 0.6`），剑在 `heroes/cg_gate.gd`（12-28 下线），拳在 `heroes/sn_fx.gd` / `sn_fin.gd`（底子 `sn_art.gd`）。
- 新画法 `shaders/nova_fx/nv_plume.gdshader`：一把细丝从根上一点放射出去，每根长短不一、梢上淡掉，越靠梢丝越稀，整蓬微弯，底下垫一层淡光，梢外飞几粒小短划。没有直边、没有尖角。
- 接法：参数名和 `cg_gate_wave` 完全一样。`scripts/nova_fx/nv_plume.gd` 的 `is_spike(p)` 认出尖刺形状的调用，`cg_gate._silk` / `sn_art._silk` 里选着色器时转过去 —— 十几个调用点一行没动。
- 对照老画面：`-- --fx-spike-old`。小样：`--fx=plume [--plume-pal=red|sun|blue]`（左老右新）。
- 没动的同类：`scripts/comic_hit.gd` 的白色尖刺星芒（每下命中都有）、NovaComic 的锯齿爆花（雷神飞矛）—— 等负责人定。
