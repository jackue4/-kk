---
name: team-docs
description: 2026-12-09 给同事 / 同事 agent 的项目文档：根目录 CLAUDE.md + docs/00~09 + skill xiuxian-dev / vivid-ui；做完专项要回写 docs
metadata:
  node_type: memory
  type: project
  originSessionId: 09fbafc5-255f-4003-8ade-b9630c26f25c
  modified: 2026-12-09T07:01:40.142Z
---

2026-12-09 用户要把项目规范整理成文档，方便同事和同事的 agent 协同开发。已建（未提交）：
- `CLAUDE.md`（入口、十条硬规矩）、`docs/00_README.md` 索引、01 架构、02 玩法系统、03 战斗数值、04 技能设计、05 美术规范、06 测试自检、07 构建部署性能、08 协作约定、09 踩坑清单。
- 项目 skill：`.claude/skills/xiuxian-dev`（通用开发流程）、`vivid-ui`（界面）；`inherit-forge` 同日更新（49 枚、雷神例外、部署要授权）。
- 同事 agent 默认不部署 / 不推送 / 不提交别人的改动（我自己的「每次部署」规矩只对负责人会话）。

**Why:** 同事的 agent 看不到 memory，结论只留在这里就断了。
**How to apply:** 以后做完一个专项，除了写 memory，也把结论回写到对应 docs 小节 / `_tasks/<专项>/DESIGN.md`；新自检开关补 docs/06，新坑补 docs/09。

相关：[[concurrent-writers-check]] [[inherit-forge-skill]] [[vivid-comic-ui]]
