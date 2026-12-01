I couldn't write `D:/GodotProjects/修仙游戏/_tasks/inherit/report_fix.md` because the harness blocks report files from subagents, so the full report follows here.

# 上古传承 — fix report (key: fix)

All the review findings are handled except the panel re-skin, which needs your decision first, and a few small items listed under Gaps. Nothing was committed or deployed.

## Verification (all re-run after the final edits)

**Static checks**
- **check_load: `bad=0`.** I passed the inherit UI scripts and the changed shared scripts as extra arguments.
- **sim: 147 PASS, `bad=0`.** New tests cover:
  - 古魂 skipping the guaranteed draws, plus refunds
  - 神阶 rate-up frequency, which comes out at 51.2% (54.2% measured)
  - red dots
  - `death_keep_mat`

  Literal numbers in the existing tests now follow the constants.

**tsb takes (no script errors in any run)**
- **yujian:** fruit, fe, fz, fq, fr, fawk, fae, faz, faq, far, fend, flock and faw2 all PASS.
- **canghong / shuanghua:** fruit, fend and flock all PASS.
- **mulan:** fraid, fdmg and faw0 PASS. `fraid --tsb-fraid-dead` PASS, with 古魂 rounded up on death.

**UI tests**
- **Desktop (Forward+, 1280×720):** codex, grow, draw1, draw10, draw10ff, synth, fuse, decomp, cards and hub (real main.tscn) all pass. No SCRIPT, SHADER or Parse errors.
- **Phone path (gl_compatibility, 1701×900, `--touch --web-fonts`):** codex, grow, drawidle, draw1t3, draw10, draw1ff, drawesc, synth, fuse and decomp all pass.
- **New cases:**
  - `draw1ff` / `draw10ff`: two taps during the reel. Every card ends at its final scale and is face-up, about 1.1 s to the result.
  - `drawesc`: Esc during the reel keeps the UI open and goes to the result.
  - `draw10` now asserts that every grid card is back at slot scale. This is the 1.4× bug.
  - `glyphs`: dumps the glyph table (see Majors below).
- **I read the screenshots for every case** and iterated until they looked right.

**regress: `boot moves arena` → 0 / 0 / 0 errors.**
`_tasks/tsb/regress.txt` was already modified by another session before my run. A `git checkout` would have thrown that away, so I backed it up and put it back byte-for-byte. My run's output is in the scratchpad as `C:/Users/CHENYA~1/AppData/Local/Temp/claude/3d0bfcec45353c24/63ceacef-5f49-4a48-9400-2db2f6b9439b/scratchpad/regress_fix.txt`.

**Mobile probe (compat, `--touch --web-fonts`)**
- **fonts, with system fallback disabled (what the web sees):** no tofu. 图鉴, 丹凤还阳 and 潮皇分海 render correctly, and there are 0 overflows.
- **robust:**
  - Esc during the reel: UI stays and the result is shown.
  - Touch tap on a card: hover cleared and zoom back to 1.0 after release.
  - Resize during the reel: the needle is re-centred. After restore, the result, rays and buttons are centred.
  - Close: pause and 3D are restored.
- **hub (real main.tscn), before → after:**

  | Measure | Before | After |
  |---|---|---|
  | First `hud._open_inherit()` (sync) | 247–284 ms | **66 ms** |
  | First frame after opening | 387 ms | **113 ms** |
  | First switch to grow / draw / forge | 236 / 346 / 212 ms | **4 / 10 / 17 ms** |
  | Brush (size, outline) pairs created by the UI visit | 34 | **0** (all pre-rasterised) |
  | Memory left after one open+close | static +47.7 MB, textures +25.2 MB | **static +0.3 MB, textures +1.4 MB** |
  | Second open | 23–31 ms | 84 ms (caches are now released on close) |

  The glyph prime finishes 33 groups in 1.6 s after the hub loads.

  **Caveat on the memory comparison:** the hub baseline now already contains the primed glyph atlases and the preloaded UI scripts. Across the whole brush chain it holds 81 pairs at the hub and 93 after a visit, against 74 → 108 before.
