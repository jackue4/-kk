# Economy, save data, progression and drops: integration facts for 上古传承

All references below are to branch `raid-block-world`. Nothing was edited.

## 1. Save and profile (`scripts/raid_profile.gd`, no class_name, used via preload)

**Files**
- Player save: `user://xiuxian_profile.json` (PATH, :20). Self-test save: `user://xiuxian_profile_selftest.json` (:21).
- `test_mode()` (:46) is true when any `--xxx` argument is not in `PLAY_ARGS = ["--touch","--warm","--sliced","--keep-profile"]`.
- In test mode the save is wiped on every load unless `--keep-profile` is passed (:98-101). Every `--tsb-show` / `--raid-*` self-test therefore starts from `_fresh()`.
- `VER := 3` (:23).

**What it stores now** (`_fresh()`, :57-62):
- `ver`, `lingshi` (start 300), `realm` (0..7), `lv` (1..99), `xp` (float)
- `stash` (60 slots; herbs and pills stack 99 per slot), `gear` (3), `carry` (4), `ring` plus `ring_cap` (1..4)
- `live` (in-raid loadout, null when out of a raid), `stats` {raids,out,dead,best,kills,pk_kills,arena_wins}
- `tox`, `tox_t` (dead fields), `seen` (unix seconds, rewritten on every save)
- `farm` {cells:[96], seed}, `hero` (HeroDefs id; all heroes are free)
- There is **no fruit or inheritance field**. `fruit_layer.gd` gives 化龙 to every hero profile: `enabled` only depends on `--no-fruit` (:29), and `can_eat()` only requires `player.hero_id != ""` (:40).

**Load flow** (`_load`, :95-126):
- `_d = _fresh()`, then copy only keys that exist in `_fresh` from the file (:109-111). **A new key must be in `_fresh()` or it is silently dropped.**
- Then `_fix_types()` (:130-157). JSON numbers come back as float, so ints need casting. Pattern: `if not (_d.get("farm") is Dictionary): _d["farm"] = {}` (:156).
- Then `_migrate_v2/v3` if `old_ver` is low, then `_recover_live()`.
- Per-key migration without a VER bump is already done for `hero` (:112-113: `if not src.has("hero"): _d["hero"] = _ex_hero()`).

**Save** (`save()`, :279-285): writes the whole dict with `JSON.stringify` on every mutation (`add_stat`, `add_lingshi`, `spend`, `set_cult`, buy, craft…). It refuses to write an empty `_d`.
- The hub also saves on `NOTIFICATION_APPLICATION_PAUSED` and `WM_CLOSE_REQUEST` (`hub_hall.gd:1593-1606`).
- In-raid convention: no saves except `spend()`. Everything is committed in `raid_manager._finish()` (:3406): insight → `Prog.profile_add_xp` (:3433), then `Profile.add_stat("kills")` (:3423), then `Profile.end_raid(...)` (:3439), which saves.
- `in_raid()` (:510) means `live` is a Dictionary. Every hub operation returns `RAID_LOCK` while it is true.

**Subsystem pattern to copy:** `farm_plots.gd:123-150`. A static `data()` normalizes `Profile.data()["farm"]` in place, fixes inner types, migrates old shapes, and then the caller runs `Profile.save()`.

**Things that iterate profile lists:** `wealth()` (:438), `sell_junk()` (:608), `stash_slots()`, `count(name)` (:678, used by crafting, matched by name). Keep inheritance currencies **out of `stash`** so they don't take slots, don't get sold or counted, and can't collide by name.

## 2. Character leveling (`scripts/progression.gd`, "Prog", preloads only raid_data)

**Level curve**
- `_raw_total(L) = floor(2000 × (1.4^(L-1) − 1) / 0.4)` (:40).
- `xp_need(lv) = floor((_raw_total(lv+1) − _raw_total(lv)) × REALM_XP_MULT[r] × XP_SCALE[r])` (:45), where `r = realm_of(lv)` and `LV_PER_REALM = 3`, `MAX_LV = 99`.
- `XP_SCALE = [1.2272, 2.8547, 12.146, 69.167, 392.71, 3345.6, 38097.8, 649363.4]` (:33). `REALM_XP_MULT = [0.3, 0.75, 1, …]` (:30).
- `add_xp(lv, xp, realm, v) -> [lv, xp, used, ups]` (:110) is the loop with bottleneck and overflow carry (`top_lv`, `overflow_cap`, `carry_k`). `profile_add_xp(v)` (:389) writes `lv`/`xp` into the profile without saving.

