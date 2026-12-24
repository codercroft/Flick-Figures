class_name UpgradeTreeView
extends VBoxContainer
## A figure's upgrade tree drawn as two rows of three boxes (one row per path). Box colors: owned (green),
## available (gold), locked (grey). Tap a box to read its description; `box_selected` tells the parent which one.
## Used by the Inventory, the Compendium figure page and the Upgrade reward step.

signal box_selected(path: int, tier: int, state: String)

## Box look: owned = orange fill, available = white with a thick outline, locked = grey dashed.
var OWNED: Color = UiStyle.ORANGE
var AVAILABLE: Color = UiStyle.CARD
var LOCKED: Color = UiStyle.GREY

@export var box_height := 120.0
@export var font_size := 26

var selected := Vector2i(-1, 0)  # (path, tier) of the tapped box
var _boxes: Array[Dictionary] = []
var _buttons := {}
var _tree: UpgradeTree
var _description: Label
var _greed := false  # Greedy Gus' endless upgrade


## `state` = (path, tier) the figure has now (RunManager.NO_UPGRADE for none).
## `greed_level` = Greedy Gus' Greed level (shown on his one endless box).
## `both_paths` = the figure may take both paths (the Two-Tone finish; `RunManager.slot_both_paths(slot)`).
func setup(figure: FigureData, state: Vector2i, greed_level := 0, both_paths := false) -> void:
	for child in get_children():
		child.queue_free()
	_buttons.clear()
	_tree = RunManager.tree_for(figure)
	if _tree == null:
		var none := Label.new()
		none.text = "No upgrades for this figure."
		add_child(none)
		if RunManager.state_wild(state) > 0:  # (a Wild Card works on any figure, Grunts too)
			_description = Label.new()
			_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_description.add_theme_font_size_override("font_size", font_size)
			_description.text = "Tap the box for details."
			_add_wild_row(state)
			add_child(_description)
		return
	_boxes = RunManager.upgrade_boxes(figure, state, both_paths)
	_greed = figure.greed_factor > 0.0
	add_theme_constant_override("separation", 6)
	for path in 2:
		if _tree.tiers(path).is_empty():
			continue  # a one-path figure (Upgradler, Tian Tian, Greedy Gus): no second row
		var title := Label.new()
		title.text = "%s%s" % [_tree.path_name(path), "  (locked)" if state.x >= 0 and state.x != path and not both_paths and not RunManager.relic_both_paths() else ""]
		if figure.greed_factor > 0.0:
			title.text = "%s (endless): level %d" % [_tree.path_name(path), greed_level]
		title.add_theme_font_size_override("font_size", font_size)
		add_child(title)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		add_child(row)
		for box in _boxes:
			if box.path != path:
				continue
			var button := Button.new()
			button.text = "%d\n%s" % [box.tier, box.upgrade.display_name]
			if figure.greed_factor > 0.0:
				button.text = "Greed x%d\nnext: x%d" % [greed_level, greed_level + 1]
			button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.custom_minimum_size = Vector2(0.0, box_height)
			button.add_theme_font_size_override("font_size", NameFit.fit_size(box.upgrade.display_name, 270.0, font_size, 16))
			button.add_to_group("keep_case")
			_style(button, box.state, false)
			button.pressed.connect(_on_box.bind(box.path, box.tier))
			row.add_child(button)
			_buttons[Vector2i(box.path, box.tier)] = button
	_add_wild_row(state)
	_description = Label.new()
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.add_theme_font_size_override("font_size", font_size)
	_description.custom_minimum_size = Vector2(0.0, 110.0)
	_description.text = "Tap a box for details."
	add_child(_description)


## The third, one-box path: a Wild Card upgrade from another figure (only shown when the figure holds one).
func _add_wild_row(state: Vector2i) -> void:
	var id := RunManager.state_wild(state)
	if id <= 0:
		return
	var upgrade := WildCard.upgrade(id)
	var source := WildCard.source_figure(id)
	var title := Label.new()
	title.text = "Wild Card"
	title.add_theme_font_size_override("font_size", font_size)
	add_child(title)
	var button := Button.new()
	button.text = "%s\n(%s)" % [upgrade.display_name, source.display_name if source != null else "?"]
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = Vector2(0.0, box_height)
	button.add_theme_font_size_override("font_size", NameFit.fit_size(upgrade.display_name, 500.0, font_size, 16))
	button.add_to_group("keep_case")
	_style(button, "owned", false)
	if source != null:  # the source figure's icon on the left
		var icon := Control.new()
		icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.draw.connect(func() -> void: FigureIcons.draw(icon, source.icon, Vector2(48.0, icon.size.y * 0.5), 26.0, UiStyle.INK))
		button.add_child(icon)
	button.pressed.connect(_on_wild.bind(upgrade, source))
	add_child(button)


func _on_wild(upgrade: UpgradeData, source: FigureData) -> void:
	_description.text = "Wild Card: %s (from %s)\n%s" % [upgrade.display_name, source.display_name if source != null else "?", upgrade.description]
	box_selected.emit(2, 1, "owned")


func _style(button: Button, state: String, picked: bool) -> void:
	var fill: Color = {"owned": OWNED, "available": AVAILABLE, "locked": UiStyle.GREY_SOFT}[state]
	var box := UiStyle.outlined_box(fill, 8, UiStyle.ORANGE if picked and state != "owned" else UiStyle.INK, 8 if picked else 4)
	if state == "locked":
		box = UiStyle.outlined_box(fill, 8, UiStyle.GREY, 3)
	box.set_content_margin_all(8.0)
	for name in ["normal", "hover", "pressed", "focus", "disabled"]:
		button.add_theme_stylebox_override(name, box)
	var ink := UiStyle.GREY if state == "locked" else UiStyle.INK
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(color_name, ink)


func _on_box(path: int, tier: int) -> void:
	selected = Vector2i(path, tier)
	for key in _buttons:
		_style(_buttons[key], _box(key.x, key.y).state, key == selected)
	var box := _box(path, tier)
	_description.text = "%s (tier %d, %s)\n%s" % [box.upgrade.display_name, tier, box.state, box.upgrade.description]
	if _greed:
		_description.text = "%s (endless, always available)\n%s" % [box.upgrade.display_name, box.upgrade.description]
	box_selected.emit(path, tier, box.state)


func _box(path: int, tier: int) -> Dictionary:
	for box in _boxes:
		if box.path == path and box.tier == tier:
			return box
	return {}


## The state ("owned", "available", "locked") of the tapped box, or "".
func selected_state() -> String:
	return _box(selected.x, selected.y).get("state", "")
