class_name InventoryScreen
extends Control
## The full-screen Inventory (opened by the top bar's Inventory button, hosted by the RunInfo autoload).
## From the bottom up: the ROSTER in deck order (a DeckStrip, styled like the deck in combat), a details box for
## whatever was tapped, and above them big colored tabs that fill the rest: Equipment (stored items: drag one onto a
## figure to equip it; tap an equipped item's badge on a figure to unequip it), Powers (each slot has a Discard with a
## short confirm; works anywhere, also in combat) and Relics (read-only, tap for the description).
## Outside combat the roster can be reordered by dragging (that order is the starting positions on the deck).
## In combat reordering and equipping are locked unless the Costume Change relic is held, on your own idle turn (a note says so); viewing and discarding powers still work.

signal closed
signal main_menu_requested
signal powers_changed

const TAB_NAMES := ["Equipment", "Powers", "Relics"]
const TAB_COLORS := [Color(0.9, 0.5, 0.25), Color(0.3, 0.75, 0.45), Color(0.7, 0.45, 0.9)]
var BACKGROUND: Color = UiStyle.PAPER

@export var tile_size := 210.0
## Pixels a finger must move before an Inventory page scrolls (keeps item drags from turning into scrolls).
@export var scroll_deadzone := 90
@export var roster_height := 190.0
@export var details_height := 660.0

var _tab := 0
var _pages: Array[Control] = []
var _tab_buttons: Array[Button] = []
var _note := Label.new()
var _details := Label.new()
var _item_icon := EquipmentIcon.new()  # the picture of the item shown in the details box
var _demo := DemoView.new()  # a looping live demo of the selected figure (not during a fight)
var _tree_view := UpgradeTreeView.new()  # the selected figure's two upgrade paths
var _unequip_button := Button.new()
var _strip := DeckStrip.new()
var _equipment_grid := GridContainer.new()
var _powers_box := VBoxContainer.new()
var _relics_grid := GridContainer.new()
var _selected_tile := -1  # the equipment tile picked for tap-to-equip (index into the stored items), -1 = none
var _confirming_power := -1  # the power slot whose Discard is waiting for a confirm


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.color = BACKGROUND
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.gui_input.connect(_on_empty_space_input)
	add_child(background)
	var insets := SafeArea.insets()
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.offset_left = 24.0 + insets.left
	column.offset_right = -(24.0 + insets.right)
	column.offset_top = 16.0 + insets.top
	column.offset_bottom = -(20.0 + insets.bottom)
	column.add_theme_constant_override("separation", 12)
	add_child(column)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	column.add_child(header)
	var title := Label.new()
	title.text = "Inventory"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	TitleStyle.label(title, 48)
	header.add_child(title)
	var menu_pill := _header_button("Main menu", 250.0, main_menu_requested.emit)
	menu_pill.theme_type_variation = &"SecondaryButton"
	header.add_child(menu_pill)
	header.add_child(IconTile.make(UiIcons.Glyph.CLOSE, IconTile.Kind.BLACK, 84.0, closed.emit))

	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 8)
	column.add_child(tab_row)
	for i in TAB_NAMES.size():
		var button := Button.new()
		button.text = TAB_NAMES[i]
		button.custom_minimum_size = Vector2(0.0, 110.0)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 36)
		button.pressed.connect(func() -> void:
			_select_tab(i)
			_tab_tip(i))
		tab_row.add_child(button)
		_tab_buttons.append(button)

	_note.add_theme_font_size_override("font_size", 26)
	_note.add_theme_color_override("font_color", UiStyle.INK_SOFT)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_note)

	var content := Control.new()  # the pages share this space, one visible at a time
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(content)
	_pages.append(_scrolling_page(content, _equipment_grid, 4))
	_pages.append(_scrolling_page(content, _powers_box, 0))
	_pages.append(_scrolling_page(content, _relics_grid, 5))

	var details_panel := PanelContainer.new()
	details_panel.custom_minimum_size = Vector2(0.0, details_height)
	var box := UiStyle.card_box()
	box.set_content_margin_all(14.0)
	details_panel.add_theme_stylebox_override("panel", box)
	column.add_child(details_panel)
	var details_scroll := ScrollContainer.new()
	details_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	details_panel.add_child(details_scroll)
	var details_row := VBoxContainer.new()
	details_row.add_theme_constant_override("separation", 8)
	details_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details_scroll.add_child(details_row)
	_demo.view_height = 260.0
	_demo.hide()
	details_row.add_child(_demo)
	_item_icon.custom_minimum_size = Vector2(150.0, 150.0)
	_item_icon.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_item_icon.hide()
	details_row.add_child(_item_icon)
	_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_details.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_details.add_theme_font_size_override("font_size", 28)
	details_row.add_child(_details)
	_tree_view.box_height = 84.0
	_tree_view.font_size = 22
	_tree_view.hide()
	details_row.add_child(_tree_view)
	_unequip_button.text = "Unequip"
	_unequip_button.custom_minimum_size = Vector2(0.0, 70.0)
	_unequip_button.add_theme_font_size_override("font_size", 30)
	_unequip_button.pressed.connect(_on_unequip_pressed)
	details_row.add_child(_unequip_button)

	_strip.strip_height = roster_height
	_strip.slot_pressed.connect(_on_slot_pressed)
	_strip.item_dropped.connect(_on_item_dropped)
	_strip.item_tapped.connect(_on_item_tapped)
	_strip.item_dragged_off.connect(_on_item_dragged_off)
	_strip.reordered.connect(refresh)
	column.add_child(_strip)
	_select_tab(0)


