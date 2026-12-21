extends SceneTree
## Shrine to Tian Tian (2026-12-20): meter persistence, pending vs locked, sacrifice values, replacement Grunt, reward + reset,
## Tian Tian absent from normal pools. godot --headless --fixed-fps 60 -s tools/tian_shrine_test.gd (own XDG_DATA_HOME)
var _fails: Array[String] = []
var run
var Shrine


func _initialize() -> void:
	_all()


func _check(ok: bool, what: String) -> void:
	print("  [%s] %s" % ["ok" if ok else "FAIL", what])
	if not ok:
		_fails.append(what)


## Texts of the action buttons.
func _buttons(ev) -> Array:
	var list := []
	for b in ev.frame.actions.get_children():
		if not b.is_queued_for_deletion():
			list.append(b.text.capitalize() if b.text.to_upper() == b.text and b.text.length() > 2 else b.text)
	return list


## The content holds exactly one live meter showing `pending`.
func _meter_ok(ev, pending: int) -> bool:
	var found := 0
	for c in ev.frame.content.get_children():
		if c.get_script() != null and c.get_script().resource_path.ends_with("events/shrine_meter.gd") and not c.is_queued_for_deletion():
			found += 1
			if int(c.get("pending")) != pending:
				return false
	return found == 1


func _fig(name: String):
	return load("res://resources/figures/%s.tres" % name)


