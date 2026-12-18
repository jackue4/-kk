---
name: insight-orb-fx
description: 杀怪心得光点飞到主角身上 + 头顶「心得 +N」+ 信息牌数字滚动（2026-11-20 夜，用户要求）：在哪、怎么接、手机档怎么验
metadata:
  type: project
---

**2026-12-04 起修为丹 / 打坐 / 回春丹全删，杀怪当场涨修为（KILL_BASE 18），本文件讲丹 / 打坐的部分已作废**：见 [[kill-xp-no-pills]]

2026-11-20 夜用户原话：「杀怪后获得的心得，要有一个小特效飞到玩家身上，然后有个对应的数值增加表现」，并要求验证手机档效果和性能。

- `scripts/insight_fx.gd`（raid_manager 的子节点）：怪倒下处冒光点（Vfx 现成的特效面片着色器：十字星芒 + 针形拖尾，不新编着色器），
  先往上弹再追到胸口；追的速度 = 基础 + 主角自己的速度，再按「剩下距离 ÷ 剩下时间」托底，1.4 秒内一定到（主角在遁光里飞、百米外分到的也一样）。
  到了：胸口细线环（往镜头挪 0.6 米，不然被身子挡住）+ 头顶「心得 +N」（0.25 秒内的合成一行；字号 46 / 描边 12 和别处飘字共用字形缓存，放大 1.5 倍）。
  普通怪 1 颗天青色，精英 3 颗、首领 / 修士 5 颗金色。光点 / 飘字都走池子，一个 _process 推完。
- 结算只认 `raid_manager.insight`（杀怪那一刻就记上）；信息牌显示 `insight_shown`（光点到了才加，`_sync_shown` 每帧兜底）。
  `add_insight(lv, k, from, kind)` 给了 from 才放光点；结算后（`running == false`）不再记心得也不放光点。
- 信息牌（`raid_hud.gd`）：数字滚着追上去，纸条下沿冒「心得 +N」小字——**必须挂在 `_root` 下**（拿主题里的随包字体；直接挂 CanvasLayer 在网页 / 手机上是方块字）。
  手机界面小样页的假 raid_manager（`_tasks/ui_kit/mock_raid.gd`）也加了 `insight_shown`。
- 自检：`-- --raid-shot --raid-pace --pace-insight [--touch]`（手机档配 `--resolution 1701x900 --rendering-method gl_compatibility --disable-vsync`），
  约 1 分钟，打印 `[insight]` 和 PASS / FAIL，截图 `raid_ins_1_fly` / `raid_ins_2_float`。2026-11-20 手机档结果：光点 0.55 秒开始到、0.73 秒全到，
  60 米/秒横飞 + 80 米外分到的 1.44 秒全到、0 颗超时；十颗在飞时渲染 + 显卡差 -0.1 ms（量不出），12 颗的逻辑每帧 0.069 ms。没在真手机上量过。
- 改这块之前我先让五个方向的审查代理 + 每条两个反驳者过了一遍草稿（22 条成立，见 `_tasks/backup_20261120_insightfx/` 旁的备份）。

相关：[[progression-framework]] [[raid-ai-tuning]] [[paper-xianxia-ui]] [[mobile-fullscreen-shader-cost]]
