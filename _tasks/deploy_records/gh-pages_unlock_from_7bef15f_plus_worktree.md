# gh-pages（2026-12-02 上午）按等级开放

- 整包导出（不是叠包），底 = 主干 7bef15f，叠上：
  1. 线上 aca9884 已有的「功法作为大世界掉落」工作区改动（fj_loot / fj_world / fj_card / fj_loot_test 新文件，fj_store / fj_page / fj_show、raid_manager / raid_pickup / raid_hud / raid_items / main，几个 .uid / .import），和 aca9884 那次是同一份（文件时间都早于那次部署）；
  2. 线上 0dbaa57 的地形重构（block_world.gd / raid_data.gd / ex/grid_world.gd 工作区版；地形会话 10:28 部署、最后改动 10:17，之后会话已停）；
  3. 这次的按等级开放：新文件 scripts/unlocks.gd、unlock_ui.gd、unlock_selftest.gd，改 kit_base / inherit/kit_inherit / air_melee / touch_controls / hud / fruit_layer / fajue/fj_caster / shen_shi / farm_plots / hub_hall / arena_duel / ex/meta_rank / ex/hero_select_ui；
  4. 字体：font_check --patch、font_brush_subset --write、font_title_patch --patch 重做的三个字体文件。
- 不含：别的会话没部署的东西（_tasks、launch.json、web_probe.py 等）。
- 部署副本 C:/Users/chenyahan/xian_dep_unlock（git worktree，拷了 .godot 导入缓存），导出到 C:/Users/chenyahan/xian_web_unlock（pck 45,919,484 字节，wasm 与线上一致）。
- 验证：副本里 check_all 257 个脚本 0 个载不进来；`--unlock-test` 无界面 35 项全过；本地网页包无界面 Edge 跑 `--unlock-test --touch` 36 项全过（唯一报错是自检截图在网页上存不了盘）、`--level-test mulan --touch` 见下。
- `--level-test mulan --touch`（地形会话那次用的）10 项全过。
- 推送：gh-pages `1e47e2d`（0dbaa57 之后，只变 index.pck / index.html），线上 pck / html 下载回来与本地逐字节一致。

## 同日第二次：开放卡改版（gh-pages `bbae67b`）

- 用户：「有时候升级后，一下展示的信息太多了，满屏的ui……手机端也方便看」→ 一层一页、居中墨玉卡片、「新神通」大卡 +「也开放了」小标签、短说明（见 _tasks/unlock/DESIGN.md）。
- 同一个部署副本只换 scripts/unlock_ui.gd、unlock_selftest.gd 和重跑补字后的三个字体，重新整包导出（pck 45,924,604 字节）。
- 验证：副本里 check_all 0 个载不进来、`--unlock-test` 40 项；本地网页包无界面 Edge `--unlock-test --touch` 41 项全过。线上 pck / html 与本地逐字节一致。
