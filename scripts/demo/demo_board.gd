class_name DemoBoard
extends RefCounted
## The little stand-in for Board that abilities read through RunManager.combat.board during a demo.

var board_rect := Rect2()
var deck_rect := Rect2()


func get_table_rect() -> Rect2:
	return board_rect
