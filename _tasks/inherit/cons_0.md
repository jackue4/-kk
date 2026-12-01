All parts of my share are in: the data layer, eating rules, the copy-count displays and the icon drops. Every check passes, including the Godot error checks: no script, shader or parse errors in any run. Nothing is committed or deployed.

**Verification**
- `check_load`: bad=0, also with `raid_pickup`, `warmup` and the inheritance pages loaded.
- `sim.gd`: 179 PASS, bad=0.
- Hero takes: yujian (full fruit set + fcnt) and canghong (fruit, fe, fz, fq, fr, fawk, fae, far, fend, flock, faw2, faw0, fdmg, fcnt) all PASS.
- mulan run with fcnt, fdrop and fraid: all PASS.
- Regress boot, moves and arena: 0 errors. `_tasks/tsb/regress.txt` was backed up and restored byte-for-byte (md5 matches).
- Inheritance UI tests (desktop) draw1sp, fuse, decomp, codex, draw10: all pass. draw1sp now shows the "+1 份" stamp.

**Copies (`inherit_store.gd`, `inherit_defs.gd`)**
- The save is now version 2 and each owned entry has `cnt` (copies held) and `perm` (permanent flag only, nothing grants it yet).
- Old saves: `cnt = max(1, spare + 1)`, and the `spare` key is removed. This runs once; reloading or re-reading does not add copies again.
- Getting a copy always adds 1. A duplicate still awakens the next skill; once all four are awakened the result is `"copy"` (replaces `"spare"`). Results carry `cnt`, plus `spare` equal to `cnt` so old callers don't break.
- New Store functions:
  - `cnt(id)` / `copies(id)`, `perm(id)`, `can_use(id)`.
  - `use_one(id) -> bool`: refuses at 0 copies unless permanent, and saves immediately, even mid-raid.
  - `keep_n(id, force)`, `spendable(id, force)`, `spendable_count(t, force)`, `pick_copies(t, force)`: copies that fusing/decomposing may take, keeping one back for the equipped inheritance.
- Keep-one guard:
  - `fuse(ids, force := false)` returns `{ok: false, err: "留一份备用", keep: true, id}` when it would take the equipped one's last copy.
  - `decompose(id, n, force := false)` sets `last_keep` when the guard blocked or shortened it.
  - The old `spare()`, `spare_count()` and `fuse_pick()` still work and behave like the non-force versions.
- Starter gift is 化龙 ×3. `--inherit-max` gives 99 copies. `--inherit-grant=<id>[:lv[:aw[:cnt]]]` sets copies exactly, so 0 works.

**Eating (`fruit_layer.gd`)**
- A copy is taken only when the transform succeeds; failed attempts (on cooldown, for example) cost nothing.
- `can_eat()` is false at 0 copies. The UI reads `copies()`, `is_perm()`, `out_of_copies()` and `bump_k()`.
- Pressing with 0 copies shows 「传承灵丹已用尽 · 去启灵」 above the player's head, on both PC and touch.

**Displays**
- Touch fruit button: count badge at bottom-right, grey at 0, with a small bump when a copy is used. The button itself already greys out when it can't be used.
- PC 5th frame: shows 「化龙 ×N」 and greys at 0 (screenshots confirm both).

**World drops**
- Single inheritance materials and shards on the ground are now camera-facing icons using `mat_tex` or the pre-tinted `shard_<t>.png`. Each has a light outline, a shine sweep, a slowly rotating glow behind it, and the existing ground ring in the material or tier colour.
  - Two new shaders: `shaders/inherit_drop_icon.gdshader` and `shaders/inherit_drop_halo.gdshader`.
  - Icons pop up when dropped, bob, and scale up with distance to stay readable.
- Only a new branch was added to `raid_pickup`; pill, key, mat, herb, tool and chests are unchanged. Both shaders are warmed up in `warmup.gd`.
- Checked in desktop and compatibility screenshots. The halo needed `fog_disabled`: without it, the compatibility renderer drew fog-coloured squares behind every icon.

**Two behaviour changes for you to approve**
- **Normal-mob drops now land on the ground.** Before, they went straight into the killer's tally and were never visible, so the icons would never have been seen. They now drop as icons and fly to the player within 4.2 m, with no pickup card to tap. Side effects: in multiplayer, whoever reaches them first gets them, and any left behind are lost at settlement.
- **Eating also uses a copy in 试剑台 and 擂台.** I read "吃一个就消耗一个" literally; say if practice areas should be free.

**Tests added or updated**
- `sim.gd`: rewritten fuse and decompose tests, plus new copy and save-migration tests.
- tsb_show: new `fcnt` and `fdrop` takes. `fraid` now runs last, because it returns to the main hall.
- `ui_test.gd` and `review_mobile_probe.gd` now set `cnt` instead of `spare`.

**Gaps**
- I only made minimal UI changes:
  - codex: a 「×N」 tag
  - forge: copy counts, plus a confirm before decomposing the equipped one's last copy
  - draw summary: 「+N 份」
  - grow: the copy toast
  - reveal stamp: 「+1 份」

  Not done: the card-corner ×N, the dimmed 0-copy cards, and a confirm for fusing the last copy (fusing simply keeps one).
- `mob_ring.gdshader` (shared with all drops and elites) has the same fog problem, so a faint square shows under ground rings in the compatibility renderer. I left it alone because other features use it.
- The new UI strings are not in the glyph pre-load table, so the first time they appear may hitch slightly. The bundled fonts contain all the new Chinese characters.
- Not tested on a real phone or the web build.

**Files changed**
- `D:/GodotProjects/修仙游戏/scripts/inherit/inherit_store.gd`, `inherit_defs.gd`, `page_codex.gd`, `page_draw.gd`, `page_forge.gd`, `page_grow.gd`, `reveal_fx.gd`
- `D:/GodotProjects/修仙游戏/scripts/fruit_layer.gd`, `touch_controls.gd`, `hud.gd`, `raid_pickup.gd`, `raid_manager.gd`, `warmup.gd`, `tsb_show.gd`
- `D:/GodotProjects/修仙游戏/shaders/inherit_drop_icon.gdshader`, `inherit_drop_halo.gdshader` (new)
- `D:/GodotProjects/修仙游戏/_tasks/inherit/sim.gd`, `ui_test.gd`, `review_mobile_probe.gd`
- `D:/GodotProjects/修仙游戏/_tasks/inherit/DESIGN.md`: API notes added at the end of §十三.
- `C:/Users/chenyahan/.claude/projects/D--GodotProjects-----/memory/inherit-system.md` and `MEMORY.md`: updated.

Screenshots (latest drop shots are from the compatibility renderer):
- `D:/GodotProjects/修仙游戏/_shots/preview/tsb_yujian_fdrop_near.jpg`, `tsb_yujian_fdrop_far.jpg`, `tsb_yujian_fdrop_mobs.jpg`
- `D:/GodotProjects/修仙游戏/_shots/preview/tsb_yujian_fcnt_empty.jpg`
- `D:/GodotProjects/修仙游戏/_shots/preview/inh_ui_draw1sp_f2_102.jpg`, `inh_ui_decomp_f2_2.jpg`