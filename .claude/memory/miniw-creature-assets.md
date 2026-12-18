---
name: miniw-creature-assets
description: 用户的生物模型资源库位置、GLB 约定（朝向 / 动画编号）和修仙游戏里的接入方式与定妆自检
metadata:
  node_type: memory
  type: reference
  originSessionId: cf1b92ce-8f20-4822-ab3f-d62e3409a2fb
  modified: 2026-11-19T10:32:11.271Z
---

用户的资源库：`H:\游戏资源\miniw_assets\05_生物动画`（约 535 个文件夹，每个一只带骨骼的 GLB + `资源说明.md`，总目录 `目录清单.csv`）。
2026-11-19 用户要求用它替换修仙游戏里怪物 / 精英 / Boss / 宝箱 / 掉落物的造型。

约定（实测）：
- 模型导进 Godot 后脸朝 -Z，根下有一层 0.01 缩放；贴图内嵌，导入时会在 glb 旁边解出 png。
- 动画名以编号结尾：100100 待机、100101 走、100111 跑、100105 攻击、100107 受击、100106 死亡（不是每只都全）。
- 坑：远古黑龙的包围盒高度虚高（要按比例折算）；小玻璃瓶是透明玻璃几乎看不见；远古巨像待机是一堆碎石且没有走路动画。
- 资源库里有第三方 IP 角色（变形金刚、王昭君、吕布、帝皇侠等）和 17–21MB 的超大文件，没有选用。

修仙游戏里的接入：模型拷到 `assets/creatures/<英文名>.glb`，统一由 `scripts/creature_model.gd` 取用；
怪物在 `raid_data.gd` 的 MOBS 里用 `model / elite_model / elite_name / mh / mk / fly` 指定。
新拷进模型后要先跑一次 `--headless --import`。
核对工具：`-s res://_tasks/creature_gallery.gd [-- 模型名…]` 排一排拍定妆图（`_shots/preview/gal_*.jpg`）；
`-- --raid-shot --raid-zoo` 在五个区域把小怪 / 精英 / Boss 和各品阶掉落排开拍（`raid_8*_zoo*.jpg`、`raid_89_drops.jpg`）。
相关：[[xiuxian-godot-workflow]]、[[mobile-first-block-style]]
