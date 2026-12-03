# gh-pages 0dbaa57（2026-12-02 上午）：大世界地形重构

- 叠包（不是整包导出）：以线上 aca9884 的 index.pck 为底，只换三项：scripts/block_world.gdc、scripts/raid_data.gdc、scripts/ex/grid_world.gdc。
  三个脚本的改前版本（= 主干 HEAD 的版本，工作区里这三个文件动手前没有未提交改动）放进一行 project.godot 的小工程 `--export-pack "Web"`，md5 和线上包里同名项一致才叠。
  叠完和线上包逐项比对：只差这三项。index.html 只改 fileSizes 里的 pck 大小（45,838,928 → 45,858,576）。
- 改了什么：见 `_tasks/terrain_v2/`（量具、新旧数字、对照图 out/compare_*.jpg）和记忆 terrain-gen-doc；改前源码备份 `_tasks/backup_20261202_terrain/`。
- 验证：本地 C:/Users/chenyahan/xian_web_terrain（launch.json `xian-web-terrain` 8961），无界面 Edge（调试端口 9461 的副本）跑 probe_mulan.html（`--level-test mulan --touch`）：10 项全过、无脚本报错、无异常。
  本机：`--raid-shot --raid-loop`、`--raid-move` 全过；`_tasks/terrain_v2/check_roads.gd` 路网 0 处坎 / 泡水；`--level-test desert` 20/21（没过的「结丹进不去」是 11-26 改门槛后的旧预期，和地形无关）。
- 推完 `git show origin/gh-pages:index.pck` 和本地包 md5 一致（052d48c4…），线上 content-length 约半分钟后变成 45,858,576。源码没提交。
