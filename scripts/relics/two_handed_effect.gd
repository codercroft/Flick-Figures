class_name TwoHandedEffect
extends RelicEffect
## Every figure can hold 2 equipment items (RunManager.equipment_slots). Without the relic, second items go to storage.

@export var extra_slots := 1


func get_extra_equipment_slots() -> int:
	return extra_slots