## Rebuilds everything from RunManager (call when the screen opens).
func open(tab := 0, selected = null) -> void:
	_confirming_power = -1
	_selected_tile = -1
	refresh()
	_select_tab(clampi(tab, 0, TAB_NAMES.size() - 1))
	_tab_tip(clampi(tab, 0, TAB_NAMES.size() - 1))
	_details.text = "Tap a figure to see all about it."
	_set_item_icon(null)
	_tree_view.hide()
	_demo.hide()
	_strip.selected = -1
	_unequip_button.hide()
	if selected is RelicData:
		_details.text = _relic_text(selected)


## The one-time tip for a tab (above the Inventory overlay).
func _tab_tip(tab: int) -> void:
	var tips := ["Drag equipment onto figures. Each figure wears one item.", "Powers are used in a fight. Discard one here to make room.",
			"Relics work by themselves for the rest of the run."]
	if tab < tips.size():
		Tutorial.tip(RunInfo, "inventory_%d" % tab, tips[tab], 110)


func refresh() -> void:
	if _selected_tile >= RunManager.equipment_inventory.size():
		_selected_tile = -1  # (the picked item is gone)
	var in_combat := RunManager.in_combat()
	var equip_locked := not RunManager.equipment_change_allowed()
	_strip.reorderable = not in_combat
	_strip.drop_enabled = true  # (always delivered: a refused drop is explained by _try_equip)
	_strip.drop_check = _equip_block_reason
	_note.text = ("In combat: rearranging is locked, and equipping is locked until your turn (Costume Change)." if RunManager.relic_enables_combat_equip()
			else "In combat: rearranging and equipping are locked. You can still look around and discard powers.") if in_combat else "Drag a figure to rearrange the deck. Drag an item onto a figure to equip it, or tap the item and then the figure. Tap an item's badge on a figure to unequip it."
	if RunManager.team_bonus_text() != "":
		_note.text += "\n" + RunManager.team_bonus_text()
	_strip.refresh()
	_fill_equipment(equip_locked)
	_fill_powers()
	_fill_relics()
	_update_unequip_button()


# --- Pages -----------------------------------------------------------------------------

func _scrolling_page(parent: Control, content: Container, columns: int) -> Control:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# A finger must travel this far before the page scrolls, so pressing an item and dragging it toward the roster starts a drag
	# instead of a scroll.
	scroll.scroll_deadzone = scroll_deadzone
	scroll.gui_input.connect(_on_empty_space_input)
	parent.add_child(scroll)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if content is GridContainer:
		content.columns = columns
		content.add_theme_constant_override("h_separation", 12)
		content.add_theme_constant_override("v_separation", 12)
	else:
		content.add_theme_constant_override("separation", 12)
	scroll.add_child(content)
	return scroll


