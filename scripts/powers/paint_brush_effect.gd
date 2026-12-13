class_name PaintBrushEffect
extends PowerEffect
## Draw on the board with your finger: dousing paint (enemies touching it are Doused). Lasts the rest of the combat.
## The drawing itself is handled by Main (`_begin_paint` ...) and Arena (`add_paint_dot`).

## Total paint: area in px^2 (about one Alchemist zone, radius 150).
@export var paint_area := 70000.0
## Width of the brush line (px).
@export var brush_width := 56.0
## The Douse an enemy gets from touching the paint: knockback multiplier and rounds (shares the Doused status).
@export var douse_knockback := 1.3
@export var douse_rounds := 2


func _init() -> void:
	target_mode = Target.DRAW
	prompt = "Draw on the board with your finger, lift to finish"
