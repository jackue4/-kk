## 1. 上古传承 icon set: `D:/GodotProjects/修仙游戏/修仙秘技图标/Q弹灵丹立体版/`

**What is in the folder**
- `单图/` holds 48 PNGs, each 192×192 RGBA. They are named `NN-MM_名字.png`.
- `立体灵丹总览.png` is 1448×1086. It is the same 48 icons in an 8×6 grid, in file order.
- `立体灵丹48枚.zip` contains the same 48 files at 192 px, 53–80 KB each. There is no higher-resolution source.

**Style**
- Every icon is a glossy, "Q弹" round blob with a chibi face. Each one has a gold belt with a small medallion, plus a motif on top.
- The `NN` prefix is not a tier. Group sizes are 2/3/4/5/9/11/5/2/7.
- Transparent margin is 4–27 px; most sit around 10–20 px. The body is centred slightly left (x ≈ 12–180) and the bottom edge is at y ≈ 175–180. Each icon has about 800–1800 semi-transparent edge pixels and no white halo.
- Tall motifs reach the top edge: 04-04 starts at y=4, 09-05 at y=4, 04-01 at y=6.

**Import and export state**
- The folder is untracked in git (`?? 修仙秘技图标/`).
- Godot already imports it: `.import` files exist, `compress/mode=0` (lossless), `mipmaps/generate=false`.
- `export_presets.cfg:9-11` uses `all_resources` and its exclude list does not cover this folder. The web pck would therefore ship all 48 icons plus the 2.5 MB overview.
- Recommendation: copy the 48 icons to `assets/inherit/icons/<ascii_id>.png`, then either add `修仙秘技图标/*` to `exclude_filter` or put a `.gdignore` in the folder. Turn mipmaps on, because the left list shows icons at roughly 64–96 px, a 2–3× downscale.

**Display size**
- The base canvas is 1600×900 with `canvas_items` stretch (`project.godot:12-15`).
- A centre icon of about 360 design px means roughly 1.9–2.3× upscaling of a 192 px source. That is soft but acceptable on phones and noticeably soft on 1080p desktop.

### Proposed tier, type and colour for all 48

Tiers use the existing `Data.TIER_COLORS` index (`raid_data.gd:282-284`):

| Tier | Colour | Count |
|---|---|---|
| T0 凡 | grey | 12 |
| T1 灵 | green | 13 |
| T2 玄 | blue | 11 |
| T3 天 | purple | 8 |
| T4 神 | gold | 4 |

The 12/13/11/8/4 split loosely follows Blox Fruits' shape: common items are many, mythic ones are few.

Types are for the left list: 兽 (beast/transform) 10, 元素 (element) 9, 武 (weapon/fist) 7, 魂 (soul/curse) 7, 宝 (artifact/seal/formation) 8, 护 (guard/escape/heal) 7.

