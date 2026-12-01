# Fruit layer → 上古传承 (inheritance) framework: findings and refactor plan

This was a read-only pass; I edited no files. Line numbers are from the current working tree on branch `raid-block-world`.

## 0. How the fruit layer works today

- **Fruit node.** `player.gd:222-224` creates `scripts/fruit_layer.gd` as a child of the player named `"Fruit"` (`player.fruit`, declared at `:115`). It is ticked after the kit at `player.gd:1320-1321`. Pressing the action `"fruit"` (X, bound at `main.gd:656`) calls `fruit.eat()` (`player.gd:868-871`).
- **eat()** (`fruit_layer.gd:54-92`):
  - Lazily creates `kit_dragon.gd` once, as a player child named `"DragonKit"` (`:59-66`).
  - Stashes `hero_kit`, clears its `_buf_i`, and calls `_e_close` / `suspend` on it (`:67-75`). `suspend` is implemented in `kit_canghong2.gd:526-532`.
  - Zeroes the dragon kit's `cds` / `cds_aw` (`:76-78`).
  - Sets `player.kit = dragon_kit` (`:81`) and `player.air._layer_moves = DragonDef.DEF["moves"]` (`:82`). This is a const dict, so it is read-only.
  - Sets `fruit_t = DragonDef.DUR` (`:85`), calls `on_fruit_begin()` (`:89`), and emits `"fruit_begin"` (`:91`).
- **end(reason)** (`:96-123`): returns to idle if a layer move is playing (`:103-104`), clears `_layer_moves`, calls `on_fruit_end()`, restores `player.kit`, and sets `weak_t` / `cd_t` from `WEAK` / `CD` (`:120-121`; reason `"reset"` zeroes them instead).
- **tick()** (`:136-169`):
  - Ticks the stashed hero kit (`:144-145`).
  - Forces an end on dead / downed / FLY / DIVE (`:146-154`).
  - Handles the finisher handshake: `_fin_pending` and not awake and not `_awake_was` → `end("finisher")` (`:159-160`).
  - The timer only runs while not awake (`:162-169`), with a grace of up to 1 s if a layer move has not resolved yet.
- **air_melee**:
  - `_mv` checks `_layer_moves` first (`air_melee.gd:378-383`).
  - Move-table damage is `_base()*a["dmg"]*mul` at `:3476` / `:3538`, where `mul` is `1.0` from `:3198`.
  - `proj` moves go to `kit.on_proj` (`:3439-3444`) and `fx` tags go to `kit.on_move_fx` (`:3512-3517`).
  - `_base()` multiplies by `AWAKE_DMG` 1.3 while awake (`:623-624`).
  - Kit damage is `units(u) = player.air._base()*u` (`kit_base.gd:258-259`).

## (a) Dragon-specific code that must become data-driven

