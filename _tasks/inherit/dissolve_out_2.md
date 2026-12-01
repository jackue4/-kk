The refined dissolve now fixes every blocker and major finding, and all 21 lab checks pass on desktop and on the web renderer (gl_compatibility). Matching frames from the two renderers look the same. The phone run (gl_compatibility, 740×360, lite) also passes t1, t4 and wave. I only created or changed files I own; no existing project file was touched.

Two gaps remain. Nothing has been run on a real phone, and the sounds were measured, not listened to. One unexplained skip also happened during the hidden-window runs (see "Still open").

## What changed, by critique finding

**Mask (shader and the CPU copy in `_field`)**
- **Ignition (blocker 2):** the noise is now scaled by `smoothstep(0, 0.45, d)`, so the ignition point is the lowest point on the whole card (measured on t0, small and t4: lowest value 0.000–0.002). The wind-up threshold goes from `m(ign) − 0.05` to `m(ign)`, so the first hole opens exactly where the card glows, including the tap case.
- **Rings and dark squiggles (blocker 1):**
  - Islands are softer (`smoothstep(0.74, 0.98)`, strength 0.06, only beyond 0.25 card widths from the ignition), so a hole now opens from its centre.
  - The island term is left out of the gradient, which is what was painting rings and far-away char lines.
  - The gradient clamp is 0.75–2.2× the plain distance term. With the critique's 1.35 upper limit the band shrank to a thin neon line wherever the noise was steep.
- **Card borders:** they burn early by 0.055 over a 0.14-card-width band. The slope (0.59) is kept below the distance term on purpose: the suggested 0.07/0.08 makes the edge band nearly flat, and the whole frame then glows as one strip.
- **Narrow strips:** a look-ahead that lands outside the card counts as burnt. Pixels removed this way keep only a faint glow; before, they drew the full hole glow, which caused the hollow violet arches.

**Edge look (finding 5)**
- Flame band is wider and varies more with flicker: `max(14·s, 5)·(0.65..1.35)`, coloured `mix(deep, hot, k_fl²)`.
- Char is lighter, and its darkest part sits under the flame's fade-out, so there is no dark ring outside a bright tube.
- Finer jaggies reduced: fine noise weight 0.03, R noise read at mip level 1.6.
- Palettes now shift hue as well as brightness, like real fire. 玄 and 天 use the critique's values, and 灵 goes from yellow-jade to teal.
- Edge width on small cards: `dslv_wk = clamp(sqrt(card width/255), 0.65, 1)`.

**Timing (finding 4)**
- The threshold follows burnt area (`a = u^1.5` read from the sorted grid), so ignition is slow and the last 10% of the card burns in about 6% of the time.
- Per-tier speed 1.35 / 1.25 / 1.15 / 1.05 / 1.0. Totals: 凡 1.68 s, 灵 1.85, 玄 1.93, 天 2.10, 神 2.33. A wave of 10 cards takes 2.8 s.

**Particles and the gather**
- Embers rise faster (curl 110, upward pull 240), live shorter (0.28–0.62 s), have longer streak tails and smaller halos, and darken from 45% of their life.
- Flame wisps are smaller and front-loaded; at the critique's size they lingered as big smears.
- Smoke is lighter grey at lower opacity and only starts once the tier glow has faded.
- Sparkles behind flying shards drop to 25% in lite mode.
- Gather: every ember on a card spins the same way, so the vortex is visible. Spin is 3.5–5.5 rad, and 90% of embers gather after u = 0.7, plus a burst of 24 at `T_POP − 0.25`. Shards pop out of the centre to their slots with an overshoot, and the trail is wider.

**Wind-up:** glow +0.35; the ignition dot is 10+16·heat with its core in the tier's bright colour and stronger flicker.

**Sound (finding 10)**
- The burn sound is re-made as a level 1.28 s crackle (`make_dissolve_sfx.py`). Loudness now follows the burnt area: −23 dB at ignition, −9 dB mid-burn, −16 dB on the last pieces, then a 0.18 s fade.
- If frame drops make the file run out before the card is gone, it restarts mid-file.
- Ignition plays at `_ta − 0.09` s, so its peak lands on the first hole.
- Shard tinks share one queue across all effects: at least 45 ms apart, dropped if more than 0.12 s late, rising in pitch and resetting after 0.7 s of quiet. A wave plays 43–45 tinks for 170 shards.
- In a wave the ignition sound plays for every second card and the form sound for every third.

**Skip:** fast-forwards the burn in 0.12 s and fades particles over 0.15 s. Shards are credited at once, with one counter flash and tink; the burn sound fades over 60 ms. `finished` fires when the burn completes.