| File | Motif / colour | Tier | Type |
|---|---|---|---|
| 01-01 天羽剑诀 | lavender body, white wing, short sword with purple tassel | T1 | 武 |
| 01-02 朱面降魔 | red demon face, gold horns, flame tattoo | T3 | 魂 |
| 02-01 白枭驭风 | white/brown owl, spread wings | T1 | 兽 |
| 02-02 玄铁奔雷拳 | indigo armoured fist (cyan slots), lightning | T1 | 武 |
| 02-03 沧海明珠 | blue water body, bubbles, cloud swirl | T1 | 元素 |
| 03-01 引魂铃 | teal, bell/hat lid, yellow talisman | T1 | 魂 |
| 03-02 金刚佛掌 | gold Buddha palm with curled-hair top, lotus | T3 | 武 |
| 03-03 流霞缚仙绫 | pale pink, purple ribbon hair, pink flower | T0 | 宝 |
| 03-04 幽瘴噬魂 | magenta/purple poison swirls, skull | T1 | 魂 |
| **04-01 青龙游身** | jade-green Chinese dragon head, gold horns and whiskers | **T4** | 兽 |
| 04-02 落英回风 | pink cherry blossoms | T0 | 护 |
| 04-03 白骨裂空爪 | bone-white skull mask, teal hair, red eyes, paw emblem | T2 | 武 |
| 04-04 玄冰破阵枪 | ice-blue crystal spikes, snowflake | T2 | 元素 |
| 04-05 离火葫芦 | orange body, gourd, fire emblem | T1 | 元素 |
| 05-01 夜叉镇煞印 | navy yaksha, cyan horns, glowing mask | T3 | 魂 |
| 05-02 金虎裂山爪 | orange tiger stripes, ivory claws | T3 | 兽 |
| 05-03 白幽遁形 | pale lilac ghost, teal curl | T0 | 护 |
| 05-04 琉璃护体 | faceted sapphire body, crystal shield | T1 | 护 |
| 05-05 大日焚心 | orange-gold flame sun | T2 | 元素 |
| 05-06 周天星盘 | dark-green planet, gold orbital ring, star | T3 | 宝 |
| **05-07 赤牙龙噬** | red dragon head, white mane, gold horns, fangs | **T4** | 兽 |
| 05-08 虚空摄石 | violet crystal-rock clusters | T1 | 宝 |
| 05-09 紫电双斩 | purple body, two swords, flower | T1 | 武 |
| 06-01 阴阳游鱼 | half cyan / half pink yin-yang swirl | T3 | 宝 |
| 06-02 七曜剑阵 | dark purple, multicolour crystal blades | T2 | 武 |
| 06-03 霜牙兽啸 | fluffy ice-blue beast, tan ram horns | T2 | 兽 |
| 06-04 金芒破邪 | gold faceted star body | T1 | 宝 |
| 06-05 冥灯引渡 | violet lantern, tassel, glowing lotus | T2 | 魂 |
| 06-06 青焰莲华 | blue flame crown, pink beads, purple | T2 | 元素 |
| 06-07 飞瀑凝霜 | cyan body, icy drip cap | T0 | 元素 |
| 06-08 枯木回春印 | grey stone, green leaf | T0 | 护 |
| 06-09 红线同心 | pink, hearts, ribbon bow | T0 | 护 |
| 06-10 九霄引雷 | navy body, big cyan lightning bolt | T3 | 元素 |
| 06-11 天罗银丝 | cream silk curls | T0 | 宝 |
| 07-01 荆冠锁魂 | magenta/black thorn crown, angry | T2 | 魂 |
| 07-02 神象撼岳 | purple elephant, gold headdress, tusks | T3 | 兽 |
| 07-03 朱砂霹雳弹 | brown ball, orange bead and tassel | T0 | 宝 |
| 07-04 飞花遁影 | pink, petal and flower | T0 | 护 |
| 07-05 熔岩崩拳 | black rock with lava cracks | T2 | 元素 |
| 08-01 月蝠潜影 | cyan body, purple bat wings, moon | T2 | 兽 |
| **08-02 丹凤还阳** | red/white phoenix, flame crest | **T4** | 兽 |
| 09-01 镇岳山印 | blue snow-capped mountain, green tree | T1 | 宝 |
| 09-02 旋风破罡 | blue whirlwind swirl | T0 | 元素 |
| 09-03 赤棘血池 | crimson thorns | T1 | 魂 |
| 09-04 踏云步 | lavender cloud | T0 | 护 |
| 09-05 灵鹿咒 | magenta body, purple antlers, tassel | T2 | 兽 |
| **09-06 潮皇分海** | blue sea-beast, gold crown, fangs | **T4** | 兽 |
| 09-07 逐影飞星 | lavender body, silver shuriken star | T0 | 武 |

Most ornate (gold, horns, crowns, dragon, phoenix): 04-01, 05-07, 08-02, 09-06, then 05-06, 03-02, 07-02, 01-02, 05-01, 05-02. The plainest are blobs with only a swirl, cloud or flower: 09-02, 09-04, 09-07, 06-11, 06-07, 05-03, 04-02, 07-04.

**Icon for 化龙**
- Use **04-01 青龙游身**. Its green/teal and gold matches the normal 苍青 palette (`def_dragon.gd:14 AZURE`).
- **05-07 赤牙龙噬** matches the awakened 金赤 palette (`def_dragon.gd:15 GOLD`). It could be 化龙's awakened icon variant, or a later fire-dragon "variant" (变异) inheritance.

