class_name ItemIcon
extends Control
## A small square picture for a relic, equipment item, power or finish in the Compendium: a tile with a glyph (relics)
## or a short label. `locked` draws a grey tile with a question mark. Passive items are white tiles with a thick
## black outline; `color` only shows as a thin accent bar at the bottom.

var color := Color(0.8, 0.8, 0.85)
var label := "?"
var border := Color.WHITE
var square := false  # (kept for callers; every icon is a square tile now)
var glyph := -1  # a UiIcons glyph; -1 = show `label` instead
var locked := false:
	set(value):
		locked = value
		queue_redraw()


func _init() -> void:
	custom_minimum_size = Vector2(110.0, 110.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var side := minf(size.x, size.y) - 4.0
	var box := Rect2(size * 0.5 - Vector2(side, side) * 0.5, Vector2(side, side))
	draw_rect(box, UiStyle.GREY_SOFT if locked else UiStyle.WHITE)
	draw_rect(box.grow(-3.0), UiStyle.GREY if locked else UiStyle.INK, false, 5.0)
	if not locked:
		draw_rect(Rect2(box.position.x + 5.0, box.end.y - 13.0, box.size.x - 10.0, 8.0), color)
	var ink := UiStyle.GREY if locked else UiStyle.INK
	if glyph >= 0 and not locked:
		UiIcons.draw(self, glyph, Rect2(box.position, box.size - Vector2(0.0, 6.0)), ink, UiStyle.WHITE)
		return
	var text := "?" if locked else label
	var font_size := int(side * (0.5 if text.length() <= 1 else 0.38))
	draw_string(UiStyle.body_font(), Vector2(box.position.x, box.get_center().y + font_size * 0.35), text,
			HORIZONTAL_ALIGNMENT_CENTER, box.size.x, font_size, ink)