- **Economy Monte Carlo (real pace):**

  | | Before | After |
  |---|---|---|
  | Full 化龙 4/4 | 26.5 h (p90 34) | **11.8 h (p90 15)** |
  | First awakening | 5 h (p90 17.5) | **2.0 h (p90 6)** |

## Findings → status

### Blocker
1. **Web fonts: tofu glyphs. FIXED.**
   - I ran `font_brush_subset.py --write`, `font_check.py --patch` and `--import`.
   - The first import silently left a stale `.fontdata` (a 0-byte `.tmp` appeared), so I re-imported and confirmed the timestamps.
   - The probe with system fallback disabled shows no boxes and 0 overflows.
   - The only character still missing anywhere is ✗, and it is in `shenshi_selftest.gd`, not the UI.

### Majors
1. **十连 神阶 card stuck at 1.4×. FIXED.**
   - Added `Fx.scale_tw()` and `Fx.kill_tw()`. Every scale or position tween on a show card goes through them, so a newer tween kills the older one.
   - The flip-midpoint callback reads a `rest_s` meta that both the shrink step and the result settle set.
   - `draw10` now asserts the scale.
2. **Pacing and skip. FIXED.**
   - **Tap to skip:** one tap fast-forwards the current phase (charge bursts, reel rushes, build ends, or the rest of the 十连 flips). A second tap goes straight to the result and settles all cards. 「点击跳过」 fades in after 1 s.
   - **Shorter timings:**
     - charge 1.15 → 0.85 s
     - reel tail 4.2–4.3 s → 3.1–3.2 s, holds ≤0.24 s
     - build 1.45 / 1.05 → 1.1 / 0.8 s
     - post-flip hold 1.15 → 0.8 s
   - **再来一次** skips the charge.
   - **炼化** also has a tap catcher.
3. **神阶 polychrome looks muddy. FIXED.**
   - The base is pinned to gold→red with no hue rotation.
   - On top: a luminance-weighted additive rainbow with saturation 0.7, whose hue range skips yellow-green so it can't turn olive.
   - Moving iridescent bands and a diagonal sweep, plus a low-alpha sweep over the soul icon (神) and the icon (天).
4. **十连 shows tiers before the flip. FIXED.**
   - Cards are plucked as neutral indigo backs with a faint tier rim; the reel's result slots use decoy colours.
   - The back is tinted with the tier colour only during the held build-up.
   - Single pulls keep the CS:GO colour.
5. **Plucked cards fly over the reel. FIXED.**
   - On the first pluck, the reel shrinks into a 0.42× strip at the bottom.
   - Cards fly to a temporary grid above it, then spring to the full-size grid when the reel ends.
6. **未启 results not marked. FIXED.**
   - A 「未启」 stamp sits next to the 十连 stamps, under the stamp on single results, and on forge results.
   - In 图鉴 the 未启 button explains why, and the panel shows how to obtain the card.
7. **Skill glyphs inconsistent. FIXED.**
   - `Defs.skill_glyph()` and `InheritStore.skill_glyph()` are now used in all three places.
   - The awakened glyph shows only when that skill is awakened. Checked: ring 焚 / 裂 / 尾 / 龙 matches the list.
8. **Touch targets. Mostly FIXED.**
   - With touch on, these are 88: back button, tabs, 养成 / 装配, forge tabs / chips / buttons, 一键放入, 概率公示, result buttons, and the grow button.
   - Codex skill rows are an 86 step and rail rows about 84, because the vertical space doesn't fit more. On touch the skill description floats beside the panel.
9. **Art direction (the ink-jade style you rejected on 11-25). NOT FIXED, on purpose.**
   - This needs your approval of the comic direction first.
   - The cards and reveal effects can stay through a re-skin, and all panel styling lives in `inherit_ui.gd`.