func _select_tab(index: int) -> void:
	_tab = index
	for i in _pages.size():
		_pages[i].visible = i == index
	for i in _tab_buttons.size():
		var active := i == index
		_tab_buttons[i].theme_type_variation = &"" if active else &"SecondaryButton"
		_tab_buttons[i].add_to_group("keep_case")


func _fill_equipment(equip_locked: bool) -> void:
	_clear(_equipment_grid)
	if RunManager.equipment_inventory.is_empty():
		var empty := Label.new()
		empty.text = "No stored equipment."
		empty.add_theme_font_size_override("font_size", 30)
		_equipment_grid.add_child(empty)
		return
	for index in RunManager.equipment_inventory.size():
		var item: EquipmentData = RunManager.equipment_inventory[index]
		var tile := EquipTile.new()
		tile.setup(item, tile_size)
		tile.locked = equip_locked
		tile.selected = index == _selected_tile
		tile.pressed.connect(_on_tile_pressed.bind(index))
		tile.drag_refused.connect(func(): _notice(_equip_block_reason(-1, item)))
		_equipment_grid.add_child(tile)


func _fill_powers() -> void:
	_clear(_powers_box)
	for slot in RunManager.powers.size():
		var power: PowerData = RunManager.powers[slot]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		_powers_box.add_child(row)
		var label := Label.new()
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = 160.0
		label.add_theme_font_size_override("font_size", 30)
		row.add_child(label)
		if power == null:
			label.text = "Slot %d: empty" % (slot + 1)
			label.add_theme_color_override("font_color", UiStyle.GREY)
		elif _confirming_power == slot:
			label.text = "Discard %s?" % power.display_name
			row.add_child(_row_button("Yes", false, _discard_power.bind(slot)))
			row.add_child(_row_button("No", true, _confirm_power.bind(-1)))
		else:
			label.text = "Slot %d: %s\n%s" % [slot + 1, power.display_name, power.description]
			row.add_child(_row_button("Discard", true, _confirm_power.bind(slot)))


func _fill_relics() -> void:
	_clear(_relics_grid)
	if RunManager.relics.is_empty():
		var empty := Label.new()
		empty.text = "You have no relics yet."
		empty.add_theme_font_size_override("font_size", 30)
		_relics_grid.add_child(empty)
		return
	for relic in RunManager.relics:
		var tile := IconTile.make(UiIcons.relic_glyph(relic.display_name), IconTile.Kind.OUTLINE, 150.0)
		tile.accent = relic.rarity_color()
		tile.pressed.connect(func(): _details.text = _relic_text(relic); _set_item_icon(null); _tree_view.hide())
		_relics_grid.add_child(tile)


# --- Actions ---------------------------------------------------------------------------

## The demo of the selected figure, with the upgrades it owns.
## Shows (or hides, with null) the equipment picture above the details text.
func _set_item_icon(item: EquipmentData) -> void:
	_item_icon.item = item
	_item_icon.visible = item != null


func _show_demo(slot: int) -> void:
	_demo.show()
	_demo.show_figure(RunManager.deck[slot], RunManager.deck_upgrade[slot])


func _show_tree(slot: int) -> void:
	_tree_view.show()
	_tree_view.setup(RunManager.deck[slot], RunManager.deck_upgrade[slot], RunManager.greed_level(slot), RunManager.slot_both_paths(slot))


func _on_slot_pressed(slot: int) -> void:
	if _selected_tile >= 0 and _selected_tile < RunManager.equipment_inventory.size():
		_try_equip(slot, RunManager.equipment_inventory[_selected_tile])
		return
	_details.text = _figure_text(slot)
	_set_item_icon(RunManager.deck_equipment[slot])
	_show_demo(slot)
	_show_tree(slot)
	_update_unequip_button()


## Why `item` cannot be equipped on `slot` right now ("" = it can). `slot` -1 = only the general checks.
func _equip_block_reason(slot: int, item: EquipmentData) -> String:
	if not RunManager.equipment_change_allowed():
		if not RunManager.in_combat():
			return "Equipment can't be changed right now."
		if RunManager.relic_enables_combat_equip():
			return "Wait for your own turn: equipment can only change then (Costume Change)."
		return "Equipment is locked during a fight (the Costume Change relic would allow it on your own turn)."
	var held_reason := RunManager.equip_block_reason(slot)
	if held_reason != "":
		return held_reason
	if slot >= 0 and not RunManager.equipment_inventory.has(item):
		return "%s is not in storage any more." % item.display_name
	return ""


