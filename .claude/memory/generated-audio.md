---
name: generated-audio
description: 游戏音效 / 背景音乐是 image-gen MCP 生成的：文件在哪、怎么重新生成 / 下载、怎么接进游戏、自检和静音约定
metadata:
  type: reference
---

2026-11-20 用户要求「使用 MCP 生成服务，为整个游戏生成并接入打斗、升级、技能等音效，以及背景音乐」，并交代服务不可用要明说、不能谎称已生成。
那次服务可用：`generate_sound_effects`（elevenlabs-sound，1~4 秒的一条约 5 秒出结果，128 kbps mp3）出了 29 条，
`generate_bgm`（model 传 `elevenlabs-music` 才能指定时长；默认的 suno 自己定长度）出了 3 首 70~80 秒的。本机没有 ffmpeg，所以直接用 mp3。

- 文件：`assets/audio/sfx/*.mp3`、`assets/audio/bgm/{hub,explore,battle}.mp3`（2026-11-21 已入库）；提示词表和 request_id 在 `_tasks/audio_gen/prompts.md`。
  生成服务给的下载链接带签名和访问密钥编号、7 天过期：**不要写进仓库**（我一开始记在 batch*.txt / fetch.py 里，提交前删了）。提示词只写声音本身，不带项目 / 用户信息。
- 接法：`scripts/sfx.gd` 的 `GEN` 名单——同名的占位合成音被生成的文件盖掉，全游戏原有的 `Sfx.play(...)` 调用点不用动；`GAIN` 是按峰值对齐的音量校正。
  `scripts/audio_director.gd`（main.gd 里挂的 AudioDirector 节点）管背景音乐换曲和「看状态边沿」放的事件音效（升级、突破、剑诀、飞剑阵、拾取、落雷……）。
- **自检 / 演示默认不放背景音乐**（命令行有自检参数时 `Profile.test_mode()` 为真；隐藏窗口里跑自检不该出声），要听加 `--bgm`；
  我自己跑隐藏自检一律加引擎参数 `--audio-driver Dummy`（不经过声卡，音量表照样能量）。
- 自检：`-- --audio-test --bgm`（每个文件的时长 / 峰值、换曲、事件触发计数）。我听不到声音，只能量峰值和触发——**音色好不好要用户自己听**。
- 网页包因此大了约 4.4 MB（音乐 3.5 MB）。

**2026-11-21 手机上一点声音都没有（已修）：** 根因是 audio_director.gd 在运行时 `AudioServer.add_bus()` 建「音乐」总线。
网页版（单线程导出，默认「采样播放」）运行时加总线时，浏览器那边的 JS 会把新总线插到主总线前面（`Bus.move` 用 `splice(toIndex-1)`），
随后「发送到 Master」把主总线接到了新总线上，两条总线接成一个圈、不再连扬声器 → 网页版所有声音全哑；桌面版走 C++ 混音不受影响，所以原生自检全过。
**规矩：音频总线一律写在 `res://default_bus_layout.tres`，运行时不要 add_bus / move_bus。**
网页版里 Godot 的音频总线电平表读不到东西（采样播放不经过 C++ 混音，永远 -200 dB），要量真实出声用 `_tasks/web_probe/audio_probe.py`：
无界面 Edge、触屏模拟、按真机规矩要手势，在页面里把连到扬声器的节点改接 AnalyserNode，每 3 秒报一次实际输出音量；末尾放一个测试音确认探针本身是好的。
网页版开机只把 29 条音效预先注册成采样（约 0.5 秒，在载入幕布后面）。
**背景音乐必须流式播放（2026-11-24）：** 网页版的「采样播放」把整段音频解成 48 kHz 立体声浮点波形放在 AudioBuffer 里（70 秒的曲子 = 25.6 MB），
而且每次播放 / 循环 / 换曲，引擎的 JS 还要再整段复制一份——三首曲子开机就占 106 MB，之后越玩越多，是手机上页面被杀掉重载的主因（见 [[web-memory-budget]]）。
现在 audio_director.gd 的两个音乐播放器 `playback_type = AudioServer.PLAYBACK_TYPE_STREAM`，`_preregister()` 只注册音效；
`--bgm-sample` 是回到老做法的对比开关。流式下无界面 Edge 实测能出声（约 −30 dB）、58 秒 0 次断音；真机上没听过。
苹果手机：网页里的 Web Audio 受静音拨片管，拨到静音就听不到——没改（要改是 `navigator.audioSession.type = "playback"`，会无视静音键、打断别的应用放的音乐，要用户定）。

