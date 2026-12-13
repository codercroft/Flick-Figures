class_name BigBagEffect
extends RelicEffect
## One more power slot.

@export var extra_slots := 1


func get_extra_power_slots() -> int:
	return extra_slots


func on_acquired(run) -> void:
	run.sync_power_slots()