func _event():
	var scene = load("res://scenes/events/tian_shrine.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	return scene


func _all() -> void:
	run = root.get_node("RunManager")
	Shrine = load("res://scripts/tian_shrine.gd")
	await process_frame
	DirAccess.remove_absolute("user://profile.json")
	Shrine.reload()
	run.start_new_run(0)
	var cfg = run.config
	var tian = _fig("tian_tian")

	# --- Tian Tian absent from normal sources ---
	var reg = cfg.registry
	_check(not reg.draftable.has(tian) and reg.secret.has(tian), "Tian Tian is secret, not draftable")
	var seen := false
	for i in 300:
		for f in reg.random_draftable_weighted(3, Vector3(1, 1, 1)):
			seen = seen or f == tian
		for f in reg.random_draftable_top(3):
			seen = seen or f == tian
		for f in reg.random_non_grunts(4):
			seen = seen or f == tian
	_check(not seen, "never rolled in reward / shop / enemy pools")
	var tf = load("res://scripts/powers/transfigure_effect.gd")
	_check(not tf.candidates().has(tian), "Transfigure / Wizard never pick him")
	var wild_ok := true
	for id in load("res://scripts/wild_card.gd").count():
		wild_ok = wild_ok and load("res://scripts/wild_card.gd").entry_of(id + 1).find("tian") < 0
	_check(wild_ok, "Wild Card pool has none of his upgrades")
	var enc_ok := true
	for pool in [cfg.regular_encounters, cfg.elite_encounters]:
		for enc in pool:
			for e in enc.enemies:
				enc_ok = enc_ok and e.figure != tian
	_check(enc_ok, "no encounter uses him")
	_check(cfg.upgrade_trees.any(func(t): return t.figure == tian), "his upgrade tree still exists (owned figure)")

	# --- persistence and pending vs locked ---
	_check(Shrine.locked() == 0 and run.shrine_pending == 0, "meter starts empty")
	Shrine.lock(30)
	Shrine.reload()
	_check(Shrine.locked() == 30, "locked meter persists (profile file)")
	run.start_new_run(0)
	_check(run.shrine_pending == 0 and Shrine.locked() == 30, "a new run keeps the meter, pending starts at 0")

	# --- values and replacement ---
	var ev = await _event()
	var values: Array = [cfg.minigames.shrine_common, cfg.minigames.shrine_uncommon, cfg.minigames.shrine_rare]
	_check(values == [15, 25, 50] and cfg.minigames.shrine_power == 10 and cfg.minigames.shrine_equipment == 5, "values 15/25/50, power 10, equipment 5")
	var common = _fig("rally"); var unc = _fig("duwall"); var rare = _fig("bombo")
	_check(common.rarity == 0 and unc.rarity == 1 and rare.rarity == 2, "test figures have the expected rarities")
	run.replace_figure(1, common); run.replace_figure(2, unc); run.replace_figure(3, rare)
	var boots = load("res://resources/equipment/weighted_boots.tres")
	run.add_equipment(boots)
	run.equip(boots, 2)
	_check(ev.figure_value(cfg.starting_figure, cfg.minigames) == 0, "Grunts cannot be sacrificed")
	_check(ev.figure_value(tian, cfg.minigames) == 0, "Tian Tian cannot be sacrificed")
	ev.sacrifice_figure(0)
	_check(run.shrine_pending == 0, "sacrificing a Grunt does nothing")
	ev.sacrifice_figure(1)
	_check(run.shrine_pending == 15 and run.deck[1] == cfg.starting_figure, "Common +15, replaced by a Grunt")
	ev.sacrifice_figure(2)
	_check(run.shrine_pending == 40 and run.deck[2] == cfg.starting_figure and run.deck_equipment[2] == null and run.equipment_inventory.has(boots), "Uncommon +25, Grunt, its equipment to storage")
	var n_items: int = run.equipment_inventory.size()
	ev.sacrifice_equipment({"item": boots, "slot": -1, "second": false})
	_check(run.shrine_pending == 45 and run.equipment_inventory.size() == n_items - 1, "stored equipment +5")
	var anchor = load("res://resources/equipment/anchor.tres")
	run.add_equipment(anchor)
	run.equip(anchor, 3)
	var worn: Array = ev.equipment_choices().filter(func(c): return c.slot == 3)
	ev.sacrifice_equipment(worn[0])
	_check(run.shrine_pending == 50 and run.deck_equipment[3] == null, "worn equipment +5")
	var pw = cfg.power_pool[0]
	run.powers.clear(); run.powers.append(pw)
	ev.sacrifice_power(0)
	_check(run.shrine_pending == 60 and run.powers[0] == null, "power +10")
	ev.sacrifice_figure(3)  # Rare +50, but only 10 of room (30 locked + 60 pending)
	_check(run.shrine_pending == 70 and ev.room() == 0, "the meter never passes 100 (30 + 70)")
	_check(Shrine.locked() == 30, "pending is not locked yet")
	ev.queue_free()

	# --- lose the run: pending is lost; win the act: it locks ---
	run.start_new_run(0)
	_check(run.shrine_pending == 0 and Shrine.locked() == 30, "run lost / abandoned: pending gone, locked kept")
	run.shrine_pending = 20
	run.enter_node(run.reachable_nodes()[0])
	run.node.type = load("res://scripts/map/map_node.gd").Type.COMBAT
	run.combat_won()
	_check(Shrine.locked() == 30 and run.shrine_pending == 20, "winning a normal fight does not lock")
	run.node.type = load("res://scripts/map/map_node.gd").Type.BOSS
	run.combat_won()
	Shrine.reload()
	_check(Shrine.locked() == 50 and run.shrine_pending == 0, "beating the boss locks pending into the permanent meter")

	# --- save / load keeps pending ---
	run.shrine_pending = 12
	var save = load("res://scripts/run_save.gd")
	run.finish_node()
	save.save(run)
	run.shrine_pending = 0
	save.load_into(run)
	_check(run.shrine_pending == 12, "run save keeps pending")
	save.delete()

	# --- full meter: reward + reset ---
	Shrine.lock(80)
	_check(Shrine.locked() == 100 and Shrine.is_full(), "locked capped at 100")
	run.start_new_run(0)
	var before: int = run.deck.size()
	var ev2 = await _event()
	_check(Shrine.locked() == 0 and run.deck.size() == before + 1 and run.deck[run.deck.size() - 1] == tian, "full meter: base Tian Tian in a new slot, meter reset")
	_check(run.deck_upgrade[run.deck.size() - 1] == run.NO_UPGRADE, "no upgrades on him")
	Shrine.reload()
	_check(Shrine.locked() == 0, "reset is saved")
	ev2.queue_free()
	var rh = load("res://scripts/run_history.gd")
	_check(rh.is_seen(tian), "owning him unlocks the Compendium entry")


	# --- the screens: every step has buttons, the meter is rebuilt, the event ends (2026-12-21 fix) ---
	Shrine.lock(-Shrine.locked())
	Shrine.reload()
	run.start_new_run(0)
	run.enter_node(run.reachable_nodes()[0])
	run.replace_figure(1, _fig("rally"))
	run.powers.clear(); run.powers.append(cfg.power_pool[0])
	var ew = load("res://resources/equipment/anchor.tres")
	run.add_equipment(ew)
	var ev3 = await _event()
	await process_frame
	_check(_buttons(ev3) == ["Leave"], "main screen before a sacrifice: Leave (%s)" % str(_buttons(ev3)))
	_check(_meter_ok(ev3, 0), "meter on the main screen")
	ev3._figures()
	await process_frame
	_check(_buttons(ev3).size() == 1 and _meter_ok(ev3, 0), "figure list: one (back) button and a meter")
	ev3.sacrifice_figure(1)
	await process_frame
	_check(_buttons(ev3) == ["OK"] and _meter_ok(ev3, 15) and ev3.frame.subtitle.text.contains("+15%"), "result screen: +15%%, meter 15, OK (%s)" % ev3.frame.subtitle.text)
	ev3._main()
	await process_frame
	_check(_buttons(ev3) == ["Continue"] and _meter_ok(ev3, 15), "main screen after a sacrifice: Continue, meter 15")
	ev3._powers()
	await process_frame
	ev3.sacrifice_power(0)
	await process_frame
	_check(_buttons(ev3) == ["OK"] and _meter_ok(ev3, 25), "power sacrificed: result, meter 25")
	ev3._main()
	ev3._equipment()
	await process_frame
	ev3.sacrifice_equipment({"item": ew, "slot": -1, "second": false})
	await process_frame
	_check(_buttons(ev3) == ["OK"] and _meter_ok(ev3, 30), "equipment sacrificed: result, meter 30")
	ev3._main()
	await process_frame
	_check(_buttons(ev3) == ["Continue"] and _meter_ok(ev3, 30), "main screen again: Continue, meter 30")
	run.shrine_pending = 70  # full meter: cards disabled but the exit stays
	ev3._main()
	await process_frame
	_check(_buttons(ev3) == ["Continue"], "full meter: still a Continue button")
	ev3.leave()
	_check(ev3._done, "Continue ends the event")
	ev3.queue_free()
	await process_frame
	# the awaken path ends the event too
	Shrine.lock(100)
	run.start_new_run(0)
	run.enter_node(run.reachable_nodes()[0])
	var ev4 = await _event()
	await process_frame
	_check(_buttons(ev4) == ["Continue"], "awaken screen has Continue")
	ev4.frame.actions.get_child(0).pressed.emit()
	_check(ev4._done, "awaken Continue leaves the event")
	ev4.queue_free()
	await process_frame

	DirAccess.remove_absolute("user://profile.json")
	print("FAILED: %s" % str(_fails) if not _fails.is_empty() else "ALL OK")
	quit(1 if not _fails.is_empty() else 0)
