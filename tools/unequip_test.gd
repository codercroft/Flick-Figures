extends SceneTree
## Unequipping in the Inventory: the badge tap, the Unequip button, dragging the badge off, a picked storage item in the way,
## refusals with a message (permanent item, combat lock), Costume Change in combat, after reordering and after save/load:
## XDG_DATA_HOME=/tmp/unequip_test godot --headless -s tools/unequip_test.gd --fixed-fps 60 (exit 1 on failure).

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
	run.add_equipment(load("res://resources/equipment/rubber_ring.tres"))
	run.equip(run.equipment_inventory[0], 0)  # anchor on slot 1
	run.equip(run.equipment_inventory[0], 2)  # weighted boots on slot 3
	var inv = load("res://scripts/inventory_screen.gd").new()
	root.add_child(inv)
	await process_frame
	await process_frame
	inv.open()
	inv.size = Vector2(1080, 1920)
	await process_frame
	return inv


func _press(strip, pos: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	strip._gui_input(e)


func _move(strip, pos: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	strip._gui_input(e)


## The middle of a slot's drawn equipment badge, in the strip's own coordinates.
func _badge_point(strip, slot: int) -> Vector2:
	var badge = strip._badges[slot]
	var radius: float = minf(badge.size.x, badge.size.y) * 0.4
	return badge.position + badge.size / 2.0 + Vector2(radius, radius) * 0.7


func _all() -> void:
	await create_timer(0.5).timeout
	if not OS.get_user_data_dir().contains("unequip_test"):
		print("Refusing to run: set XDG_DATA_HOME=/tmp/unequip_test so the real save is never touched.")
		quit(1)
		return
	run = root.get_node("RunManager")

	print("Badge tap (a real press and release on the drawn badge)")
	var inv = await _fresh()
	var strip = inv._strip
	var anchor = run.deck_equipment[0]
	_press(strip, _badge_point(strip, 0), true)
	_press(strip, _badge_point(strip, 0), false)
	_check(run.deck_equipment[0] == null and run.equipment_inventory.has(anchor), "tapping the badge unequips it")
	_check(inv._note.text == inv._note.text and inv._details.text.contains("back in storage"), "and says so")
	# a tap on the edge of the badge (a thumb is not exact)
	var boots = run.deck_equipment[2]
	var edge: Vector2 = _badge_point(strip, 2) + Vector2(strip._badges[2].size.x * 0.12, 0.0)
	_press(strip, edge, true)
	_press(strip, edge, false)
	_check(run.deck_equipment[2] == null, "a tap near the badge's edge counts too")
	_check(not strip._hit_item_badge(0, _badge_point(strip, 0)), "a slot with no item has no badge to hit")

	print("Unequip button")
	run.equip(anchor, 0)
	inv.refresh()
	strip.selected = 0
	inv._update_unequip_button()
	_check(inv._unequip_button.visible and not inv._unequip_button.disabled, "the button shows for a figure with an item")
	inv._unequip_button.pressed.emit()
	_check(run.deck_equipment[0] == null, "pressing it unequips")
	strip.selected = 1
	inv._update_unequip_button()
	_check(not inv._unequip_button.visible, "it hides for a figure without one")
	run.equip(anchor, 0)
	inv.refresh()
	strip.slot_pressed.emit(0)  # (shows the figure demo, which registers itself as RunManager.combat while it plays)
	await process_frame
	await process_frame
	_check(not run.in_combat(), "a figure demo is not a fight (combat is %s)" % str(run.combat))
	strip.selected = 0
	inv._update_unequip_button()
	_check(inv._unequip_button.visible, "it follows the selection again after a refresh")

	print("Drag the badge off")
	var start: Vector2 = _badge_point(strip, 0)
	_press(strip, start, true)
	_move(strip, start + Vector2(0.0, -30.0))
	_move(strip, start + Vector2(2.0, -90.0))
	_press(strip, start + Vector2(2.0, -90.0), false)
	_check(run.deck_equipment[0] == null and run.equipment_inventory.has(anchor), "dragging it up unequips it")
	run.equip(anchor, 0)
	inv.refresh()
	start = _badge_point(strip, 0)
	_press(strip, start, true)
	_move(strip, start + Vector2(0.0, 80.0))
	_press(strip, start + Vector2(0.0, 80.0), false)
	_check(run.deck_equipment[0] == null, "dragging it down works too")
	run.equip(anchor, 0)
	inv.refresh()
	_press(strip, start, true)
	_move(strip, start + Vector2(10.0, 8.0))
	_press(strip, start + Vector2(10.0, 8.0), false)
	_check(run.deck_equipment[0] == null, "a small wobble is just a tap")

	print("A picked storage item does not block unequipping")
	run.equip(anchor, 0)
	inv.refresh()
	inv._equipment_grid.get_child(0).pressed.emit()
	_check(inv._selected_tile == 0, "an item is picked")
	inv._strip.item_tapped.emit(0)
	_check(run.deck_equipment[0] == null and inv._selected_tile == -1, "the badge tap still unequips and puts the pick down")
	inv._equipment_grid.get_child(0).pressed.emit()
	inv._unequip_button.pressed.emit()
	_check(inv._selected_tile == 0, "(the Unequip button leaves a pick alone)")
	inv._select_tile(-1)
	# a stale pick is dropped when the list shrinks
	inv._selected_tile = 99
	inv.refresh()
	_check(inv._selected_tile == -1, "a pick that no longer exists is cleared by a refresh")

	print("Permanent item")
	run.attach_permanent(load("res://resources/equipment/spiked_helmet.tres"), 1)
	inv.refresh()
	var spiked = run.deck_equipment[1]
	strip.selected = 1
	inv._update_unequip_button()
	_check(inv._unequip_button.visible and not inv._unequip_button.disabled, "the button stays pressable")
	inv._unequip_button.pressed.emit()
	_check(run.deck_equipment[1] == spiked and inv._note.text.contains("permanently attached"), "refused with a message: \"%s\"" % inv._note.text)
	inv._note.text = ""
	inv._strip.item_tapped.emit(1)
	_check(run.deck_equipment[1] == spiked and inv._note.text.contains("permanently attached"), "the badge tap says the same")
	inv._note.text = ""
	inv._strip.item_dragged_off.emit(1)
	_check(run.deck_equipment[1] == spiked and inv._note.text.contains("permanently attached"), "and the drag-off")
	# the lock belongs to the slot's item: another slot is not affected, and replacing the figure frees it
	_check(not run.is_locked(0) and not run.is_locked(2), "other slots are not locked")
	run.replace_figure(1, load("res://resources/figures/duwall.tres"))
	_check(not run.is_locked(1) and run.deck_equipment[1] == null, "replacing the figure clears the lock")

	print("After reordering")
	run.equip(anchor, 0)
	run.equip(run.equipment_inventory[0], 2)
	inv.refresh()
	var at2 = run.deck_equipment[2]
	run.move_deck_slot(2, 0)  # the roster order changes (this is what a drag does)
	inv.refresh()
	_check(run.deck_equipment[0] == at2, "the item moved with its figure")
	_press(strip, _badge_point(strip, 0), true)
	_press(strip, _badge_point(strip, 0), false)
	_check(run.deck_equipment[0] == null and run.equipment_inventory.has(at2), "the badge at the new position unequips the right item")
	# a lock moves with its figure
	run.attach_permanent(load("res://resources/equipment/anchor.tres"), 3)
	var perm = run.deck_equipment[3]
	run.move_deck_slot(3, 1)
	_check(run.is_locked(1) and not run.is_locked(3) and run.deck_equipment[1] == perm, "a permanent lock follows its figure")
	inv.refresh()
	inv._strip.item_tapped.emit(1)
	_check(run.deck_equipment[1] == perm, "and still refuses there")
	inv.queue_free()
	await process_frame

	print("After save and load")
	inv = await _fresh()
	run.attach_permanent(load("res://resources/equipment/spiked_helmet.tres"), 3)
	RunSave.save(run)
	run.start_new_run(0)
	_check(run.deck_equipment[0] == null, "(a new run starts clean)")
	RunSave.load_into(run)
	inv.queue_free()
	await process_frame
	inv = load("res://scripts/inventory_screen.gd").new()
	root.add_child(inv)
	await process_frame
	inv.open()
	inv.size = Vector2(1080, 1920)
	await process_frame
	_check(run.deck_equipment[0] != null and not run.is_locked(0) and run.is_locked(3), "the items and the one lock came back")
	inv._strip.item_tapped.emit(0)
	_check(run.deck_equipment[0] == null and run.equipment_inventory.size() >= 1, "a loaded item unequips")
	inv._strip.item_tapped.emit(3)
	_check(run.deck_equipment[3] != null and inv._note.text.contains("permanently attached"), "a loaded lock still refuses, with the message")
	RunSave.delete()
	inv.queue_free()
	await process_frame

	print("In combat")
	var fake = load("res://tools/equip_test_combat.gd").new()
	root.add_child(fake)
	inv = await _fresh()
	run.combat = fake
	fake.swap_ok = true
	inv.refresh()
	inv._strip.item_tapped.emit(0)
	_check(run.deck_equipment[0] != null and inv._note.text.contains("locked during a fight"), "without Costume Change: refused, \"%s\"" % inv._note.text)
	inv._note.text = ""
	inv._unequip_button.pressed.emit()
	_check(run.deck_equipment[0] != null, "the button refuses too")
	inv._strip.selected = 0
	inv._unequip_button.pressed.emit()
	_check(run.deck_equipment[0] != null and inv._note.text.contains("locked during a fight"), "with a message")
	run.add_relic(load("res://resources/relics/costume_change.tres"))
	fake.swap_ok = false
	inv.refresh()
	inv._strip.item_tapped.emit(0)
	_check(run.deck_equipment[0] != null and inv._note.text.contains("own turn"), "Costume Change, not your turn: \"%s\"" % inv._note.text)
	fake.swap_ok = true
	inv.refresh()
	var a0 = run.deck_equipment[0]
	inv._strip.item_tapped.emit(0)
	_check(run.deck_equipment[0] == null and run.equipment_inventory.has(a0) and fake.refreshed.has(0), "Costume Change on your own turn: unequipped and the live figure refreshed")
	run.equip(a0, 0)
	inv.refresh()
	inv._strip.item_dragged_off.emit(0)
	_check(run.deck_equipment[0] == null, "so does the drag-off in combat")
	run.combat = null
	fake.queue_free()
	inv.queue_free()
	await process_frame

	print("The live figure in a real combat (a Splitter's minis do not take the slot's item)")
	run.start_new_run(0)
	run.deck[0] = load("res://resources/figures/splitter.tres")
	run.equipment_inventory.clear()
	run.add_equipment(load("res://resources/equipment/anchor.tres"))
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await create_timer(0.5).timeout
	var splitter = null
	for f in main._players:
		if f.deck_slot == 0:
			splitter = f
	var mini_data = load("res://resources/figures/splitter_mini.tres")
	var mini = main._spawn_figure(Figure.Team.PLAYER, mini_data, splitter.position + Vector2(80, 0), null, null, run.NO_UPGRADE)
	mini.deck_slot = 0
	main._players.append(mini)
	run.equip(run.equipment_inventory[0], 0)
	main.refresh_equipment(0)
	_check(splitter.equipment != null and mini.equipment == null, "only the slot's own figure gets the item")
	run.unequip(0)
	main.refresh_equipment(0)
	_check(splitter.equipment == null, "and loses it again")
	main.queue_free()
	await process_frame
	print("\nFAILED: %s" % [_fails] if not _fails.is_empty() else "\nAll unequip checks passed")
	quit(1 if not _fails.is_empty() else 0)
