class_name RelicEffect
extends Resource
## Base class for relic effects. Override the hooks you need; every default does nothing.
## RunManager asks all held relics at the right moments (see its relic_* functions), so a new
## relic only needs a subclass here. `RunManager.combat` is the Main node while a combat runs.


## The relic was just added to the run (e.g. Extra Pocket adds a deck slot).
func on_acquired(_run) -> void:
	pass


## --- Combat: stat calculations ---

## Multiplies the size of every explosion.
func get_explosion_radius_multiplier() -> float:
	return 1.0


## Multiplies the force of a flick by the player's `figure` (main = the Main node).
func get_flick_power_multiplier(_main, _figure: Figure) -> float:
	return 1.0


## Multiplies the damping of the player's figures (above 1 = they stop sooner).
func get_player_damping_multiplier() -> float:
	return 1.0


## Multiplies how much knockback `figure` takes (`source` is whoever hit it or exploded, or null).
func get_knockback_taken_multiplier(_figure: Figure, _source: Figure) -> float:
	return 1.0


## Multiplies the strength of magnet-type pulls.
func get_pull_multiplier() -> float:
	return 1.0


## --- Combat: rules and events ---

## True turns on the old reload rule.
## Costume Change: equipment can be swapped in the Inventory during combat (own idle turn only).
func enables_combat_equip() -> bool:
	return false


func enables_reload() -> bool:
	return false


## True makes the aim line show the first bounce.
func shows_aim_bounce() -> bool:
	return false


## The enemy's first turn of a combat is about to start (before its first shot). Return how many seconds the
## enemy should wait (for an animation), 0 for none.
func on_first_enemy_turn(_main) -> float:
	return 0.0


## An enemy turn is about to start (player-held relic). `index` counts enemy turns this combat from 0 (1 = the second).
## Return how many seconds the enemy should wait (for an animation), 0 for none.
func on_enemy_turn_start(_main, _index: int) -> float:
	return 0.0


## The same for an ENEMY-held relic: a player turn is about to start (`index` 0 = the first, 1 = the second).
func on_player_turn_start(_main, _index: int) -> void:
	pass


## True: on the player's first turn of each combat they flick twice (Out the Gate).
func grants_first_turn_extra_flick() -> bool:
	return false


## Explosions set off by the side that holds this relic Douse the opposing figures they push: {rounds, knockback} or {}.
func get_explosion_douse() -> Dictionary:
	return {}


## --- Enemy relics (act 3 elites): the same relics, written for the enemy side. Defaults do nothing. ---

## Multiplies the flick power of an ENEMY figure (main = the Main node).
func get_enemy_flick_power_multiplier(_main, _figure: Figure) -> float:
	return 1.0


## Multiplies the knockback taken by `figure` (either side) while the enemy side carries this relic.
func get_enemy_knockback_taken_multiplier(_figure: Figure, _source: Figure) -> float:
	return 1.0


## Multiplies the damping of enemy figures.
func get_enemy_damping_multiplier() -> float:
	return 1.0


## Multiplies the size of explosions made by the enemy side.
func get_enemy_explosion_radius_multiplier() -> float:
	return 1.0


## Lizard's Foot: a lost fight restarts from the beginning once (the relic is used up).
func restarts_on_loss() -> bool:
	return false


## One of the player's figures is about to be knocked off. Return true to save it.
func on_player_figure_falling(_main, _figure: Figure) -> bool:
	return false


## Lucky Dip: at the start of each combat one figure with no equipment gets a random item for that combat only.
func gives_temporary_equipment() -> bool:
	return false


## Crossroads: figures can take upgrades from both paths of their tree.
func upgrades_both_paths() -> bool:
	return false


## Multiplies every shop price (Coupon Book).
func get_shop_price_multiplier() -> float:
	return 1.0


## --- Run: rewards ---

## Extra money after every won combat.
func get_income_bonus() -> int:
	return 0


## Extra money per figure still on the table after a won combat (on top of the normal income per figure).
func get_income_per_figure_bonus() -> int:
	return 0


## Extra choices on a figure reward screen.
func get_reward_choice_bonus() -> int:
	return 0


## A combat was won. `info` has "figures_lost". Return a short message for the reward screen, or "".
func on_combat_won(_run, _info: Dictionary) -> String:
	return ""


## --- Newer hooks ---

## Multiplies the mass of every player figure (Big Backed).
func get_player_mass_multiplier() -> float:
	return 1.0


## Extra power slots (Big Bag).
func get_extra_power_slots() -> int:
	return 0


## Extra equipment items each figure can hold (Two Handed).
func get_extra_equipment_slots() -> int:
	return 0


## Scapegoat: above 0 spawns a decoy of this mass at the start of each combat.
func get_decoy_mass() -> float:
	return 0.0


## Battle Hardened: knockback dealt every roster figure gains after a won combat (0.02 = +2%).
func get_hardened_gain() -> float:
	return 0.0


## High Status: chance that a figure reward screen has one choice guaranteed Rare.
func get_guaranteed_rare_chance() -> float:
	return 0.0


## Pool Party: multiplies the knockback a Doused ENEMY figure takes (on top of the Douse itself).
func get_doused_enemy_knockback_multiplier() -> float:
	return 1.0


## Smoke Screen: extra aim error (degrees) for every enemy shot right now (main = the Main node).
func get_enemy_aim_error_degrees(_main) -> float:
	return 0.0