| Where | What is hard-coded | Make it |
|---|---|---|
| `fruit_layer.gd:10-11` | `DragonDef` preload, `KIT_PATH` | registry entry → `def` dict + `kit` path |
| `fruit_layer.gd:64` | kit name `"DragonKit"` | `"InhKit"` (tsb asserts it, see f) |
| `fruit_layer.gd:82` | `_layer_moves = DragonDef.DEF["moves"]` | scaled `duplicate(true)` copy of `def.moves` (see b) |
| `fruit_layer.gd:85,120-121,174,178` | `DUR` / `CD` / `WEAK` | `def.dur/cd/weak` (+ optional mastery modifiers) |
| `fruit_layer.gd:20` and all readers | field name `full_dragon` | generic `full_form` (bit 128) |
| `fruit_layer.gd:91,123` | events carry no id | add `"id": inh_id` |
| `def_dragon.gd:10-22` | dur/cd/weak, AZURE/GOLD, `awake_move`, touch tables | keep in the def; add `palette`, `glyph`, `unlock`, `"aw":true` on awakened moves, `"slot":i` on each move |
| `kit_dragon.gd:17,178-191` | `_def` / `touch_text` / `skill_info` read `DragonDef`; `"dragon": true` (`:190`) | generic base `kit_inherit.gd` reads `self.def` |
| `kit_dragon.gd:194-195` | `_col()` uses `_awake()` | `_look_aw()` |
| `kit_dragon.gd:198-207,235-242` | `_is_layer` / `_hero_ok` / `_fruit_on` / `_locked` / `press` | move to `kit_inherit.gd` |
| `kit_dragon.gd:609-638,707-716,724-728,1095-1099` | on_awaken / on_awake_end forwarding, forwarding of non-layer move_fx / proj / charge_release / parried | move forwarding to `kit_inherit.gd` (`_fwd_*` helpers) |
| `kit_dragon.gd:1642-1645` | finisher handshake (`end_awaken` + `_fin_pending`) | `kit_inherit.finish_all()` |
| `kit_dragon.gd:73-84` | `FX_BASE := 100`, absolute ids 100-110 | dragon keeps 100 for interop; new kits use `fx(n) = def_fx + n` |
| `hero_fx.gd:11-16` | `KITS` row `[100,129,kit_dragon]` | `remote()` (`:37-46`) falls through to `InhDefs.by_fx(kind)` |
| `hero_fx.gd:286-300` | warm loop includes `kit_dragon.warm_nodes` | warm only the equipped inheritance (48 kits would blow the web memory budget) |
| `air_melee.gd:44,4736-4737` | `DragonDef` preload, opener `= DragonDef.awake_move` | `am = player.fruit.call("awake_move", am)` |
| `air_melee.gd:682-686` | bits 64 / 128 only | `f \|= player.fruit.call("net_bits")` (see d) |
| `air_melee.gd:3655` | `"dragon": _layer_moves.has(move_id)` | `"layer"`; also update `kit_canghong2.gd:204` (keep `dragon` alias) and kit-side infos (`kit_dragon:1021,1037,1232,1365,1579`) |
| `air_melee.gd:684,904,1926,2002` | `full_dragon` reads | `full_form` |
| `touch_controls.gd:45` | text `"果"` | draw-time override from `fruit.glyph()` |
| `touch_controls.gd:178-180,434-438,578-587,612-616` | visibility, state, dragon colours (`Color(1.0,0.62,0.22)` / `Color(0.3,0.68,0.95)`), seconds text | `has_equip()` gate; `def.palette` |
| `hud.gd:72-78,588,684-685,696-725,299` | `DRAGON_COL` / `DRAGON_AW_COL`, `"化龙"`, `"化龙 %ds"`, F1 help line | `fruit.display_name()` + `info.layer_col` |
| `main.gd:550-555` | `air_skill` pop colours hard-coded azure / gold by `awake_t` | event `info.aw` + palette |
| `remote_player.gd:36-38,155,178-225,329-330` | `DRAGON_BODY` + `_dragon_sync` (attach_half / set_half_aw / make_serpent(10)) | `_inh_sync()` calling a per-inheritance look script (see d) |
| `combat_poses.gd:517-522` | `PACKS` const preload of `poses_dragon` | add one line per new pack (fine as is) |
| `_tasks/tsb/check_load.gd:10-11,55-70` | def_dragon-only check | loop over registry entries with `playable` |
| `tsb_show.gd` | see (f) | |

Already generic, no change needed: `can_blink` weak check (`air_melee:432-435`), `grabbed_by` / `can_brawl` / `kit_move` locks via `_fruit_lock` (`:903-904`), `farm_plots.gd:40` QUIET_ACTIONS, `AwakenCine.ui_hide/ui_restore`, the respawn ends (`main.gd:686-689`, `hub_hall.gd:1427-1428`), `force_ground` / `revive` / `set_hero` ends (`player.gd:1018-1020`, `:258-259`, `:450-451`).

## (b) Mastery: locking skills and scaling damage

