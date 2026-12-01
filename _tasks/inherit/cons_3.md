{
 "summary": "Visual/UX review of the §十三 work: consumable copies and icon world drops. I changed no game files. My only new files are the probe `D:/GodotProjects/修仙游戏/_tasks/inherit/review_drop_probe.gd` (plus its `.uid`) and screenshots. The probe starts the real main scene, enters a map, shoots the fruit key at ×1 / ×0 (pressed again) / ×12 / ×120 / just-eaten, lays out 3 materials plus 5 shard tiers near (9 m) and far (40 m) in 4 directions, puts them next to ordinary drops for comparison, and with `--rv-shenshi` fires a 神识 scan over them. Run: `python -I _tasks/trailer/run_hidden.py . _shots/rv/<log> --resolution 1600x900 -s res://_tasks/inherit/review_drop_probe.gd -- --rv-level=mulan|desert --rv-tag=<t> [--touch --web-fonts with --rendering-method gl_compatibility] [--rv-shenshi]`. Shots are `D:/GodotProjects/修仙游戏/_shots/preview/inh_rvdrop_<name><tag>.jpg` (tags `_mfw`, `_mgl`, `_dfw`, `_dgl`, `_mfwss`). Runs: mulan and desert, each on desktop Forward+ and on gl_compatibility with touch; mulan Forward+ again with a 神识 scan. 0 script errors in all of them.\n\nUI tests: `fix2_run.sh desk`, all 26 cases. 25 passed first time; `hub` failed once (\"点「传承」开出传承页\", exit 1) and passed on two reruns, so it is flaky. `fix2_run.sh mob` for codex, grow, draw1sp, draw10, fuse, decomp, keep, cards, forge and hub: all passed. `check_load` bad=0; `sim.gd` 179 PASS, bad=0. I did not run `run_regress.sh`, so `regress.txt` is untouched.\n\nWhat works: near the player the icons read well on both renderers. Shard tiers are told apart by colour, outline and rays, and the halo shows no fog squares in compatibility. The touch fruit button shows 1 / 0 / 12 / 99+ clearly, greys out at 0, and the badge jumps when a copy is eaten. The PC 5th frame shows 「化龙 ×N」 and greys at 0. The empty-press hint appears on both. No 余份 is left in any UI text (the only 「余 N」 is the material plate on the draw page). The last-copy confirm works for decompose-one, decompose-all (keeps one) and fuse, on desktop and touch.\n\nBiggest problem: a 神识 scan (tapping the minimap or pressing C) draws a large rectangular panel over every icon drop. Second: far-away icons sink into the ground and are cut flat. Everything else is minor.\n\nNot checked: real phone or web build; icons behind see-through surfaces (坠魔谷 mist, 云梦山 cloud sea). The icon material uses render_priority 1 with no depth write, so it may draw on top of those even when behind them. I didn't shoot this.\n\nWhile I worked, another session edited `scripts/inherit/inherit_ui.gd` (10:26) and created `scripts/inherit/dissolve_fx.gd` (10:30). That file is a new card-dissolve effect that will replace the decompose crack effect, so decompose visuals may change after this review.",
 "findings": [
  {
   "area": "World drops × 神识 scan (scripts/raid_pickup.gd _build_inh, scripts/shen_shi.gd _sources/_attach)",
   "severity": "blocker",
   "problem": "神识 adds its see-through and outline copies to every mesh under a drop's `_box`. For icon drops those meshes are the two flat squares (halo 2.73 m, icon 1.3 m). The copies use 神识's own shaders, which don't turn to face the camera. So after any scan each 传承 drop gets a big coloured slab, fixed in world space and seen at an angle, for about 3–5 s. A white rectangle outline then stays for the rest of the hold time (12–20 s). It shows on both renderers, and the scan is a common action (tap the minimap or press C).",
   "evidence": "Probe output: 「神识影子网格挂在传承图标上 32 个」, i.e. 8 drops × 2 squares × (see-through + outline). Shots `_shots/preview/inh_rvdrop_ss_05_mfwss.jpg`, `_12_`, `_25_` show tinted slabs covering the shards; `_50_` and `_90_mfwss.jpg` still show white rectangles behind 兽骨 and 灵晶 at 9 s. In compatibility, a scan ran during my desert shot without me calling it: `inh_rvdrop_near_y0_dgl.jpg` shows white and coloured squares over the whole row.",
   "fix": "Keep 神识 off the billboard squares. Smallest change, all inside the new branch: in `_build_inh`, call `mi.set_meta(\"shenshi_ghost\", true)` on both MeshInstance3D (`shen_shi._sources` already skips meshes with that meta). Cleaner: have `_sources` skip a dedicated `shenshi_skip` meta. If the drop should still visibly react to a scan, pulse the icon material's `shine` / `rim_col` for the reveal time instead of adding copy meshes."
  },
  {
   "area": "World drops, far scale-up (shaders/inherit_drop_icon.gdshader, shaders/inherit_drop_halo.gdshader vertex())",
   "severity": "major",
   "problem": "Far icons are enlarged around the square's centre, which is only about 1.2 m above the ground (INH_Y 0.7 + _box 0.5). As the scale grows, the lower part sinks into the terrain and the depth test cuts it flat. At 40 m (×2.15) every icon loses its bottom: shard tips, the end of the bone, the 灵晶 base. The halo (half size 1.37 m × k) is cut to a half-dome from about 15 m on. On desert terraces, nearby steps cover even more.",
   "evidence": "`inh_rvdrop_far_y1_mfw.jpg` (zoom on x 640–920, y 280–360: all eight cut on one flat line), `inh_rvdrop_far_y1_mgl.jpg`, `inh_rvdrop_far_y0_dfw.jpg`. Arithmetic: smoothstep(12, 55, 40) ≈ 0.72, so k ≈ 2.15 and the icon's half height is 1.40 m against a 1.2 m centre; at 55 m it is 1.69 m, about 0.5 m underground.",
   "fix": "Grow from the bottom edge, not the centre. In both vertex() functions compute `k` once, then `VERTEX.xy *= k; VERTEX.y += (k - 1.0) * lift;` with `lift` = the icon's half height (0.65 × node scale; pass it as a uniform). Use the same lift in the halo shader so it stays centred on the icon. Optionally fade the lower 10% of the halo instead of letting the ground cut it."
  },
  {
   "area": "World drop readability by background (desert / pale ground)",
   "severity": "minor",
   "problem": "The light cream outline doesn't separate light icons from light ground. On sand, 兽骨 (cream bone with a warm halo) nearly disappears, and the 神阶 gold shard is weaker. At small size or distance 兽骨 reads as a cream flower or blob. Three pairs are easy to confuse at a distance: 灵晶 (cyan crystal) and the 玄阶 shard (blue crystal); the 凡阶 white shard and the 灵晶; 天阶 purple and mulan's purple trees.",
   "evidence": "`inh_rvdrop_near_y1_dfw.jpg` (bone at top-left on sand), `inh_rvdrop_near_y2_dgl.jpg`, `inh_rvdrop_far_y0_dfw.jpg`; at 1× on the phone camera: `inh_rvdrop_near_y1_mgl.jpg`. Icon sheet: `assets/inherit/mats/*.png`.",
   "fix": "Use a two-tone outline: a thin dark outer line (about 2 px, ink colour, alpha ~0.6) inside the existing light rim, so icons separate on both light and dark ground. Raise the material halo a little on bright maps. Consider a distinct ground-ring shape for materials vs shards (e.g. solid disc vs broken ring) so 灵晶 and the shards differ by more than hue."
  },
  {
   "area": "World drops, visual weight vs other drops (raid_pickup._build_inh)",
   "severity": "minor",
   "problem": "The common 兽骨 gets the same halo strength (0.8 power, 6 rays) as a 玄阶 shard. Next to 3D pills, herbs, scrolls and the regular-material bone, the 2D icons with rays are now the loudest things on the ground, so how loud a drop looks no longer tracks its value. The ordinary 3D bone and the 2D 兽骨 icon also lie side by side and look like the same item in two styles, but one goes to the bag (with a pickup card) and the other is pulled in automatically.",
   "evidence": "`inh_rvdrop_mix_mfw.jpg` and `inh_rvdrop_mix_mgl.jpg`: from left, pill, 3D bone (regular material), herb, scroll, then 兽骨 / 灵晶 / 神阶 shard / 凡阶 shard icons.",
   "fix": "Scale the halo with rarity. 兽骨: small soft glow, no rays. 灵晶: soft glow. 古魂 and shards: rays growing with tier (shards already do). Keep the light pillar for tier ≥ 2 only. Optionally tint the 兽骨 icon's ring differently from the regular-material ring."
  },
  {
   "area": "World drops, pickup animation (raid_pickup._inh_tick)",
   "severity": "minor",
   "problem": "When a drop is pulled toward the player, the whole node moves, so its flat ground ring and its light pillar (tier ≥ 2) slide across the ground with the icon and stack at the player's feet.",
   "evidence": "`_shots/preview/tsb_yujian_fdrop_fly.jpg`: two rings sliding at the player's feet next to the icon being pulled in.",
   "fix": "When `fly_to` is first set, hide or fade (0.1 s) the ring and pillar children and fly only `_box`."
  },
  {
   "area": "Drop magnet radius (scripts/raid_manager.gd _update_pickups)",
   "severity": "minor",
   "problem": "The magnet test uses straight 3D distance (`pk.global_position.distance_to(p) < INH_MAGNET_R`, 4.2 m), while drops sit on the floor (`_floor`). A player hovering in air combat or flying as 化龙 more than about 4 m up never picks them up. Normal mobs now drop these on the ground, and anything not collected is lost at settlement. Fights often happen in the air, so the kills meant to farm materials can leave them behind.",
   "evidence": "`raid_manager.gd`: the pickup check around line 3074 and `pos.y = _floor(...)` in the kill handler; `_drop_item` places drops at that floor point.",
   "fix": "Use horizontal distance with a generous vertical allowance, e.g. `Vector2(dx, dz).length() < INH_MAGNET_R and absf(dy) < 12.0`, or a larger radius while `player.st == AIR`."
  },
  {
   "area": "Last-copy confirm wording and line breaks (page_forge.gd lines 875 / 1243 / 1347 / 1444, inherit_ui.confirm)",
   "severity": "minor",
   "problem": "「这是最后一份（留一份备用）」 drops the label into a sentence and reads as a contradiction. The text also wraps badly: on touch 「（留一份备 / 用）」 splits a word, and on desktop 「×80？」 sits alone on a line. The UI report says the mid-word wrap was fixed, but it is still present in the 10:26 and 11:0x mobile shots.",
   "evidence": "`_shots/preview/inh_ui_keep_f2m_29.jpg` (decompose last copy), `inh_ui_keep_f2m_62.jpg` (fuse last copy), `inh_ui_keep_f2_3.jpg` (decompose-all, orphan ×80？).",
   "fix": "Rephrase, for example: 「「化龙」正装配着，只剩这一份了（平时会留作备用）」 then a newline, then 「仍要分解成神阶碎片 ×40？」. Put a manual \\n before the question so the number stays with its sentence."
  },
  {
   "area": "Copy feedback in draw / forge results (page_draw.gd stamps, page_forge.gd result)",
   "severity": "minor",
   "problem": "Every duplicate now also adds a copy, and for 化龙 copies are what players spend. But an awaken result stamps only 「觉醒 n/4」; the copy shows only in the tap tooltip (「共 N 份」). Other screens differ: the synth preview says 「觉醒 2→3 · +1 份」; the fuse result has no copies line and still stamps 「未启」, which the draw page has dropped.",
   "evidence": "`inh_ui_draw10_f2_160.jpg` (化龙 「觉醒 3/4」, no copy hint), `inh_ui_forge_f2_1.jpg` (「合成 → 觉醒 2→3 · +1 份」), `inh_ui_keep_f2m_120.jpg` (fuse result: 新得 + 未启 stamps, no 「灵丹 共 N 份」).",
   "fix": "Add a small 「+1 份」 chip next to 觉醒 stamps (or stamp 「觉醒 3/4 · +1 份」). Give the forge result the same 「灵丹 共 N 份」 line as single draw. Pick one rule for 未启 (stamp or line) on both pages."
  },
  {
   "area": "0-copy state on codex / cards (inherit_card.gd EMPTY_DIM, page_codex.gd)",
   "severity": "minor",
   "problem": "At 0 copies the card keeps its full 神阶 flame and bright art. Dimming by 0.3 is barely visible, so ×0 and ×3 look almost the same. On touch the only cue is a small grey 「×0」 pill: no hint line and no 「去启灵」. In the badge font the 「×」 looks like a Latin 「X」 (「X1」).",
   "evidence": "`inh_ui_codex_f2_13.jpg` (0 copies) vs `inh_ui_codex_f2_1.jpg` (3 copies); touch: `inh_ui_codex_f2m_13.jpg`; badges: `inh_ui_cards_f2_2.jpg`.",
   "fix": "At 0 copies (not permanent): desaturate the art about 60%, hide or halve the tier flame, and grey the frame. On touch, add a compact 「去启灵」 chip by the copies pill. Draw the badge's 「×」 in the body font (kai / sans) rather than the brush font."
  },
  {
   "area": "PC HUD fruit frame (hud._refresh_fruit)",
   "severity": "minor",
   "problem": "Spec §十三 says the count jumps when a copy is eaten. Only touch has that animation. On PC the 5th frame switches to 「化龙 17s」 at the moment of eating, so the −1 is never shown; it reads ×0 only after the transformation ends. On touch the badge stays a grey 「0」 on top of the active-timer ring for the whole transformation.",
   "evidence": "`inh_rvdrop_cnt_eatbump_mfw.jpg` / `_cnt_eating_mfw.jpg` (PC: 「化龙 17s」, no count); `inh_rvdrop_cnt_eatbump_mgl.jpg` / `_cnt_eating_mgl.jpg` (touch: grey 0 badge over the blue timer ring).",
   "fix": "PC: use the existing `bump_k()` to flash 「×N」 on the second line for about 0.6 s after eating (or keep 「×N」 small under the seconds). Touch: hide the badge while `fruit.active`, or move it outside the ring."
  },
  {
   "area": "Decompose-all transition (page_forge.gd decompose flow)",
   "severity": "minor",
   "problem": "Decompose-all of the equipped 化龙 (2 of 3 copies) plays the full card-shatter, which reads as if the whole inheritance is gone. For about 1–2 s afterwards the stage is empty but still shows 「灵丹 ×3」, the tile ×3 and the tier chip ×3, with a live red 「分解 ×1」 button. Then the card reappears at ×1.",
   "evidence": "`inh_ui_keep_f2_8.jpg` / `_9.jpg` (shatter), `_14.jpg` / `_20.jpg` (empty stage, still ×3, shards already 240), `_30.jpg` (card back at ×1).",
   "fix": "Update the caption, tile and chip counts when the action is confirmed. When copies remain, burn a ghost copy of the card and leave the stage card in place showing the new ×N. Coordinate with the other session's `dissolve_fx.gd`, which is replacing this effect."
  },
  {
   "area": "Compatibility ground rings (shaders/mob_ring.gdshader, shared)",
   "severity": "minor",
   "problem": "Already flagged by the data implementer, and confirmed: in compatibility, faint lighter squares sit around the ground rings on bright ground (the fog-square problem). Icon drops show it too because they reuse this ring.",
   "evidence": "`inh_rvdrop_near_y2_dgl.jpg` (desert, the lower row of rings has lighter square patches).",
   "fix": "Owned by whoever controls mob_ring. Add `fog_disabled` (as was done for inherit_drop_halo), or fade alpha to exactly 0 at the quad edge. Or give the icon drop its own copy of the ring shader with fog_disabled, so shared users are untouched."
  },
  {
   "area": "Verification gaps (tsb_show fdrop far shot, ui_test hub)",
   "severity": "minor",
   "problem": "The implementers' far-distance evidence shows nothing: in `tsb_yujian_fdrop_far.jpg` a tree trunk covers the whole view, so far readability, and the far clipping found above, was never actually checked. The desktop `hub` UI case failed on my first run of the suite (clicking 「传承」 did not open the page, exit 1) and passed on two reruns. The mobile `keep` case also had an unexplained jump to the 启灵 page earlier. Both are flaky and could hide a real 'first tap ignored' problem.",
   "evidence": "`_shots/preview/tsb_yujian_fdrop_far.jpg`; `_shots/rv/f2_desk_hub_out.txt` from the first suite run (「不通过 点「传承」开出传承页」), then two clean reruns.",
   "fix": "In fdrop, choose a clear direction (or use the probe's four-direction approach) and raise the camera. In the hub case, log `hud._cine_busy()`, `get_tree().paused`, `level_ui.is_open()` and `_switching` when the click doesn't open the page, so the next failure shows which check blocked it."
  }
 ]
}