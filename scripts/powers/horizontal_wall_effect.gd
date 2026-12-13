class_name HorizontalWallEffect
extends PowerEffect
## Instant: a wall across the middle of the board, side to side, until your next turn. Refused if a figure is in the way.

## How thick the wall is (px).
@export var thickness := 40.0
## Rounds it lasts (1 = removed when your next turn starts).
@export var rounds := 1


func apply(main, _targets: Array) -> bool:
	var rect: Rect2 = main.board.board_rect
	if not main.arena.add_brick(rect.get_center(), Vector2(rect.size.x, thickness), rounds):
		main.notice("A figure is in the way")
		return false
	return true