### Locked skill slots

Put this in a new base `scripts/inherit/kit_inherit.gd` (extends `kit_base.gd`), with fields `lv`, `awk_mask`, `dmg_k` and `unlock: Array` (e.g. `[1, 5, 10, 15]`; the progression area sets the real numbers).

- `func slot_locked(i) -> bool: return lv < int(unlock[i])`
- `press(i)`: if `_locked()` (full form) return. If `slot_locked(i)`: call `_deny()` (grey `cast_flash` + `"block"` sfx, `kit_base:46`), then a throttled (~0.6 s) `CombatWord.pop("Lv%d" % unlock[i], head, grey)`, and return. Returning before `super.press` means nothing gets buffered.
- Also guard `_cast(i, aw)`, so the buffer path at `kit_base.tick:125` stays safe.
- `skill_ready(i)` returns false when locked.
- `skill_info(i)` adds `"locked"`, `"unlock_lv"`, `"aw": _aw(i)`, `"layer": true`, `"layer_col"`.
- `btn_visible(i)` stays true so the lock is visible.

**Touch.** `_btn_state` (`touch_controls.gd:439-441`) already returns `usable = skill_ready`, so the ring and text dim to 0.45. In the draw loop (`:485+`), for `HERO_SLOT` ids where `player.kit.has_method("slot_locked")` and the slot is locked, draw a padlock out of shapes (`draw_rect` body + `draw_arc` shackle). That avoids new glyphs; any new hanzi needs the font subset patch (`_tasks/ui_kit/font_title_patch.py --patch`).

**HUD.** In `_refresh_hero_skills` (`hud.gd:661-692`), when `info.locked`: set the name to `nm + "\nLv%d"`, set `_sk_cd[i].size.y = 46` with a grey colour, and set `box.modulate = Color(0.6, 0.6, 0.62, 0.55)`.

### Damage scaling

- **Kit-computed damage.** Override `units(u)` in `kit_inherit`: `return super.units(u) * dmg_k`. This covers every dragon proj / area hit (`kit_dragon:1021,1037,1232,1365,1579`).
- **Move-table damage** (`dr_z`, `dr_z2`, `dr_q`, `dr_az..dr_az4`, which air_melee resolves at `:3476/:3538`). In `fruit_layer.eat`:
  ```
  var mv: Dictionary = (def.moves as Dictionary).duplicate(true)
  for k in mv: if float(mv[k].dmg) > 0: mv[k].dmg *= k_mul
  air._layer_moves = mv
  ```
  The const DEF dict is read-only; the `duplicate(true)` copy is mutable and keeps the keys, so `_layer_moves.has(id)` checks still work. This needs no air_melee change.
- **PvP.** `CS.pvp_hit(raw,...)` (`combat_stats.gd:232-234`) works from `raw/base`, so the mastery multiplier flows into PvP before the caps (22 / 30 / 25 at `:252-254`). Cap total `dmg_k` at about 1.3, matching `PVP_GEAR_ATK_CAP`. If PvP should be exempt, it needs a target-aware `mul` at `air_melee:3198` plus a `_hit_one` override.

### Exp hook

This belongs to the progression area. Suggested `fruit_layer.gain_exp(v, kind)`, called only while `active`, from `raid_manager.add_insight(mob_lv, k, from, kind, ri)` (`raid_manager.gd:541`; callers `:982`, `:2376` where kind is 2 boss / 1 elite / 0 normal, and `:2705` for AI cultivators). The simpler but level-less alternative is the `"air_kill"` combat_event (`air_foe.gd:1118`). I have not checked that these paths fire in the trunk's new levels.

## (c) Per-skill awakening

**kit_base.gd (no change for heroes).**
- Add `func _aw(_i: int) -> bool: return _awake()`.
- Replace `_awake()` with `_aw(i)` in `_pay` (`:72`), `press` (`:96`), the tick buffer (`:121/:125`, using `_aw(_buf_i)`), `skill_name` (`:266`), `cd_ratio` (`:273`), `skill_ready` (`:278`) and `touch_text` (`:286`).
- Add `"aw": aw` to the `air_skill` emit at `:88`.

