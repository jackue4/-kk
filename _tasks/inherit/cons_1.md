All the section 十三 UI work is in: copy counts show everywhere, results use 新得 / 觉醒 n/4 / +1 份, and using the equipped inheritance's last copy always asks first. Every test passes with no Godot script errors. Nothing is committed or deployed.

**Verification**
- `check_load`: bad=0, including all the inheritance pages, `glyph_table` and `glyph_prime`.
- `sim.gd`: bad=0. I didn't change the data layer.
- Desktop, `bash _tasks/inherit/fix2_run.sh desk` with all 26 cases including the new `keep`: 0 failures, 0 script errors. After later small edits I re-ran the affected cases: keep, cards, decomp, fuse, forge.
- Mobile, `fix2_run.sh mob` for codex, grow, draw1, draw10, fuse, decomp, keep, cards and forge: 0 failures, 0 script errors. One earlier mob `keep` run had the inheritance page jump to the 启灵 page by itself, which ended that run halfway (1 script error). I couldn't trace it to any code path, and the two re-runs were clean. Treat it as unexplained rather than fixed.
- I read the contact sheets and frames. Two problems found there are fixed: confirm text wrapped mid-word, and the tile hint was 18 px (now 21 px for mobile).
- I did not run `run_regress.sh`, so `_tasks/tsb/regress.txt` is untouched.

**Card (`inherit_card.gd`)**
- A 「×N」 badge sits at the bottom-right of the art window. Cards from draw results and fuse slots don't show it.
- At 0 copies the card is dimmed slightly (`EMPTY_DIM = 0.3`) and the badge goes grey. Level and awakening still show.
- When the count changes on the same card, the badge jumps with a gold ring. A permanent inheritance shows 「永」.
- New fields `show_cnt`, `cnt`, `perm_cnt` and `is_empty()`. Font sizes snap to 28/22/18.

**Shell (`inherit_ui.gd`)**
- `copies_tag(id, fs)` and `update_copies_tag(p, id, animate)`: a small pill with the inheritance icon and ×N. It greys out at 0, says 「永久」 when permanent, and rolls the number when it changes.
- The confirm dialog buttons are now 88 px tall on touch.

**Pages**
- **Codex:** the pill sits in the right panel's tag row. At 0 copies, desktop shows 「灵丹已用尽 · 启灵或碎片合成再得一份」 under the skill rows; touch has no hint line.
- **Grow:** the pill sits next to the name and tier tag. At 0 copies a 「去启灵」 button (`_btn_get`) replaces the 斗法 text in the damage box. Shard-synth rolls the pill and bumps the card badge.
- **Draw:**
  - Single +1 份 result shows 「灵丹 共 N 份」 under the name.
  - Tapping a ten-draw card shows 「名 · 品阶 · 新得 | 觉醒 n/4 | +1 份 · … · 共 N 份」.
  - All 余份 wording is gone, including comments and the stamp label.
- **Forge:**
  - Tier chips show 「×N」 instead of 「余N」: placeable copies in fuse mode, copies held in decompose mode (`tier_copies(t)`).
  - Every tile shows ×n, including owned tiles in synth mode.
  - The equipped inheritance's tile shows 「留一份备用」. When only the kept copy is left, its badge shows a lock with ×1.
  - **Fuse:** tapping the kept copy opens a confirm; if accepted it goes into a slot (`_force`) and fusing passes `force`. 一键放入 skips it.
  - **Decompose:** a 「留一份备用」 pill sits beside the stage card. 「分解 ×1」 on the last copy asks first. 「全部分解」's confirm says the kept copy isn't included, and afterwards one copy remains.

**Tests and docs**
- `ui_test.gd`:
  - New `keep` case covering both last-copy confirms and decompose-all.
  - 0-copy checks for codex and grow.
  - Stamp check now allows only 新得 / 觉醒 n/4 / +1 份 / 保底.
  - New checks: draw1sp's 「共 N 份」 line, draw10's tap tooltip, fuse tier-chip count.
- `fix2_run.sh` now includes `keep` in the default list.
- I regenerated `scripts/inherit/glyph_table.gd` from a clean glyphs run. The glyphs case now also covers 0 copies and `keep`, and `make_glyph_table.py` adds a few strings the run never reaches.
- I appended 「界面这一半的落地」 to §十三 in DESIGN.md and added a line to the memory note.

**Gaps**
- With today's roster, fuse's last-copy confirm can't come up in play. Only 化龙 can be equipped, and 神阶 can't fuse. The test fakes it by writing the equip slot straight to a 玄阶 inheritance.
- The codex 0-copy hint line is desktop only.
- Not tried on a real phone or the web build.

Files are in D:/GodotProjects/修仙游戏/:
- scripts/inherit/inherit_card.gd
- scripts/inherit/inherit_ui.gd
- scripts/inherit/page_codex.gd
- scripts/inherit/page_grow.gd
- scripts/inherit/page_draw.gd
- scripts/inherit/page_forge.gd
- scripts/inherit/reveal_fx.gd (comments only)
- scripts/inherit/glyph_table.gd
- _tasks/inherit/ui_test.gd
- _tasks/inherit/fix2_run.sh
- _tasks/inherit/make_glyph_table.py
- _tasks/inherit/DESIGN.md
- C:/Users/chenyahan/.claude/projects/D--GodotProjects-----/memory/inherit-system.md

Screenshots, also in D:/GodotProjects/修仙游戏/:
- _shots/preview/inh_ui_codex_f2_13.jpg (codex at 0 copies)
- _shots/preview/inh_ui_grow_f2_7.jpg (grow at 0 copies)
- _shots/preview/inh_ui_grow_f2m_7.jpg (grow at 0 copies, mobile)
- _shots/preview/inh_ui_keep_f2_2.jpg (decompose stage with the keep pill)
- _shots/preview/inh_ui_keep_f2_3.jpg (decompose-all confirm)
- _shots/preview/inh_ui_keep_f2m_60.jpg (fuse with the locked ×1 tile)
- _shots/preview/inh_ui_keep_f2m_62.jpg (fuse last-copy confirm, mobile)
- _shots/preview/inh_ui_draw1sp_f2_95.jpg (+1 份 result)
- _shots/preview/inh_ui_draw10_f2_166.jpg (ten-draw tap tooltip)
- _shots/preview/inh_ui_cards_f2_2.jpg (card gallery)