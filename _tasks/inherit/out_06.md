{
 "summary": "I reviewed the logic and economy of the 上古传承 system. I found no blocker. There are 2 major findings, a cave-transit reset that cancels 化龙 and its cooldown, and a 19 to 27 hour pace to fully awaken 化龙. There are 10 minor ones, including 2 small code bugs (the starter 古魂 is wasted on a draw that is already guaranteed, and \"pick all\" with a full bag leaves the materials in the chest). No game files were edited.\n\nWhat I ran, all passing with no script errors:\n- `_tasks/inherit/sim.gd`: 136 PASS, bad=0.\n- `_tasks/tsb/check_load.gd`: bad=0.\n- tsb walkthrough `fruit,fe,fz,fq,fr,fawk,fae,faz,faq,far,fend,flock,faw2`: all PASS.\n  - The Lv30 damage multiplier of 1.58 is applied: 龙息 1.5→2.37, 摆尾 1.0→1.58, 召龙 1.6→2.53.\n  - Per-skill awakening comes out as [T,T,F,F].\n  - When nothing is equipped, the transform button is hidden.\n- tsb with `--tsb-level=mulan`, runs `fraid`, `fdmg`, `faw0`: all PASS.\n  - Mastery is +87 for 7 kills as expected.\n  - Kills during the weak period count, kills after it do not.\n  - Realm suppression gives ×0.25, a wandering boss gives +280, and the materials stay out of the bag.\n  - On extraction the save goes from Lv1 285 to Lv3 29.\n- `fraid --tsb-fraid-dead`: PASS. On death all mastery is kept, and materials are cut to half, rounded down (兽骨 11→5, 灵晶 3→1, 古魂 1→0).\n- New probe `_tasks/inherit/review_probe.gd`: confirms the wasted starter 古魂. It runs on its own test save and deletes it afterwards.\n\nThings I checked that are fine:\n- **Odds and pity:** the base odds, the 天灵加持 boost (drops 凡阶 and scales the rest), soft pity from draw 60, the hard pities at 20 and 80 draws, the ten-draw 玄阶 guarantee and the first-draw guarantee.\n- **Duplicates and forge:** duplicates awaken in order E→Z→Q→R. Fusing only uses spares, so the equipped copy and the last copy are safe, and 神阶 cannot be fused. Synth, decompose and fuse cannot be looped for profit.\n- **Saves:** numbers are converted back to integers after loading, bad values are clamped, and old saves get the starter gift only once. Test runs use the test save, not the player's.\n- **Raid:** hub actions are locked during a raid, and materials take no bag slots. Settlement does not run twice after a disconnect, and leftover mastery from an unfinished run is dropped at the next start.\n- **Combat gating:** pressing a locked skill does nothing and is not buffered, and the lock shows on both touch and desktop. Without R awakened there is no finisher. Switching hero ends the transformation, and the PvP damage cap of 1.30 works.\n\nEconomy at 15 kills per minute, using the same per-hour mix as `sim.gd`:\n- **Income per hour:** 270 兽骨 (enough for 33.7 draws) and 44 灵晶 (enough for 22 draws), so 灵晶 sets the pace at **22 draws per hour**. There are also 2.3 古魂 (about 10% of draws boosted) and 17.4 shards.\n- **Shard tiers** depend on the region: about 80% 凡阶 at the edge of 草原, about 50% 神阶 deep in 坠魔谷.\n- **Mastery:** the transformation plus its weak period covers about 32% of play time, which gives about 4250 mastery per hour. That matches the design's 4300. Lv15 comes at about 2.3 h at bot pace (about 3.2 h at real pace), and Lv30 at 15 h (about 21 h).\n- **Full 化龙 awakening** (Monte Carlo, `python -I _tasks/inherit/review_econ_sim.py`):\n\n  | Pace | First awakened skill (median / p90) | 4/4 awakened (median / p90) |\n  |---|---|---|\n  | 22 draws/h (bot pace) | 4.0 h / 13 h | 18.8 h / 24 h |\n  | 15 draws/h (real players, about 0.7×) | 5 h / 17.5 h | 26.5 h / 34 h |\n\n  The shard-synth path saves only about 1 hour.\n\nSuggested numbers (the user sets the odds):\n- **Rate-up:** when a 神阶 card comes up and the equipped, playable 神阶 is not yet 4/4, make it that one 50% of the time. That brings 4/4 to 12.5 h (p90 20 h) at real pace.\n- **Cheaper synth:** cut 神阶 synth from 150 to 100 and double shard drops. That brings 4/4 to about 13 h with p90 about 16 h.\n- **Balance the two materials:** raise the 兽骨 cost per draw to 12, or add a little 灵晶 to normal mobs.\n- **Faster early unlocks:** UNLOCK [1,3,6,10].\n- **Starter:** make the starter's first 神阶 always 化龙.\n\nA full report file could not be written: the harness blocks report files from subagents, so these findings are the report.\n\nFiles added (probes only):\n- D:/GodotProjects/修仙游戏/_tasks/inherit/review_probe.gd\n- D:/GodotProjects/修仙游戏/_tasks/inherit/review_econ_sim.py",
 "findings": [
  {
   "area": "scripts/ex/ex_level.gd::_teleport (~line 1045); also raid_manager.gd tribulation start (~1169), lab/mijing_level.gd void return (~1161)",
   "severity": "major",
   "problem": "Walking through a cave or light-well on the new maps calls player.force_ground() with no argument, which runs fruit_layer.reset(). That ends the transformation at once and clears cd_t, weak_t and cur_id. Starting a tribulation inside a raid, and being sent back from the void on the lab map, do the same.",
   "evidence": "player.gd force_ground(keep_fruit := false) calls fruit.call(\"reset\") when keep_fruit is false. fruit_layer.reset() runs end(\"reset\"), which leaves no cooldown and no weak period, then sets cd_t = 0. The 回出生点 key in main.gd and the fall respawn in hub_hall.gd (~1429) already use force_ground(true) or end(\"respawn\"), but ex_level._teleport does not.",
   "fix": "In ex_level._teleport, call player.force_ground(true) so the transformation keeps running. If the transformation should stop, call player.fruit.end(\"respawn\") first so the cooldown and weak period still apply. Do the same at raid_manager ~1169 and mijing_level ~1161."
  },
  {
   "area": "Economy: inherit_defs.ODDS / SYNTH_COST / DROPS (time to fully awaken 化龙)",
   "severity": "major",
   "problem": "Fully awakening 化龙 (4 duplicates) takes about 19 h at bot pace and about 27 h at real-player pace, with p90 at 24 h and 34 h. The first awakened skill (E) takes a median of 4 to 5 h, p90 13 to 17 h. So 神龙降世 arrives far later than the Lv15 R unlock at about 2.3 to 3 h. The shard-synth path barely helps: one 化龙 synth costs 150 神阶 shards, which is 18 to 75 h of 神阶 shard income depending on region. Fusing upward into 神阶 is also closed for about 20 h, because spares only appear after an item is 4/4 and the 8 天阶 items need 40 copies before the first spare.",
   "evidence": "Monte Carlo in _tasks/inherit/review_econ_sim.py (same odds, pity and boost logic as inherit_store, with fuse, decompose and synth). Income per hour, from the sim.gd estimate: 22 draws, 2.3 古魂, 17.4 shards. Results: at 22 draws/h, first awakening 4.0 h (p90 13.2) and 4/4 18.8 h (p90 24.0); at 15 draws/h, first awakening 5.0 h (p90 17.5) and 4/4 26.5 h (p90 34). With synth turned off, 4/4 is only about 1 h slower. The effective 神阶 rate is 2.9%, so 化龙 comes up about 0.73% per draw.",
   "fix": "Add a rate-up: when a 神阶 card is rolled and the equipped, playable 神阶 is not 4/4, give that one 50% of the time. That brings 4/4 to 12.5 h (p90 20.5) at 15 draws/h. Also cut SYNTH_COST[4] from 150 to 100 and double the shard rates (mob 2%, elite 30%, boss_wander 100%, rival 60%). Synth then becomes a real backstop: 4/4 at 13.2 h with p90 15.8 h. The user sets the final odds."
  },
  {
   "area": "scripts/inherit/inherit_store.gd::draw (boosted := i < boost)",
   "severity": "minor",
   "problem": "古魂 boosts go to the first draws of a batch. A draw that already has a floor of 天阶 or higher (the very first draw, the 20-draw 天阶 pity, the 80-draw 神阶 pity) gets nothing from a boost, so the 古魂 is used up for nothing. The starter gift has exactly 1 古魂, and 一键放入 for the starter ten-draw always puts it on the first draw.",
   "evidence": "review_probe.gd on a fresh save: 一键放入 places 10 draws + 1 古魂, and the first card has boosted=true, pity=first, tier=3, leaving 0 古魂. _dist(false, 20, 1, false, 0) and _dist(true, 20, 1, false, 0) both return [0, 0, 0, 77.8, 22.2].",
   "fix": "For each draw, first compute the unboosted _dist. Only spend a boost when its min is 0, so draws under the first, hi or top guarantee are skipped. Give back any 古魂 left unused, or hand out boosts from the last draw backwards."
  },
  {
   "area": "Economy: inherit_defs.DRAW_COST vs DROPS (兽骨 / 灵晶 balance)",
   "severity": "minor",
   "problem": "灵晶 alone sets the draw rate, so 兽骨 piles up with nothing to spend it on.",
   "evidence": "Per hour at 15 kills/min: 兽骨 is about 270, enough for 33.7 draws at 8 each. 灵晶 is about 44, enough for 22 draws at 2 each, and 61% of it comes from elites. That leaves about 95 surplus 兽骨 per hour.",
   "fix": "Option 1: change DRAW_COST to 兽骨 12 + 灵晶 2 and the STARTER 兽骨 to 120. Both run out together at about 22 draws per hour. Option 2: add 灵晶 to the mob drops (2% ×1), or make elite 灵晶 100% ×1~2, if more draws per hour are wanted."
  },
  {
   "area": "scripts/raid_manager.gd::pick_up (chest, idx = -1)",
   "severity": "minor",
   "problem": "When the bag is full, \"pick all\" on a chest stops at the first regular item that will not fit. The inh_mat and inh_shard items are appended after the _loot items, so they stay in the chest even though they take no slot. While the _full_t timer is running the loop does not stop, so the same press behaves differently from moment to moment.",
   "evidence": "In the pick_up loop: if _take fails and (idx >= 0 or _full_t <= 0), it shows a toast and breaks. The early return for inheritance items in _take is never reached for the items after the break. _inh_roll output is appended last in the elite, boss, rival and site loot.",
   "fix": "In the pick_up loop, take items whose kind starts with \"inh_\" first, or use continue instead of break when the failed item is a regular one."
  },
  {
   "area": "scripts/raid_manager.gd::add_insight → _inh_gain(k, …) / net_mob_died",
   "severity": "minor",
   "problem": "Mastery exp does not follow the design formula round(xp_k × 10). The k passed in has already been multiplied by the new-map zone_k.xp (沙海 ×1.2) and the co-op carry penalty _carry_k (×0.25). Kills shared from teammates within 100 m in net_mob_died also give mastery even when the player did not land the kill.",
   "evidence": "_on_mob_died calls add_insight(m.lv, m.xp_k * ck, ...) where ck = _carry_k(...) × zk[\"xp\"]. add_insight then calls _inh_gain(k, ...) with that k. net_mob_died calls add_insight(... k = xp_k * carry * zone ...).",
   "fix": "Pass the raw m.xp_k and the boss flag to _inh_gain separately from the insight multiplier. Whether shared co-op kills should count is a design decision; either decide it or document it."
  },
  {
   "area": "scripts/fruit_layer.gd::net_bits / remote_player._dbody",
   "severity": "minor",
   "problem": "Roster index 0 cannot be sent over the network. The encoding has 'if idx > 0', so a remote player transformed with roster[0] (天羽剑诀), once it opens, would show up as 化龙.",
   "evidence": "In net_bits, f |= (idx & 63) << 8 only runs when idx > 0. _dbody falls back to DRAGON_BODY when idx is 0, and _look_aw uses the old bit 32 when no index bits are set.",
   "fix": "Send idx + 1 (6 bits allow up to 63) and subtract 1 when decoding in remote_player._dbody and _look_aw. A value of 0 then means an old client, treated as 化龙."
  },
  {
   "area": "inherit_store.cd_mult / fruit_layer.refresh (Lv25 milestone)",
   "severity": "minor",
   "problem": "The Lv25 milestone '冷却 −10%' only shortens the transformation cooldown (fruit_layer._cd_full = def.cd × cd_mult). The four skill cooldowns stay the same, but the UI text reads as a general cooldown cut.",
   "evidence": "cd_mult is only used in fruit_layer.refresh: _cd_full = d.cd * Store.cd_mult(i). kit_inherit._cd_full and kit_base._cd_full never use it. MILESTONES says [25, \"冷却 -10%\"].",
   "fix": "Change the label to '传承冷却 −10%'. If skill cooldowns should also drop, multiply by fruit.cd_mult in kit_inherit._cd_full."
  },
  {
   "area": "Early pacing / migration: inherit_defs.UNLOCK, inherit_store._grant_starter",
   "severity": "minor",
   "problem": "Migrated and new saves get 化龙 at Lv1 with 0/4 awakened, so a 15-second transformation only has 龙息 at first. Z, Q and R unlock at Lv5, Lv10 and Lv15, about 0.33, 1 and 2.3 h of transformed play at bot pace and about 1.5× longer at real pace. 神龙降世 needs 4/4. Until today every player had all four skills plus the finisher, so existing players lose something on migration. It is also a thin first impression, against the brief to make it look great and exciting (「看的很爽」).",
   "evidence": "_grant_starter calls _new_entry() (lv 1, aw 0). UNLOCK = [1, 5, 10, 15]. The flock take confirms locked = [false, true, true, true] at Lv1.",
   "fix": "Use UNLOCK [1, 3, 6, 10], or grant old saves Lv5. Make the starter's first-draw 天阶-or-better guarantee give a 化龙 duplicate when it rolls 神阶, or guarantee one 化龙 awakening in the first ten-draw, so players see the duplicate → awaken loop right away."
  },
  {
   "area": "inherit_defs.death_keep (DEATH_KEEP 0.5, floor)",
   "severity": "minor",
   "problem": "On death, rounding down means a single 古魂 is always lost. 古魂 is the rarest material at about 2.3 per hour and is mostly carried one at a time.",
   "evidence": "In the fraid --tsb-fraid-dead take, 古魂 went 1 → 0 at settlement. death_keep(1) = floor(0.5) = 0.",
   "fix": "Round 古魂 up on death (ceil), or exempt 古魂 from the death loss. Keep floor for 兽骨 and 灵晶."
  },
  {
   "area": "scripts/inherit/kit_inherit.gd::_hit_one / air_melee._layer_dk (PvP cap)",
   "severity": "minor",
   "problem": "The +30% PvP cap only applies when the target has pvp_peer, which only remote_player has. The arena (擂台) AI sparring partner and AI cultivators take the full Lv30 bonus of +58%. That is fine for PvE, but the arena AI stands in for a PvP opponent.",
   "evidence": "air_melee._pvp(t) returns true only if t has_method(\"pvp_peer\"), and only remote_player.gd defines it. dmg_k(pvp) picks between _dmg and _dmg_pvp based on that.",
   "fix": "Optional: in arena_duel, also treat the AI sparring partner as PvP (for example a pvp_like meta that _pvp checks)."
  },
  {
   "area": "scripts/raid_profile.gd::_load (cross-version saves)",
   "severity": "minor",
   "problem": "An older build that does not know the inherit key (the LAN playtest package, or a cached old web build) drops inherit on its next save, because _load only copies keys that exist in its own _fresh(). Back on the new build, inherit is empty, granted is false, the starter gift is given again, and the whole collection is gone. This is an existing pattern that the farm data also has.",
   "evidence": "_load copies src keys only when _d already has them (`for k in _d.keys(): if src.has(k)`). InheritStore.data() grants the starter whenever granted is false.",
   "fix": "Make _load keep unknown top-level keys from the file (copy all src keys, not only those in _fresh()), so older builds pass the data through. Also refresh the LAN package and web build together with this change."
  }
 ]
}