## Shows a short message in the note line and the details box.
func _notice(text: String) -> void:
	_note.text = text
	_details.text = text


## The one way an item gets onto a figure (a drop or a tap). Refusals say why, in the message line and the log.
func _try_equip(slot: int, item: EquipmentData) -> bool:
	_select_tile(-1)
	var reason := _equip_block_reason(slot, item)
	if reason != "":
		print("[equip] %s on slot %d refused: %s" % [item.display_name, slot + 1, reason])
		_notice(reason)
		return false
	if not RunManager.equip(item, slot):
		print("[equip] %s on slot %d failed: RunManager.equip returned false" % [item.display_name, slot + 1])
		_notice("Could not equip %s." % item.display_name)
		return false
	_sync_combat(slot)
	refresh()
	_strip.selected = slot
	_details.text = "%s equipped.\n\n%s" % [item.display_name, _figure_text(slot)]
	_show_tree(slot)
	_update_unequip_button()
	return true


func _on_item_dropped(slot: int, item: EquipmentData) -> void:
	_try_equip(slot, item)


## Tap fallback: tap an item to pick it (highlighted), then tap a figure. Tap it again to cancel.
func _on_tile_pressed(index: int) -> void:
	if _selected_tile == index:
		_select_tile(-1)
		_note.text = "Cancelled."
		return
	var item: EquipmentData = RunManager.equipment_inventory[index]
	_select_tile(index)
	_details.text = _equipment_text(item)
	_set_item_icon(item)
	_tree_view.hide()
	_demo.hide()
	var reason := _equip_block_reason(-1, item)
	_note.text = reason if reason != "" else "%s picked: tap a figure to equip it (tap the item again or empty space to cancel)." % item.display_name


func _select_tile(index: int) -> void:
	_selected_tile = index
	for i in _equipment_grid.get_child_count():
		var tile := _equipment_grid.get_child(i) as EquipTile
		if tile != null:
			tile.selected = i == index


func _on_empty_space_input(event: InputEvent) -> void:
	if _selected_tile >= 0 and event is InputEventMouseButton and event.pressed:
		_select_tile(-1)
		_note.text = "Cancelled."


## Why the item on `slot` cannot be taken off right now ("" = it can).
func _unequip_block_reason(slot: int) -> String:
	if slot < 0 or slot >= RunManager.deck.size() or (RunManager.deck_equipment[slot] == null and RunManager.deck_equipment2[slot] == null):
		return "That figure has no item to take off."
	if RunManager.is_locked(slot) and RunManager.deck_equipment2[slot] == null:
		return "%s is permanently attached to %s and can't be taken off." % [RunManager.deck_equipment[slot].display_name, RunManager.deck[slot].display_name]
	if not RunManager.equipment_change_allowed():
		if not RunManager.in_combat():
			return "Equipment can't be changed right now."
		if RunManager.relic_enables_combat_equip():
			return "Wait for your own turn: equipment can only change then (Costume Change)."
		return "Equipment is locked during a fight (the Costume Change relic would allow it on your own turn)."
	return ""


## Tapping an item's badge always means "take it off" (a picked storage item is put down; tap the figure itself to equip).
func _on_item_tapped(slot: int) -> void:
	_select_tile(-1)
	_unequip(slot)


func _on_unequip_pressed() -> void:
	_unequip(_strip.selected)


## A badge was dragged off its figure (out of the roster strip).
func _on_item_dragged_off(slot: int) -> void:
	_select_tile(-1)
	_unequip(slot)


func _unequip(slot: int) -> bool:
	var reason := _unequip_block_reason(slot)
	if reason != "":
		print("[equip] unequip on slot %d refused: %s" % [slot + 1, reason])
		_notice(reason)
		_update_unequip_button()
		return false
	var names := ", ".join(RunManager.held_items(slot).filter(func(i): return not (i == RunManager.deck_equipment[slot] and RunManager.is_locked(slot))).map(func(i): return i.display_name))
	if RunManager.unequip(slot):
		_sync_combat(slot)
		refresh()
		_strip.selected = slot
		_details.text = "%s back in storage.\n\n%s" % [names, _figure_text(slot)]
		_show_tree(slot)
		_update_unequip_button()
		return true
	_notice("Could not take %s off." % (names if names != "" else "the item"))
	return false


