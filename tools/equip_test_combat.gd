extends Node
## A stand-in for Main in tools/equip_test.gd: whether equipment may change, and a record of refresh_equipment calls.
var swap_ok := false
var refreshed: Array[int] = []
var turret_side := 0


func can_swap_equipment() -> bool:
	return swap_ok


func refresh_equipment(slot: int) -> void:
	refreshed.append(slot)
