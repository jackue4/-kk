---
name: pvp-lock-outline
description: PvP 里本机锁定的别队玩家身上一圈红色描边：锁定怎么认、和觉醒描边怎么共用、哪些人永远不描；自检 --pvp-outline（网页也能跑）
metadata:
  type: project
---

2026-11-21 用户原话：「pvp时，被锁敌的玩家，角色身上要有一个红色的描边效果」，要求随动作贴合，切换锁定 / 解锁 / 死亡 / 离场正确更新清除，不误描自己或队友、不残留。

**Why:** PvP 里看不出自己锁的是谁；游戏里已有觉醒描边（VoxelHero.set_outline，身体材质 next_pass 外扩一圈背面），直接复用。

**How to apply:**
- `voxel_hero.gd` 的 `set_lock_outline(k)`：和觉醒描边共用 `_line` 那一遍，锁定时红色优先（LOCK_LINE_COLOR、略粗、不闪不泛白，着色器 block_outline / cape_outline 加了 whiten / flicker 两个参数，默认值 = 觉醒原样）。
- `remote_player.gd`（联机里别人在本机的木偶）每帧自己判断是不是被锁：`current_lock(player)` 一帧算一次，顺序 = 镜头锁定 cam.lock > 空战交战目标 air.target > 空战准星自动锁 caster.aim_target()（HUD 准星变暖色那个）> 地面近战交战目标 cam.focus。
  队友（mate）、自己、AI、怪不是这个脚本，永远不描。倒下 / 掉线 / 变队友当帧清，换锁 / 解锁 0.08 秒淡出。
  **锁着的人离场后 cam.lock / air.target 会指着已释放的对象：判断要先 is_instance_valid 再 `is`，否则每帧报错。**
- 木偶刚进场就 `AwakenFx.prime(self)`：低境界没在载入时预热过描边着色器的话，网页上第一次锁人会卡。
- 自检：`-- --duel-shot --spark --spark-feat --pvp-outline [--touch]`（scripts/pvp_outline_selftest.gd，经 fight_feat_selftest.gd 分流，12 项，截图 pvpline_*），
  网页：探针页 args 照抄，`_tasks/pvp_outline/web_pvp_probe.py`（调试端口 9394，见到「[pvpline] shot」就截屏）。对照开关 `RemotePlayer.outline_off`。报告在 `_tasks/pvp_outline/report/`。**真机 / 真联机没测过**（单机里造的木偶）。

相关：[[web-mobile-deploy]] [[touch-look-smoothing]] [[ally-ai-teammates]]
