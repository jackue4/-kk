# report_assets: art and audio for 上古传承

All requested images and sounds are made, imported, and pass an in-engine check (`INHERIT_ASSETS PASS`). The project script check still reports `bad=0`. I could not write `_tasks/inherit/report_assets.md`: the harness blocks report files from subagents, so this text is the report. Nothing was committed or deployed.

## 1. Material icons are at two paths

`scripts/inherit/inherit_defs.gd` (another worker's file) loads the material and shard icons from a `mats/` folder: `MAT_ICON` → `res://assets/inherit/mats/{shougu,lingjing,guhun}.png` and `SHARD_ICON` → `res://assets/inherit/mats/shard.png`. My brief asked for `assets/inherit/mat_*.png` and `shard.png` instead. So that either path works, I wrote both:
- **`assets/inherit/mats/*`** is the main set. `InheritDefs.mat_tex(k)` and `InheritDefs.shard_tex()` read it.
- **`assets/inherit/mat_shougu.png`, `mat_lingjing.png`, `mat_guhun.png`, `shard.png`** are identical copies under the brief's names.

**Decision needed:** once the UI is confirmed to load these icons only through `InheritDefs`, delete the four top-level copies. They add about 190 KB to the web package.

## 2. Images

Six images were generated with `gpt-image-2`, all kept, total cost about $0.093, with no quota errors. Raw downloads are in `_tasks/inherit/raw/` (which has a `.gdignore`). Every prompt is stored word for word in `PROMPTS` inside `_tasks/inherit/make_assets.py`.

| Path | Size | What it is | How it was made (request_id) |
|---|---|---|---|
| `assets/inherit/mats/shougu.png` (copy `mat_shougu.png`) | 192² | 兽骨: chubby ivory bone with a smiling face, a crossed fang, and a gold band with a paw medallion | `edit_image` using `hualong.png` as the style reference; `2b380dfa-7121-4574-b232-90870fad023b` |
| `assets/inherit/mats/lingjing.png` (copy `mat_lingjing.png`) | 192² | 灵晶: cluster of cute aqua-cyan candy crystals with a face, gold ring with a diamond gem, sparkles | `edit_image` using the bone image as the style reference; `af40749c-7cdb-4e8d-b171-8da1f37155d0` |
| `assets/inherit/mats/guhun.png` (copy `mat_guhun.png`) | 192² | 古魂 (rare): glowing violet-to-cyan ghost-flame orb with a gold crown and jade bead, swirl-medallion belt, floating soul sparks | `edit_image`; `ce8f9c5e-44a6-4537-b898-c99a0a4fcac1` |
| `assets/inherit/mats/shard.png` (copy `shard.png`) | 192² | 传承碎片: a neutral white/grey crystal shard plus two chips. It is kept bright enough (luminance 0.42–1.0) that tinting by `TIERS[t].col` never turns it black | `edit_image` on a grey background; `06362bc8-799f-45a5-bc1b-e5eae7166409`. Background removed, then desaturated |
| `assets/inherit/mats/shard_0..4.png` | 192² | Optional shards already tinted per tier, with the brightest highlights kept white (a plain tint cannot do that). They look a little livelier than the tinted neutral shard | Made from `shard.png` |
| `assets/ui/meta_icon_inherit.png` | 256², white + alpha | 传承 dock icon: ink-brush dragon pearl with flame wisps above a half-unrolled ancient scroll. Same dry-brush style as the hero / prep / shop / rank icons. Strokes were thickened so it still reads at 56 px and 44 px | `generate_image` 1536×1024 with two candidates, left one used; `6dd43641-df4e-46b1-ab51-7445f09e4bcb` |
| `assets/inherit/card_back.png` | 512×768 | Card back for the draw reel: deep indigo lacquer, gold double border, cloud corners, a central bagua and taiji medallion, clouds, flames, star dots. Symmetric, with rounded corners (radius 26) in alpha | `generate_image` 1024×1536; `489079a7-068a-46d5-a04e-a24dc8f6de30` |
| `assets/inherit/card_back_mono.png` | 512×768 | Greyscale version of the card back (dark base, bright lines) for tinting to any tier colour. Checked with green, blue, purple and gold | Made from `card_back.png` |
| `assets/inherit/rays.png` | 512² | Starburst with 28 rays of uneven length and width and a soft core. It fades fully to zero at the circle edge, so there are no square corners. Meant to be drawn additively, tinted by tier, and slowly rotated | Drawn by the script |
| `assets/inherit/glow.png` | 256² | Soft round glow | Drawn by the script |
| `assets/inherit/sparkle.png` | 128² | Four-point glint for gold-dust and flash particles | Drawn by the script |

**Import settings**
- Mipmaps are turned on for all 48 roster icons (only the mipmap line in their `.import` files changed), for everything in `mats/`, for the top-level copies, and for both card backs.
- Both card backs use lossy compression (WebP, quality 0.9). Imported sizes are about 210 KB and 160 KB, against roughly 850 KB lossless.
- **For the UI worker:** the project's default 2D filter does not use mipmaps. To get them on an icon drawn at 48–120 px, set `texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS` on that node. `_tasks/inherit/asset_gallery.gd` shows how.

**Style check:** the three materials match the 48 Q弹灵丹 icons closely (glossy soft 3D, chibi faces, gold belt with medallion). The shard has no face or gold on purpose, so it tints cleanly.

## 3. Sounds (`assets/audio/inherit/*.ogg`)

- **Format:** mono, 44.1 kHz OGG Vorbis, not looped. I used OGG rather than the project's usual mp3 because mp3 adds padding that blurs very short clicks.
- **Processing:** each clip is trimmed, given a 2 ms fade-in and a fade-out on the tail, and set to the peak level in the table. Prompts are in `SFX_PROMPTS` in the script.
- **I cannot listen to audio.** Everything below is measured (envelope, loudness, frequency balance), so the user needs to listen to them.

| File | Length | Peak (dBFS) | Use | Source / notes |
|---|---|---|---|---|
| `reel_tick` | 0.07 s | −4 | One click per card crossing the centre line. Suggested random pitch 0.94–1.08 | `7aaa488e-1008-426e-82cc-016a12ba9abc`; only the first of three clicks is used |
| `reel_slow` | 0.12 s | −3 | Heavier clack for the last few slow cards | The first generation was nearly silent and was dropped. The second (`3fccf675-55c6-4307-85a5-839142480c9b`) is a low knock. I layered it with a lower-pitched `reel_tick`, a short low thump and a mid "wood" tone, so phone speakers can hear it |
| `reveal_0` | 0.66 s | −4 | 凡阶 reveal: soft card turn and a wooden chime | `19fc8eaa-88d7-4303-8c95-6a9a3a3bbd48` |
| `reveal_1` | 1.29 s | −3 | 灵阶 reveal: two rising jade bell notes | `6e1f932f-27ae-4684-a563-68fc0a4c8580` |
| `reveal_2` | 1.47 s | −2 | 玄阶 reveal: crystal bell run over a whoosh, with sparkle | `0e8d504d-8001-43cd-9bdd-48877ba34589` |
| `reveal_3` | 2.14 s | −1 | 天阶 reveal: swelling whoosh into a crystal burst, with a choir pad | `f9e4b85a-cbd7-49e7-9c12-eb0835260270` |
| `reveal_4` | 3.56 s | −0.3 | 神阶 reveal: big gong with a deep boom, then a cascade of high golden bells, with choir | Two generations mixed. The main layer (`4867885b-ce22-4d79-80d6-62dfdb92a08d`) has the boom and the bells. The first version (`2da92b12-7103-4bc3-b215-908265dd21d3`) is mixed in 6 dB lower because its choir starts at once, which phone speakers need |
| `reveal_build` | 1.49 s | −2 | Rising build-up before a 天/神 flip (the 「憋」). It cuts off at its peak, so start the flip when it ends | `99f0e0ff-2b16-49c4-bcad-5744ede9c59d` |
| `awaken` | 1.48 s | −1.5 | 「觉醒 n/4」 result, or a skill awakening on the 养成 page | `73615176-268f-413f-9189-b34d4e3404fe` |
| `fuse` | 2.77 s | −0.8 | Five-into-one fusion: circling whoosh, implosion, boom and shimmer | `28d3e802-eebb-4aeb-8f87-26db40ce5765` |
| `card_flip` | 0.30 s | −3 | Card flip snap | `f28a0a99-dc69-4fdd-abfa-41ce8d644ee8` |
| `button` | 0.30 s | −5 | Button press | `67d23704-7e8a-4cd4-9ea5-d6c7b6de1a1e`. The generated tap was almost all deep bass, which phones cannot play. I removed the low end and added a short synthesised high jade 「叮」 |

The reveals get steadily louder from 凡 to 神 (loudest 300 ms: −17.1, −14.6, −13.5, −12.0, −10.4 dB).

**Loading:** `load("res://assets/audio/inherit/%s.ogg" % name)` into an `AudioStreamPlayer` owned by the page. The game is paused while the page is open, so set the player's `process_mode` to `PROCESS_MODE_ALWAYS`. Use the existing audio buses only; per memory note generated-audio.md, adding a bus at runtime silences the web build.

**Web memory:** once all 12 have played, the web build holds about 6.7 MB of decoded audio. That is acceptable, but long loops should not be added this way.

## 4. How to re-run and check

- **Rebuild assets:** `python -I _tasks/inherit/make_assets.py`, or with `img`, `sfx` or `sheet` to do one part. Then run `<godot> --headless --path . --import`.
- **Swap one sound:** regenerate it from its prompt, save it as `raw/sfx/<name>.mp3`, and run `make_assets.py sfx`.
- **Engine check:** `<godot> --headless --path . -s res://_tasks/inherit/check_assets.gd`. It loads every texture and checks size and mipmaps, confirms all 48 icons load with mipmaps, and checks all 12 sounds (length above zero, not looped). Result: `INHERIT_ASSETS PASS`.
- **In-engine gallery:** `python -I _tasks/trailer/run_hidden.py . _shots/inherit_gallery --resolution 1280x720 [--rendering-method gl_compatibility] -s res://_tasks/inherit/asset_gallery.gd -- <name>`.
  - It shows the five dock buttons through the real `MetaKit.round_button`, materials at 96 and 48 px, tinted and pre-tinted shards, card backs, a mock 神阶 reveal (rays, glow, gold card, 化龙, sparkles), and a light-background comparison.
  - I ran it on both renderers. `_shots/preview/inherit_gallery_fwd.jpg` is Forward+ and `_shots/preview/inherit_gallery_web.jpg` is the web/phone renderer. They look the same; the web colour-space issue does not affect 2D.
- **Contact sheet:** `_shots/preview/inherit_assets.jpg` shows the materials on dark and paper backgrounds next to two roster icons, the shard tints, the dock row at 56 and 44 px, the card backs and the light effects.
- **Project check:** `check_load.gd` gives `bad=0`. Its only non-ok line is the existing 「没有 ex_hud.gd」. My `.gd` files have no `class_name`, and I made no `.gd` backups.

## 5. Files touched

**New**
- `assets/inherit/mats/{shougu,lingjing,guhun,shard,shard_0..4}.png` (with `.import`)
- `assets/inherit/{mat_shougu,mat_lingjing,mat_guhun,shard,card_back,card_back_mono,rays,glow,sparkle}.png` (with `.import`)
- `assets/ui/meta_icon_inherit.png` (with `.import`)
- `assets/audio/inherit/` — 12 `.ogg` files (with `.import`)
- `_tasks/inherit/raw/` — `.gdignore`, 6 raw PNGs, and `sfx/` with 14 raw mp3s (including the dropped near-silent `reel_slow_v1_silent.mp3` and `reveal_4_v2.mp3`)
- `_tasks/inherit/make_assets.py`, `check_assets.gd`, `asset_gallery.gd`
- `_shots/preview/inherit_assets.jpg`, `inherit_gallery_fwd.jpg`, `inherit_gallery_web.jpg`, plus run logs `_shots/inherit_gallery_out.txt` and `_err.txt`

**Changed**
- `assets/inherit/icons/*.png.import` (48 files): only the mipmap setting, then reimported.

No shared scripts were edited.

## 6. Still open

- **The 传承 dock button is not wired yet.** That is the hud/UI worker's job: add `["meta_icon_inherit", "传承", …]` in `hud._build_dock` and update `_layout_dock`. The icon already renders correctly through `MetaKit.round_button` in the gallery.
- **Duplicate icon paths** (section 1) need one decision.
- **Not made because nothing asked for them:** a card-front frame texture and dedicated 启灵台 art. Six of the 10–14 image budget was used, so there is room if wanted.
- **The sounds have not been heard by anyone.** The user should listen before shipping.