**Naming notes**
- 09-01 镇岳山印 shares the name 镇岳 with an existing hero.
- New names need `python -I _tasks/ui_kit/font_brush_subset.py --write` before a web export, because the Ma Shan Zheng subset only contains characters already used.

## 2. H:/游戏资源/miniw_assets

Top-level folders: `01_主角动画皮肤` (619), `02_NPC动画` (14), `03_道具` (705, GLB only, no PNG), `04_方块贴图` (3676, block-face PNGs), `05_生物动画` (535), `06_其他实体待核名` (47), `07_方块模型` (2804), `2D粒子特效` (pixelfx, MIT, 244 effects), `粒子特效` (10 three.js demos, not importable), plus `viewer/`, `目录清单.csv` and `catalog.json`.

There are **no UI frames, card frames, flares or 2D item icons** in the library. Frames and glows have to be procedural or generated.

**Boxes for the draw scene**
- `05_生物动画/宝箱_3899/宝箱_第三人称主体_OMOD_body.glb` (0.37 MB). Animations: 0 `100100` 1.667 s, 1 `100814` 2.0 s, 2 `100821` 6.2 s (open sequence), 3 `100822`, 4 `100823`. It is already in the project as `assets/creatures/chest.glb`, with clip names `原始序列_100xxx`.
- Blind boxes: `03_道具/宠物盲盒1_49103/宠物盲盒1_场景道具_OMOD_body.glb` (0.24 MB), `宠物盲盒2_49104`, `家具盲盒1_49101` (0.25 MB), `家具盲盒2_49102`. Animations: `500100` 0.33 s, `500102` 0.67 s, `500101` 3.5 s (shake, then open).
- Three static skin tiers: `07_方块模型/普通宝箱_734`, `精致宝箱_735`, `黄金宝箱_736` (124 KB each; 736 is already `assets/creatures/chest_gold.glb`). Also `学院宝箱（真）_390117` (3 animations).
- Showy crystal boxes: `05_生物动画/银河幻盾晶盒0级_110197/…PREFAB_body.glb` (1.77 MB; clip `100108` 4.43 s), `晶蝶幻盾盒_110198` and `_110199`. These could be the top-tier box.
- There is no alchemy furnace (丹炉) model. The nearest is `07_方块模型/中式火炉_1814`.

**Material props (03_道具, static, 20–180 KB, must be rendered to icons)**
- A tiered list already exists in `_tasks/extraction_refactor/recon/assets.md:223-236`.
- The best fits are, by kind:
  - Bones: 龙骨_11221, 兽骨_11302, 巫骨_11593
  - Feathers: 蛇神之羽_11594, 荧羽_12016, 红色的羽毛_11067
  - Teeth and horns: 鲨鱼牙_12065, 蝙蝠牙_11914, 独角_15080, 牦牛角_12622
  - Crystals and essences: 冰晶_11078, 冰灵精粹_12710, 生命结晶_11217, 宝石结晶_11220, 星能结晶_11664
  - Hearts and cores: 熔岩之心宝石_11222, 守卫之心_11640, 地心之眼_11315, 闪电核心_11648, 水母核心_12719, 召唤晶核_11575
  - Element-core shards: 元素核碎片_11635, 破损的元素核_11636
  - Star-dust items: 星辉石_11076, 星尘之源_11780
  - Others: 故事碎片_11781, 珍珠_11655, 虚空果实_200382
- The project already has `assets/creatures/crystal.glb`, `pearl.glb`, `bone.glb` and `scroll.glb`. `raid_pickup.gd:49-56` uses chest/pearl/bone as world drop models, so a shard drop can be a tinted pearl or crystal.

**2D effects (pixelfx sheets)**
- Format: `2D粒子特效/sheets/<cat>/<id>.png` plus `.json`, 30 fps. The project already plays these through `scripts/pixel_sheet.gd` (a MeshInstance3D player with a `SHEETS` constant table; 3D only), with licence files in `fx/pixelfx/`.
- Candidates:
  - `pickups/`: chest-open 176×112 (4.6 s), collect-burst 112×108, loot-beam 96×176, crystal-shard 64×76, power-star, gem-spin
  - `ui/`: confetti 200×140, level-up
  - `holy/`: sunburst 128² (loop), feather-burst 160², holy-pillar 192×232
  - `arcane/`: magic-circle-cast 200×220, mana-burst 208×150, star-fall 232×172, rune-circle
  - `transitions/`: star-iris, shatter-wipe 320×180
