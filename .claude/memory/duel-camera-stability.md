---
name: duel-camera-stability
description: 空战近身斗法镜头要稳（参照《电光火石》）：换位按住、平稳回正、不左右来回甩；护体受击要被推着滑退 + 空气波动；自检 --spark-cam 新旧对照
metadata:
  node_type: memory
  type: feedback
  originSessionId: 52a7be08-bfe5-404b-a357-47825089d3ab
  modified: 2026-12-08T00:25:02.702Z
---

2026-11-20 用户原话：「正常格斗时镜头旋转和切换太多，境界越高越明显，经常左右来回切……保持战斗可读性和方向稳定，整个打斗体验参考《龙珠Z：电光火石》」；
「玩家防御时被攻击，现在是原地罚站，要有被攻击向后打退、移动的表现，被攻击时有空气波动效果」。

**Why:** 旧锁定镜头每帧按 9/秒 直接转向「主角 → 对手」，高境界连段几乎每一下都瞬步换位（±120°、180°）、对手瞬身绕背，
镜头左一下右一下；瞬移时取景中心硬跳十几米。护体挡下一击时速度加到身上、下一帧就被平时的护体慢移吃掉（实测每下 0.05 米）。

**How to apply:**
- 镜头规则在 `camera_rig.gd` 的 DUEL_HOLD 那段：换位（两人方位一帧转过 SWAP_JUMP / 主角瞬移）后按住 DUEL_HOLD 秒，只在有人要出画时推着转；
  缓下来才按角速度上限绕回主角身后（死区随平静时间收小）；大转先定方向；取景中心遇瞬移平滑滑过去（最多落后 WARP_MAX 米）。
  `air_melee.gd` 的 `_note_swap()`：自己瞬移时调；换位后 1.6 秒内还在出招就一直按住（`_upkeep`）。新加的瞬移招式记得调 `_note_swap()`。
- 演出镜头（拳劲对拼 / 对波）交还前先把跟随机位转到演出的朝向（`_hand_cam`），对拼的侧面机位 0.28 秒混进去；对波机位每个至少看 1.1 秒。
- 护体受击：`air_melee.gd` 的 `_guard_hit` / `_tick_gslide`（GSLIDE_*，力道看出手方境界的 Realm.COMBAT）；联机别人那边在 net.gd 的 `_fx` 补一圈波动。
- 自检：`-- --duel-shot --spark --spark-cam [--touch] [--cam-quick]`（fight_cam_selftest.gd，旧 / 新同剧本对照，打印 [cam]），`--cam-debug` 逐 0.2 秒打镜头内部量；
  `--headless` 也能跑（跳过截图），调参快。对照开关 `CameraRig.legacy_duel` / `AirMelee.legacy_guard`。

相关：[[no-skill-camera-cuts]] [[realm-tier-differentiation]] [[xiuxian-godot-workflow]]

2026-11-21 第二轮（用户原话：「远距离长按重击，然后快去飞过去攻击，现在一点攻击就瞬移了」「元婴以上修士对拳的时候需要一点空间裂缝的效果，等级越高效果越强」
「飞剑打走的效果也不够强」「对波的时候玩家进行了其他的操作，有可能出现镜头没跟上玩家」，做完要测试并部署）：
- 远处按「攻」（`air_melee.gd` 的 `_pend_far`）：键还按着就先不冲 / 不缩地；松手 = 点按照旧冲过去（延迟就是按键时长，实测松手后约 30ms 出发），
  按满 HOLD_T 原地蓄力，松手按距离提速飞过去（SMASH_FLY_SPD 150 m/s、SMASH_FLY_T）。自检脚本直接调 press_attack 不按动作键时行为不变。
- 拳劲对拼的空间裂缝：`Vfx.space_crack`（虚空黑缝 + 缝里一线微光，混合叠加不是加色）+ 炼虚起 `Vfx.rift` 竖缝 + 大撞击时画面碎一下（档位越高越狠），
  档位 = 双方境界高的那个 − 2（`_crack_tier`，CRACK_EVERY）。同时把对拼原有的几圈色散波动 / 扭曲减了一半上下（原来把两个人整个糊住）。
