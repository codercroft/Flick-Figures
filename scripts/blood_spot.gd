class_name BloodSpot
extends Node2D
## A cosmetic red drop left behind by a stabbed figure. Fades out and frees itself.

var size := 7.0
var _age := 0.0
@export var lifetime := 1.6


func _process(delta: float) -> void:
	_age += delta
	if _age >= lifetime:
		queue_free()
	else:
		queue_redraw()


func _draw() -> void:
	var fade := 1.0 - _age / lifetime
	draw_circle(Vector2.ZERO, size, Color(0.7, 0.05, 0.08, 0.75 * fade))
	draw_circle(Vector2(size * 0.9, -size * 0.3), size * 0.45, Color(0.7, 0.05, 0.08, 0.6 * fade))
