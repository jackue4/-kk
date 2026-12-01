{
 "summary": "The burn is a clear step up from the lightning crack, but it is not yet at the level the user asked for, so I would not integrate it as is. I re-ran every lab case on desktop (tag xd) and on the web renderer gl_compatibility (tag xc). All 21 checks pass on both. Matching frames from the two renderers look the same in every case I compared (t0, t1, t2, t3, t4 and seal). I also ran t1, t4 and wave at phone size 740x360, web renderer, lite mode (tag xm), and a perf run.\n\nWhat already works: all card layers share one mask, so nothing lags behind or pops out of step (frame, art, foil/holo, the 神 dragon art and card-edge flames, the ×3 and 新 badges, the name). Each tier has its own fire colour. There is no full-screen flash. The panel behind the card is lit by the fire. Shards pop with a star glint, arcs vary, and each arrival flashes the counter and bumps it.\n\nAt real size there are four problems a demanding eye will see at once:\n1. **Small holes that open ahead of the front become rings.** The ring of flame or char appears around a disc that is still intact, and the centre then vanishes in a frame or two. On small cards they leave dark squiggles that look like cracks.\n2. **The burn does not start where the card glows.** In the tap case two holes open on either side of the tapped point.\n3. **The edge often reads as a thin glowing crack.** This is worst for 灵 (jade), 玄 (blue) and 天 (violet), and at phone size, because the flame band is narrow and has dark on both sides.\n4. **The end drags.** Thin strips along the card borders and floating rings keep burning for 0.3–0.45 s after about 85–95% of the card has gone.\n\nThese are fixable at the parameter level (see findings). Smaller issues: embers drift around like dust instead of rising; the swirl into the centre doesn't read; the wind-up glow is white for 凡 (silver) and the ignition dot looks like a lamp; the four sounds are timed off against the picture; a wave can stack too many shard sounds; skip gives no feedback.\n\nPerf on my run (a GTX 1050 Ti shared with other Godot processes, so noisy): one big card mid-burn adds 0.345 ms GPU, and 12 small cards add 1.34 ms (the report said 0.45–0.65 ms). The CPU driver averages 0.48 ms per frame, the `prime()` step costs 11.6 ms (the report said 5), and starting a burn costs 3.9 ms plus 5.8 ms of setup spread over the wind-up.\n\nI changed no prototype files. The new image files below are only cropped and tiled lab frames under `D:/GodotProjects/修仙游戏/_shots/preview/`: `crit_t0_a.jpg`, `crit_t0_b.jpg`, `crit_t0_c.jpg`, `crit_t2_a.jpg`, `crit_t2_b.jpg`, `crit_t2_c.jpg`, `crit_t3_a.jpg`, `crit_t4_a.jpg`, `crit_t4_b.jpg`, `crit_t4_c.jpg`, `crit_tap.jpg`, `crit_isl.jpg`, `crit_ign.jpg`, `crit_cmp_a.jpg`, `crit_wave.jpg`, `crit_small.jpg`, `crit_seal.jpg`, `crit_skip.jpg`, `crit_mob.jpg`, `crit_emb.jpg`, `crit_t1.jpg`. Raw frames are `dissolve_<case>{xd,xc,xm}_<n>.jpg` in the same folder. The tiling helper is `C:/Users/CHENYA~1/AppData/Local/Temp/claude/3d0bfcec45353c24/63ceacef-5f49-4a48-9400-2db2f6b9439b/scratchpad/tile.py`.\n\nFix order: findings 1, 2, 3 and 4 first, re-shoot all cases at 50 ms, then 5–8.",
 "findings": [
  {
   "area": "Shader mask: small holes that open ahead of the front (island term) and how far each pixel is from the edge",
   "severity": "blocker",
   "problem": "Each small early hole shows up first as a ring of flame and char around a disc of card that is still intact. When the threshold finally reaches the hole's flat floor, the whole floor disappears within one or two frames, so it pops. Far ahead of the front, the steep rims of these holes are drawn as thin dark char outlines: on big cards they look like black ink splatters, on small cards like dark cracks. That is the very look the user rejected.",
   "evidence": "crit_isl.jpg (t2 0.65→0.80 s, desktop and web renderer identical): a crescent, then a full blue ring with pink card still inside, then the centre burns out. Also visible in crit_t2_a.jpg (0.75 s, several hollow 'O' rings), crit_t4_a.jpg (0.40 s name plate and 0.60 s dragon chin), crit_t0_b.jpg and crit_emb.jpg (t1 0.70–0.80 s). In crit_small.jpg (0.40–0.70 s) dark squiggly crack-like lines cover the intact card. Cause: dslv_apply estimates distance to the edge as (m−t)/|∇m|, and that gradient includes the steep smoothstep(0.76,0.92) rim of the island term. On the rims the gradient is about 5–8× the distance term's, so pixels whose m−t is still large get painted as flame or char. The flat island floor has a small gradient, so it reads as intact until t passes it.",
   "fix": "(a) In dslv_apply, clamp the gradient: `float gl = clamp(length(f.zw), 0.5 / dslv_card.x, 1.8 / dslv_card.x);`. (b) Only colour the edge where the mask value is genuinely close to the threshold: `float near = 1.0 - smoothstep(0.03, 0.06, f.x - dslv_t);` then multiply k_core, k_fl, k_ch and spk by near (and use near in the soft keep). (c) Soften the islands and keep them away from the ignition point: `isl = smoothstep(0.70, 0.98, g + nr*0.06)`, DSLV_ISL 0.13→0.08, gate smoothstep(0.1,0.35,d)→smoothstep(0.25,0.5,d). Change the same constants in dslv_eval, dslv_field_s and dissolve_fx.gd _field/ISL. Optionally leave the island term out of the gradient altogether and keep it only in m."
  },
  {
   "area": "Shader mask and wind-up: the burn does not start at the ignition point",
   "severity": "blocker",
   "problem": "The hot spot glows at the chosen point (or where the player tapped), but the first hole opens somewhere else. Sometimes two holes open on either side of the hot spot, and orange patches appear around the card while the spot is still heating.",
   "evidence": "crit_tap.jpg: tap at (0.58, 0.32). At 0.30–0.40 s two holes open left and right of the glowing spot like eye sockets, and the spot itself is still intact. crit_ign.jpg (t0, desktop and web): at 0.15–0.25 s orange patches appear above the name plate, at the '霞' character and at the card corner; at 0.30 s the first hole opens to the right of the white-hot spot. In t1 (crit_t1.jpg, 0.35 s) and t2 (0.35 s) the first hole opens at the card border, not at the glow. Cause: the noise term reaches about ±0.3 card widths while d is 0 at the ignition point, and the wind-up drives the threshold to the global minimum m0 wherever the noise is lowest.",
   "fix": "Make the noise grow with distance so the ignition point is the global minimum: `m = d + AMP*(WG*ng + WR*nr + W2*nb) * smoothstep(0.0, 0.45, d) - isl*ISL*smoothstep(0.25, 0.5, d)`. Apply it in dslv_eval, dslv_field_s and _field, and multiply the noise gradient by the same factor (ignoring the factor's own derivative is fine). With AMP 0.16, m stays ≥ ~0.1 at d = 0.2–0.45, so the heat spot and the first hole coincide and fronts get more ragged as they grow. In the wind-up, ramp _th from −0.05 to 0.0 instead of m0−0.13 to m0−0.004."
  },
  {
   "area": "Shader mask: strips left along the card borders and floating rings at the end",
   "severity": "major",
   "problem": "The last 10–15% of the burn is long glowing strips along the card's right, top, left or bottom border, plus hollow rings floating in empty space, with flame on both sides. They read as neon tubes or filaments.",
   "evidence": "crit_t0_a.jpg 0.75–0.85 s and crit_t0_c.jpg 0.90–1.10 s: right and top border strips, then a floating orange 'O' at top right at 1.05–1.10 s. crit_t2_a.jpg 0.75 s: left border strip; 1.00–1.10 s: hollow remnant rings. crit_t3_a.jpg 0.85–0.95 s, crit_tap.jpg 0.80–1.10 s (violet arches along the bottom), crit_small.jpg 0.80 s (left border), crit_mob.jpg t4 1.05 s. Cause: the distance from a point meets the card borders side-on, so the front runs parallel to them. The thin-strip test treats everything outside the card as unburnt (d is clamped there), so the strip between the front and the card's physical edge survives. High points of the mask become pillars that burn last.",
   "fix": "Make the card's borders burn first, as real paper edges do: `vec2 lpc = clamp(dslv_lp, vec2(0.0), dslv_card); float sdn = min(min(lpc.x, dslv_card.x-lpc.x), min(lpc.y, dslv_card.y-lpc.y)) / dslv_card.x; m -= 0.07 * (1.0 - smoothstep(0.0, 0.08, sdn));`. Mirror it in _field. In the thin-strip test, treat a look-ahead point outside the card as burnt when the pixel is already inside the flame band: `vec2 la = dslv_lp + gdir*7.0*s*spl; float out_ = step(0.5, float(any(lessThan(la, vec2(0.0))) || any(greaterThan(la, dslv_card)))); m_ahead = mix(m_ahead, dslv_t - 1.0, out_ * step(e, 7.0*s));`. With fixes 1(a)(b) and 4 in place, the remaining pillars glow and shrink instead of forming rings."
  },
  {
   "area": "Driver timing (dissolve_fx.gd _tick)",
   "severity": "major",
   "problem": "Nothing controls how fast the burnt area grows, so the main burn is fast and the tail is long and dull. The threshold curve cu = 0.62u + 0.38·smoothstep(u) also slows down at the end: its slope is 0.62 at u = 1 against 1.19 mid-burn.",
   "evidence": "Tap case: about 85% of the card is gone by 0.70 s, then 0.45 s of strips along the bottom (crit_tap.jpg). In t0, the last ~15% of the area takes 0.85→1.24 s (crit_t0_c.jpg). Shards pop at 1.14 s while strips and rings are still burning.",
   "fix": "Drive the threshold by burnt area using the sorted grid the driver already builds: `var a := pow(u, 1.5); var fi := a * float(_gm.size() - 1); var i0 := int(fi); _th = lerpf(_gm[i0], _gm[mini(i0 + 1, _gm.size() - 1)], fi - i0);` with a small margin at u = 1. That gives a slow ignition, a steady middle, and the last 10% of the area in about 6% of the time, for any ignition point. Also scale speed by tier so frequent 凡 decomposes are not 2.0 s: speed 1.35, 1.25, 1.15, 1.05, 1.0 for 凡 to 神."
  },
  {
   "area": "Shader edge look (flame band and char zone) at gameplay and phone size",
   "severity": "major",
   "problem": "Too often the front is a thin, jagged bright line with dark on both sides (the burnt hole on one side, near-black char on the other). That reads as a lava crack or lightning. It is worst for 灵, 玄 and 天, and at phone size.",
   "evidence": "crit_t1.jpg 0.50–0.65 s (thin jade line), crit_t4_a.jpg 0.60 s (thin red line through the dark char), crit_t3_a.jpg 0.45–0.55 s (jagged violet spikes), crit_mob.jpg at 740x360 (t1 0.45–0.60 s looks like an electric arc; t4 0.60 s). At phone stretch 0.4, wf = max(11·0.4, 3.2)·(0.5..1.5) gives only 1.6–4.8 px of flame next to 7 px of near-black char (mix 0.92). Most of the band is the deep colour because of the k_fl³ mix. The fine B noise (W2) and R at LOD 1.0 make small jaggies.",
   "fix": "Band: `wf = max(14.0*s, 5.0) * (0.8 + 0.4*fk)`; flame colour `mix(deep, hot, k_fl*k_fl)` instead of the cube. Char lighter and narrower: wch 18→12, scorch multiplier 0.5→0.7, `col = mix(col, dslv_char.rgb, smoothstep(0.6, 1.0, k_ch) * 0.6)`. Fewer jaggies: DSLV_W2 0.06→0.03, DSLV_LOD 1.0→1.6. Palettes: 玄 deep (0.16,0.46,1.0), hot (0.62,0.9,1.0); 天 deep (0.66,0.30,1.0), hot (0.95,0.72,1.0). More flame volume from the edge particles: WISP_D 0.2→0.35, size 9–17→12–22·kz, alpha 0.3→0.4."
  },
  {
   "area": "Particles: ember motion and density",
   "severity": "minor",
   "problem": "Embers wander in every direction and stay spread evenly over the burnt area, so they read as floating dust or a starfield rather than sparks rising off the edge. The lateral drift (curl, 260) is stronger than the upward pull (buoyancy, 170). Lite mode does not reduce the sparkles behind flying shards.",
   "evidence": "crit_tap.jpg 0.80–1.10 s, an even violet starfield. crit_t4_a.jpg 0.90–1.00 s, about 140 particles spread over the whole area. Peak particle counts: t1 lite 79 against 87 in full mode, because the flight sparkles (kind 2, 55% chance per frame per shard) ignore lite.",
   "fix": "In _step_particles: curl 260→110, buoyancy 170→240, damping 1.5→1.2. In _spawn_ember: initial vy −150..−45 → −200..−80, life 0.5–1.15 → 0.35–0.8. EMBER_D 0.34→0.22. Fade ember colour toward dark from f = 0.45. In _fly, use a sparkle chance of 0.55 normally and 0.25 in lite."
  },
  {
   "area": "Shard condensation: embers swirling into the centre",
   "severity": "minor",
   "problem": "The 'embers swirl inward and condense' beat does not read. What shows is a soft glow ball with scattered short streaks; the spiral turns only 1.2–2.4 rad and the gathering embers are as small as ordinary ones.",
   "evidence": "crit_t4_b.jpg 1.05–1.20 s: glow ball plus randomly oriented streaks, no visible vortex. The pop, star glint and arrival (crit_t4_c.jpg) work well.",
   "fix": "Gathering embers: spin e[9] = ±(3.5–5.5) rad, size 2.5–3.5·kz, tail factor 0.016→0.03. Gather ratio 0.65→0.9 for u > 0.7, plus a burst of about 24 extra gathering embers from the remaining edge at T_POP − 0.25. Make the trail behind flying shards a bit wider and softer: ribbon w0 11→16·kz with an additive glow under the head."
  },
  {
   "area": "Wind-up: tier glow and ignition dot",
   "severity": "minor",
   "problem": "For 凡 the wind-up glow turns into a large white halo, because 凡's card colour is silver; it reads as holy light rather than 'about to catch fire'. The ignition dot is a big white-yellow lamp (up to 48·kz px with a 0.45 white core), not a hot point.",
   "evidence": "crit_t0_a.jpg 0.25 s and dslvsheet_t0xd_1.jpg 0.15–0.35 s (white halo); crit_ign.jpg 0.15–0.25 s (lamp-like blob).",
   "fix": "In the wind-up, glow +0.65 → +0.35 and let the panel light carry the warmth. Ignition dot size 18+30·heat → 10+16·heat; draw the core in pal[1] instead of pal[0]; flicker amplitude 0.15→0.3."
  },
  {
   "area": "Small cards (0.42 scale, wave)",
   "severity": "minor",
   "problem": "The edge width is constant in screen pixels, so on a ~126 px card the flame band plus char covers about 25% of the card width. Small cards look smeared in lava or slime instead of burning from a point.",
   "evidence": "crit_wave.jpg 1.10 s (the 神 card is almost entirely red-orange); crit_small.jpg 0.40–0.60 s (wide pale-green haze).",
   "fix": "Set dslv_wk from the driver: `clamp(sqrt(card_screen_width / 255.0), 0.65, 1.0)`. Scale wisp and ember size by the same factor."
  },
  {
   "area": "Smoke",
   "severity": "minor",
   "problem": "The smoke sprites are darker than the card's glow behind them, so they show up as dirty smudges across the halo. On the dark panel itself they are invisible.",
   "evidence": "crit_t0_a.jpg 0.25–0.35 s: dark smudge over the left glow.",
   "fix": "Smoke colour luminance 0.09 → about 0.3 and alpha 0.09–0.14 → 0.06–0.10, or drop smoke while the glow is still visible."
  },
  {
   "area": "Sound timing (dissolve_fx.gd _sound_timeline, _play_bed, skip; measured from the .ogg files)",
   "severity": "major",
   "problem": "The four sounds are timed off against the picture. The ignition 'fwoomp' is loudest about 0.15 s before the first hole opens. The crackling burn sound gets loudest near the end, when the visible fire is shrinking, then drops 33 dB within 50 ms. Skip cuts the burn sound off abruptly and plays nothing. In a wave, every card's shard sounds are spaced independently, so 60+ 'tinks' can stack up, and ten ignition sounds fire 0.11 s apart like a machine gun.",
   "evidence": "Measured envelopes: dissolve_ignite.ogg is loudest at 0.05–0.10 s and is played at T_ANT×0.12 = 0.026 s, while the hole opens at about 0.25–0.30 s. dissolve_burn.ogg rises from −51 dB to −20 dB at 0.70–0.85 s, then drops to −58 dB. skip() calls _bed.stop() and marks shards arrived silently. _tink_last is per instance.",
   "fix": "Play ignite at _ta − 0.10 (about 0.12 s) and start the burn sound at _ta. Each frame set `_bed.volume_db = -10 + 20*log10(clamp(flen / flen_peak, 0.2, 1.0))`, using the edge length the driver already computes. On skip, fade the burn sound over 60 ms and play one tink plus one counter flash. Share the tink spacing across a wave (a static last-tink time, 45 ms gap, drop a tink if it is more than 0.12 s late, rising pitch ladder that resets per wave). Play the ignition sound only for every second or third card in a wave."
  },
  {
   "area": "Skip behaviour",
   "severity": "minor",
   "problem": "Skip is clean but a hard cut. In one frame the card vanishes, all particles are cleared and the counter jumps to the total, with no flash or sound.",
   "evidence": "crit_skip.jpg: frame 13 shows the card burning; frame 14 is empty and the counter reads 40.",
   "fix": "Fast-forward over 0.1–0.15 s instead: tween dslv_t to m1 in 0.1 s, fade particles out over 0.15 s rather than clearing them, and play one arrival flash and sound at the counter."
  },
  {
   "area": "Heat-shimmer distortion across layers",
   "severity": "minor",
   "problem": "The 1–2 px heat-shimmer distortion is applied to the card pass only. The text and badge pass (UV < 1.5) is not distorted, so text separates from the card underneath it near the edge by about 1–2 px.",
   "evidence": "lab_card.gdshader: `lp = dslv_warp(lp)` is applied only in the UV ≥ 1.5 branch. At 50 ms captures it is hard to see, but it does break the 'every layer moves together' goal.",
   "fix": "Lower the distortion amplitude 1.3 → 0.7, or skip it inside the name plate and badge areas, or apply the same offset to the text pass's UV in texel units."
  },
  {
   "area": "Performance after the burn and on mobile",
   "severity": "minor",
   "problem": "After the burn the card keeps the dissolve switched on (dslv_on = 1, threshold pushed past the maximum), so it is fully transparent but still runs the whole card shader plus about 21 extra texture reads per pixel until restore() or free. In decompose_all, all ten cards keep paying this cost. Each ember's tail is a draw_line between two textured rects, which probably breaks draw batching on the web renderer. Cost numbers were higher on my run than in the report.",
   "evidence": "_end_burn only pushes the threshold past the maximum. My --perf run: one big card +0.345 ms GPU, 12 small cards +1.34 ms (the report said 0.45–0.65), driver 0.48 ms/frame, prime 11.6 ms (the report said 5 ms). Other Godot processes were sharing the GPU.",
   "fix": "In _end_burn, hide the card (card.visible = false, with restore() setting it back), or set self_modulate.a = 0, which restore() already resets. Draw ember tails as stretched quads using the dot texture. Count draw calls on the web renderer (Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME) at the peak of a t4 burn and of a wave."
  },
  {
   "area": "Integration notes (page_forge.do_decomp / inherit_ui)",
   "severity": "minor",
   "problem": "Four risks for the planned wiring. (1) The effect layer defaults to the card's canvas layer + 1, which may sit under the inherit top bar or modals, so shards would fly behind the counters. (2) shell.counter_pos() returns coordinates in the inherit UI's own space, not canvas coordinates, so passing it as a Callable can miss the counter if that UI root is scaled. (3) Store.decompose() credits the shards before the animation starts, so the top bar would already show the final number. (4) The sealed-card lock (drawn at c+(104,84)k) is hidden under the ×3 badge in the lab, so I could not check that the lock burns with the card.",
   "evidence": "page_forge.gd lines 1354–1440 (the old code calls refresh_top on the first arrival); inherit_ui.gd lines 847–857 (counter_pos and to_ui); inherit_card.gd around line 478 (_draw_lock).",
   "fix": "Pass {'layer': <above the top bar>} and the counter Label itself as target. Have the top bar show the value before the decompose and count it up in on_arrive (before + got_so_far). Add a lab case with cnt = -1 for the sealed card so the lock is visible while it burns."
  }
 ]
}