10. **Cave / light-well teleport ends the transformation. FIXED.**
    - `ex_level._teleport` now calls `force_ground(true)`, so the transformation keeps running.
    - Tribulation start (`raid_manager`) and the void return (`mijing_level`) call `fruit.end("respawn")` and then `force_ground(true)`, so cooldown and weak period still apply.
11. **Economy (19–27 h to 4/4). FIXED.**
    - Rate-up: when a 神阶 is rolled and the equipped playable one is below 4/4, it is that card 35% of the time (about 51% in total).
    - `SYNTH_COST[4]` 150 → 100.
    - Shard drop rates doubled.
    - Mobs now drop 灵晶 2% ×1.
    - The odds popup shows the rate-up.
    - **Conflict:** you said 「概率我来定」. Base odds and pity are unchanged, and each new value is a separate constant.
    - I used 0.35 rather than the reviewer's 0.5. Combined with the other changes, 0.5 overshot the reviewer's own target (about 9 h at real pace).
12. **First-open and page-switch hitch. FIXED.**
    - The cost was mostly compiling the UI and page scripts, plus glyph rasterisation.
    - New `glyph_prime.gd` (added by `hud._inh_prime`) loads and holds the five UI scripts at boot.
    - On web fonts, it then pre-rasterises the exact size, outline and character table in the new `glyph_table.gd`. The table is generated by the `glyphs` test case plus `make_glyph_table.py`, and includes every roster name.
    - The hud prime card is now drawn at real size. The old 8 px card created 1 px font sizes.
13. **Card shader computes the face in the margin. FIXED.**
    - The card face is computed only inside the card plus a thin anti-aliasing band.
    - The soul icon is sampled only inside its bounding box.
    - In lite mode, small 十连 cards use a 0.12 margin and draw no shadow quad.
    - Phone fill rate was not measured.
14. **Web memory. FIXED.**
    - Texture, sound and card caches are released on close.
    - The 120 px 「？」 glyph is replaced by a vector question mark.
    - Font sizes are snapped:
      - titles and names → 52 / 8, scaled by transform
      - stamps → 40 or 28, with the whole stamp scaled
      - the fuse pulse now uses scale instead of font size
      - card and tile name shrink steps reduced to a few fixed sizes
    - Brush pairs created by the UI went from 64 to 36 in the dump, and to 0 new at runtime with the prime.
15. **Overdraw. FIXED.**
    - The base ColorRect is removed.
    - The dim is baked into the captured blur using native `blend_rect`, and the two vignettes are merged into one texture.
    - The flash, rays and dim layers are hidden when transparent.
    - Hiding the hud canvas layers (marked optional) is not done.
16. **Esc / back during an animation closes the UI. FIXED.**
    - The shell asks the page's `on_back()` first.
    - Draw: the odds popup closes, or during a show it goes straight to the result.
    - Forge: it skips to the result or continues.
    - While a page is busy, `set_busy()` dims the back button and locks the tabs.

### Minors
- **Fuse slot black name plates.** FIXED with a new `show_plate` shader uniform.
- **炼化 staging.** FIXED.
  - The reveal moves to screen centre and waits for a tap (or 4 s).
  - Synth plays a short crafting reveal of about 2 s with no build-up.
  - Fuse is shorter and skippable.
- **Carousel lopsided.** FIXED. It wraps when there are 5 or more cards, without showing duplicates.
- **Rail icons.** FIXED. Each type has a fixed emblem; types with nothing owned show a soft grey ghost instead of a black blob.
- **Locked-action feedback.** FIXED.
  - Every button is tappable and shows a toast with the reason.
  - Unowned cards get 「合成 n/m」 and 「去启灵」.
  - Top-bar counters show the item's source.
- **Unowned panel.** FIXED. It shows one 「传承未启 · 技能待参悟」 line plus how to obtain the card.
- **Legibility.** FIXED. Text is 22–26 px with outlines and higher contrast, and the grow track has a dark backing plate.
- **Red dots.** FIXED.
  - Dots light only for new cards or materials gained since the last 启灵 visit (new `inherit.seen` save field).
  - All 「新」 flags clear when leaving 图鉴.
