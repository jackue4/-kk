---
name: city-boss-shibuya
description: 12-09 涩谷 Boss 战「晶渊巨像」（scripts/city_boss/）：用户原话、定下的取舍（不做弹反、不加按键、镜头拉远、站地上、拆城）、自检和没做的；**同晚通用部分抽成 boss_kit（做新 Boss 用它）、特效第二版（波要读得出是圆柱）**
metadata:
  node_type: memory
  type: project
  originSessionId: 2dfed72f-3505-4d72-8a0d-ad8407a5a115
  modified: 2026-12-09T10:23:11.418Z
---

12-09 用户要在涩谷做一个 3A 式 Boss 战（参考战神 / Relink 路西法战视频）：**弹反不做、不要新增按键**、Boss 从 miniw_assets 找、要有压迫感、**打 Boss 时镜头拉远**、技能帅气有操作、多做空战特性、特效参考视频（硬边霓虹预警圈、天降光柱、地裂晶刺、紫焰巨环、暗紫天）。

做法：晶石巨像放大到 34 米，三阶（破城 / 裂空 / 暴走 + 大招晶渊崩界要飞上去打碎四根界钉），文件全在 `scripts/city_boss/` + `shaders/city_boss/`，设计 / 自检 / 没做的在 `_tasks/city_boss/DESIGN.md`。接入只动了 main.gd 两处、audio_director 一处。

**同晚第一轮试玩被打回**：「boss 是浮空的，攻击没场景破坏，撞到场景也不破坏」→ 各阶都站地上（贴地每帧按脚底）、压城坠击改成一跳、加 `cb_wreck.gd` 拆城（身子 / 手 / 冲击环 / 晶刺 / 光柱 → 排队限时的楼体爆破）。

**Why:** 用户对巨型 Boss 的期待是「重、踩在城里、一路拆」，不是飘着打特效。
**How to apply:** 以后的大 Boss 默认站地上、离地只给明确的跳跃动作；招式和身体都要和场景破坏挂钩，走关卡公开的破坏接口并限时排队。镜头锁定点的仰角要封顶（人在地上看 40 米高的胸口会把镜头仰进地底、贴在主角背上）。

**同晚第二轮**（用户：「做的很好兄弟」，但「特效不是很精致，发出来的波是一个椭圆形，不是圆柱的效果，圆柱波的特效也不是很好看」+「未来可能还会开发其它 boss，通用模块做成接口」）：
通用部分抽成 **boss_kit**（`scripts/boss_kit/` bk_boss / bk_director / bk_fx / bk_hud / bk_part / bk_wreck + `shaders/boss_kit/`），涩谷 Boss 只剩两个子类；做新 Boss 先读 `_tasks/boss_kit/README.md`。
特效改法：圆柱波 = 实心判定带 + 上面一圈连成片的火舌 + 侧边白边 / 内壁压暗 + 墙脚尖齿环；横扫预警 = 竖速度线往上长（竖肋 + 横线成了鸟笼，被我自己否了）；光柱白芯只占四分之一；晶体发光按档往上提、不混白。
改 Boss 特效先跑小样 `_tasks/boss_kit/fx_lab.gd`（几秒出图），别每次跑整场自检。

**Why:** 镜头在人身后 20 米、高 7 米，几十米外的矮环就是扁椭圆；要读出体积得有高度 + 侧边白边 + 内外明暗。
**How to apply:** 新 Boss 一律 extends boss_kit 的基类、特效走 BkFx（换 fx_palette）；地面波 / 环类特效都要给竖向的体积（火舌 / 速度线），别只画一道带子。

**12-10 用户：「boss 还是没有站到地面上，还是浮空的」**（前一晚我报过「站在地上」）：真浮空 6 米 —— 脚底按模型包围盒底算，包围盒是缓存姿势烘的、比真脚底低 0.7 模型单位；贴地和自检用同一个错的假设，所以自检一直通过。改成按蒙皮量脚骨 / 脚趾顶点的真脚底（bk_boss._calib_feet），加 `--cb-test=ground`（量蒙皮网格真实最低点）。

**Why:** 用户第二次说浮空我才发现自检是自洽地错的。
**How to apply:** 「看起来对不对」这类问题，自检要量画出来的东西本身（蒙皮顶点 / 截图），不能拿实现里的估算值验实现；新 Boss 先跑 ground 式检查。

**12-10 用户：「相机老自动往下拉，看起来是自动索敌的问题」**：远景锁定停手 0.45 秒后连俯仰一起拉向 Boss 胸口（瞄准点还被夹得贴近主角）→ 抬头看巨像被拽下、飞上去被往下按。改成 camera_rig `lock_pitch_free`：只自动转左右，Boss 整段（frame_span 小腿~头顶）出画才推回框边；自检 `--cb-test=cam`。

试玩 `res://scripts/city_boss/boss_test.tscn -- --max-lv`；自检 `--cb-test[=all|moves|die]`。涩谷关卡（scripts/city/）归另一个会话，只调它的接口；涩谷是 1920 米循环世界，Boss 接了 `wrapped` 信号。相关：[[tokyo-recreation]]、[[duel-camera-stability]]、[[no-skill-camera-cuts]]。