- These are pixel art and clash with the glossy icons, so use them sparingly with nearest filtering.

**Ore textures (`04_方块贴图`)**
- `星瞳矿石_445` (xingtong1*.png, 128², with `_emi`), `紫荧矿石_446` (ziying1*), `炽炎矿_400` (chiyan*), `荧光晶块_550` (glowstone2*, 256²), `虚空晶块_40` (void_block*).
- These suit shader texture input or world ore nodes, not icons.

## 3. image-gen MCP

**From `list_models`** (no price or quota fields are returned):

| Tool | Models (default first) | Typical time | Notes |
|---|---|---|---|
| `generate_image` | `miniw-gpt-image-2`, `gpt-image-2`, `gpt-image-2.5-flare`, `gpt-image-2.5-sunburst`, `gemini-3-pro-image`, `gemini-3.1-flash-image`, `qwen-image-3.0`, `qwen-image-3.0-pro`, `seedream-5.0` | 10 s | width/height 256–2048, `num` ≤ 4, `quality`, `images` (img2img, supported models only) |
| `edit_image` | `gpt-image-2`, `gemini-3-pro-image`, `qwen-image-edit` | 20 s | `image_url` / `image_base64` plus up to 3 extra `images` |
| `generate_sprite_effect` | — | 60 s | VFX sheet, default 4×3 grid of 12 frames, 1K/2K/4K |
| `generate_frame_animation` | — | 60 s | green-screen `bg_color` |
| `generate_sound_effects` | elevenlabs | 20 s | up to 22 s; for reel ticks and per-tier reveal stingers |
| `generate_stitch_ui` | — | 60 s | layout mockups |
| `generate_3d_model` | — | 90 s | — |
| `image_to_3d` | — | 60 s | — |

There is no background-removal tool in this service.

**Which models for 2D game icons**
- **gpt-image-2** is proven in this project: the pill and key icons and the meta ink glyphs. Ask for a white background and request explicitly.
- Coloured icons: flood-fill the white from the corners using `_tasks/ui_kit/make_ui.py:213 make_icon()` (blur 1.6, shrink alpha, square crop).
- Ink line art: convert luminance to alpha (`_tasks/ui_meta/make_meta_art.py`).
- Glow VFX: generate on pure black and draw with additive blend instead of alpha.
- To match the Q弹 style for shards and tokens, `edit_image` with a 192 px icon as the reference is the right route. Two points are unverified: whether gpt-image-2 edit works on this service, and how good gemini-3-pro-image is here. (The old aigc-tool `images` error does not apply to this service.)
- `miniw-gpt-image-2`, qwen, seedream and gpt-image-2.5 have not been tried in this project.

**Cost, time and quota** (from memory notes; the call itself returns none of this)
- About $0.005–0.014 per image, roughly 20 s each, queued one at a time. `wait_seconds: 50` is enough.
- Daily GPU limit is 600,000 ms (10 minutes), shown as `QUOTA_EXCEEDED`. The user can raise it. If it is hit, report the numbers exactly.
- The separate team budget `team-Magnolia` was over its cap on 11-24 (112.39 / 100) and was then raised.
- URLs expire after 7 days. Download immediately into `_tasks/<topic>/raw/` with a `.gdignore`.

**Budget for this feature**
- About 12 images is roughly $0.1 and about 4 minutes of GPU time: 5 tier shard icons, 4 materials, 1 draw token, 1 dock glyph, and a high-resolution 化龙 icon.
- Re-rendering all 48 icons at high resolution would take about 16 minutes, which is over the default daily quota. It is worth asking the user whether higher-resolution originals exist first.

## 4. Existing project UI art (`D:/GodotProjects/修仙游戏/assets/ui/`)