- **Draw result actions.** FIXED.
  - Buttons are 返回, 装配 or 查看, and 再来一次 (with no charge-up).
  - The 十连 grid shows a 「点卡查看」 hint.
- **Material slots.** FIXED.
  - Placed: 「−16」 plus 「余 128」 with a large ×N.
  - Not placed: the amount owned plus 「每抽 8」.
  - A snapshot taken before the draw stops the red flash during the charge.
- **养成 navigation.** FIXED. Arrows step through owned cards first, and the old toast is cleared when switching.
- **Full-screen flashes.** FIXED. In a 十连 only the best card flashes.
- **Altar idle state.** FIXED. A thicker fanned stack, glow and spin that scale with the stake, and a purple 古魂 flame.
- **古魂 wasted on guaranteed draws.** FIXED. Boosts go only to draws that could roll 凡; unused ones are refunded with a toast.
- **兽骨 / 灵晶 balance.** FIXED. Mob 灵晶 2% balances them at about 33.5 vs 31 draws per hour.
- **"Pick all" with a full bag.** FIXED. `inh_*` items are taken first.
- **Mastery uses scaled k.** FIXED. It now uses the raw `xp_k`.
  - Decision: shared co-op kills still count, because camp mobs are often owned by whoever spawned them, so your own kills arrive through that path.
