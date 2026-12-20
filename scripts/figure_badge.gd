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
var item: EquipmentData:  # the equipment worn (its animated picture on a dark square, like on the table)
	set(value):
		item = value
		queue_redraw()
var item2: EquipmentData:  # the second hand's item (Two Handed)
	set(value):
		item2 = value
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
var counters_slot := -1:  # a deck slot holding an Upgradler: its live counters are drawn along the bottom
	set(value):
		counters_slot = value
		queue_redraw()
var locked := false:
	set(value):
		locked = value
		queue_redraw()


var _shown_frame := -1
var _counts: Array = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## The equipment pictures boil (3 frames, 0.4 s each): redraw only when the frame flips.
func _process(_delta: float) -> void:
	if counters_slot >= 0 and not locked:
		var now := [RunManager.upgradler_deaths, RunManager.upgradler_kills, RunManager.upgradler_squad_kills]
		if UpgradlerBadge.animating() or now != _counts:
			_counts = now
			queue_redraw()
	if (EquipmentIcon.texture_for(item) != null or EquipmentIcon.texture_for(item2) != null) and not locked:
		var frame := EquipmentIcon.frame_now()
		if frame != _shown_frame:
			_shown_frame = frame
			queue_redraw()


func _draw() -> void:
	_draw_figure()
	if counters_slot >= 0 and not locked:  # (after the picture: its early returns must not skip the counters)
		var h := clampf(size.y * 0.28, 24.0, 40.0)
		UpgradlerBadge.draw(self, Vector2(size.x / 2.0, size.y - h * 0.55), size.x + 8.0, h, UpgradlerBadge.for_slot(counters_slot))


func _draw_figure() -> void:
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
	var wanted_filter := picture.canvas_filter() if picture != null else CanvasItem.TEXTURE_FILTER_PARENT_NODE
	if (item != null or item2 != null) and (picture == null or picture.smooth):
		wanted_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS  # (256 px equipment art drawn small)
	if texture_filter != wanted_filter:
		texture_filter = wanted_filter  # (takes effect on the next redraw)
	if not FigureSprite.draw_display(self, data, center, radius):  # its real picture; the circle is only for figures with no art
		draw_circle(center, radius, data.color)
	draw_arc(center, radius - 4.0, 0.0, TAU, 48, Color("0d0d0f"), 8.0, true)
	for i in upgraded:  # upgrade pips: small squares, orange when owned
		var pip := Rect2(center + Vector2(radius * 0.55 - radius * 0.3 * i, -radius * 0.95), Vector2(radius * 0.22, radius * 0.22))
		draw_rect(pip, UiStyle.ORANGE)
		draw_rect(pip, UiStyle.INK, false, 2.0)
	if item != null:
		var badge := Rect2(center + Vector2(radius, radius) * 0.7 - Vector2(radius, radius) * 0.42, Vector2(radius, radius) * 0.84)
		EquipmentIcon.draw_icon(self, item, badge)
		draw_rect(badge, UiStyle.INK, false, 2.0)
	if second_hand:
		var c2 := center + Vector2(-radius, radius) * 0.7
		var badge2 := Rect2(c2 - Vector2(radius, radius) * 0.42, Vector2(radius, radius) * 0.84)
		if item2 != null:
			EquipmentIcon.draw_icon(self, item2, badge2)
			draw_rect(badge2, UiStyle.INK, false, 2.0)
		else:
			draw_rect(badge2, UiStyle.INK, false, 3.0)
	if item_locked and item != null:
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
