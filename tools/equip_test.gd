extends SceneTree
## Equipping in the Inventory: drag and drop, the tap fallback, refusals with a reason, Gear Man items and Costume Change in combat:
## godot --headless -s tools/equip_test.gd --fixed-fps 60 (exit 1 on failure).

var _fails: Array[String] = []
var run


func _initialize() -> void:
	_all()


func _check(ok: bool, what: String) -> void:
	print("  [%s] %s" % ["ok" if ok else "FAIL", what])
	if not ok:
		_fails.append(what)


func _fresh() -> Node:
	run.start_new_run(0)
	run.combat = null
	run.relics.clear()
	run.equipment_inventory.clear()
	run.add_equipment(load("res://resources/equipment/anchor.tres"))
	run.add_equipment(load("res://resources/equipment/weighted_boots.tres"))
	var inv = load("res://scripts/inventory_screen.gd").new()
	root.add_child(inv)
	await process_frame
	await process_frame
	inv.open()
	inv.size = Vector2(1080, 1920)
	await process_frame
	return inv


func _tile(inv, index: int):
	return inv._equipment_grid.get_child(index)


func _all() -> void:
	await create_timer(0.5).timeout
	run = root.get_node("RunManager")

	print("Tap to equip")
	var inv = await _fresh()
	var anchor = run.equipment_inventory[0]
	_tile(inv, 0).pressed.emit()
	_check(inv._selected_tile == 0 and _tile(inv, 0).selected, "tapping an item selects it (highlighted)")
	_tile(inv, 0).pressed.emit()
	_check(inv._selected_tile == -1 and not _tile(inv, 0).selected, "tapping it again cancels")
	_tile(inv, 0).pressed.emit()
	inv._on_empty_space_input(_mouse_press())
	_check(inv._selected_tile == -1, "tapping empty space cancels")
	_tile(inv, 0).pressed.emit()
	inv._strip.slot_pressed.emit(2)
	_check(run.deck_equipment[2] == anchor and not run.equipment_inventory.has(anchor) and inv._selected_tile == -1, "then tapping a figure equips it")
	# tapping the figure's item badge while another item is picked replaces it (old one goes to storage)
	_tile(inv, 0).pressed.emit()
	inv._strip.item_tapped.emit(2)
	_check(run.deck_equipment[2] == null and run.equipment_inventory.has(anchor) and inv._selected_tile == -1, "tapping an item's badge takes it off (and puts a picked item down)")
	inv.queue_free()
	await process_frame

	print("Drag and drop")
	inv = await _fresh()
	var item = run.equipment_inventory[0]
	var strip = inv._strip
	var slot_w: float = strip.slot_width()
	_check(strip._can_drop_data(Vector2(slot_w * 1.5, 5.0), {"equipment": item}), "a drop anywhere over a slot is accepted, even at the very top")
	_check(strip._can_drop_data(Vector2(slot_w * 3.9, strip.size.y - 2.0), {"equipment": item}), "and at the very bottom of the last slot")
	_check(strip.hover_slot == 3, "the slot under the finger is highlighted (%d)" % strip.hover_slot)
	_check(not strip._can_drop_data(Vector2(10, 10), {"nothing": 1}), "something that is not equipment is refused")
	strip._drop_data(Vector2(slot_w * 1.5, 40.0), {"equipment": item})
	_check(run.deck_equipment[1] == item, "dropping equips it")
	# the drag itself: a locked tile refuses and says so
	inv.queue_free()
	await process_frame

	print("A Gear Man item cannot be replaced")
	inv = await _fresh()
	var boots = run.equipment_inventory[1]
	run.attach_permanent(load("res://resources/equipment/spiked_helmet.tres"), 0)
	inv._strip.refresh()
	var spiked = run.deck_equipment[0]
	_check(inv._strip._can_drop_data(Vector2(5.0, 5.0), {"equipment": boots}), "the drop is still delivered (so it can be explained)")
	inv._strip._drop_data(Vector2(5.0, 5.0), {"equipment": boots})
	_check(run.deck_equipment[0] == spiked and run.equipment_inventory.has(boots), "nothing changed")
	_check(inv._note.text.contains("permanently attached"), "the message says why: \"%s\"" % inv._note.text)
	_tile(inv, 1).pressed.emit()
	inv._strip.slot_pressed.emit(0)
	_check(run.deck_equipment[0] == spiked and inv._note.text.contains("permanently"), "the tap route is refused the same way")
	inv._strip.item_tapped.emit(0)
	_check(run.deck_equipment[0] == spiked, "and the lock stops unequipping")
	inv.queue_free()
	await process_frame

	print("Real input: a mouse drag and a touch drag from the item grid onto the roster")
	root.size = Vector2i(1080, 1920)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	for mode in ["mouse", "touch"]:
		inv = await _fresh()
		for i in 12:  # (a long grid, so the page can scroll)
			run.add_equipment(load("res://resources/equipment/rubber_ring.tres"))
		inv.refresh()
		await process_frame
		var tile = _tile(inv, 0)
		var from: Vector2 = tile.get_global_rect().get_center()
		var to: Vector2 = inv._strip.get_global_rect().get_center()
		var wanted = run.equipment_inventory[0]
		var before_scroll: int = inv._pages[0].scroll_vertical
		await _drag(from, to, mode == "touch")
		var found: bool = run.deck_equipment.has(wanted)
		_check(found, "a %s drag equips it (slot %s)" % [mode, str(run.deck_equipment.find(wanted) + 1)])
		_check(inv._pages[0].scroll_vertical == before_scroll, "and the page did not scroll (%d -> %d)" % [before_scroll, inv._pages[0].scroll_vertical])
		inv.queue_free()
		await process_frame

	print("In combat")
	var fake = load("res://tools/equip_test_combat.gd").new()
	root.add_child(fake)
	inv = await _fresh()
	run.combat = fake
	fake.swap_ok = true
	inv.refresh()
	var item2 = run.equipment_inventory[0]
	_check(inv._equip_block_reason(0, item2).contains("locked during a fight"), "without Costume Change: \"%s\"" % inv._equip_block_reason(0, item2))
	_tile(inv, 0).pressed.emit()
	inv._strip.slot_pressed.emit(0)
	_check(run.deck_equipment[0] == null and inv._note.text.contains("locked during a fight"), "the tap is refused with the reason")
	_tile(inv, 0).drag_refused.emit()
	var tile_locked = _tile(inv, 0)
	_check(tile_locked.locked and tile_locked._get_drag_data(Vector2.ZERO) == null, "dragging a locked tile is refused (and logged)")
	run.add_relic(load("res://resources/relics/costume_change.tres"))
	fake.swap_ok = false
	inv.refresh()
	_check(inv._equip_block_reason(0, item2).contains("own turn"), "Costume Change but not your turn: \"%s\"" % inv._equip_block_reason(0, item2))
	fake.swap_ok = true
	inv.refresh()
	_check(inv._equip_block_reason(0, run.equipment_inventory[0]) == "", "Costume Change on your own turn: allowed")
	var wanted = run.equipment_inventory[0]
	inv._strip._drop_data(Vector2(5.0, 5.0), {"equipment": wanted})
	_check(run.deck_equipment[0] == wanted and fake.refreshed.has(0), "a drop equips it in combat and refreshes the live figure")
	_tile(inv, 0).pressed.emit()
	inv._strip.slot_pressed.emit(1)
	_check(run.deck_equipment[1] != null, "so does the tap route")
	run.combat = null
	fake.queue_free()
	inv.queue_free()
	await process_frame
	print("\nFAILED: %s" % [_fails] if not _fails.is_empty() else "\nAll equip checks passed")
	quit(1 if not _fails.is_empty() else 0)


