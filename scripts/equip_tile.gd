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
	add_theme_font_size_override("font_size", 24)
	_apply_styles()


func _apply_styles() -> void:
	if item == null:
		return
	for state in ["normal", "hover", "pressed", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = item.color.darkened(0.2) if state != "pressed" else item.color
		box.set_corner_radius_all(18)
		box.set_border_width_all(10 if selected else 4)
		box.border_color = Color(1.0, 0.92, 0.3) if selected else item.color.lightened(0.3)
		add_theme_stylebox_override(state, box)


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
	preview.add_theme_color_override("font_color", Color.WHITE)
	var box := StyleBoxFlat.new()
	box.bg_color = item.color.darkened(0.3)
	box.set_corner_radius_all(14)
	preview.add_theme_stylebox_override("normal", box)
	set_drag_preview(preview)
	return {"equipment": item}
