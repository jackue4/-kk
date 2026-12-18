---
name: load-veil
description: 12-03 通用载入页 scripts/load_veil.gd（图鉴同款星空 + 题名 + 进度线）：法诀 / 启灵已接；以后要搭 3D 舞台的新页一律先盖它再分帧搭
metadata:
  node_type: memory
  type: project
  originSessionId: 5f08b200-8b54-4787-82f6-e7492da5c2f9
  modified: 2026-12-03T10:28:39.782Z
---

2026-12-03 用户原话：「现在进入法诀，启灵的界面，都会卡加载，需要加载的情况，我希望你跟图鉴界面一样，有一个loading的界面，避免卡顿」。

**Why:** 他嫌进页那一下冻住的画面（网页上法诀试诀台要搭 6~7 秒）；图鉴的载入页他认可。

**How to apply:**
- `scripts/load_veil.gd`：`LoadVeil.make(页, "题名", "副字")` → 设 `progress` 0~1 → 搭好调 `finish()`（至少盖 0.5 秒、淡出后自删、发 `gone`）。背景是图鉴的 `shaders/codex_present.gdshader`（scene_k = 0）。
- 关键是**页的 _ready 里别当帧搭重东西**：先盖载入页，`await process_frame` 两帧后再搭，搭完再真画几帧（网页现编着色器）才 finish。法诀 `fj_page._build_stage`（`built` 标志）、启灵 `page_draw3d.enter`（按钮先藏，`gone` 后升上来）。
- 自检：`--fj-show=page` 拍 `fj_page_00_loading`；`fix2_run.sh desk|mob drawidle` 有两条载入页断言。线上 `8a593e6`（叠包，记录 `_tasks/deploy_records/gh-pages_8a593e6_from_9425145.txt`）。源码没提交。

相关：[[codex-book-3d]] [[draw-3d-stage]] [[fajue-spell-build]] [[web-mobile-deploy]]