func _mouse_press() -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	return event


## Presses at `from`, moves in small steps to `to` and lets go (a mouse, or a touch that Godot turns into mouse events).
func _drag(from: Vector2, to: Vector2, touch: bool) -> void:
	_input_event(from, 0, touch, "down")
	await process_frame
	for i in 14:
		_input_event(from.lerp(to, (i + 1) / 14.0), 0, touch, "move", Vector2(0.0, 18.0))
		await process_frame
	_input_event(to, 0, touch, "up")
	await process_frame
	await process_frame


func _input_event(pos: Vector2, index: int, touch: bool, kind: String, relative := Vector2.ZERO) -> void:
	var event
	if touch:
		if kind == "move":
			event = InputEventScreenDrag.new()
			event.relative = relative
		else:
			event = InputEventScreenTouch.new()
			event.pressed = kind == "down"
		event.index = index
		event.position = pos
	else:
		if kind == "move":
			event = InputEventMouseMotion.new()
			event.relative = relative
			event.button_mask = MOUSE_BUTTON_MASK_LEFT
		else:
			event = InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.pressed = kind == "down"
			event.button_mask = MOUSE_BUTTON_MASK_LEFT if kind == "down" else 0
		event.position = pos
		event.global_position = pos
	Input.parse_input_event(event)  # (through Input, so touch and mouse emulation apply like on a device)
