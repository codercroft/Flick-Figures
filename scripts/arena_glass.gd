class_name ArenaGlass
extends Resource
## One breakable glass panel of an arena layout (see GlassPanel). Positions are in board space like ArenaWall:
## (0, 0) is the board's top-left corner. Add panels to `ArenaData.glass`, or generate a whole border with `edge_panels()`.

## Center of the rectangle.
@export var position := Vector2.ZERO
## Length and thickness (before rotating).
@export var size := Vector2(300.0, 40.0)
@export_range(-180.0, 180.0) var rotation_degrees := 0.0
## Separate player hits it takes before it breaks (0 = the arena's default, `Arena.glass_default_hits`).
@export var hits := 0


## Panels along the back edge (`across` of them) and both side edges (`down` each), inside the board, `thickness` px thick.
## The bottom edge (the player's side) is left open. Side panels run from under the back row to the bottom of the board.
static func edge_panels(board_size: Vector2, across := 3, down := 3, panel_hits := 3, thickness := 40.0) -> Array[ArenaGlass]:
	var list: Array[ArenaGlass] = []
	var back_width := board_size.x / float(maxi(across, 1))
	for i in across:
		var panel := ArenaGlass.new()
		panel.size = Vector2(back_width, thickness)
		panel.position = Vector2(back_width * (i + 0.5), thickness / 2.0)
		panel.hits = panel_hits
		list.append(panel)
	var side_top := thickness
	var side_height := (board_size.y - side_top) / float(maxi(down, 1))
	for side in 2:
		for j in down:
			var panel := ArenaGlass.new()
			panel.size = Vector2(thickness, side_height)
			var x := thickness / 2.0 if side == 0 else board_size.x - thickness / 2.0
			panel.position = Vector2(x, side_top + side_height * (j + 0.5))
			panel.hits = panel_hits
			list.append(panel)
	return list
