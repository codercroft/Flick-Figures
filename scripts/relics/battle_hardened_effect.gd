class_name BattleHardenedEffect
extends RelicEffect
## After every won combat each roster figure permanently gains knockback dealt (RunManager.deck_hardened, per slot;
## a figure that replaces another starts at 0).

@export var gain_per_combat := 0.02


func get_hardened_gain() -> float:
	return gain_per_combat


func on_combat_won(run, _info: Dictionary) -> String:
	run.add_hardened(gain_per_combat)
	return "Battle Hardened: your figures hit %d%% harder in total." % roundi(run.average_hardened() * 100.0)