**Three icon families**
- **Painterly item icons**, 128×128 RGBA, tight crop, transparent background, semi-realistic watercolour antiques:
  - `icon_pill`, `icon_pill_0..4`, `icon_pill_heal`, `icon_key`, `icon_key_1..7`
  - `icon_ex_{bone,bronze,crystal,gold,jade,mirror,pearl,robe,scroll,sword,tag,talisman}`
  - `icon_{mat,lingshi,herb,gear,guard,pouch,ring,seek,tool,vital}`
  - They are made by `_tasks/ui_kit/make_ui.py` and `_tasks/extraction_refactor/tools/make_ex_icons.py`.
- **Meta ink glyphs**, white plus alpha, tinted in the engine:
  - `meta_icon_{hero,prep,rank,shop}` 256², `meta_icon_back` 96², `meta_crest_0..5` 256², `meta_slot_*` 192², `meta_ring` 768² (bagua star-disk; a good rotating backdrop behind the centre icon), `meta_corner` 192², `meta_cloud` 256², `meta_divider` 512×103, `meta_rule` 512×24.
  - Prompts and processing are in `_tasks/ui_meta/make_meta_art.py`.
- **Older paper-style frames:** `frame_panel` 160, `frame_slot` 80, `frame_line` 56, `frame_bar` 48×24, `paper` 384, `seal` 128, `enso` 256, `cloud`, `mountain`, `stroke`.

**`assets/items/pills/`** holds only 5 GLBs (`pojing_{fabao,fan,gubao,lingqi,tongtian}.glb`, 76–269 KB). No script references them yet and there are no 2D pill icons there.

**Integration points**
- Loader: `UiStyle.tex(name)` at `ui_style.gd:150` reads `res://assets/ui/<name>.png`, with an `Image.load_from_file` fallback except on web. `MetaKit.tex` is at `meta_kit.gd:48` and `MetaKit.art(name,size,col)` at `:202`.
- Hub buttons: `hud.gd:884` `_build_dock` takes entries of the form `[icon, label, callback]`. `MetaKit.round_button(icon_name, d=84, text)` (`meta_kit.gd:341`) draws the icon at 0.66·d, tinted gold.
  - `_layout_dock` (`hud.gd:894-907`) hard-codes 4 buttons: `x0 = vs.x - 18 - DOCK_D - step*3.0` and `order = [_dock[0], _bag_btn, _dock[1], _dock[2]]`. Both must change to add a fifth "传承" button.
  - That button needs a 256² white-plus-alpha ink glyph, e.g. `meta_icon_inherit`.
- Tier colours: `Data.TIER_COLORS` / `TIER_NAMES` at `raid_data.gd:282-284` (凡品/灵器/法宝/古宝/通天灵宝; grey/green/blue/purple/gold). Also `MetaKit.q_col(tier)` at `meta_kit.gd:121` and `MetaKit.TIER_COL` at `:33`.
- Shard precedent: `raid_items.gd:9,183` defines the `frag` kind (破境残片, `Prog.FRAG_N` pieces plus 灵石). `icon_name` at `:325` reuses the parent item's icon. 传承碎片 can work the same way: the inheritance icon plus a cracked-shard overlay shader, with no new art per inheritance.
- Blurred background helpers: `meta_ui.gd:175 _capture_bg()` and `hero_select_ui.gd:305 _capture_bg()`.
- There is no card, foil or holo shader in `shaders/` yet. Use `res://fx/cine/cine_noise.png` (512² RGB) for noise rather than computing it, per the memory note on mobile shader cost.

**Matching style for new icons**
- Anything tied to an inheritance (shards, draw token, awakening materials): use the Q弹 glossy look at 192² with about 15 px margin, generated by `edit_image` with a Q弹 reference and then `make_icon`.
- World crafting materials that sit in the bag grid: either reuse existing painterly icons at no cost (`icon_ex_bone`, `icon_ex_crystal`, `icon_ex_jade`, `icon_ex_pearl`, `icon_ex_scroll`, `icon_lingshi`, `icon_mat`), or generate new ones in that 128² painterly style.

No project files were edited.

Files are in `C:/Users/CHENYA~1/AppData/Local/Temp/claude/3d0bfcec45353c24/63ceacef-5f49-4a48-9400-2db2f6b9439b/scratchpad/`:
- `overview.jpg`
- `sheet0.jpg` to `sheet3.jpg` (labelled icon sheets)
- `ui_icons.jpg`
- `miniw_items.txt`