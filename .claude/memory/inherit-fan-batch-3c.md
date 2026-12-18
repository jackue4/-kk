---
name: inherit-fan-batch-3c
description: 2026-12-02 凡阶 11 枚传承整批规划（每枚一个独有 3C）+ 加了通用 3C 接口（drive_move / jump_press / blink_press / cam_req / 触屏改键 / 第 18 位隐身）；规划在 _tasks/inherit/batch_fan/PLAN.md
metadata:
  node_type: memory
  type: project
  originSessionId: 4cc66d90-7433-48a0-8726-a33be92e6244
  modified: 2026-12-02T08:45:57.975Z
---

2026-12-02 用户（转述）：「把凡阶都填满，参考 Blox Fruits，每个果实都要不一样、别同质化；变身之后能拿到一些独有的 3C（角色 / 镜头 / 操控）体验」。设计全交给 AI，不用等用户拍板。

**Why:** 传承要一枚一个手感，不只是换特效；3C 要通用接口，才能多会话并行做、不碰共用文件。

**How to apply:**
- 整批规划 `_tasks/inherit/batch_fan/PLAN.md`（12 枚总表：机制 / 定位 / Blox 对标 / 独有 3C / 配色 / PvP 破法、品阶建议、四批分组）；11 份设计 `_tasks/inherit/<id>/DESIGN.md`（都没跑脚手架）。
  3C 分配：流霞 飞天滑翔 · 落英 时光倒流 · 白幽 隐身视角 · 飞瀑 冲浪 · 枯木 扎根准星 · 红线 双人拔河镜头 · 天罗 荡丝 · 飞花 出窍换镜头 · 旋风 骑旋风 · 踏云 重力踏跳 · 逐影 闪现瞬移到飞星（朱砂 = 爆炸起跳）。新传承别撞这些。
- 3C 接口（只加不改，kit 不写 = 原样）：说明在 `.claude/skills/inherit-forge/references/framework.md` 第十一节。
  player.gd `drive_move(dt, want)` / `jump_press()` / `blink_press()`；camera_rig.gd `cam_req()`（dist / height / side / fov / roll / pitch / lag / focus / follow / rate，平滑不切）；
  touch_controls.gd `btn_text(id)` / `btn_act(id)`（攻 / 御 / 闪 / 飞）；第 18 位隐身 → remote_player.stealthed()、Proj.hidden / pick_target / nearest、air_melee 锁定、minimap 跳过；
  kit_inherit 小工具 `stick()` `stick_dir()` `land_now()` `ghost_alpha()`、常量 `FORM_FLAG` / `STEALTH_FLAG`（佛掌 / 熔岩自己有 FORM_BIT，所以父类换了名，子类别再定义同名）。
- 自检 `-- --fan3c-test --touch`（`_tasks/inherit/batch_fan/fan3c_selftest.gd`，main.gd 探针表）：12-02 23 PASS / 0 SCRIPT ERROR；化龙 + 佛掌、朱砂、引魂铃、`--raid-move` 回归都过。
- 踩到的坑：kit 交给镜头的节点可能已释放 —— 先 `is_instance_valid` 再 `is`（反过来网页版整页崩）。
- 当天没提交、没部署；品阶没改名录（建议都留凡阶，飞花遁影可选和灵阶对调）。

相关：[[inherit-forge-skill]] [[inherit-system]] [[no-skill-camera-cuts]] [[web-mobile-deploy]]
