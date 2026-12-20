class_name AscensionConfig
extends Resource
## Ascension: optional extra difficulty levels (0 = the base game). Each level includes all lower levels. Every
## number lives here (edit resources/ascension_config.tres). The base game (level 0) is FLAT: 4 enemies per regular
## combat in every act, no act stat multiplier, and no enemy finishes / equipment / upgrades, no elite stat boost,
## elite gear or enemy relics. The levels turn those systems (which stay in the code) back on, and add new ones.

## The highest level: derived from the list below, so adding a name + description adds a level (the selector, unlock
## progress, top bar, run history and per-level stats all follow). The effect of each level is wired by the level
## NUMBERS further down (change those if you reorder levels).
var max_level: int:
	get:
		return maxi(level_names.size() - 1, 0)

## One entry per level, index 0 = the base game. Short names and one-line descriptions (shown in the selector).
@export var level_names: Array[String] = [
	"Base game", "Geared Enemies", "Harsher Events", "Rising Threat", "No Training Wheels", "Leaner Economy", "Upgraded Enemies",
	"Hardened Elites", "Fewer Offers", "Light Pockets", "Elite Relics", "Boss Upgrades", "Bigger Squads", "Double Boss", "Rough Terrain"]
@export var level_descriptions: Array[String] = [
	"The normal game.",
	"Regular enemies roll finishes and equipment (more in later acts). Elites and bosses roll like the next act.",
	"Losing a minigame gives BOTH penalties: an extra Grunt AND enemy gear.",
	"Enemies get stronger each act (accuracy, flick power, mass; bosses too) and regular combats have 4 / 5 / 6 enemies by act.",
	"No more training wheels: no Reset button and no extra starting Grunt.",
	"Shop prices +50%.",
	"Enemies can carry upgrade tiers (tier 1 on a path; elites roll like the next act and can reach tier 2).",
	"Elites get a stat boost and a fitting item on every enemy; Bomb Duo carries tier 3 upgrades and Nunchucks hit harder.",
	"Figure rewards offer 3 choices in act 1, 2 in act 2 and 1 in act 3 (Trophy Case still adds one), and chance drops are halved.",
	"You have 1 fewer power slot.",
	"Elites carry an enemy relic in every act, and act 3 maps have about twice as many elites (on about half of them one whole row is elites).",
	"Bosses are tougher: The Wall creeps faster, 7 snipers, Trangle spins faster and flicks 3 times, Slimes split into 3, Skull-o-tron has 4 arms, Mad Creator summons a Bombo instead of a Grunt, Slippery Jim starts with 7 stacks, Fat Man needs 10 hits, the Expandler's glass needs 4 hits a panel, Lil' Slugger flicks twice a turn.",
	"+1 enemy in every regular combat (on top of Rising Threat).",
	"After the act 3 boss you fight the other act 3 boss straight away. Beat both to win.",
	"Harder arenas: act 1 uses act 2's arena odds, act 2 uses act 3's and act 3 is 20% Easy / 40% Medium / 40% Hard. The first two combats are Easy or Medium."]

@export_group("Level numbers")
## Which level switches each system on (edit these if you reorder or insert levels).
@export var level_geared := 1
@export var level_events := 2
@export var level_threat := 3
@export var level_training := 4
@export var level_economy := 5
@export var level_upgraded := 6
@export var level_elites := 7
@export var level_offers := 8
@export var level_pockets := 9
@export var level_relics := 10
@export var level_bosses := 11
@export var level_squads := 12
@export var level_double := 13
@export var level_terrain := 14

@export_group("No Training Wheels")
## Below this level the base game helps: the run starts with this many extra Grunts in the deck (and a one-per-run Reset button).
@export var extra_start_grunts := 1

@export_group("Geared Enemies")
## Finish / equipment chances per act (elites and bosses use the next act's rates).
@export var gear: EnemyGearConfig

