class_name HighStatusEffect
extends RelicEffect
## Each figure reward screen has a chance that one of its choices is guaranteed Rare.

@export_range(0.0, 1.0) var chance := 0.4


func get_guaranteed_rare_chance() -> float:
	return chance
