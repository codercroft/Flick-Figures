class_name LuckyDipEffect
extends RelicEffect
## At the start of each combat one random figure with no equipment gets a random compatible item for that
## combat only (RunManager.roll_temporary_equipment, spawned by Main._spawn_players; never stored in the deck).


func gives_temporary_equipment() -> bool:
	return true
