# toon-vfx：漫画风特效 skill（给 Claude Code 用）

## 安装

把整个 `toon-vfx` 文件夹放到下面任一位置，Claude Code 会自动发现：
- 只给某个项目用：`<你的项目>/.claude/skills/toon-vfx/`
- 所有项目都能用：`~/.claude/skills/toon-vfx/`（Windows：`C:\Users\<你>\.claude\skills\toon-vfx\`）

然后对 Claude 说「用漫画风给这个技能做个特效」「这个刀光太丑了，改成动漫渲染风」之类的话就会用上；也可以直接输入 `/toon-vfx`。

## 里面有什么

- `SKILL.md`：入口（Claude 先读这个）。
- `references/`：风格规矩、压迫感 / 镜头、配方、手机网页的坑、验收清单。人也可以直接读，就是一份特效规范。
- `kit/`：拷进 Godot 4 项目（建议放在 `res://toon_vfx/`）就能用的着色器 + `ToonFx` 工具箱 + 演示场景。
  运行 `res://toon_vfx/demo/toon_fx_demo.tscn`，按 1~6 看样板。
- `tools/film_sheet.py`：把逐帧截图拼成总览图（需要 `pip install pillow`）。
- `examples/`：演示场景两种渲染器下的逐帧总览，大概是什么样子先看这两张。

在 Godot 4.7 上测过（Forward+ 和 Compatibility 都跑过，特效播完节点全部回收）。4.2 以上应该都能用。
