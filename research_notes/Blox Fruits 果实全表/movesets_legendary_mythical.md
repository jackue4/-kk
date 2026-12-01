# Blox Fruits — movesets of the Legendary / Mythical fruits (filling the gap in fruits_legendary_mythical.md §2)

Research date: 2026-11-26.

**How the data was gathered.** The Fandom wiki shows a Cloudflare "security verification" page in the built-in browser (HTTP 403). I did not bypass it. WebFetch of the wiki returns 402. Pocket Tactics and Destructoid return 403, and the Japanese wikiwiki page I tried returns 404.

**Main source.** The primary source is Beebom's "All Fruits in Blox Fruits" (last updated Oct 15, 2026), which lists the key, move name and mastery for every fruit. It has **no descriptions, passives or awakening info**. Descriptions below come only where a second source gave them.

Magnet, Tiger and Dragon are covered in the existing file and are not repeated here.

## 1. Z / X / C / V / F names and mastery

### Takeaway
I have a full key → name → mastery table for all 22 requested fruits from one Oct 2026 source. Several patterns stand out:
- The Beast fruits (Mammoth, T-Rex, Yeti, Kitsune, Venom) put their transformation on **V at 300**, and their F unlocks late (200).
- The Update 26 reworks (Gravity, Creation) and the Control rework have new move names.
- Quake and Buddha have no F listed, and Control has no V listed.

