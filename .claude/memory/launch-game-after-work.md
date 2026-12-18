---
name: launch-game-after-work
description: 修仙游戏每次改完都要把游戏窗口启动起来给用户试玩（不只是跑隐藏自检）
metadata:
  node_type: memory
  type: feedback
  originSessionId: cf1b92ce-8f20-4822-ab3f-d62e3409a2fb
  modified: 2026-11-19T08:42:44.479Z
---

2026-11-19 用户明确要求：「每次做完后，都需要启动游戏」。

**Why:** 用户是自己上手玩来验收的；我只跑隐藏窗口的自检、发截图，他还得自己去开游戏。

**How to apply:** 每轮改动收尾时（编译检查 / 自检之后）用 PowerShell 的 Start-Process 启动
`D:/ugc-ai/tools/godot/Godot_v4.7.2-stable_win64.exe`，参数 `--path D:/GodotProjects/修仙游戏`，把游戏窗口开起来。
先用 `Get-CimInstance Win32_Process -Filter "Name like 'Godot%'"` 看这个项目是不是已经开着：
已经开着的是旧脚本，告诉用户需要关掉重开（不要替他杀进程，见 [[xiuxian-godot-workflow]]）；别的项目的 Godot 进程不要动。
