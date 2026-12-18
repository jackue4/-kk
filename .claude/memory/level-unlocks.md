---
name: level-unlocks
description: 2026-12-02 按等级开放（技能 / 系统随等级解锁 + 开放卡 + 第一次用的引导）：用户四个拍板、开放表在哪、怎么门控、测试模式全开、开放卡版式（一层一页）、自检 --unlock-test / 试玩 --new-player、上线记录、没做的
metadata:
  node_type: memory
  type: project
  originSessionId: c5b08265-9620-4df5-aca7-1eba7c74b75f
  modified: 2026-12-02T02:32:28.865Z
---

2026-12-02 用户：「将现在的一些功能，技能随着等级开放……让玩家每次升级都有新体验，一步一步学习游戏中的内容」「注意手机端上的交互，跟教学说明」。
拍板：**B**（炼气 / 筑基也空战但只能低空，对波和高空留到结丹）、传承「抽得到、境界够才能用」、新号化龙**试用一次**当钩子、主城没开的入口**藏起来**（下一档的压暗带锁当预告）。

- 表 + 存档：`scripts/unlocks.gd`（LIST 按总等级 lv；`Unl.has(id)` 只认存档等级）；界面：`scripts/unlock_ui.gd`（主城开放卡 + 关卡里的引导圈 / 横条）；设计 `_tasks/unlock/DESIGN.md`。
- **测试模式（命令行带任何 -- 参数）默认全开**，老自检不受影响；`--unlock-test` 照常门控，`--unlock-lv=N` 强制等级。新加门控点照这个规矩，别直接读 realm_idx。
- 老存档第一次读到当成全看过 / 全用过；新号（没打过、Lv1）从「初入仙途」开始。
- 自检 `-- --unlock-test [--touch]`（unlock_selftest.gd，40 / 手机 41 项）；想从头试新手流程：`-- --new-player`（全新测试存档、照常门控、不跑自检）。
- **开放卡版式（同日下午用户嫌「信息太多、满屏、没布局、手机没法看」后定的）**：一层一页、居中墨玉卡片（宽 ≤ 1080、四周留白）、
  「新神通」大卡一行最多三张 +「也开放了」一行一个小标签、说明按标点截到 27 字以内、字 ≥ 21 号。别再把多层的东西摊在一屏里。
- 上线：gh-pages `1e47e2d`（按等级开放）→ `bbae67b`（开放卡改版），整包 = 7bef15f + 功法掉落 + 地形重构工作区版 + 这次；记录 `_tasks/deploy_records/gh-pages_unlock_from_7bef15f_plus_worktree.md`。源码没提交。

**Why:** 用户要每升一层都有新东西、玩家一步步学会。

**How to apply:** 新功能 / 新操作上线要想清楚放在哪一层，加进 LIST（有触屏按钮的写 btn + tip）；新文字部署前跑补字。
没做：元婴两条命、灵宠；凡 / 灵 / 玄阶没有能玩的传承（只有佛掌天阶、化龙神阶）→ 炼气三层到元婴之间果键是锁着的；炼虚以后没开放内容。

相关：[[inherit-system]] [[tsb-pvp-rework]] [[fajue-spell-build]] [[mobile-first-block-style]] [[progression-framework]]