**Performance**
- The card is hidden after it has burned (`modulate.a = 0`; `restore()` fades it back).
- All particles are batched into one triangle array per layer, with ember tails as stretched quads.
- The shader returns early for transparent margin pixels and for pixels far from the front. All derivatives are taken before those branches and every texture read after them uses explicit LOD.
- The heat shimmer is 0.7 px.
- The effect layer defaults to the higher of the card's and the target's canvas layer, plus one.

## Measurements (GTX 1050 Ti, shared with other processes)

| | Desktop | Web renderer |
|---|---|---|
| One stage card mid-burn, extra GPU | +0.135 ms (was 0.39) | +0.26 to +0.65 ms (noisy) |
| 12 small cards all mid-burn | +0.67 ms (was 1.52) | +0.52 to +0.90 ms |
| Draw calls, single card (idle → peak) | 57 → 64–77 | same |
| Draw calls, wave | 310 → 331 | same |

- **CPU:** the effect costs about 0.51 ms per frame. Starting it costs 1.1–2.2 ms, plus 2.6–4.6 ms of grid building spread over the wind-up frames. `prime()` costs 6–10 ms.

## How to wire it in

1. **Card shader:** the same six one-line insertions as before, listed in `make_lab_card.py` `PATCHES`. I re-ran it against the current `inherit_card.gdshader` and the output is identical.
2. **`page_forge.do_decomp`:** replace the crack and spin code with:
   ```gdscript
   var fx := Dissolve.play(_card, {"tier": t, "shards": got, "skippable": false, "sfx": Callable(shell, "sfx"),
       "target": <the counter Label itself>, "on_arrive": func(a, got_so_far, total): <show before + got_so_far, bump>})
   await fx.finished
   Dissolve.restore(_card)
   ```
   - Call `fx.skip()` from `tap_skip()`, and `Dissolve.prime()` in `enter()`.
   - Pass the counter Label, not `shell.counter_pos()`; that returns coordinates in the inherit UI's own space.
   - `Store.decompose()` credits the shards before the animation, so the top bar should show the pre-decompose value and count up in `on_arrive`.
   - Pass `"layer"` only if a modal sits above the top bar.
3. **Multi-card:** `Dissolve.decompose_all(cards, {"target": {tier: label}})`.

## Still open
- **Unexplained skip:** one t0 run in the hidden test window skipped itself at about 0.75 s with no input I sent. It did not happen again in 16 further case runs. The triggering event is now recorded in `skip_log` and printed by the lab. The planned wiring uses `skippable: false` with the page's own tap handler, which avoids the built-in catcher.
- **Far edge:** the side of the card farthest from the ignition still often burns last as a strip along that border. It now has flame on the inner side only and is gone in about 0.1 s. A stronger border term turns it into a strip sandwiched between two fronts.
- **玄 (azure):** a few jagged tongues still look slightly electric at 1× size. 灵 and 天 read as spirit fire.
- **神 shards** hover about 0.3 s before flying, because of the stagger plus hold; this could be tightened.
- **Text pass:** the heat shimmer is not applied to the name and badge pass.

To re-run the lab: `python -I _tasks/trailer/run_hidden.py . _shots/dslv --resolution 1600x900 --fixed-fps 60 --audio-driver Dummy [--rendering-method gl_compatibility] -s res://_tasks/inherit/dissolve_lab.gd -- --case=all --tag=X`. The lab also takes these flags:
- `--perf`: timings.
- `--lite`: phone mode.
- `--field`: dumps the CPU mask with contour lines to `dslv_field_<case>.jpg`.
- `--snd`: logs the burn-sound loudness every 50 ms.

The sealed-card case now has no count badge, so the lock is visible; it burns with the card.

Files are in `D:/GodotProjects/修仙游戏`:
- `shaders/inherit_dissolve.gdshaderinc`
- `scripts/inherit/dissolve_fx.gd`
- `assets/audio/inherit/dissolve_ignite.ogg`, `dissolve_burn.ogg`, `dissolve_form.ogg`, `dissolve_tink.ogg`
- `_tasks/inherit/dissolve_lab.gd`, `make_dissolve_sfx.py`, `lab_card.gdshader`
- Contact sheets in `_shots/preview/`:
  - one per case: `dslvsheet_<case>fd_1.jpg`, cases t0, t1, t2, t3, t4, seal, tap, small, skip
  - `dslvsheet_cmp_final.jpg`: desktop and web renderer side by side
  - `dslvsheet_wavefc_1.jpg`: wave, web renderer
  - `dslvsheet_wavefm_1.jpg`: wave, phone size
  - raw frames: `dissolve_<case>{fd,fc,fm}_<n>.jpg`