- **Roster index 0 can't be sent.** FIXED. The 6 bits now carry index + 1, and `remote_player._dbody` subtracts 1.
- **Lv25 label.** FIXED. It now reads 「传承冷却 -10%」.
- **Early pacing.** FIXED with `UNLOCK = [1, 3, 6, 10]`; the grow track nodes are built from the unlock levels.
  - Not done: a Lv5 grant for old saves (they can't be told apart reliably).
  - Not done: a forced 化龙 duplicate in the first ten-draw.
- **古魂 lost on death.** FIXED. 古魂 now rounds up.
- **PvP cap vs the arena AI.** FIXED. The arena AI is tagged with `inh_pvp_cap`, so only the mastery bonus is capped.
- **Cross-version save drop.** FIXED. `raid_profile._load` keeps unknown top-level keys.
- **Touch hover stuck.** FIXED.
- **Reel shader prewarm.** FIXED. It now uses the same triangle-array path as the real reel.
- **Web audio.** FIXED. The 12 sounds are registered as samples on web, and the global gain table no longer applies to them. Not tested in a browser.
- **Resize mid-animation.** FIXED for the draw page. The forge page is not handled.
- **`Engine.time_scale` while paused.** FIXED. It is set to 1 on open and restored on close.
- **Esc with the odds popup open.** FIXED.
- **Card-back import.** FIXED, but the finding's premise was wrong: mode 1 is lossy WebP, not VRAM compression. I switched both to lossless anyway to match the other UI textures.
- **Layout at 16:9 / 未得 size / 4:3 grow.** FIXED.

## API additions (no DESIGN §九 names renamed)
- **`inherit_defs.gd`**
  - New: `RATE_UP`, `MAT_SRC`, `SHARD_SRC`, `death_keep_mat()`, `skill_glyph()`
  - Changed values: `UNLOCK [1,3,6,10]`, `SYNTH_COST[4] = 100`, new drop rates
- **`inherit_store.gd`**
  - New: `rate_up_id()`, `last_refund`, `draw_news()`, `mark_seen()`, `skill_glyph()`, plus the `inherit.seen` save field
  - Changed: draw results gain `rate_up`
- **`inherit_ui.gd`:** `set_busy()`, `th()`, `hide_toast()`. Pages can now implement `on_back()`.
- **`inherit_card.gd`:** `touch_mode`, `margin`, `set_margin()`, `release_statics()`
- **`reveal_fx.gd`:** `ff`, `hurry`, `no_flash`, `scale_tw()`, `kill_tw()`, `present(..., quick)`, and a `"sealed"` stamp
- **Page scripts:**
  - `page_draw.gd`: `go(n, b, fast)`, `tap_skip()`, `skip_all()`, `busy()`, `on_back()`
  - `page_forge.gd`: `tap_skip()`, `on_back()`
  - `draw_reel.gd`: `rush(dur)`
- **Shared scripts:**
  - `raid_manager.add_insight` gains an `inh_k` parameter
  - `remote_player._dbody` now takes index + 1

## Files touched
- **Inherit system:**
  - all of `scripts/inherit/*.gd`
  - new `glyph_prime.gd` and `glyph_table.gd` in that folder
  - `shaders/inherit_card.gdshader`
  - `scripts/fruit_layer.gd`
  - `scripts/heroes/def_dragon.gd` (comment only)
  - the two card-back `.import` files
- **Test and doc files in `_tasks/inherit/`:**
  - `sim.gd`
  - `ui_test.gd` (new cases)
  - new `make_glyph_table.py`
  - `DESIGN.md` (appended §十一 listing the changed numbers)
- **Shared scripts (small edits):**
  - `scripts/ex/ex_level.gd`
  - `scripts/raid_manager.gd`
  - `scripts/lab/mijing_level.gd`
  - `scripts/remote_player.gd`
  - `scripts/raid_profile.gd`
  - `scripts/air_melee.gd`
  - `scripts/arena_duel.gd`
  - `scripts/hud.gd`
  - `scripts/tsb_show.gd` (flock / fraid / faw2 checks updated)
- **Regenerated:** `MaShanZheng-Regular.subset.ttf`, `SourceHanSansCN-Normal.patch.ttf` and `SourceHanSerifSC-Heavy.patch.ttf` in `assets/fonts/`

## How to re-run
- **check_load:** `<godot> --headless --path . -s res://_tasks/tsb/check_load.gd -- inherit/inherit_ui inherit/page_codex inherit/page_grow inherit/page_draw inherit/page_forge inherit/reveal_fx inherit/draw_reel inherit/inherit_card inherit/glyph_prime inherit/glyph_table`
- **sim:** `<godot> --headless --path . -s res://_tasks/inherit/sim.gd`
- **UI tests:** `python -I _tasks/trailer/run_hidden.py . _shots/x --resolution 1280x720 -s res://_tasks/inherit/ui_test.gd -- --inherit-ui-test=<case> --tag=t`
  - For the phone path, add `--rendering-method gl_compatibility` before `-s`, use `--resolution 1701x900`, and add `--touch --web-fonts`.
- **Glyph table** (after changing UI text or font sizes): run the `glyphs` case on the phone path, then `python -I _tasks/inherit/make_glyph_table.py <log>_out.txt`.
- **Before any web deploy:**
  1. `font_brush_subset.py --write`
  2. `font_check.py --patch`
  3. `--import`, then confirm the `.godot/imported` timestamps changed
- **Debug flags:** `--inh-prof` prints the open-time breakdown; `--inh-prime-log` prints when the glyph prime finishes.

## Gaps
- **Panel re-skin:** waits on your decision.
- **No real phone or browser measurement:** phone timings are extrapolated from desktop compat, and card-shader fill rate on phones is unmeasured.
- **Touch targets under 88:** rail rows (about 84) and codex skill rows (86 step), because of vertical space.
- **Not done:**
  - forge relayout during a show
  - hiding the hud layers while the UI is open
  - an old-save Lv5 grant
  - a guaranteed 化龙 duplicate in the first ten-draw
- **Second open is slower (84 ms):** this is the trade for releasing memory on close.
- **Economy constants are my choice, not yours:** rate-up 0.35, synth 100, shards ×2, mob 灵晶 2%. Base odds and pity are untouched.
- **Packages:** the LAN package and the web build need rebuilding together for the save pass-through to protect old builds. I did not deploy.