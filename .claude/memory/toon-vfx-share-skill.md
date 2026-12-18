---
name: toon-vfx-share-skill
description: 2026-12-03 把项目的漫画风特效做法打包成可外发的 skill「toon-vfx」（给同事用），在 _tasks/skill_share/，含独立 kit 和 zip
metadata:
  node_type: memory
  type: project
  originSessionId: d216e502-af62-476e-bb34-5639c2fada9c
  modified: 2026-12-03T09:32:41.052Z
---

2026-12-03 用户要「把漫画风特效的制作方式总结成一个 skill，发给同事用」。产物在 `_tasks/skill_share/toon-vfx/`（+ `toon-vfx.zip`），**不依赖本项目代码**：
SKILL.md + references（style / impact / recipes / tech / review）+ `kit/`（去项目化的着色器：toon_flow、toon_drop、toon_puff、toon_slash、air_tear、space_wave、toon_solid、toon_outline、manga_frame；`ToonFx` / `ToonSpray` 工具箱；演示场景 `--toon-shots=<dir>` 截图）+ `tools/film_sheet.py` + examples 两张总览。
没有装进本项目的 `.claude/skills/`（本项目继续用 [[inherit-forge-skill]] 和 `_tasks/vfx/传承特效手册.md`）。

**Why:** 规矩来自 [[inherit-anime-vfx]] [[anime-style-inherit-vfx]] [[inherit-vfx-playbook]] [[no-flashing-screen-filters]]；以后这些规矩有更新时，外发版要不要同步由用户决定。

**How to apply:** 改了项目里的风格规矩、用户又提到同事 / 外发版时，记得 kit 是独立副本，要同步改并在临时 Godot 工程里重跑演示（两档渲染器）再重新打 zip。
测试时踩到并写进 tech.md 的坑：没 set 过的 shader uniform 不能 tween、`Basis.scaled()` 是世界轴、meta 名不能带 `.`。