### Cited Findings
Every row is from [Beebom, All Fruits in Blox Fruits (upd. Oct 15, 2026)](https://beebom.com/all-fruits-in-blox-fruits/). The number in brackets is the mastery needed.

**Legendary**

| Fruit | Z | X | C | V | F |
|---|---|---|---|---|---|
| Quake | Quake Punch (1) | Quake Wave (50) | Quake Erupt (100) | Dual Tsunami (150) | none listed |
| Buddha | Transform (1) | Impact (1) | Buddha Leap (100) | Buddha Explosion (200) | none listed |
| Love | Heart Shot (1) | Cupid's Zone (50) | Irresistible Attraction (150) | Besto Friendo (200) | Flamingo Ride (100) |
| Creation | Batter Up (1) | Sleight of Hand (45) | Sword Box (90) | Magic City (130) | Fortify (10) |
| Spider | Spider Wraith (1) | Multi-string Attack (50) | Over-heated Sniper (100) | Ultimate Thread (225) | Spider Path (15) |
| Sound | Rhapsody Notes (1) | Fortissimo (50) | Symphonic Radiance (100) | Glorious Harmony (250) | Tempo: Prestissimo (175) |
| Phoenix | Cannon (1) | Regeneration Flames (90) | Fast Kick (160) | Full Transformation (250) | Hybrid Flight (30) |
| Portal | Portal Dash (1) | Parallel Escape (50) | World Warp (200) | Dimensional Rift (300) | Quantum Leap (100) |
| Lightning | Lightning Orb (1) | Thunderstorm (90) | Sky Judgement (160) | Thunderball Destruction (250) | Electric Flash (30) |
| Pain | Fury Jab (1) | Rage Release (100) | Agony Nuke (200) | Torturing Pulse (300) | Torment Warp (50) |
| Blizzard | Snowflake Shuriken (1) | White Out (90) | Howling Wind (160) | Blizzard Domain (250) | Tornado Flight (40) |

**Mythical**

| Fruit | Z | X | C | V | F |
|---|---|---|---|---|---|
| Gravity | Singularity (1) | Orbital Chain (100) | Gravitational Prison (200) | Asteroid Crash (300) | Shooting Star (50) |
| Mammoth | Ancient Cutter (1) | True Prehistoric Punt (50) | Colossal Crusher (100) | Transformation (300) | Stampede (200) |
| T-Rex | Tail Swipe (1) | Predatory Screech (50) | Hunter's Rage (100) | Reptilian Scales (300) | Gigantic Leap (200) |
| Dough | Missile Jab (1) | Pastry River (100) | Piercing Clothesline (200) | Dough Fist Fusillade (300) | Scorching Donut (50) |
| Shadow | Somber Rebellion (1) | Shade Nest (100) | Nightmare Leech (200) | Corvus Torment (300) | Umbrage (50) |
| Venom | Poison Daggers (1) | Noxious Shot (100) | Toxic Fog (200) | Transformation (300) | Serpent's Wrath (50) |
| Control | Domain Control (1) | Slice N' Dice (150) | Gamma Blade (250) | none listed | Transmutation (75) |
| Gas | Suffocating Fumes (1) | Bursting Vapor (100) | Smog Demons (200) | Vapor Condensation (300) | Traveling Gas (50) |
| Spirit | Frostfire Grasp (1) | Wrath of Ra (150) | Wrath of Shu (250) | End of Times (350) | Sky Ruler (75) |
| Yeti | Arctic Clap (1) | Frostbite Boulder (50) | Glacial Execution (100) | Transformation (300) | Tundra Rush (200) |
| Kitsune | Accursed Enchantment (1) | Tails of Burning Agony (50) | Fox Fire Disruption (100) | Transformation (300) | Wild Assault (200) |

**Corroboration and conflicts**
- **Venom:** the older Digistatement material agrees that Poison Daggers is Z (1) and Noxious Shot is X (100). — [search summary, digistatement](https://digistatement.com/blox-fruits-tier-list-for-december-2023/)
- **Kitsune F:** a June 2026 guide gives the same Z/X/C/V names and mastery. It lists F "Wild Assault" as *transformed only*, with no mastery number. Beebom says F unlocks at 200. — [gamingpromax Kitsune](https://gamingpromax.com/kitsune-fruit-in-blox-fruits-complete-guide/)
- **Spirit's old kit:** its predecessor Soul (see §4) had Z Soul Snatcher (1), X Wrath of Ra (150), C Outraged Raijin (250), V End of Times (350) and F Sky Ruler (75). The current Spirit keeps X, V and F, but Z became Frostfire Grasp and C became Wrath of Shu. — [rblxguide Soul](https://rblxguide.com/games/blox-fruits/fruits/soul); [Beebom](https://beebom.com/all-fruits-in-blox-fruits/)

### Inferences
- Older kits had F moves for Quake ("Quake Rush") and Buddha ("Buddha Flight"). Beebom's empty F cells probably mean those moves are missing from its list, not that the fruits have no F; I recall the old F names from training data and did not verify them.
- Control's missing V fits the U29 Domain rework, where the Domain is on Z, "Domain Control". It is unclear whether the rework removed V.
- Mammoth, Yeti, Kitsune, Venom and T-Rex follow the same template: transformation on V at 300, F at 200. Exception: Venom's F is at 50. This looks like the post-2024 standard Beast kit.

### Gaps
- I could not confirm the F moves for Quake and Buddha, or a V move for Control, from any fetched source.
- I found no second source for most of the mastery numbers, so there is one-source risk. Creation's low numbers (10/45/90/130) are unusual but plausible for a Legendary rework.
- Moves for the mutations Empyrean and Hellfire are covered in §3; Fiend and Werewolf were not researched.

## 2. Move descriptions, passives, transformations, awakening

### Takeaway
One-line move descriptions and passives were only retrievable for Kitsune, Spirit (via its old Soul page) and Gas/Hellfire. For the rest, the per-fruit pages that would have them were blocked. Awakening is murky:
- One aggregator lists **Quake, Buddha, Spider, Phoenix, Dough and Rumble/Lightning** as awakenable.
- The Summer 2026 patch notes separately confirm awakened kits for Spider, Phoenix and Dough.
- Fragment totals from the guides conflict (14,500 for Flame vs about 5,500 "per fruit"), and no per-fruit table for these 22 fruits could be verified.

### Cited Findings

**Kitsune** (Beast, Mythical)

| Key | Move | Mastery | What it does |
|---|---|---|---|
| M1 | Blue Flame Slashes | — | 4 slashes; the 4th is a whirlwind that spikes airborne foes down; adds burn at 3 tails |
| Z | Accursed Enchantment | 1 | Projectile; a direct hit stuns for about 2 s; a ground hit makes a small AoE knockback |
| X | Tails of Burning Agony | 50 | Zig-zag projectile that chains through up to 3 enemies and then explodes; transformed, it pulls enemies in |
| C | Fox Fire Disruption | 100 | Long-range blue fireball with burn DoT that disrupts movement |
| V | Transformation | 300 | Giant fox spirit with brief invincibility at the start; boosts move strength and speed; allies can ride it; needs at least 1 tail |
| F | Wild Assault | transformed | Fast gap-closer |

- **Passives:**
  - Tail Meter with 3 tails: dealing damage fills it, taking damage drains it.
  - Blue dash trail.
  - Water running while transformed; you fall in once all tails are lost.
  - Ally mount.
  - Speed buff at 2 tails.
- **Obtaining:** the Dealer (8M / 4,000 R$), or the Kitsune Shrine on Kitsune Island in the Third Sea, where offering Azure Embers gives a 0.1% chance.
- Source: [gamingpromax Kitsune (Jun 27, 2026)](https://gamingpromax.com/kitsune-fruit-in-blox-fruits-complete-guide/)

**Spirit** (Natural, Mythical). This is the predecessor Soul's kit as described on rblxguide; the move names partly differ from current Spirit (see §1).
- X Wrath of Ra: the Sun explodes into a fire pillar and 4 fireballs; it burns and raises the Calm meter.
- C (Soul's Outraged Raijin): a Cloud dash and a lightning stomp AoE with stun; it raises the Fury meter.
- V End of Times: the Buddies fire fire and lightning beams, then merge into a big AoE; it is stronger when the Mood meter is maxed.
- F Sky Ruler: flies on the Cloud in Calm mode or the Sun in Fury mode.
- **Passive:** a Calm/Fury "Mood" meter plus Buddies. The Buddies cannot be harmed and spawn at random; Spirit users get them over time.
- **Awakening:** the page's stat box says not awakenable, but its analysis section contradicts that.
- Source: [rblxguide Soul (edited 2026-05-01)](https://rblxguide.com/games/blox-fruits/fruits/soul)

**Gas.** The base kit names are in §1. The patch notes mention a "transformed Z", so Gas has a transformation (Gas Knight form). — [beebom Hellfire guide](https://beebom.com/blox-fruits-hellfire-gas-mutation-guide/)

**Awakenability**
- The bloxodes fruit wiki's awakening list names Quake, Buddha, Spider, Phoenix, Dough and Rumble (renamed Lightning), with no fragment numbers. It does not list Love, Creation, Sound, Portal, Pain, Blizzard, Gravity, Mammoth, T-Rex, Shadow, Venom, Control, Gas, Spirit, Yeti or Kitsune. Absence from that list does not prove a fruit cannot be awakened. — [bloxodes fruits](https://bloxodes.com/wiki/blox-fruits/fruits)
- "Awakened Z" naming for Spider, Phoenix and Dough in the Aug 2026 patch confirms that those three have awakened kits. — [allthings.how balance patch](https://allthings.how/blox-fruits-summer-pvp-update-every-buff-and-nerf-in-balance-patch-001/)

**Fragment costs (conflicting)**
- Flame: 500 / 1,500 / 2,500 / 4,000 / 6,000 = 14,500 total. A Feb 2026 (U28) breakdown gives the same 14,500 total for Flame. — [search summary, bloxfruitscalc / bloxmeta](https://bloxfruitscalc.com/guides/blox-fruits-awakening-guide)
- rblxguide claims a "standard fruit" costs 5,500 total (Z 500, X 1,500, C 2,000, V 1,500). The same page says "0 awakable fruits". Treat it as unreliable. — [rblxguide awakening](https://rblxguide.com/games/blox-fruits/awakening)
- Phoenix: 18,500 for a full awakening according to an old Alphr article (probably outdated). — [alphr (search summary)](https://www.alphr.com/blox-fruits-awaken/)
- Fragments come from raids: Castle on the Sea (Mihawk + Order) and Cake Land (Cake Prince) per rblxguide. — [rblxguide awakening](https://rblxguide.com/games/blox-fruits/awakening)

### Inferences
- The fruits whose kits are built around a transformation or meter (Mammoth, T-Rex, Yeti, Kitsune, Venom, Gas, Spirit, Control, Gravity, Creation) look like the "transformation / meter instead of awakening" family. The older Legendaries plus Dough are the awakening family.
- My unverified training knowledge also had Sound, Portal, Pain/Paw, Blizzard, Gravity and Venom as raid-awakenable. Bloxodes omits them, so this conflicts with the cited source.

### Gaps
- One-line descriptions for the moves of Quake, Buddha, Love, Creation, Spider, Sound, Phoenix, Portal, Lightning, Pain, Blizzard, Gravity, Mammoth, T-Rex, Dough, Shadow, Venom, Control, Gas and Yeti. The per-fruit wiki and guide pages were blocked or not fetched within budget. Beebom has per-fruit guides, such as the [Gas guide](https://beebom.com/blox-fruits-gas-fruit-how-get-moves), which are the next place to look.
- Per-fruit fragment costs, and a definitive awakenable list for the current version.
- Passives for the non-Kitsune fruits, for example Buddha's size/defence passive, Phoenix's regeneration and Dough's observation-style passive. These are not verified.

## 3. Empyrean (Kitsune mutation) and Hellfire (Gas mutation)

### Takeaway
Empyrean is a red-orange Kitsune mutation from the Christmas 2025 event. It came from a Robux bundle, a post-event shop (needs Permanent Kitsune) or Winter Fruit Box skins, and the wiki also says it can be found under trees. Hellfire is the grand prize of the Halloween 2026 "Hellfire" event's Spooky Gacha, with a Robux option. Both change the moveset, and mutations do not share mastery with the base fruit.

### Cited Findings

**Empyrean**
- The wiki calls it a Mythical Kitsune mutation with a "slightly modified moveset". It can be found under a tree as a physical fruit, bought as part of the Beast Bundle, or bought alone with Permanent Kitsune. It can also come from eating the Galaxy Empyrean Kitsune skin, a 1/125 roll in the Winter 2025 Fruit Box. Mutations do not share mastery with the original fruit. — [search summary of Fandom Empyrean / Mutations](https://blox-fruits.fandom.com/wiki/Empyrean)
- Moveset changes:
  - Fire recoloured from blue to red and orange.
  - M1 has longer range, and its 4th hit pulls enemies into an AoE.
  - Z becomes a holdable, steerable beam, "Sweeping Firestorm".
  - C gets a cutscene-style animation.
  - Transformed damage reduction is better.
- Purchase routes from the same source: the Fox Spirit Bundle at 4,999 R$, or 2,000 R$ post-event if you own Permanent Kitsune.
- Source: [gamingpromax Kitsune](https://gamingpromax.com/kitsune-fruit-in-blox-fruits-complete-guide/)
- **Release date conflict:** the wiki Mutations page says Update 28. Gamingpromax says "Update 30 (Christmas 2025 event)", which is impossible because U30 is Sep 2026. — [Fandom Mutations (snippet)](https://blox-fruits.fandom.com/wiki/Mutations); [gamingpromax](https://gamingpromax.com/kitsune-fruit-in-blox-fruits-complete-guide/)

**Hellfire**
- Grand prize of the Spooky Halloween Gacha (NPC Zioles) during the Hellfire Halloween Event, at 500 Spooky Tokens per roll.
  - Tokens come from Harvest Moon trick-or-treating, door minigames, smashing pumpkins, and the Hell Rider and Werewolf bosses.
  - Robux options: 1,250 R$ with Permanent Gas, or the 3,499 R$ Soulfire Bundle.
  - Source: [beebom Hellfire (upd. Nov 3, 2026)](https://beebom.com/blox-fruits-hellfire-gas-mutation-guide/)
- **Event dates conflict:** Oct 31 – Nov 15, 2026, or Oct 28 – Nov 11, 2026. — [search summary, ofzenandcomputing / rosenberryrooms](https://www.ofzenandcomputing.com/blox-fruits-hellfire-halloween-event-2026-guide-candy-corn/)
- **Base-form kit:**
  - M1: fiery blade combo.
  - Z: projectile that splits into 4.
  - X: tap for an instant explosion, hold for a longer-range explosive.
  - C: smog demons (tap or hold).
  - F: fiery teleport with homing fireballs.
  - V: needs a full Hellfire Meter and transforms you into the **dual-chainsaw Hellfire Demon**.
  - Source: [beebom Hellfire](https://beebom.com/blox-fruits-hellfire-gas-mutation-guide/)
- **Hellfire Demon kit:**
  - M1: larger chainsaw combo.
  - Z: hold to pull with a flaming chainsaw.
  - X: tap for a vertical flame slash, hold for a fire tornado.
  - C: tap for a wave of flame demons, hold for a massive demon barrage.
  - F: teleport plus an AoE demon fire skull.
  - V: ends the transformation.
  - Source: [beebom Hellfire](https://beebom.com/blox-fruits-hellfire-gas-mutation-guide/)
- **Hellfire Meter:**
  - It fills passively and faster when you land hits. Taking damage, attacking or moving over water drains it while transformed.
  - The form gives heavy damage reduction, faster movement and dash, water-walking, and upgraded attacks.
  - Source: [beebom Hellfire](https://beebom.com/blox-fruits-hellfire-gas-mutation-guide/)

### Inferences
- The Empyrean "Update 28" date fits a Christmas 2025 release only if U28 overlaps late 2025. U29 was Dec 23, 2025, so the event most likely sat around U29. This is unresolved.

### Gaps
- Empyrean mastery unlocks and its full per-key list.
- Hellfire mastery unlocks, and whether Hellfire is still obtainable after the event (via the Robux shop or not).

## 4. What "Soul" is

### Takeaway
Soul is not a separate fruit or a mutation. It is the **old name of Spirit**, which was revamped and renamed in Update 17 (17.3.5 per the wiki) and marked "Removed from game". games.gg listing both Soul and Spirit is most likely a stale or duplicate entry.

### Cited Findings
- "Soul was revamped and renamed to Spirit." Soul was a Mythical Natural fruit at 3.4M / 2,550 R$, marked "Removed from game" (Update 17). — [rblxguide Soul](https://rblxguide.com/games/blox-fruits/fruits/soul)
- The wiki says Soul was replaced by Spirit in Update 17.3.5. — [search summary, Fandom Soul](https://blox-fruits.fandom.com/wiki/Soul)

### Inferences
- The "Soul" entry in the games.gg S tier refers to Spirit, so the tier list double-counts the fruit.

### Gaps
- None material.
