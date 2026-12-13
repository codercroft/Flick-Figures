class_name RaritySeal
extends Control
## A round seal for a rarity: a ring of small text around a central glyph (Common star, Uncommon sun, Rare bolt).
## `RaritySeal.make(rarity, size)`. Rarity colors only show as a thin ring accent.

const WORDS := ["COMMON", "UNCOMMON", "RARE"]
const GLYPHS := [UiIcons.Glyph.STAR, UiIcons.Glyph.SUN, UiIcons.Glyph.BOLT]

var rarity := 0:
	set(value):
		rarity = value
		queue_redraw()
## Text around the ring after the rarity word.
var motto := "FLICK FIGURES"


static func make(rarity_id: int, size := 120.0) -> RaritySeal:
	var seal := RaritySeal.new()
	seal.rarity = rarity_id
	seal.custom_minimum_size = Vector2(size, size)
	seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return seal


func _draw() -> void:
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.5 - 2.0
	draw_circle(center, radius, UiStyle.WHITE)
	draw_arc(center, radius - 1.5, 0.0, TAU, 64, UiStyle.INK, 3.0)
	draw_arc(center, radius * 0.62, 0.0, TAU, 48, UiStyle.INK, 2.0)
	draw_arc(center, radius * 0.62 + 4.0, 0.0, TAU, 48, UiStyle.rarity_color(rarity), 2.0)
	# The ring of text: "COMMON · FLICK FIGURES ·" spread over the full circle.
	var text := "%s  %s  " % [WORDS[clampi(rarity, 0, 2)], motto]
	var font := UiStyle.body_font(0.0)
	var font_size := int(maxf(radius * 0.19, 8.0))
	var text_radius := radius * 0.81
	for i in text.length():
		var angle := -PI * 0.5 + TAU * float(i) / text.length()
		var ch := text.substr(i, 1)
		var w := font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		draw_set_transform(center + Vector2(cos(angle), sin(angle)) * text_radius, angle + PI * 0.5, Vector2.ONE)
		draw_string(font, Vector2(-w * 0.5, font_size * 0.35), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, UiStyle.INK)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	UiIcons.draw(self, GLYPHS[clampi(rarity, 0, 2)], Rect2(center - Vector2(radius, radius) * 0.55, Vector2(radius, radius) * 1.1), UiStyle.INK, UiStyle.WHITE)
