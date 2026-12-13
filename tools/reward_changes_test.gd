extends SceneTree
## Equip offers, figure-skip money, upgrade step buttons and Fewer Offers choices.
var fails := 0
func _check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok: fails += 1

func _initialize() -> void:
	await process_frame
	var rm = root.get_node("RunManager")
	rm.start_new_run(0)
	# Skip money: 4 starting Grunts -> 2 + 4*2.
	_check(rm.skip_figure_bonus() == 2 + 2 * rm.deck.size(), "skip bonus counts Grunts (%d)" % rm.skip_figure_bonus())
	# Fewer Offers per act.
	var cfg = rm.config.ascension
	_check(cfg.max_figure_choices(0) == 3 and cfg.max_figure_choices(1) == 2 and cfg.max_figure_choices(2) == 1, "choice caps 3/2/1")
	rm.start_new_run(cfg.level_offers)
	for a in 3:
		rm.act = a
		rm.pending_choice_bonus = 0
		var n: int = rm.offer_rewards(false).size()
		_check(n == [3, 2, 1][a], "act %d offers %d" % [a + 1, n])
	# Equip offer through EquipOffer.
	rm.start_new_run(0)
	var item = rm.config.equipment_pool[0]
	var frame = ScreenFrame.new()
	root.add_child(frame)
	await process_frame
	var res := []
	var offer = EquipOffer.show_offer(frame, item, "t", func(t): res.append(t))
	offer._try_equip(0)
	_check(rm.deck_equipment[0] == item and rm.equipment_inventory.is_empty() and res.size() == 1, "equip right away")
	var item2 = rm.config.equipment_pool[1]
	res.clear()
	var o2 = EquipOffer.show_offer(frame, item2, "t", func(t): res.append(t))
	o2._try_equip(0)
	_check(rm.deck_equipment[0] == item2 and rm.equipment_inventory == [item], "old item goes to storage")
	var item3 = rm.config.equipment_pool[2]
	rm.deck_locked[1] = true
	rm.deck_equipment[1] = item3
	res.clear()
	var o3 = EquipOffer.show_offer(frame, rm.config.equipment_pool[3], "t", func(t): res.append(t))
	o3._try_equip(1)
	_check(res.is_empty() and rm.deck_equipment[1] == item3, "permanent item cannot be replaced")
	o3._store()
	_check(rm.equipment_inventory.size() == 2, "send to inventory")
	var o4 = EquipOffer.show_offer(frame, rm.config.equipment_pool[4], "t", func(t): res.append(t))
	o4._skip()
	_check(rm.equipment_inventory.size() == 2, "skip discards")
	print("FAILS: %d" % fails)
	quit(1 if fails > 0 else 0)
