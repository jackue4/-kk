---
name: concurrent-writers-check
description: 修仙游戏项目里可能有另一个代理同时在改文件；新建 / 覆盖文件前先看它是否已存在、最近有没有别人动过
metadata:
  node_type: memory
  type: feedback
  originSessionId: cf1b92ce-8f20-4822-ab3f-d62e3409a2fb
  modified: 2026-11-20T05:45:59.619Z
---

2026-11-19 晚，用户把「打磨结婴进阶动画」同时交给了我和另一个写入方（不在我能看到的 Claude 会话列表里，身份不明）。
我没检查就用 Write 新建 `scripts/yuanying_cine.gd`，把对方刚写的同名文件覆盖了（未进 git，无法恢复）。
用户先说「让他接管」，随后更正：「我刚才说错了。由你继续接管，接着做。」—— 结婴 / 元婴进阶演出现在归我
（`yuanying_cine.gd`、`cine_sky / sword_qi / spirit_body / spirit_halo / space_ripple.gdshader`，
以及 `player.gd / tribulation.gd / raid_manager.gd / block_sky.gdshader` 里对方接进去的调用点，我沿用没重写）。

**Why:** 这个项目目录不是我独占的；Write 在工作目录里会直接覆盖已有文件，不会报错。两边同时改同一批文件会互相打架、把项目改到编译不过。

**How to apply:**
- 开始一个新任务、尤其是要新建文件之前，先 `git status --short` 加按修改时间列一下 `scripts/ shaders/ _tasks/`，看有没有不是我写的新文件或刚被改过的文件。
- 新建文件前确认目标路径不存在；存在而我没读过就先读，别直接 Write。
- 一旦发现有别人在同时改（文件「changed on disk」而不是我改的、出现陌生文件），立刻停写、把情况告诉用户、让他定谁继续；不要自己去「修」对方的半成品。
- 用户定了归谁就照办；归属以用户最后一次说的为准。接手前先确认对方已经停手（看文件修改时间有没有还在跳）。

2026-11-20 补充（事实）：这天用户自己同时开着另外两个改这个项目的会话（会话列表里的「修仙空战系统重构」「MCP 服务集成检查」，
当时在动 sword_manager / flying_sword / raid_mob / touch_controls）。表现是：我没碰过的文件 mtime 在跳、某个我改过的文件被提示
「changed on disk」、Python 整文件写回时偶发 `[Errno 22] Invalid argument`（重试即成）。可以用 `list_sessions` 看有没有同目录的会话在跑。
那次我没有停手，只是不再碰对方在改的那几个文件、并在收尾时告诉了用户 —— 这是我自己的处理，用户还没表态这样行不行。

相关：[[xiuxian-godot-workflow]]

2026-11-20 夜补充（事实）：用户交代「格斗专项会话正在提交并部署，保留其他会话修改、不自行提交或部署」。我的做法：先只读、把改动写在草稿目录，
等它的网页包导出完（`C:/Users/chenyahan/xian_web_export/index.pck` 的时间）且 `origin/gh-pages` 更新了才往项目里写（它中途改源码重导出过一次，等对了）；
git 一律用 `--no-optional-locks` 只读。期间「修仙空战系统重构」会话在改 raid_manager.gd（AI 队友那几段），我只用一次性的定点替换改不相交的几处，
改完核对双方的改动都在；它半路的 ally_selftest.gd 一度编译不过，我没碰，等它修好再跑自检。

2026-11-20 深夜补充（我自己踩的，别的会话也记了一笔）：多个会话共用这份源码时，**任何时刻落盘的脚本都要能编译**——
我新写的 `ally_selftest.gd` 有个类型推断错误，main.gd 又是 preload 它的，结果那几分钟 main.gd 整个编译不过，别的会话的自检也跟着挂。
之后的做法：① 新脚本一落盘马上 `Godot…console.exe --headless --path . --check-only -s res://scripts/<它>.gd`，再跑一次 `--quit-after 5` 看 main.gd；
② 自检 / 探针脚本在 main.gd 里一律用 `load()` 不用 `preload()`（写坏了不连累主流程）；
③ 反过来，别的会话的脚本也会有半路编译不过的时候（那晚是 camera_rig.gd）：我的隐藏自检会卡住不退——先看 `_shots/<前缀>_err.txt`，
是别人的文件就只停自己的测试进程（按命令行里的自检参数认）、等它改完再跑，不去动那个文件。

