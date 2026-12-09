# 修仙游戏 —— agent 入口

手机优先的 3D 方块修仙动作游戏（Godot 4.7.2，GDScript）。桌面端 Forward+，网页 / 手机端 gl_compatibility，部署为网页版 + Windows 局域网包。
调性：「异次元学院战斗风」——明亮高饱和的漫画 / 赛璐璐画面、TSB 式格斗、空战飞剑、上古传承（果实式变身技能）。

## 动手前必读

1. `docs/00_README.md` —— 文档索引，按你的任务类型挑着读。
2. `docs/08_协作约定.md` —— **一定要读**：好几个 agent 同时在改这份源码，里面是防止互相覆盖、把项目改到编译不过的规矩。

## 十条硬规矩（细节见 docs）

1. 主干分支是 `raid-block-world`，不是 `main`。动手前 `git status` 看清楚哪些改动不是你的。
2. 新建文件前确认路径不存在；发现别人正在改的文件就别碰，告诉负责人。
3. 任何时刻落盘的脚本都要能编译：改完立刻语法检查。自检脚本在 main.gd 里用 `load()` 不用 `preload()`。
4. 新脚本不加 `class_name`，用 `const X := preload(...)`；`:=` 推断成 Variant 会编译失败，类型写明确；LF 行尾。
5. 新功能尽量放自己的新文件 / 目录，走注册点接入；改共用大文件（main.gd、raid_manager.gd、player.gd、hud.gd）只做定点替换。
6. 不要直接读 `_shots/*.png`，看 `_shots/preview/*.jpg`。
7. 画面改动桌面档 + 网页档（`--rendering-method gl_compatibility`）都要截图看；手机尺寸也要看。
8. 界面走「晴空漫画」套件（`scripts/vivid/`，skill `vivid-ui`）；特效走动漫渲染风、先复用现成效果；不要全屏闪白；聚气 / 突破 / 觉醒只用空间波动。
9. 部署、推送、发包、提交别人的改动 —— 没有负责人明确授权都不做。
10. 做完把游戏窗口开起来给人试玩，汇报改了哪些文件、跑了哪些自检、截图、没做完的。

## 常用命令（负责人本机路径，同事按自己的 Godot 位置改）

Godot：`D:\ugc-ai\tools\godot\Godot_v4.7.2-stable_win64.exe`（控制台版 `..._console.exe`）。

```powershell
& "D:\ugc-ai\tools\godot\Godot_v4.7.2-stable_win64_console.exe" --headless --path . --check-only -s res://scripts/<文件>.gd
```
```powershell
& "D:\ugc-ai\tools\godot\Godot_v4.7.2-stable_win64_console.exe" --headless --path . --import
```
```powershell
Start-Process "D:\ugc-ai\tools\godot\Godot_v4.7.2-stable_win64.exe" -ArgumentList '--path','D:/GodotProjects/修仙游戏'
```

自检开关（`-- --xxx`）、隐藏窗口截图（`_tasks/trailer/run_hidden.py`）等见 `docs/06_测试自检与调试.md`。

## 项目 skill

- `inherit-forge` —— 做 / 改一枚上古传承（果实技能）的完整流水线。
- `vivid-ui` —— 照晴空漫画规范做 / 改任何界面。
- `xiuxian-dev` —— 在这个项目里做任何功能 / 修 bug 的标准流程（读什么、怎么验、怎么交付）。
