---
name: celestial-icons
description: 2026-12-03 用户自己做的 celestial 立体彩色图标（金 + 奶白 + 青玉）换进了主城入口和法诀修饰；怎么接的、还缺哪些
metadata:
  node_type: memory
  type: project
  originSessionId: 8e6e42ca-4ddc-4d4e-99b9-8cb5f3af0e12
  modified: 2026-12-03T05:21:35.240Z
---

2026-12-03 用户原话：「celestial 这里面有我做好的新的 icon，请你将主界面的 icon，还有法诀里面用到的 icon，全量替换成新的资源」。
源图在 `_tasks/ui_style_sample/celestial/`（1024 透明底 PNG；`mods/sheet.jpg` 是带名字的总览）。

**怎么接的：**
- 文件名不变、直接覆盖：`assets/ui/meta_icon_{hero,prep,shop,rank,inherit,codex,draw}.png`（draw = 源图 qiling.png）、`assets/fajue/drops/<修饰 id>.png` 23 张。裁透明边 → 补方 → 256，.import 开多级渐远。
- `scripts/ex/meta_kit.gd` 的 `COLOR_ICONS`：列在里面的圆钮原色画、不染金、不垫墨玉圆片；以后新来的彩色入口图标往这个表里加名字。
- `scripts/fajue/fj_page.gd` 的 `_token`：修饰有图就画图（`_mod_tex`），没图退回老圆钱 + 字。掉落 / 功法卡走 fj_world.tex，自动跟着换。

**还没有新图（我没法补，当时生图服务连不上）：** 法诀入口 `meta_icon_fajue`、返回 `meta_icon_back`、法术 2（sword / ice）、心法 13、神通残谱 7 —— 这些还是老样子，和新图标摆在一起风格不统一。用户补图后照上面接。

线上 `3e9ab5f`（底 10b977f，叠包 32 项，pck 53,608,788）。相关：[[meta-ui-overhaul]] [[fajue-spell-build]] [[web-mobile-deploy]]
