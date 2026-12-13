class_name ItemIcon
extends Control
## A small round picture for a relic, equipment item, power or finish in the Compendium: a colored disc with a short label.
## `locked` draws a dark silhouette with a question mark.

var color := Color(0.8, 0.8, 0.85)
var label := "?"
var border := Color.WHITE
var square := false  # powers are rounded squares
var locked := false:
	set(value):
		locked = value
		queue_redraw()


func _init() -> void:
	custom_minimum_size = Vector2(110.0, 110.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var center := size / 2.0
	var radius := minf(size.x, size.y) / 2.0 - 4.0
	var fill := Color(0.12, 0.13, 0.17) if locked else color
	var ring := Color(0.25, 0.27, 0.33) if locked else border
	if square:
		var rect := Rect2(center - Vector2(radius, radius), Vector2(radius, radius) * 2.0)
		draw_rect(rect, fill)
		draw_rect(rect, ring, false, 5.0)
	else:
		draw_circle(center, radius, fill)
		draw_arc(center, radius, 0.0, TAU, 40, ring, 5.0, true)
	var text := "?" if locked else label
	var font_size := int(radius * (0.95 if text.length() <= 1 else 0.7))
	var ink := Color(0.4, 0.42, 0.5) if locked else (Color.BLACK if fill.get_luminance() > 0.5 else Color.WHITE)
	draw_string(ThemeDB.fallback_font, Vector2(center.x - radius, center.y + font_size * 0.35), text, HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, font_size, ink)