**kit_inherit.gd.**
- `_aw(i) = _awake() and (awk_mask >> i) & 1 == 1 and not slot_locked(i)`.
- `_look_aw() = _awake() and awk_mask != 0`.
- `move_aw(id) = bool(player.air._mv(id).get("aw", false))`.

**Effect on cooldowns.** `_commit(i, _aw(i))` means slots that are not awakened keep using and ticking `cds[i]` during an awakening; only awakened slots use `cds_aw`. `on_awaken` zeroing all of `cds_aw` (`kit_base:136-138`) is harmless.

**Edits in kit_dragon:**
- `:183-185` `touch_text`: read `touch_awake` only if `_aw(i)`.
- `:195` `_col()`: use `_pal_col(_look_aw())`.
- `:388` `_end_fx(c, _awake())`: use `_look_aw()`.
- `:732` `var aw := _awake()`: use `move_aw(id)`. Otherwise a normal 摆尾 (`_tail(...aw)`, `:831`) turns gold while Q is not awakened. Add `"aw": true` in the def to `dr_awk`, `dr_ae`, `dr_az`–`dr_az4`, `dr_aq`, `dr_ar`.
- `:1401` (`claw_hit` inside `_line_once`, used by summon): use `false`, or `_aw(3)`.
- `on_awaken` (`:609-625`):
  - `set_half_aw` / wisp / soul gold only if `_look_aw()`.
  - `_primer_make()` only if `_aw(3)`; this also saves the 16 m serpent build.
  - `_hide_portal` only when the opener is `dr_awk`.
- `on_awake_end` (`:627-638`): mirror the same conditions.

**R finisher.**
- R awakened: `_cast(3, true)` → `dr_ar` → `_sl_land` → `end_awaken` + `_fin_pending` → `end("finisher")`, as today.
- R not awakened: `_cast(3, false)` → `dr_r` 召龙 on `cds[3]`; the awakening and the fruit end normally.
- R locked: deny.

**Opener when 0 skills are awakened.** `fruit_layer.awake_move(hero_am)` returns `def.awake_move` if `active and awk_mask != 0`, otherwise `hero_am`.
- The hero's opener is still in `_hero_moves`, so `has_move` (`air_melee:4738`) passes.
- Its fx route through `kit_inherit.on_move_fx` → not a layer id → forwarded to `hero_kit`.
- The AwakenCine title comes from `_mv(am).name` (`:4757` area), so it shows the hero's title.
- The half form stays azure; the +30 % `AWAKE_DMG` still applies; the fruit timer still pauses (`fruit_layer:162`), or add a `def.pause_any` toggle.

**HUD and pop colours.**
- `hud.gd:683`: `changed := bool(info.get("aw", aw and ...))`.
- `hud.gd:685`: pick the key colour per slot from `info.aw` / `info.layer_col`.
- `main.gd:552`: colour by `info.get("aw")`.

## (d) Network: which inheritance is active

- `flags` is a plain `int` in `_state(pos, yaw, st, realm, hp, pose, pose_n, lv, vel, flags: int)` (`net.gd:586-587`), packed at `net.gd:569-572`.
- Bits in use: 1, 2, 4 from net (channeling, clash, tribulation) and 8, 16, 32, 64, 128 from `air_melee.pvp_flags` (`:674-687`). Bits 8..30 are free.
- A Variant int stays 32-bit unless it exceeds that range, so the RPC signature and size don't change.
- `lan_presence` pushes 0 (`lan_presence.gd:263-264`) and uses its own packet, so it is unaffected. `arena_net` extends net.gd and inherits the change.

