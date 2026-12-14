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
	text = "%s\n%s" % [equipment.label, equipment.display_name]
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_theme_font_size_override("font_size", NameFit.fit_size(equipment.display_name, tile_size - 24.0, 24, 14))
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
	var preview := Label.new()
	preview.text = "  %s %s  " % [item.label, item.display_name]
	preview.add_theme_font_size_override("font_size", 34)
	preview.add_theme_color_override("font_color", UiStyle.ON_INK)
	var box := StyleBoxFlat.new()
	box.bg_color = UiStyle.INK
	box.set_corner_radius_all(100)
	preview.add_theme_stylebox_override("normal", box)
	set_drag_preview(preview)
	return {"equipment": item}
