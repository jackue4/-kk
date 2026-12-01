# 金刚佛掌 · 工作者 A（核心）记录（2026-11-30）

## 新文件
- `scripts/inherit/fozhang/def_fozhang.gd` — DEF（名录 jingang_fozhang 指到这里）：青铜 / 赤金 / 檀紫配色、14 个招式、4 个技能（冷却 E7 Z9 Q11 R16；觉醒 7 / 8 / 10 / 3）。
- `scripts/inherit/fozhang/kit_fozhang.gd` — 招式 / 佛印 / 法相 / 架势 / 受击钩子 / 联机画面（130~159）/ 预热。
- `scripts/inherit/fozhang/poses_fozhang.gd` — fz_* 姿势包（已登记 combat_poses.PACKS）。
- `scripts/inherit/fozhang/faxiang.gd` — 法相节点：复制主角皮肤模型、每帧抄骨骼、3.5 倍、身后 2.4 米下沉 2.2 米、只露腰以上（low_fade）、离镜头近的淡掉。
- `scripts/inherit/fozhang/fozhang_look.gd` — 联机木偶外形（attach_half / detach_half / set_half_aw + 新的 set_form）。
- `scripts/inherit/fozhang/fz_walk.gd` — 走查（tsb_show 调）。
- `shaders/fozhang_faxiang.gdshader` + `shaders/fozhang_faxiang_depth.gdshader` — 半透青铜（边缘光 + 檀紫内光 + 往上流的经文短横；深度底一遍）。法相 / 金钟共用；带骨骼和不带骨骼两种都在 warm() 里摆过。

## 改了的共享文件（都是小 Edit）
- `inherit_defs.gd`：jingang_fozhang 的 def。
- `hero_fx.gd`：KITS 加 `[130, 159, kit_fozhang]`。
- `combat_poses.gd`：PACKS 加 poses_fozhang。
- `air_melee.gd` 三个通用钩子（问 player.kit，有方法才调）：
  - `receive_attack`：驭龙之后、招架之前问 `kit.hurt_hook(src, info)` → `{}` 照常 / `{"res": n}` 已结算 / `{"info": …}` 换参数。
  - `can_blink`：`kit.blink_locked()` 为真就不能闪（法相中）。
  - `move_mul`：乘 `kit.move_k()`（架势 0、法相 0.75）。
- `fruit_layer.gd` net_bits：再拼 `inh_kit.net_bits()`（佛掌 = **第 17 位 FORM_BIT「法相中」**）。
- `remote_player.gd`：FORM_BIT 进 _dragon_sync 的掩码 → `look.set_form(hero, on, aw)`；`hit_radius()` 法相中返回 0.5（受击框约 +30%）。
- `tsb_show.gd`：FRUIT_TAGS 加 fz_* 六个；`_fruit_takes` 之后调 fz_walk。
- 没加 @rpc、没动 DISC_TAG / A_TAG、没动 net.gd。

## 机制要点
- 佛印：本机字典（实例 id → 剩余秒 + 头顶卍），木桩 / 野怪 / 远端木偶一样挂；只本机看得到。
- Z 抓取 = 一下 `brk + grab` 的小伤害（0.2，硬直 1.1）定住人，接 fz_z2 砸地（1.2，launch down，brk）。护体 → 被破防；起身保护中 → 打空。打空：`_whiff/_whiff_lock/_whiff_pen=0.4` → 判定后约 0.57 秒收招、期间闪现被锁。
- Q 借 air_melee 的 GUARD + parry_t（parry_max = 0，不会走苍鸿的闪身反斩）；受击钩子里减伤（_armor_hit 不硬直）、近身反震（0.35 秒内一次）。**破架规则：投技（grab）或带破防（brk）的近身一击直接破架**（联机里 grab 标记传不过去，但抓取本来带 brk，所以远端的佛掌 Z 照样破对面的不动明王）。
- R：法相中把英雄 M1 那几招复制一份塞进 `_layer_moves`（同名覆盖），+1.2 米判定、+0.15、画面换法相掌、第四掌挂印、打有印的印爆；收的时候还回 def.moves。R 冷却在法相中 0.6 秒后归零（=随时可收），收 / 到点时记 16 秒。
- 如来神掌：rulai_palm.gd（工作者 B）在就交给它（它自己 kit.hit_area 判伤害，我这边不补判；它发 finished → finish_all）；不在 / 载不进来 → 简易版（预警 1 秒 → 大掌拍下 9 米 3.0 破防）。远端：FX_RULAI roll 0 → `RulaiPalm.remote_play(pos, fwd, col)`。

