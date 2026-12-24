# STATE.md: what the game actually does (as of 2026-11-04)

Snapshot of the CODE, not of old prompts. Numbers come from the .tres resources and script defaults. If something here disagrees with CLAUDE.md or a prompt, this file (checked against the code) wins. Update it after every task (see CLAUDE.md).

Godot 4.3, GDScript, GL Compatibility renderer, portrait 1080 wide (height varies), one-thumb controls.

---

## 1. Core rules

### Board and table
- Board rect 900 x 1000 at (90, 360); deck strip 900 x 300 directly below (y 1360-1660). The "table" is both. Any figure (either team, on deck or not) whose **centre** leaves the table is knocked off (fades over 0.4 s).
- Collision layers: 1 on-deck, 2 flicked, 3 enemy, 4 arena (walls/pins; everything collides with it). Player flicks pass through the player's own on-deck figures; enemies hit them. Flicked player figures: layer 2, mask 2+3. Enemies: layer 3, mask 1+2+3. Continuous collision detection is CAST_SHAPE.
- No gravity. Slowing is linear damping only: base `figure_damping` 1.5 x the figure's damping multiplier x equipment/relic multipliers.

### Flick controls
- Tap one of your figures to select it (yellow ring), then press and drag ANYWHERE: the flick goes opposite the drag, in any direction. Pressing directly on a figure selects and aims in one motion.
- Drag shorter than 40 px counts as a tap (tap on empty board = placement/shot for Pinhead, Engineer, Alchemist, Blastoid). Full power at a drag of 30% of the viewport width (324 px).
- Impulse = 2400 x (drag / full-drag) x the figure's flick power x modifiers; launch speed = impulse / mass. Modifiers: Super Flick x3 (consumed by the next flick), Opening Act x2 (first flick of a combat), Underdog x1.5, Last One Standing x2, Crazy Man aura x1.5, Jet Pack bonus flick x0.5, enemy-side relics for enemies.
- The aim line is drawn from the selected figure (Aim Assist adds the first bounce).

### Cycle rules
- A flicked figure is greyed out and cannot be flicked again until every other figure has been flicked ("cycle"); then ALL remaining figures become flickable again where they stand. There is no reload step (`Main.reload_enabled`, off, would bring back tap-to-reload).
- Placements (Pinhead pin, Alchemist zone, Engineer turret): at most one per figure per turn. Pinhead and Engineer can place AND flick; Alchemist placing uses up its action (place OR flick). Blastoid: a drag (flick) OR a tap (shot), not both.
- Extra flicks (one shared system: `Main._offer_bonus_flick`, which re-enables `flickable`; label "Bonus flick! <Figure> can flick again (drag, or Skip to end turn)" plus a Skip button; tested by `tools/bonus_flick_test.gd`): Speedo 2/turn (3 with Triple Dash), Jet Pack one half-power flick per combat, Bloodluster a bonus flick after a flick that knocked something off (unlimited chain, each with +35% damping stack), Extra Turn power.