**Kill → exp: there is no direct exp.** Kills give 心得 (insight), committed only on a successful extraction (`DEATH_KEEP 0.0`).
- `Prog.insight(mob_lv, k, ri) = 9.07 × 1.19^(mob_lv−1) × k × XP_SCALE[mob_tag(ri, mob_lv)]` (:213). KILL_BASE 9.07, KILL_G 1.19.
- `raid_manager.kill_exp(mob_lv, k, ri)` (:507) applies ×`SUPPRESS_GAIN 0.25` if `Prog.suppress_gap(realm, ri) > 0`.
- `raid_manager.add_insight(mob_lv, k, from, kind, ri) -> float` (:541):
  - returns 0 if `not running`;
  - caps at `insight_cap() = Prog.insight(REALM_MOB_LV[r], 1, REALM_REGION[r]) × 800`;
  - launches the flying orbs `_ins_fx.launch(from, got, kind)`, where kind is 0 normal / 1 elite / 2 boss or AI cultivator.

**The three call sites:**
- `_on_mob_died(m)` (:2356). Signal `raid_mob.died`, connected at :1736. It counts only if `not m.slain_by_rival` and, for camp mobs in co-op, the death is within 100 m (:2369). Call at :2376: `add_insight(m.lv, m.xp_k * ck, m.center(), 2 if m.boss else (1 if m.elite else 0), ri)`. `ck` covers the co-op carry penalty and the new-map `zone_k.xp`.
- `net_mob_died(...)` (:958): another player's mob died, I hit it or am a mate, and it is within 100 m (:974-983). Kind is inferred from `xp_k` (≥10 boss, ≥2.6 elite).
- `_on_rival_died(f)` (:2702): AI cultivator, `add_insight(f.lv, 5.0, …, 2, ri)`.

**k values (`xp_k`, set at :1720)**
- `SHAPE_BASE[shape][3]` (`raid_data.gd:209`): beast 1.0, floater 0.9, brute 2.4. Elite ×3. Any boss = 14.0 (lair and wandering alike). AI rival = 5. Summoned adds on new maps = 0 (:1728).

**How bosses differ (loot only)**
- Lair boss: `_loot(ri, 5, 1.3+zb, dep, tag)`, plus `Items.frag(Prog.frag_to(lair_ri))` always, plus `Items.overlord(lair_tag)` at `OVERLORD_P[t] = [1,1,1,.6,.4,.3,.25,.25]` (:2393-2399). Respawns after 600 s.
- Wandering boss: 3 items, bonus 0.8.
- New-map bosses: `_xb_died` (:2119): 5 items (6 for the duo), bonus 1.3/1.4, frag, overlord. Their insight already went through `_on_mob_died` before the branch.
- Boss level: `Prog.boss_level(t, want)` clamps into tier t's 3 levels.

**Measured pace** (`_tasks/numbers_sim/pace_realm.json`, bot probe; memory says real players ≈ 0.7×):
- 16-29 kills/min, avg_k 1.0-1.5, ~2-5 elites per 6 min, 4-9 items/min.
- 灵石 income per minute: 268 at 炼气, 2644 at 元婴, 33175 at 大乘 (roughly 100× across realms). **Don't price draws in fixed 灵石.**
- No mob kills happen outside raid_manager. 试剑台 and 剑冢 (`boss_arena._on_won`, :239) and the arena give no rewards, so inheritance exp can only be earned in 大世界 and 沙海 / 天工.

