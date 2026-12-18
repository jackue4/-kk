---
name: art-request-list
description: 12-08 给美术的换图需求单（67 张 + 传承技能键 232）：哪些还是程序画的占位、交付文件名约定、收到图后去哪接；用户还没定游戏名和触屏按钮交法
metadata:
  type: project
---

2026-12-08 用户：「你觉得现在还有哪些资源，需要生成图片才可以，你列给我，我让美术做图片，然后你替换」。
清单 `_tasks/art_requests/美术需求清单.md`（含每组的程序接入点），给美术的网页 https://claude.ai/artifact/QuQYNtqnjZArRYYeowo8FZ（源 `_tasks/art_requests/page/`，`gen_brief.py` 一份数据同时出网页和 md）。

**Why:** 晴空漫画换皮后，触屏按钮（一个字）、法诀法术 / 心法 / 残谱（代码画，和用户给的修饰图标不统一）、境界徽章、网页图标和启动页（还是 Godot 默认）、灵石 / 战力、坊市分类、备战空槽都还是占位。

**How to apply:** 美术按清单文件名交 zip（assets/ui/touch/、assets/fajue/drops/<id>.png 覆盖、assets/ui/realm/realm_1..8、assets/ui/app/、assets/ui/currency/、assets/ui/shop/、assets/ui/slot/）→ 照 md 里「程序接入点」接，原则是「有图画图、没图退回原来的字 / 程序图」。
开画前要用户定：**游戏名**（Logo / App 图标）；触屏按钮我建议**只画图标本体**（圆底、冷却扫圈、觉醒变色程序画）。传承技能键 29 枚 × 8 先做 4 枚示范（化龙 / 金刚佛掌 / 雷神宙斯 / 熔岩崩拳）。修饰 23 张、主城入口、传承卡、物品图标不用画（[[celestial-icons]] [[hub-entry-icons]] [[vivid-comic-ui]]）。

**12-08 晚用户定整体美术风格**：「我想做现在的二次元漫画，超能学院（里面都是异世界带有异能的玩家格斗）风格，跟现在ui风格类似」→ 清单开头加了「整体美术风格」一节（墨色粗描边、高饱和主色板、赛璐璐 2–3 阶硬阴影、徽章 / 亚克力质感、异能颜色记号、Q 版方块人比例、不要古风水墨 / 写实 / 糊光）。以后出图、做特效和界面都按这个口径，修仙词只当异能体系名字。

**12-09 用户补了三张设计稿参考**（小红书公开分享的：角色试用页 / 签到奖励页黑白稿 + 上色稿 / 漫画情绪板），裁好放在 `page/ref_trial.jpg` `ref_gift.jpg` `ref_mood.jpg`，gen_brief.py 的 REFS 表，网页「设计稿参考」一节紧跟整体风格。口径：只借画法和气质，不照抄内容；黑底霓虹那半边不要。

**2026-12-09 下午美术全量交付已接入并上线（gh-pages `1ddb4dd`）**：触屏键 / 武器 / 四枚示范传承技能键、境界徽章、灵石 / 坊市分类 / 备战空槽、法诀法术 + 心法图、Logo / App 图标。接入点和核对见 `_tasks/deploy_records/gh-pages_1ddb4dd_from_db12526.txt`；走查 `--art-test [--touch]`（scripts/art_selftest.gd）。
- 键上只有默认字时才换图，临时字（脱 / 瞬 / 掷 / 秒数 / 锁）照旧写字
- `_tasks/fajue/icons/bake_icons.gd` 重跑会把 assets/fajue/drops 的美术图盖回占位，别跑
- 载入页 Logo 用 TextureRect（画布上 draw_texture_rect 画成白块）
- 还没做：其余 25 枚传承的技能键图
- 12-09 用户「改，先迁存档」：工程名已改成「超能学院」（0a996c1），桌面存档由 autoload SaveMigrate 开机从 app_userdata/修仙3C测试 拷到 app_userdata/超能学院（老目录留着）；网页存档不受影响