## 走查（隐藏窗口，gl_compatibility，--touch，镇岳，满级满觉醒 dk 1.58）
```
fz_e PASS：点按 档 0.00 打掉 1.26（应 1.26）佛印 true · 蓄满 档 1.00 打掉 1.90（应 1.90）佛印 true · 蓄力中霸体 true
fz_z ① 有佛印 14 米 PASS：抓住 瞬身 12.6 米 · 打掉 2.69（应 2.69 = 0.2+1.2+0.3）· 佛印用掉
fz_z ② 没佛印 14 米 PASS：扑空 · 判定后收招 0.57 秒 · 罚时 0.40 · 收招中闪现被锁
fz_z ③ 投技无视护体 PASS：护体中挨一下抓 → 破防
fz_q ① PASS：移动倍率 0 · 近身挨 20 掉 8（−60%）反震 0.95（应 0.95）· 飞来的挨 20 掉 8 不反 · 收尾震波打中 1
fz_q ② 被抓破架 PASS
fz_r 法相起 PASS：姿势差 0.00000 · 闪现 false · 移动 0.75 · 状态位 · M1 换成法相掌
fz_r M1 PASS：四掌 5.69 · 第四掌后佛印 · 再一掌印爆
fz_r 减伤 PASS：挨 20 掉 16 · 击退 7.0（10 × 0.7）
fz_r 天降掌 PASS：1.42（应 1.42）中 3
fz_r 收法相 PASS：镇地中 2 · M1 还回 · 能闪现 · R 冷却 15.2
fz_combo PASS：E 1.26 挂印 → Z 抓（用印）累计 3.95 → M1 三下 +1.80
fz_aw E 千手佛光 PASS（中 4 下）· Z 伏魔金刚 PASS（3 砸 4.93 = 2.4 × 1.58 × 觉醒 1.3）· Q 金钟罩 PASS（弹回、钟内 −70%）· R 如来神掌 PASS（rulai_palm，3.2 秒后 finisher 收，木桩 6.16）
```
化龙老走查 `fruit,fe,fz,fq,fr,fawk,fend`：fruit / fawk / fend PASS，fe / fz / fq 有伤害，fr 0.00（和以前所有记录一样：飞龙自主作战，走查只等 1 秒）。check_load bad=0。stderr 没有 SCRIPT ERROR（rulai_palm.gd 的 palm_mask.png 没导入那会儿有过一阵，B 那边已好）。

## 没做完 / 拿不准
- 法相的画面：镜头在人身后，法相也在人身后 → 现在靠「只露腰以上 + 离镜头 4~8.5 米淡掉」，看得出是金色巨人的胳膊和头在挥，但整尊不够有存在感（工作者 C 打磨：也许法相期间镜头稍微拉远 / 抬高，用 cine_k 混，不切）。
- 天降掌 / 镇地 / 法相升起的画面都是方块掌 + 波纹的简版；M1 法相掌只有一枚加色掌印。
- PvP 数值没在真人对打里试过：
  - Q 反震 0.6 + 硬直 0.8 且 −60%：1.2 秒内对面每 0.35 秒近身一下都会被反（只是一次以上的连打才会吃多下），可能偏强；
  - 法相 −20% + 判定 +1.2 米 + 每下 +0.15，持续 10 秒，代价是不能闪现 / −25% 移动 / 受击框 +0.5 米（只对远端看得到的人生效，本机 AI 打本机主角不变大）；
  - Z 有佛印 16 米（法相中 20 米）瞬身抓 + 无视护体，打空罚 0.4 秒：如果对面有瞬身（护体刚按下的窗口）照样能躲（吃 receive_attack 的瞬身判断），但这点没专门测；
  - 金刚身击退 ×0.7 对远端打来的投技也会减（grab 标记过不了网，ext 只带 brk / pstun / freeze）。
