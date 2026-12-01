I've built the card burn (dissolve) effect to replace the lightning crack, but it isn't wired into the forge page yet. All 21 lab checks pass in both the desktop renderer and the web/phone (gl_compatibility) renderer, and the frames from the two match. I didn't touch any existing file because the other workflow is editing them, so the integration below is still to do. I also can't hear audio: the four new sounds were only measured, not listened to.

**What it looks like now** (checked frame by frame at real stage size, 0.85×, every 50 ms)
- **Wind-up, 0.22 s:** the card lifts a little, wobbles, its tier glow brightens, and a lower corner (or the tapped point) glows hot.
- **Burn, about 1.0 s:** the hole spreads in rounded tongues with a few small holes opening ahead of the front. The edge goes, from the burnt side inwards: a short glow inside the hole, a white-hot line that flickers, a wide band of flame in the tier colour, a dark scorched zone with dull ember light, then the untouched card. Tier colours: 凡 amber, 灵 jade, 玄 azure, 天 violet, 神 gold-red. The ×N badge, the name text and the 神 floating dragon burn with the card on the same front.
- **Particles:** small flame wisps, embers, ash flakes and smoke come off the burning edge, more of them the longer the edge is. The panel behind the card is lit around the fire, and the card's shadow shrinks as it burns.
- **Shards, from about 1.14 s:** embers spiral into the card centre, shards (up to 10 shown, splitting the full count) pop out with a star glint, then fly on varied arcs with soft trails to the tier counter. Each arrival flashes and bumps the counter.
- **Total time:** 2.0 s for 凡, 2.35 s for 神 (40 shards). A wave of 10 cards takes 2.85 s, each card lit at its own point, and its shards stream to the right counters.
- **Tap to skip:** the card disappears at once and every shard is credited immediately.

Early versions read as glowing cracks, the thing you rejected. Thin bright lines, very jagged edges and a symmetric glow made the 玄/天 tiers look like electricity. Those were fixed one by one until the blue and purple read as spirit fire.

**Cost** (GTX 1050 Ti, same-process comparison)
- **GPU:** one large card mid-burn adds 0.14–0.35 ms on desktop and 0.42 ms on the web renderer. Twelve small cards add about 0.45–0.65 ms. Nothing extra when no card is burning.
- **CPU:** starting a burn costs about 2 ms, and its setup spreads another ~5 ms over the first five frames. The effect then costs about 0.4–0.5 ms per frame. Call `prime()` when the forge page opens to load its resources early (5 ms); otherwise that loads on the first decompose.
- **Phone mode** (`Vfx.lite`) halves the particles. At 740×360 the edge stays in the same proportion.

**How to wire it in**
1. **Card shader:** six one-line insertions, listed exactly in `make_lab_card.py`. That script makes the lab copy and doubles as the patch to apply to `shaders/inherit_card.gdshader`.
2. **`page_forge.do_decomp`:** remove the shake, `_rv.crack`, squash-and-spin and `fly_tex` loop, and use this:
   ```gdscript
   var fx := Dissolve.play(_card, {"tier": t, "shards": got, "skippable": false, "sfx": Callable(shell, "sfx"),
       "target": <the counter Label, or a Callable returning its point>, "on_arrive": func(a, got_so_far, total): ...})
   await fx.finished
   Dissolve.restore(_card)   # card fades back in for the next copy
   ```
   Call `fx.skip()` from `tap_skip()`. Call `Dissolve.prime()` in `enter()`. `Dissolve.decompose_all(cards, {"target": {tier: counter}})` covers a multi-card decompose.
3. **Web sound pre-registration:** add the four `dissolve_*` sound names to the inherit UI's sound list, or rely on `prime()` registering them.

**Still open**
- Not tested on a real phone.
- The noise copy used for the CPU-side calculations adds about 196 KB to the package.
- Before I restricted skip to left-click and touch, the hidden test window twice skipped an effect without any input I could identify. It hasn't happened since.

To re-run the lab: `python -I _tasks/trailer/run_hidden.py . _shots/dslv --resolution 1600x900 --fixed-fps 60 --audio-driver Dummy [--rendering-method gl_compatibility] -s res://_tasks/inherit/dissolve_lab.gd -- --case=all --tag=d` (also `--perf` for timings, `--lite` for phone mode).

Files are in D:/GodotProjects/修仙游戏:
- shaders/inherit_dissolve.gdshaderinc
- scripts/inherit/dissolve_fx.gd
- assets/inherit/dslv_dot.png, dslv_smoke.png, dslv_star.png, dslv_noise_cpu.png
- assets/audio/inherit/dissolve_ignite.ogg, dissolve_burn.ogg, dissolve_form.ogg, dissolve_tink.ogg
- _tasks/inherit/dissolve_lab.gd, lab_card.gdshader, make_lab_card.py, dissolve_sheet.py, dissolve_zoom.py, make_dissolve_sfx.py, make_dissolve_tex.py
- _tasks/inherit/raw/sfx/dissolve_*.mp3 (original generated sounds)
- Contact sheets: _shots/preview/dslvsheet_t4c_1.jpg, dslvsheet_cmp.jpg (desktop vs web side by side), dslvsheet_waved_1.jpg