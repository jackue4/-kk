---
name: qa-test-harness
description: 2026-11-21 测试专项：报告位置、BUG-01~08 修复的现状（工作区未提交、BUG-05 已回退），以及「正常游玩模式」QA 驱动脚本的写法和坑
metadata:
  node_type: memory
  type: project
  originSessionId: aa106c3b-6d6b-4543-b0ee-0622953e90cf
  modified: 2026-11-21T14:35:25.195Z
---

2026-11-21 用户开了「测试专项」。报告和全部日志、截图、测试脚本都在 `_tasks/qa_20261121/`，报告是 `QA测试报告_20261121.md`；§9 是修复记录，§10 是盘点和回退。

现状（2026-11-21 22:30）：
- BUG-01（P0 法宝复制）、02（镜头遮挡）、03、04、06、07、08 的修复都在主项目工作区里，**没有提交，也没有部署**。
  只含这些修复的干净补丁是 `_tasks/qa_20261121/qa_fixes_kept_20261121.patch`；旧的 `qa_fixes_20261121.patch` 已过时。
- BUG-05（高境界瞬移时镜头一帧跳 20~30 米）：缓解版没做完，按用户要求**已回退，现状 = 未修**。
  撤下来的那段补丁在 `_tasks/backup_20261121_qafix/pre_revert_20261121/BUG-05_已回退的改动.patch`，反向打回去就能恢复。
  要彻底修，得先由用户在「主角允许短暂出画的平滑」和「瞬移时直接切镜头」之间做设计取舍。
- 线上包调查（下载慢、能否联机）的结论在 `_tasks/qa_20261121/线上包调查_20261121.md`：
  - 首次打开约 171 秒，其中下载约 39 秒，首次着色器编译和预热约 128 秒；
  - 网页版没有真人联机，「开始匹配」会直接单人进，空位由 AI 补；
  - 从来没在两台设备上实测过联机。

**Why:** 之后修、提交或部署这些修复时，要知道哪些在工作区、哪些已经撤掉，不能把过时的补丁当成准的。

**How to apply（写 QA 驱动的做法）：**
- 备份 `.gd` 时一律改名成 `.gd.bak` 或存成 `.patch`。带 `class_name` 的 `.gd` 一旦放在 `res://` 下，会把全局类名劫持过去（2026-11-21 出过事故）。
- 用 `-s res://…/xx.gd`（extends SceneTree）时，自己 instantiate `scenes/main.tscn`：
  - `_initialize` 里必须 `root.add_child.call_deferred(m)`，直接 add_child 时 main 的 `_ready` 还没跑；
  - 之后设 `current_scene = m`（player.gd 用到）。
- 用户参数里放一个不在 `raid_profile.gd` 的 `PLAY_ARGS` 里的 `--qa-xxx`：main 照正常游玩走（主城、无演示），存档却用自检档，不碰玩家的真实存档。
- 正常模式会抓鼠标：每帧把 `Input.mouse_mode` 设回 VISIBLE，并把 `cam.capture_mouse` 关掉。
- 单人入境用 `level_ui.pick(0, true)`（不开局域网房间）。真实界面的流程是卡片 → `pick(0)` → 入境页「开始匹配」，这一步会开房间、发广播。
- 已经过期的自检：
  - `--combat-shot`：结丹起地面攻击改成了升空；
  - 联机自检的共享掉落：现在要点拾取卡片；
  - `--raid-shot` 的走路段：高墙不再自动上升，走回去会被挡住。

相关：[[xiuxian-godot-workflow]] [[concurrent-writers-check]]