- 架势中按攻击会直接出 M1（GUARD 能接 _consume），等于能用 M1 取消不动明王；设计没说，先留着。
- 联机画面只在本机静态调用过（remote_fx 的各分支和本机共用同一批静态函数），没起两开验。

## 打磨一轮（同日，协调方第二轮要求）
- E 佛光掌：新着色器 `shaders/fozhang_palm.gdshader`（借 B 的 palm_mask.png，只读）画掌印方片（铜色掌里 + 经文短横 + 掌心卍 + 金边 + 外圈暗晕）；
  飞的时候 = 立着的掌印方片 + 后面半透的 B 方块巨掌（`RulaiPalm.palm_mesh()`，只读调用）+ 一路 3~5 张淡掉的残影；打中 = 掌印按下涨开 + 冲击环 + 碎屑（联机 FX_PALM_HIT 145）；
  蓄力 = 手前一枚掌印 0.5 → 1.6 米，快满时闪。宽度 = 判定宽（3 / 4.5 米）。
- 法相：站到人身后偏左（BACK 2.2、SIDE 2.6、DROP 0.6），只淡掉腿（LOW_FADE 0.8~1.9 米），身子更实（body_a 0.42），正面青铜、往轮廓透檀紫，
  经文只画在正对镜头的面上（原来轮廓上拉成长条 = 「一道道金线」）。法相中镜头 cine_k 混到 0.6：往后 3.4、往上 2.6、视线略偏左（觉醒 / 登场演出在用时让开）。
- 法相掌击：一只方块巨掌从法相的手飞到接触点（0.07 秒）→ 掌印 + 冲击 + 碎屑；离地近 = 地面涟漪 + 碎石；第四掌在地上按一个小坑。
- 天降掌 / 镇地：B 的方块巨掌掌心朝下拍 + 掌底掌印 → 地上留一枚掌印 1 秒 + 碎石 + 一圈石块 + `kit.blast` + 五道指沟（`kit.trench`，_finger_trench）；镜头震动减半。
  镇地的掌最宽 7 米、落点挪到身前 3.5 米（原来 10 米宽的掌把镜头整个埋住）。
- 平衡：Q 反震 0.5 + 硬直 0.6，每架最多 2 下；起架 0.5 秒内攻击 / 技能不取消架势（air_melee._consume 新钩子 `kit.attack_locked()`，按键留缓冲）；
  Z 法相中佛印距离封顶 18 米（Z_MAX）；判定那一刻目标在闪（is_dashing / 远端木偶速度 > 30 / protected / 自检 meta fz_dodge）= 抓空；抓住后到砸之前人离开 4.5 米或闪了 = 不砸。
- 联机投技记号：抓和摔的每一下 pstun 第三位小数是 7（grab_pstun / is_grab）—— 命中包本来就带 pstun，受击方认它：金刚身不减投技击退、不动明王照样被破架。没加 @rpc、没动 net.gd。
- 走查新增：fz_z ④ 闪开 / ⑤ 记号 / ⑥ 18 米、fz_q 反 2 次 / ③ 起架锁攻击、fz_r 镜头。最终 22 行全 PASS、0 个 SCRIPT ERROR；化龙老走查同前。
- 改前的几张对照在 `_shots/before_polish/`。
