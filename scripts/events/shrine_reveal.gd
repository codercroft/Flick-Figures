class_name ShrineReveal
extends Control
## The awakening of Tian Tian: turning light rays, 首领模式 in big letters (the Noto Sans SC subset used by his effects).

const FONT: Font = preload("res://art/fonts/NotoSansSC-Black-subset.ttf")
## How fast the rays turn (radians per second).
@export var spin := 0.5

var _time := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(0.0, 520.0)


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	var center := size * 0.5
	var pulse := 0.5 + 0.5 * sin(_time * 3.0)
	var rays := 14
	for i in rays:
		var angle := _time * spin + TAU * i / rays
		var width := TAU / rays * 0.35
		var reach := minf(size.x, size.y) * (0.62 + 0.08 * pulse)
		var points := PackedVector2Array([center, center + Vector2.from_angle(angle - width) * reach, center + Vector2.from_angle(angle + width) * reach])
		draw_colored_polygon(points, Color(UiStyle.ORANGE, 0.28))
	draw_circle(center, 150.0 + 12.0 * pulse, Color(UiStyle.ORANGE, 0.35))
	var text := "首领模式"
	var width_px := FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 96).x
	var at := Vector2(center.x - width_px * 0.5, center.y + 34.0)
	draw_string_outline(FONT, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 96, 12, Color(0.05, 0.02, 0.0))
	draw_string(FONT, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 96, Color(1.0, 0.85, 0.3))
