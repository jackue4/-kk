All the blockers and majors are fixed. Two cheap minors and three product questions are left. Nothing is committed or deployed. check_load gives bad=0 and sim gives 182 PASS, bad=0. The fruit takes, the world-drop shots and the regress runs (boot / moves / arena) all pass. The UI suites are only partly clean: a few cases still fail on timing because the machine is very slow right now. Those same cases passed in earlier runs, and nothing points at the code (details under Verification).

**Changes**
- **神识 slabs (blocker):** `raid_pickup._build_inh` tags both icon squares with the `shenshi_ghost` meta, so 神识 no longer adds its slab copies. Scan shots show no slabs at any time.
  - The review probe's counter now reads 16, but those are the drops' own tagged meshes; 神识 added none.
- **Far icons cut by the ground:** both drop shaders now enlarge from the bottom edge (`lift`), so far icons stay whole. The halo also fades out where it meets the ground (`ground_off`) instead of being cut flat.
- **Copies lost in the 擂台 countdown:** `fruit_layer` has a `block_t` that `arena_duel._tick_ready` renews every frame of the countdown, so eating is refused there.
  - In general, if a reset ends the transform within 1.2 s of eating, the copy is refunded through the new `InheritStore.refund_one(id)`. Permanent ones are never touched.
  - The count-jump animation now starts after the transform finishes loading, so it no longer ends before the first frame on a slow machine.
- **Drops not pulled in while airborne:** pull-in uses horizontal distance from the player's body centre (4.2 m). The player can be up to 10 m above the drop or 3 m below it.
- **Minors done:**
  - Icons get a thin dark outline outside the light rim.
  - Halo strength follows rarity: 兽骨 soft glow only, 灵晶 faint rays, 古魂 and shards stronger by tier.
  - The ground ring is a new copy of mob_ring with fog turned off, so the shared shader is untouched. It is a full circle for materials and broken for shards.
  - The ring and light pillar shrink away when a drop starts flying to the player.
  - PC 5th frame shows a small ×N while transformed or weak, which jumps when a copy is eaten. Touch hides its badge while transformed, except during that jump.
  - 0-copy cards are clearly darker with a weaker tier flame, and the badge × is drawn in the body font.
  - Last-copy confirm now reads 「「X」正装配着，只剩这一份了 / （平时会留一份备用） / 仍要…？」. Decompose-all reads 「…全部分解？ / 可得…碎片 ×N」, with no number stranded on its own line.
  - Draw awaken line adds 「+1 份」. The 炼化 result shows 「灵丹 共 N 份」. Locked results there use the 启灵 page's rule: a lock on the card and a line of text, no 未启 stamp.
- **Tests:**
  - `fcnt` adds a refund section.
  - `fdrop` picks a clear direction and raises the camera for the far shot. It also checks for 神识 slab copies (expects 0) and pickup while hovering 3.7 m up.
  - `arena_selftest` presses X three times during the countdown. It also checks that `can_eat` would be true without the block, so the test can actually fail.
  - `sim` covers `refund_one`.
  - `ui_test` hub now logs what blocked the click when the page doesn't open.
  - `fix2_run.sh` turns V-Sync off by default; override with `FIX2_VSYNC`.
- **Docs:** DESIGN §十三 has a new 「复核修正」 part listing the above.

**Verification**
- fcnt (yujian, run three times) and canghong (fruit, fe, fr, fend, fcnt): all PASS, including the refund check.
- fdrop on mulan: PASS, with 0 slab copies after a scan and hover pickup working.
- Review probe re-shot on desert in compatibility/touch and on mulan Forward+ with a 神识 scan. Icons are whole at 40 m, there are no slabs and no fog squares, and the PC/touch count displays behave as intended.
- Regress boot, moves and arena: 0 errors. Arena countdown check PASS with the control showing it would otherwise drain. `regress.txt` was never touched (same checksum).
- UI suite, desktop with V-Sync off: 22 of 26 pass. Hub and codex then passed on rerun. grow, draw1b and keep failed on timeouts in some runs; each passed in at least one earlier run (keep twice).
- UI subset, mobile: codex, grow, draw1sp, draw1aw, draw10, fuse, decomp, cards, hub, forge and synth pass. keep's wording checks pass; only its close-timing check failed.
- I read the shots for the new wording, the awaken 「+1 份」 line, the forge result row, the 0-copy card and the ×N tags.

**Why the UI runs are flaky:** the machine is heavily loaded right now.
- Three PowerShell processes left over from 11-24/25 (PIDs 18856, 40320, 27224) are recursively scanning your user folder and burning roughly 2.5 cores each. Disk time is around 640%.
- With V-Sync on, hidden windows also dropped to 1 FPS, apparently because the display is off.
- `sim` took 66 s instead of 9 s, and one 16 s film step took 94 s.
- I didn't kill those processes because they aren't mine. You may want to.

**Not done**
- The decompose-all ghost-copy change: another session is replacing that effect with `dissolve_fx.gd`.
- A 「去启灵」 chip on the touch codex at 0 copies.
- A scan pulse on drops.
- A distinct ring tint for 兽骨.
- Not checked: icons behind see-through surfaces (坠魔谷 mist, 云梦山 cloud sea), a real phone, or the web build.

**Questions for the user:**
- Should eating be free in the main hub, 试剑台 and 擂台? Today X there still costs a copy. The refund only covers a reset within 1.2 s of eating, so stepping onto the 擂台 later in a transform still loses that copy.
- Old saves migrate 化龙 to spare + 1 copies, while new saves start with ×3. Should returning players get at least 3?
- Should the 神阶 rate-up keep targeting 化龙 once it is fully awakened, now that its copies are what players spend?

Main files:
- D:/GodotProjects/修仙游戏/scripts/fruit_layer.gd
- D:/GodotProjects/修仙游戏/scripts/inherit/inherit_store.gd
- D:/GodotProjects/修仙游戏/scripts/arena_duel.gd
- D:/GodotProjects/修仙游戏/scripts/raid_manager.gd
- D:/GodotProjects/修仙游戏/scripts/raid_pickup.gd
- D:/GodotProjects/修仙游戏/shaders/inherit_drop_icon.gdshader
- D:/GodotProjects/修仙游戏/shaders/inherit_drop_halo.gdshader
- D:/GodotProjects/修仙游戏/shaders/inherit_drop_ring.gdshader (new)
- D:/GodotProjects/修仙游戏/scripts/hud.gd
- D:/GodotProjects/修仙游戏/scripts/touch_controls.gd
- D:/GodotProjects/修仙游戏/scripts/inherit/inherit_card.gd
- D:/GodotProjects/修仙游戏/scripts/inherit/page_forge.gd
- D:/GodotProjects/修仙游戏/scripts/inherit/page_draw.gd
- D:/GodotProjects/修仙游戏/scripts/tsb_show.gd
- D:/GodotProjects/修仙游戏/scripts/arena_selftest.gd
- D:/GodotProjects/修仙游戏/_tasks/inherit/sim.gd
- D:/GodotProjects/修仙游戏/_tasks/inherit/ui_test.gd
- D:/GodotProjects/修仙游戏/_tasks/inherit/fix2_run.sh
- D:/GodotProjects/修仙游戏/_tasks/inherit/DESIGN.md