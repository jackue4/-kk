---
name: touch-look-smoothing
description: 手机滑屏转镜头的插值平滑（camera_rig.gd 的 TOUCH_W / view_off）：yaw 当帧到位、只摊开画面朝向；量法、参数、网页调试钩子、别破坏的行为
metadata:
  type: project
---

2026-11-21 用户原话：「手机端滑动屏幕的时候，有点卡顿，没有插值过度，优化一下」，要求保持跟手、不明显延迟、停手不漂、和帧率无关，
保护单指转镜 / 双指捏合缩放和抬指续转 / 摇杆并用 / 键鼠转镜 / 锁定、打斗、传送的镜头交还。

**Why:** 以前触屏拖动当帧把 yaw / pitch 加到位，手指采样和画面帧对不齐（120 帧配 60Hz 触摸、掉帧时一帧收两次、网页整像素慢滑），
画面「这一帧不动、下一帧跳两格」。量出来改前：60 帧抖动 31%、120 帧 107%（每秒 59 帧停顿）、真实时间 62%。

**How to apply:**
- 做法在 `camera_rig.gd`：`touch_look(dyaw, dpitch)` 把这一下的转动记进 `_tl`，`_tl_tick` 按真实时间（÷ time_scale）把每步按梯形（TOUCH_W 28ms 快 ~ TOUCH_W_SLOW 50ms 慢，再卷 TOUCH_W2 14ms）播放，
  `view_off` = 还没播完的部分，`view_basis()` 画面用；**yaw / pitch 本身照旧当帧到位**（移动方向、锁定回正、各自检读的都是它）。鼠标不走这里。
  `cam.snap()` 不清 view_off（主城 / 择境门传送是 `snap(yaw + dy)`，滑到一半过门画面不跳）。
- 结果（同进程改前 / 改后交替）：60 帧 31% → 5%，120 帧 107% → 15%，真实时间 62% → 23%，停顿帧归零；平均多晚约 16~20ms（快滑）/ 30ms（慢滑）；停手后 ≤ 70ms 停稳、无过冲、总量和输入一分不差。
  网页（无界面 Edge 手机模拟、约 40 帧）：76% → 41%，停顿帧 10.4 → 2.8 / 秒。**真机没测过。**
- 量测工具在 `_tasks/touch_cam/`：`touch_look_probe.gd`（SceneTree 脚本，`-- --touch --tl-fixed N --tl-csv …`，配引擎参数 `--fixed-fps N`；不给就是真实时间，指标按引擎显示时钟算）、
  `analyze.py` 出表和曲线图、`touch_behave_probe.gd`（双指 / 抬指续转 / 摇杆 / 传送 / 锁定 / 慢动作 / 鼠标 8 项）、`web_touch_probe.py`（调试端口 9393，CDP 发真实触摸事件，**发送不能等确认**否则只有十几赫兹）+ `web_analyze.py`。
  对照开关：`CameraRig.touch_raw` / 命令行 `--touch-raw`；网页地址带 `?ttdbg` 时 `window.__ttraw = true` 切回改前，`window.__gdf` 每帧记 [时间, yaw, 画面偏航, pitch, 画面俯仰, 在转, zoom, 双指, 引擎帧间隔]。
  报告在 `_tasks/touch_cam/report/`。在隔离副本里跑自检要设 `APPDATA` 到别处（Godot 的 user:// 跟着它走），别动正式存档。
- 调参别只看一个帧率：W 33/17 在 120 帧更匀但多晚 8ms，25/12 在 120 帧不够匀。

相关：[[duel-camera-stability]] [[web-mobile-deploy]] [[mobile-first-block-style]] [[qa-test-harness]]
