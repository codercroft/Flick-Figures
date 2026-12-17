class_name EquipTile
extends Button
## One stored equipment item in the Inventory's grid. Tap it to read it; press and drag it onto a figure in the
## roster to equip it (the roster accepts the drop). `locked` (in combat) turns dragging off.

## The drag was refused (equipping is locked right now); the Inventory shows why.
signal drag_refused

var item: EquipmentData
var locked := false
## Picked for the tap-to-equip fallback (drawn with a bright border).
var selected := false:
	set(value):
		selected = value
		_apply_styles()


func setup(equipment: EquipmentData, tile_size: float) -> void:
	item = equipment
	custom_minimum_size = Vector2(tile_size, tile_size)
	text = ""
	tooltip_text = "%s: %s" % [equipment.display_name, equipment.description]
	for child in get_children():
		child.queue_free()
	var icon_side := tile_size - 56.0
	var icon := EquipmentIcon.make(equipment, icon_side)
	icon.position = Vector2((tile_size - icon_side) * 0.5, 10.0)
	icon.size = Vector2(icon_side, icon_side)
	add_child(icon)
	# The name sits under the picture (wrapped, shrunk to fit, never squeezed).
	var name_label := NameFit.label(equipment.display_name, 24, UiStyle.INK, tile_size - 16.0, tile_size - 16.0)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_label.position = Vector2(8.0, icon.position.y + icon_side + 2.0)
	name_label.size = Vector2(tile_size - 16.0, tile_size - icon_side - 22.0)
	add_child(name_label)
	_apply_styles()


func _apply_styles() -> void:
	if item == null:
		return
	for state in ["normal", "hover", "pressed", "focus"]:
		var box := UiStyle.outlined_box(UiStyle.CARD if state != "pressed" else UiStyle.GREY_SOFT, 8,
				UiStyle.ORANGE if selected else UiStyle.INK, 10 if selected else 4)
		box.set_content_margin_all(6.0)
		add_theme_stylebox_override(state, box)
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		add_theme_color_override(color_name, UiStyle.INK)
	add_to_group("keep_case")


func _get_drag_data(_at_position: Vector2):
	if item == null:
		return null
	if locked:
		print("[equip] drag of %s refused: equipping is locked right now" % item.display_name)
		drag_refused.emit()
		return null
	var preview := EquipmentIcon.make(item, 120.0)  # (the item's picture follows the finger)
	preview.size = Vector2(120.0, 120.0)
	var holder := Control.new()
	holder.add_child(preview)
	preview.position = Vector2(-60.0, -60.0)
	set_drag_preview(holder)
	return {"equipment": item}
