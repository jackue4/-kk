# Blox Fruits (Gamer Robot Inc) — Core Gameplay Systems

Research date: 2026-11-26. The Fandom wiki (blox-fruits.fandom.com) returned HTTP 402 to automated fetches, and Pocket Tactics and Pro Game Guides returned 403. Most findings below come from third-party guides (Beebom, Roblox Den, RBLXGUIDE, Rowatcher, Gfinity and others), plus the official Gamer Robot blog for the Dragon Update. Where a number appears only in a search-result summary (not a fetched page), the entry says so.

Version context: **Update 30 is the current version** (a First Sea rework plus the Magnet fruit; the Beebom patch-notes article is dated 2026-09-05; a search snippet attributes a 2026-09-05 release date to Pocket Tactics). Update 29 ("Control Update") came out around 2025-12-23/25, with patches 29.1 and 29.2 (April 2026). Update 24 (Dragon Update) came out 2024-12-14/16.

## Core loop: quests, leveling, stats, time to max

### Takeaway
The loop is: take a level-gated quest from an island NPC, kill N mobs or a boss, earn XP and Beli, spend 3 stat points per level across 5 stats, then move to the next island and later the next Sea. The level cap was 2,800 for a long time (2,850 per one source for Update 29). Update 30 raises it to 3,000, and the final 200 levels come from First Sea "secrets" rather than XP grinding.

