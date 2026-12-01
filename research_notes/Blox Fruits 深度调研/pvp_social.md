# Blox Fruits: PvP, Social and Multiplayer Systems

Research date: 2026-11-26. The Fandom wiki (blox-fruits.fandom.com) returned HTTP 402 to direct fetches, so its content below comes from search snippets only. Most other sources are fan guide sites (Beebom, games.gg, rowatcher, u7buy, simplegameguide) rather than official developer notes. Reddit threads did not show up in searches, so community-perception notes come from guide sites and wiki forum snippets.

## 1. PvP toggle, Safe Zones, Bounty/Honor (Pirates vs Marines), thresholds, titles

### Takeaway
PvP is tied to team choice: Pirates earn Bounty and Marines earn Honor. Safe Zones (the first island of each Sea, among others) block attacks. Bounty and Honor only start to move from player kills at 2.5M, cap at 30M, and give PvP-only damage/defense buffs that stop at around 20M (sources disagree on 20M vs 25M). Titles unlock at 5M, 10M and 20M. A "3 kills per opponent per 72h" rule limits farming friends or alt accounts.

### Cited Findings
- Players get PvP-only buffs (damage and defense against players, not NPCs) for every 500,000 Bounty/Honor gained. The system works as a rivalry leaderboard. — [Fandom wiki: Bounty and Honor System (snippet)](https://blox-fruits.fandom.com/wiki/Bounty_and_Honor_System)
- Conflict on where the buffs stop: one wiki snippet says players at 20M–30M no longer get PvP boosts, while update notes say there are no more boosts after 25M. A FAQ site says the buff amount "varies by level", can be checked at the Bounty/Honor Expert NPC, and that bonuses stop at 20M. — [Fandom (snippet)](https://blox-fruits.fandom.com/wiki/Bounty_and_Honor_System); [simplegameguide FAQ](https://simplegameguide.co.uk/blox-fruits-bounty-honor-system-faqs)
- How Bounty/Honor is earned: NPC kills give up to 250k. Boss kills give 25 × the boss's level, up to 2.5M. Above 2.5M, the only way to gain more is killing players. — [simplegameguide](https://simplegameguide.co.uk/blox-fruits-bounty-honor-system-faqs); [Fandom snippet](https://blox-fruits.fandom.com/wiki/Bounty_and_Honor_System)
- PvP gains and losses:
  - Killing a victim with less than 2.5M gives nothing.
  - A typical kill gives about 8,575–17,150.
  - The most you can lose to one player kill is about 37,500.
  - Losses get bigger above 20M.
  - Kills flagged as "suspicious" (often M1-spam) give nothing.
  - Combat-logging while combat-tagged is penalized.
  — [simplegameguide](https://simplegameguide.co.uk/blox-fruits-bounty-honor-system-faqs)
- Chat announcements: "BEWARE!" for 5M–14.99M and "A GOD HAS ARRIVED!" for 15M–30M. Pirate Bounty and Marine Honor each cap at 30M; only admins can go above it. — [simplegameguide](https://simplegameguide.co.uk/blox-fruits-bounty-honor-system-faqs)
- Titles:
  - Pirate Hunter / Bounty Hunter: 5M
  - Warlord of the Sea: 10M Bounty
  - Emperor/Empress of the Sea: 20M Bounty
  - Admiral: 10M Honor
  - Fleet Admiral: 20M Honor
  - Marines also have an 18-step rank ladder, from Seaman Recruit (1 Honor) to Legendary Fleet Admiral (30M).
  — [simplegameguide](https://simplegameguide.co.uk/blox-fruits-bounty-honor-system-faqs)
- 3/3 rule: you can only gain bounty from the same opponent 3 times per 72 hours. This is meant to stop farming with friends or alts. — [Fandom snippet](https://blox-fruits.fandom.com/wiki/Bounty_and_Honor_System)
- Safe Zones show "Safe Zone - PvP disabled" and block attacks on players inside them. The first location of each Sea is a Safe Zone, which protects new arrivals.
  - Exceptions: a fight with someone who is still in combat with you is not blocked.
  - A known glitch lets players be hit after dying in combat.
  — [Fandom: Safe Zone (snippet)](https://blox-fruits.fandom.com/wiki/Safe_Zone)
- Private servers have a "Friendly PvP" mode. All PvP is on regardless of team, there is no bounty loss, there is no grace period after death, and all Safe Zones are removed. — [Fandom: Friendly PvP / Private Servers (snippet)](https://blox-fruits.fandom.com/wiki/Friendly_PvP)
- One guide says players above about 2.5M bounty without a V4 race awakening are "missing a major power upgrade". — [games.gg PvP guide, Mar 2026](https://games.gg/blox-fruits/guides/blox-fruits-pvp-guide-builds-movement-combat/)

### Inferences
- The 2.5M floor works like a protected beginner bracket. Low-bounty players lose nothing to gankers, and high-bounty players have to hunt each other. Combined with PvP buffs that stop at 20M+, this keeps the top from snowballing forever.
- The design puts the number in public view: chat banners and titles. A big bounty is a visible social status symbol, which feeds YouTube "bounty hunting" content.

### Gaps
- I could not confirm the exact current mechanic of the PvP on/off toggle (a button in the menu vs. being always on for Pirates) or the cost of switching teams, because the wiki fetch was blocked. From memory (unverified): Pirates can turn PvP off outside combat, and Marines can't hurt each other. Treat this as unconfirmed.
- I found no official figure for the exact % of the PvP buff per 500k.

## 2. PvP meta: combos, stun lock, popular builds, balance complaints, damage caps

### Takeaway
PvP revolves around landing one stun move (for example Ice V, Portal Z, CDK Z) and then chaining 4–6 moves across fruit, sword, fighting style and gun for a "one-shot" combo. The counterplay is Instinct (Observation) dodges, Flash Step, and baiting out whiffs. The biggest balance pass was "Balance Patch 001" / "Summer PvP Update" (community name: Update 32) on 2026-08-07. It had 26 buffs, 8 nerfs and 5 adjustments, patched instant-combo exploits, and added gun aim assist. No source mentions a hard damage cap or an anti-combo (DR/burst limit) system.

### Cited Findings
- Meta as of March 2026:
  - Fruits: Leopard (renamed Tiger in 29.5), Dough V2, Venom, Dragon, Blizzard.
  - Swords: CDK (Cursed Dual Katana), Hallow Scythe, Tushita, Yama.
  - Other: Soul Guitar (gun), Godhuman, Electric Claw, Dragon Talon (fighting styles).
  - Recommended fruits for beginners: Ice and Portal.
  — [games.gg PvP guide](https://games.gg/blox-fruits/guides/blox-fruits-pvp-guide-builds-movement-combat/)
- Example combos:
  - Ice: Flash Step → Ice V (stun) → Ice C → M1×3 → Ice Z → X/finisher. The guide's rule is "land V, then combo".
  - Portal: Flash Step → Portal X → Portal Z → CDK Z → CDK X → Sanguine Z → Sanguine X.
  — [games.gg](https://games.gg/blox-fruits/guides/blox-fruits-pvp-guide-builds-movement-combat/)
- Defensive techniques:
  - "Can trick": keep Observation off, then turn it on at the moment the opponent's move lands to dodge it.
  - Some multi-hit moves can't be can-tricked, so players use Flash Step, ragdoll or spacing instead.
  - Movement tech: use Soul Guitar before a dash to extend it; ragdoll with Yama Z or Sanguine Z and then dash.
  - The guide estimates about 3 months of practice to get good.
  — [games.gg](https://games.gg/blox-fruits/guides/blox-fruits-pvp-guide-builds-movement-combat/)
- Balance Patch 001 (Aug 7, 2026):
  - 26 buffs, 8 nerfs, 5 adjusted.
  - Buffs: Dark, Dough, Quake, Tiger, Werewolf, Spider, Ghost, Ice, Phoenix, Death Step, Sharkman Karate, Dark Blade, Pole V2, Kabucha, Venom Bow.
  - Nerfs: Empyrean Kitsune, Kitsune, Lightning, Sanguine, Dragonheart, Yama, Skull Guitar, Ghoul V4.
  - Adjusted: Control, Diamond, Pain, Shark V4, TTK (True Triple Katana).
  — [Beebom](https://beebom.com/blox-fruits-balance-changes-and-patch-notes-for-summer-pvp-update/); [u7buy (calls it "Update 32", notes devs call it the Summer update)](https://www.u7buy.com/blog/blox-fruits-update-32/)
- Systemic changes in that patch:
  - All gun M1s gained aim assist.
  - Instinct dodge regeneration went from 40s to 30s.
  - The Tab Boost movement exploit was patched (Dragon Talon, Diamond, Electric Claw, Sanguine).
  - The Flash Step instant-combo exploit was removed.
  — [Beebom](https://beebom.com/blox-fruits-balance-changes-and-patch-notes-for-summer-pvp-update/)
- Stun tuning in that patch:
  - Diamond C: +1s stun.
  - Kabucha Z: 0.5s stun instead of a knockup.
  - Venom Bow X: 1s stun even when Instinct-dodged.
  - Ghost Z: 1→1.2s.
  - Dough C: +40%. Spider X: +20%. Eagle V: +30%.
  - Dark Z: self-stun removed.
  - Sharkman Karate X: no longer launches.
  - Ghoul V4 Gear 1 lifesteal: 27%→20%.
  — [Beebom](https://beebom.com/blox-fruits-balance-changes-and-patch-notes-for-summer-pvp-update/); [search summary of nerdschalk/stealthygaming coverage](https://nerdschalk.com/blox-fruits-all-buffs-and-nerfs-in-the-summer-pvp-balance-patch/)
- Coverage disagrees on the patch's size: "over 100 balance changes" vs. 26/8/5. — [u7buy](https://www.u7buy.com/blog/blox-fruits-update-32/) vs [Beebom](https://beebom.com/blox-fruits-balance-changes-and-patch-notes-for-summer-pvp-update/)
- Community perception:
  - Portal has a reputation as a "toxic" fruit.
  - Guide writers say viral one-shot combos are tested on dummies that don't move, and fall apart once the target moves.
  - A Ghost combo on the wiki is labeled "very toxic with Ghoul V4".
  - A wiki forum thread complains about people using Sanguine Z on an NPC mid-1v1.
  — [games.gg](https://games.gg/blox-fruits/guides/blox-fruits-pvp-guide-builds-movement-combat/); [ggwtb one-shot ranking](https://ggwtb.com/blog/blox-fruits-one-shot-combos-real-pvp-ranking--no-cap); [Fandom Ghost/Combos (snippet)](https://blox-fruits.fandom.com/wiki/Ghost/Combos); [Fandom forum (snippet)](https://blox-fruits.fandom.com/f/t/Sanguine%20Art)
- Race V4 as a defensive layer: Shark and Cyborg reduce damage and burst; Ghoul gives lifesteal. — [games.gg](https://games.gg/blox-fruits/guides/blox-fruits-pvp-guide-builds-movement-combat/)

### Inferences
- Instead of a global damage cap or combo breaker, balance is handled by a limited-charge dodge resource (Instinct dodges, regenerating every 30s), per-move stun durations, and defensive races. The devs tune stun seconds per move rather than adding a generic anti-stun-lock rule.
- The fact that "instant combo" exploits needed patching suggests stun lock and burst really are central balance pain points.

### Gaps
- No source confirmed a hard damage cap, a diminishing-returns stun system, or a combo counter. Treat it as "no such system documented".
- I could not get Reddit sentiment (r/bloxfruits did not surface in searches).

## 3. Crews, trading, servers (private servers, players per server, server hopping)

### Takeaway
Trading is in-game only, at seats in the Cafe (Sea 2) or the Mansion (Sea 3). It unlocks at level 700, allows 4 items per side and 5 trades per 8 hours, and enforces a Beli-value difference limit. A huge community "value list" economy sits on top, valuing Robux-bought permanent fruits in billions. Scams are endemic. Crews unlock at level 300 and hold up to 30 members, but they are lightweight (no shared quests or teleports). Servers hold about 12 players. Private servers cost about 200 Robux for 30 days and unlock Friendly PvP.

### Cited Findings
- Trading rules:
  - Unlocks at level 700 (Second Sea).
  - Venues: the Cafe (Sea 2) and the Mansion (Sea 3, which has an extra seat). Both players sit in trade chairs and add items with "+".
  - Limits: 4 items per side, 5 trades per 8 hours.
  - The Beli price gap between sides is limited to about 40%, or 80–100% when permanent fruits or game passes are involved.
  - Trades can't be reversed.
  — [rowatcher trading guide 2026](https://rowatcher.com/news/blox-fruits-trading-guide-2026-permanent-fruit-values-after-update-29)
- Approximate permanent fruit values:
  - Dragon ~2.9B, Kitsune ~2.32B, Yeti ~1.74B, Tiger ~1.69B, Gas ~1.61B, Spirit ~1.56B, Venom ~1.48B, Dough/Buddha ~1.45B, Control ~1.4B.
  - Permanent values are about 2× (top Mythicals) to over 100× (low-tier fruits) their physical values.
  - The Control rework moved its value from about 8M to over 140M.
  — [rowatcher](https://rowatcher.com/news/blox-fruits-trading-guide-2026-permanent-fruit-values-after-update-29)
- Values are community estimates, separate from the Beli dealer price. They move with buffs and nerfs. Guides advise cross-checking two or more sources (FruityBlox, BloxFruitValues and others) and warn of "misinformation, price manipulation, and outright scams". — [search summary of value-list sites](https://bloxmeta.gg/games/blox-fruits/guides/fruit-trading-guide); [fossbytes values list](https://fossbytes.com/roblox-blox-fruits-values-list/)
- Common scams: bait-and-switch (showing a high-value fruit, then swapping in a low-value one), "drop it to trade", and "multi-trade, I'll give the rest in a second trade". — [rowatcher](https://rowatcher.com/news/blox-fruits-trading-guide-2026-permanent-fruit-values-after-update-29)
- Real-money pricing exists on third-party lists (for example Dragon at about $25–40 in a May 2026 list), which shows real-money trading exists despite Roblox ToS. — [search summary, value list sites](https://driffle.com/blog/blox-fruits-values-list-trading-guide/)
- Discord trading ecosystem: many trading, "stock notifier" and "MM (middleman) services" servers, for example a values/stock/codes server with about 199.9k members. — [Discord listing](https://discord.com/servers/blox-fruits-values-and-stock-alert-and-codes-494657697862647810); [MM services listing](https://discord.com/servers/blox-fruits-trading-server-mm-services-1520674882302775346)
- Crews:
  - Creating one needs level 300.
  - Max 30 members, implying a max crew bounty of 900M.
  - A custom logo needs a Roblox decal upload (about 500 Robux, per one low-quality guide).
  - Crews don't auto-teleport members together or share quests.
  — [Fandom Crew (snippet)](https://blox-fruits.fandom.com/wiki/Crew); [playgama guide (snippet)](https://playgama.com/blog/?p=10340)
- Private servers:
  - Price is commonly reported as 200 Robux for 30 days. Other sources say 80 Robux/month, or 100–200 depending on region; the price varies.
  - They hold 12 players, and the owner can invite or kick.
  — [search summary of progameguides/beebom](https://progameguides.com/roblox/blox-fruits-vip-private-server-links); [robloxden](https://robloxden.com/game-codes/blox-fruits/guides/blox-fruits-how-to-get-a-private-server)
- There's a whole content genre of shared "VIP private server links" (progameguides updates monthly, latest Nov 2026), used for farming and boss-hunting without gankers. — [progameguides](https://progameguides.com/roblox/blox-fruits-vip-private-server-links)

### Inferences
- The trading system mixes hard limits (item count, rate limit, value gap) with soft social systems (value lists, middlemen). The value-gap rule is the game's main built-in anti-scam/anti-RMT tool. Value lists exist because Beli price says nothing about PvP demand.
- With only 12 players per server, "server hopping" to find specific spawns (fruits, bosses, Mirage/Kitsune islands, fruit dealer stock) is a core behavior. The Discord "stock notifier / sea event ping" servers exist to support it.

### Gaps
- I could not confirm the public server player cap (12 is commonly reported for private servers; public is believed to be similar but unverified). No official server-hop UI was documented.
- I could not confirm whether crews have any gameplay perks beyond the shared tag and logo.

## 4. Co-op content: raids, sea events, bosses, Leviathan

### Takeaway
Co-op is mostly emergent group PvE: Leviathan needs a boat crew of 5 or more, plus sea events (Terror Shark, Ghost Ships, Sea Beasts, Shark Hunters, ship raids) and island events (Mirage, Kitsune, Prehistoric, Frozen Dimension). Update 29 (late Dec 2025) added a structured 1–4 player Dungeon Mode. Discord "hunt servers" with ping roles organize most of it.

### Cited Findings
- To summon the Leviathan in the Frozen Dimension you need a Sea Exploration Group of at least 5 players.
  - Recommended fruits: Yeti, Awakened Buddha, Awakened Magma (plus Mammoth and Blizzard).
  - Leviathan hunt groups are "often the target of bounty hunters". Groups wait in the Tiki Outpost Safe Zone.
  — [Fandom Leviathan (snippet)](https://blox-fruits.fandom.com/wiki/Leviathan)
- Discord LFG servers:
  - A Leviathan server uses an "@Leviathan Hunter" ping role.
  - Sea-event servers offer pings and voice channels for Terror Sharks, Ghost Ships, Sea Beasts and Shark Hunters.
  - Activities listed: ship raids, Mirage, Prehistoric and Kitsune islands, and Frozen Dimension.
  - One server promises a Leviathan hunt "at least once or twice a week".
  — [Sea Hunters Discord](https://discord.com/servers/sea-hunters-bloxfruits-1427303849864990733); [Raids/Sea Events Discord](https://discord.com/servers/blox-fruits-raids-sea-events-server-leviathan-955197330905243659); [Leviathan server](https://discord.com/servers/blox-fruits-leviathan-server-1348047119587737722)
- Dungeon Mode (Update 29, "Control Update"):
  - Released December 23, 2025; some sources say Christmas Day.
  - Wave-based PvE for 1–4 players (one source says 2–4).
  - Tiers: Normal (lvl 500+), Hard (1000+), Nightmare (1800+), Inferno (2400+). The wiki names Hard and Challenge, with Challenge giving up to 3 Trinkets.
  - Enemies scale to your level.
  - It drops Trinkets, an equippable damage/defense/energy/CDR gear slot.
  — [rowatcher Update 29](https://rowatcher.com/news/blox-fruits-update-29-how-the-control-rework-and-dungeons-changed-everything); [rblxguide Update 29.0](https://rblxguide.com/games/blox-fruits/updates/update-29-0); [Fandom Dungeons (snippet)](https://blox-fruits.fandom.com/wiki/Dungeons)
- Update 30 brought the Magnet fruit and a Sea 1 rework. Pocket Tactics lists Update 30 as current at one point, so the Update 29 details may be superseded. — [allthings.how Update 30](https://allthings.how/magnet-fruit-and-the-sea-1-rework-in-blox-fruits-update-30/); [Pocket Tactics updates](https://www.pockettactics.com/blox-fruits/update)

### Inferences
- Co-op and PvP overlap on purpose. Big group PvE at sea (Leviathan) happens in open PvP waters, so bounty hunters prey on hunt groups. Safe Zones act as staging areas. That tension is a big part of what makes sea events social.
- Before Dungeons, co-op structure lived outside the game, in Discord pings. Dungeon Mode is the first built-in matchmade co-op loop.

### Gaps
- The classic Raid system (raid chips, Sea 2 lab / Sea 3 Castle, awakening fruits, party size) was not confirmed in this session because the wiki was blocked. From memory (unverified): raids are 5 islands of waves with a time limit, bought with chips, done in groups, and they reward fragments for fruit awakening.
- I could not confirm Leviathan rewards (Leviathan Heart / Tiki Outpost bridge) from an accessible source.

## 5. Mobile vs PC: controls, platform split, performance, console

### Takeaway
The game ships on PC, mobile and console (Xbox/PlayStation controller mappings exist). Keybinds can't be remapped. Mobile uses on-screen buttons for Attack, Dash, Soru, Skills 1–5, Haki and Observation. Guides say mobile is fine for grinding but weaker in PvP aiming. The August 2026 gun aim assist was read as helping mobile and controller players. No Blox-Fruits-specific platform split was found; Roblox overall is about 80% mobile by DAU (2024).

### Cited Findings
- PC controls:
  - Z/X/C/V/F for skills 1–5, LMB for M1, Q to dash, R for Flash Step (Soru), Space twice for Geppo.
  - J for Armament Haki, E or K for Observation, 1–4 to equip fruit/sword/gun/style.
  - Shift lock is recommended for PvP.
  — [bloxredeem controls page](https://bloxredeem.pages.dev/wiki/blox-fruits/controls)
- Mobile:
  - Touch buttons: Jump, Attack, Dash, Soru, Skill 1–5, Haki, Obs, Interact, Menu, Chat. The layout may be customizable.
  - Auto-sprint is on by default, and the hotbar is used to equip.
  — [bloxredeem](https://bloxredeem.pages.dev/wiki/blox-fruits/controls)
- Controller (Xbox/PS): RT/R2 to attack, B/O to dash, skills on X/Y/B/LB/RB, Haki on the D-pad. The source has an internal inconsistency (RB is listed for both Soru and Skill 5). — [bloxredeem](https://bloxredeem.pages.dev/wiki/blox-fruits/controls)
- No custom keybinds in-game. — [bloxredeem](https://bloxredeem.pages.dev/wiki/blox-fruits/controls)
- Guides say:
  - PC with keyboard and mouse is "strongly recommended for PvP"; mobile has aiming limitations.
  - Blox Fruits is "mobile-accessible for open-world exploration, PC-dominated at endgame PvP".
  - Its lock-on is "praised for making mobile PvP genuinely viable".
  — [search summary: bloxredeem / rowatcher 2026](https://rowatcher.com/news/mobile-vs-desktop-on-roblox-who-s-playing-what-in-2026)
- Aim assist on all gun M1s (Aug 2026) is said to "help mobile and controller players most". Source: a store blog, unverified. — [u7buy](https://www.u7buy.com/blog/blox-fruits-update-32/); [Beebom (aim assist confirmed)](https://beebom.com/blox-fruits-balance-changes-and-patch-notes-for-summer-pvp-update/)
- Roblox platform-wide (2024): 80% of DAU on mobile, 17% PC, 3% console. A GameAnalytics view says 44% use both mobile and PC. — [PocketGamer.biz](https://www.pocketgamer.biz/80-of-roblox-users-are-on-mobile-contributing-46-of-robux-revenue); [rowatcher](https://rowatcher.com/news/mobile-vs-desktop-on-roblox-who-s-playing-what-in-2026)

### Inferences
- The likely player base is mobile-majority, but the PvP status ladder is PC-dominated. The design answer has been assist features (lock-on, aim assist) rather than separate matchmaking by input. This matters for our own mobile-first PvP design.
- Skills on five fixed buttons (Z–F) per equipped weapon, swapped by switching weapons, keep the touch layout to about 10 buttons.

### Gaps
- No Blox-Fruits-specific % of players per platform was found.
- No data on mobile performance settings (graphics quality, effect toggles) or on how Sea 3 / sea events perform on low-end phones.
- I could not confirm how lock-on works (whether it's a dedicated button).

## 6. Community: YouTubers, Discord, Trello, toxicity, exploits and bans, codes culture

### Takeaway
The developer is Gamer Robot Inc. Its official YouTube channel ("Gamer Robot") had about 5.47M subs (June 2025). Big creators such as Kelvingts (about 838K, Aug 2025) are part of the scene. The biggest Discord claiming to be official has about 3.38M members, and there's a long tail of trading, codes and LFG servers. Exploiting is a persistent problem; the most notable incident was the Jan 2023 server-wide hack that hit about 400k players. Code-hunting via Discord and YouTube is a strong habit.

### Cited Findings
- The "Gamer Robot" YouTube channel, described as the official Blox Fruits channel, had about 5.47M subscribers in a June 2025 snapshot. — [vidIQ](https://vidiq.com/youtube-stats/channel/UC_xlDCBWQPlihORIZLWtpbA)
- Kelvingts had about 838K subscribers (Aug 2025, Roblox-focused gaming and streams). "Kelvin Blox", a different channel, had about 234K (Aug 2026). — [vidIQ Kelvingts](https://vidiq.com/youtube-stats/channel/UC9lRfGMLA8tmoczC4jHaSNw); [socialcounts](https://socialcounts.org/youtube-live-subscriber-count/UC2-4lV5PaOsyy6aRxKe8Ssg)
- The Discord server "Blox Fruits" describing itself as the official community had about 3.38M members (two snapshots: 3,379,856 and 3,354,098). A wiki hub server had about 155.7k. Codes/giveaway servers range from about 178k to 200k. — [Discord listing 586704051148816385](https://discord.com/servers/blox-fruits-586704051148816385); [codes server](https://discord.com/servers/blox-fruits-codes-server-1181864432654090241); [values/codes server](https://discord.com/servers/blox-fruits-values-and-stock-alert-and-codes-494657697862647810)
- The official Discord is cited as the fastest source of new codes. — [alphr codes article (snippet)](https://www.alphr.com/best-blox-fruits-codes/)
- Balance Patch 001 added no new codes. — [u7buy](https://www.u7buy.com/blog/blox-fruits-update-32/)
- January 2023: a server-wide hack pushed pop-ups to over 400,000 players. A promoted Discord channel posted an image trying to "expose" the developers. No official statement from Lucky, g00by or other devs was reported. — [Pro Game Guides](https://progameguides.com/roblox/blox-fruits-players-are-left-shaken-up-after-a-server-wide-hack-overtook-the-experience/)
- Background on Roblox exploits: devs complain about weak platform anti-cheat support and infrequent ban waves, and false-termination exploits have hit innocent players. These are platform-level problems, not Blox Fruits specific. — [NME](https://www.nme.com/news/developers-criticise-demoralising-lack-of-anti-cheat-support-from-roblox-3282638); [Distractify](https://www.distractify.com/p/why-is-roblox-doing-a-ban-wave); [DevForum thread](https://devforum.roblox.com/t/preventing-account-farming-and-exploits/3360580)
- Exploit-adjacent PvP fixes: Tab Boost movement and Flash Step instant combo (Aug 2026). The bounty system treats some M1-heavy kill patterns as "suspicious" and gives no reward for them. — [Beebom](https://beebom.com/blox-fruits-balance-changes-and-patch-notes-for-summer-pvp-update/); [simplegameguide](https://simplegameguide.co.uk/blox-fruits-bounty-honor-system-faqs)

### Inferences
- Out-of-game layers (Discord values, MM services, LFG pings, codes, private-server link lists) carry much of the social structure. The in-game social tools (crews, trade seats) are thin.
- Toxicity talk centers on certain fruits (Portal), ganking hunt groups, and "toxic" one-shot combos, rather than on chat.

### Gaps
- Laughablez: no source found in this session (the name didn't appear in results), so no subscriber or content details.
- The official Trello (rules, ban appeals, roadmap): not found or verified.
- Official ban-wave statistics for Blox Fruits: none found.
- Reddit r/bloxfruits size and sentiment: not retrieved.
- Current (late 2026) subscriber counts: the snapshots above date from June 2025 to Aug 2026 and may be out of date.