**Proposed encoding** (`fruit_layer.net_bits()`):
- `64` = active, `128` = full form (unchanged).
- Bits 8..14 = registry `net` index, 0..127. Dragon = 0, so older builds sending a bare 64 are still read as dragon.
- Bit 15 = inheritance awakened look (`_look_aw()`).
- Bit 16 = "v2" marker: the remote uses bit 15 when it is set, and falls back to bit 32 for legacy senders.

**Remote side.** `remote_player._dragon_sync` (`:178-221`) becomes `_inh_sync()`:
- The edge key is `flags & (32|64|128|0x1FF00)`; an index change counts as off → on.
- Resolve `InhDefs.by_net(idx).look`, load it lazily, and warm it on first sight.
- Look-script interface (static): `remote_on(hero, aw)`, `remote_off(hero, fade)`, `remote_aw(hero, aw)`, `remote_full_on(remote) -> Node3D`, `remote_full_off(node)`. For dragon these map to the `DragonBody` calls already at `:188-219`. Keep the `:155` reset-on-skin and the `:329-330` per-frame drive.
- `net._awake_bits` (`:597`) is unaffected.

**FX ids.** Registry entries carry an explicit `fx` base: dragon keeps 100 for interop; new ones use `1000 + 30*(net-1)`, which leaves 130-999 for future heroes. `HeroFx.send` / `_hero_fx(kind:int)` need no change.

The protocol semantics change, so per the PvP memory note the LAN PC package should be swapped.

## (e) Equip flow

**Save data** in `raid_profile.gd`:
- `_fresh()` (`:57-62`) gains `"inherit": {"equip": "", "own": {id: {"lv":1, "xp":0.0, "awk":0}}, "shards": {}, "mats": {}}`. This is required: `_load` only copies keys that exist in `_fresh()` (`:108-110`).
- Sanitize it in `_fix_types` (`:130-159`).
- Add `inherit_equipped() -> String` and `set_inherit_equip(id) -> String`. The setter returns `RAID_LOCK` when `in_raid()` (`:510`) and refuses ids that are not owned or not playable.

**fruit_layer.equip(id) -> bool:**
- If `active`, `end("reset")`.
- If the old kit differs, free it (`detach()` + `queue_free()`) and set `inh_kit = null`.
- Set `inh_id`, `def = InhDefs.def_of(id)`, and `lv` / `awk_mask` / `dmg_k` from the save.
- Keep `cd_t` inside levels (stops swapping to dodge the cooldown).
- `has_equip()` = `enabled and inh_id != "" and not def.is_empty()`. `can_eat()` (`:37`) adds `has_equip()`.

**Where to call it:**
- Boot: `main._apply_combat_mode` (`:812-816`), after `set_hero`.
- From the hub page, following the `hero_select_ui.apply_to_player` pattern (`:1150-1160`; hub only, `m.get("level") == null`).
- `set_hero` only ends the fruit (`player.gd:450-451`); the equip survives a hero change.

**Hide when nothing is equipped:**
- `touch_controls.gd:178-180`: add `and bool(player.fruit.call("has_equip"))`.
- `hud.gd:699-700`: same check.
- `player.gd:868-871`: already a no-op because `can_eat` fails.
- Make the F1 help line (`hud.gd:299`) generic ("X 上古传承").

**Dock entry.** `hud._build_dock` (`:881-891`): add `["meta_icon_inherit", "传承", _open_inherit]`. `_layout_dock` (`:894-908`) hard-codes `step*3.0` and a 4-item order array, so make it 5. Pages open via `_open_meta(key)` (`:911`) → `meta_ui._set_tab`.

## (f) tsb_show changes

