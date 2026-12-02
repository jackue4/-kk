# gh-pages aca9884（2026-12-01 晚）

- 整包导出（不是叠包）：主干 7bef15f（法诀合入）+ 工作区里未提交的「功法作为大世界掉落」改动（scripts/fajue/fj_loot|fj_world|fj_card|fj_loot_test.gd 新文件，
  fj_store / fj_page / fj_show、raid_manager / raid_pickup / raid_hud / raid_items / main 的接线），外加 assets/fonts/SourceHanSansCN-Normal.patch.ttf（font_check --patch 补了法诀用到的字）。
- 导出前：导入缓存 803 张图 source_md5 全对；`--import` 一遍；导出到 C:/Users/chenyahan/xian_web_fjloot（pck 45,838,928 字节，wasm 39,514,754）。
- 验证：launch.json `xian-web-fjloot`（8941）+ web_probe 跑 probe_fj.html（`--fj-loot --touch`）四次，三次 17 项全过；
  第一次在第二次进图后 1.7 秒 wasm Uncaught（index.js 第 420 列，和 _tasks/extraction_refactor/logs/web_desert*.txt 11-24 的同一种），没复现。
- 推完把线上 index.pck / wasm / js / html / 两个 worklet 下载回来和本地逐字节比对：全部一致。
