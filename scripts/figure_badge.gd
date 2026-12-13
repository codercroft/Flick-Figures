class_name FigureBadge
extends Control
## A figure's picture (colored disc, ring, label and icon, like on the table), or a dark "???" silhouette when
## `locked`. Used by the Compendium grid and the figure page. Set `data` and `locked`, give it a size.

var data: FigureData:
	set(value):
		data = value
		queue_redraw()
## Small extras like on the table: a gold pip for a figure-specific upgrade, the equipment's badge label.
var upgraded := 0:  # the number of upgrade tiers owned (one gold pip each)
	set(value):
		upgraded = value
		queue_redraw()
var item_label := "":
	set(value):
		item_label = value
		queue_redraw()
var item_label2 := "":  # the second hand's item (Two Handed)
	set(value):
		item_label2 = value
		queue_redraw()
var second_hand := false:  # Two Handed is held: draw the second slot (an empty outline when free)
	set(value):
		second_hand = value
		queue_redraw()
var item_locked := false:  # the equipment is permanently attached (a small lock)
	set(value):
		item_locked = value
		queue_redraw()
var bruised := false:  # Bruised for the next combat (a bandage)
	set(value):
		bruised = value
		queue_redraw()
var locked := false:
	set(value):
		locked = value
		queue_redraw()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	if data == null:
		return
	var radius := minf(size.x, size.y) * 0.4
	var center := size / 2.0
	var font := UiStyle.ui_font()
	if locked:
		draw_circle(center, radius, UiStyle.GREY_SOFT)
		draw_arc(center, radius - 4.0, 0.0, TAU, 48, UiStyle.GREY, 6.0, true)
		var font_size := int(radius * 0.8)
		draw_string(font, center + Vector2(-radius, font_size * 0.35), "???", HORIZONTAL_ALIGNMENT_CENTER,
				radius * 2.0, font_size, UiStyle.GREY)
		return
	var picture: FigureSprite = data.sprite if data.sprite != null and data.sprite.is_valid() else null
	var wanted_filter := CanvasItem.TEXTURE_FILTER_PARENT_NODE
	if picture != null:
		wanted_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if picture.smooth else CanvasItem.TEXTURE_FILTER_NEAREST
	if texture_filter != wanted_filter:
		texture_filter = wanted_filter  # (takes effect on the next redraw)
	if picture != null:  # its resting picture instead of the placeholder circle
		var rect := picture.dest_rect(radius)
		draw_texture_rect_region(picture.texture, Rect2(center + rect.position, rect.size), picture.frame_rect(picture.rest_frame()))
	else:
		draw_circle(center, radius, data.color)
	draw_arc(center, radius - 4.0, 0.0, TAU, 48, Color("0d0d0f"), 8.0, true)
	for i in upgraded:  # upgrade pips: small squares, orange when owned
		var pip := Rect2(center + Vector2(radius * 0.55 - radius * 0.3 * i, -radius * 0.95), Vector2(radius * 0.22, radius * 0.22))
		draw_rect(pip, UiStyle.ORANGE)
		draw_rect(pip, UiStyle.INK, false, 2.0)
	if item_label != "":
		var badge_center := center + Vector2(radius, radius) * 0.7
		draw_rect(Rect2(badge_center - Vector2(radius, radius) * 0.26, Vector2(radius, radius) * 0.52), UiStyle.INK)
		draw_string(UiStyle.ui_font(), badge_center + Vector2(-radius * 0.26, radius * 0.1), item_label,
				HORIZONTAL_ALIGNMENT_CENTER, radius * 0.52, int(radius * 0.3), Color.WHITE)
	if second_hand:
		var c2 := center + Vector2(-radius, radius) * 0.7
		if item_label2 != "":
			draw_rect(Rect2(c2 - Vector2(radius, radius) * 0.26, Vector2(radius, radius) * 0.52), UiStyle.INK)
			draw_string(UiStyle.ui_font(), c2 + Vector2(-radius * 0.26, radius * 0.1), item_label2,
					HORIZONTAL_ALIGNMENT_CENTER, radius * 0.52, int(radius * 0.3), Color.WHITE)
		else:
			draw_rect(Rect2(c2 - Vector2(radius, radius) * 0.26, Vector2(radius, radius) * 0.52), UiStyle.INK, false, 3.0)
	if item_locked and item_label != "":
		var at := center + Vector2(radius, radius) * 0.7 + Vector2(radius * 0.2, radius * 0.22)
		draw_arc(at + Vector2(0.0, -radius * 0.05), radius * 0.09, PI, TAU, 10, Color(0.85, 0.85, 0.9), 3.0, true)
		draw_rect(Rect2(at + Vector2(-radius * 0.13, -radius * 0.05), Vector2(radius * 0.26, radius * 0.2)), Color(0.95, 0.8, 0.25))
	if bruised:
		var bc := center + Vector2(-radius, -radius) * 0.6
		draw_rect(Rect2(bc + Vector2(-radius * 0.3, -radius * 0.09), Vector2(radius * 0.6, radius * 0.18)), Color(0.95, 0.8, 0.65))
		draw_rect(Rect2(bc + Vector2(-radius * 0.3, -radius * 0.09), Vector2(radius * 0.6, radius * 0.18)), Color(0.45, 0.25, 0.15), false, 2.0)
	if picture != null and picture.hide_label:
		return
	draw_circle(center + Vector2(-radius, -radius) * 0.3, radius * 0.22, data.color.lightened(0.4))
	var label := data.label if data.label != "" else data.display_name.left(1)
	var ink := data.color.darkened(0.5)
	var label_size := int(radius * (1.0 if label.length() <= 1 else 0.75))
	if data.icon == FigureIcons.Icon.NONE:
		draw_string(font, center + Vector2(-radius, label_size * 0.35), label, HORIZONTAL_ALIGNMENT_CENTER,
				radius * 2.0, label_size, ink)
	else:
		label_size = int(label_size * 0.8)
		draw_string(font, center + Vector2(-radius, -radius * 0.08), label, HORIZONTAL_ALIGNMENT_CENTER,
				radius * 2.0, label_size, ink)
		FigureIcons.draw(self, data.icon, center + Vector2(0.0, radius * 0.46), radius * 0.3, ink)
