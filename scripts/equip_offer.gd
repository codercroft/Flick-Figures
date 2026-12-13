class_name EquipOffer
extends RefCounted
## "You got an equipment item" screen, used by rewards, events and the shop. Fills a ScreenFrame: the item as a tile, the
## roster as a deck strip at the bottom, and the buttons Send to inventory / Skip. Equip it right away by dragging the tile onto a
## figure, or tap the tile and then a figure. Normal rules: one item per figure, the old item goes to storage, a permanent item
## (Gear Man) cannot be replaced. The item only joins the run once the player picks something other than Skip.
## `on_done(result_text)` is called when the player has decided (the caller shows the result or moves on).

var _frame: ScreenFrame
var _item: EquipmentData
var _on_done: Callable
var _tile: EquipTile
var _strip: DeckStrip
var _info: Label
var _finished := false


## Shows the offer. `heading` is the title; `on_done` receives a short sentence about what happened.
static func show_offer(frame: ScreenFrame, item: EquipmentData, heading: String, on_done: Callable, lucky_note := "") -> EquipOffer:
	var offer := EquipOffer.new()
	offer._frame = frame
	offer._item = item
	offer._on_done = on_done
	offer._build(heading, lucky_note)
	return offer


func _build(heading: String, note: String) -> void:
	_frame.clear()
	_frame.title.text = heading
	_frame.subtitle.text = "%s (%s)\n%s" % [_item.display_name, _item.rarity_name(), _item.description]
	if note != "":
		_frame.subtitle.text = note + "\n" + _frame.subtitle.text
	_tile = EquipTile.new()
	_tile.setup(_item, 220.0)
	_tile.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_tile.pressed.connect(_toggle_selected)
	_frame.content.add_child(_tile)
	_info = Label.new()
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info.add_theme_font_size_override("font_size", 32)
	_info.text = "Drag it onto a figure, or tap it and then a figure."
	_frame.content.add_child(_info)
	# The roster sits at the bottom, just above the buttons.
	_strip = DeckStrip.new()
	_strip.drop_enabled = true
	_strip.drop_check = _block_reason
	_strip.item_dropped.connect(func(slot: int, _dropped: EquipmentData) -> void: _try_equip(slot))
	_strip.slot_pressed.connect(_on_slot_pressed)
	_frame.actions.add_child(_strip)
	_frame.add_action("Send to inventory", _store)
	_frame.add_action("Skip", _skip)


## Why the item cannot go on `slot` ("" = it can).
func _block_reason(slot: int, _dropped: EquipmentData) -> String:
	if slot >= 0 and slot < RunManager.deck.size() and RunManager.is_locked(slot):
		return "%s is permanently attached to %s and can't be replaced." % [RunManager.deck_equipment[slot].display_name, RunManager.deck[slot].display_name]
	return ""


func _toggle_selected() -> void:
	_tile.selected = not _tile.selected
	_info.text = "Tap a figure to equip it." if _tile.selected else "Drag it onto a figure, or tap it and then a figure."


func _on_slot_pressed(slot: int) -> void:
	if _tile.selected:
		_try_equip(slot)
	else:
		_info.text = DeckStrip.describe_slot(slot, false)


func _try_equip(slot: int) -> void:
	if _finished:
		return
	_tile.selected = false
	var reason := _block_reason(slot, _item)
	if reason != "":
		_info.text = reason
		return
	RunManager.add_equipment(_item)
	if not RunManager.equip(_item, slot):
		RunManager.equipment_inventory.erase(_item)
		_info.text = "Could not equip %s." % _item.display_name
		return
	_finish("%s equipped on %s." % [_item.display_name, RunManager.deck[slot].display_name])


func _store() -> void:
	if _finished:
		return
	RunManager.add_equipment(_item)
	_finish("%s went to your inventory." % _item.display_name)


func _skip() -> void:
	_finish("Skipped %s." % _item.display_name)


func _finish(text: String) -> void:
	if _finished:
		return
	_finished = true
	_on_done.call(text)
