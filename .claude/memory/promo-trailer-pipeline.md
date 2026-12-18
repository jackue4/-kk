---
name: promo-trailer-pipeline
description: 2026-12-01 宣传片：录制专用工程（离线录像 1080p60 + 虚拟时钟）、镜头脚本 / 剪辑表在哪、怎么补拍和重剪、踩过的坑
metadata:
  node_type: memory
  type: reference
  originSessionId: b8f481e1-6199-49ce-9694-2d441400a29a
  modified: 2026-12-01T15:33:32.393Z
---

2026-12-01 用户要「电影预告片感觉」的宣传片，所有系统都要有高光，时长不限，可自由运镜。交了完整版（约 8 分 07 秒）+ 精华版（约 1 分 46 秒），在 `_tasks/promo/out/`。成片他还没表态。

**怎么录（不动游戏本体）**
- 录制专用工程 `D:/GodotProjects/xiuxian_promo`（`_tasks/promo/mkproj.py` 搭）：assets / shaders / scenes / _tasks / .godot 是指向游戏工程的目录联接，`scripts/` 是打过补丁的拷贝（`Time.get_ticks_*` 换成「帧数 / 60」的虚拟时钟），project.godot 改成 1920×1080 + stretch scale 1.2 + 另一个工程名（存档独立）。
  **绝不能对它递归删除**（会顺着联接删掉游戏工程），拆用 `mkproj.py --teardown`。重跑 mkproj.py = 重新同步脚本快照。
- 为什么这么绕：Godot `--write-movie` 的分辨率跟工程设置走；离线渲染一帧 70 毫秒左右，用真实时钟的演出（飘字、抽卡、对冲……）在成片里会变快放。
- 镜头脚本 `_tasks/promo/shots/<组前缀>_*.gd`，继承 `promo_base.gd`（-s 跑的 SceneTree，正常开机流程 + `--qa-promo` 自检档；运镜走 CameraRig 的 cine_xf / cine_k；`clip()` 标片段）。
  `python _tasks/promo/rec.py <镜头名> [-- 额外参数]` 录，自动切成 `clips/<镜头>__<片段>.mp4` 并删原始 AVI；`sheet.py` 抽帧看。约定在 `_tasks/promo/CREW.md`。
- 剪辑：`_tasks/promo/edit/edl.py`（剪辑表 + 配乐排布，片名 TITLE / CTA 在最上面）→ `python build.py [--draft] [--short]`；`review.py` 按时间线抽帧检查。ffmpeg 用 imageio_ffmpeg 自带的。

**坑**
- `-s` 脚本里别 preload 游戏脚本（全局类名还没登记，会把 main.gd 连带编坏），运行时 load。
- 自检档境界在 `setup_profile()` 里设不住，要在 `run()` 里 `set_realm()`；但主城星球的境界锁看存档境界（`Profile.data()["realm"]`）。
- 技能脚本 / 雷劫自己每帧写机位的地方，外部机位要后置节点压回去（`shots/f_camlate.gd`、`b_trib2.gd` 的做法）。
- 肩侧法诀诀盘不是主角子节点，特写里很占画面，拍英雄 / 传承加 `--no-fajue`。
- rec.py 排队是抢占式不是先到先得：八组并行时单个任务等过一两个小时；显卡（1050 Ti）3 路就满。下次并行拍别超过 3~4 组，或先把排队改成先到先得。
- 无界面空跑（`--headless --fixed-fps 60 -s <镜头脚本> -- --qa-promo`）几十秒能验完镜头逻辑，不占录制位。

**没解决 / 要用户定的**：游戏没有正式名字（片名占位「修仙」）；配乐只能用游戏里三首现成 BGM（当时生成音乐的服务没连上）；金刚佛掌掌心的「卍」纹对外投放前要确认；法诀画面是全拥有状态拍的。

相关：[[xiuxian-godot-workflow]] [[qa-test-harness]] [[generated-audio]] [[concurrent-writers-check]]