### Turn structure
1. Player flicks ONE figure (powers can be used any time on the player's turn without ending it).
2. Everything settles (see below).
3. Enemy side takes N flicks (N = max(encounter value, DifficultyConfig value 1); bosses use their own value). Each flick: the AI scores the best shot of every candidate enemy and takes the single best (real attacks > repositioning > passing). With `no_repeat_enemy` (on) the enemy that flicked last is not a candidate unless it is alone. Between flicks the board settles. Creepers (The Wall) all creep together after the enemy turn.
4. Back to the player. Start-of-turn: round effects tick, placements unlock, and if no figure is flickable the squad re-arms.

### Settle logic
- A figure is "slow" under 15 px/s; after 5 slow frames in a row it "rests" (velocity zeroed). Continuous-push abilities skip slow figures. The turn waits until everything rests and no projectile is flying (0.3 s settle delay). After 6 s everything is force-stopped; after 5 s an orange debug readout shows what is still moving. A 90 s watchdog hands control back if a turn ever hangs.

### Win / loss
- Win: every enemy is off the table. Mad Creator: the Creator off the table wins AT ONCE (`Main._knock_off_fallen_figures` ends the fight the moment he falls, mid-flick, summons vanish). Slime/Skull-o-tron: all pieces/balls off. Bomb Duo and Nunchucks (act 1 elites): both bodies off. The Expandler: his body off the table (through a broken glass panel or the open bottom). Fat Man: burst the stomach (7 hits) OR knock both hands off the table to start phase 2, then Lil' Slugger off the table.
- Loss: all player figures off, or (The Wall) any wall piece's front edge reaches the deck line.
- On a combat win: money = $1 per own figure still on the table that "pays income" (Splitter minis do not) + each figure's `income_bonus` (Cha-ching 2, 3 upgraded) + Coin Purse +$1 + Lucky Coin +$2 + Rich Boys +$1 per figure + node bonus (elite +$2, boss +$5).

---

## 2. Run structure

### Acts and map
- 3 acts. Each act has its own map from seed `hash([run_seed, act])`: 6 columns x 4 lanes (a lane may be missing in a column, 50% chance, at most one) plus a boss node. Verified over 500 generated maps: 20-25 nodes per map (avg 22.5).
- Each node links to 2-3 nodes of the next column; the last column links to the boss. Column 0 is all Combat.
- Column 2 (the 3rd row) is the **chest row**: every node there is a Treasure node, so every path passes exactly one chest (3-4 chests exist per map).
- Shops: 1-3 per act (weights 1:2:1, avg 2.0), at most one per row, never in the chest row. Events: 1-3 per act (avg 2.0), same rules, placed on plain combat nodes. NOTE: the config says "from column 2", but column 2 is the chest row, so in practice the first shop/event can appear in column 3 (the 4th row).
- Elites: at least one per act (avg 1.55, max seen 5), only from column 3, chosen at 25% per eligible node, always avoidable.
- EASY START: the first two regular combats of act 1 are always on an Easy arena (`RunConfig.easy_start_combats` 2). Combat 1 is plain Grunts (4, or 5 at Ascension 10). Combat 2 is drawn from `RunConfig.easy_encounters` (Bent Lane, Glass Cannons, Rookies = 3 Grunts + Rally); if its fixed arena is not Easy (Glass Cannons' Pinball) it is moved to a random Easy arena for that fight. From combat 3 on: the normal act 1 encounter pool (never repeating until all are used) and the arena odds below. At Ascension 12 the first two combats roll Easy or Medium arenas (60/40) instead.
- Node flow: Combat/Elite/Boss -> combat scene -> reward screens -> map. Shop -> shop scene. Treasure -> reward scene. Event -> event scene. Run ends on loss or after the last boss (Ascension 11: after the second act 3 boss).

### Combat lineups
- Regular combat: hand-made encounter (section 6) topped up with Grunts or trimmed to the combat's enemy count: **4 at Ascension 0-2** (every act), 4/5/6 by act from Ascension 3, +1 at Ascension 10. Trimming removes entries from the END of the lineup (Fireworks, Fortress and Demolition Crew have 5 figures, so they lose their last entry below Ascension 3).
- Elite: random named elite available in the act (section 6). Boss: that act's boss (section 7). Boss fights always use Open Field.

### Rewards per node (all chances in `reward_config.tres`)
| Node | Rewards |
|---|---|
| Regular combat | Money (above). Figure draft: pick 1 of 3 figures in every act, rarity rolled per slot by act: act 1 75/24/1, act 2 60/32/8, act 3 50/38/12 (Common/Uncommon/Rare %; the shop's figure rolls use the same weights). If you pick a figure you already own you choose Recruit (add it as usual, pick which figure it replaces) or Upgrade (an Upgrade step on your existing copy instead; disabled if that copy has no tiers left; with several copies you pick which). Offered figures you own show an "Owned" badge. Bonus items after the draft: 0 / 1 / 2 by act, each a random power or equipment item (never an Upgrade). Power and equipment drops use hidden per-run chances (see Drop chances below). Every step has a skip. |
| Elite | Money +$2. 1 guaranteed random relic (act 3: pick 1 of 3 relics). Figure draft as above (3 choices) but rarity 60/35/5 in every act. Bonus items as above. 1 Upgrade step (pick a figure, then the next tier of one of its paths). Power / equipment drops use the same hidden counters with +15% added to the roll; finish drop 20% fixed. |
| Boss | Money +$5. Pick 1 of 3 relics (Boss and Rare relics first, then others). One finish (for a figure you choose) AND 1 Upgrade step. Pick 1 of 3 figures (Rare only, ones you do not own; falls back down in rarity). One guaranteed power (50%) or equipment (50%). |
| Treasure chest | A relic (rarity weights 65/30/5 Common/Uncommon/Rare; never Boss). The act 1 chest always gives a Rare relic. Equipment only if every relic is held. |
| Fight made harder by a lost minigame | +$5 and one extra item step (power/equipment/finish) before the normal rewards. |
- Trophy Case relic: +1 figure choice. Ascension 8 (Fewer Offers): figure choices capped at 2 (also the boss pick) and all chance drops x0.5.
- DROP CHANCES (like Slay the Spire's potion chance; `RewardConfig.drop_*`, `RunManager._roll_counter_drop`): power and equipment each have their own hidden per-run chance (`power_drop_chance`, `equipment_drop_chance`, start 25%). After a regular combat or elite WITHOUT that drop its chance rises by 10%; when it drops it falls by 10%; clamped 5%-75%. Elites roll `chance + elite_drop_bonus` (15%) against the same counters (the bonus is not stored). Fewer Offers still halves the roll. Saved with the run, never shown to the player; each roll is logged as `[drops] ...`. Finishes keep their fixed chance.
- Power slots: 3 (2 with Light Pockets). A power drop with full slots lets you replace a held power or discard the new one.

### Shop (fresh stock each visit, from `shop_config.tres`)
| Offer | Count | Price |
|---|---|---|
| Figures (rarity rolled by act like a draft) | 3 | Common $3, Uncommon $5, Rare $8 (replaces a figure you pick) |
| Swap a figure for a random new draftable one | 1 | $3 |
| Relic (never Boss) | 1 | Common $10, Uncommon $12, Rare $14 |
| Power (needs a free slot) | 1 | $4 |
| Equipment | 1 | $5 |
| The Upgrade: pick any figure with a tier left, then a box of its tree (next tier on its path; greyed out when none can): $20 flat (before Ascension markups and Discount upgrades) | 1 | flat |
| Finish (you pick the figure) | 1 | $7 |
Ascension 5 (Leaner Economy): every price x1.5, rounded up.

### Economy
- Start $0. Income: see "On a combat win". Spending: shop, Trader. Cha-ching also pays $1 per enemy knocked off while it is on the table. Piggy Bank scales with held money.

---

## 3. Figures
Stats come from the .tres files: mass, radius (px), flick power (multiplier on 2400), damping multiplier, bounce, knockback-taken multiplier (data value; abilities add more, listed below). Every figure works on either side (white ring = player, red = enemy). "Explosive" = registry tag: Bombo's Shrapnel sets it off. "Economy" = enemies never get it.

### Draftable figures
| Rarity | Figure | Mass | Radius | Flick power | Damping x | Bounce | KB taken x | Upgrade paths | Tags |
|---|---|---|---|---|---|---|---|---|---|
| Common | Aggro-bom | 1 | 56 | 1 | 1 | 0.7 | 1 | Fuse / Rage | explosive |
| Common | Blastoid | 1 | 56 | 1 | 1 | 0.7 | 1 | Artillery / Nuke | explosive |
| Common | Cha-ching | 1 | 55 | 1 | 1 | 0.7 | 1 | Savings / Bounty | economy |
| Common | Crazy Man | 1 | 55 | 1 | 1 | 1 | 1 | Frenzy / Hype | - |
| Uncommon | Land Miner | 1 | 55 | 1 | 1 | 0.7 | 1 | Multi-Mine / Smart Bombs | - |
| Uncommon | Wikka Wat | 1 | 58 | 1.1 | 1 | 0.7 | 1 | Scratch / Seek | - |
| Uncommon | Scaler | 1 | 60 | 0.5 | 0.7 | 1 | 1 | Snowball / Team Player | - |
| Common | Assassin | 1 | 60 | 1 | 0.7 | 1 | 1 | Bleed / Hunter | - |
| Common | Homing Homer | 1 | 60 | 1 | 0.7 | 1 | 1 | Guided / Douse Hunter | - |
| Uncommon | Slippery Ball | 1 | 60 | 1 | 0.7 | 1 | 1 | Slick / Heavy | - |
| Uncommon | Upgradler | 1 | 60 | 1 | 0.7 | 1 | 1 | Upgrades (one path) | - |
| Common | Greedy Gus | 0.7 | 60 | 1 | 0.7 | 1 | 1 | Greed (endless) | - |
| Rare (secret) | Tian Tian | 1 | 60 | 1 | 0.7 | 1 | 1 | Spirits (one path) | - |
| Common | Glue Guy | 1 | 55 | 1 | 1 | 0.5 | 1 | Sticky / Tar | - |
| Uncommon | Spitter | 1 | 55 | 1 | 1 | 0.7 | 1 | Firehose / Sprinkler | - |
| Common | Juicer | 1 | 60 | 1 | 1 | 0.7 | 1 | Slick / Squeeze | - |
| Common | Magnet | 1.2 | 60 | 1 | 1 | 0.7 | 1 | Field / Collapse | - |
| Common | Rally | 1 | 55 | 1 | 1 | 0.7 | 1 | Charge / Formation | - A Rally nudge counts as a flick for every flick-keyed ability (not for the flick cycle); Speedo counters, Jet Pack, Spitter's spray window, Trangle's spin and a nudged Rally ignore it. |
| Common | Shieldon Ooper | 1.1 | 62 | 1 | 1 | 0.6 | 1 | Bulwark / Decoy | - |
| Common | Splitter | 1.4 | 60 | 1 | 1 | 0.7 | 1 | Brood / Lil Warrior | - |
| Uncommon | Alchemist | 0.9 | 58 | 1 | 1 | 0.7 | 1 | Potency / Brew | - |
| Rare | Bummer | 1 | 60 | 1 | 1 | 0.7 | 1 | Gloom / Downer | - |
| Uncommon | Absorber | 2 | 66 | 1.6 | 1.1 | 0.5 | 1 | Shrink Wave / Drain | - |
| Common | Cluster | 2.2 (3 x 0.73) | ~97 round the three (circles of 45) | 1 | 1 | 0.7 | 1 | Swarm / Rebound | - |
| Uncommon | Duwall | 2.5 | 70 | 1.5 | 1 | 0.5 | 0.5 | Shell / Ram | - |
| Common | Energizer | 0.9 | 56 | 1 | 1 | 0.7 | 1 | Charge / Shock | - |
| Uncommon | Ghost | 1 | 55 | 1 | 1 | 0.7 | 1 | Haunt / Phase | - |
| Uncommon | Piggy Bank | 1.3 | 62 | 1 | 1 | 0.7 | 1 | Hoard / Spender | economy |
| Uncommon | Pinhead | 1 | 60 | 1 | 1 | 0.7 | 1 | Pin Count / Bumper Pins | - |
| Uncommon | Powerhouse | 1 | 60 | 2 | 1 | 0.7 | 1 | Might / Grit | - |
| Common | Pusher | 1 | 60 | 0.8 | 1.3 | 0.7 | 1 | Drive / Shove | - |
| Uncommon | Sneaky Bomber | 0.9 | 55 | 1 | 1 | 0.7 | 1 | Fuse / Stealth | explosive |
| Uncommon | Speedo | 0.6 | 45 | 0.525 | 1 | 0.7 | 1 | Dash / Zip | - |
| Rare | Bloodluster | 1 | 58 | 1 | 1.667 | 0.7 | 1 | Frenzy / Predator | - |
| Rare | Bombo | 1 | 55 | 1 | 1 | 0.7 | 1 | Boom / Shrapnel | explosive |
| Rare | Bumper | 1.1 | 70 | 0.7 | 1.6 | 1 | 0.75 | Spring / Bulk | - |
| Rare | Eater | 0.9 | 54 | 1 | 1 | 0.6 | 1 | Appetite / Digest | - |
| Rare | Engineer | 1 | 60 | 1 | 1 | 0.7 | 1 | Turret / Tech | - |

Explosion rule: explosions set off by the player's side never push player figures; enemy explosions push everyone (their own side too; there is no team immunity any more). Notes: "Explosive": Bombo, Sneaky Bomber, Blastoid, Aggro-bom (Bombo's Shrapnel sets them off). "Economy": Cha-ching, Piggy Bank. Grunt is the starter-only figure (4 in the starting deck).

### Abilities as implemented
| Figure | Ability |
|---|---|
| Rally | When flicked, sends every other teammate (board and deck) at 440 px/s toward that teammate's own nearest opposing figure (forward if none is left). Rallying Cry: also makes those teammates flickable again. |
| Splitter | First impact (>=150 px/s) after a flick splits it into 2 Minis (radius 45, mass 0.78, flick power x0.7, 25% less knockback dealt, no income) that burst out at 260 px/s, +-55 deg, keeping 20% of its speed. Minis are fresh unflicked figures. Triple Split: 3 minis. |
| Cha-ching | Economy only (see Win rules); +$1 per enemy knocked off while it is on the table. |
| Aggro-bom | Counts collisions (pair cooldown 0.2 s); on the 4th it explodes (radius 320, force 1500) and survives; count persists across turns. Hair Trigger: 3. Pips drawn above it. |
| Blastoid | Drag = normal flick. Quick tap on the board = fires a projectile (1200 px/s, no range limit) that explodes (radius 170, force 1200) on a figure, wall or pin, or at the tapped point; Blastoid stays put. Either uses its action. When a set-off (Bombo's Shrapnel upgrade) detonates it, it fires a rocket at the nearest opposing figure on the table instead of exploding where it stands (it stays put and keeps its action). Artillery path: Chain Rockets (a rocket explosion calls `detonate_allies`; rockets from a set-off never chain, so no loop), Big Rockets (+50% radius), Rapid Fire (`rapid_fire`: after a rocket SHOT a "shot" window opens, like Cluster's toss window: tap for one more rocket or Skip). `rockets_per_shot` / `ring_rockets` stay as exports but no upgrade sets them. |
| Crazy Man | Bounce 1; after each bump speed x1.3 (cap 3000). Aura radius 300: teammates flick x1.5 and take knockback /1.5. |
| Land Miner | Average stats. Whenever it MOVES faster than 60 px/s (its own flick, a hit, a shove, Rally's nudge, an explosion; either side's turn) it adds the distance to a counter and drops a landmine every 400 px of total travel (the first after 400 px; the counter keeps running between movements; a full-power flick travels about 1590 px = 4 mines). Max 12 live mines per Land Miner (oldest removed first); no mine outside the table or within 40 px of another mine. A mine is a small team-colored marker (ring = player white / enemy red, faint trigger circle) that blocks and collides with nothing and stays for the combat. An OPPOSING figure whose center comes within 70 px sets it off: blast radius 180, force 1800 (x1.3 explosion multiplier; between Bombo 200 / 900 and Sneaky Bomber), then it is gone. Mine blasts follow the friendly-explosion rule (player mines never push player figures; enemy mines push everyone, their own side included), count for Blast Cap and Glow-in-the-dark, and explosions never set mines off. AI: paths through player mines cost 120 per mine, shoving a player figure across its own mines earns 110, a Land Miner's moves earn 30 per player flick lane near each mine they would drop (and it considers 1-3 spacings long mine-laying flicks when it has nothing better). |
| Wikka Wat | Radius 58, mass 1, flick power x1.1. While it is MOVING on its own side's turn (its own flick, or bumped by a teammate) and faster than 120 px/s, a TAP anywhere on the screen (during the settle after your flick) reverses its momentum at 1.5x the speed (`reverse_speed_multiplier`), opposite direction, a "Wikka!" popup and a small pink double-arrow effect. It is not a flick. One charge per turn; charges refill at every turn change (unused ones do not carry over). A pip above it per charge shows what is left (filled = ready). Scratch tier 3 (Counter Wikka) adds one reverse per OTHER side's turn (a separate charge, usable while it moves after being hit; the tap works during the enemy turn). The enemy AI reverses when the new path is worth 60+ more than the current one (after missing, or back into a cluster), and uses Seek's redirect toward any opponent in reach. |
| Glue Guy | A collision glues it to that figure (rigid joint) until that figure falls or an explosion hits. Sticky path: Sticky Grip / Sticky Mess make figures stuck to the cluster sticky too (a chain: a sticky figure glues to the next free figure it hits, which becomes sticky); the whole cluster, not counting Glue Guy, holds at most 3 / 5, then nothing else sticks. A figure is sticky only while part of Glue Guy's cluster (green pulsing ring); a cut link stops it. Base and Tar do not chain (1 figure). |
| Juicer | Drops trail pieces (every 80 px while faster than 150 px/s, radius 55, max 30, fade after 3 rounds) pushing MOVING OPPOSING figures the way Juicer was moving when it laid each piece (150 px/s^2, cap 1800). Hitting an opposing figure (>=150 px/s) adds 6 pieces in a ring (75 px) pushing outward. Any opposing figure touching a piece (moving or not) is lightly Doused: +20% knockback taken for 2 rounds, refreshed on contact, not stacking; an Alchemist's +50% Douse wins if the figure has both (lighter green tint for the juice). |
| Magnet | While on the board bends the path of moving OPPOSING figures within 500 px (none inside 150 px; up to 1600 px/s^2 at the edge). Implodes when knocked off (radius 300, strength 1800, 0.4 s; 440 / 2700 if wearing Short Fuse). Big Magnet: radius 700, 2300. |
| Shieldon Ooper | When it stops after its own flick it props up a 190 x 26 wall 10 px in front of it facing the nearest opponent. One wall per Shieldon; it vanishes if Shieldon moves >6 px or is flicked/knocked off. Wall Chain walls the nearest teammate (on the board OR still on the deck). The wall is BREAKABLE (`wall_health` 18000: damage like Duwall's shell, (1 + restitution) x mass x closing speed of OPPOSING figures plus the other side's explosion pushes x3; a full-power Grunt flick deals about 3800, so it breaks on the 5th; cracks at 1/3 and 2/3, "Wall broken!" popup and fade); a broken wall stays gone until Shieldon's next own flick sets up a new one. Starter Walls and Safety Net walls stay unbreakable. Decoy path: against the enemy AI only (enemies never roll it). |
| Alchemist | Tap empty board: debuff zone radius 150 (placing uses its action). Opposing figures inside take x1.5 knockback. Touching/passing through Douses an opposing figure for 2 rounds (keeps the x1.5). One zone per Alchemist. |
| Bummer | Aura radius 180: an opposing figure whose body touches it loses control when its side tries to flick it: it auto-flicks with an AI "takeover" shot aimed to hurt itself/its friends (0.9 s delay). A taken-over figure never aims at or hits the Bummer (with no useful shot it flicks itself off the nearest edge). Boss bodies never aim themselves off the table: a taken-over boss body flicks at 25% of normal power (`takeover_boss_power_cap`) and only with shots whose predicted stopping point is at least 1.5 x its radius + 150 px from every table edge; if none is safe it passes and the flick is wasted. |
| Duwall | Radius 70, mass 2.5, flick x1.5, takes half knockback. A shell absorbs impact damage (4000 = about 1.5 big hits); at the threshold it bursts and becomes a Grunt for the combat. Explosions (enemy blasts, mines, rockets) crack the shell: damage = the push impulse x 1.0 (`explosion_damage_scale`); player-side blasts never push or crack a player Duwall. Bomb Shelter: no explosion push, half explosion shell damage. |
| Scaler | Starts at 0.5x flick power and grows for good: every figure his flick knocks off on his side's turn (direct and chain) is a kill and multiplies his flick power by 1.05, no cap. Growth is per figure and saved with the run. |
| Assassin | Stabs the first opposing figure he touches on his side's turn: it loses 10% mass and size at the start of each of its turns for 3 turns and bleeds; too small = bleeds out (his kill). Not elites or bosses. |
| Homing Homer | After the flick he steers toward the nearest opposing figure while he moves (turning force, speed kept), around walls, pins, bunkers and glass in his way. |
| Slippery Ball | Starts with 2 Slippery stacks (Slippery Jim's coat). Paths: Slick (Dousing Armor, More Slippery = 4 stacks, Sharing the Slip) and Heavy (Armor Slam +25% mass and flick power, Heavy Slip half knockback, Bouncy +50% dealt, all while he has stacks). |
| Upgradler | Grunt stats. Every 10 ally deaths (whole run, saved) one random squad figure with an open upgrade slot earns a permanent upgrade of your choice, taken after the combat. One path: XP Gamble, Soul Harvest (every 15 kills your team makes), Coup de Grace (his final kill of a combat). |
| Greedy Gus | Starts weak (mass, flick power and knockback dealt x0.7 of a Grunt). One endless upgrade, Greed: each level multiplies them by 1.25 (compounding, size unchanged). |
| Tian Tian | Grunt stats. His first hit on an opposing figure in a flick makes him vanish and smash back into it from off screen through walls and pins (Powerhouse force). One path: Spirit of the Deer, Tiger Spirit, Light God. Works for either side. |
| Energizer | EVERY allied figure it hits during its flick becomes flickable again (enemy: removed from the cycle). |
| Ghost | During its own side's turn it wraps to the opposite edge whenever it leaves the table, keeping velocity (no limit). On the other side's turn it falls normally. Full Haunt: also wraps once on an opponent's turn (once per combat, not reset). |
| Piggy Bank | Mass and size scale with money: 1x at $0, 2x at $20, 3.5x at $50, soft cap 4x; also deals proportionally more knockback. |
| Pinhead | Tap empty board: place ONE temporary pin (radius 28, kicks figures x1.3) and still flick. Pin lasts until its side's cycle resets; tap it again elsewhere to move, on it to remove (before the once-per-turn lock). |
| Powerhouse | Flick x2; takes x2 knockback from enemy figures. Mega Power: x2.5. |
| Pusher | Flick x0.8, damping x1.3 (short range). During its own flick it hits as if 1.75x heavier, never rebounds, and keeps pushing (2600 px/s^2) for up to 1 s (2 s with Long Haul) while touching its target. |
| Sneaky Bomber | If its flick touches no figure it explodes where it stops (radius 270, force 2200, pushes everyone). The blast belongs to the turn it stopped in: `Main._wait_until_settled` looks one more frame after everything rests (a figure's `on_stopped` runs deferred, after that frame's `physics_frame`, and used to fire as the enemy turn began, with `turret_side` already ENEMY), so the turn only passes after the blast and what it moves have settled and an enemy Ghost it pushes off falls. Test `tools/sneaky_timing_test.gd`. Long Fuse: radius grows with distance (45 per 100 px). Ambush: its blast fires as the opponent's turn ends and counts as ITS side's turn (`Main.turret_side` is set to its team first), so an enemy Ghost it pushes off falls instead of wrapping. |
| Speedo | Mass 0.6, flick x0.525; two flicks per turn (offered after the first settles; tap to skip). ENEMY Speedos always take every extra flick (`EnemyAI.choose_aggressive_flick`: the best attack whatever its score, else a reposition; only a shot with more than `multi_flick_max_self_risk` 0.6 chance of knocking Speedo itself off is skipped), and a multi-flick enemy gets `multi_flick_pick_bonus` 60 when the enemy side ranks who flicks. Dash path: Building Speed, Flick Fury (+10% knockback dealt per flick taken this combat, up to 10), Triple Dash (three flicks). Zip path ends in Hard Hitter (+25% knockback dealt). |
| Bloodluster | Damping x1.667 (flicks about 60% as far). A flick that knocks an opposing figure off earns a bonus flick from where it stopped, chaining while each flick kills; each bonus MULTIPLIES its damping by x2.5 (compounding, `damping_multiplier_per_kill`: after 2 kills x6.25) until the round ticks or it becomes flickable again (red pips + tint). |
| Bombo | Explodes (radius 200, force 900) on its first hit after each flick and survives. Boom Boom: every hit. |
| Bumper | Bounce 1, damping x1.6, flick x0.7, takes x0.75 knockback. Anything that bounces off it leaves 1.18x faster (not a pushing Pusher). |
| Cluster | Starts as 3 clustlings in ONE rigid body: one circle collision shape of radius 45 per clustling (a tight triangle for 3, a diamond for 4), each drawn as its own small figure, mass 0.73 each (rotation locked). Tap the board instead of flicking: tosses the clustling nearest that direction at 950 px/s (its circle leaves the body, which re-centres); it becomes its own flickable figure (Clustling: radius 45, mass 0.75, flick x0.7, pays no income) and the cluster shrinks and loses mass. Tosses replace flicking, but you can toss as many times per turn as you like (after each toss settles a toss window opens: tap the board for another, or Skip; "Done tossing"); cannot toss the last one. (Toss and Flick keeps the action instead: toss before AND/OR after the flick, in either order; after the flick a "Done tossing" window stays open for more tosses, like the Spitter's spray.) Enemy Clusters still toss once. A loose clustling that touches its own cluster (after 0.4 s) rejoins it in the nearest free spot (the cluster grows back; a full cluster takes none). Big Bunch: starts with 4. |
| Spitter | Select it, then press and hold ~0.25 s without moving (more than 40 px of movement is a normal flick drag) to spray toward the finger; the stream follows it; release stops it. Spraying does not use its action: spray first, then flick (or skip, or spray again, or pick another figure); after its flick settles a spray window opens (hold to spray, "Done spraying" ends the turn), sharing the same water. Enemy Spitters still spray before their flick only. 20 drops/s, 800 px/s, range 450, each drop pushes 20 impulse (a 3 s spray slides a resting mass-1 figure about 280 px; it nudges and redirects, no more). 4 s of water per combat, shrinking size and mass in proportion down to 50% at empty; a blue arc shows the water. Big Gulp: radius 68, mass 1.6, 6 s of water. |
| Absorber | The first opposing figure it touches during its own flick (its side's turn) shrinks to half radius and mass for the combat (`shrink_factor` 0.5; 1 per turn; a figure can be shrunk once, by anything; bosses, boss pieces and unique elites are immune). A purple ring and a "Shrunk!" popup show it. Enemy Absorbers do the same to player figures. |
| Eater | Eats any figure of either team it touches with a smaller radius (not uneatable bosses/pieces): victim counts as knocked off; Eater grows (60% of victim's area, 70% of its mass; caps radius 110, mass 4). |
| Engineer | Tap empty board: place ONE turret (radius 30, mass 0.35, not a Figure). It fires a 260-impulse pellet every 1.5 s at the nearest opposing board figure within 520 px, on BOTH sides' turns, only while figures are moving. |

### Enemy-only and boss figures (not draftable)
| Figure | Mass | Radius | Flick power | Damping x | Bounce | KB taken x | Accuracy | Tags |
|---|---|---|---|---|---|---|---|---|
| Grunt | 1 | 60 | 1 | 1 | 0.7 | 1 | 0.8 | - |
| Bomb Duo (display only) | - | - | - | - | - | - | - | its bodies are the stock Aggro-bom and Land Miner, resized by the encounter's boosts |
| Nunchuck (NC, enemy-only) | 1.2 | 60 | 0.8 | 1.5 | 6.0 (very high: a jolt stops almost dead) | 1 | 1 | tied to its partner by a stretchy rope (see Elites, Nunchucks) |
| The Expandler (boss, EX) | 3.2 | 85 | 1.9 | 0.5 | 1.0 | 0.6 | 0.85 | Bummer aura (start 220 px) + knockback dealt, both x1.1 after every enemy turn (cap x100); boss body, uneatable |
| Lil' Slugger (Fat Man phase 2) | 0.9 data; 3.42 in play (1.14 with the doubled bat: `SluggerAbility.bat_mass_multiplier` 2.0 scales the bat's area share of the mass, then x `body_mass_multiplier` 3.0) | 45 | 3.3 (raised with the mass so it travels as far as before) | 0.6 | 1.0 | 1.0 | 0.8 | one bat on a short arm (arm 40 px, bat 85 x 30); a flick spins it (13 rad/s, alternating direction, angular damp 1.6, zero at rest); the bat never breaks; on ITS OWN side's turn it takes no knockback from figures or explosions (`immune_on_own_turn`: it plows through; walls still bounce it; the AI's `_predict_collision` already sees this through `get_knockback_multiplier`); on the player's turn it takes knockback normally and swings the bat once at each player figure flicked toward it that comes within bat range + `swing_margin` 70 (`defensive_swing`: the bat is turned to start 0.9 rad before the figure's bearing and spun at `swing_spin` 18 for `swing_seconds` 0.45; it does not use its flick; the figure is forgotten once it stops, so the next flick can be swung at); boss body, uneatable |
| Fat Man (display only) | - | - | - | - | - | - | - | stomach + two killable hands |
| Fat Man's Hand (x2) | 15 | 62 | - (never flicks) | 0.5 | 1.0 | 0.6 | - | heavy enemy figure, boss body, uneatable, swap-immune; hand data `fat_hand.tres` |
| Mad Creator | 2.5 | 70 (Duwall-sized) | 1 | 1 | 0.9 | 1 | 0.8 | uneatable, boss body |
| Medium Slime | 2.4 | 70 | 1.3 | 1 | 0.6 | 1.1 | 0.75 | uneatable |
| Mini | 0.78 | 45 | 0.7 | 1 | 0.7 | 1 | 0.8 | no income |
| Skull Ball | 0.7 | 38 | 1 | 1 | 0.7 | 1 | 0.8 | uneatable |
| Slippery Jim | 1.8 | 75 | 1.3 | 1 | 0.6 | 1 | 0.9 | uneatable, boss body |
| Skull-o-tron | 14 | 95 | 4 | 1.2 | 0.5 | 1 | 0.7 | uneatable, boss body |
| Slime | 5 | 100 | 2 | 1 | 0.6 | 1 | 0.7 | uneatable, boss body |
| Small Slime | 0.9 | 45 | 1 | 1 | 0.6 | 1.25 | 0.8 | uneatable |
| Sniper | 0.4 | 40 | 1.5 | 1 | 0.7 | 1 | 0.98 | uneatable |
| Swarmling | 0.35 | 30 | 0.6 | 1 | 0.7 | 1.2 | 0.6 | - |
| Trangle | 8 | 120 | 2.8 | 1 | 0.5 | 1 | 0.75 | uneatable, boss body |
| Wall Piece | 6 | 88 | 1 | 1.5 | 0.6 | 1 | 0.8 | uneatable, boss body |

### Upgrade trees
Every draftable figure (not the Grunt) has an `UpgradeTree` (`resources/upgrades/<figure>/tree.tres`, listed in `RunConfig.upgrade_trees`): two paths of three tiers (`a1`..`a3`, `b1`..`b3`; each tier is an `UpgradeData` with a name, a description, stat overrides / multipliers and an optional effect script). Rules: tiers are taken in order; the figure's FIRST upgrade picks its path and locks the other (at most 3 upgrades per figure; with the Crossroads relic both paths stay open, up to 6); upgrades belong to the figure and are lost if it is replaced; finishes are a separate slot. Tier effects are cumulative (tier 2 on top of tier 1...; multipliers compound). The Upgrade reward step shows both paths until the first pick, then only the chosen path (owned / available / locked boxes, tap for the description). Sources: elites 1 Upgrade step, bosses 1 Upgrade step (plus 1 finish), the shop's one Upgrade ($20), duplicate figures (Recruit / Upgrade); regular combats never give one, the Trader's high trade grants one for the new figure. Enemies: from Ascension 5 (Upgraded Enemies) they roll tier 1 on one path, elites and bosses' figures up to tier 2; Mirror Match copies your tiers exactly. Upgrade pips (one per tier owned) show on figures and on the deck strip; the Inventory figure details and the Compendium figure page show the tree. Saved runs migrate the old single upgrades to tiers (Hair Trigger = Fuse 1, Twin Rockets = Artillery 2, Boom Boom = Boom 2, Bomb Shelter = Shell 2, Full Haunt = Haunt 3, Rallying Cry = Charge 3, Long Fuse = Fuse 2, ... lower tiers of the path are filled in).

| Figure | Path | Tier | Name | Effect |
|---|---|---|---|---|
| Aggro-bom | Fuse | 1 | Hair Trigger | Explodes every 3 hits. |
| Aggro-bom | Fuse | 2 | Overcharge | Explosion power +25%. |
| Aggro-bom | Fuse | 3 | Two-Hit Fuse | Explodes every 2 hits. |
| Aggro-bom | Rage | 1 | Hit Fury | +20% knockback for each hit counted. |
| Aggro-bom | Rage | 2 | Hit Bulk | +20% mass and flick power for each hit counted. |
| Aggro-bom | Rage | 3 | Big Bang | Takes 5 hits to explode; the explosion has +50% power. |
| Blastoid | Artillery | 1 | Big Rockets | Rocket explosion radius +50%. |
| Blastoid | Artillery | 2 | Chain Rockets | Its rockets set off allied explosives (like Bombo's Chain Blast). |
| Blastoid | Artillery | 3 | Rapid Fire | Can shoot twice in one turn: after a rocket shot, tap to fire a second one. |
| Blastoid | Nuke | 1 | Hot Warheads | Rocket power +25%. |
| Blastoid | Nuke | 2 | Dense Warheads | Rocket radius -50%, rocket power +50%. |
| Blastoid | Nuke | 3 | Quake Warheads | Rocket power +50%, radius -20%. A rocket that hits an opponent slams it along the rocket's direction (2.5x the rocket's normal knockback on a touching figure, `direct_hit_multiplier`) on top of the normal small blast, then every OTHER enemy gets the Earthquake shove. |
| Cha-ching | Savings | 1 | Big Spender | +$5 survival bonus. |
| Cha-ching | Savings | 2 | Extra Option | After surviving a combat, gain an extra option when choosing a figure. |
| Cha-ching | Savings | 3 | Discount Card | Shop prices -15% while it is in your deck. |
| Cha-ching | Bounty | 1 | Kill Bounty | Its own kills pay +$3. |
| Cha-ching | Bounty | 2 | Bounty Hunter | +$2 per enemy knocked off while it is on the table. |
| Cha-ching | Bounty | 3 | Big Bounty | +$3 per enemy knocked off while it is on the table. |
| Crazy Man | Frenzy | 1 | Wide Aura | Aura radius +30%. |
| Crazy Man | Frenzy | 2 | Rattled Foes | Opponents in the aura take +25% knockback. |
| Crazy Man | Frenzy | 3 | Aura of Dread | Opponents in the aura have -50% flick power. |
| Crazy Man | Hype | 1 | Wider Aura | Aura radius +30%. |
| Crazy Man | Hype | 2 | Pep Talk | Teammates in the aura gain +25% flick power. |
| Crazy Man | Hype | 3 | Thick Skin | Teammates in the aura gain +30% knockback resistance. |
| Glue Guy | Sticky | 1 | Sticky Grip | Sticks to up to 3 figures; stuck figures are sticky too (a chain). |
| Glue Guy | Sticky | 2 | Sticky Mess | Chain holds up to 5 figures. |
| Glue Guy | Sticky | 3 | Sticky Flicks | +1 flick for every figure in the chain. |
| Glue Guy | Tar | 1 | Tar Drag | An enemy stuck to it flicks 30% weaker. |
| Glue Guy | Tar | 2 | Locked Down | An enemy stuck to it flicks 50% weaker. |
| Glue Guy | Tar | 3 | Heavy Tar | +100% mass and +100% flick power while stuck. |
| Juicer | Slick | 1 | Long Trail | Trail lasts 5 rounds. |
| Juicer | Slick | 2 | Strong Push | Trail push +50%. |
| Juicer | Slick | 3 | Edge Steering | The trail always steers toward the edge. |
| Juicer | Squeeze | 1 | Stickier Juice | Juice Douse +30% (from +20%). |
| Juicer | Squeeze | 2 | Big Splash | The splash radius is 50% bigger. |
| Juicer | Squeeze | 3 | Sticky Max | Juice Douse +50% (from +30%). |
| Land Miner | Multi-Mine | 1 | More Mines | Drops mines more often: about 6 per full flick (spacing 400 x0.67 = 268). |
| Land Miner | Multi-Mine | 2 | Bigger Bangs | Mine blast force +40%. |
| Land Miner | Multi-Mine | 3 | Minefield | Drops mines even more often: about 8 per full flick (spacing x0.5 overall = 200). |
| Land Miner | Smart Bombs | 1 | Bigger Mines | Mine radius and force +30%. |
| Land Miner | Smart Bombs | 2 | Tighter Pattern | Mines drop a bit more often (x0.8 = 320 px); radius and force +15% more. |
| Land Miner | Smart Bombs | 3 | Homing Mines | Mines drift toward moving opponents within about 250 px (a gentle pull); they stay put otherwise. |
| Wikka Wat | Scratch | 1 | Scratch Fever | Each reversal adds +20% flick power and +10% mass for the rest of the combat (stacks up to 5, `max_scratch_stacks`). |
| Wikka Wat | Scratch | 2 | Double Wikka | Can reverse twice per turn. |
| Wikka Wat | Scratch | 3 | Counter Wikka | Can also reverse once during each opponent turn (while moving from a hit), on top of its normal reverses. |
| Wikka Wat | Seek | 1 | Seeking Reverse | The reverse sends it toward the nearest opponent (same x1.5 speed). |
| Wikka Wat | Seek | 2 | Hit and Run | Reverse speed x2.0 (from x1.5). |
| Wikka Wat | Seek | 3 | Wicked Seek | Hitting an opponent refreshes the reverse for this turn. |
| Magnet | Field | 1 | Big Magnet | Bigger, stronger pull. |
| Magnet | Field | 2 | Repel Pulse | After flicking it, tap anywhere while it moves to shove nearby opponents away. Once per combat. |
| Magnet | Field | 3 | Repel Pulses | The repel pulse can be used once per turn. |
| Magnet | Collapse | 1 | Big Implosion | Implosion radius +30%. |
| Magnet | Collapse | 2 | Collapse Now | Once per combat, tap to implode on command (uses its action; it stays). |
| Magnet | Collapse | 3 | Black Hole | After it dies it leaves a pull that never affects friendly figures. |
| Rally | Charge | 1 | Quick Nudge | Nudge speed +40%. |
| Rally | Charge | 2 | Hard Hitters | Nudged teammates deal +20% knockback that turn. |
| Rally | Charge | 3 | Rallying Cry | Also makes your team flickable again (resets the flick cycle). |
| Rally | Formation | 1 | Edge Guard | Teammates near an edge are nudged inward instead. |
| Rally | Formation | 2 | Padded Ranks | Nudged teammates take 25% less knockback until your next turn. |
| Rally | Formation | 3 | Rally Hits | Its hits also trigger the rally. |
| Shieldon Ooper | Bulwark | 1 | Wide Wall | Wall 50% wider. |
| Shieldon Ooper | Bulwark | 2 | Sturdy Wall | The wall survives small nudges (breaks past 40 px). |
| Shieldon Ooper | Bulwark | 3 | Wall Chain | When it sets up a wall, the nearest teammate also sets one up, pointed at its nearest opponent. |
| Shieldon Ooper | Decoy | 1 | Decoy | On the enemy's FIRST turn of each combat the AI prefers shots at Shieldon and plans as if the wall were not there (it can bounce off it). Enemies never roll this path. |
| Shieldon Ooper | Decoy | 2 | Bouncy Wall | Wall bounce +50%. |
| Shieldon Ooper | Decoy | 3 | Hidden Wall | The AI never plans around the wall (all combat); the first-turn targeting stays. |
| Splitter | Brood | 1 | Triple Split | 3 minis. |
| Splitter | Brood | 2 | Big Minis | Minis 25% bigger. |
| Splitter | Brood | 3 | Re-Split | Minis can split once more. |
| Splitter | Lil Warrior | 1 | Heirloom | Each mini keeps its own copy of Splitter's equipment (the original returns to the bag after combat; a Coin Purse copy pays nothing). |
| Splitter | Lil Warrior | 2 | Full Force | Minis deal full knockback. |
| Splitter | Lil Warrior | 3 | Hand-Me-Down | Minis keep Splitter's finish. |
| Spitter | Firehose | 1 | Big Gulp | Bigger and heavier, with more water. |
| Spitter | Firehose | 2 | Pressure | Push per drop +50%. |
| Spitter | Firehose | 3 | Steady Size | Doesn't shrink while spraying. |
| Spitter | Sprinkler | 1 | Wet Spray | The spray lightly Douses (+20%). |
| Spitter | Sprinkler | 2 | Refill | Refills 1 s of water per round. |
| Spitter | Sprinkler | 3 | Soaking Spray | The spray heavily Douses (+50%). |
| Absorber | Shrink Wave | 1 | Double Shrink | Shrinks up to 2 enemies per turn. |
| Absorber | Shrink Wave | 2 | Endless Shrink | No limit: every enemy it touches on its turn shrinks. |
| Absorber | Shrink Wave | 3 | Shrink Aura | Any enemy that touches it shrinks, on both sides' turns. |
| Absorber | Drain | 1 | Weak Spot | Figures it shrinks also lose 50% flick power (`Figure.shrunk_power`). |
| Absorber | Drain | 2 | Mass Drain | Gains half the mass each shrunk enemy loses (up to +3 total). |
| Absorber | Drain | 3 | Boss Shrink | Can shrink bosses and boss pieces, to 3/4 size. |
| Alchemist | Potency | 1 | Strong Brew | Douse +75% (from +50%). |
| Alchemist | Potency | 2 | Wide Zone | Zone radius +40%. |
| Alchemist | Potency | 3 | Weakening Brew | Doused enemies also flick 25% weaker. |
| Alchemist | Brew | 1 | Long Douse | Douse lasts 3 rounds. |
| Alchemist | Brew | 2 | Quick Mix | Can place a zone and flick in the same turn. |
| Alchemist | Brew | 3 | Double Zones | Keeps 2 zones at once. |
| Bummer | Gloom | 1 | Wide Gloom | Aura radius +30%. |
| Bummer | Gloom | 2 | Rough Takeover | Takeover shots deal +25% knockback. |
| Bummer | Gloom | 3 | Lingering Gloom | Taken-over figures stay bummed for one more flick. |
| Bummer | Downer | 1 | Turncoat | Enemies in its aura become valid targets for other enemies. |
| Bummer | Downer | 2 | Painful Gloom | Enemies in its aura take +25% knockback. |
| Bummer | Downer | 3 | Friendly Fire | Enemies in its aura are always targeted by other enemies first, before any of your figures. |
| Cluster | Swarm | 1 | Big Bunch | Starts with 4 clustlings. |
| Cluster | Swarm | 2 | Heirloom | Tossed clustlings keep a copy of its equipment and finish. |
| Cluster | Swarm | 3 | Full Swarm | 5 clustlings. |
| Cluster | Rebound | 1 | Toss and Flick | Toss and flick freely in the same turn, in either order. |
| Cluster | Rebound | 2 | Power Toss | Tossed clustlings are launched 50% harder. |
| Cluster | Rebound | 3 | Hard Hitters | Clustlings deal +30% knockback. |
| Duwall | Shell | 1 | Thick Shell | Shell 50% tougher. |
| Duwall | Shell | 2 | Bomb Shelter | No explosion push; shell takes half explosion damage. |
| Duwall | Shell | 3 | Regrowth | The shell regrows 25% per round. |
| Duwall | Ram | 1 | Shrapnel Shell | The shell bursting explodes outward. |
| Duwall | Ram | 2 | Heavy Ram | Flick power x1.75 (from x1.5). |
| Duwall | Ram | 3 | Shell Smash | +30% knockback dealt while the shell holds. |
| Energizer | Charge | 1 | Always On | Recharges allies it hits on any turn, not just during its own flick. |
| Energizer | Charge | 2 | Overcharge | Allies it hits get x2 flick power on their next flick. Stacks: hit twice = x4. |
| Energizer | Charge | 3 | Self Powered | The first time each turn it hits an ally, it gets a bonus flick that turn. |
| Energizer | Support | 1 | Power Up | Allies it touches get the Glow in the Dark boost for the rest of the combat (stacks with the finish). |
| Energizer | Support | 2 | Fortify | Allies it touches take half knockback for one turn. |
| Energizer | Support | 3 | Instant Recharge | Recharged allies can flick again immediately (this turn). |
| Ghost | Haunt | 1 | Spooky Gains | +15% knockback for the combat each time it wraps. |
| Ghost | Haunt | 2 | Spirit Power | +15% flick power for the combat each time it wraps. |
| Ghost | Haunt | 3 | Full Haunt | Also wraps once on an opponent's turn (once per combat). |
| Ghost | Phase | 1 | Ghost Walk | Passes through allies. |
| Ghost | Phase | 2 | Teleport | Tap a free spot to teleport there (refused off the table or on top of another figure; the message and the once-per-turn use only count after a successful move); it can still flick that turn. |
| Ghost | Phase | 3 | Wrap Gift | Allies it passes through can wrap around once, on their own side's turn only (a small ghost badge shows above a figure holding a wrap until it is used). |
| Piggy Bank | Hoard | 1 | Strong Savings | Scales its flick power along with its mass. |
| Piggy Bank | Hoard | 2 | Bigger Vault | Soft cap 5x (from 4x). |
| Piggy Bank | Hoard | 3 | Interest | Gains +1% knockback for every $ you have. |
| Piggy Bank | Spender | 1 | Receipts | Counts 50% of the money spent this run as held. |
| Piggy Bank | Spender | 2 | Big Spender | Shops cost -15%, and it counts 75% of the money spent this run. |
| Piggy Bank | Spender | 3 | Strong Wallet | Its flick power grows with its money, with no cap. |
| Pinhead | Pin Count | 1 | Fat Pins | Pin radius +50%. |
| Pinhead | Pin Count | 2 | Two Pins | Places 2 pins per turn. |
| Pinhead | Pin Count | 3 | Lasting Pins | Pins last the whole combat (max 4). |
| Pinhead | Bumper Pins | 1 | Springy Pins | Pin kick x1.5 (from x1.3). |
| Pinhead | Bumper Pins | 2 | Wet Pins | Enemies that hit its pins get Doused. |
| Pinhead | Bumper Pins | 3 | Bomb Pins | A pin explodes the first time an enemy hits it. |
| Powerhouse | Might | 1 | Mega Power | Flick power x2.5. |
| Powerhouse | Might | 2 | Giga Power | Flick power x3. |
| Powerhouse | Might | 3 | Heavy First Hit | The first hit of each flick lands as if 2x heavier. |
| Powerhouse | Grit | 1 | Normal Skin | Takes x1.5 knockback from enemies (from x2). |
| Powerhouse | Grit | 2 | Thick Skin | Takes normal (x1) knockback from enemies. |
| Powerhouse | Grit | 3 | Parachute | Saves itself the first time it would fall off each combat. |
| Pusher | Drive | 1 | Long Haul | Pushes for 2 s. |
| Pusher | Drive | 2 | Longer Haul | Pushes for 3 s. |
| Pusher | Drive | 3 | Endless Push | Pushes for 5 s. |
| Pusher | Shove | 1 | Long Range | Range +30%. |
| Pusher | Shove | 2 | Heavy Shove | Hits as if 2.25x heavier (from 1.75x). |
| Pusher | Shove | 3 | Kick Back | Does a small flick away from the edge after a kill. |
| Sneaky Bomber | Fuse | 1 | Friendly Fuse | Still explodes if it only touched allies. |
| Sneaky Bomber | Fuse | 2 | Long Fuse | The explosion radius grows with distance travelled. |
| Sneaky Bomber | Fuse | 3 | Hot Fuse | Explosion force +40%. |
| Sneaky Bomber | Stealth | 1 | Blur | Enemy shots at it are less accurate. |
| Sneaky Bomber | Stealth | 2 | Ambush | If no enemy hits it during the enemy's turn, it explodes. |
| Sneaky Bomber | Stealth | 3 | Big Stealth Blast | Explosion force and radius +25%. |
| Speedo | Dash | 1 | Building Speed | Each flick in a turn is 15% stronger than the last. |
| Speedo | Dash | 2 | Flick Fury | +10% knockback dealt for each flick Speedo has taken this combat (up to 10 flicks). |
| Speedo | Dash | 3 | Triple Dash | 3 flicks per turn. |
| Speedo | Zip | 1 | Quick Legs | +25% flick power. |
| Speedo | Zip | 2 | Heavy Legs | +50% mass. |
| Speedo | Zip | 3 | Hard Hitter | +25% knockback dealt. |
| Bloodluster | Frenzy | 1 | Light Stacks | Each kill multiplies its damping by x1.3 (from x2.5). |
| Bloodluster | Frenzy | 2 | First Blood | Its first kill each combat recharges an ally. |
| Bloodluster | Frenzy | 3 | Stackless | No damping stacks. |
| Bloodluster | Predator | 1 | Edge Hunter | +25% knockback against Doused or near-edge enemies. |
| Bloodluster | Predator | 2 | Blood Scent | +15% knockback per kill this combat. |
| Bloodluster | Predator | 3 | Pack Hunter | An ally's kill gives it a bonus flick (once per turn). |
| Bombo | Boom | 1 | Wide Blast | Explosion radius +25%. |
| Bombo | Boom | 2 | Boom Boom | Explodes on every hit. |
| Bombo | Boom | 3 | Heavy Charge | Explosion force +40%. |
| Bombo | Shrapnel | 1 | Chain Blast | Its explosion sets off allied explosives. |
| Bombo | Shrapnel | 2 | Boom Boom | Explodes on every hit. |
| Bombo | Shrapnel | 3 | Growing Explosion | Each explosion makes the next one 10% stronger and 10% bigger (multiplying, no limit). |
| Bumper | Spring | 1 | Springier | Launch x1.3 (from x1.18). |
| Bumper | Spring | 2 | Springiest | Launch x1.48 and increased flick power. |
| Bumper | Spring | 3 | Ultra Spring | Launch x1.6. |
| Bumper | Bulk | 1 | Heavy Frame | +15% mass. |
| Bumper | Bulk | 2 | Armored | Takes 25% less knockback. |
| Bumper | Bulk | 3 | Easy Rolling | Flick power and damping move halfway back toward normal (0.85, x1.3). |
| Eater | Appetite | 1 | Tasty Treats | +$1 per meal. |
| Eater | Appetite | 2 | Big Eater | Takes half knockback from figures with less mass than it. |
| Eater | Appetite | 3 | Insatiable | Eating during its own flick gives a bonus flick at half power, halving again each time that turn. |
| Eater | Digest | 1 | Full of Energy | +25% flick power per figure eaten this combat. |
| Eater | Digest | 2 | Cannibal | +40% knockback dealt per friendly figure eaten this combat. |
| Eater | Digest | 3 | Minion Muncher | Can eat boss minions (medium and small slimes, Skull Balls...). |
| Engineer | Turret | 1 | Rapid Fire | Fires every 1 s (from 1.5 s). |
| Engineer | Turret | 2 | Two Turrets | 2 turrets. |
| Engineer | Turret | 3 | Heavy Turrets | Heavier turrets with stronger pellets. |
| Engineer | Tech | 1 | Wet Pellets | Pellets Douse. |
| Engineer | Tech | 2 | Rocket Turret | The turret also fires a small rocket every 4 s. |
| Engineer | Tech | 3 | Chain Rockets | The turret's rockets set off allied explosives. |


---

## 4. Relics, powers, equipment, finishes

### Relics (20)
| Rarity | Relic | Effect (as coded) |
|---|---|---|
| Common | Aim Assist | The aim line shows the first bounce off a wall, pin or figure. |
| Common | Grippy Table | During the enemy's turns your figures stop 30% sooner. |
| Common | Costume Change | Equip, unequip and swap equipment in the Inventory during combat, on your own turn (nothing moving, not mid-aim). Costs no flick; effects apply at once. |
| Common | Safe Landing | The first figure you flick each COMBAT takes half knockback (all sources) during the enemy's first turn only (`Main.combat_first_flicker` / `first_flick_window`, window closed in `_start_player_turn`). |
| Common | Coupon Book | Shop prices are 20% lower (`RelicEffect.get_shop_price_multiplier`, applied in `RunManager.enter_node` with the Ascension markup and Cha-ching's Savings discount: price x markup x (1 - discount) x 0.8, rounded up). |
| Common | Home Field | Your figures take half knockback in your bottom third of the board. |
| Common | Lucky Coin (economy) | +$2 after every won combat. |
| Common | Wet Explosions | Your explosions (figures, rockets, landmines, Bomb Drop, implosions) Douse the enemies they hit: +30% knockback taken for 2 rounds (the shared Doused status: only the strongest Douse applies). |
| Uncommon | Lucky Dip | At the start of each combat one random figure with no equipment gets a random compatible item for that fight only (`RunManager.roll_temporary_equipment`, spawned in `Main._spawn_players`; never stored in the deck, so it is gone afterwards; no money items and no Mr Potential's Skull; nothing happens when every figure has equipment). |
| Uncommon | Blast Cap | Explosions are 50% bigger. |
| Uncommon | Bully | 2x knockback against figures near the table edge. |
| Uncommon | Clean Sheet | Win a combat without losing a figure: that combat's figure reward offers 1 extra choice, guaranteed Rare (`RunManager.clean_sheet_rare`, used by `offer_rewards`). |
| Uncommon | Scapegoat | At combat start a light decoy (mass 0.5, `ScapegoatEffect.decoy_mass`) appears near a random enemy on your side. The AI targets it like a figure; it never flicks, pays nothing and does not count for the loss check (`Main._decoys`, `scapegoat_decoy.tres`). |
| Uncommon | Big Bag | +1 power slot (`RunManager.power_slot_count()`). |
| Common | Big Backed | Your figures get +10% mass (stat scale `mass`, flag `relic_mass` so Rewind and Splitter pieces do not double it). |
| Common | Battle Hardened | After every won combat each roster figure permanently gains +2% knockback dealt (`RunManager.deck_hardened`, `Figure.battle_bonus`); a replacement starts at +0%; the bonus shows in the Inventory details. |
| Rare | Lizard's Foot | The first fight you LOSE (the loss that would end the run) starts over from its beginning instead (the same restore as the Reset button, `RunManager.lizard_restart`, banner "Lizard's Foot!"), and the relic is used up (also removed from the saved run). Separate from the Reset button; works at every Ascension level and in boss fights (`LizardsFootEffect`, hook `RelicEffect.restarts_on_loss`). |
| Common | Pool Party | Doused enemies take +20% knockback on top of the Douse (`RunManager.relic_doused_enemy_multiplier`). |
| Common | Smoke Screen | During the enemy's first 3 turns of each combat every enemy shot has +15 degrees of aim error (`SmokeScreenEffect`, via `EnemyAI._aim_error`). |
| Rare | Two Handed | every figure holds 2 equipment items (`RunManager.deck_equipment2`, `equipment_slots()`, merged into one item at spawn by `EquipmentData.merged`); badges show two pills, an empty ring for the free hand; removing the relic stores the extra items (`enforce_equipment_slots`). |
| Boss | High Status | Each figure reward has a 40% chance that one choice is a guaranteed Rare. |
| Uncommon | Gravity Well | Magnet-type pulls are twice as strong. |
| Uncommon | Trophy Case | Figure rewards offer one more choice. |
| Uncommon | Rich Boys (economy) | After a won combat each figure that pays income pays $2 instead of $1 (Splitter minis and loose clustlings still pay nothing). |
| Uncommon | Underdog | +50% flick power while you have fewer figures on the table than the enemy. |
| Rare | Last One Standing | Your final remaining figure gets 2x flick power and takes half knockback. |
| Rare | Opening Act | The first flick of each combat has 2x power. |
| Uncommon | Starter Walls | Before the enemy's first turn, a wall pops up in front of each unflicked figure on the deck. It lasts that turn. |
| Uncommon | Safety Net | At the start of the enemy's SECOND turn of each combat a full-width wall covers the bottom edge of the table (below the deck strip), so your figures can't be knocked off the bottom. It lasts that turn. |
| Boss | Out the Gate | On your first turn of each combat you flick twice (a second figure, normal cycle rules; the Skip button skips it) before the enemy acts. |
| Boss | Crossroads | Figures can take upgrades from BOTH paths: taking a tier no longer locks the other path (up to 6 upgrades). The Upgrade step and the tree views show both paths as available. State: `deck_upgrade` = (first path, tiers on it + 4 x tiers on the other path); use `RunManager.state_tiers` / `state_total`, never `.y` directly. |
| Boss | Extra Pocket | +1 deck slot. |
| Boss | Second Wind | The first of your figures knocked off each combat returns to the deck strip. (Only from boss rewards.) |

Exact numbers: Blast Cap x1.5 radius; Bully x2 within 200 px of the edge; Grippy Table: damping x1/0.7 during the ENEMY's turns only (`Main._apply_grip` / `Figure.set_grip` at each turn change; the enemy-side relic version still applies to the enemy figures all the time); Home Field x0.5 in the bottom third; Last One Standing x2 power, x0.5 knockback; Opening Act first flick x2; Underdog x1.5 power; Gravity Well x2 pulls (Magnet, Magnet Charm, Magnet Throw); Trophy Case +1 figure choice; Extra Pocket +1 deck slot (Boss rarity, boss reward only); Starter Walls pops a 190 x 26 wall above every unflicked deck figure before the enemy's first turn (lasts that turn); Second Wind returns the first knocked-off figure each combat to its deck slot; Clean Sheet adds a guaranteed-Rare figure choice if no figure was lost; Aim Assist shows the first bounce.
The enemy-side versions (Ascension 8+/act 3 elites) exist for Blast Cap, Home Field, Underdog, Bully, Grippy Table, Last One Standing, Opening Act, Wet Explosions (the enemy's explosions Douse your figures) and Safety Net (a wall covers the TOP edge during your second turn, so enemies cannot be knocked off the top); never economy relics, never Rich Boys or Out the Gate.

### Powers (15; 3 slots; used up when used; using one never ends the turn)
| Power | Effect (numbers) |
|---|---|
| Super Flick | Next flick x3 power. |
| Freeze Ray | Tap an enemy: frozen (static, cannot flick) for 1 round. |
| Bubble Shield | Tap your figure: stops at the table edge instead of falling, 1 round. |
| Rewind | Undo your last flick: every figure (knocked-off ones too) returns; restores boost/extra turns/enemy flick count. |
| Swap | Tap two figures (any team, deck or board; glued or frozen ones and boss bodies / boss pieces are refused with a message, the power is kept): they swap positions exactly and both stop. The first one is highlighted; tapping it again unselects it, tapping empty space cancels. The power is only used up when the swap happens. |
| Bomb Drop | Tap the board: explosion radius 330, force 2600 (x1.3 global, Blast Cap applies). |
| Earthquake | Every figure gets a random shove 90-280 px/s. |
| Horizontal Wall | Instant: a 40 px wall across the middle of the board, side to side, until your next turn (`rounds` 1). Refused (power kept) if a figure is in the way. |
| Vertical Wall | Same, down the middle of the board, top to bottom. |
| Paint Brush | Draw with your finger (`Target.DRAW`): a meter above the turn label runs down as you draw (`paint_area` 70000 px2, about one Alchemist zone; brush 56 px wide); lift to finish. ENEMIES touching the paint get Doused +30% knockback for 2 rounds (`douse_knockback`, `douse_rounds`; the shared Doused status). The paint (`PaintLayer`, `Arena.add_paint_dot`) lasts the rest of the combat. |
| Brick | Tap the board: 240 x 44 wall for 2 rounds (refused if a figure is in the way). |
| Extra Turn | Flick once more after the next flick settles, before the enemy acts. |
| Magnet Throw | Tap the board: magnet field radius 225 (inner 90, pull 1400) for 1 round. |
| Glue Puddle | Tap the board: puddle radius 130 stops figures that slide INTO it, rest of the combat. |
| Transfigure | Tap an enemy: it becomes a random plain Common figure (no upgrades, finish or equipment; never an economy figure), keeping its place, speed and side. Boss bodies, boss pieces and unique enemies (Ultimate Shieldon, `FigureData.unique_enemy`) show a refusal message and the power is kept (`Main.transfigure`, `TransfigureEffect`). In the shop and sandbox pools like every power. |
| Shrink Ray | Tap an enemy: 25% smaller (radius and mass x0.75, `size_factor` / `mass_factor` @export) for the combat. |
Powers can be discarded in the Inventory at any time (including mid-combat).

### Equipment (14; one item per figure; unequipped items sit in storage)
| Rarity | Item | Effect | Flags |
|---|---|---|---|
| Common | Banana Peel | Half damping: slides much farther. | - |
| Common | Mr Potential's Skull | Takes 2x knockback from its own team. Bonk it forward. | player-only (never on enemies) |
| Common | Rubber Ring | +0.5 bounce. | - |
| Common | Weighted Boots | +50% mass: harder to push around. | - |
| Uncommon | Anchor | Ignores light hits (under 500 px/s). | - |
| Uncommon | Coin Purse | +$1 if it is on the table when you win a combat. | economy, player-only (never on enemies) |
| Uncommon | Lucky Charm | Enemy shots aimed at it are less accurate. | player-only (never on enemies) |
| Uncommon | Magnet Charm | A weak pull on nearby moving enemy figures. | - |
| Uncommon | Short Fuse | When knocked off, implodes: pulls nearby figures toward where it left. | - |
| Uncommon | Spiked Helmet | +40% knockback dealt. | - |
| Rare | Jet Pack | One extra half-power flick per combat. | player-only (never on enemies) |
| Rare | Parachute | Once per combat, survives being knocked off by stopping at the edge. | - |
| Rare | Wings | Once per combat, wraps around the table edge like a Ghost. | - |

Numbers: Anchor ignores impacts under 500 px/s; Spiked Helmet +40% knockback dealt; Short Fuse implosion radius 300, strength 1800, 0.4 s; Jet Pack one 0.5-power flick per combat; Lucky Charm +15 deg aim error for enemy shots at it; Mr Potential's Skull takes x2 knockback from its own team; Magnet Charm radius 320, inner 90, pull 380 (no implosion). Equipment is equipped/unequipped in the Inventory (outside combat); replacing a figure returns its item to storage.

### Finishes (6; one per figure; lost when the figure is replaced)
| Finish | Effect |
|---|---|
| Glitter | +25% knockback dealt. |
| Two-Tone | Can take upgrades from BOTH paths (up to 6 tiers). Player-only, only fits figures with two paths. |
| Metallic | Mass x1.5, takes 25% less knockback. |
| Glow-in-the-dark | Ability numbers x1.5 (explosion/blast radius, pull radius/acceleration, bounce boost, bump ratio, nudge speed, aura radius). Only offered for figures with such numbers. |
| Translucent | Passes through ALL allies on every flick (alpha 0.55). |
| Rubber | +25% flick power (`RubberEffect.power_bonus`; the old x1.5 wall rebound is gone). |
Gear rules: gear that would do nothing for a figure is never rolled (e.g. Glow needs scalable numbers, Wings not on Ghost, Magnet Charm not on Magnet); random gear is weighted by figure role (heavy, light, power, bouncy, slider, explosive).

---

## 5. Arenas and floor elements
Positions are board space (900 x 1000, enemies at the top). Floor patches only act on MOVING figures. Arena constants: wall bounce 0.8; pins bounce 1.0 and kick figures x1.3; SLOW patch adds damping 3.0; BOOST patch 470 px/s^2 (cap 2400); TURN patch rotates a moving figure's velocity 110 deg/s (speed kept); ICE patch cancels 60% of the figure's own damping while it moves on it (`Arena.ice_damping_reduction`, about 2.5x the slide; the enemy AI's `predict_floor_velocity(..., damp)` and `_simulate_flight` (150 steps) follow it); a BOOST patch with `alternate` reverses its push every round (`Arena.tick_round`). "Creeper-safe" arenas are the only ones The Wall can use (it only appears in boss fights, which always use Open Field, so this only matters for the pool).
| Layout | Difficulty | Contents | Creeper-safe |
|---|---|---|---|
| Open Field | Easy | nothing (also every boss fight) | yes |
| Corner Posts | Easy | 6 wall segments: an L of two walls (260 x 36 and 36 x 260) in each top corner, and one 36 x 260 wall at each bottom side corner | yes |
| Open Corners | Easy | top wall 560 wide + two side walls 640 tall, corners open | yes |
| Side Rails | Easy | two full-height side walls | yes |
| Divider | Hard | three 40-thick wall segments at y 560 with two gaps (widths 200 / 140 / 200) | no |
| The Funnel | Hard | two angled walls (about 29 deg) at y 610 narrowing to the middle | no |
| Pinball | Hard | 4 round pins (radius 28) at (200,560) (700,560) (325,780) (575,780) | no |
| Mud Flats | Easy | 3 SLOW patches (260x200, 260x200, 180x140) | no |
| Speedway | Medium | two side walls (y 640, 720 tall), two BOOST lanes (150 x 420, up) at x 270 and 630 and a short reverse BOOST (200 x 140, down) | no |
| Whirlpool | Medium | center pin (radius 36) inside a 320 x 320 TURN patch plus two 220 x 200 TURN patches low on the sides | no |
| Crosswinds | Medium | three 440 x 110 BOOST strips at y 450 (right), 620 (left), 790 (right), centred | no |
| Fortress Walls | Medium | top wall 460 wide, two side walls 560 tall, two 170 x 36 bunkers at y 600 | no |
| Sand Traps | Easy | two 120 x 1000 SLOW strips (strength 2) along both side edges: figures brake before sliding off | no |
| Playground | Easy | two 36 x 500 side walls (middle half of each side) and a 280 x 260 SLOW sandpit in the centre | no |
| Diamond | Medium | four 200 x 30 walls at +-45 degrees forming a diamond about 360 px across centred at (450, 560), with gaps at the points | no |
| Bumper Cars | Medium | two full-height side walls and two pins (radius 34) at (330, 560) and (570, 560) | no |
| Conveyor | Medium | side walls and a 600 x 200 BOOST belt at y 560 pushing sideways; the direction reverses every round (starts right) | no |
| Gauntlet | Hard | two vertical wall lines at x 350 and 550 (each 3 segments with 100 px gaps) forming a narrow corridor up the middle | no |
| Ice Rink | Hard | one 840 x 940 ICE patch over the whole board (not the deck strip) | no |
RANDOM ARENAS (`RunManager._pick_arena`): a difficulty is rolled first from `RunConfig.arena_odds_by_act` (Easy/Medium/Hard weights: act 1 60/40/0, act 2 30/45/25, act 3 33/34/33), then an arena of that difficulty (`ArenaData.difficulty`), never the same arena twice in a row (a difficulty with no usable arena is skipped). The pool (`RunConfig.arenas`) is all 19 layouts (7 Easy, 7 Medium, 5 Hard; Pachinko was removed; Fortress Walls is now in it too). Encounters with a fixed arena keep it; boss fights use Open Field. Ascension 12 (Rough Terrain) shifts the odds one act harder (act 1 uses act 2's, act 2 uses act 3's, act 3 `AscensionConfig.terrain_act3_odds` 20/40/40). The arena name and difficulty show in the fight banner and the sandbox's Arena tab. The arena test (`tools/arena_test.gd`) checks that no default spawn row or encounter start position overlaps a wall or pin. Temporary floor things created in play: Juicer trail pieces, Alchemist zones, Pinhead pins, Engineer turrets, Shieldon/Starter walls, Bricks, Magnet-Throw fields, Glue Puddles.

---

## 6. Encounters
Regular combats pick an unplayed encounter available in the act (all used = reset). "+ Grunts" = filled with Grunts in free spots to the combat's enemy count (4 at Ascension 0-2). All have 1 enemy flick per turn.

### Regular (14; the pool starts from the second combat of a run)
| Act | Encounter | Lineup | Arena |
|---|---|---|---|
| 1 | Bodyguards | 2 Duwall, 2 Grunt | Side Rails |
| 1 | Bent Lane | Magnet, 3 Grunt | Open Field |
| 1 | Glass Cannons | 2 Powerhouse, 2 Grunt | Pinball |
| 1 | Pushover | 2 Pusher, 2 Grunt | Corner Posts |
| 1 | Bumper Duo | 2 Bumper (mass x1.5, bounce +0.1, bump ratio x1.4; no elite boosts, gear or rewards) + Grunts | random | 1 |
| 1 | Well-Rounded Squad | Powerhouse, Duwall, Magnet (each mass x1.25, power x1.15, accuracy x1.1) + Grunts | random |
| 2 | Tinderbox | Bombo, 2 Land Miner | The Funnel |
| 2 | Ghost Patrol | 3 Ghost, Duwall | Open Field |
| 2 | The Setup | Grunt wearing Mr Potential's Skull, 2 Grunt, Rally | Divider |
| 2 | Sticky Situation | Glue Guy, 2 Splitter | Mud Flats |
| 2 | Fireworks | 2 Land Miner, 2 Speedo, Magnet (5, trimmed to 4 below Ascension 3) | random |
| 3 | Fortress | 2 Duwall, Magnet, 2 Powerhouse (5, trimmed to 4 below Ascension 3) | Fortress Walls |
| 3 | Speed Trap | Juicer, 2 Speedo, Pinhead | Speedway |
| 1 | Pinball Wizard | Crazy Man + 2 Speedo inside his aura (topped up with a Grunt), no elite boosts or gear | Corner Posts | 1 |
| 3 | Demolition Crew | Crazy Man, 2 Pusher, Bombo, Sneaky Bomber (5, trimmed to 4 below Ascension 3) | Pinball |
Moved from the elites on 2026-11-29 (regular combats now: no elite boosts, gear or elite rewards; Collector's size x1.3 / mass x1.3 removed):
| 2 | Banshee | 5 Ghost | Open Field | 1 |
| 2 | Powder Keg | Land Miner, Aggro-bom, 2 Bombo (clustered) (+ Grunts when the count is higher) | random | 1 |
| 2 | Glue Gang | Glue Guy with Sticky Grip (3 at once) + 2 Splitter | random | 1 |
| 2 | Juice Bar | Juicer, 2 Speedo, Bummer | random | 1 |
| 3 | The Collector | Eater (feeds on its own Grunts) + 4 Grunt (trimmed to the combat count) | random | 1 |
| 3 | Siege | Engineer (turret placed before your first flick), 2 Shieldon Ooper, Duwall | Fortress Walls | 1 |
| 3 | Bloodbath | 2 Bloodluster + Alchemist (+ Grunts when the count is higher) | random | 1 |
Every encounter has fixed start positions inside its arena (checked headless: nothing overlaps a wall).

### Elites (10 in all; picked at random among those available in the act, never the one won most recently and unfought ones first (`RunManager.fought_elites`, saved with the run): act 1 has 5 (Big Brother, Shield Wall, Swarm, Bomb Duo, Nunchucks), act 2 has 3 (Ultimate Shieldon, The Invisible Guy, The Evil Wizard), act 3 has 3 (Mirror Match, Count Downula, Brainrot Bros))
| Act | Elite | Lineup | Arena | Flicks/turn |
|---|---|---|---|---|
| 1 | Bomb Duo | An Aggro-bom (r85, m2.5) and a Land Miner (r70, m2.5), flick power x2.2 each; they are the stock figures resized by the encounter's `size/mass/flick_power` boosts (Aggro-bom Fuse tier 1 = Hair Trigger, Land Miner Multi-Mine tier 1 = More Mines; tier 3 from Hardened Elites (Ascension 6), `EncounterEnemy.ascended_upgrade_tier`) | random; back wall ON | 1 per body alive (2 while both live) |
| 1 | Nunchucks | 2 Nunchuck (radius 60, mass 1.2) tied by a rope, see below | random Easy or Medium | 1 (they alternate) |
| 1 | Big Brother | Duwall (radius x1.5, mass x1.5, shell 8000) + 2 Grunt | random | 1 |
| 1 | Shield Wall | 3 Shieldon Ooper + Grunt | random | 1 |
| 1 | Swarm | 8 Swarmling | random | 3 |
| 2 | Ultimate Shieldon | just the Ultimate Shieldon (enemy-only, radius 110, mass 5, flick power x2.0 (so it can reach figures about 650 px away instead of 330) and +25% knockback dealt (`knockback_dealt_bonus`); it starts the combat with the shield already up (all intact segments, raised synchronously in `Main._ready` and in `sandbox_spawn`, via `Figure.core_ability()` so gear wrappers cannot skip it; facing the nearest player figure, straight down if none); at the end of each of its turns, once settled, it raises a 240 degree steel-blue shield made of 3 segments (80 degrees each, `segment_count`), centered on the nearest player figure; the back 120 degrees stay open (dashed orange ring); each segment is its own collision polygon with its own health (`segment_health` 6000 = 2 full-power Grunt hits, damaged by hits like Duwall's shell and by explosions on the side facing the blast, cracks at 1/3 and 2/3) and BREAKS for the rest of the combat ("Shield broken!"); hits from an intact segment transfer NO knockback at all (`shield_knockback_multiplier` 0, and while an OPPOSING figure is closing in (>= `shield_min_closing_speed` 60 px/s) on an intact segment, and none is coming at his open side or a broken segment, his mass is x`shield_mass_multiplier` 1000 so the engine gives him no velocity either (decided fresh every physics frame; a figure merely resting against the shield, or a hit from the open side, never keeps him heavy; the mass is also put back the moment a segment breaks); explosions on that side move him not at all; the segment still takes shell damage and the hitter bounces off), open-side hits, broken-segment hits (and any hit while no shield is up) take x2 knockback (`open_knockback_multiplier`); it drops when the Ultimate Shieldon is flicked and the intact segments go up again after its turn, turned so an intact segment faces the nearest player figure (then as many others as possible); AI (more aggressive 2026-12-08: the shield-position value counts x`shield_attack_weight` 0.15 in attack scoring, was 0.5, and each attack gets a flat `shield_attack_bonus` 60): after a move it prefers no player figures on a side no intact segment covers (broken segments count) and the open side pointing along a long way to a table edge) | Open Field | 1 |
| 3 | Count Downula | UNIQUE Count Downula (radius 85, mass 3, static and invincible while minions live, big countdown starting at 5 that drops once per finished player TURN (when control passes to the enemy: bonus flicks, Extra Turn, Out the Gate and recharges inside a turn do not tick it; `Main.player_turns_done`); it pulses and turns red at 3 and below; at 0 he takes 5 flicks in a row at the start of the enemy turn (`burst_flicks`, the board settling between each; `Main._downula_turn`), then 1 flick per enemy turn (`flicks_after`) on top of the minions' normal flick; he is unfrozen only for his own flicks and a flick that would leave the table puts him back; the number shows "flicks at 0" and "FLICKING!" at 0) in the centre (450, 250) of the Corner Posts arena (always), with three minions in the corners inside the corner walls: a Shieldon Ooper top-left (120, 120), a Ghost with Full Haunt top-right (780, 120) and a Land Miner in a random bottom corner (120 or 780, 900; `EncounterEnemy.random_position_choice`); the minions take the enemy's usual flick. UNSTOPPABLE (2026-12-24): from countdown 0 until the last minion is gone (`DownulaAbility.is_unstoppable()`) he deals +100% knockback (`unstoppable_knockback` 1.0) and has +25% flick power (`unstoppable_power` 1.25), his AI plays ALL-OUT (hook `FigureAbility.ai_all_out`: `EnemyAI._best_shot_for` drops the self-knock-off penalty, searches at depth 3 (wide angles, extra power levels, bank shots) and always takes the best attack) and a red "UNSTOPPABLE" tag shows on him. Once all three are off the table he is released (no more countdown): he becomes a normal movable figure (flicks like a Grunt, takes x2.5 knockback, `released_knockback`). Win = knock him off. `DownulaAbility` | Corner Posts | 1 |
| 2 | The Invisible Guy | UNIQUE, alone, not drawn at all (no ring, gear, finish or shadow: `modulate.a` 0), starts at a random free spot of the enemy side (`EncounterEnemy.random_spot`). Radius 70, mass 2.5, flick power x2.5, +50% knockback dealt while the shell holds (`shell_knockback`), knockback taken x0.5 and a Duwall-style shell of 8000 (twice Duwall's; cracks from hits and explosions). Shows for 0.2 s (fading) whenever he collides with a figure and while Doused; when the shell breaks he is permanently visible and a Grunt. In the sandbox he is drawn faintly (alpha 0.35). `InvisibleGuyAbility` extends `DuwallAbility` | random | 1 |
| 3 | Mirror Match | one enemy per combat slot cycling through YOUR deck's figure types (economy ones become Grunts), each with copies of your equipment/finish/upgrade for that slot; mass/power/accuracy x1.1 | random | 1 |
| 2 | The Evil Wizard | UNIQUE Wizard (radius 65, mass 3.2, pointed hat) alone at (450, 280), and the ENEMY SIDE MOVES FIRST (`EncounterData.enemy_goes_first`). He stays in place: he only flicks himself when his body is within `edge_margin` (140 px) of a table edge, `edge_move_distance` (240 px) away from it. Each enemy turn, in order (`Main._wizard_turn`, which replaces the normal flick loop; every step is logged as "[wizard] ..." and kept in `Main.wizard_log`): 1 CURSE the player's strongest figure (`WizardAbility.strength_of`, preferring ones not cursed yet), a coin flip each turn (`downgrade_chance` 0.5): DOWNGRADE (same figure, loses all upgrades and its equipment, keeps its finish; becomes a TRANSFIGURE if it has nothing to lose) or TRANSFIGURE (a random plain Common figure, never the same, with the same upgrade path and tier, equipment and finish carried over); both for this combat only, 2 SUMMON a random Grunt / Speedo / Powerhouse next to him (free spot search over 4 rings next to him, then the NEAREST free spot anywhere on the table; skipped only at `max_summons` 4 living summons, he still demotes), 3 EVERY living summon, the new one included, flicks once (the AI's best shot, or a gentle flick at the nearest player figure if it finds none). Turn 1: curse, 1 summon, it flicks; turn 2: curse, a second summon, both flick. The deck is untouched. Banner "Evil Wizard n/3: ...", popups and rings. Win = he is knocked off (the summons vanish). Arena: always the Gauntlet (`gauntlet.tres`, changed from Fortress Walls 2026-12-21; two lanes of walls at x 350 and 550 from y 380 down, so his start (450, 280) is in the open above them); start and summon spots checked clear of its walls. Demote picks the strongest figure not demoted yet, never turns it into the same figure, and falls back to any other target, then to stripping gear. Bug causes fixed 2026-12-08: (1) with gear (A1+) his ability is wrapped in a CombinedAbility, so `ability is WizardAbility` failed, `_wizard` stayed null and he played as a plain enemy; (2) Rewind respawns every figure and left `_wizard` pointing at the freed one (his turn did nothing, and the fight even counted as won); (3) a long turn could hit the 90 s watchdog (now reset between steps). Tests `tools/wizard_turn_test.gd` (plain 8 seeds x 6 turns, gear, Rewind, Bummer, edge, blocked ring, all-plain), `tools/elite_pools_test.gd`. `WizardAbility`, `Main._wizard_turn` | Gauntlet | 1 per summon |
| 3 | Brainrot Bros | THREE unique Bros (radius 70, mass 1.5) spread in front of a full-width back wall (`EncounterData.back_wall`), flick once each per turn (`flick_per_unit`, so 3 flicks). While either Bro moves faster than 80 px/s (either side's turn) it fires a random move every 0.5 s from `resources/brainrot_config.tres`: Blastoid rocket at the nearest player figure, Bombo explosion, Alchemist Douse burst on nearby player figures, 3 Juicer trail pieces, a Land Miner mine, a Magnet Repel Pulse, a Pinhead pin behind it, a Rally nudge to its partner (base-tier numbers read from those figures' own abilities). A small icon of the move shows above the Bro for 1.2 s. At most 10 moves per flick (resets on its flick / each new round) so a slide always ends. Win = all three off. `BrainrotAbility` | random | 3 (one each) |
Elite fights pay +$2 and the elite rewards (section 2). Banner at the start of a fight shows the encounter name (gold), the arena with its difficulty ("Pinball (Hard)") and any enemy relic.

---

### Nunchucks (act 1 elite, `nunchuck_ability.gd`, `nunchuck_rope.gd`, `EnemyAI._best_nunchuck_jolt`)
- Two Nunchucks (radius 60, mass 1.2, damping x6, flick power 1.5, accuracy 0.8) at (330, 250) and (570, 250) are tied by a `NunchuckRope` (`Main._link_nunchucks`, re-run after Rewind). One flick per turn; they alternate (no-repeat rule). SLIDY SWING: during a real flick the partner's damping drops to `slidy_damping` (0.05) so the rope whips it in a full arc that can reach player figures; the flicker keeps normal physics. The partner's damping is restored after `swing_seconds` (1.8) once every other figure rests, at `max_swing_seconds` (3.0) at the latest, or when the rope snaps.
- The rope is a SCRIPTED constraint, not a physics chain (deviation from "chain of segments": it cannot jitter or keep the board awake): each physics frame it limits how far apart the bodies can drift (`rope_length` 360 (1.5x), `rope_stiffness` 60, `rope_max_pull` 1500), so a jolt that stops one body drags the partner round in a swing (measured: a straight jolt yanks the partner to ~1360 px/s, a 135 degree jolt ~1080 px/s and it settles in ~0.6 s). It is drawn as a polyline with a slack bow.
- The rope has HEALTH (`rope_health` 8000, like Duwall's shell; cumulative). It collides with player figures (a swept test each frame): every hit (mass x its own speed into the rope x `hit_damage_scale` 1.85; a full-power Grunt flick = about 4400, so about 2 strong hits or 3-4 weaker ones) wears it down and SLINGSHOTS the hitter back out (`rope_bounce` 1.4: out at 1.4x the speed it came in, capped at `slingshot_max_speed` 2800, so a strong hit can throw your own figure off the table), until the damage reaches the health: Snap! popup, ring, the rope fades and from then on they are two separate figures. Player explosions (`Figure.blast` -> `rope.on_explosion`) add their push at the rope x `explosion_damage_scale` 3. A worn rope turns red and thin. When the rope is gone (snapped, or one fell off) each living Nunchuck's mass and linear damping are multiplied by `snapped_mass_multiplier` 0.35 and `snapped_damping_multiplier` 0.25: light and slippery, knocked far and easy to finish off. Win: both off.
- Hardened Elites: flick power x1.15 (`hardened_power_multiplier`), rope health x1.25 (`hardened_rope_multiplier`).
- AI: `_best_nunchuck_jolt` tries 24 directions x 3 powers (`nunchuck_power_levels`), simulates `nunchuck_sim_seconds` (2.6) with the same constraint, the flicker's damping and the partner SLIDY for `swing_seconds`, scores player figures touched by either body (speed, edge) and gives a jolt the full self-knock-off penalty if either body's swing arc leaves the table shrunk by `nunchuck_arc_margin` (70); it falls back to the safest repositioning jolt. Test: `tools/act1_elites_test.gd`.

### Glass panels (reusable arena element, `glass_panel.gd`, `arena_glass.gd`)
- `GlassPanel` (StaticBody2D on the arena layer, group `glass_panels`) shows the hits still needed. Every separate hit from a PLAYER figure counts 1 (closing speed >= `min_hit_speed` 30), so a flick that bounces into the same panel twice counts 2; one continuous contact (scraping) counts once until the figure is `separate_gap` (6 px) away. Every PLAYER explosion that reaches it (`Figure.blast`) counts 1; enemy hits and explosions never do. Cracks grow with the damage, at 0 it shatters (shards, collision gone) and that stretch of edge is open. The enemy AI's shape casts treat panels as walls.
- To use in an arena: add `ArenaGlass` resources (position, size, rotation, hits) to `ArenaData.glass`, or call `Arena.add_glass_edges(board_size, across, down, hits)` after `build()` (`ArenaGlass.edge_panels` makes the border: back + both sides, thickness 40, side panels from under the back row to the bottom of the board). `Arena.glass_default_hits` is 3. Boss fields: `BossData.glass_edges / glass_across / glass_down / glass_hits`; `RunManager.glass_hits_needed` (+`AscensionConfig.glass_extra_hits` 1 at Boss Upgrades).

## 7. Bosses (all fights on Open Field)
| Act | Boss | Bodies | Flicks per turn | Back wall | Special rules |
|---|---|---|---|---|---|
| 1 | The Wall | 5 Wall Pieces (mass 6, radius 88, damping x1.5) in a straight row | 1 (pieces never flick) | no | After every enemy turn ALL pieces creep 55 px toward the deck together; any front edge reaching the deck line loses. |
| 1 | Sniper Squad | 5 Snipers (mass 0.4, radius 40, flick x1.5, accuracy 0.98) | 2 | no | Fragile, accurate. |
| 2 | Trangle | 1 body, mass 8, radius 120, flick x2.8, concave-triangle collision shape | 2 | yes | Gets 12 rad/s spin on every flick (decays 1.8/s) so its hollows sweep figures. |
| 2 | Slime | Large (r100, m5, flick x2) | 1 per slime piece on the table (cap 5) | yes | Splits (impact >=350 px/s, OR any explosion that reaches it, however weak: player, enemy, mines, rockets, Bomb Drop; not implosions) into 2 medium (r70, m2.4; split >=300), each into 2 small (r45, m0.9, never split). New pieces ignore hits 0.5 s and take half knockback until the next round. |
| 2 | The Expandler | 1 body: r85, mass 3.2 (a bit bigger and heavier than a Duwall), flick x1.9, knockback taken x0.6 | 1 | glass (below) | A Bummer aura (start radius 220) takes over your figures exactly like a Bummer (boss-safe for himself: a Bummer taking HIM over caps his power, keeps him off the edges, or passes). After EVERY enemy turn the aura radius AND his knockback dealt multiply by 1.1, compounding (x2.6 after 10 turns, x6.7 after 20), capped at x100 (`ExpandlerAbility.growth`, `max_multiplier`); read from `Main.enemy_turns_done`, so Rewind keeps it. Drawn as a bright pulsing ring that eases out to each new radius, an inner ring, an "Aura xN" popup and the multiplier above him. The whole back edge and both side edges are walled with breakable glass panels (3 across the back, 3 down each side, 9 in all; the player's bottom edge stays open): each shows the hits needed (3; 4 at Boss Upgrades). Win: knock him off the table through a broken panel or off the open bottom. AI: extra score for keeping player figures in his aura (`ai_aura_bonus`) and for hitting player figures near the open bottom edge (`ai_bottom_bonus`). |
| 3 | Skull-o-tron | Core r95, mass 14, flick x4, damping x1.2 | 1 per unit (core + each Skull Ball, cap 5) | yes | 3 arms (75 px, ball r38). Spins while moving. A hit on an arm/ball >=650 px/s, or ANY contact between an arm/ball and a pin (arena or Pinhead pin, no speed threshold, no waiting), breaks it off as a Skull Ball (mass 0.7). With no arms its mass x0.3. |
| 3 | Mad Creator | Creator (r70, m2.5, bounce 0.9) in a 480 px box of 4 breakable walls (8000 health each, box 50 px below the top) | 1 + 1 per living summon, max 5 (`flick_per_unit`; the Creator always flicks first, then EVERY summon flicks once per enemy turn, `Main._minion_flicked`; the counter reads "Enemy flicks: 2/3 - 1 left") | no (but glass, below) | THE ENEMY GOES FIRST (`BossData.enemy_goes_first`). Breakable GLASS (Expandler's `GlassPanel`: 3 across the back and 3 down each side, bottom open; 3 separate player hits each, 4 at Boss Upgrades, `BossData.glass_edges/glass_hits`) keeps him from being knocked off the back or sides until it is broken. While the box is SHUT he flicks himself 150-520 px at random. Once ANY wall is broken (`CreatorBox.is_open`) his AI aims every first flick (`CreatorBox.plan_move`) at the center of a floor space other than the one he is on (nearest first; paths through an intact wall or another figure are penalised), with the exact distance for the damping, so he stops ON the floor, never near an edge, whether he is inside, in the doorway or out on the table below; he summons wherever he stops on the floor (`creator_on_floor`; max 5 summons). He no longer flicks as a normal enemy: every other flick of the turn is the usual AI among his summons, one flick per living summon (no repeats within a turn, so turn 1 = the Creator + the summon he just made, then the Creator + both, up to 5 in all). Player hits and explosions break walls. |
| 1 | Slippery Jim | 1 body: r75, m1.8, flick x1.3, accuracy 0.9 (a strong Grunt) | 1 | no | Starts with 5 Slippery stacks (7 at Boss Upgrades; pips). While he has stacks he is also immune to every magnet-type effect (Magnet pull and Repel Pulse, Magnet Charm, Magnet Throw, all implosions, Land Miner homing) and to glue (Glue Guy, glue chains, Glue Puddle); both work normally once the stacks are gone. While he has stacks every hit and explosion on him is nullified (no knockback; the hitter bounces off like off a wall, rebound 0.6). Every separate hit (>= 120 px/s) or explosion on the PLAYER's turn uses a stack up; one figure grinding against him counts once until it separates; hits on his own side's turn are nullified for free. A hit and the hits of the pieces it split into (a Splitter's minis, Slime pieces: `Figure.hit_group`, set in `Main._on_split_requested`) from the same flick cost ONE stack; Cluster tosses are separate flicks and still count separately. Stacks never come back; at 0 he is a normal figure. A "Slip!" popup and a ring flash show each stack lost. Aggressive normal AI. BLASTOID ROCKETS PIERCE the coat (direct hit, blast, Twin, set-off, Ring and Nuke rockets): each rocket strips one stack on the player's turn and pushes him with full force ("Pierced!" popup + orange starburst; `FigureAbility.on_pierced`, `Figure.take_explosion(..., rocket_id)`). |
| 3 | Fat Man | No figures: a fixed stomach (static body, radius 290) at the top and two solid hands resting beside it (they block shots) | 1 action per turn (grab AND throw, one hand) | no | Hit the stomach 7 times (10 at Boss Upgrades): ANY touch by a player figure or any player-side explosion that reaches it counts, however light; every SEPARATE hit counts with no cap per turn (a figure bouncing back in counts again; one continuous contact counts once until it is `separate_gap` 6 px away); only on the player's turn. EVERY enemy turn he GRABS and THROWS in one go: a hand takes the most valuable / most exposed player figure (rarity, closeness to the edge) within 1500 px, carries it home (held: it cannot be flicked, hit or pushed) and at once throws it at `throw_speed` 3000 px/s (damping eats ~1.5 px/s per px, so the old 2200 arrived at the deck at ~500 px/s) along the line with the best score: `knock_off_value` 100 per figure expected off (the thrown one counts), plus `hit_value` 60 x arrival speed for hitting ANY figure (so a throw into the deck beats a free slide); a lone figure goes toward the nearest edge. The thrown figure is on the enemy layer during the flight, so it hits and shoves figures still on the deck (checked: it knocks them off or clearly shoves them; `tools/fat_throw_test.gd`). It stays the player's. Nothing stays held between turns, so the hand-hit counterplay (>= 800 px/s makes a holding hand drop the figure) only matters during the turn itself. If every living figure is held the player's turn passes by itself. **Phase 2:** the stomach's last hit BURSTS it (flash, shockwave, flying chunks, screen shake, "BURST!"); Fat Man does not die. The hands go limp for good (no more grabbing or throwing; a figure held at that moment is dropped under the hand, flickable as before), the "Phase 2!" banner shows, and at the start of the next enemy turn Lil' Slugger bursts out below the stomach toward your side (that turn is its entrance: no flick; spawning it mid-flick let the flick that burst the stomach knock it off at once). It is the only enemy and takes the boss's flicks: 1 per turn, 2 at Boss Upgrades (`BossData.phase_two_flicks`, `AscensionConfig.slugger_extra_flicks`). **Win: knock Lil' Slugger off the table** (the fight only ends then). The burst stomach and the limp hands are kept as SOLID scenery (they still block shots like walls; chosen over removing them so the arena does not change under the fight). AI: `EnemyAI._best_slugger_sweep` simulates each flick (24 directions x 3 powers) with the body's slide and the bat's spin, scores every player figure the bat passes (more when its speed would carry it off the table) and penalises its own body leaving the table; it competes with the normal straight shots. Rewind across the burst puts phase 1 back (stomach whole with its hits, hands working, no Slugger). Combat state is not saved, so quitting replays the fight from phase 1. |
Each act picks one of its three bosses at random at run start (no repeats). Boss accuracy is 0.7-0.98 (data), scaled by act only from Ascension 3. "Boss body" tag (Wall pieces, Trangle, Skull-o-tron core, Slime large, Mad Creator): when a Bummer takes one over, its shot must never go off the table.

---

## 8. Enemy AI (`enemy_ai.gd`; every number is an @export on the EnemyAI node)
- **Candidate shots**: for every enemy x every player figure: angle offsets (-10, -5, 0, 5, 10 degrees) x power levels (0.2-0.6 of reference speed 2400 x the figure's power). Shots are shape-cast against figures and arena bodies; walls and pins block; floor patches, Juicer trails, magnet zones and Magnets bend the path (simulated in 0.08 s steps).
- **Prediction**: elastic collision along the line of centres (masses, bounce, knockback multipliers, auras, zones, shell damage), then the slide (damping) vs the distance to the table edge gives a knock-off chance (ramps 70-120% of the way).
- **Score of an attack on a player figure** = 100 (hit) + 100 x knock-off chance + 60 x push toward the edge, minus 300 x chance the shooter itself leaves the table (also x miss chance), minus 20 x power (lowest power that still works wins). Hitting an ally first is -150 unless it is lined up with a player figure behind it (then a chain value). Must beat 40 to count; otherwise a 180 px repositioning flick (away from edges, into auras) or a pass.
- **Ability awareness**: explosions (Bombo/Aggro-bom/Sneaky Bomber/Blastoid: pushed player figures score like hits, pushed allies cost), set-off chains, landmines (see Land Miner), Aggro-bom line-ups, Magnet curves, Pusher pushes, Duwall shell cracking (80 + 60 break, minus toughness), Shieldon wall breaking (+40), Alchemist zones (places its zone at turn start; avoids crossing player zones) and Doused targets, Engineer turrets (placed at combat start and every enemy turn on the best lane-covering spot; penalty for paths through player turret range), Pinhead pin bank shots, Eater (+150 for eating a smaller player figure, -180 for a friend unless it is The Collector's feeder), Energizer (+70 for hitting an ally), Bloodluster kill value x1.6 and bonus flicks, Speedo second shots (only if >=120), Bummer auras (avoid ending in one, -150 for flicking a figure inside one, +100 for shoving an ally out), Glue chains (+60 per extra player figure within 150 px), Blastoid shots (taken when better than its best flick), Crazy Man aura (stays inside), Ghost/Wings wrapping.
- **Bummer takeover**: the same search with inverted goals (a shot whose first hit is the Bummer is never allowed, aim error included; if nothing avoids it and hurts anyone, `_edge_exit_shot` flicks the figure straight off the nearest free edge) (+300 for its own figure leaving the table; hits on allies +120, kills +200); boss bodies instead get -2500 x leave chance and rewards for moving away from the Bummer.
- **Tiers**: regular fights (and regular enemies) depth 1; elite fights depth 2 (adds fine angles -7.5..7.5 and powers .25-.55); boss fights depth 3 (adds wide angles +-20/30/45 and powers 0.7/0.8). Combo bonuses (blasts, chains, bank shots) x1 / x1.5 / x2. Thinking budget 700 ms per decision.
- **Aim error**: random within `accuracy`-scaled max 20 degrees (accuracy 1 = perfect).
- **Not modelled**: Crazy Man's bounce boost, Splitter minis' weaker hits, Juicer trails of its own side (ignored), arm sweeps of Skull-o-tron, Trangle's spin.

---

## 9. Ascension (0-14, data-driven)
The level list is `AscensionConfig.level_names` / `level_descriptions` (`max_level` = list size - 1, no cap in code; each system reads its level number from the "Level numbers" exports, e.g. `level_upgraded`). Selector on New Run (a scrolling grid); highest unlocked level saved in `user://ascension.json` (version 4: an older file's levels are shifted on load, see Migration); winning at the highest unlocked level unlocks the next. Level shown in the top bar ("A3"), saved with the run, recorded in run history, per-level win stats in Run History. Every number is in `resources/ascension_config.tres`.

### Base-game helpers (removed at level 4, No Training Wheels)
- EXTRA STARTING GRUNT: a run below level 4 starts with `RunConfig.deck_size` 4 + `AscensionConfig.extra_start_grunts` 1 = 5 Grunts (`start_new_run`). In-progress saves keep their deck.
- RESET BUTTON: once per run, in a real combat, a circular-arrow tile (`UiIcons.Glyph.RESET`, `TopBar`, right side just under the bar; grey when used, hidden at level 4+ and in the sandbox) restarts the fight after a confirm ("Reset this fight? You can only do this once per run."). `Main._ready` calls `RunManager.take_combat_snapshot()` (every script variable of RunManager except `combat`, the snapshot itself, `reset_used`, `config` and the counter pop stamps, arrays / dictionaries deep copied); `reset_combat()` puts them back (money, powers, relics, equipment storage, deck, growth, Upgradler counters, team bonuses, the lineup / arena / node, `in_second_boss`...) and the scene reloads; `resuming_snapshot` stops the reloaded fight from taking a new snapshot, so the FIRST snapshot is kept. Works in boss fights (Double Boss: the current boss). `reset_used` is saved (`RunSave`, and patched into the save file at once so quitting does not give it back). Random in-fight rolls made after the snapshot (Lucky Dip item, XP Gamble) are re-rolled; the lineup, arena and positions are the same. Test `tools/reset_test.gd`.

### Ascension 0 baseline (flat)
4 enemies per regular combat in every act; no act stat multiplier (bosses too); no random enemy finishes/equipment/upgrades; elites: no stat boost, no guaranteed gear, no enemy relic. Still present at level 0: encounter and elite pools, AI depth by tier, boss rules and back walls, the player reward curve (3/2/1 choices, bonus items), event penalties, encounter-FORCED gear (The Setup's Skull, Mirror Match copies of your gear), the act 3 elite "pick 1 of 3 relics" reward.

### Levels (each includes all lower ones)
| Lvl | Name | Effect |
|---|---|---|
| 1 | Geared Enemies | Regular enemies roll gear: finishes and equipment only (act 2: 25% finish, 15% equipment; act 3: 50% / 35%); elites and bosses roll at the next act's rates. No upgrade tiers. |
| 2 | Harsher Events | A lost minigame gives BOTH penalties: extra Grunt AND gear on an enemy. |
| 3 | Rising Threat | Act multipliers return: accuracy x1.05/1.1, flick power x1.1/1.2, mass x1.1/1.25 (acts 2/3); bosses accuracy x1.05/1.1, power x1.1/1.2, mass x1.15/1.3; regular combats 4/5/6 enemies. |
| 4 | No Training Wheels | Removes the base game's two helpers: no Reset button and no extra starting Grunt (the run starts with 4 Grunts instead of 5). |
| 5 | Leaner Economy | Shop prices x1.5 (rounded up). |
| 6 | Upgraded Enemies | Enemies with an upgrade tree roll tier 1 on one path (random among combat paths): regular enemies 15% / 30% / 45% by act (`enemy_tier1_chance`). Elites' and bosses' figures use the next act's rates and can reach tier 2 (`elite_tier2_chance` 0 / 25% / 50% of those that rolled, by the shifted act). Figures without a tree (most bosses, summons) get none; no tier 3. Upgrade pips on enemies are bigger with a dark backing. |
| 7 | Hardened Elites | Bomb Duo's bodies carry tier 3 upgrades (Fuse: 2-hit fuse; Multi-Mine: Minefield); Nunchucks flick x1.15 harder and their rope is x1.25 stronger; elite enemies get the EliteConfig stat boost (x1.05 mass/power/accuracy in act 1, 1.0 later) and, in acts 2-3, one guaranteed role-fitting item each (50% equipment / 50% finish). Act 1 elites get no gear. |
| 8 | Fewer Offers | Figure choices capped per act: 3 / 2 / 1 (`AscensionConfig.max_figure_choices_by_act`; regular, elite and boss picks; Trophy Case still adds one); chance drops halved. |
| 9 | Light Pockets | You have 1 fewer power slot (`RunManager.power_slot_count()`). |
| 10 | Elite Relics | Elites carry one enemy relic in every act (random from the 7-relic enemy pool); shown in the banner and a red line under the top bar. Act 3 maps also have about twice as many elites (`AscensionConfig.act3_elite_chance_multiplier` 2.0) and on about half of them (`act3_elite_row_chance` 0.5) one whole row (column 3, 4 or 5, never the chest row) is all elites, so every path fights at least one (`ActMap.elite_row`; that row is kept free of shops and events, so such maps can have at most 2 of each). Test `tools/map_elites_test.gd`. |
| 11 | Boss Upgrades | The Wall creeps x1.5 faster; Sniper Squad 7 snipers; Trangle spin x1.5 and 3 flicks/turn; Slime splits into 3 at both sizes; Skull-o-tron 4 arms; Mad Creator's Grunt space summons a Bombo; Slippery Jim starts with 7 stacks; the Expandler's glass needs 4 hits a panel; Fat Man needs 6 hits. |
| 12 | Bigger Squads | +1 enemy in every regular combat (on top of Level 3's 4/5/6). |
| 13 | Double Boss | After the act 3 boss you fight the other act 3 boss immediately (no rewards between). Winning both wins the run. |
| 14 | Rough Terrain | Harder arenas: act 1 uses act 2's arena odds (30/45/25), act 2 act 3's (33/34/33), act 3 20/40/40. The first two combats are Easy or Medium (60/40) instead of always Easy. |

Migration (`AscensionProgress.migrate_level(level, from_version)`, `VERSION` 4; version 4 inserted No Training Wheels as level 4, so a version 3 save's level 4+ shifts up by one, `SHIFT_FROM` {1: 5, 2: 8, 3: 4}; history entries saved under version 3 show the old names, `RunHistory.LEGACY_NAMES_V3`): saved unlock progress and in-progress runs saved before level 5 was inserted (no version) shift 5+ up by one, and ones saved under version 2 (before Light Pockets) shift 8+ up by one. Run history entries keep their stored number; older entries (no `asc_version`, or version 2 at level 8+) display the old name ("Ascension 6 (old: Fewer Offers)") and are counted apart in the per-level stats.

---

## 10. Events and minigames
Events sit on map nodes (1-3 per act); each event appears once per run until all have been seen. All use the shared top bar. The pool has 12 events (Wild Card and Two for One added 2026-12-20; The Duelist and Recycler were removed 2026-12-19; `EventData.acts` limits Trade-in and The Hat Man to act 2) (every number is in `resources/minigame_config.tres`, `MinigameConfig`). THE GAMER offers 3 of the 4 old games (Bocce, Curling, Bowling, Mini-Golf, `RunConfig.gamer_games`; they are no longer events of their own): a WIN gives $6 + an Upgrade step + a finish (you pick the figures on the reward screen); a LOSS sets the minigame penalty (the next combat gets +1 Grunt OR one enemy gets compatible gear; Ascension 2: both; the fight then pays +$5, an extra item AND an extra Upgrade step, `RewardConfig.harder_fight_extra_upgrade`); a tie gives nothing.
| Event | What it is |
|---|---|
| The Trader | Three trades: LOW give a power or an unequipped equipment item for a different random one; MEDIUM give a figure for a random Common/Uncommon figure (shown first); HIGH pay $6 and give 1 figure (get an Uncommon) or 2 (get a Rare) for a figure that comes with a fitting finish, an Upgrade step (pick the first tier afterwards) or item. Deck never below 1 figure. |
| The Gamer | Offers 3 random games of the four below; pick one (win / loss rules above). |
| The Finisher | Offers 3 different random finishes that fit at least one figure of the deck; pick one, then the figure (its old finish is replaced), or leave. |
| Gear Man | Offers 3 random equipment items (that fit at least one figure); pick one and a figure: it is attached PERMANENTLY (`RunManager.attach_permanent`, `deck_locked`): no unequip, swap or replace in the Inventory (Costume Change included), lost only if the figure is replaced or removed; the figure's old unlocked item goes to storage; a figure with a permanent item cannot get another from Gear Man. A small lock is drawn on the item badge (table, deck strip). |
| Punching Bag | Pick ONE figure from the roster (upgrades, finish, equipment apply) and flick once at a heavy bag (radius 95, mass 12) held in the middle by a spring (`spring_strength` 16, `spring_damping` 5). Score = the bag's peak momentum x `bag_grunt_score` (33.3) / `bag_grunt_momentum` (3573, measured with a full-power Grunt flick from the bottom): a full Grunt hit about 33, three about 100. A strength meter fills to the score. Cumulative prizes: 25 equipment, 50 + a power, 75 + a finish, 100 + an Upgrade; under 25 nothing; no penalty. |
| Cup Toss | One flick of a ball (radius 24, mass 1) on an open table with three cups (radius 60): near = a power, middle = equipment, far = a relic (never Boss rarity); the ball must come to rest inside a cup; a miss gives $3. No penalty. |
| Vending Machine | Pay for a random power (only with a free slot), equipment item or finish (equal odds; a finish asks which figure). First buy $4, each later buy $2 more; every buy has a 15% chance (`vending_jam_chance`) to jam: money gone, nothing out. Buy as often as you like. |
| Trade-in (act 2 only) | Give up ONE deck slot (the team stays one smaller for the rest of the run; works with Extra Pocket) for 3 Upgrade steps that you place yourself (all on one figure or spread out, normal path rules). Because every slot holds a figure you first choose the figure to let go (its equipment goes to storage, finish and upgrades are lost). Not offered at 3 figures or fewer (`MinigameConfig.trade_in_min_deck`, `trade_in_upgrades`). |
| The Hat Man (act 2 only) | A stranger in a fedora: take $5 (`hat_man_money`) or meet him (`RunManager.hat_man` = 1). See "The Hat Man" below. Not offered again once met. |
| King of the Hill | A marked zone (radius 230) in the middle of an open table. Pick 3 figures (all of them if the deck has 3 or fewer): they start in the zone. Enemy turn 1 (2 Grunts), your flick (tap a figure, then drag), enemy turn 2 (3 Grunts), your flick, enemy turn 3 (4 Grunts); the Grunts arrive from all around and each flicks at your nearest figure. After the third enemy turn: 1 figure in the zone = $5, 2 = + equipment, 3 = + a finish. Nothing is lost from the deck; no penalty. |
| Bocce (Gamer) | 3 Grunts each (3.5x heavier, bounce 0.1), a real flicked jack (radius 24, mass 0.4), coin flip for first throw, closest Grunt to the jack wins. AI opponent. |
| Curling (Gamer) | 2 Banana Peel Grunts each slid at a ring target near the top (rings 250/175/100/35); closest to centre wins. |
| Bowling (Gamer) | 10 pins (4-3-2-1), 3 rounds of 2 flicks each side with a 1.6x heavy ball; most pins wins; a tie goes to the player. |
| Mini-Golf (Gamer) | One ball each (radius 24, mass 0.6, power 0.5) on a random course (Serpentine, Pinball Alley, The Hook), up to 6 strokes each, alternate; first ball in the hole (radius 36, slower than 450 px/s) wins, else nearest. The AI simulates strokes (bank shots included). |
The opponent in the versus games flicks with aim and power error (accuracy 0.6 / golf 0.7).

---

## 11. Menus and screens
- **Main menu**: Continue (if a save exists), New Run (confirm if it would replace a save) -> Ascension selector (unlocked levels, description, stacked summary, Start), Compendium, Run History, Settings (game/menu sound sliders, mute).
- **Map**: scrolling act map, tap a glowing next node; shows a "next fight will be harder" warning when a minigame penalty is set; Autosaves each time it opens.
- **Top bar** (map, combat, shop, reward, event screens): Map button, Inventory button, sound button, "Act n/3  Row r  An", money.
- **Map overlay** (top bar): view-only map with your position and tap-for-description; Close returns.
- **Inventory** (top bar, full screen): roster along the bottom in deck order (tap = full details; drag to reorder outside combat), details box above it, tabs Equipment (drag an item onto a figure to equip, tap an equipped item's badge, drag the badge up or down off its figure, or press the Unequip button to store it; a refused unequip (permanent Gear Man item, combat lock without Costume Change / not your turn) says why in the note line), Powers (Discard with confirm, works in combat), Relics (read-only). In combat reordering is locked, and equipping too unless you hold Costume Change (then on your own idle turn). Header has Main menu and Close.
- **Combat**: board, deck strip, turn label, power bar (3 slots), enemy relic line if any, banner (encounter, arena, penalty). Win/loss panel.
- **Reward screen**: steps one at a time (figures draft -> which figure to replace on a deck strip, relics, power, equipment, finish, upgrade), each skippable; lucky drops get a flourish.
- **Shop**, **Trader/minigame event screens** as above; "which figure?" picker uses the deck strip (tap a slot then confirm).
- **Run History**: overall stats, per-Ascension wins, figure stats (most picked / win rate), runs newest first (tap to expand deck, relics, picks).
- **Compendium**: tabs Figures / Relics / Equipment / Powers / Finishes (each entry: icon, name, rarity where it has one, full description; an entry unlocks once met in a run: owned, offered in a reward or a shop (`RunHistory.mark_item_seen`, key `item:<path>`); unseen = dark silhouette). Figures tab: Grunt + every draftable figure by rarity, then a Bosses section (all nine; a boss unlocks when fought, older saves count a boss whose first body was met; tap for its page: picture, description, bodies' text); unseen entries are silhouettes; figure page with a "3D model viewer (coming soon)" placeholder and stats: size (radius), mass, flick power, bounce, knockback taken and every knockback number on its ability (`FigurePage.knockback_lines`, e.g. Powerhouse: Enemy knockback multiplier x2). FIGURE DEMOS: the figure page and the Inventory figure details show a looping live demo (see section "Figure demos" below).
- Run saving: autosave on map open; Quit-in-node restarts that node identically (seeded). Combat state and rewards are not saved.

---

## 12. Known bugs, rough edges and differences from prompts

### Differences from what a prompt asked (kept as coded)
- **Pinball Wizard arena**: prompt said "corner-walls layout"; implemented Corner Posts (6 wall segments at the corners). If Open Corners was meant, it is a one-line change in `pinball_wizard.tres`.
- **Ascension 5**: prompt said "fitting gear on every enemy"; act 1 elites get the stat boost but NO gear (EliteConfig `guaranteed_gear` = [false, true, true], from the earlier elite-scaling design).
- **Ascension 0 enemy count**: hand-made encounters with 5 figures (Fireworks, Fortress, Demolition Crew) are trimmed from the end at Ascension 0-2, so their last entry (Magnet / Sneaky Bomber / a Powerhouse) is missing there.
- **Encounter-forced gear stays at Ascension 0** (The Setup's Skull, Mirror Match's copies): treated as encounter design, not random enemy gear.
- **Shops/events start in the 4th row**, not the 3rd (the 3rd row is the chest row).
- **Top bar**: includes a sound button (not in the prompt) and no relic icons (relics live in the Inventory only; there is no relic display during combat).
- **Map screen**: the old "Equipment (N)" button was removed (Inventory replaces it); `equip.tscn` still exists but is unlinked. The old testing-only Upgrades screen and `show_upgrade_screen` toggle were removed.
- **Ascension 10** does not save state between the two bosses: quitting during the second boss and continuing replays the first boss.
- **Run info "Main menu" button** moved from the old overlay into the Inventory header.

### Upgrade trees: interpretations and gaps (2026-11-08)
- Tier effects are cumulative; "x%" changes compound (Blastoid Nuke: power x1.25 then x1.5 then x1.5, radius x0.5 then x0.8). Absolute values ("from +20%") are set, not added.
- Firecracker was removed (Land Miner took its place; saved runs convert it, dropping its upgrades). Enemy explosions push every figure, their own side included.
- Cha-ching: Extra Option = +1 figure choice on the next regular reward screen if it survived; Big Bounty / Bounty Hunter set the knock-off bonus to $4 / $3 (base $1 plus the listed amount); Discount Card is a run modifier while it is in the deck.
- Magnet: Repel Pulse is an instant outward shove (650 px/s at the magnet, fading to half at the edge of its pull range). Fixed 2026-11-24: after the Magnet is flicked, a tap ANYWHERE while it moves (> `pulse_min_speed` 80 px/s, its side's turn) fires it (once per combat, once per turn with tier 3); a ring on the Magnet shows the pulse is available (bright, pulsing "TAP" while it can fire) and an expanding ring shows the shove.
- Piggy Bank: Hoard's Strong Savings scales flick power by half of the (soft-capped) scale gained; Spender's Strong Wallet (tier 3) uses the raw money growth with no cap (`flick_uncapped`; mass and size keep the cap); Receipts / Big Spender count the share of the money spent this run (`RunManager.money_spent`, saved).
- Splitter Re-Split: a mini splits into 2 smaller minis (80% size) on its first impact after a flick. Juicer Big Splash makes the splash ring 50% wider. Pinhead Two Pins: 2 per turn and 2 on the table; Lasting Pins stay through cycle resets (up to 4); Wet Pins use the normal Alchemist Douse; Bomb Pins: radius 180, force 800, once per pin.
- Ghost: Wrap Gift gives one wrap to every ally the Ghost overlaps during its flick; Teleport is once per turn (tap an empty spot). Energizer: Instant Recharge and Bloodluster Pack Hunter queue a bonus flick that only the player side gets (`Main.grant_bonus_flick`); enemy Energizers just recharge. Stun is "can't flick for a round".
- Enemy AI: it uses Magnet push / implode and Ghost teleport at the start of its turn (simple rules in `ai_wants_tap` / `ai_tap_point`), plans with `get_flick_power_multiplier` (Speedo, Piggy, Ghost, Aggro Rage...) and extra flicks, and sprays/tosses as before. It does NOT model: Rally Edge Guard's inward nudges, Energizer / Bloodluster bonus flicks, Pinhead pin explosions, Engineer rockets, Ghost Wrap Gift.
- Bonus items after combats can no longer roll a finish (the old "upgrade_item" gave a finish or an upgrade); finishes still come from the shop, bosses, elites and chance drops.

### Inconsistencies and rough edges
- Static descriptions do not mention Ascension changes (Slime "two", Skull-o-tron "three arms", Trangle "twice a turn", Sniper "Five").
- `DifficultyConfig.elite_*` multipliers and `elite_extra_flicks` only apply to the random fallback elite lineup (used only if an act has no elite encounter), so they are effectively unused.
- `RunConfig.enemy_gear` and `AscensionConfig.gear` point at the same resource; the code now reads `AscensionConfig.gear` (fixed in the audit; before it read `RunConfig.enemy_gear`).
- AI does not know Splitter minis hit softer, Trangle's spin, or Skull-o-tron arm sweeps (it treats bosses as circles).
- Drag-and-drop equipping in the Inventory uses Godot's built-in GUI drag (mouse events, also emulated from touch). Tested headless and in screenshots only; not verified with a real finger on a phone.
- Placeholder art/audio: coloured discs with letters and procedural icons, synthesized .wav files, 3D viewer slot empty, Settings has Music and Sound effects sliders.
- Compendium does not list non-draftable enemies (Swarmling, Sniper, boss pieces); bosses and elite encounters (shown by their display figure; Nunchucks, Bomb Duo...) have their own sections.
- Fat Man: a Bomb Drop / power explosion counts like any player explosion (each blast counts; no per-flick cap); Rewind during Fat Man's fight puts fresh copies of figures back, so a held figure is replaced by an unheld copy. In the sandbox other enemies placed next to Fat Man never flick (his action is the whole enemy turn). The balance sims' PlayerBot shoots at the stomach for him (`_fat_man_shot`).

### Not implemented (asked for earlier, not present)
- Nothing outstanding that a prompt asked for is known to be missing. Open design questions: whether Open Corners should be the Pinball Wizard arena; whether Ascension 5 act 1 elites should get gear; whether trimmed 5-figure encounters should be redesigned for 4.


## Equipping in the Inventory (drag, tap, refusals)
Three ways to equip, all through `InventoryScreen._try_equip(slot, item)`: DRAG an item tile onto the roster (the whole height of a slot is the drop target and the slot under the finger lights up: green = it will work, red = it will not), or TAP the item (it gets a bright border; the note line says what to do) and then TAP a figure (tap the item again or empty space to cancel); tapping a slot's item badge while an item is picked replaces that item (the old one goes to storage). Drops are ALWAYS delivered (`DeckStrip._can_drop_data` accepts any equipment drop), so a refused equip shows a message instead of Godot's silent no-drop cursor: "Equipment is locked during a fight (the Costume Change relic would allow it on your own turn)", "Wait for your own turn: equipment can only change then (Costume Change)", "X is permanently attached to Y and can't be replaced" (Gear Man). Every refusal is also logged as `[equip] ...`. The checks run at drop time (`_equip_block_reason`), not when the screen was opened, so a state that changed meanwhile (Costume Change on / off turn) cannot leave a stale lock. The item pages are scroll containers with `scroll_deadzone` 90 so a finger drag from an item starts a drag, not a scroll. Test: `tools/equip_test.gd` (real mouse and touch event drags through `Input.parse_input_event`, the tap route, a Gear Man item, combat with and without Costume Change).

- TAP / HOLD HINTS (2026-12-13): `FigureAbility.get_hint(figure)` (selected, idle: Alchemist "Tap to place puddle", Cluster "Tap to launch clustling", Pinhead "Tap to place pin", Engineer "Tap to place turret", Blastoid "Tap to fire rocket", Spitter "Hold to spray", Ghost with Teleport "Tap to teleport") and `get_moving_hint` (while moving: Wikka Wat "Tap to reverse", Magnet Repel Pulse "Tap to pulse"); the wording is a `hint_text` @export on each ability. `Main._compute_hint()` (every `_process`) feeds `ui.set_hint`: a 66 px default-font label on a rounded dark backing above the skip button and power bar; bonus flicks show "Flick again, or Skip". It hides once the ability is used or unavailable. Test: `tools/hints_test.gd`.

## Figure demos (Compendium page and Inventory details)
A `DemoView` (`scripts/demo/demo_view.gd`) shows a short looping LIVE demo of a figure: a small SubViewport with its own physics world runs the real figures, abilities and physics (`DemoStage`), driven by a data-driven `DemoScript` (`resources/demos/<figure file name>.tres`: table size, `DemoPlacement`s = who stands where and on which side, `DemoAction`s = timed FLICK / TAP / TAP_SELF / SPRAY_START / SPRAY_END / REVERSE, `loop_seconds` 4-6, a caption). A FLICK with power 0 is automatic: it arrives at its target with `arrive_speed`. Every loop ends with a quick fade and a fresh stage (all state resets). Rules: one demo at a time, muted (`AudioManager.demo_muted`), the stage is freed when the view is hidden or the Inventory closes, and nothing plays during a real fight (the Inventory shows a note) because figures are found through tree-wide groups and the stage registers itself as `RunManager.combat`. The Compendium page has Base / Path A tier 3 / Path B tier 3 buttons (`show_preview_buttons`, `show_figure(data, Vector2i(path, tier))`); the Inventory plays the selected figure with the upgrades it owns. Own demos (23 files): Aggro-bom, Absorber, Alchemist, Blastoid, Bloodluster, Bombo, Bumper, Cluster, Eater, Energizer, Engineer, Ghost, Juicer, Land Miner, Magnet, Pinhead, Pusher, Rally, Shieldon Ooper, Sneaky Bomber, Speedo, Spitter, Wikka Wat. GENERIC FALLBACK (the figure flicks into 2 Grunts, `DemoLibrary.fallback()`): Duwall, Powerhouse, Crazy Man, Cha-ching, Glue Guy, Splitter, Piggy Bank, Bummer. To add or change a demo: edit / add the .tres. Test: `tools/demo_test.gd` (every figure's loop runs without errors, restarts, stops when hidden; page, Inventory and fight cases).

## Sandbox mode

Main menu > Sandbox: the real combat scene for fun and playtesting; never touches run saves, unlocks, run history or the Compendium and never ends (no rewards). LAYOUT (2026-12-10): the old big setup sheet is gone. Above the combat bar there is a compact toolbar (about 150 px: a one-line status, an Edit/Play switch and six menu buttons: Arena, Add, Figure, Fights, Items, Play). Each button opens ONE small drawer above the toolbar (title, Close X, scrolling content, at most 34% of the screen high, sized to its content; opening another one replaces it; pressing the same button or tapping the board closes it, and the board tap still places / moves / flicks). Drawers: Arena (all layouts in 3 columns, Auto, Boss field), Add (Player / Enemy side, every figure in 3 columns; picking one closes the drawer and arms placement: tap the board or deck), Figure (opens by itself when you tap a figure in Edit mode: Delete, Upgrade path/tier, Finish, Equipment), Fights (sub-pages Play: Act 1-3, Ascension and every regular / easy / elite encounter; Bosses; Save: the encounter form; Load: load any encounter for editing and Delete saved ones with a two-tap confirm), Items (player / enemy relics, player powers; Apply), Play (AI on/off, Free flick, Pause / Resume, Step, Reset, Clear, Main menu). Edit mode: tap select, drag move. AI off: you flick one enemy figure after each of your flicks. Free flick: any figure any time, no turns. Pause/Step freeze and advance 0.1 s. Lineup figures (boss/encounter) can be moved or deleted live but not gear-edited (use Fights > Load to turn an encounter into editable figures) and return on Reset; powers are player-only. Screenshots at the Pixel 10 and a small phone: `docs/sandbox_ui/`. Tested by `tools/sandbox_test.gd` and `tools/sandbox_ui_test.gd`; screenshots with `tools/shot_tool.gd` under xvfb.


### Encounter export (Save tab)

The Fights drawer's **Save** page has the form. Name, Act (1-3), Type (Regular / Easy pool / Elite), enemy flicks per turn (1-5), who goes first, and whether the arena is Fixed (the one picked in the Arena tab; "none picked" = random) or Random by difficulty. **Save encounter** writes an `EncounterData` (`EncounterStore.save`) with every ENEMY figure alive on the board: type, exact board-space position (world minus `board_rect.position`), upgrade path and tier, finish, equipment, plus any boosts a loaded encounter carried (mass / power / size...). Player figures are ignored. A name that already exists turns the button into **Overwrite "name"** (the old one leaves its pool, the new one goes into the chosen Type; flags the sandbox cannot show, such as `fill_with_grunts`, `back_wall`, `extra_arenas`, are kept from the old encounter). Regular and easy fights are topped up with Grunts or trimmed to the act's enemy count (4 at Ascension 0) when played, elites keep exactly what was placed.
- On a device: `user://encounters/<slug>.tres` plus `<slug>.txt` (the paste block: instructions for Claude Code, a summary, then the full .tres); `EncounterStore.merge_user` loads them into the pools at every start (RunManager._ready) and they replace a repo encounter of the same name on that device. The tab shows the text in a box with a Copy button (clipboard).
- In the editor (desktop, `OS.has_feature("editor")`): the .tres goes to `res://resources/encounters/saved/<slug>.tres` (or over the existing repo file) and `res://resources/run_config.tres` is patched (`patch_config_text`: an `ext_resource` line and the id in the right pool array, removed from the other pools), so it is ready to commit; add the CHANGELOG line.
- **Load encounter** (Fights > Load, any encounter in any pool; saved ones also have Delete: file and pool entry removed, and in the editor its run_config.tres line): the encounter is spawned, then its enemies become editable sandbox entries (drag in Edit mode, gear in Figures, delete) and the form is filled from it; Save with the same name = Overwrite. Loading flattens random start spots and random position choices into the positions they happened to get. Saved encounters also appear in the Fights tab (which now lists the easy pool too).
- Test: `tools/encounter_save_test.gd` (writes only to `user://test_encounters`).

## Balance sims (tools only, `tools/balance/`)

Headless simulations that play the game as it is and write `BALANCE_REPORT.md` plus CSVs in `tools/balance/data/`. Nothing in the game uses them (`tools/balance/*` is excluded from the Android and Web exports) and they change no balance value. One command: `python3 tools/balance/run_sims.py` (options at the top of that file: `--sims 1,2,3,4`, `--fights N`, `--runs-a0`, `--runs-a5`, `--jobs`, `--filter`, `--policy`, `--mode`, `--report-only`, `--check-ai`, `--check-speed N`).
- PlayerBot (`player_bot.gd`): plays the player side with `EnemyAI.choose_flick` mirrored for the player (the AI now reads the opposing team from the shooter: `_foe`; two sim-only exports `accuracy_override` (-1 = off) and `tier_override` (0 = off) sit in the EnemyAI "Balance sims" group, the bot sets them around its own calls). Elite search depth, accuracy 0.85 by default. It flicks through the real touch functions, uses Blastoid / Cluster taps, Spitter sprays, Pinhead pins, Engineer turrets, Alchemist zones, tap abilities and bonus flicks, and the powers Extra Turn, Super Flick, Bomb Drop, Freeze Ray, Shrink Ray and Rewind.
- Run policy (`bot_policy.gd`, swappable with `--policy`, example `policy_random.gd`): prefer rarity, prefer upgrading figures it owns, no second copy of an economy figure, buy relics when affordable, random paths; events are skipped.
- Sims: 1 figure + 3 Grunts vs each act's regular encounters; 2 each figure at tier 3 of each path vs acts 2-3; 3 the five decks in `decks.json` vs every regular encounter, elite and boss; 4 full runs at Ascension 0 and 5.
- Safety: workers refuse to start unless user:// is a throw-away folder (`run_sims.py` sets XDG_DATA_HOME), so saves, unlocks and run history are never touched. Reproducible: fixed seeds, and the AI's 700 ms think budget is lifted in the sims (otherwise a result would depend on the machine's speed).
- Speed: `--fixed-fps 60` (the default mode) runs one physics step per frame as fast as the CPU goes; see the speed check in BALANCE_REPORT.md.
- After changing `enemy_ai.gd`: `python3 tools/balance/run_sims.py --check-ai` compares its shot choices on 60 fixed-seed positions with `tools/balance/ai_regression_baseline.json` (`--update-ai-baseline` after an intended change).


## Menu and table art (2026-12-10)

- `art/ui/`: `table_background.png` (the table surface in combat, sandbox, minigames: `TiledBackdrop.add_table_area` from `Board._ready` / `Minigame._ready`), `main_menu_background.png` + `menu_bar.png` (main menu), `main_menu_mockup_reference.png` (reference only, not exported).
- `TiledBackdrop` keeps the art at native width; extra height is filled by repeating a thin strip of the middle (table: 17 px strips from row 952, leftover rows cropped at the screen edges; menu: top-anchored, strips from row 1581 scaled <2%).
- Main menu: six `Button`s over `menu_bar.png` art (`BAR_LEFT` 487, `BAR_CENTERS`), Continue disabled + dimmed without a save. Each bar's LABEL sits ABOVE its bar (2026-12-21): a Doto Black pill (`label_font_size` 44, `label_gap` 8) in CARD color with an INK outline and INK text (readable on the art in night and day), centred over the bar; the Button's tap area covers pill + bar (`_layout_bar`, follows the pill's height). Sub pages (New Run confirm, Ascension, Settings, Save not found) show in a dark overlay panel.


## Title font (2026-12-10)

- Doto Black is the title font, set up once in `resources/ui_theme.tres` (project theme) as type variations `TitleLabel` / `TitleButton` (and `TitleLabelLight` = Doto Bold). `TitleStyle.label/button(node, size, max_width)` applies it and shrinks to fit (below 32 px: normal font). Titles only; body text, stats, top bar and small buttons stay on the default font. License: `art/fonts/OFL.txt`; credit on Settings > Credits.

## Reward changes (2026-12-13)

- EQUIPMENT RECEIVED (`EquipOffer`, `scripts/equip_offer.gd`; reward steps and chance drops, treasure fallback, Vending Machine, Trader low trade, shop purchase): shows the item tile and the roster as a `DeckStrip` above the buttons. Drag the tile onto a figure or tap it, then a figure, to equip at once (one item per figure, old item to storage, permanent items refuse). "Send to inventory" stores it, "Skip" discards it (in the shop the price is already paid). The Inventory screen is unchanged. Test: `tools/reward_changes_test.gd`.
- SKIP A FIGURE PICK: pays `RewardConfig.skip_figure_money` (2) + `skip_grunt_money` (2) per Grunt in the roster (`RunManager.skip_figure_bonus()`), shown on the button "Skip (+$N)".
- UPGRADE STEPS: no Skip while any figure can take one; the figure list greys out figures with no tiers left ("No upgrade tiers left"); the tier screen has Back (to the figure list) instead of Skip; if nobody can take one, the only button is Skip.

## Figure sprites (2026-12-13)

`FigureData.sprite` (`FigureSprite`: texture, `frame_size`, `circle_diameter`/`circle_offset`, `animations` of `SpriteAnimation`, rolling tunables) replaces the placeholder circle, highlight dot and label (`hide_label`). `Figure._refresh_sprite()` (end of `setup`, `transform_into`) adds a `FigureSpriteLayer` behind the figure; it follows the squash/pop through `Figure.body_transform()`. Rolling: rate follows speed, sprite turns to the travel direction, rolls on to the rest frame when slow, bounces briefly reverse it. Only Crazy Man has one. `FigureBadge` draws the rest frame. Format: SPRITES.md. Test: `tools/sprite_test.gd`.

## Music (2026-12-13)

`MusicManager` (autoload, `scripts/music_manager.gd`) plays all music; screens only report the STATE with `MusicManager.set_music_state(act, context)` (act 1-3, 0 on the main menu; context `MENU MAP COMBAT ELITE BOSS REWARD SHOP EVENT VICTORY DEFEAT`). Hooks: main menu (menu), map, combat (`Main._music_context`: boss / elite / combat; not in the sandbox), reward, shop, events and minigames (event), the end of a lost or final won run (defeat / victory). Data lives in `resources/music_config.tres` (`MusicConfig`, `scripts/music/`): `MusicTrack` (stream, BPM, beats per bar, dB, stem `layer_names`), `MusicRule` (act 0 = any, context "" = any, track id, `layer_volumes`, `fade_seconds`, `layer_fade_seconds`, `sync` NOW / NEXT_BEAT / NEXT_BAR), `MusicStinger` (stream, sync, `duck_db`), `context_stingers` (elite_start, boss_intro, victory, defeat) and `act_change_stinger`. The most specific rule wins (exact act 2 points, exact context 1, later rule on a tie); a state with no rule keeps the current music. A different track crossfades (equal power, `default_fade` 2 s; the first track fades in over `start_fade` 1.5 s); the same track with new `layer_volumes` (an AudioStreamSynchronized stem set; volumes are set on the stream resource in 4.3) fades the layers over `layer_fade`. `time_to_next(sync)` gives the wait to the next beat / bar from the playback position (tracks start at 0 and loop on the bar grid, output latency subtracted). Big explosions (`AudioManager.boom_duck_size`) and the fanfare duck the music (`sfx_duck_db` -4, hold 0.35 s, release 0.8 s).
Now: `flick_figures_amb_1.ogg` (125 BPM, cut after bar 113 = 216.96 s) for the menu and act 1, `track_2.ogg` (142 BPM, 104 bars) from act 2 on. Both Ogg Vorbis q5 with loop on in their `.import` files; the original MP3s are in `audio/music/source/` (a `.gdignore` folder, also in both export presets' `exclude_filter`); `tools/convert_music.sh` rebuilds the Oggs. No stinger files exist yet (the mechanism is tested with a synthetic one).
Volumes: Settings has a Music slider and a Sound effects slider (game and menu sounds together); the Music bus is created by `AudioManager` (`music_volume`, saved in `user://audio.cfg`), and mute (also the top bar's SND button) covers music too. Every `AudioStreamPlayer` uses `PLAYBACK_TYPE_STREAM`: on the web Godot's default sample playback decoded whole tracks into memory and ignored buses made in code (music and all sound effects were silent in the browser).
Web: `web/shell.html` remembers every AudioContext and resumes them on the first touchend / pointerup / click / keydown; on the web build `MusicManager` shows a "Tap to start" cover (`TapGate`, canvas layer 128) until the first finished tap, then unlocks audio and starts the music for the state asked so far. iPhone: web audio follows the ringer switch, so a phone on silent plays nothing. Tests: `tools/music_test.gd`.

- Run History: an expanded run has "Test team in sandbox" (`RunHistoryScreen._test_team`): see "Exact team copy" below.


## UI look (2026-12-13)

Ink (#0D0D0F) on paper (#E8EDF1) with one orange (#FF7A00). Theme and styles: `scripts/ui_style.gd`; `UiTheme` autoload (project-theme merge, short button texts uppercased); square `IconTile` buttons (back/close/map/bag/sound, relics, map nodes), pill text buttons (primary black, secondary outlined, disabled dashed), `RaritySeal` on figure cards, orange upgrade pips, black full-width hint bar and turn pill in combat. Behavior and layouts of all screens are unchanged.

Palettes (2026-12-13): NIGHT (default: #0F1114 / #EEF0F3 / cards #191C21) and DAY (#E8EDF1 / black / white), switched in Settings ("Night mode", saved `user://ui_mode.cfg`). Body font Space Grotesk (OFL, credited in Settings > Credits), Doto for titles. `FigureCard` grows to fit its wrapped text (name shrinks, picture capped at 200 px). Shop map nodes show a `$` glyph.


## Beta sprites and state art (2026-12-13)

Every figure has a `FigureSprite` (400 px frames, circle 231, smooth, 16-frame roll or one still frame; see the CHANGELOG entry). State pictures: `FigureSprite.state_textures` / `state_scales`, chosen by `FigureAbility.get_sprite_state(figure)` (Aggro-bom, Bloodluster, Piggy Bank, Spitter, Eater, Duwall) and shown only while the figure rests; `draw_sprite_overlay` draws on the picture (Count Downula's live countdown tile). Art: `art/figures/sprites/`, resources generated by `tools/make_sprite_resources.py`.


## Fat Man rhythm, names (2026-12-14)

- Fat Man alternates again: one enemy turn a hand grabs and holds a figure (it cannot be flicked, hit or pushed), the next turn he throws it (speed 3000, same scoring). A hit on the holding hand at >= 800 px/s drops it; the thrown figure still shoves deck figures.
- Names in the Compendium, figure page, equipment tiles and upgrade boxes go through `NameFit` and never wrap one letter per line (checked at 360x640 and 1080x2400).

## Equipment icons, Wall music, figure art (2026-12-17)

EQUIPMENT ICONS: `art/equipment/<icon_name>_icon_sheet.png` (768x256, 3 frames) per item, `EquipmentData.icon_name` names the strip. `EquipmentIcon` (`scripts/equipment_icon.gd`) draws a solid #2E3238 square (both palettes), the art inset 4%, frames every 0.4 s (shared clock, `frame_now()`), linear filter with mipmaps; `EquipmentIcon.make(item, side)` for a node, `draw_icon(canvas, item, rect)` for custom drawing. An item without a strip falls back to a letter tile (`label`, `color`). Shown in the Inventory (tiles, drag preview, details), deck strip and Run History badges (`FigureBadge.item/item2`), on figures in combat, `FigureCard.equipment` (reward, shop, equip offer, Gear Man, Trader), Compendium equipment tab and the sandbox picker. To add one: drop `<name>_icon_sheet.png` and set `icon_name`.

THE WALL MUSIC: `BossData.music_id` ("the_wall" on The Wall) makes `Main._music_context` return "boss:the_wall"; `MusicConfig.find_rule` scores boss-specific context 8, act 2, context 1 (plain "boss" rules still match "boss:x" at 1). Track `wall_boss_fight` 125 BPM, 184.32 s, `volume_db` +5.5, rule act 0. Stingers use the context before the colon.

FIGURE ART: every figure picture goes through `FigureSprite.draw_display` (rest frame + `draw_display_overlay` state art such as Count Downula's countdown); the placeholder disc is only for figures without art.

## Fat Man hands, Slime blasts, no repeat fights, card text (2026-12-18)

- FAT MAN HANDS ARE KILLABLE: each hand is a real heavy ENEMY figure (`fat_hand.tres`, `FatHandAbility`; a hit of a full-power Grunt moves one ~180 px, so about 2 hard hits push one off). `FatHand` (RefCounted) wraps it. Grab / throw work as before while a hand lives. A hand knocked off is gone for good and drops what it held where it was (clamped onto the table, "Dropped!"); with one hand left he fights on with it. Knocking off BOTH starts phase 2 at once (`FatMan.hands_lost` -> `Main._start_phase_two(true)`: banner "Fat Man loses his grip and falls back!", the stomach falls back and vanishes with its collision, `FatStomach.fall_back`); bursting the stomach still starts phase 2 too (limp hands and the burst stomach stay as inert scenery). Whichever comes first. Rewind restores hands (and what they held) and the stomach. Side effects: the two hands are in `Main._enemies` during phase 1 (`get_enemy_count()` includes them, e.g. Underdog), a knocked-off hand pays Cha-ching, hands spawn with no act scaling. The balance bot shoots a hand that holds a figure or sits within 320 px of a side edge, otherwise the stomach. Test: `tools/fat_hands_test.gd`.
- SLIME: any explosion that reaches a Large or Medium slime splits it (`SlimeAbility.on_exploded`, center from `Figure.last_blast_center`); grace (0.5 s) and half knockback for fresh pieces are unchanged, so one blast cannot split a piece twice. Boss Upgrades still splits into 3. Test: `tools/slime_test.gd`.
- BOMBO: Growing Explosion (Shrapnel tier 3) has no cap (`max_growth` removed): each explosion makes the next 10% stronger.
- NO FIGHT TWICE IN A ROW: `RunManager.last_fight_signature` (saved in the run save) is the sorted figures + boosts + forced gear of the last fight won (names do not matter, so Grunt-only encounters equal plain Grunts). `_build_lineup` re-rolls a combat or elite whose signature matches (up to 12 tries, rejected encounters are skipped by all pools). Covers pool refills, act changes, the easy start and elites. If an act has only one possible fight the repeat is accepted after the tries. Test: `tools/no_repeat_fight_test.gd` (300 simulated runs).
- CARD TEXT: `FigureCard` now DRAWS the text of plain cards itself (wrapped, vertically centred) instead of using the Button's autowrap, whose minimum height is computed from a near-zero width on the first layout pass (the stretched-card bug). The Button text stays set but invisible, `clip_text` on.

## Scaler, exact team copy, Compendium in a run (2026-12-18)

- SCALER (Uncommon, `scaler.tres`, `ScalerAbility`, label SC): Grunt stats but flick power 0.5. A KILL = an opposing figure knocked off during HIS flick, on his own side's turn (`Main._count_kill`, the Bloodluster attribution: direct and chain knock-offs, Eater and other force knock-offs too; kills made on the other side's turn never count; decoys do not). Each kill: flick power x`growth_rate` (1.05, compounding, no cap) and a popup "+5% POWER". State = `Figure.growth` {kills, power, mass, knock}; a deck Scaler writes it back to `RunManager.deck_scaler[slot]` on every gain (parallel to the deck, moves with the slot, a replacement starts at 0, saved in the run save, recorded in Run History and copied by the sandbox team copy). Two Scalers grow separately. An ENEMY Scaler keeps its growth only inside its combat (enemy-turn kills; it never touches the run).
- Upgrade tree: Snowball (A): Momentum `growth_rate` 1.10 from then on (earlier gains kept), Bulk Up `mass_per_kill` +5% of base mass flat, Heavy Hitter `knockback_per_kill` +5% flat. Team Player (B): Hype Man `hype_rate` x1.02 per kill by any OTHER team figure while he is on the table (`on_team_kill`), Lift Everyone +2% team flick power per own kill, Strength in Numbers +3% team knockback dealt per own kill. Team bonuses are run-wide flat values (`RunManager.team_power_bonus` / `team_knock_bonus`, saved, applied in `Figure.aura_flick_multiplier` as x(1+bonus) and in `_apply_dealt_bonus` to every PLAYER figure, recruits and Scaler himself, kept if he dies or leaves; enemies never get them). Shown: deck strip / Inventory details ("x1.34 flick power, +10% mass, 6 kills"), a "SCALER BONUS +x% power, +y% knockback" line in the Inventory note, the Compendium figure page ("Growth this run" while a run is open), and a green "x1.41" above him in combat. Rewind restores growth, team bonuses and the deck slot (snapshot keys `growth`, `deck_slot`, `team_power`, `team_knock`).
- New hooks on `FigureAbility`: `on_kill_made(figure, victim)`, `on_team_kill(figure, killer, victim)`, `get_ai_kill_bonus(figure)` (enemy AI adds `ai_kill_bonus` 60 x knock-off chance; the balance bot uses the same AI and the registry, so Scaler is in its draftable pool). Sprite: `scaler_roll_sheet.png` (roll_16, back number 2). Test: `tools/scaler_test.gd`.
- EXACT TEAM COPY (Run History > "Test team in sandbox"): `RunHistory.record_run` now stores per slot figure, finish, equipment, SECOND equipment (Two Handed), permanent-attachment lock, Battle Hardened bonus, upgrade [path, tier] and Scaler growth; per run the relics (paths), the power slots (`power_paths`, "" = empty slot, order kept), the Scaler team bonuses, Ascension, act, a run `number` and `exact: true`. `RunHistory.copy_quality(entry)`: "exact", "no_powers" (older, has upgrades / gear / relics but no powers, second items or growth) or "names" (oldest). The sandbox gets it all (`SandboxSetup.team_info`, `team_power_bonus`, entry keys `equipment2`, `locked`, `hardened`, `growth`; power slots keep their places as nulls). `TeamBanner` (top of the sandbox, tap to fold): "RUN #12 TEAM - EXACT COPY", "Won, Act 2/3, Ascension 3", relic icons and one icon per power slot (empty = grey "-"); partial copies say "PARTIAL COPY - this run was saved before upgrades were recorded" (names) or "... saved before powers and growth were recorded". The figures on the deck show their upgrade pips and gear like in a real combat. Old entries get their `number` from their place in the list. Test: `tools/history_sandbox_test.gd`.
- COMPENDIUM IN A RUN: a book button (`UiIcons.Glyph.BOOK`) next to Map and Inventory on the top bar -> `RunInfo.open_compendium()` builds the same Compendium scene as an overlay (`MenuScreen.overlay`: its Back calls `RunInfo.close_overlay()`), `RunInfo.is_open` pauses combat and minigame input like the Inventory, closing frees it and returns to exactly the same screen. Works on the map, in combat, rewards, shop and events; not in the sandbox (no run buttons there). The main menu entry stays.
- AI regression baseline updated (the new draftable figure changes the sampled positions; 5 positions already differed before this task).

## Balance changes (2026-12-19)

- FAT MAN HANDS: `fat_hand.tres` mass 5 -> 15 (3x heavier). Measured (`tools/fat_hands_test.gd`): a plain full-power Grunt flick shoves a hand ~130 px (it was ~180), a Super Flick (x3) from beside it knocks it off the table; grab, hold, throw and drop still pass (`tools/fat_throw_test.gd`).
- JET PACK / bonus flick expiry: an offered flick bonus that is skipped (Skip button or a tap) or still on offer when the turn ends expires: the figure becomes unflickable again (before, a skipped bonus left it flickable and it could flick again next turn) and `FigureAbility.on_bonus_expired(figure)` runs; Jet Pack uses it to spend its charge, so an unused extra flick is gone for the combat (`Main._expire_bonus_offer`, `_skip_bonus_flick`). Test case in `tools/bonus_flick_test.gd`.
- BOMBO Growing Explosion also makes each next explosion's radius 5% bigger (`radius_growth_per_explosion` 0.05, compounding, no cap, in the AI's `get_ai_blast` too). Test `tools/bombo_growth_test.gd`.
- SCALER Momentum: x1.10 per kill (was 1.07).
- SAFETY NET relic: Uncommon (was Rare).
- SHIELDON WALL HEALTH: see the Shieldon Ooper row. `ShieldWall.health` (0 = unbreakable), `hit_by`, `take_explosion`, group `shield_walls`; the Arena passes `props.health`. Wall Chain walls get the same health; Sturdy Wall only changes the nudge distance (40 px). ULTIMATE SHIELDON is built differently (its shield is segments of its own body, each with its own 6000 health that stays broken for the combat), so it is unchanged. Test `tools/shield_wall_break_test.gd`.

## The Hat Man, Trade-in, removed events (2026-12-19)

- REMOVED: The Duelist and Recycler (scenes, scripts, EventData files and MinigameConfig numbers are gone; nothing can roll them; saves that mention them just skip the missing event). Bruised (`deck_bruised`, `RunManager.bruise()`, `MinigameConfig.bruised_power`) stays only so old saves and the bandage look still work.
- EVENT ACTS: `EventData.acts` (1-based, empty = any act) and `unless_hat_man_met`; `RunManager._pick_event` filters on them.
- THE HAT MAN (`HatManEvent`, `resources/figures/hat_man.tres`, `HatManAbility`, `FigureData.neutral`): taking the $5 ends the event. Meeting him sets `RunManager.hat_man` = HAT_HOSTILE (saved in the run save as `hat_man`, reset by a new run). `RunManager.hat_man_role()`: "hostile" in REGULAR fights (COMBAT nodes only) of act 2; after act 2's boss `finish_rewards` flips the state to HAT_ALLY, and in act 3 he is an "ally" in regular fights AND elites; never in bosses, never in act 1, never before the event. `Main` spawns him (`_spawn_hat_man_for_fight`, banner "The Hat Man is here." / "The Hat Man fights at your side.") as an INDEPENDENT figure: `Main._hat_man` is in neither `_players` nor `_enemies` (so no win-count, no flicks, never an AI target; the hostile one has enemy-team physics, the ally player-team physics, both off the deck so every flick and shove hits him and the enemy AI can bump into him). Hostile spawns at the top of the board, ally at the bottom. Radius 62, mass 8, takes 0.5x knockback (heavy, not immovable), drawn by his roll sprite (`hat_man_roll_sheet.png`, back number 13). `HatManAbility`: knockback dealt x3 (`knockback_multiplier`, `Figure._apply_dealt_bonus` gives a `neutral` figure the bonus on EVERY figure he touches, either team) and one slow move per flick cycle: `Main.hat_man_move()` (called when a fight starts and from `_make_all_flickable()`, i.e. each new cycle) nudges him at `move_speed` 240 px/s (about 160-300 px of travel) toward the nearest opposing figure (hostile: the nearest player figure incl. deck; ally: the nearest enemy). A fall (`_knock_off_fallen_figures`) removes him with no kill, loss or reaction and he is back next fight. Rewind and the balance sims do not touch him. Compendium: a "Stranger" section (unlocks when met: `RunHistory.mark_seen`). Sandbox: `hat_man` is in the Add tab (Player side = ally, Enemy side = hostile; he is in neither side's list there either). Test `tools/hat_man_test.gd`.
- TRADE-IN: see the event table. Every deck slot always holds a figure, so the "team already at the new max" case is simply the normal case: you always choose the figure to let go first.
- Tests: `tools/events_test.gd` (Trade-in, Hat Man event, act filtering, removed events), `tools/hat_man_test.gd`. Test scripts load script classes with `load()` (see CLAUDE.md).


## Assassin, Homing Homer, Slippery Ball, Pull Aggro (2026-12-19)

- ASSASSIN (Common, `assassin_ability.gd`, label AS, back number 3): `on_hit` on his own side's turn stabs the first opposing figure (`Figure.apply_stab`). Stab state lives on the victim: `stab_stacks` [{rate, turns}], `stab_source`; `Main._tick_stabs(team)` runs at the start of EACH side's turn (player: `_start_player_turn` with `new_round`, enemy: `_run_enemy_turn`) and `Figure.tick_stab()` multiplies radius AND mass by (1 - rate) per stack (exponential), counts the turns down (-1 = no limit) and, below `min_radius` (15 px, @export), `Main.force_knock_off(figure, credit)` removes it and the kill goes straight to the stabber (`_count_kill(fallen, credit)`: `on_kill_made` / `on_team_kill`, so Scaler grows). Defaults (all @export on the ability): `stab_rate` 0.10, `boss_rate` 0.05, `stab_turns` 3. Visuals: red ring, dagger badge with the turns left (an infinity sign for Open Wound, "x2" for stacks) and cosmetic `BloodSpot` drops (26 px apart) while a stabbed figure moves. Works for either side.
- Immunity (`Figure.stab_immunity()`): 2 = never: neutral (Hat Man), `unique_enemy` (Count Downula, Ultimate Shieldon), decoys, `inert`, bodies without the circle shape (Skull-o-tron, Trangle, Cluster), non-boss `uneatable` figures (snipers, Slime pieces, Skull balls, Fat Man's hands). 1 = elites, `boss_unit` and `boss_body` figures (The Wall's pieces included since 2026-12-24: a piece that shrinks below the minimum size disappears and counts as knocked off): only with Big Game Hunter (5% a turn). Fat Man's stomach and other non-figure boss parts are not figures, so they are never stabbed. Everything else is stabbable.
- Tree Bleed: Bloodloss (`power_loss` 0.15 flick power lost per victim turn, compounding), Multi Stab (`multi_stab`), Killing Frenzy (`victim_knockback` 1.3, in `aura_knockback_multiplier`). Hunter: Big Game Hunter (`hits_bosses`), Repeated Assault (`stacking`: each stab adds a stack with its own rate and refreshes every stack's time), Open Wound (`unlimited`). Without Repeated Assault a stabbed figure cannot be stabbed again until the stab ends.
- HOMING HOMER (Common, `homing_homer_ability.gd`, label HH, number 4): `on_flicked` arms him; `on_physics_process` rotates his velocity toward `target_point` by at most `turn_rate_degrees` (150) per second (speed kept); steering ends at his first hit on an opposing figure and when he stops. New hooks `FigureAbility.steers_flight` / `steer_velocity` (pure; forwarded by `CombinedAbility`) are shared by the real physics, `EnemyAI._simulate_flight` (`_path_affected` is always true for him; wide aim offsets are tried while any steering figure is on the table) and the aim preview (`Main._steer_preview`, `AimLine.show_aim(..., path)`). Targets: the nearest alive opposing figure (no Hat Man, no decoys), or the marker.
- Tree Guided: Advanced Homing (`marker_enabled`: tap the board with him selected, a `point` tap ability that does not use the action, shown as a target marker, cleared when he stops; enemies never place one), Trick Shot (`distance_bonus` 0.3 knockback at `full_bonus_distance` 1000 px flown before his first hit), Unstoppable (`own_turn_knockback_taken` 0.5 on his side's turn). Douse Hunter: Fan of Dousing (`home_on_doused`, nearest doused figure, else nearest), Hitter (`doused_knockback` 0.2), Dousing Hater (0.5, replaces the 0.2).
- SLIPPERY BALL (Uncommon, `slippery_ball.tres`, uses `SlipperyAbility` with `stacks` 2, label SB, number 5): Slippery Jim's coat, now for either side: only hits from the OTHER side's figures during THEIR turn use a stack (`SlipperyAbility._foe_turn`), Jim behaves as before. Tree Slick (A): More Slippery (3), Even More Slippery (4), Sharing the Slip (`share_slip`: a teammate that touches him on any turn gets +1 Slippery stack once per combat, `Figure.grant_slippery`, a granted `SlipperyAbility` kept in `Figure._granted_effects` and rebuilt by `_rebuild_ability`). PATH B IS OPEN (not designed): the tree has no tiers there ("Coming soon"), so only Slick can be taken.
- PULL AGGRO (Rare equipment, `pull_aggro.tres`, `PullAggroEffect`, hook `FigureAbility.pulls_aggro`, `player_only`, label PA, icon_name `pull_aggro` with NO ART yet: the letter tile shows): `Main.aggro_filter(list)` keeps only the wearers while any alive PLAYER figure wears it. Used by `Main._targets()` (every AI flick, bonus flick, summon / Downula flick, turret and zone placement), `_wizard_curse_targets()` and Fat Man's grab / throw list. When no shot reaches the wearer the AI's existing reposition flick (which ends nearer the nearest target) walks toward it. Once the wearer is gone `_targets()` is the whole team again. Enemies never get it (player-only).
- All four are registry / pool driven: rewards, shop, Compendium, sandbox palette and the balance bot's figure pool include them. Sprites: `assassin`, `homing_homer`, `slippery_ball` roll sheets (numbers 3, 4, 5). Test: `tools/new_figures_test.gd`.

## Bugs and small changes (2026-12-20)

- CLUSTER / SPLITTER WITH GEAR: equipment wraps `figure.ability` in a `CombinedAbility`, so code that touched `spawned.ability.parent` (clustling) or `.knockback_dealt` (mini) failed with a script error on any geared piece: that was the "clustlings will not shoot" bug (Heirloom copies the item to each clustling). Rule: use `Figure.core_ability()` for the figure's own ability. `EquipmentData.copy_for_piece()` copies an item (merged Two Handed items too: a CombinedAbility keeps its halves in plain vars, so `duplicate(true)` lost them); used by Heirloom and Lil Warrior. `ClustlingAbility` asks `parent.core_ability()`.
- ASSASSIN (changed again 2026-12-20: once per FLICK, see the end of this file): the stab limit is once per TURN: `Main.side_turn_serial` (bumped by every real player turn and enemy turn, never by a bonus flick or an Extra Turn restart) is compared in `AssassinAbility.on_hit`; Multi Stab still has no limit. Repeated Assault: a small red badge with the stack count beside the dagger (hidden at 1 stack; the "x2" text is gone).
- EVIL WIZARD ARENA: the Gauntlet since 2026-12-21 (design change; `evil_wizard.tres` `arena`), checked over 25 seeds in `tools/wizard_turn_test.gd`, which also runs the start spot and every free spot against its walls.
- SHIELDON AI: hook `FigureAbility.ai_hunts_lone_target` (Shieldon Ooper, Ultimate Shieldon, forwarded by `CombinedAbility`). When the opposing side has exactly ONE figure alive (`EnemyAI._hunting_lone_target`): shots at it get `lone_target_bonus` (220), wall / shield position value is ignored in attacks and repositions, and any attack is taken even below `min_attack_score`.
- COMPENDIUM: every figure page lists "Knockback dealt: xN" (1 unless the ability has `knockback_dealt`, e.g. Splitter Mini 0.75) next to "Knockback taken"; `FigurePage.knockback_dealt`.
- DOUBLE BOSS PREVIEW: `RunManager.second_boss()` (other act 3 boss, fixed from `run_seed` + first boss; used by `_start_second_boss`). On the last act's map (`MapView`, `MapMini`) a second smaller boss tile sits beside the boss node and the label reads "Boss: A / then: B".
- SHOPS: Relics, Powers and Equipment for sale each offer 2 (`count` 2 in `shop_config.tres`; the shop list scrolls). Test: `tools/bugfix_batch_test.gd`.

## Upgrade reworks (2026-12-20)

- BLASTOID Artillery: Chain Rockets (`chain_rockets`; `Projectile.chains` -> `FigureAbility.on_rocket_exploded` -> `detonate_allies`; set-off rockets never chain), Big Rockets (+50% radius), Rapid Fire (`rapid_fire`; `wants_post_action` returns "shot" after exactly one rocket shot this turn: `Main` bonus mode "shot", Skip text "Done shooting", a tap fires, never after a flick). Nuke unchanged. Twin Rockets / Rocket Ring are no longer upgrades (exports kept).
- HOMING HOMER: base steering goes AROUND arena obstacles (`_blocked` = shape cast on the arena layer; when blocked he takes the open direction from `avoid_steps` x 30 degrees each side whose probe is clear and ends nearest the target, `_open_direction`, same maths in the AI simulation and the aim preview). Guided: Advanced Homing (1 target), Super Advanced Homing (`max_markers` 2: markers drawn "1" and "2", he heads for 1 until within `reach_radius` 55, then 2; a third tap starts over), Trick Shot (moved to tier 3). Unstoppable removed. New hook `FigureAbility.steer_reset` (the aim preview resets his stage before and after simulating).
- SLIPPERY BALL: Slick = Dousing Armor (`douse_touchers`: opposing touchers `douse(2, 1.2)`), More Slippery (4 stacks), Sharing the Slip. Heavy = Armor Slam (`armor_mass` 1.25 on mass, applied live in `on_physics_process`, and flick power), Heavy Slip (`heavy_slip` 0.5 knockback taken from hits that are not already nullified), Bouncy (`bouncy` +50% dealt); every Heavy effect ends when the stacks are gone.
- EATER: Appetite = Tasty Treats, Big Eater (`light_hit_taken` 0.5 vs figures with less mass), Insatiable (`insatiable`: a meal during its own flick queues `grant_bonus_flick`; flick power x`bonus_power_decay` (0.5) ^ flicks taken that turn after a meal). Digest = Full of Energy (`meal_power` +25% flick power per meal), Cannibal (`friendly_meal_knockback` +40% per FRIENDLY meal), Minion Muncher. Growth cap stays 110 (`can_eat_equal`, `meal_knockback`, `mass_gain` upgrade removed).
- ENERGIZER: base recharges EVERY ally it hits during its own flick (the old first-ally-only limit is gone). Charge = Always On (`always_on`: any turn), Overcharge (`ally_power_multiplier` 2, multiplies `charge_power`, so hits stack x2 x2), Self Powered (`self_bonus_flick`: first ally hit per turn queues a bonus flick for Energizer, only on its own side's turn). Support = Power Up (`Figure.apply_power_up(1.5)`: scales the core ability's `STRENGTH_PROPERTIES` like the Glow finish, once per figure, `powered_up` draws a faint yellow ring, independent of the finish), Fortify (`temp_taken` 0.5, cleared at that side's next turn start), Instant Recharge. Static Hit / Chain Lightning / Stun / Recharge All are removed (`Figure.shock_flick` stays as a field).
- Test: `tools/upgrade_rework_test.gd`. `tools/field_changes_test.gd` Energizer block and `tools/new_figures_test.gd` Homer / Ball checks updated; the Pull Aggro AI check now only requires a shot roughly at the wearer (aim error is random).

## Upgradler, Greedy Gus, Tian Tian (2026-12-20)

- UPGRADLER (Uncommon, `upgradler_ability.gd`, one path: tree `path_b` is empty, so the Inventory / Compendium tree view shows one row; `enemy_excluded_paths` [0] keeps enemies from rolling his tiers). Counters live on `RunManager` and are saved (`RunSave`): `upgradler_deaths` (ALLY DEATHS: every figure of yours knocked off for good in a real combat counts while an Upgradler is in the deck, any figure on your side (Splitter minis, clustlings too): `Main._knock_off_fallen_figures` / `force_knock_off` -> `RunManager.note_ally_death`; Second Wind / Parachute saves, decoys, retired figures and the sandbox never count; every `deaths_needed` 10 earns a grant), `upgradler_kills` (Soul Harvest: kills HE makes, every `kills_needed` 5) and `upgradler_squad_kills` (Collective Soul Harvest: every kill the squad makes, every 20; these two count through his `on_kill_made` / `on_team_kill` hooks, so he must be on the table), `upgrade_grants` (earned, not yet taken). A grant mid-fight shows a green popup on him ("10 ally deaths: upgrade after the fight!"). After a combat `build_rewards` puts one `{kind: "grant"}` step per waiting grant FIRST; `reward.gd _show_grant` picks a random figure that `can_upgrade` (`pick_grant_slot`), shows its tree ("Upgradler: X earned an upgrade! Choose it"), no Skip or Back, and the grant is used up only when the upgrade is taken; with nobody eligible the grant stays saved. XP Gamble (T1): `RunManager.roll_xp_gamble()` in `Main._spawn_players` gives one random eligible figure (never Greedy Gus) its next tier of a random open path for that combat only (a popup names it; Rewind keeps it, nothing is saved). Counters are shown by `RunManager.slot_progress_text` in the Inventory details, the deck strip text and the Compendium page ("4/10 ally deaths, 2/5 own kills, 12/20 squad kills, 1 upgrade waiting"). One counter per run: two Upgradlers share it. The balance bot takes the grant steps (`run_sim.gd`).
- GREEDY GUS (Common, `greedy_gus_ability.gd`, `FigureData.greed_factor` 1.25; STARTS at x0.7: data mass 0.7, flick power 0.7, `base_knockback` 0.7; size, bounce 0.7 and damping unchanged; knockback dealt = `base_knockback x (1 + growth.knock) - 1`, a negative bonus now weakens the hit in `Figure._apply_dealt_bonus`): his tree is one box, Greed, that `upgrade_boxes` always reports "available" and `take_upgrade` turns into `RunManager.apply_greed(slot)`: the level is kept in the slot's Scaler growth dictionary (`kills` = level, `power` / `mass` / `knock` = 1.25^level (mass and knock stored as the extra share)), so saving, Run History's exact copy and Rewind come for free; `deck_upgrade` stays unupgraded. The ability applies `growth.power` as flick power, `growth.knock` as knockback dealt and multiplies his mass on the first physics frame (like Scaler). `UpgradeTreeView.setup(figure, state, greed_level)` shows "Greed xN / next xN+1"; `upgrade_summary` is "Greed x7". A small gold "xN" shows above him in combat. Upgrade screens (reward, shop, boss, Trade-in) always offer him; the Upgradler's grants can pick him. Only the player's deck figure takes Greed.
- TIAN TIAN (Rare, `tian_tian_ability.gd`, `tian_cinematic.gd`, one path; works for either side): `on_hit` on the first OPPOSING figure during his own flick (own side's turn, not a Rally nudge, once per flick) calls `Main.play_tian`, which adds a `TianCinematic` node and raises `Main.cinematic_busy`: the settle wait (`_all_figures_resting`, `_real_motion`) stays busy and its forced-settle timer does not run. FREEZE-FRAMES stop the physics server (`PhysicsServer2D.set_active(false)`: every body keeps its velocity; always restored in `_exit_tree`); charges and slashes run live. BASE SMASH: hit-stop, flash, shake, 首领模式; he vanishes (`held`, hidden, no collision), the first hit plays out for `smash_delay` 0.35 s, then he flies in from `approach_distance` 1800 px behind the target along the hit direction in `smash_flight` 0.2 s with collisions off (through walls and pins), the target takes `take_knockback(smash_impulse 4000)` (a Powerhouse: 2x a full Grunt flick), and he lands where he hit (kept on the table). T1 SPIRIT OF THE DEER replaces the smash: time stops (首领模式), the deer (`spirit_deer.png`, faces down so it is rotated to its heading) charges TWICE; each charge picks the lane (24 directions, `deer_radius` 190 + the figure's radius) through the hit figure / the enemies' centre that holds the most opposing figures (the second at least 40 degrees away), crosses the board in `deer_seconds` 0.8 and slams every opposing figure once (`deer_impulse` 3200, swept check so slow frames cannot skip one), ignoring walls, pins and its own side. T2 TIGER SPIRIT: after the deer the tiger (`spirit_tiger.png`) appears in the middle of the board (虎), claw slashes cross it, and every opposing figure is thrown straight away from the centre (`tiger_impulse` 4200). T3 LIGHT GOD: before the deer the Light God (`spirit_light_god.png`, 光神, light rays) shrinks every opposing figure to `shrink_factor` 0.7 of size and mass for the combat (`Figure.shrinkable()`: skips boss bodies and pieces, unique elites, custom bodies, decoys, already shrunk ones). The impulses go through `take_knockback`, so boss bodies are pushed like any big hit; kills credit Tian's flick (`last_touched_by`). Text uses the bundled Noto Sans SC Black subset (`art/fonts/NotoSansSC-Black-subset.ttf`, only 鹿虎光神首领模式击; license `NotoSansSC-OFL.txt`, credited in Settings > Credits). `TianCinematic.set_speed(x)` speeds every wait up (tests 40, balance sims 30); `ability.pace` per figure. DemoStage and minigames have no `play_tian`, so nothing happens there. The enemy AI does not model the effects (it just flicks).
- Art / data: sprites `art/figures/sprites/{tian_tian,upgradler,greedy_gus}_roll_sheet.png` (back numbers in NUMBERS.txt) + the three spirit pictures; figure files `resources/figures/`, trees `resources/upgrades/<figure>/`. Registered in `FigureRegistry.draftable` (reward / shop pools by rarity, Compendium, sandbox) and `RunConfig.upgrade_trees`. Test: `tools/tian_upgradler_test.gd`.

## Wild Card and Two for One events (2026-12-20)

- WILD CARD (any act, `wild_card_event.gd`, scene `scenes/events/wild_card.tscn`): pick a figure (greyed out if it already holds one; Leave is always there); after a short "Shuffling..." (`reveal_seconds` 0.8) it gets ONE random upgrade from `WildCard.ENTRIES` (`scripts/wild_card.gd`, never one from its own tree) and the reveal screen names the upgrade, its source figure and description. It does NOT use the figure's normal upgrade slots: it is shown as a third one-box path "Wild Card" (source figure's icon on the button) under the tree in the Inventory (also on Grunts, which have no tree); the normal two paths stay open. One per figure (`RunManager.give_wild_card(slot, id := 0)`).
- STORAGE: inside the upgrade state `Vector2i(path, y)`: y bits 0-1 first-path tiers, bits 2-3 other-path tiers (Crossroads), bits 4+ = the entry number (`RunManager.state_wild`, `with_wild`; `state_tiers` / `state_total` / `state_after` mask the bits). So saves (`[x, y]`), Run History (exact copy, `upgrade_state`), Test team in sandbox, Rewind, Splitter pieces and minigames carry it with no new field; `owned_upgrades` appends the Wild Card upgrade LAST, so `Figure.setup` applies it and `run_modifier` sees its run modifiers. `upgrade_summary` ends with "Wild Card: <name>"; the deck-strip pip count includes it. The entry number is the position in `ENTRIES` (+1): APPEND ONLY, never reorder.
- HOW IT WORKS ON ANOTHER FIGURE: "stat" and "effect" entries are the upgrade as it is (stat changes, Bomb Shelter / Parachute effects, Discount Card's run modifier). "borrow" entries bring the SOURCE FIGURE'S OWN ABILITY along: `WildCard.upgrade(id)` builds an upgrade whose `extra_effect` is a copy of that figure's ability with the upgrade's numbers already applied (More Slippery on a Blastoid = the Slippery coat with 4 stacks), so nothing is left that needs the host's own ability.
- INCLUDED (44): STAT: Bumper Heavy Frame / Armored / Easy Rolling, Duwall Heavy Ram, Powerhouse Mega Power / Giga Power, Pusher Long Range, Speedo Quick Legs / Heavy Legs, Cha-ching Big Spender. EFFECT: Duwall Bomb Shelter, Powerhouse Parachute, Cha-ching Discount Card. BORROW: Slippery Ball (all 6: Dousing Armor, More Slippery, Sharing the Slip, Armor Slam, Heavy Slip, Bouncy), Bumper Springier / Springiest / Ultra Spring, Aggro-bom (all 6), Bombo Wide Blast / Boom Boom / Heavy Charge / Chain Blast / Growing Explosion, Ghost Spooky Gains / Spirit Power / Full Haunt, Speedo Building Speed / Flick Fury / Triple Dash / Hard Hitter, Cha-ching Extra Option / Kill Bounty / Bounty Hunter / Big Bounty.
- EXCLUDED (everything else; to review): upgrades that tune a mechanic only the owner has or that reads the owner's special state (Absorber, Alchemist, Assassin, Blastoid (rockets), Bloodluster, Bummer, Cluster, Crazy Man, Eater, Energizer, Engineer, Glue Guy, Homing Homer, Juicer, Land Miner, Magnet, Piggy Bank, Pinhead, Rally, Scaler, Shieldon Ooper, Sneaky Bomber, Splitter, Spitter, Tian Tian, Upgradler, Wikka Wat, Greedy Gus), plus Duwall Thick Shell / Regrowth / Shrapnel Shell / Shell Smash (need the shell), Ghost Ghost Walk / Teleport / Wrap Gift (tap abilities), Pusher Long Haul line / Heavy Shove / Kick Back (the push drive reads the Pusher's own body), Bombo's duplicate Boom Boom (b2). To include more: add the "figure/box" to `WildCard.ENTRIES` (end of the list) and test it on another figure.
- The Compendium has no event list, so the figure page shows "Wild Card pool: ..." under a figure's upgrades instead.
- TWO FOR ONE (act 2 only, `EventData.acts = [2]`, `two_for_one_event.gd`): tap two non-Grunt figures (Back / Next), a confirm screen warns that finishes, upgrades and Wild Cards are lost (equipment goes to storage); `replace_figure` turns both into Grunts and `add_deck_slot()` adds one more Grunt slot for the rest of the run (so the team grows by 1, like Extra Pocket, and Trade-in later removes a slot as normal). The card is disabled with fewer than two non-Grunt figures; Leave is always there.
- Test: `tools/wild_card_test.gd` (pool filtering, third path display, one per figure, save format, Blastoid wearing the Slippery coat, borrowed Speedo flicks, both events).

## Tian Tian safety, Trangle / Skull-o-tron drawing, Assassin per flick (2026-12-20)

- TIAN TIAN CINEMATIC SAFETY: every stage of `TianCinematic` returns at once when `_gone()` (main freed or queued, fight in GAME_OVER, Tian Tian knocked off / freed); `_finish()` (once) unfreezes physics, lowers `Main.cinematic_busy` and puts a hidden Tian Tian back; a watchdog (`watchdog_seconds` 45 real seconds) cuts a stuck effect. `Main._check_game_over` returns false while `cinematic_busy > 0`. Never add an `await` to the cinematic without a `_gone()` check after it. Test: `sh tools/tian_crash_run.sh` (`tian_crash_test.gd`).
- TRANGLE is drawn by `TrangleAbility.draw_body` from `_outline` (the same polygon as its CollisionPolygon2D): ink fill of the whole polygon, the colour inside (offset by `outline_width` 14), a thin team line, dot eyes. `draws_own_body` figures never get a `FigureSpriteLayer` in combat.
- SKULL-O-TRON: combat picture = `FigureData.combat_sprite` (core only, turns with the body via `FigureSprite.follow_body_rotation`); `SkullotronAbility.draw_body` draws each attached arm (ink bar `arm_thickness` wide + stripe) and ball (Skull Ball sprite, `ball_radius`) in body space from the same numbers as the collision shapes. `FigureData.sprite` (full art with arms) is still what badges and the Compendium show.
- ASSASSIN: the stab limit is once per FLICK (`on_flicked` clears the set unless `nudged_flick`), so bonus and Extra Turn flicks stab again; Multi Stab unchanged. (Replaces the once-per-turn note above.)


## Shrine to Tian Tian, secret figure (2026-12-20)

- Tian Tian is in `FigureRegistry.secret`, not `draftable`: never offered, sold, transfigured into, fought or rolled as a Wild Card source. Compendium and sandbox still list him; he unlocks there once owned.
- EVENT "Shrine to Tian Tian" (any act, `scripts/events/tian_shrine_event.gd`). Sacrifices (one at a time): figure Common +15 / Uncommon +25 / Rare +50 (confirm screen, becomes a Grunt in the same slot, equipment to storage, finish and upgrades lost), power +10, equipment +5 (worn or stored, not permanently attached). No Grunts, no Tian Tian. Numbers: `MinigameConfig` "Shrine to Tian Tian".
- METER: LOCKED part in the profile (`TianShrine`, `user://profile.json`), PENDING part `RunManager.shrine_pending` (run save). Locked + pending never passes 100 ("The shrine is full - win the act to awaken it"). Beating any act's boss (`combat_won` on a BOSS node) locks the pending part; a run that ends earlier loses it. The meter (`ShrineMeter`: locked solid, pending striped and lighter) is shown only inside the event.
- AWAKENING: locked meter at 100 -> the next visit adds a base Tian Tian in a new deck slot (`ShrineReveal`: rays, 首领模式), meter back to 0, overflow discarded. Test: `tools/tian_shrine_test.gd`.
- FLOW (fixed 2026-12-21): `_show_meter()` builds a NEW `ShrineMeter` on every screen (`frame.clear()` frees the old one; the shared instance used to leave the screen with no buttons). After each sacrifice a result screen shows "+N% - the shrine glows." (`_result`, button OK), then the main screen with the updated meter. The main screen always has a way out: "Leave" before any sacrifice, "Continue" after one (also when the meter is full); both call `leave()`. The Awaken screen's Continue also leaves the event. The test drives the whole UI flow and the awaken path.

## Brainrot arena, Energizer timing, Upgradler counters (2026-12-21)

- `EncounterData.excluded_arenas`: layouts an encounter is never rolled on (Brainrot Bros: Side Rails).
- `Main.recharge_figure`: the player figure that is flicking right now (settling) is made flickable for the next turn but keeps its flick count, so Always On never gives an immediate re-flick; only Instant Recharge does (`grant_bonus_flick`).
- UPGRADLER COUNTERS (2026-12-24: own-kill counter gone; deaths "x/10", team kills "x/15" only with Soul Harvest): `UpgradlerBadge` draws death / team-kill chips ("7/15") on the table figure and on roster badges (`FigureBadge.counters_slot`); pop on a tick, orange flash on a trigger (`RunManager.counter_pop/flash`). Kill and squad chips appear only once Soul Harvest / Collective Soul Harvest is owned.
- Greedy Gus is Common.

## Reset, extra Grunt, No Training Wheels, Lizard's Foot (2026-12-21)

- See "Base-game helpers" in section 9 (Reset button, extra starting Grunt) and the Relics table (Lizard's Foot). New Ascension level 4 "No Training Wheels"; levels 4-13 are now 5-14 (`AscensionConfig.level_training` 4, `level_economy` 5 ... `level_terrain` 14).
- Upgradler: Upgrade every 10 ally deaths; Soul Harvest every 5 kills; Greedy Gus starts at x0.7 mass / flick power / knockback dealt (see the Upgradler paragraph).


## Text size setting (2026-12-21)

Settings > Text size: Normal 100% / Large 115% / Larger 130% / Largest 150% (`UiStyle.TEXT_SCALES`, `text_scale_index`, saved as `text_size` in `user://ui_mode.cfg` next to the night / day mode). Applied at once, no restart; a live preview line sits under the choices. HOW IT IS CENTRAL: (1) `UiStyle.make_theme()` multiplies the theme font sizes (default, Button, Title variations, tooltip) by `UiStyle.text_scale`, so every control without its own size scales by itself; (2) `UiTheme` (autoload) tracks controls that carry their OWN `font_size` override (Label, Button, LineEdit, TextEdit; group `text_scaled`): the first override it sees is the BASE (meta `_ts_base`), it sets base x scale (meta `_ts_set`), and re-checks every `sweep_interval` 0.12 s, so code that sets a new size later is scaled too (nothing runs at Normal); `set_text_scale(i)` rescans the whole tree (also CanvasLayers) and emits `text_scale_changed`; (3) hand-drawn text uses `UiStyle.ts(size)` (full) or `UiStyle.ts_capped(size, cap 1.25)` for numbers drawn ON figures (stab / Greed / Scaler / Expandler counters, Magnet TAP, pin labels, Upgradler badge, glass numbers) so they grow but never swallow the figure. New screens get it automatically; only custom `draw_string` text needs `ts()`. Opt a control out with group `no_text_scale` (FigureCard does its own sizing). TITLES: `TitleStyle` stores the fit width (meta `_ts_fit_width`) and the sweeper keeps the scaled Doto title inside it (shrinks, floor 16). LAYOUT: `FigureCard` header / pills / description positions follow the scaled sizes (the card grows to its wrapped text, the reward-card fix); Settings, Credits and the New Run confirm page are one scrolling page (`_scroll_page`); combat's bottom stack (power bar, "Act n of 3", turn pill, hint bar, skip button, sandbox toolbar) is laid out by `Ui.layout_bottom()` from the text heights, and `Main._fit_world` reserves `Ui.bottom_height()`. Screenshots at Largest (small phone 1080x1920, tall 1080x2640, Pixel 10 1080x2424): `docs/text_size/`. Test: `tools/text_size_test.gd`. Not live-refitted: a combat already running when the size changes (the setting is only in the main menu).

## Run analytics (2026-12-21, opt-out)

- `Analytics` autoload (`scripts/analytics.gd`). Sharing is ON by default ("Share anonymous run data" in Settings, saved in `user://analytics.cfg` with `consent`, `asked` and the random `player_id`, 24 hex chars made once, no names or device info). First launch after the update shows a one-time notice instead of a question: "Anonymous run data is shared to help balance the game. You can turn this off in Settings." with OK and a Settings shortcut (`Analytics.mark_noticed()`, never changes the setting). Turning the toggle OFF stops everything: nothing is logged, queued or sent, and the unsent queue and run log are deleted. Never active in the sandbox.
- Run log (`user://analytics_run.json`, survives quitting): fights, offers, picks, shop buys, events, Shrine sacrifices, powers used, flags. Hooks: `RunManager` (`start_new_run`, `end_run`, `autosave`, `add_relic/add_power/add_equipment/replace_figure/take_upgrade/set_finish`, `use_power`, `lizard_restart`, shop and event node entry, `offer_rewards`), `Main._end_game` (`fight_ended`), `shop._buy`, `EventScreen.add_card/show_result`, the Shrine, `reward.gd` offers. A run left unfinished is sent as `"abandoned"` the next time a new run starts (the last autosave snapshot).
- Sending: summaries are files in `user://analytics_queue/` (oldest first, at most 200: the oldest is dropped). `flush()` runs `launch_delay` (4 s) after launch (not in headless) and after each run end: one HTTPRequest at a time, POST body = the JSON, header `Content-Type: text/plain` (a simple CORS request, so the web build needs no preflight), `timeout` 10 s, `max_redirects` 8. Success = HTTP 200-399 (Google Apps Script answers a POST with a 302, which is followed and counts as sent). Failure or timeout keeps the file for the next launch / run end; nothing is ever shown or blocks the game. Endpoint: `res://config/analytics.cfg` key `endpoint_url` (set to the Apps Script URL; empty = never sent, still queued; included in exports by `include_filter="config/*.cfg"`). `run_id` lets the server drop duplicates (the web build may not see the response). Settings > Developer > "Send test run" posts `sample_summary()` (`"test": true`) ignoring the toggle.
- JSON (`v` 1): `run_id`, `player`, `game_version` (`config/version`), `platform` (android / web / other), `ts` (UTC), `ascension`, `result` (won / lost / abandoned), `act`, `acts`, `row`, `ended_by` {encounter, arena, node} (lost runs), `team` [{figure, rarity, upgrade {path, tiers, other_path_tiers}, wild_card, equipment, equipment2, finish, growth {Scaler/Greed/Upgradler counters}, hardened}], `counters`, `relics`, `powers_held`, `powers_used`, `money`, `money_spent`, `deck_slots`, `fights` [{encounter, arena, node, act, row, won, turns (finished player turns), figures_lost}], `choices` {`offered`, `picked` (lists per kind: figure, relic, power, equipment, finish, upgrade), `shop` {offers, bought}, `events` [{event, options, result}], `shrine`}, `settings` {reset_used, lizards_foot_triggered}. Text size is not sent. Ids are resource file names.
- Tests: `tools/analytics_test.gd` (default on, off = nothing queued and queue cleared, summary keys and values, 200 cap drops the oldest, abandoned run on new run, end_run queues; tests set `Analytics.endpoint_override = ""`, null = use the config file). `menu_test` marks the notice shown first.

## Boss demos (2026-12-21)

- Each boss has a `DemoScript` at `resources/demos/<boss file name>.tres` (`boss_the_wall`, `boss_sniper_squad`, `boss_slippery_jim`, `boss_trangle`, `boss_slime`, `boss_expandler`, `boss_skull_o_tron`, `boss_mad_creator`, `boss_fat_man`), found by `DemoLibrary.script_for_boss`. Files are generated by `tools/boss_demo/make_boss_demos.py` (edit the numbers there and re-run, or edit the .tres). Tables are 900 wide (the view scales them to the panel width: `DemoView.show_boss`, `_fit_height`), loop 8-10 s, captions as in the design.
- `DemoStage` extras for bosses: `start(script, subject, state, boss)` (subject null for boss demos), script flags `back_wall`, `glass_edges` + `glass_hits`, `creator_box` + `creator_actor` + `creator_wall_health`, `fat_man` + `fat_hits` (the two hands are placements `placements.size()` and `+1`), actions CREEP (the Wall formula; actor -1 = every creeper), ENEMY_TURN_DONE (`enemy_turns_done`, read by the Expandler), FAT_GRAB; `DemoPlacement.ability_values` (e.g. Jim `stacks` 2).
- Where they show: `BossInfoView.make(boss, upgrades, demo := true)` adds a `DemoView` under the header (skipped while a real combat runs, the boss tile stays), so the Boss Info panel and the Compendium boss page both have it. Double Boss: `RunInfo.open_boss_info` shows a tab pill per boss (only the visible one plays).
- Not shown: Fat Man's throw, Skull-o-tron pin jams, Slime second split. Test: `tools/boss_demo_test.gd` (real-time delay per frame because Slime's birth grace uses the wall clock).

## Boss info (2026-12-21)

- The run map's boss node has a "TAP TO VIEW" pill under its icon (`MapView._pill_rect`). Tapping the icon or the pill emits `MapView.boss_tapped` -> `Map._show_boss_info` -> `RunInfo.open_boss_info(on_fight)`: a panel with the boss's `BossInfoView` (map-colour tile, name, act, HOW TO WIN, RULES bullets, TIP, and when the run's Ascension has Boss Upgrades (`level_bosses`) an "ASCENSION n: BOSS UPGRADES" list). In the Double Boss act both bosses are stacked. Close = square back arrow. When the boss is a reachable next stop the panel also has "Fight the boss" (tapping the icon never starts the fight by itself, deviation from the old behaviour where the icon entered it). The map overlay's boss node (`_on_map_node_picked`) opens the same panel.
- Text lives in `scripts/boss_info.gd` (`BossInfo.lines(boss, cfg)`, keyed on `display_name`): numbers come from the data (piece / sniper counts, `stacks`, `piece_count`, `arm_count`, `growth`, `glass_hits`, `fat_man_hits`, `max_summons`, `AscensionConfig` values). A NEW boss without an entry shows its `description` as one rule. Compendium: new Bosses tab (the old Bosses block of the Figures tab moved there); an unlocked boss's page shows the same view with the upgrades always listed. Test: `tools/boss_info_test.gd`.

## Tutorial and tips (2026-12-21)

- Flags in `user://tutorial.cfg` (`Tutorial`, `scripts/tutorial.gd`, static): `asked` (first-launch question answered), `done` (finished OR skipped), `tips` (show the one-time tips, default on), `seen` (tip keys shown). First launch (after the analytics notice): "Play the tutorial?" with Yes / Skip / Skip, no tips (`MainMenu._show_tutorial_offer`, `Tutorial.answer_offer`). Replay: Settings > "Replay tutorial", the "How to play" pill under the menu bars, and Settings > "Show tips" toggle.
- THE FIGHT: `Tutorial.start()` sets up the sandbox plumbing (`SandboxSetup.active`, so no run, save, history, unlock or analytics, TopBar shows "TUTORIAL") plus `Tutorial.active`, and opens the combat scene. Practice Table arena (`Tutorial.make_arena`: a short middle wall and a wall along each side, board space), 3 player Grunts, 3 enemy Grunts (`Tutorial.ENEMY_SPOTS`: near the right edge, far top-left, one behind the middle wall). `TutorialDirector` (a node Main adds, `scripts/tutorial_director.gd`) scripts the steps in order, each waiting for the player: 1 flick (hint bar "Drag back from a figure and release to flick it" + a pointing hand animation showing the drag), 2 knock the near-edge enemy off, 3 greyed-out cycle (until everyone has flicked and is ready again), 4 "Now it's their turn" (until now the enemy only waits: `enemy_choice()` returns nothing; then it takes ONE gentle flick toward your nearest figure, with a note that figures can be knocked off), 5 bank shot (hand points along `Tutorial.bank_direction`, the mirror-image aim off a side wall) / "Clear every enemy to win the fight". Main hooks: `_compute_hint` returns `prompt()`, `_run_enemy_turn` asks the director for the choice, `_check_game_over` runs for the tutorial (sandbox never ends), `_end_game` hands over to `finished(won)` (win = "Tutorial complete!" + Done, loss = Try again, which reloads). "Skip tutorial" pill is always at the bottom. Finishing or skipping saves `done`, leaves tutorial mode and returns to the menu.
- TIPS: `Tutorial.tip(host, key, text)` shows a short dismissible hint-bar card once per key (never in the tutorial or sandbox, never when tips are off): map, reward, relic (first relic offer), shop, event, powers (first combat with a power held), inventory tabs (equipment / powers / relics, above the overlay at layer 110). Deviation: the map tip says star = elite and chest = treasure (what the icons really are), not skull / crown.
- Test: `tools/tutorial_test.gd` (flags save, tips once, the fight steps in order through the enemy's gentle flick, the bank shot knocks off the enemy behind the wall, finish saves `done`). `menu_test` marks the offer answered first.

## Drag to scroll over buttons (2026-12-21)

- `TouchScroll` (`scripts/touch_scroll.gd`, `TouchScroll.attach(scroll)`): a ScrollContainer scrolls by dragging anywhere, also when the finger starts on a button or card. A press over a plain tappable control is held back; moving more than `slop` (16 px) scrolls (the control never sees the touch), otherwise press and release are replayed to it as a normal tap (`viewport.push_input(.., true)`). Not intercepted: sliders, text fields, OptionButtons, nested scrolls and anything with `_get_drag_data` (equipment tiles). Attached to `ScreenFrame.scroll` (shop, rewards, equip, upgrade, events) and the sandbox drawer. A tap shows no pressed look. Test: `tools/touch_scroll_test.gd`.


## Upgrade changes and new items (2026-12-24)

- ENGINEER Tech: Wet Pellets, Rocket Turret (rocket every 4 s), Chain Rockets (`chain_rockets` in the turret stats: the turret's rockets set off allied explosives via `EngineerAbility.on_rocket_exploded` -> `detonate_allies`). Slowing Pellets is gone. BLASTOID Artillery: Big Rockets, Chain Rockets, Rapid Fire. BOMBO Growing Explosion: force AND radius +10% per explosion, compounding.
- UPGRADLER: `soul_harvest` = every `squad_kills_needed` (15) kills the team makes (any squad figure, `RunManager.add_squad_kill`, saved), `coup_de_grace` = if he makes the combat's FINAL kill, `RunManager.add_final_kill_grant()` queues a grant after the fight. Hook `FigureAbility.on_final_kill(figure)`, called from `Main._end_game` on the player figure `Main._final_kill_credit` (set by `_count_kill`; a kill on the enemy's own turn clears it). `upgradler_kills` is unused now (kept in saves).
- BUMMER Downer: Turncoat (`turncoat`: `get_bummer_stats` carries `turncoat` 1 / 2; `EnemyAI._turncoat_targets(enemy)` = teammates of the shooter inside a player Bummer's aura, added to its target list and scored like player figures in `_score_attack` through `_traitors`), Painful Gloom (`enemy_knockback_taken` 1.25), Friendly Fire (`friendly_fire`: those targets are tried first and a shot at one is flagged `forced`, ranked above everything and taken even below the minimum score). Weak Aura and Slowing Aura are removed (`enemy_flick_power`, `aura_slow`).
- COUP DE GRACE (Rare equipment, player-only, `coup_de_grace_effect.gd`): if the wearer makes the final kill of a combat, 50% (`chance`) to level up: `RunManager.add_coup_level_up(slot)` -> `coup_slots`; `build_rewards` adds `{kind: upgrade, slot, coup: true}`. With a path already chosen and one open box the reward screen takes it by itself ("COUP DE GRACE! ... levelled up!"), otherwise (no path yet, or Two-Tone with two open paths) you choose. Popup "COUP DE GRACE! Level up!". Nothing when fully upgraded. Placeholder icon (letter tile "CG", `icon_name` "coup_de_grace", no art yet).
- TWO-TONE (finish, `FinishData.both_paths` + `player_only`, `Look.TWO_TONE`: half-and-half disc): `RunManager.slot_both_paths(slot)` makes `upgrade_boxes` / `can_upgrade` / `take_upgrade` / `next_tier` / XP Gamble treat both paths as open (same machinery as the Crossroads relic); `UpgradeTreeView.setup(..., both_paths)` in the Inventory, reward and shop. Taken upgrades are read from the state, so removing or replacing the finish keeps them (only new picks lock again). `GearRules.fits` only allows it on figures with two non-empty paths; `RunManager.enemy_finish_pool()` leaves out `player_only` finishes (also Mirror Match copies). Finishes have no rarity in the code: it is simply in `finish_pool`.
- MUSIC: Nunchucks elite fight has its own looping track (`audio/music/nunchucks_elite_fight.ogg`, rule context `elite:nunchucks` via `EncounterData.music_id`, BPM 125 guessed). Test `tools/upgrade_changes_test.gd`.
