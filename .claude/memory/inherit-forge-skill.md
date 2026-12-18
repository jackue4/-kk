---
name: inherit-forge-skill
description: 2026-12-02 用户要「把水果技能的制作套路封装成 skill、批量生成水果传承」→ 项目 skill .claude/skills/inherit-forge + 约定文件夹自动登记 + 脚手架 new_inherit.py；新传承一枚一个文件夹、不碰共用文件
metadata:
  node_type: memory
  type: project
  originSessionId: 63ceacef-5f49-4a48-9400-2db2f6b9439b
  modified: 2026-12-02T07:14:27.689Z
---

2026-12-02 用户：「如何将水果技能的制作套路封装成一个skill，我需要让你批量的生成水果传承」。

**Why:** 化龙 / 金刚佛掌之后还有 46 枚名录传承没有招式；要能多个会话并行各做一枚，不互相踩共用文件。

**How to apply:**
- Skill：`.claude/skills/inherit-forge/`（SKILL.md 流程 + `references/framework.md` 接口 / 数值 / 坑 + `references/quality-bar.md` 用户原话和验收清单 + `scripts/new_inherit.py` 脚手架）。做 / 改传承先用它。
- 约定：`scripts/inherit/<id>/{def,kit,poses,look,walk}_<id>.gd`，名录 def 留空 → `scripts/inherit/inherit_registry.gd` 自动登记：
  `inherit_defs.get_def` 按约定路径找、`combat_poses._all_packs()`、`hero_fx._all_kits()`（号段 `inherit_defs.fx_range` = 1000 + 30 × 名录下标）、
  tsb_show 按 walk 的 TAGS 自动跑、`font_title_patch.py` 自动扫 `scripts/inherit/*/def_*|kit_*.gd`。化龙 / 佛掌仍是手写登记（不动）。
- `python -I .claude/skills/inherit-forge/scripts/new_inherit.py --list | <id> [--force] [--dry]`：骨架立刻可玩（四招一圈判定 + 冲击波、觉醒 R 终结），走查 `<前缀>_e,_z,_q,_r,_aw,_end`。
  12-02 拿玄铁奔雷拳干跑过：9 PASS / 0 SCRIPT ERROR，之后删掉了（没留占位传承）；化龙 + 佛掌回归 18 PASS / 0 FAIL。
- 坑：const DEF 里调 `darkened()` 之类 check_load / --check-only 都查不出、吃的时候 kit 换不上 —— 走查是唯一可靠的检查；木桩在约 9 米外，walk 里先 `_park(4.0)`。
- 品阶伤害折扣（神 100 / 天 90 / 玄 80 / 灵 70 / 凡 60%）是我定的起点，用户没拍板。
- 这几处共用文件的改动（inherit_defs / combat_poses / hero_fx / tsb_show / font_title_patch）当天没部署、没提交。

相关：[[inherit-system]] [[fruit-dragon]] [[inherit-fozhang]] [[inherit-vfx-playbook]] [[web-mobile-deploy]]
