class_name RewardConfig
extends Resource
## Every chance and amount for rewards, in one place. Edit resources/reward_config.tres.
## (Money per surviving figure is RunConfig.income_per_figure.)

@export_group("Figure drafts")
## How many figures a figure reward offers, one entry per act (relics like Trophy Case add more).
## Act 1 is a pure figure draft; later acts swap choices for bonus items (below).
## How many figures the BOSS reward offers (Rare ones you do not own; see RunManager.offer_rewards).
@export var boss_figure_choices := 3
## Skipping a figure pick pays this much, plus `skip_grunt_money` for each Grunt still in the roster.
@export var skip_figure_money := 2
@export var skip_grunt_money := 2
@export var figure_choices_by_act: Array[int] = [3, 3, 3]
## Extra random rewards after a regular combat's or elite's figure draft, one entry per act. Each is
## one of `bonus_item_kinds`.
@export var bonus_items_by_act: Array[int] = [0, 1, 2]
## What a bonus item can be: "power" or "equipment" (Upgrades come only from bosses, the shop and duplicate figures).
@export var bonus_item_kinds: Array[String] = ["power", "equipment"]
## Upgrade steps after an ELITE fight (after the figure draft).
@export var elite_upgrades := 1
## Rarity weights for drafted figures, one entry per act: (common, uncommon, rare). Act 1 is mostly
## common; later acts lean toward rarer figures. The shop's figures use the same weights.
## Figure choices after an ELITE fight roll each slot's rarity with these weights (common, uncommon, rare) in every act.
@export var elite_rarity_weights := Vector3(0.6, 0.35, 0.05)
@export var rarity_weights_by_act: Array[Vector3] = [Vector3(0.75, 0.24, 0.01), Vector3(0.6, 0.32, 0.08), Vector3(0.5, 0.38, 0.12)]

@export_group("Relics")
## Weights (common, uncommon, rare) for relics from chests, elites and the shop. Boss relics never
## show up there.
@export var relic_weights := Vector3(0.65, 0.3, 0.05)

@export_group("Regular combat")
## Bonus drops, rolled after each regular combat win.
## POWER / EQUIPMENT DROPS (like Slay the Spire's potion chance): each has its own hidden chance per run. A combat without
## that drop raises it by `drop_step`, a drop lowers it by `drop_step`; it stays between `drop_min` and `drop_max`.
@export_range(0.0, 1.0) var drop_start_chance := 0.25
@export_range(0.0, 1.0) var drop_step := 0.1
@export_range(0.0, 1.0) var drop_min := 0.05
@export_range(0.0, 1.0) var drop_max := 0.75

@export_group("Elite")
## Extra money on top of the per-figure income.
@export var elite_bonus_money := 2
## Guaranteed random relics.
@export var elite_guaranteed_relics := 1
## Elites use the same counters with this added to the roll (the counters themselves are not changed by it).
@export_range(0.0, 1.0) var elite_drop_bonus := 0.15
## Chance of a general finish (the player picks which figure gets it).
@export_range(0.0, 1.0) var elite_finish_chance := 0.2

@export_group("Harder fight (after a lost minigame)")
## When a minigame loss made a fight harder, winning that fight also pays this much extra money...
## A fight made harder by The Gamer also adds one extra Upgrade step.
@export var harder_fight_extra_upgrade := true
@export var harder_fight_bonus_money := 5
## ...and gives one extra guaranteed item of one of these kinds ("power", "equipment" or "finish"), picked at random.
@export var harder_fight_item_kinds: Array[String] = ["power", "equipment", "finish"]

@export_group("Boss")
@export var boss_bonus_money := 5
## Pick 1 of this many relics.
@export var boss_relic_choices := 3
## A boss gives this many finishes and this many Upgrade steps.
@export var boss_finishes := 1
@export var boss_upgrades := 1
## The guaranteed extra item is a power or an equipment item: this is the power chance.
@export_range(0.0, 1.0) var boss_power_chance := 0.5


## Figure choices for a figure reward in `act` (0 = act 1), before relic bonuses.
func figure_choices(act: int) -> int:
	return figure_choices_by_act[clampi(act, 0, figure_choices_by_act.size() - 1)] if not figure_choices_by_act.is_empty() else 3


## Bonus random items after the figure draft in `act`.
func bonus_items(act: int) -> int:
	return bonus_items_by_act[clampi(act, 0, bonus_items_by_act.size() - 1)] if not bonus_items_by_act.is_empty() else 0


## Weights (common, uncommon, rare) for drafts in `act` (0 = act 1).
func rarity_weights(act: int) -> Vector3:
	if rarity_weights_by_act.is_empty():
		return Vector3(1.0, 1.0, 1.0)
	return rarity_weights_by_act[clampi(act, 0, rarity_weights_by_act.size() - 1)]
