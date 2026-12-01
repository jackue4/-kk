{
 "summary": "Read-only review of 上古传承 for mobile/web, performance and robustness. I only added one probe file, D:/GodotProjects/修仙游戏/_tasks/inherit/review_mobile_probe.gd; no game files were changed. check_load reports bad=0. The harness refused the report file (_tasks/inherit/report_review_mobile.md), so the findings below are the report.\n\nHow to re-run: python -I _tasks/trailer/run_hidden.py . _shots/inh_rvmob_X --resolution 1280x720 --audio-driver Dummy --rendering-method gl_compatibility -s res://_tasks/inherit/review_mobile_probe.gd -- --inherit-ui-test --touch --web-fonts --probe=<perf|area|robust|fonts|mem|mem2|glyph|film|layers|targets|hub>. The fonts mode also takes --probe-font=<path to a patched ttf>. Screenshots go to _shots/preview/inh_rvmob_*.jpg, logs to _shots/inh_rvmob_*_out.txt.\n\nMeasured on the Compatibility renderer, 1280x720 window, vsync off, --touch --web-fonts. These are desktop numbers; the phone figures are my estimates, not measurements:\n- **Steady frames are fine on desktop.** Codex idle averages 2.6 ms with 257 draw calls. The single-draw reel averages 2.7 ms (max 6.8). The ×10 flip averages 2.6 ms (max 13.2). Fuse averages 1.8 ms (max 10.8).\n- **Fill-rate is the phone risk.** The heavy card shaders cover 3.35 screens on average and 3.67 at most during the ×10 flip, and 2.1 screens on the god-tier result page.\n- **First open and first page switches hitch.**\n  - In the real hub, the first open via the hud button blocks for 247–284 ms in the open call, and its first frame takes 387 ms.\n  - The first switch to each page costs grow 236 ms, draw 346 ms, forge 212 ms.\n  - A second open costs 23–31 ms (first frame 47–67 ms).\n  - The cause is rasterising brush-font glyphs at new sizes and outlines, not shader compiles.\n- **One visit stays in memory.** In the real hub, opening and closing the UI once leaves +47.7 MB static memory (on the web this is wasm heap, which never shrinks) and +25.2 MB of textures. The brush font gained 11 new sizes: 21, 23, 26, 28, 31, 36, 43, 44, 48, 58 and 120. The 120 px \"？\" alone opens a 1024² glyph atlas page.\n- **No leak.** Six open/close cycles added 16 objects, 4 resources and 0.6 MB.\n- **Robustness probes.** Esc during the reel closes the UI after the draw is already committed (draws 0→1). On touch, the card stays tilted and zoomed after a tap. Two-finger input is handled correctly. The 5 UI audio players keep running while the tree is paused. Pause and 3D are restored on close.\n- **Fonts.** With system font fallback disabled (this is what the web sees), 32 characters show as boxes, including the 鉴 in the 图鉴 tab. With a re-subset brush font there are 0 Label/Button overflows at 1280x720, 740x360 and 1024x768.\n\nAlso checked with no issue found:\n- **Shaders:** all are canvas_item, use source_color, and do not read the screen. Alpha is straight. Derivatives are only used in uniform-dependent branches. The project has no HDR 2D, so the Compatibility and Forward+ looks match. The god-tier reveal was filmed frame by frame on Compatibility and looks correct.\n- **Card tilt:** card text tilts together with the card.\n- **Pause:** all tweens and timers keep running while the tree is paused.\n- **Entry guards:** the hud entry uses the same guards as hero select, and double-tapping the entry cannot open two copies.\n- **Freed pages:** the animation coroutines wait on reveal_fx's own frame signal, so a freed page never resumes and logs errors.\n\nNot done: no real phone or browser measurements. Shader-compile hitches are hidden by the NVIDIA driver cache, so the reel-prime finding is from reading the code.",
 "findings": [
  {
   "area": "Web fonts: brush subset assets/fonts/MaShanZheng-Regular.subset.ttf (+ Noto/patch fallback chain)",
   "severity": "blocker",
   "problem": "32 characters used by the new UI and roster exist in none of the three bundled fonts, so they render as boxes on web and phone. A further 12 are missing from the brush font only and fall back to Noto sans, which breaks the brush style.",
   "evidence": "Boxes on web: 佛凤咒奔悟摄撼曜枪枭潜瀑煞琉瘴皇绫缚羽臻芦荆葫邪鉴铃雳霞霹驭鱼鹿. These cover the 图鉴 tab (inherit_ui.gd TABS), 技能待参悟, 丹凤还阳, 潮皇分海 and the 臻 at inherit_store.gd:635. Style break only: 枚枯概武熔牙璃砂芒银×— (the left-rail type 武 is one). · and → are intentionally left to Noto. The subset was built at 18:06; inherit_defs.gd was written at 18:43. The desktop --web-fonts preview hides all of this because allow_system_fallback=true lets Windows fonts fill the gaps. Probe mode fonts disables that fallback: _shots/preview/inh_rvmob_font_cur_codex_1.jpg shows 图▯ and inh_rvmob_font_cur_forge_1.jpg shows 丹▯还阳 and 潮▯分海. The donor font contains all 32.",
   "fix": "Before any web deploy, run python -I _tasks/ui_kit/font_brush_subset.py --write, then font_check.py --patch, then godot --import. A scratch re-subset (same donor, all scripts) gave 0 Label/Button overflows at 1280x720, 740x360 and 1024x768."
  },
  {
   "area": "First-open / first page-switch hitch: inherit_ui.gd open() + page _ready (glyph rasterisation)",
   "severity": "major",
   "problem": "The first open from the hub and the first switch to each tab block the main thread for hundreds of milliseconds on desktop, which likely means about 1–1.5 s on phone wasm. DESIGN says the first open must not stall. The cost is brush glyphs being rasterised at new sizes and outlines, not shader compiles (hud._inh_prime already warms the card shader).",
   "evidence": "Real hub, probe mode hub: hud._open_inherit() blocks 247–284 ms and the first frame takes 387 ms. First page switches: grow 236 ms, draw 346 ms, forge 212 ms. A second open blocks 23 ms. Probe mode glyph, 195 brush glyphs: 35px takes 31 ms (55 ms with a 6px outline); 59px 31/76 ms; 121px 88/128 ms. Probe mode mem2: 6 cards plus 9 label sizes add 188 ms and 352 ms.",
   "fix": "In hud._inh_prime(), also pre-rasterise the exact (size, outline) pairs the UI uses, spread over several frames after the hub loads. This can be done with hidden draw_string(_outline) calls or FontFile.render_range for the 48 roster names, tab and button text and stamp text. Also reduce the number of distinct sizes and outlines (see the memory finding)."
  },
  {
   "area": "shaders/inherit_card.gdshader fragment(): card face computed in the margin",
   "severity": "major",
   "problem": "In the non-shadow branch the whole card face is computed for every pixel of the grid: icon samples, glints, the 4-pip loop and the tier effects. That includes the MARGIN ring where card_a == 0, and there the result is discarded by over(acc, vec4(col, card_a)). The grid is 1.5w × (h+0.5w), roughly twice the card's area, so about half of the expensive fragments are wasted. The god-tier floating-icon block (about 7 more icon_at samples) also runs over the whole quad.",
   "evidence": "Probe mode area measures heavy-shader coverage. ×10 flip: 3.35 screens average, 3.67 max. draw1 result: 2.1 screens. Fuse: up to 1.76. At a native 2400×1080 that is about 9.5M heavy fragments per frame in the ×10 flip, enough to drop mid-range phones to the teens of FPS. Desktop GPU time is only about 2 ms, so this is fill-rate exposure that cannot show up there.",
   "fix": "Wrap the face section (from the metal and base colours through the tier effects) in if (card_a > 0.0) or sd < 1.0, so the margin only computes glow and fire. Give the soul block a bounding-box early-out around the floating icon. In lite mode, use a smaller MARGIN and drop the shadow quad for the small ×10 grid cards."
  },
  {
   "area": "Web memory: inherit_ui.gd static _tex_cache, inherit_card.gd/draw_reel.gd statics, font sizes in all pages",
   "severity": "major",
   "problem": "One visit to the UI leaves memory that is never freed. Web-memory-budget notes that page kills come from this kind of grow-only allocation.",
   "evidence": "Real hub, from before open to after close: +47.7 MB static memory (wasm heap on web) and +25.2 MB textures. Neither drops after closing. The brush font gained 11 sizes (21, 23, 26, 28, 31, 36, 43, 44, 48, 58, 120), and the font chain went from 74 to 108 (size, outline) pairs. Each new pair creates per-font FreeType/HarfBuzz instances plus atlas pages, and 120/0 is a 1024×1024 page for the single '？' that inherit_card._draw_text draws at int(120*k). The 48 icons are about 9 MB and the backs, noise and glow about 6.7 MB, all held by static caches.",
   "fix": "Draw the locked '？' in the shader or from a small texture instead of a 120 px glyph. Snap UI font sizes to the hub's existing set (e.g. 22/26/30/34/44) and use only one or two outline widths. Clear inherit_ui._tex_cache (and _snd_cache) in close(). Re-measure with _tasks/web_probe/mem_probe.py."
  },
  {
   "area": "Overdraw: inherit_ui.gd _build_back(), reveal_fx.gd dim",
   "severity": "major",
   "problem": "About 7 full-screen blended layers are drawn every frame just for the background, and two full-screen ColorRects are drawn while fully transparent. The base INK ColorRect is completely covered by the opaque _bg, so it is wasted.",
   "evidence": "Probe mode layers. Codex page: 8 blocks of at least 0.3 screen, 7.3 screens in total (6.3 visible). Draw page: 9 blocks, 8.2 screens, including the alpha-0 _flash ColorRect and the reveal_fx.dim ColorRect. In the real hub the same page issues ~400 draw calls against 257 when opened alone, because the hud and touch canvas layers underneath still render.",
   "fix": "Set _flash.visible = _flash.color.a > 0.003, and do the same for Fx.dim. Remove the hidden base ColorRect. In _capture_bg(), bake dim plus the two vignettes (v, vr) into the captured background image so only one TextureRect is left. Optionally hide the hud canvas layers while the full-screen page is open (hero_select_ui has the same pattern)."
  },
  {
   "area": "Robustness: Esc/back during draw/fuse/synth animation (inherit_ui._unhandled_input, page_draw._bars, page_forge)",
   "severity": "major",
   "problem": "Pressing Esc, or tapping the top-left back button (still clickable at modulate 0.3), during the reel or reveal closes the whole UI. The draw has already been committed by InheritStore.draw, as fuse and synth are by their calls, so the player never sees the result. On a phone a stray tap on the corner loses a god-tier reveal.",
   "evidence": "Probe mode robust, test R1: Esc while the reel is spinning → UI freed, tree unpaused, 3D restored, draws 0→1, no result shown (_shots/preview/inh_rvmob_rob_esc_before_1.jpg). page_draw._bars(false) only fades _bar and does not disable _back. inherit_ui._unhandled_input closes unconditionally unless _modal is open.",
   "fix": "While the page is busy, treat ui_cancel and back as 'skip to result' (_reel.rush / _rv.skip, then _show_result) or ignore them. Disable _back during busy, and apply the same to page_forge's do_fuse, do_synth and do_decomp."
  },
  {
   "area": "Touch: inherit_card.gd _process hover tilt",
   "severity": "minor",
   "problem": "On touch devices the card stays tilted and zoomed toward the last touched point after the finger lifts. Mouse emulation never sends mouse_exited, so _hover stays true. DESIGN says tilt should follow the finger only while it is held.",
   "evidence": "Probe test R2: tap the centre card's top-right on touch, wait 2 s after release → _hover=true, _down=false, tilt (0.29, -0.04) rad, zoom 1.035, still lifted 8 px (_shots/preview/inh_rvmob_rob_touch_hover_1.jpg). The shell already disables parallax for touch; the card does not check touch.",
   "fix": "In _gui_input, clear _hover on release when the mouse event's device == InputEvent.DEVICE_ID_EMULATION, or when the shell or DisplayServer reports touch, only tilt while _down."
  },
  {
   "area": "Shader prewarm: reveal_fx.gd prime() for inherit_reel.gdshader",
   "severity": "minor",
   "problem": "prime() warms the reel shader by drawing it on a ColorRect, which is the rect/quad batch. The reel actually draws with RenderingServer.canvas_item_add_triangle_array, the polygon/attribute batch, which is a different GLES3 program variant. So the reel's real variant still compiles on the reel's first frame on web. Rays use a ColorRect, so their prewarm is correct.",
   "evidence": "draw_reel.gd _draw uses canvas_item_add_triangle_array, while reveal_fx.prime builds ColorRect.new() with the reel shader material. Not measurable on desktop because the NVIDIA driver caches GL programs.",
   "fix": "In prime(), draw the reel shader through an 8 px Control whose draw callback issues one small canvas_item_add_triangle_array, mirroring draw_reel._draw. Keep the ColorRect for rays."
  },
  {
   "area": "Web audio: inherit_ui.sfx(), assets/audio/inherit/*.ogg",
   "severity": "minor",
   "problem": "The 12 inherit .ogg files are not in the boot-time sample pre-registration, so on web the first play() of each decodes and registers synchronously. That lands exactly on climaxes such as reveal_4 (3.56 s) and reel_tick at reel start. Separately, sfx() applies Sfx.GAIN by name, so the inherit awaken.ogg picks up the global generated 'awaken' file's −5 dB.",
   "evidence": "audio_director._preregister() only registers Sfx.all_streams(). inherit_ui.sfx() loads SND_DIR + name + '.ogg' lazily and sets volume_db with Sfx.GAIN.get(snd). Durations: reveal_4 3.56 s, fuse 2.77 s, reveal_3 2.14 s, all mono 44.1 kHz. Bus usage is fine: Master only, no runtime add_bus.",
   "fix": "In inherit_ui._ready (behind the 0.2 s fade-in), on web call AudioServer.register_stream_as_sample for the 12 inherit streams, and the reel's two. Use a separate gain table for inherit sounds, or skip Sfx.GAIN when the stream came from SND_DIR."
  },
  {
   "area": "Resize mid-animation: page_draw.layout()",
   "severity": "minor",
   "problem": "layout() only re-places the idle-state widgets. The reel's width and needle, and the result-page cards, title, stamps and buttons, are not re-laid out. A mobile browser bar collapsing or expanding mid-draw therefore leaves the needle off-centre and the result off-centre.",
   "evidence": "Probe test R4: the window shrinks to 82% height while the reel spins → needle at x 525/1280 and the reel ends short of the right edge (inh_rvmob_rob_resize_1.jpg). After restoring the size, the result card and buttons sit about 140 px right of centre (inh_rvmob_rob_resize_3.jpg).",
   "fix": "In layout(), when _state is busy or result, re-place the reel (size and position from _us) and recompute _one_pose()/_grid() targets for the existing cards, title and buttons. The simplest version re-places only the result state."
  },
  {
   "area": "Pause + Engine.time_scale: inherit_ui._ready / hud._open_inherit",
   "severity": "minor",
   "problem": "Combat.tick(), which ramps Engine.time_scale back to 1, runs in main._process and so stops while the tree is paused. If the UI opens during a Combat.slowmo (hub arena, awakening build-up), the whole UI runs at 0.05–0.5× speed until closed: every _process dt and every tween is scaled, and reveal_fx.wait() sums dt, so a ×10 draw could take minutes.",
   "evidence": "combat.gd slowmo() sets Engine.time_scale = low and only tick() restores it; main.gd:1326 calls Combat.tick(dt) from main._process. hud._open_inherit() checks _cine_busy() and paused but not time_scale. Hero select shares the same gap.",
   "fix": "When manage_pause is set, have inherit_ui._ready save Engine.time_scale and set it to 1.0, and restore it in _restore(). Alternatively, hud._open_inherit returns when Engine.time_scale < 0.99."
  },
  {
   "area": "Esc with odds popup: page_draw._open_odds() / inherit_ui._unhandled_input",
   "severity": "minor",
   "problem": "With the 概率公示 popup open, Esc/back closes the entire UI instead of the popup, because _pop is a page child rather than the shell's _modal.",
   "evidence": "inherit_ui._unhandled_input only checks modal_open(), which looks at _modal; page_draw._open_odds creates its own _pop Control.",
   "fix": "Build the odds popup through shell.confirm-style modal plumbing, or have the shell ask the page (e.g. page.call('back')) before closing."
  },
  {
   "area": "Texture import: assets/inherit/card_back.png, card_back_mono.png",
   "severity": "minor",
   "problem": "Both card backs are imported VRAM-compressed (compress/mode=1), but the web export has vram_texture_compression/for_mobile=false. Phone browsers without S3TC decompress them on the CPU at load to RGBA8, and on desktop the fine gold line art gets DXT block artifacts. Every other UI texture in the project is lossless (mode 0).",
   "evidence": "grep compress/mode in the .import files: card_back and card_back_mono are mode 1; all 72 assets/ui/*.import are mode 0. export_presets.cfg: for_desktop=true, for_mobile=false. Both images are 512×768.",
   "fix": "Reimport both as lossless (compress/mode=0, keep mipmaps; reel_shader uses textureLod on the mono back)."
  },
  {
   "area": "Layout at 16:9 / small text: page_draw ×10 result, page_forge tile",
   "severity": "minor",
   "problem": "In the ×10 result the enlarged god-tier card overlaps the 新得 stamp of card 5 in the top row, and its own 觉醒 n/4 stamp covers its nameplate. The forge tile label 未得 is drawn at 19 px, below the 21 px rule. On 4:3 tablets the grow page puts all its content in the top half.",
   "evidence": "_shots/preview/inh_rvmob_perf_draw10_1.jpg and inh_rvmob_hub_draw10_1.jpg (1600×900 canvas). page_forge.gd:495 draw_string(..., 19, ...). The 4:3 sheet is in the scratchpad at rvmob_43_sheet.jpg.",
   "fix": "When a card is featured, reserve space or push the neighbouring stamps aside, and place the stamp under the enlarged card's scaled height. Raise 未得 to at least 21 px. Centre the grow layout vertically when the canvas is taller than 900."
  }
 ]
}