func _confirm_power(slot: int) -> void:
	_confirming_power = slot
	_fill_powers()


func _discard_power(slot: int) -> void:
	RunManager.use_power(slot)  # (the slot becomes empty)
	_confirming_power = -1
	_fill_powers()
	powers_changed.emit()  # (a running combat refreshes its power bar)


## Costume Change: the change shows on the figure in the running combat at once.
func _sync_combat(slot: int) -> void:
	if RunManager.in_combat():
		RunManager.combat.refresh_equipment(slot)


func _flash_locked() -> void:
	_note.text = "Locked during combat."


func _update_unequip_button() -> void:
	var slot := _strip.selected
	var show := slot >= 0 and slot < RunManager.deck.size() and (RunManager.deck_equipment[slot] != null or RunManager.deck_equipment2[slot] != null)
	_unequip_button.visible = show
	_unequip_button.disabled = false  # (a refused press explains why instead of looking dead)
	if show:
		if RunManager.deck_equipment2[slot] != null:
			_unequip_button.text = "Unequip %s" % ("both" if RunManager.deck_equipment[slot] != null and not RunManager.is_locked(slot) else RunManager.deck_equipment2[slot].display_name)
		else:
			_unequip_button.text = ("%s (locked on)" if RunManager.is_locked(slot) else "Unequip %s") % RunManager.deck_equipment[slot].display_name


# --- Texts -----------------------------------------------------------------------------

func _figure_text(slot: int) -> String:
	var figure: FigureData = RunManager.deck[slot]
	var finish: FinishData = RunManager.deck_finish[slot]
	var item: EquipmentData = RunManager.deck_equipment[slot]
	var lines: Array[String] = ["%s (%s)" % [figure.display_name, figure.rarity_name()], figure.description,
			"Mass %.1f, size %d, flick power x%.1f, bounce %.1f" % [figure.mass, figure.radius, figure.flick_power_multiplier, figure.bounce]]
	lines.append("Finish: %s" % ("%s - %s" % [finish.display_name, finish.description] if finish else "none"))
	var summary := RunManager.upgrade_summary(slot)
	lines.append("Upgrades: %s" % (summary if summary != "" else "none"))
	lines.append("Equipment: %s" % (("%s - %s%s" % [item.display_name, item.description, " (permanently attached)" if RunManager.is_locked(slot) else ""]) if item else "none"))
	if RunManager.deck_equipment2[slot] != null:
		var item2: EquipmentData = RunManager.deck_equipment2[slot]
		lines.append("Second item: %s - %s" % [item2.display_name, item2.description])
	if RunManager.hardened_bonus(slot) > 0.0:
		lines.append("Battle Hardened: +%d%% knockback dealt" % roundi(RunManager.hardened_bonus(slot) * 100.0))
	var growth := RunManager.growth_text(RunManager.scaler_growth(slot)) if RunManager.deck[slot].greed_factor <= 0.0 else ""
	if growth != "":
		lines.append("Growth: " + growth)
	var progress := RunManager.slot_progress_text(slot)  # Upgradler's counters, Greedy Gus' Greed level
	if progress != "":
		lines.append(progress)
	if RunManager.is_bruised(slot):
		lines.append("Bruised: -20% flick power in the next combat")
	return "\n".join(lines)


func _equipment_text(item: EquipmentData) -> String:
	return "%s\n%s\n\nDrag it onto a figure below to equip it." % [item.display_name, item.description]


func _relic_text(relic: RelicData) -> String:
	return "%s (%s)\n%s" % [relic.display_name, relic.rarity_name(), relic.description]


# --- Little builders -------------------------------------------------------------------

func _clear(container: Container) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _header_button(text: String, width: float, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(width, 84.0)
	button.add_theme_font_size_override("font_size", 32)
	button.pressed.connect(action)
	return button


func _row_button(text: String, secondary: bool, action: Callable) -> Button:
	var button := UiStyle.pill(text, secondary, action)
	button.custom_minimum_size = Vector2(190.0, 90.0)
	return button