**Reusing the curve for mastery.** The character curve's 1.4 growth is far too steep for about 30 levels, and `XP_SCALE` ties it to realm. Reuse the shape and the `add_xp` loop with mastery-specific constants and a realm-independent exp:
- **Per-kill mastery exp:** `inh = round(xp_k × 10)` (beast 10, floater 9, brute 24, elite 30/27/72, boss 140 — suggest ×2 so it's 280, rival 50), × 0.25 when suppressed.
  - It counts if `player.fruit.active or player.fruit.weak_t > 0.0`. `WEAK` is 1.5 s, which also covers 召龙 still flying after the transform ends.
- **Curve:** `need(L) = round(300 × 1.12^(L−1))`, max level 30.
  - Fitted at about 6 transformed kills per minute (≈4300 exp/h). Cumulative time: Lv5 0.3 h, Lv10 1.0 h, Lv15 2.2 h, Lv20 4.3 h, Lv25 8.0 h, Lv30 14.5 h (comparable to the ~16 h to 大乘).
  - Unlocks: Lv1 E, Lv5 Z, Lv10 Q, Lv15 R.
  - Damage: `1 + 0.02 × (lv−1)`, so +58% at Lv30. For PvP, clamp it like `PVP_GEAR_ATK_CAP 0.3`.
- **Damage hook points:**
  - `kit_base.units(u)` (:258, `player.air._base() * u`) covers all kit_dragon projectiles (`units(BREATH_U)` and similar at kit_dragon :1021/1037/1232/1365/1579).
  - Layer melee moves are scaled at `air_melee.gd:3476/3538` (`_base() * a["dmg"] * mul`) when `_layer_moves.has(move_id)`.
- **Per-skill awakening hook:** `kit_base._awake()` (:32) is global. It needs a per-slot gate such as `_awake() and awakened(id, i)`.

## 3. World drops on this branch

**Pipeline**
- `_on_mob_died`:
  - normal mobs drop with `KILL_DROP 0.2` (:164; 0.2 also when killed by a rival) as one `_loot(ri,1,…)` item via `_drop_item` (:2404-2406);
  - elites drop a chest `_loot(ri,2,0.5+zb)` titled "精英的遗物";
  - bosses: see section 2.
- AI cultivators: `_loot(ri, 3..4, 0.9+zb)` as "X 的储物袋" (:2709).
- Search sites: `raid_search.gd:269-274` → `Items.roll(...)` → `mgr.site_loot(items, pos, name)` (:2421).
- `_loot()` (:2411) → `Data.roll_loot` (`raid_data.gd:385`) → `Items.roll(level, n, rng, bonus, depth, pill_realm)` (`raid_items.gd:210`). Category bands, in order:
  - key: `0.006 + 0.006 × bonus`
  - tool: +0.07
  - pill: up to 0.34 (30% of these are 回春丹)
  - gear: up to 0.66, tier from `Data.roll_tier(level, rng, luck)`
  - mat: up to 0.84
  - herb: the rest
- Value is multiplied by `Prog.value_mult(depth) = 1 + 0.8·depth`. No 灵石 drops in raids.

**Item format:** a plain JSON dict `{kind, name, tier(0-4), value, …}`.
- Kinds: gear (fx/amt), pill (grade/realm/min_realm/exp/heal), key/frag (to), herb/mat (region), tool (use).
- Tier names and colours: `raid_data.gd:282-285` `TIER_NAMES ["凡品","灵器","法宝","古宝","通天灵宝"]`, `TIER_COLORS`, `TIER_VALUE [30,120,480,1800,7500]`.

**Pickup**
- Nothing is auto-picked. Within `PICK_R 3.6` m the loot shows as cards (`loot_entries`, :2854, rendered by `raid_hud` / `item_view.card`, `item_view.gd:156`).
- `pick_up(pk, idx)` (:2869) → `_take(it)` (:2807): bag of `Data.BAG_SIZE 12` slots (mat takes 2); when full, `_swap_out` swaps out a cheaper item.
- Co-op claims go `net_granted` (:894) → `_take` as well.
- On successful extraction, `end_raid` moves the bag into the stash (or converts it to 灵石 when the stash is full). On death the bag and gear are lost.

**Icons and ground models**
- `Items.icon_name(it)` (`raid_items.gd:317`) → `UiStyle.tex("icon_"+name)` reads `assets/ui/<name>.png` (`ui_style.gd:150-168`). `MetaKit.icon(it)` (`meta_kit.gd:129`) falls back to the kind icon, then to `icon_pouch`.
- Ground models: `raid_pickup._look()` (:44-61). pill/key = "pearl" tinted by tier, mat = bone/bowl, herb = HERB_MODELS, tool = scroll, anything else = "purse".

**The other session working on drops (as of 18:15 today, nothing referenced from code yet)**
- `_tasks/drop_list/` is documentation and screenshot tooling only:
  - `dump_items.gd` (read-only, prints every drop table → `dump.json`, 09:43);
  - `make_doc.py` writes `C:\Users\chenyahan\Desktop\修仙策划案\对局掉落物品全表.md` (09:46);
  - `pearl_shot.gd` renders the 5 tinted pearl drops → `丹药模型一览.png` (09:53).
- `assets/items/pills/pojing_{fan,lingqi,fabao,gubao,tongtian}.glb`: five 3D pill models per tier, named after TIER_NAMES (generated 10:25, imported 10:28). Despite the 破境 prefix, the session's own screenshot is titled 丹药模型一览, so they are either 破境丹 or general pill models. No script loads them yet, but they are already in the web export.
- Inferred intent: replace the "pearl" ground model for pill/key in `raid_pickup._look()` (:50-54) and refresh the drop doc. **To avoid clobbering:** don't edit the `"pill"`/`"key"` arms of `_look()`, `Items.roll()`, or `Data.roll_loot`. Add new kinds as new match arms.

## 4. Currency and 坊市

- The only currency is 灵石: `Profile.lingshi()`, `add_lingshi(n)` (:338), `spend(n)` (:498). The 仙玉 slot in the top bar is now a realm chip (`meta_ui.gd:259-263`, `refresh_money` :336).
- Shop page: `scripts/ex/meta_shop.gd`. `CATS` (:25-26) lists pill/tool/gear/key, then 丹房/储物戒/出售. Goods come from `Items.shop()` (`raid_items.gd:333`), filtered by `item.kind == _cat` (:203-205).
- `Profile.buy(good)` (:630) appends to the stash. Inheritance goods sold later would need a separate branch.
- Hub entrances: `hud.gd:881-907`. `_build_dock` lists [英雄, 坊市, 境界] plus `_bag_btn` 备战. `_layout_dock` uses `x0 = vs.x − 18 − DOCK_D − step×3`; a 5th button means `step×4` and adding it to `order`.
- Meta shell: `meta_ui.gd`. `PAGES` (:23) plus `_set_tab` (:365-415); add an "inherit" page and its aliases there. Or make it a standalone full-screen UI like `HERO_UI`.

## 5. Recommended hooks and save schema

**On-kill mastery exp.** Hook inside `add_insight()` (:541). It already funnels all three kill paths with their guards (`running`, `by_rival`, 100 m).
- Compute from the inputs, not from the capped `got`. For example, at the top after the `running` check: `if player.fruit != null and (player.fruit.active or player.fruit.weak_t > 0.0): _inh_gain += Inherit.kill_exp(k, kind, Prog.suppress_gap(player.realm_idx, ri) > 0)`.
- Commit `_inh_gain` to the profile in `_finish()` just before `Profile.end_raid` (:3439), which already saves.
- Commit it regardless of success, as Blox Fruits mastery does, or apply a constant. **This is a design call for the user.**
- Pass it to `hud.show_result` (`raid_hud.gd:527`) via `extra`.
- Extend the existing `combat_event` signal (`fruit_layer.gd` :91 emits `fruit_begin`, :123 emits `fruit_end`) for HUD floaters. Add a `cur_id` field to fruit_layer; it has no inheritance id today.

**On-kill drops.** Add `_inh_drops(kind, ri, pos, dep)` called from `_on_mob_died` (after the `summoned` return at :2377), `_xb_died`, `_on_rival_died` and `site_loot`.
- Append into the existing chest arrays for bosses and elites; use `_drop_item` for normal mobs.
- New item kinds:
  - `{"kind":"inh_mat","name":"上古残魂","tier":0,"n":1,"value":0}`
  - `{"kind":"inh_shard","tier":t,"name":Data.TIER_NAMES[t]+"传承碎片","n":1,"value":0}`
- In `_take()` add an early branch before `_fits`: `if kind begins_with "inh_": _inh_loot[...] += n; toast; return true`. Bag slots stay free, and it works for chests, cards and co-op claims.
- Settle `_inh_loot` in `_finish`: success = all; death = a proposed `INH_DEATH_KEEP` (0.5 is my suggestion; insight keeps 0).
- Also add icon/desc/badge/KIND_NAMES entries in `raid_items.gd` and a `_look()` arm (e.g. "scroll" or "crystal").
- **Shard tier:** `Data.roll_tier(ri, rng, bonus + depth)` (`raid_data.gd:366`), the same regional distribution as gear. For example, 草原 edge is about 80/16/3/0.6/0.1 and deep 坠魔谷 is about 0.3/1.2/5/20/74.

**Proposed rates** (tune with `life_sim` / `--raid-pace`). At about 15 real kills/min this gives roughly 5 draws per hour:

| Source | 残魂 (draw material) | 碎片 (shard) |
|---|---|---|
| Normal mob | 2% ×1 | 0.5% |
| Elite | 60% ×1 | 15% |
| Wandering boss | ×3 | 50% |
| Lair or new-map boss | ×4 | 100% ×2 |
| AI rival | ×1 | 30% |
| 禁制宝库 / 宗门宝罐 | ×2 | 30% |

- Draw cost: 10 残魂 per draw, 90 for a ten-draw. If 灵石 is added as a fee, scale it by realm.
- Synthesis cost per tier: [20, 30, 50, 80, 120] shards.
- A duplicate awakens the next of 4 skills. After 4/4, each further duplicate gives [5, 8, 12, 20, 30] shards of its tier.
- 5 spare copies of tier t fuse into 1 random copy of tier t+1.
- Gacha odds: 45 / 30 / 17 / 6.5 / 1.5 %, with a guaranteed 古宝+ within 30 draws and 通天 within 90.

**Save schema.** Add `"inherit": {}` to `_fresh()` (:57-62) and a Dictionary guard in `_fix_types()` (:156-157 pattern). All inner normalization lives in a new static `scripts/inherit/inherit_store.gd::data()`, in the farm_plots style.

```
"inherit": {
  "v": 1,
  "owned": {"<id>": {"n": 1, "spare": 0, "lv": 1, "xp": 0.0, "aw": 0, "new": true}},
  "eq": "hualong",
  "mats": {"canhun": 0},
  "shards": [0, 0, 0, 0, 0],
  "pity": {"since_hi": 0, "since_top": 0},
  "draws": 0
}
```

- `aw` is a 4-bit mask of awakened skills. `spare` is the number of copies available for fusion.
- Cast `n`, `spare`, `lv`, `aw`, `shards[i]`, `pity` and `draws` to int; JSON returns floats.
- On first creation, grant `hualong` at Lv1 and equip it. Test profiles start fresh, so the existing `--tsb-only=fruit…` assertions keep passing, and current players see no regression.
- No VER bump is needed: the key-copy loop at :109 picks the new key up.
- `fruit_layer.eat()` (:54) should gate on `eq` and read the unlock and awakening state.
- Every hub operation (draw, synthesize, fuse, equip) must return `RAID_LOCK` when `Profile.in_raid()`.

## 6. Side notes

- The user's icon folder `D:/GodotProjects/修仙游戏/修仙秘技图标/Q弹灵丹立体版/单图/` holds 48 PNGs, 192×192 RGBA, already imported.
  - Prefix groups and counts: 01:2, 02:3, 03:4, 04:5, 05:9, 06:11, 07:5, 08:2, 09:7.
  - There is no file named 化龙; candidates are 04-01 青龙游身 and 05-07 赤牙龙噬.
  - They sit at the project root and are not excluded by `export_presets.cfg:11`, so the PNGs and the 2.5 MB 总览.png ship in the web pck. That matters for the web memory budget.
  - `UiStyle.tex` only reads `assets/ui/`; these icons need copying there or their own `load()` path.
- Adding or removing `@rpc` functions requires bumping `net.gd` `DISC_TAG` ("XIUXIAN_T2"). New item kinds travel inside the existing drop dicts and need no bump.