- 「飞剑打走」我理解成护体把飞来的飞剑 / 气弹打飞：剑流里的每柄剑落在举着护体的主角身前时，`spell_projectile.gd` 的 `_deflect` / `deflect`
  把剑模型拆下来打着旋崩飞（剑流走的是 to_end → `_clash_burst` 那条路，不经过 `_impact`，两处都要接）；掌拨 / 反手抽回的特效也加强了。
- 对波 / 对拼的收尾：`_clash_live` / `_brawl_foe` 标记 + tick 最前面的守卫（`_clash_abort` / `_brawl_drop` / `_cine_bail`）——任何路径离开 CLASH / BRAWL
  都会收剑流、让对手退出相持、镜头 0.25 秒交还（开大 / 离开空战立刻交）。剑诀在对波 / 对拼 / 擒拿里直接禁用（原来按「诀」会把对波打断、镜头停在对波机位上十秒）。
- 自检：`-- --duel-shot --spark --spark-feat [--touch]`（fight_feat_selftest.gd，`[feat]`，headless 也能跑）。
- 对拳各境界各阶段的实机截图工具（2026-11-21，只截图）：`-- --duel-shot --spark --spark-feat --brawl-gallery [--touch]`（配 `--fixed-fps 30`），
  脚本 `_tasks/brawl_gallery/brawl_gallery.gd`，拼图 `python -I _tasks/brawl_gallery/make_sheets.py _shots/brawl_gallery desktop|mobile`。
  魔修 / 陪练木人要用 demo_reset 连「家」一起挪走，只挪位置会飘回来挡镜头。炼气 / 筑基没有空战，截图是强制进入的对照。
  看图发现：分胜负那一下的全屏碎镜（cam.impact 0.8）是各境界都有的老效果；元婴起多的是场景里的黑缝 + 竖缝。大乘换位对撞那一帧波动圈 + 碎镜仍会把两个人盖住大半。

2026-12-07 空战运镜改版（参照 MIGHTREYA 实机录像，方案 / 进度 `_tasks/air_cine/PLAN.md`；用户：「镜头表现是关键，玩家飞到天上对敌的时候，镜头滞后，稍微倾斜侧面一点角度，然后飞过去（带点拖尾特效）」）：
- 飞扑运镜 `CameraRig.fly_follow(dir, sec)` / `fly_stop()`（取景中心慢跟最多落后 13 米、地平线往飞的一侧压 10°、机位往反侧让且落后越多让得越多、到了追上）；
  拖尾 `scripts/fly_trail.gd`（`FlyTrail.attach/stop`）。air_melee 的 `_fly_cine` 只给 8 米以上的飞（远处蓄力重击 / DASH / RUSH）；雷神追矛 / S2 同样接了。对照 `--fly-cam-off`。
- 近身斗法锁定的取景（AIR_FOV / AIR_DROP / AIR_SIDE / AIR_SEP_K）只改构图和距离，DUEL_HOLD 稳定规则没动；对照 `--air-frame-off`。--spark-cam 新机位 0 次来回。
- 命中漫画星芒 `scripts/comic_hit.gd`（`_fx_hit` 每一下，重手带墨线）。用户还没试玩表态。

2026-12-08 用户：「我不需要每次起来空战都要那种镜头表现，而是当攻击目标大于一定距离跟高度的时候，你再触发，平时正常的战斗距离无需，你自己来判断一下」。
- 飞扑运镜（滞后 + 侧倾 + 拖尾）给不给一律问 `CameraRig.fly_worth(from, to)`：直线 ≥ 22 米，或往上爬 ≥ 8 米且直线 ≥ 14 米（数是我定的，用户没表态）；追身 homing 不给。原来的 8 米门槛删了。
- 新加飞扑的地方（新传承的冲刺 / 追击）也要过 fly_worth，别再自己写距离。自检 `-- --duel-shot --spark --spark-feat --fly-worth`（headless）。线上 `5468bca`。