- **Setup.** After `player.set_hero(hid)` (`:136`), parse `--tsb-inh=hualong[:lv=N][:awk=MASK]`; defaults to lv max / mask 15 so the current walkthroughs stay green. Grant it in the test save and call `player.fruit.equip(...)`. The test profile is wiped every boot (`raid_profile:99-101`).
- **Hard-coded assertions to change:**
  - `:654`: `kit.name == "DragonKit"` → `player.kit == fr.get("inh_kit")`.
  - `:693`: `mid == "dr_awk"` should only be expected when `mask != 0`; otherwise expect `hero_def.awake_move`.
  - `:722`: `& 128` still holds; also assert the id bits `(flags >> 8) & 127 == net`.
  - `:737-738`, `:806-807`: `cd_t > 30` / `absf(dur0-15.0)` / `cd0 > 34` / `weak0 > 1.3` → derive from `def.cd/dur/weak`.
  - `:552`, `:720`: `full_dragon` → `full_form`.
- **`_reset`** (`:204-216`): unchanged except the `full_form` rename. **`_keep_fruit*`** (`:563-593`) needs `has_equip`.
- **New opt-in tags:**
  - `flock` (lv=1): pressing a locked slot leaves `kit.log_lines` unchanged, `air.state` stays IDLE, and `skill_info.locked` is true.
  - `fawk1` (mask=1): after awakening, `skill_name` reads 焚天 / 龙爪 / 神龙摆尾 / 召龙 and the opener is dr_awk.
  - `fawk0` (mask=0): the opener is the hero's, the half form is not gold, and the timer is paused.
  - `farX` (R not awakened): R casts dr_r, the fruit stays active after it, and the awakening does not end.
  - `fdmg`: `_dealt()` scales with `dmg_k` (compare lv 1 against lv max).

## Refactor plan (files and functions)

1. **New `scripts/inherit/inherit_defs.gd`** (RefCounted, no class_name).
   - `const LIST` with 48 entries `{id, net, fx, name, tier, cat, icon, def, kit, look, playable}`. Only 化龙 is playable: `def=res://scripts/heroes/def_dragon.gd`, `kit=…/kit_dragon.gd`, `look=…/dragon_body.gd`, `net=0`, `fx=100`.
   - `static func by_id(id)`, `by_net(n)`, `by_fx(kind)` (range fx..fx+29), `def_of(id)` (lazy `load(def).DEF`, never preload kits), `playable_ids()`.
2. **New `scripts/inherit/kit_inherit.gd`** (extends kit_base): `def`, `inh_id`, `hero_kit`, `_fin_pending`, `_gen`, `lv`, `awk_mask`, `dmg_k`, `unlock`. Overrides `_def`, `touch_text`, `skill_name`, `skill_info`, `_aw`, `slot_locked`, `press`, `units`, `_col`; helpers `_look_aw`, `move_aw`, `fx(n)`, `finish_all()`; default forwarding for `on_move_fx` / `on_proj` / `on_charge_release` / `on_parried` / `on_awaken` / `on_awake_end` / `_e_close`; hooks `on_fruit_begin` / `on_fruit_end`.
3. **kit_base.gd**: add the `_aw(i)` indirection and `"aw"` in `_commit`.
4. **kit_dragon.gd**: `extends "res://scripts/inherit/kit_inherit.gd"`; delete the generic code at `:178-242` and the forward prefixes; apply the per-skill edits from (c).
5. **def_dragon.gd**: add `palette`, `glyph`, `unlock`, `"aw"` / `"slot"` on moves.
6. **fruit_layer.gd**: `equip(id)`, `has_equip()`, `awake_move(hero_am)`, `net_bits()`, `display_name()`, `glyph()`, `palette()`, `gain_exp(v, kind)`; the scaled moves copy; def-driven dur/cd/weak; `full_form`; `"id"` in events.
7. **Wiring**: air_melee (`:44` removed, `:4736`, `:682-686`, `:3655`, `full_form` renames), hero_fx (`:37-46` registry fallback, warm only the equipped kit), remote_player (`_inh_sync`), touch_controls / hud / main per the tables above, raid_profile (`inherit` key plus the two accessors), main (`_apply_combat_mode` equip), `check_load.gd` registry loop, tsb_show per (f).