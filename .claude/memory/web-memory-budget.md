---
name: web-memory-budget
description: 网页版（手机）内存：2026-11-24 查「玩着玩着回到 Godot 加载页、之后进不去」= 页面被浏览器杀掉重载；内存大头、已做的三项、量法 mem_probe.py、还剩的大块
metadata:
  type: project
---

2026-11-24 用户报：「手机端玩着玩着会突然切回到godot的加载页面，然后就一直进不去游戏了」。页面壳里没有任何自动刷新（没有 service worker、
没有版本检查），所以回到加载页 = 浏览器把页面杀掉重载，查下来是内存。**真机上没复现过**（桌面无界面 Edge 模拟手机不会被杀），结论是按量出来的内存推的。

**量法：** `python -I _tasks/web_probe/mem_probe.py <url> <日志> [秒] [端口 9421] [play|idle] [设备像素比]`——wasm 堆、JS 堆、AudioBuffer、
GL 贴图 / 缓冲（按格式、按尺寸、字库贴图按建的时刻）、浏览器渲染进程和显卡进程的专用内存、有没有重载 / 崩。
像素比传 2.5 才接近真机（960×432 的页面 = 2400×1080 的画布；默认 1 时文字贴图和帧缓冲都偏小）。预热在无界面 Edge 里要跑到 100 秒上下，量稳定值至少跑 160 秒。

**当时线上（96a278a）的账，主城、像素比 2.5、预热完：** wasm 堆 199 MB、AudioBuffer 127 MB、GL 贴图约 239 MB、GL 缓冲 135 MB、JS 堆约 100 MB；
渲染进程 ~660 MB、显卡进程 ~880 MB。而且每次背景音乐循环 / 换曲再新建一份 25.6 MB 的波形（6.5 分钟累计建了 483 MB）——「玩着玩着」就是它。

**已做的四项（2026-11-24 11:45 上线，gh-pages 8d3a622）：**
1. 背景音乐改流式播放、不再预先注册成采样（见 [[generated-audio]]）：AudioBuffer 127 → 20 MB，不再随循环增长。
2. 兼容渲染器的 2D 合批缓冲 `rendering/gl_compatibility/item_buffer_size` 16384 → 2048（注意名字：`rendering/2d/batching/item_buffer_size` 是 Forward+ 用的，改它没用）。
   每个 2D 画布（每个 CanvasLayer、每个带 2D 的 SubViewport）每帧占一块、三帧轮换、只增不减；默认 2 MB 一块，预热完有 64 块。改完 135 → 23 MB，界面不变（装不下自动接下一块）。
   project.godot 里写了；线上包里是直接改的 project.binary（`_tasks/web_mem/pck_patch.py --setting`）。
3. 主城牌匾 / 擂台匾 / 草原石碑的 Label3D 统一用 96 号出字（hub_hall.gd 的 `PLAQUE_FS`）：字号 ≥ 65 的字每种 (字体, 字号, 描边) 各占一套 1024² 字库贴图
   （显存一份 + 引擎里一份）。实测只省了 2 张——大头不在牌匾。
4. 引擎 JS（index.js）打了一处补丁：`Sample.getAudioBuffer()` 原来每放一次音效就把波形整段复制一份（打起来每秒四五次，335 秒累计建了 1100 多个 / 450 MB 的临时缓冲），
   改成直接返回原缓冲（Web Audio 允许多个播放节点共用）。工具 `python -I _tasks/web_mem/patch_index_js.py <index.js> [--check]`。
   **index.js 是导出模板生成的：整包导出以后补丁会丢，要重新打；平时叠包部署不动 index.js，补丁一直在。**

**改完的数（同一探针）：** 主城、像素比 2.5、预热完：AudioBuffer 127 → 20 MB、GL 缓冲 135 → 23 MB、渲染进程 ~660 → ~500 MB、显卡进程 ~880 → ~745 MB。
大世界（探针页 `--raid-shot --raid-pace --pace-min=4 --touch --bgm`，6 倍速连打 4 分钟，像素比 1）新旧同测：渲染进程开机 582 → 411 MB、95 秒后平均 698 → 591、最高 816 → 713；
显卡进程两版差不多（~605）。新版进程仍从 ~410 涨到 580~710 之间波动（JS 堆 50 → 100~160 MB，两版都有，没查是什么在涨），音效缓冲不再增长。
注意节奏自检偶尔会提前收场（主角被打死），比内存要看 [pace] 小结条数是不是一样。

**还剩的大块（没动，都是别的会话的东西，动之前要商量）：**
- 字库贴图还有约 20 张 1024²（开机就有 10 张，预热「文字」再加一批）：谁建的没查清，嫌疑是行楷 / 舒体的大字（题字、战斗字）和真机上放大 1.2 倍以后的界面大字。
- `CombatWord.prewarm()` 给每个常用战斗字留一个 SubViewport + 贴图：预热完多 86 张贴图、约 54 MB。
- 界面图集 RGBA8 没压缩：3600×720、1568×1600、1456×1472 等约 50 MB。
- 画布跟着手机原生分辨率（canvasResizePolicy 2，2400×1080）：全屏的帧缓冲每张 10 MB。
- wasm 堆预热后还是 199 MB（只涨不缩）。
- 大世界里连打几分钟 JS 堆从 50 涨到 100~160 MB（两版都有，没查；嫌疑是采样播放每放一次建的十几个 Web Audio 节点等回收）。
- pck 24 MB 在 GitHub Pages 上不压缩（wasm 压到 10 MB），缓存只有 10 分钟：页面被杀后重进可能要重新下三十多兆。

**How to apply:** 往网页版加音频别走「预先注册采样」（长音频一律流式）；加 SubViewport / CanvasLayer / 大字号 Label 前想想上面的账；
改完用 mem_probe 量一遍前后。相关：[[web-mobile-deploy]] [[mobile-fullscreen-shader-cost]] [[generated-audio]]
