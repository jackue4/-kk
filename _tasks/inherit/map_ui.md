UI area report for 上古传承 (read-only; no files edited)

## 1. Latest art-direction verdicts (from memory, quoted)

- **What's live** is the "墨玉" style: blurred scene background, translucent dark rounded panels with a thin gold line, brush fonts, motion. It came from `meta-ui-overhaul.md` (11-24). The user praised the hero-select screen: 「你现在做的这个英雄选择界面挺好的」.
- **Then the user rejected it** (11-25, `comic-ui-direction.md`): 「整个游戏的ui还是很丑…美漫漫画手绘风，你能还原吗」. My own note from that session says: "前一天做的墨玉片 + 金线 + 毛笔字…在用户眼里仍然是丑的——那套别再往下打磨". The user replied 「没问题，听你的，先按这个步骤来」.
- **The comic sample** lives in `_tasks/ui_comic/`. It is not in the build and nothing under `scripts/` references it. The user has not given a verdict on it.
- **Hard rules that still hold:**
  - 少写字 (write as little as possible): no page headers, no explanatory sentences, no empty-state hints.
  - Phone: text ≥ 21 px, tiles ≥ 98, buttons 58–66 high, touch targets ≥ ~88. The whole UI only shrinks below 1500×820 and never scales up.
  - Must animate: staggered slide-ins, cascades, press-shrink, select-pop, number roll.
