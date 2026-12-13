class_name PaintLayer
extends Node2D
## What the Paint Brush's paint looks like (dots joined into a stroke). Arena does the dousing.

var dots: Array[Vector2] = []
var radius := 28.0
var color := Color(0.6, 0.3, 0.85, 0.45)


func add_dot(pos: Vector2) -> void:
	dots.append(pos)
	queue_redraw()


func _draw() -> void:
	for dot in dots:
		draw_circle(dot, radius, color)