### Cited Findings
- 3 stat points per level. The maximum in any one stat equals the max player level (2,800) — [Fandom wiki via search snippet](https://blox-fruits.fandom.com/wiki/Levels)
- 8,400 total stat points at level 2,800 (2,800 × 3) — [Stat Planner](https://blox-fruit-cfa.pages.dev/calculators/stat-planner)
- The five stats are Melee, Defense, Sword, Gun and Blox Fruit. An example "Fruit main" build is 2800 Melee / 2800 Defense / 1 / 1 / 2800 Fruit, which means you can max 3 of the 5 stats — [itemlevel / bloxmeta search snippets](https://bloxmeta.gg/games/blox-fruits/guides/best-builds-guide)
- Weapon mastery to 600 is claimed to give up to 430 extra stat points (unverified, single source) — [search snippet, gameboost](https://gameboost.com/blog/what-is-the-max-level-in-blox-fruits)
- Update 30 raises the level cap from 2,800 to 3,000 once all secret levels are cleared. Each First Sea island has 3 secret puzzles, each worth a star, and 40 secrets total were added. A Secrets Master NPC was added, and a World Map HUD unlocks after the first secret — [Beebom Update 30](https://beebom.com/blox-fruits-update-30-patch-notes/)
- A search snippet attributes a "level cap 2850" for Update 29 (2025-12-23) to Pocket Tactics' update table. This conflicts with sources that say 2,800 → 3,000 — [Pocket Tactics (403, snippet only)](https://www.pockettactics.com/blox-fruits/update)
- Update 30 also reworked the UI: NPC dialogue, HUD, stats menu, profile, weapon and boat previews, and boss drop previews — [Beebom](https://beebom.com/blox-fruits-update-30-patch-notes/)
- Update 29 added "Build presets" for saving stat and gear setups — [Rowatcher](https://rowatcher.com/news/blox-fruits-update-29-how-the-control-rework-and-dungeons-changed-everything)

### Inferences
- The stat design is a constraint: 3 points per level is less than enough to max all 5 stats (max × 5 would be needed), so players commit to builds. Respec exists (see gaps).
- The 2,800 → 3,000 cap via secrets moves endgame progress from grinding to exploration and puzzles, which is a notable design pivot.

### Gaps
- The exact XP curve (formula per level) was not retrieved because the Fandom page was blocked.
- No reliable "hours to max level" figure was found. Community estimates were not retrieved.
- Stat reset cost (Fragments) and 2x XP codes were not verified.

## Map structure: three Seas, island levels, bosses, travel

### Takeaway
There are three Seas with level ranges of 0–700, 700–1,500 and 1,500–2,800 (more via secrets). Each island has a level band, quest NPCs and 0–3 bosses. Moving to the next Sea is gated by a level plus a story quest/boss. Update 30 redesigned all 16 First Sea islands.

### Cited Findings
- **First Sea** (Roblox Den table):
  - Pirate/Marine start islands (0)
  - Jungle 10–30 (Gorilla King, Saber Expert)
  - Pirate Village 30–60 (Chef)
  - Desert 60–90
  - Middle Island 100 (Saw)
  - Frozen Village 90–120 (Yeti)
  - Marine Fortress 120–150 (Vice Admiral, Greybeard)
  - Lower Skylands 150–190
  - Prison 190–250 (Warden, Chief Warden, Swan)
  - Colosseum 250–300
  - Magma Village 300–375 (Magma Admiral)
  - Underwater City 375–450 (Fishman Lord)
  - Middle Skylands 450–475
  - Upper Skylands 475–625 (Wysper, Thunder God)
  - Fountain City 625–700 (Cyborg)
  - Source: [Roblox Den](https://robloxden.com/game-codes/blox-fruits/guides/all-blox-fruit-islands)
- **Second Sea**:
  - Kingdom of Rose 700–875 (Diamond, Jeremy)
  - Green Zone 875–950 (Orbitus, formerly Fajita)
  - Graveyard 950–1,000
  - Snow Mountain 1,000–1,100
  - Hot and Cold 1,100–1,250 (Smoke Admiral; Order raid boss)
  - Cursed Ship 1,250–1,350 (Cursed Captain)
  - Ice Castle 1,350–1,425 (Awakened Ice Admiral)
  - Forgotten Island 1,425–1,500 (Tide Keeper)
  - Dark Arena (Darkbeard)
  - Indra Island (rip_indra)
  - Source: [Roblox Den](https://robloxden.com/game-codes/blox-fruits/guides/all-blox-fruit-islands)
- **Third Sea**:
  - Port Town 1,500–1,575 (Stone)
  - Hydra Island 1,575–1,700 (Island Empress)
  - Great Tree 1,700–1,775 (Kilo Admiral)
  - Floating Turtle 1,775–1,975 (Captain Elephant, Beautiful Pirate)
  - Castle on the Sea 1,975 (rip_indra raid boss)
  - Haunted Castle 1,975–2,075 (Soul Reaper)
  - Sea of Treats 2,075–2,450 (Cake Prince, Cake Queen)
  - Tiki Outpost 2,450–2,650
  - Submerged Island 2,600–2,800
  - Source: [Roblox Den](https://robloxden.com/game-codes/blox-fruits/guides/all-blox-fruit-islands)
- **Travel to the Second Sea:** reach level 700 and complete the Military Detective quest at Prison. **Travel to the Third Sea:** reach level 1,500 and complete King Red Head's quest under the Colosseum — [Roblox Den](https://robloxden.com/game-codes/blox-fruits/guides/all-blox-fruit-islands)
- Another guide says the Third Sea also requires defeating Don Swan and rip_indra and clearing the Colosseum quest — [Progameguides via search snippet](https://progameguides.com/roblox/all-sea-requirements-in-blox-fruits-explained-roblox/)
- Update 30 redesigned all 16 First Sea islands (layout, textures, lighting) and refreshed all First Sea bosses, adding a secret awakened mode for each. The Gacha Dealer moved to Middletown — [Beebom](https://beebom.com/blox-fruits-update-30-patch-notes/)
- Update 24 reworked Hydra Island, Port Town, Great Tree and the Tiki expansion — [epicdope via search](https://epicdope.com/blox-fruits-dragon-rework-update-24-complete-guide-with-patch-notes)

### Inferences
- The Sea gates act as act breaks: each Sea is a new zone with roughly 2× higher mob levels and a new tier of systems (Second Sea: raids, awakenings, races V3; Third Sea: V4, Godhuman/CDK, sea events).
- Island counts vary by source (the Second Sea is listed as 10 or 11 islands, the Third Sea as 7 or 8), depending on whether minor islands are counted.

### Gaps
- The post–Update 30 level bands for the First Sea may have shifted with the rework. Not confirmed.
- A Fourth Sea is only rumored, from datamines and community polls. A December 2026 launch is speculation — [Rowatcher](https://rowatcher.com/news/blox-fruits-update-29-how-the-control-rework-and-dungeons-changed-everything)

## Blox Fruits (devil fruits): types, rarity, acquisition, skills, mastery

### Takeaway
Fruits come in 5 rarity tiers (Common → Mythical). You get them from tree spawns, the Blox Fruit Dealer (stock rotates every 4 h; the Mirage/Advanced dealer every 2 h), the gacha, Robux, trading, and newer event gachas. Each fruit has a Z/X/C/V/F skill kit that unlocks with fruit mastery. Some fruits transform. Fruits are continually reworked (Dragon, Control, Blade, Diamond, Gas; Magnet is new in U30).

### Cited Findings
- 5 rarities: Common, Uncommon, Rare, Legendary, Mythical. Mythicals are rarest and most expensive; Commons are the cheapest and most likely to spawn — [esports.net / Beebom via search](https://beebom.com/all-fruits-in-blox-fruits/)
- Stock/spawn chances are community estimates and they conflict. For example, Gravity is listed at 10% stock / 1.5% spawn, Blizzard at 15% / 1.3%, and another source gives a Mythical Natural at 1% stock / 0.76% spawn — [itemlevel](https://itemlevel.net/blox-fruits-all-stock-chance-rate-spawn-chance-rate-updated/)
- Normal dealer stock refreshes every 4 hours and Mirage stock every 2 hours — [Beebom stock](https://beebom.com/blox-fruits-stock/)
- Update 30 example kit (Magnet), which shows the current design pattern:
  - Passive scrap meter with 3 stages. Higher stages boost M1, extend the combo and add defense. Taking damage drains the meter.
  - Z: tap fires projectiles, hold fires a beam.
  - X: magnetic cage; holding increases damage and range.
  - C: tap slams the target; hold absorbs scrap.
  - F: tap grabs and unequips the target's sword; hold enters free flight, which is disabled if you're hit several times within 10 s.
  - Transformation "Maximum Overdrive" with separate tap/hold variants. V untransforms and leaves a self-destructing mech.
  - Source: [Beebom](https://beebom.com/blox-fruits-update-30-patch-notes/)
- Dragon returned to the rollable gacha pool in U30. A Magnet event spawns enemies every hour at XX:00 that drop Magnet Tokens for the Magnet Gacha, which rewards fruits, cosmetics and 7 skinned fruits (also sold as the Robux "Chromatic Gacha Box") — [Beebom](https://beebom.com/blox-fruits-update-30-patch-notes/)
- U29 Control rework: all 4 moves were redesigned (Domain Control Z, Slice N' Dice X, Gamma Blade C, Total Concentration V), and the moves now work outside the domain. The in-game price is reported to have gone from 3.2M to 9M Beli — [Rowatcher](https://rowatcher.com/news/blox-fruits-update-29-how-the-control-rework-and-dungeons-changed-everything) (secondary source; its trading-value claims are unverified)
- The Dragon Update (official, 2024-12-16) made Dragon (East/West) a fruit with 2 transformation options. Allies can ride the dragon. Blade and Diamond were reworked and Gas was added — [Gamer Robot blog](https://gamerrobot.com/blogs/news/🐲-dragon-update)

### Inferences
- The tap/hold split on every key plus a transformation layer shows the current design direction: few keys, deep variants, which suits mobile.
- Monetization is layered on top of fruit acquisition: permanent fruits, skins, gacha boxes and event tokens.

### Gaps
- The fruit-type taxonomy (Natural / Elemental / Beast) and the full per-rarity fruit list were not retrieved; the Fandom page was blocked.
- Tree spawn interval and despawn time (often cited as ~20 min) were not verified.
- Mastery thresholds for unlocking moves (commonly 1/25/50/100/200…) and the mastery cap (600) were not verified for fruits.
- Fruit storage and permanent-fruit mechanics were not covered.

## Fighting styles, swords, guns

### Takeaway
Melee styles form an upgrade chain. Base styles are bought for Beli or Fragments. Superhuman requires mastery in four earlier styles, and Godhuman (Third Sea) requires mastery 400 in five upgraded styles. Sanguine Art is gated behind repeated Leviathan kills. Swords culminate in the Cursed Dual Katana (CDK), which needs Yama and Tushita at 350 mastery plus a six-trial puzzle at level 2,200+. Update 24 reworked or added 12 guns.

### Cited Findings
- Superhuman costs $3M Beli and needs 300 mastery on Dark Step, Electric, Water Kung Fu and Dragon Breath — [tier list via search](https://playhub.com/blog/blox-fruits/fighting-styles-tier-list-290073). Some sources cite 400 instead (conflict).
- Godhuman comes from the Ancient Monk (Floating Turtle, Third Sea). It needs level 1,500+ and mastery 400 in Death Step, Electric Claw, Sharkman Karate, Dragon Talon and Superhuman, plus ~5M Beli. It was released in Update 17.3 — [Beebom](https://beebom.com/how-get-godhuman-blox-fruits), [Sportskeeda](https://www.sportskeeda.com/roblox-news/how-get-godhuman-blox-fruits)
- Sanguine Art comes from Shafi (Tiki Outpost) for $5M plus 5,000 Fragments. It requires multiple Leviathan kills, has life-steal, can break Instinct and can hit Sea Beasts — [tier list via search](https://playhub.com/blog/blox-fruits/fighting-styles-tier-list-290073)
- Tier consensus (2026): SS = Godhuman, Sanguine Art, Electric Claw; S = Sharkman Karate, Dragon Talon; A = Superhuman, Death Step, Dragon Breath — [search snippet](https://playhub.com/blog/blox-fruits/fighting-styles-tier-list-290073)
- Dragon Talon is sold by Uzoth and the Dragon Hunter at the Hydra Dojo, along with upgradeable Dragon abilities — [Gamer Robot](https://gamerrobot.com/blogs/news/🐲-dragon-update)
- CDK requires Yama and Tushita each at 350 mastery and level 2,200+. The puzzle has 6 trials across the Yama and Tushita scrolls (in the Crypt / Turtle Mansion). The Cursed Skeleton boss can only be damaged by Yama/Tushita and drops CDK at a 100% rate. Prima Games says 250 mastery (outlier) — [Fandom via search](https://blox-fruits.fandom.com/wiki/Cursed_Dual_Katana), [Prima](https://primagames.com/gaming/how-to-get-the-cursed-dual-katana-in-blox-fruits)
- U24 reworked or added these guns: Slingshot, Flintlock, Musket, Acidum Rifle, Bizarre Revolver, Cannon, Magma Blaster, Refined Slingshot, Bazooka, Kabucha, Venom Bow and Skull Guitar. It also added a "new combat system" — [Gamer Robot](https://gamerrobot.com/blogs/news/🐲-dragon-update)
- Magnet's F can strip a sword from an opponent, which is a cross-system counter — [Beebom](https://beebom.com/blox-fruits-update-30-patch-notes/)

### Inferences
- The fighting-style tree is a mastery-gated prerequisite graph: earlier styles are mastered as currency for later ones. This forces long-tail grinding at endgame, which is a retention mechanism.

### Gaps
- The full list of styles with prices and locations was not retrieved.
- Requirements for Yama (Elite Hunter kills) and Tushita were not verified.
- The gun mastery system and the full sword list were not retrieved.

## Awakening, raids, Dungeons (U29)

### Takeaway
Fruit awakening is a Fragment sink. Fragments come from Raids: buy a chip from a Second/Third Sea NPC for Beli or a fruit, then clear 5 waves for up to ~1,000 Fragments. Update 29 added Dungeon Mode (2–4 player, room-based, normalized stats) and tradeable Trinkets as a new endgame.

### Cited Findings
- Raid chips unlock around level 1,100 and are bought from the Mysterious Scientist for 100k Beli or a physical fruit. Raid locations are Hot and Cold (Second Sea) and Castle on the Sea (Third Sea). Each raid has 5 waves and pays up to 1,000 Fragments; a failed raid gives a consolation of 60 × island reached — [Beebom](https://beebom.com/blox-fruits-how-awaken-fruits), [Alphr](https://www.alphr.com/blox-fruits-awaken/) (2022–24 sources, may be dated)
- Awakening is bought per move with Fragments. Example: Sand Coffin 3,000, Sandstorm 4,000, Deep Sand 5,000, Tornado Flight 2,000. Totals conflict between sources (e.g. 14,500 for Ice vs. a higher "182,800" figure, which is probably a different aggregate) — [search summary of awakening guides](https://beebom.com/blox-fruits-how-awaken-fruits)
- Advanced raid chips cost 1,000 Fragments or a fruit worth >1M Beli, plus quests — [search summary](https://primagames.com/gaming/how-to-awaken-fruit-in-blox-fruit)
- **U29 Dungeon Mode** (2–4 players, entered via Simulation Hub portals in all three Seas):
  - Difficulties: Normal 10–15 rooms at Lv500+, Hard 15–20 rooms at Lv1000+, Nightmare Lv1800+, Inferno Lv2400+.
  - Challenge mode: 100 rooms, 15-minute timer, +30 s per floor cleared.
  - Players deal damage as if they had 2,800 in every stat (normalized). Each room gives +350 defense and bonus energy.
  - Rewards scale with damage dealt: money, Fragments, materials, Simulation Data, fruits and cosmetics.
  - Source: [Rowatcher](https://rowatcher.com/news/blox-fruits-update-29-how-the-control-rework-and-dungeons-changed-everything)
- **U29 Trinkets:** 5 rarity tiers, tradeable. Bonuses go up to +15% damage, +12% defense reduction, +20% energy regen, +10% move speed and −8% cooldown — [Rowatcher](https://rowatcher.com/news/blox-fruits-update-29-how-the-control-rework-and-dungeons-changed-everything)
- U29 also added a ranked PvP Arena (Elo, 1v1/2v2, weekly tournaments) — [Rowatcher](https://rowatcher.com/news/blox-fruits-update-29-how-the-control-rework-and-dungeons-changed-everything) (single secondary source; treat as moderate confidence)

### Inferences
- Dungeons normalize stats (2,800 in every stat), so party PvE content is accessible regardless of build. Roguelite-style in-run buffs replace gear checks.

### Gaps
- Current raid fruit types (Flame, Ice, Quake, etc.) and post-U29 raid changes were not verified.
- Official U29 patch notes were not found; the in-game bulletin and Discord are the primary sources.

## Race system and Race V4

### Takeaway
Races (Human, Mink, Fishman/Shark, Skypiea/Angel, Ghoul, Cyborg, and Draco since U24) are upgraded through V2/V3 quests and then V4. V4 means: get a Mirror Fractal (Dough King), go to Mirage Island at full moon, look at the moon with your race ability on to reveal a blue gear, then do a group trial at the Temple of Time and insert the gear at the Ancient Clock.

### Cited Findings
- V4 steps: bring a Mirror Fractal from Dough King, travel to Mirage Island at full moon, activate the race ability at the highest point and stare at the moon for ~15 s, and find the blue gear (its location varies by server; it despawns at night's end). Mirage has about a 1% spawn chance — [Gfinity](https://www.gfinityesports.com/article/blox-fruits-race-v4), [Gamertweak](https://gamertweak.com/get-race-v4-blox-fruits)
- At the Temple of Time, pull the lever. During a full moon, players activate their race abilities at the trial rooms; several guides say at least 2 other players are needed. After the trial, put the gear in the Ancient Clock. Race-specific trials include Shark (Trial of Water) and Human (beat a boss in under 1 minute). One guide says mobile doesn't need a full moon after Update 19 — [ProGameGuides via search](https://progameguides.com/roblox/how-to-get-human-v4-in-blox-fruits-roblox/)
- Draco was added in U24 with its own progression, race awakening and trial. It requires Dojo belts, a Dragon Egg (from the Prehistoric Island volcano event) and the Dragon Tether ability from the Dragon Wizard — [Gamer Robot](https://gamerrobot.com/blogs/news/🐲-dragon-update), [Destructoid via search](https://www.destructoid.com/how-to-get-all-dojo-belts-in-blox-fruits/)

### Inferences
- V4 is deliberately social and time-gated (full moon, rare island spawn, group trial), so it drives server-hopping and cooperation.

### Gaps
- V2/V3 requirements per race, V4 passive and tier details ("Ancient One" training, tiers 1–10), and V4 gear upgrades were not retrieved.

## Haki, Instinct, mobility abilities

### Takeaway
Buso (Aura) is bought early and cheaply and is levelled by hitting things. Ken (Instinct) is a level-300 purchase that gives a pool of auto-dodges. Instinct V2 is a Third Sea upgrade. Basic mobility (Air Jump/Geppo, Flash Step/Soru) is bought from the Ability Teacher.

### Cited Findings
- **Buso/Aura:**
  - Costs 25,000 Beli from the Ability Teacher (Frozen Village / Magma Village). No level requirement is stated.
  - Stage XP thresholds: 4k / 12k / 24k / 48k / 60k.
  - Stage 0 gives +10% non-fruit damage, Stage 1 +21%. Later stages reduce damage taken by up to ~30% at Stage 5, which also gives a full-body look and the "Iron Man" title.
  - Source: [RBLXGUIDE (updated 2026-04-25)](https://rblxguide.com/games/blox-fruits/updates/blox-fruits-haki-guide-2026)
- **Ken/Instinct:**
  - Costs 750,000 Beli from the Instinct Teacher (Upper Skylands). Requires level 300 and the Saber Puzzle.
  - 2 dodges at level 1, +1 per level, up to 8 at max level 7.
  - Accessories add dodges: Pale Scarf and Kitsune Mask +2 each; Black Dojo Belt, Holiday Cloak and Leviathan Crown +1 each.
  - Highlight colors: red for NPCs, white for enemy players, green for allies.
  - Source: [RBLXGUIDE](https://rblxguide.com/games/blox-fruits/updates/blox-fruits-haki-guide-2026)
- **Instinct V2:** costs 5M Beli from the Hungry Man (Floating Turtle). Requires level 1,800+, 5,000 Instinct EXP, the Musketeer Hat and the fruit-bowl quest. Recharge is 30 s vs. ~50 s for V1. Patch 29.2 reportedly cut Instinct recharge from 40 s to 30 s — [RBLXGUIDE](https://rblxguide.com/games/blox-fruits/updates/blox-fruits-haki-guide-2026)
- **Mobility:** Flash Step (Soru) costs 100,000 Beli and Air Jump (Geppo) 10,000 Beli, both from the Ability Teacher — [RBLXGUIDE](https://rblxguide.com/games/blox-fruits/updates/blox-fruits-haki-guide-2026)
- **Conqueror:** one 2026 guide lists unlocks at Observation level 300, Buso 600 and Conqueror 2,400. This is uncorroborated, and it conflicts with the Buso "no level requirement" claim above — [search snippet, RBLXGUIDE](https://rblxguide.com/games/blox-fruits/updates/blox-fruits-haki-guide-2026)
- U29: faster Flash Step and dashes inside the Control domain; enhanced Sky Jumps — [Rowatcher](https://rowatcher.com/news/blox-fruits-update-29-how-the-control-rework-and-dungeons-changed-everything)

### Inferences
- Instinct dodges are a discrete defensive resource (a charge pool plus a recharge timer), and certain moves (e.g. Sanguine Art) can "break Instinct". This creates a rock-paper-scissors layer in PvP.

### Gaps
- Conqueror's Haki mechanics were not reliably confirmed.
- Haki colors (cosmetic Aura colors from the Barista/Master of Auras) were not retrieved.

## Late-game content: sea events, Leviathan, Kitsune, Dojo, Dragon update

### Takeaway
The Third Sea endgame revolves around boat-based Sea Events in high-danger zones (Sea Beasts, Leviathan, Prehistoric Island, Kitsune Island, Mirage). U24 added a Leviathan pity system and the Prehistoric Island. The Hydra Dojo awards belts through a quest chain; the Black belt gives +80% movement speed and +1 dodge.

### Cited Findings
- U24 (official, 2024-12-16):
  - Sea event rates adjusted and a "new pity system (no more 8 hours for leviathan)".
  - Prehistoric Island added as a sea event.
  - Hydra Dojo NPCs: Dragon Trainer (belt quests), Dragon Wizard (Dragon Tether), Dragon Hunter (crafts Dragonheart/Dragonstorm/Volcanic Magnet, skin-recipe gacha) and Uzoth.
  - Sea 3 streaming, new chests, offline gifting.
  - Source: [Gamer Robot](https://gamerrobot.com/blogs/news/🐲-dragon-update)
- Belts come from the Dojo Trainer on Hydra Island. White belt: defeat NPCs near your level. Black belt: 8th quest, find 3 bones on Prehistoric Island; gives +80% move speed. Prehistoric Island spawns in sea danger levels 5–6 (sources conflict) — [Destructoid](https://www.destructoid.com/how-to-get-all-dojo-belts-in-blox-fruits/), [Sportskeeda](https://www.sportskeeda.com/roblox-news/how-get-black-belt-blox-fruits)
- Leviathan kills gate Sanguine Art. The Leviathan Crown gives +1 Instinct dodge — [search snippets](https://playhub.com/blog/blox-fruits/fighting-styles-tier-list-290073), [RBLXGUIDE](https://rblxguide.com/games/blox-fruits/updates/blox-fruits-haki-guide-2026)
- The Kitsune Mask (from the Kitsune event) gives +2 Instinct dodges — [RBLXGUIDE](https://rblxguide.com/games/blox-fruits/updates/blox-fruits-haki-guide-2026)
- Player metrics claimed around U29: ~290k concurrent and 60B+ visits (secondary source) — [Rowatcher](https://rowatcher.com/news/blox-fruits-update-29-how-the-control-rework-and-dungeons-changed-everything)

### Inferences
- Endgame rewards are mostly sidegrades and access items (accessories with dodges, belts with speed, crafting materials, races) rather than raw stats, because stats are capped. Variety comes from rare world events that need boats and groups.

### Gaps
- Kitsune Island mechanics (Azure Ember collection, Kitsune Shrine, trade-ins) and Leviathan hunt steps (Spy NPC, Frozen Dimension, heart) were not retrieved in this session.
- Sea danger level mechanics and boat types were not covered.