- **Recommendation for 传承:** keep the live `meta_ui` shell for structure (back button, money, toast, confirm). Give the 传承 page its own bold Balatro-like card look (the user's request now names 小丑牌), and don't add more 墨玉 ornament.

## 2. The four hub entries

**Buttons** are created in `scripts/hud.gd`:
- 备战 = `_bag_btn`, created at `hud.gd:112-116` with `_dock_button("meta_icon_prep","备战","pouch")` and wired to `_open_abode`.
- The other three are built in `_build_dock()` at `hud.gd:881-890`, from the list on line 884: `[["meta_icon_hero","英雄",_open_heroes],["meta_icon_shop","坊市",_open_meta.bind("shop")],["meta_icon_rank","境界",_open_meta.bind("rank")]]`. Each gets `add_to_group("touch_ui")`.
- Layout is `_layout_dock()` at `hud.gd:894-907`:
  - `DOCK_D=84`, `DOCK_GAP=16` (lines 865-866); `x0 = vs.x-18-DOCK_D-step*3.0`; `y = 10`.
  - The order array is `[_dock[0], _bag_btn, _dock[1], _dock[2]]`.
- Visibility: all of them follow `_bag_btn.visible` (`hud.gd:519`): `(not compact or lobby) and not trailer and level==null and not _cine_busy()`. In practice that means hub only.
- The B key goes to `_open_abode` (`hud.gd:40`).
- The button widget is `MetaKit.round_button(icon_name, d, text)` (`scripts/ex/meta_kit.gd:341-371`). It draws a dark disc, a gold ring and an icon at `d*0.66`, **tinted GOLD** (line 362), with a 20 px label under it.
  - Icons must therefore be white+alpha line art. A coloured pill PNG would be flattened to gold.
  - If `tex()` returns null, the button just draws without an icon.

**How each one opens:**

- **英雄** → `hud._open_heroes()` (`hud.gd:847-856`) → `hero_select_ui.gd`'s `open(ui, true)`. This is a standalone full-screen `Control` added under `level_ui`, which is `level_select.gd`, a CanvasLayer with `layer = 60`.
  - The guard is the same as `_open_abode`: not cine-busy, not paused, selector not open, not `_switching`, `level == null`.
- **备战 / 坊市 / 境界** → `hud._open_abode()` (`hud.gd:197-218`) → `level_select.open_abode()` (`level_select.gd:417-426`).
  - That creates `meta_ui.gd`. The `--old-abode`, `--abode-test` and `--abode-open-test` flags fall back to `abode_ui.gd` (`_use_meta` at :406-412).
  - `_open_abode` then pauses the tree, makes the mouse visible, and on `closed` unpauses and restores capture.
  - `_open_meta(key)` (`hud.gd:911-917`) calls `_open_abode()` and then `ab._set_tab(key)`.
  - Inefficiency: `meta_ui._ready` first builds the **prep** page, which includes a 3D `HeroDoll` SubViewport (`meta_prep.gd:96`), and only then fades it out to show shop/rank. This happens because `_key` is still `""` in `_ready` (`meta_ui.gd:112-115`).
  - Cheap fix: give `level_select.open_abode(key := "")` a parameter and call `_abode._set_tab(key)` **before** `add_child`. While the page is not in the tree, `_set_tab` only records `_key`/`_sub` (`meta_ui.gd:416-417`).
- **Hub buildings**: `hub_hall.open_abode(tab:int)` (`hub_hall.gd:1564-1575`) calls `hud._open_abode`, then `_set_tab(0 or 1)`.

**Shell, `scripts/ex/meta_ui.gd` (640 lines):**
- `PAGES` at :23 = `{"prep":…meta_prep.gd, "shop":…meta_shop.gd, "rank":…meta_rank.gd}`.
- `TITLES` at :26-30 is all empty strings. `LEGACY` numeric tab map is at :33.
- `static func open(host, key="prep")` at :78 is used by self-tests: it manages pause itself.
- `_set_tab(t)` at :365-422 is a string `match`. **An unknown key falls back to "prep"** (`var key := "prep"` at :366), so every new key needs its own match arm. The "hero" key opens hero_select on top of the shell (`open_heroes` :484-500).
- `_show_page()` at :430-455:
  - slides the old page out (left 60 px, 0.14 s);
  - does `scr.new()`, then `page.set("shell", self)` and `page.set("start", _sub)`;
  - **sets `page.mouse_filter = IGNORE`** (line 450), so a page's own children must STOP/PASS events to receive input;
  - adds the page to `_host`, then calls `_layout()` and `page.enter()`.
- Page contract:
  - `var shell`, `var start`
  - `func layout(us: Vector2)`, where `us` is unscaled UI size and `BAR_H = 96` is the top bar
  - `enter()` for entry animations
  - optional `goto(sub)` (called when `_set_tab` targets the same key with a sub) and `refresh()` (called after hero select closes)
- Shell API a page can use:
  - `toast(text, col)`, `ok()`, `warn()`
  - `confirm(text, yes, on_yes)` (modal on `_ui`), `press_confirm()`, `modal_open()`
  - `fly(tex, from, to, done, s0, s1)`
  - `sfx(name, db, pitch)` and `click(pitch)`: own AudioStreamPlayer, because the tree is paused
  - `refresh_money(animate)`: currently hard-coded to 灵石 plus a realm plaque, lines :336-350
  - `ui_size()`, plus `_ui` (scaled root), `_bar`, `_bg`, `_bg_ready`
- Scaling (`_layout` :301-325): `k = min(1, vs.x/1500, vs.y/820)`, `_ui.scale = k`.
- Closing: Esc / `ui_cancel` closes (:474-480); `_close()` fades 0.12 s, then `_restore()`, then `closed`.

**Blurred background (identical code in two places):** `meta_ui._capture_bg()` at :175-223 and `hero_select_ui._capture_bg()` at :305-355.
- A SubViewport of size `(216*aspect) × 216`, using `world_3d = main.find_world_3d()`, `UPDATE_ONCE`, no MSAA.
- Its camera copies the main camera's fov/env/cull. It keeps only the main camera's yaw, pitches +7°, and sits at player + (0, 3.2, 0) + forward·1.2.
- It waits two `frame_post_draw`, grabs the image, then `shrink_x2` ×2 and cubic resize back to w×216. That `ImageTexture` becomes the background, which is about 408×216 on a 1701×900 canvas. Its aspect equals the screen's, so SCREEN_UV is roughly the bg UV, apart from the slow 1.08 zoom in `_process` (:328-332).
- It then sets `main viewport.disable_3d = true`; `_restore` re-enables it.
- Overlays on top: `INK_BASE` colour, `dim` at 0.5, vertical and radial vignettes (meta_ui :155-171). Hero select also adds a hero-colour tint, a radial glow and a huge faint name glyph `_mark`.
- Self-tests wait for `_bg_ready` before taking screenshots.

**Pages:**
- **`meta_prep.gd`** (898 lines): 3D `hero_doll.gd` on the left, gear grid, power-number roll.
- **`meta_shop.gd`** (583 lines): this is the **left category rail** pattern.
  - `RAIL_W = 206`, `DETAIL_W = 352` (:19-20). `CATS` is `[key, name, icon]` with `"|"` as a divider (:25).
  - Buttons are `MetaKit.tab(text, RAIL_W, 64, 27)` with `icon` / `expand_icon` / `icon_max_width = 40`, left-aligned, spaced every 72 px (:59-83).
  - Centre is a ScrollContainer + GridContainer (`COLS = 5`). Right is a `MetaKit.glass` detail panel with 4 `meta_corner` ornaments.
  - `enter()` slides rail, mid and detail in from different directions (:168-174).
- **`meta_rank.gd`** (277 lines): a big crest showcase (`draw_realm_crest` plus a rotating `meta_ring`), a progress bar that tweens up from 0 (`tween_method`, :222-224), and a horizontal ScrollContainer "path" of 8 nodes that auto-scrolls to the current one (:226-227). This is a good template for the mastery-level track.

**Hero select, `scripts/ex/hero_select_ui.gd` (1257 lines):** swipe, showcase and transitions.
- **Stage** (`_build_stage` :362-413): its own `SubViewport` with `own_world_3d`, `transparent_bg`, MSAA 4x (off in lite). Height is capped at 900, or 720 in lite (`_fit_stage` :558-566). Heroes stand at `x = i*SPACING(1.75)`. Off-centre heroes step back `DEPTH = 3.2` and turn inward (`_tick_stage` :523-554). The camera pans by `_offset*SPACING`. A side-darkening gradient sits over the stage (:400-403), and rising motes are drawn in `_draw_fx` (:569-580).
- **Carousel state:** `_offset` (float), `_target`, `_index`, `_settled`.
  - `_process` (:1026-1090) lerps `_offset` toward `_target` with `SNAP = 11/s`; the index changes at `round(_offset)` and calls `_show_hero()`.
  - Side panels fade with `a = clamp(1-|frac|*2.6)` and shift by `-frac*70`. Hero colour, tint, glow and mark lerp along.
  - The background parallaxes with `-(_offset - (n-1)/2)*vs.x*0.02`.
- **Input:** `_gui_input` (:1190-1222) uses `InputEventMouseButton` / `InputEventMouseMotion` only. Touch works because emulate-mouse-from-touch is at its default (project.godot has no `[input_devices]` section).
  - Drag uses `DRAG_SPAN = 0.26` of the width per item, `_rubber` at the ends (×0.3), and velocity tracking.
  - `_release` (:1226-1243): a move under `TAP_PX = 14` counts as a tap (left 40% = previous, right 40% = next, middle = re-pose). A flick is `round(_offset + clamp(_vel*0.14, ±0.6))`, limited to ±1 from the start item.
  - The wheel switches items only when `wheel = true`; self-tests turn it off because hidden windows receive the real mouse wheel.
  - Keys: `ui_left`, `ui_right`, `ui_accept`, `ui_cancel` (:1246-1257). API: `go(dir)` :1107, `goto_id(id, now)` :1115, `current_id()`, `pick()`.
- **Bottom row:** 6 skill chips drawn via `draw` callbacks (`CHIP` 100×124, `CHIP_D = 88`, :801-838), a description panel and the 出战 button. Layout is `_layout` (:970-1019), with `k = min(1, vs.x/1500)`.
- **Touch flag** (:190): `--touch` in args or `DisplayServer.is_touchscreen_available()`. It is only used to hide key letters on the chips.
- **Pause:** `open(host, pause=true)` (:170). `_restore()` re-enables 3D and the pause/mouse state. Tweens and nodes run while paused through `process_mode = ALWAYS` and `MetaKit.tween()` (`TWEEN_PAUSE_PROCESS`, `meta_kit.gd:378`).
- **Jumping several items** from a list: lerping `_target` will whizz past every item in between. Pre-set `_offset = target ∓ 1.5` before letting it snap, for a short travel.

## 3. Fonts

`scripts/ui_style.gd`:
- `kai()` (:98-128) is body text. On desktop it is the system 华文新魏 (`BODY_FACES` / `BODY_ORDER` :87-94, `--body-font=` override). On web/phone (`system_fonts()` false, :56-58) it is the bundled `MaShanZheng-Regular.subset.ttf` (`BRUSH_WEB_FILE` :46), which deliberately has no ASCII or digits; those fall back to Noto.
- `brush()` (:132-146) is the title font: 华文行楷 on desktop, the same MaShanZheng on web.
- `bundled()` (:62-81) chains fallbacks: title/brush → (`TITLE_PATCH_FILE`) → `BODY_FILE` (Noto subset) → `PATCH_FILE` (SourceHanSans patch).
- `force_bundled = true` previews web fonts on Windows (`--web-fonts` in tests).

Subset scripts (all scan **only string literals in `scripts/**/*.gd`**; comments are ignored):
- `_tasks/ui_kit/font_brush_subset.py --write` (`rglob` at :57)
- `_tasks/ui_kit/font_check.py --patch` (:55)
- `_tasks/ui_kit/font_title_patch.py --patch`, which only checks its `FILES` list (:22). New 传承 scripts that use the brush/title font must be added there.
- Afterwards run `godot --headless --path . --import`.
- The 48 names and the 传承 terms must therefore be literals in a `.gd` under `scripts/`, not JSON.

Coverage check I ran on the 48 names plus 传承 terms (173 unique chars):
- All of them are GB2312 and present in the MaShanZheng donor.
- 37 are missing from the current brush subset: 佛凤咒奔摄撼曜枪枭枯潜瀑煞熔牙琉璃瘴皇砂绫缚羽芒芦荆葫邪鉴铃银雳霞霹驭鱼鹿.
- The body patch is missing a similar set. Running the three scripts fixes all of it.

## 4. Icons and art sources

- **UI line art:** `assets/ui/meta_*.png`, 256×256 white+alpha, made by `_tasks/ui_meta/make_meta_art.py`. The raw images were generated by gpt-image-2 and live in `_tasks/ui_meta/raw/`; `PROMPTS` (:27-33) has an ink-brush 2×2 grid prompt; `ink_alpha` / `cut()` (:256-305) converts luminance to alpha and crops.
  - Existing: `meta_icon_hero/prep/shop/rank/back`, `meta_ring` (astrolabe), `meta_corner`, `meta_divider`, `meta_rule`, `meta_crest_0..5`, `meta_slot_*`.
  - For the 传承 dock button, add a `"legacy"` prompt in the same style (e.g. an ancient scroll or seal with a dragon pearl) and produce `assets/ui/meta_icon_legacy.png`.
- **Item icons:** `UiStyle.icon(kind)` = `tex("icon_"+kind)`. `tex()` (:150-164) caches, and on desktop falls back to the raw PNG if it hasn't been imported. Web needs the import.
- `MetaKit.Tile` (`meta_kit.gd:573-692`) is a reusable item tile. It gets its icon via `MetaKit.icon(it)`, which goes through `Items.icon_name` (:129-135). For shard/material tiles, extend `icon()` to honour something like `it.get("icon_path")`.
- **Tier colours:** `raid_data.gd:282-284` has `TIER_NAMES` 凡品/灵器/法宝/古宝/通天灵宝 and `TIER_COLORS` grey/green/blue/purple/gold; `MetaKit.q_col(tier)`.
- **The user's 48 icons:** `D:/GodotProjects/修仙游戏/修仙秘技图标/Q弹灵丹立体版/单图/NN-MM_名.png`.
  - 192×192 RGBA, already imported: `compress/mode=0` (lossless), `mipmaps/generate=false`.
  - Prefix groups 01..09 hold 2, 3, 4, 5, 9, 11, 5, 2, 7 icons. Also present: `立体灵丹总览.png` (1448×1086, 2.5 MB) and a zip.
  - The folder is untracked in git and **not** excluded by `export_presets.cfg:11` (`_shots/*, *.md, _ref/*, _refs/*, _tasks/*, *.bak*, addons/*`). The overview PNG and the icons would ship in the web pck.
  - Recommendation: copy the used icons to `assets/legacy/<ascii_id>.png` and exclude the source folder via an export filter or `.gdignore`.
  - 192 px will look soft as a ~400 px centre card. Consider 512 px versions via image-gen.
- **Sfx available** (`assets/audio/sfx/`, accessed with `Sfx.gen_stream(name)`, gain table at `sfx.gd:24-29`): ui_click, pickup, chest, levelup, realm_up, perfect, ult_ready, awaken, warp, portal, shatter, thunder. For the case-opening tick, pitch-shift ui_click. Use chest / realm_up / perfect as rarity stings, or generate more with `generate_sound_effects`.

## 5. Existing canvas_item shaders and Compatibility-renderer constraints

**Existing canvas shaders:**
- `shaders/brush_reveal.gdshader`: a mask driven by VERTEX y, used by `realm_banner`.
- `manga_frame.gdshader`: reads the screen texture; awaken cinematic only.
- `impact_warp`, `speed_blur`, `speed_lines`: screen reads.
- `minimap.gdshader`: plain texture plus maths.
- `_tasks/ui_comic/comic_panel/brush/flat/figure.gdshader`: sample only.
- None of these is a card shader; it would be new.

**Constraints and facts:**
- **Colour:** 2D renders in sRGB in both renderers (no `hdr_2d` in project.godot). Canvas shaders need no `CURRENT_RENDERER` branch, and `source_color` uniforms behave the same. The `web-renderer-color-space.md` split applies to spatial ALBEDO / EMISSION only.
- **Screen texture** (`hint_screen_texture`): works in Compatibility but forces a back-buffer copy. The mobile memory note says to use it only for fractions of a second. In the shell this is unnecessary anyway: 3D is off and the background is a static ~408×216 ImageTexture. Pass `shell._bg.texture` as a sampler uniform for glass or refraction, mapping roughly `uv = (SCREEN_UV-0.5)/zoom + 0.5`. Re-set it once `shell._bg_ready` is true; there is no signal, so poll.
- **Compile hitch:** in Compatibility each shader compiles on first draw. `warmup.gd:19-21` measured about 1 s per shader on web (28 took 41 s).
  - Use **one** uber card shader with a `tier` uniform rather than one per tier.
  - Prime it: `warmup.gd` `_spawn_shader` (:125-152) already handles `MODE_CANVAS_ITEM` with an 8×8 ColorRect. Add the path to `SWEEP` (:21) or to a hub-only list, or have the page draw a hidden 8×8 rect on its first frame.
- **ALU cost:** no per-pixel fbm. Use `fx/cine/cine_noise.png`, which is mipmapped and tileable: R/B are 4-octave fbm with an 8-unit period, G is single value noise with a 64-cell period (`mobile-fullscreen-shader-cost.md`). A card of about 450×450 px with ~10 samples is cheap; full-screen sky is the budget ceiling (0.30 ms on a 1050 Ti).
- **Batching:** each ShaderMaterial breaks the 2D batch (`gl_compatibility/item_buffer_size = 2048`, project.godot). Put the shader only on the centre card and its ±1 neighbours. List rows stay plain TextureRects.
- **Shader gotchas** (`comic-ui-direction.md`):
  - `TEXTURE` can't be used inside custom functions; pass the sampler as a parameter.
  - Transparent SubViewport output is premultiplied; divide it back or use `blend_premul_alpha`.
  - Hashes: use integer `uint` hashes, not `fract(sin(...))` grids (from `xiuxian-godot-workflow.md`).
- **TIME** keeps running while the tree is paused, but rolls over at `time_rollover_secs` (3600). Prefer a script-fed `t` uniform for anything that must loop seamlessly.
- **Balatro-style tilt:** a TextureRect has only 4 vertices, so offsetting VERTEX gives an affine warp. That's fine at ≤ 10–12°. For a better look, use a MeshInstance2D with a subdivided QuadMesh; its Y axis is up, so flip `scale.y` or the UV.
- **Touch:** Balatro tilt-follows-mouse has no hover on phones. Drive the tilt from drag delta plus an idle sway.

## 6. How to add the 5th entry 「传承」

1. **`hud.gd:884`**: insert `["meta_icon_legacy", "传承", _open_meta.bind("legacy")]` as the second element, so `_dock` becomes `[英雄, 传承, 坊市, 境界]`.
   - `hud.gd:904`: change `step*3.0` to `step*4.0`.
   - `hud.gd:905`: order becomes `[_dock[0], _dock[1], _bag_btn, _dock[2], _dock[3]]`. That reads 英雄 传承 备战 坊市 境界, a row 484 px wide.
   - This keeps 备战 / 坊市 / 境界 at the same right-edge offsets. Only 英雄 moves, from R360 to R460, and 传承 takes R360.
   - Update the comments at :859-867.
2. **`meta_ui.gd`**:
   - `PAGES` (:23): add `"legacy": "res://scripts/ex/meta_legacy.gd"`.
   - `TITLES` (:26): add `"legacy": ["","",""]`.
   - `_set_tab` match (:374-403) gets new arms:
     - `"legacy","传承","codex","图鉴"` → key `legacy`, sub `""`
     - `"legacy_grow","养成"` → sub `"grow"`
     - `"legacy_draw","抽卡","合成"` → sub `"draw"`
     - Optionally append to `LEGACY` (:33) so `_tab` can be 7, 8, 9.
3. **Optional:** `level_select.open_abode(key := "")` plus `hud._open_meta`, to avoid building prep first (see §2).
4. **Art:** `assets/ui/meta_icon_legacy.png`, then `--import`.
5. **Tests and probes:**
   - `_tasks/ui_kit/meta_game_test.gd:149` checks `dock.size() == 3`; change it to 4 and add a click on 传承.
   - `_tasks/web_probe/steps_meta_walk.json`: the 英雄 click moves to `["vclick",460,52,"R"]`; add `["vclick",360,52,"R"]` for 传承.
6. **Fonts:** run the three font scripts (§3), adding the new files to `font_title_patch.py` `FILES`, then `--import`.
7. **Concurrent edits:** `hud.gd`, `main.gd`, `player.gd` and others are modified and uncommitted in `git status`; other sessions are editing them, so check before writing. Use small anchored patches, per `concurrent-writers-check.md`.

The HUD fruit slot is the 5th skill box "X 化龙" (`hud.gd:72-78`, `:588`, `:695-716`). Its name and colour should come from the equipped 传承 rather than being hard-coded.

## 7. Recommended structure for the 3 sub-pages

Use one shell page, `scripts/ex/meta_legacy.gd`, with `PAGES["legacy"]`. It holds a segmented 3-tab row (`MetaKit.tab`, 58 high, placed in the free middle of the 96 px bar), switched through `goto(sub)`, the same way 坊市 handles 丹房 and 出售. The selected 传承 id and carousel offset persist in the page (or a static var), so the centre card can stay and animate between views.

- **图鉴 / 装配** (`legacy_codex.gd` view):
  - Left rail: tier/category tabs, plus a scrollable list of 48 small tiles (plain, no shader; locked ones dimmed).
  - Centre: a carousel copied from hero_select's `_offset/_target` model, with a big card carrying the tier shader and neighbours stepped back and darkened. Its stage Control needs `MOUSE_FILTER_STOP` for drag (the page itself is IGNORE).
  - Right: a `MetaKit.glass` panel with 4 skill chips and descriptions (unlock level, per-skill awakened state) and an 装配 primary button.
  - Clicking the list does a short-travel snap (see §2).
- **养成** (`legacy_grow.gd` view):
  - A mastery-level bar using `meta_rank`'s tween-up bar and number roll.
  - A horizontal level path in the `meta_rank` ScrollContainer style, with unlock nodes at the levels where skills unlock.
  - Per-skill awakening pips.
  - Entries for shard synthesis (pick a tier, then a target) and 5→1 fusion, each with `shell.confirm`.
- **合成抽卡** (`legacy_draw.gd` view):
  - Material slots with a 一键添加 button that fills them, cascading tiles flying in via `shell.fly`.
  - An odds strip, and a 抽取 button that opens a full-screen reveal overlay (`legacy_reveal.gd`). The overlay is added to `shell` above `_ui`, hides `shell._bar` and owns its input.
  - Reveal sequence: a horizontal reel of cards that decelerates (CS:GO style) with pitch-rising ticks, then a card flip / dissolve-burn shader in, a tier-colour burst, card shake, and a "duplicate → 觉醒 +1" stamp.
  - Return to the draw view afterwards with an updated count.
- **Shared code:**
  - `scripts/legacy/legacy_defs.gd`: 48 entries as string literals (needed for font subsetting) with id, name, tier, icon path and status.
  - `legacy_kit.gd`: card drawing, tier colours, materials.
  - One `shaders/legacy_card.gdshader` keyed on tier: base, foil bands, holographic hue, polychrome, a negative/gold rim for the top tier, plus shine sweep, alpha-dilate rim glow, tilt, and a `dissolve` uniform for the reveal.
- **Data:** save fields belong in `raid_profile.gd`, which is another agent's area.

## 8. Screenshotting our pages in self-tests

- **Pattern** (`_tasks/ui_kit/meta_ui_test.gd`, `hero_select_test.gd`): an `extends SceneTree` script.
  - It refuses to run without its own flag (e.g. `--meta-ui-test`). Any `--x` not in `raid_profile.gd:39` `PLAY_ARGS` (`--touch`, `--warm`, `--sliced`, `--keep-profile`) switches `Profile.test_mode()` (:46-54) to `user://xiuxian_profile_selftest.json`.
  - `--web-fonts` sets `UiStyle.force_bundled = true`; `--lite` sets `Vfx.lite = true`; `--tag=` sets a filename tag.
  - Fake scene (:58-103): a WorldEnvironment, ground and 60 coloured boxes, a Camera3D, and a `CanvasLayer` with layer 60.
  - It opens with `(load(UI)).call("open", layer, "<key>")`, which for us is `"legacy"`. It waits up to 8 s for `ui._bg_ready` (:215-217).
  - `shot(name)` (:125-133): `await RenderingServer.frame_post_draw` → `root.get_texture().get_image()` → `convert(RGB8)` → `save_jpg(_shots/preview/<prefix><tag>_<name>.jpg, 0.9)`.
  - Input: `Input.parse_input_event` with `InputEventMouseButton` / `InputEventMouseMotion`. `hero_select_test.gd:133-177` has `mouse` / `move` / `swipe` / `key` helpers. The real-game test retries clicks up to 3 times because the hidden window receives the real mouse (`meta_game_test.gd:155-164`).
- **Run command** (it needs a real window; `--headless` never fires `frame_post_draw`):
  `python _tasks/trailer/run_hidden.py . _shots/legacyui --resolution 1701x900 -s res://_tasks/ui_kit/legacy_ui_test.gd -- <outdir> --legacy-ui-test [--touch] [--lite] [--web-fonts] [--tag=x]`
  - Add `--rendering-method gl_compatibility` before `-s` for the web tier.
  - Also shoot 1948×900 (wide phone).
  - The real-game variant is `meta_game_test.gd` with `--qa-metaui`.
  - `run_hidden` uses `D:\ugc-ai\tools\godot\Godot_v4.7.2-stable_win64_console.exe`.
- **Rules:** only look at `_shots/preview` JPGs, never `_shots` PNGs. Don't stack runs. The first frames compile shaders, so wait before timing anything.
- **Real-browser walk:** `_tasks/web_probe/web_click_probe.py` with `steps_meta_walk.json`. Pass `mobile` for 844×390 touch; `vclick` uses canvas coordinates and `R` means measured from the right edge.