@export_group("Upgraded Enemies")
## Chance (per enemy, per act) of tier 1 on one upgrade path (if its figure has an upgrade tree). Elites and bosses'
## figures use the NEXT act's entry (`EnemyGearConfig.elite_boss_act_shift`).
@export var enemy_tier1_chance: Array[float] = [0.15, 0.30, 0.45]
## Chance (per act) that an enemy that rolled tier 1 reaches tier 2. Only elites and bosses' figures can (regular
## enemies never do); they use the next act's entry. No tier 3 at this level.
@export var elite_tier2_chance: Array[float] = [0.0, 0.25, 0.5]

@export_group("Rising Threat and Bigger Squads")
## Enemies in a regular combat in the base game, in every act.
@export var base_enemies_per_combat := 4
## Bigger Squads: extra enemies in every regular combat.
@export var bigger_squads_extra := 1

@export_group("Leaner Economy")
## Shop prices are multiplied by this and rounded up.
@export var shop_price_multiplier := 1.5

@export_group("Fewer Offers")
## Most figure choices on a reward, one entry per act (act 1 / 2 / 3). Trophy Case still adds more.
@export var max_figure_choices_by_act: Array[int] = [3, 2, 1]
## Multiplies the chance of every chance drop (power / equipment / finish from fights).
@export var chance_drop_multiplier := 0.5

@export_group("Elite Relics")
## Enemy relics an elite carries in every act.
@export var elite_relics := 1
## Act 3 maps also get more elites: the normal elite chance is multiplied by this...
@export var act3_elite_chance_multiplier := 2.0
## ...and on this share of act 3 maps one row (from the elite start row on, never the chest row) is ALL elites.
@export_range(0.0, 1.0) var act3_elite_row_chance := 0.5

@export_group("Boss Upgrades")
## The Wall: its creep distance is multiplied by this.
@export var wall_creep_multiplier := 1.5
## Sniper Squad (found by this boss name): total snipers.
@export var sniper_boss_name := "Sniper Squad"
@export var sniper_count := 7
## Trangle: flick spin multiplier and flicks per turn.
@export var trangle_spin_multiplier := 1.5
@export var trangle_flicks := 3
## Slime: pieces each large / medium slime splits into.
@export var slime_pieces := 3
## Skull-o-tron: arms.
@export var skull_arms := 4
## Mad Creator: the floor space that summons `creator_from` summons `creator_to` instead.
@export var creator_from: FigureData
@export var creator_to: FigureData
## Slippery Jim: extra Slippery stacks at the start of the fight.
@export var jim_extra_stacks := 2
## Fat Man: extra hits needed on the stomach.
@export var fat_man_extra_hits := 3
## Boss Upgrades: extra hits each of the Expandler's glass panels needs.
@export var glass_extra_hits := 1
## Boss Upgrades: extra flicks per turn for Fat Man's Lil' Slugger.
@export var slugger_extra_flicks := 1

@export_group("Double Boss")
## The player wins only after beating both act 3 bosses.


func level_name(level: int) -> String:
	return level_names[level] if level >= 0 and level < level_names.size() else "Ascension %d" % level


func level_description(level: int) -> String:
	return level_descriptions[level] if level >= 0 and level < level_descriptions.size() else ""


## Everything that is on at `level`: one line per level from 1 up to it.
func summary(level: int) -> String:
	if level <= 0:
		return "Base game: no extra difficulty."
	var lines: Array[String] = []
	for i in range(1, level + 1):
		lines.append("%d. %s: %s" % [i, level_name(i), level_description(i)])
	return "\n".join(lines)


## The chance in `values` (one per act) for 0-based `act`, optionally shifted to the next act for elites and bosses.
func act_chance(values: Array, act: int) -> float:
	if values.is_empty():
		return 0.0
	return values[clampi(act, 0, values.size() - 1)]


@export_group("Rough Terrain")
## Arena difficulty odds (Easy, Medium, Hard) for act 3 at the Rough Terrain level. Acts 1 and 2 use the next act's normal odds.
@export var terrain_act3_odds := Vector3(20, 40, 40)


## The figure-choice cap for an act (0-based), from Fewer Offers.
func max_figure_choices(act: int) -> int:
	if max_figure_choices_by_act.is_empty():
		return 3
	return max_figure_choices_by_act[clampi(act, 0, max_figure_choices_by_act.size() - 1)]
