extends SceneTree
## Wild Card and Two for One events (2026-12-20).
## godot --headless --fixed-fps 60 -s tools/wild_card_test.gd (XDG_DATA_HOME to a temp folder)
var _fails: Array[String] = []
var run
var WC


func _initialize() -> void:
	_all()


func _check(ok: bool, what: String) -> void:
	print("  [%s] %s" % ["ok" if ok else "FAIL", what])
	if not ok:
		_fails.append(what)


func _fig(name: String):
	return load("res://resources/figures/%s.tres" % name)


func _all() -> void:
	run = root.get_node("RunManager")
	WC = load("res://scripts/wild_card.gd")
	await process_frame
	run.start_new_run(0)

	# --- pool ---
	var n: int = WC.count()
	_check(n > 30, "pool has %d entries" % n)
	var seen := {}
	var all_ok := true
	for i in range(1, n + 1):
		var u = WC.upgrade(i)
		if u == null or WC.source_figure(i) == null or seen.has(WC.entry_of(i)):
			all_ok = false
			print("   bad entry ", i, WC.entry_of(i))
		seen[WC.entry_of(i)] = true
		# a borrowed upgrade has nothing left that needs the host's own ability
		if u != null and not u.ability_overrides.is_empty() and u.extra_effect == null:
			all_ok = false
			print("   leftover overrides ", WC.entry_of(i))
	_check(all_ok, "every entry loads, has a source figure and no dangling ability overrides")
	var slick = WC.upgrade(WC.id_of("slippery_ball/a2"))
	_check(slick != null and slick.extra_effect != null and int(slick.extra_effect.stacks) == 4, "More Slippery brings the coat with 4 stacks")
	_check(WC.id_of("homing_homer/a3") == 0 and WC.id_of("eater/a3") == 0 and WC.id_of("blastoid/a1") == 0, "owner-only upgrades (Trick Shot, Insatiable, Chain Rockets) are not in the pool")
	for i in 40:
		var id: int = WC.roll(_fig("slippery_ball"))
		_check(WC.source_figure(id) != _fig("slippery_ball"), "roll never gives the figure its own upgrade") if i == 0 else null
		if WC.source_figure(id) == _fig("slippery_ball"):
			_fails.append("own upgrade rolled")

	# --- state encoding ---
	var st := Vector2i(1, 2 | (1 << 2))  # path B tier 2 + Crossroads path A tier 1
	var w: Vector2i = run.with_wild(st, 5)
	_check(run.state_wild(w) == 5 and run.state_tiers(w, 1) == 2 and run.state_tiers(w, 0) == 1 and run.state_total(w) == 3, "wild bits do not disturb tiers")
	var after: Vector2i = run.state_after(w, {"path": 0, "tier": 2})
	_check(run.state_wild(after) == 5 and run.state_tiers(after, 0) == 2, "taking another upgrade keeps the Wild Card")
	_check(run.state_wild(run.NO_UPGRADE) == 0, "no wild on a plain figure")

	# --- give / one per figure / owned_upgrades / summary ---
	var slot := 0
	run.deck[slot] = _fig("blastoid")
	run.deck_upgrade[slot] = run.NO_UPGRADE
	var id: int = run.give_wild_card(slot, WC.id_of("slippery_ball/a2"))
	_check(id > 0 and run.state_wild(run.deck_upgrade[slot]) == id, "Blastoid takes the Wild Card")
	_check(run.give_wild_card(slot) == 0, "a second Wild Card is refused")
	_check(run.owned_upgrades(run.deck[slot], run.deck_upgrade[slot]).size() == 1, "owned_upgrades lists the Wild Card")
	_check(run.can_upgrade(slot), "normal upgrades stay open")
	var box: Dictionary = run.upgrade_boxes(run.deck[slot], run.deck_upgrade[slot])[0]
	_check(run.take_upgrade(slot, box.path), "normal upgrade still taken")
	_check(run.state_wild(run.deck_upgrade[slot]) == id and run.state_total(run.deck_upgrade[slot]) == 1, "...and the Wild Card is kept")
	_check("Wild Card" in run.upgrade_summary(slot), "summary mentions it: " + run.upgrade_summary(slot))
	# a Grunt (no tree) can hold one too
	run.deck[1] = run.config.starting_figure
	run.deck_upgrade[1] = run.NO_UPGRADE
	_check(run.give_wild_card(1, WC.id_of("powerhouse/a1")) > 0 and run.owned_upgrades(run.deck[1], run.deck_upgrade[1]).size() == 1, "a Grunt can hold one")
	# reordering and replacing
	run.move_deck_slot(0, 2)
	_check(run.state_wild(run.deck_upgrade[2]) == id, "the Wild Card moves with its slot")
	run.replace_figure(2, run.config.starting_figure)
	_check(run.state_wild(run.deck_upgrade[2]) == 0, "replacing the figure drops it")

	# --- save / load ---
	run.deck_upgrade[3] = run.with_wild(run.NO_UPGRADE, WC.id_of("ghost/a1"))
	var save = load("res://scripts/run_save.gd")
	var states: Array = save._states(run.deck_upgrade)
	_check(Vector2i(int(states[3][0]), int(states[3][1])) == run.deck_upgrade[3], "save format round-trips the state")

	# --- the third path in the tree view ---
	var view = load("res://scripts/upgrade_tree_view.gd").new()
	root.add_child(view)
	view.setup(_fig("blastoid"), run.deck_upgrade[0] if run.deck[0] == _fig("blastoid") else run.with_wild(run.NO_UPGRADE, id))
	var found := false
	for child in view.get_children():
		if child is Button and "More Slippery" in child.text:
			found = true
	_check(found, "tree view shows the Wild Card box")
	view.setup(_fig("blastoid"), run.NO_UPGRADE)
	await process_frame
	var none := true
	for child in view.get_children():
		if child is Button and "More Slippery" in child.text:
			none = false
	_check(none, "...and not without one")
	view.queue_free()

	# --- in combat: the borrowed Slippery coat works on a Blastoid ---
	var Setup = load("res://scripts/sandbox_setup.gd")
	Setup.begin()
	Setup.lineup_kind = "none"
	Setup.arena = run.config.boss_arena
	Setup.ai_off = true
	Setup.entries.append({"data": _fig("blastoid"), "team": 0, "pos": Vector2(540, 1000), "equipment": null, "finish": null,
			"upgrade": run.with_wild(run.NO_UPGRADE, WC.id_of("slippery_ball/a2")), "node": null})
	Setup.entries.append({"data": _fig("speedo"), "team": 0, "pos": Vector2(300, 1000), "equipment": null, "finish": null,
			"upgrade": run.with_wild(run.NO_UPGRADE, WC.id_of("speedo/a3")), "node": null})
	Setup.entries.append({"data": _fig("grunt") if ResourceLoader.exists("res://resources/figures/grunt.tres") else _fig("pusher"), "team": 1, "pos": Vector2(540, 500), "equipment": null, "finish": null,
			"upgrade": run.NO_UPGRADE, "node": null})
	Setup.prepare()
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 12:
		await process_frame
		await physics_frame
	var blast = null
	var speedo = null
	for f in main._players:
		if is_instance_valid(f) and f.data.display_name == _fig("blastoid").display_name:
			blast = f
		if is_instance_valid(f) and f.data.display_name == _fig("speedo").display_name:
			speedo = f
	_check(blast != null and blast.upgrades.size() == 1, "Blastoid spawned with the Wild Card")
	var coat = null
	if blast != null:
		for e in blast._upgrade_effects:
			if "stacks" in e:
				coat = e
	_check(coat != null and int(coat.stacks) == 4, "its Slippery coat has 4 stacks")
	_check(speedo != null and speedo.ability.get_flicks_per_turn(speedo) == 3, "borrowed Speedo with Triple Dash flicks 3 times")
	main.queue_free()
	for i in 3:
		await process_frame

	# --- events ---
	run.start_new_run(0)
	run.deck[0] = _fig("duwall")
	run.deck[1] = _fig("bombo")
	run.deck_finish[1] = run.config.finish_pool[0]
	run.deck_upgrade[1] = Vector2i(0, 1)
	run.deck_equipment[0] = run.config.equipment_pool[0]
	var wild_event = load("res://scenes/events/wild_card.tscn").instantiate()
	wild_event.reveal_seconds = 0.05
	root.add_child(wild_event)
	await process_frame
	_check(wild_event.frame.content.get_child_count() == run.deck.size(), "Wild Card lists every figure")
	wild_event._pick(2)
	await create_timer(0.3).timeout
	_check(run.state_wild(run.deck_upgrade[2]) > 0, "event gave a Wild Card to the picked figure")
	wild_event.queue_free()
	wild_event = load("res://scenes/events/wild_card.tscn").instantiate()
	root.add_child(wild_event)
	await process_frame
	_check(wild_event.frame.content.get_child(2).disabled, "a figure that holds one is greyed out")
	wild_event.queue_free()
	var pool: Array = run.config.event_pool
	var names := []
	for e in pool:
		names.append(e.display_name)
	_check(names.has("Wild Card") and names.has("Two for One"), "both events are in the pool")
	for e in pool:
		if e.display_name == "Two for One":
			_check(e.acts == [2], "Two for One is act 2 only")
		if e.display_name == "Wild Card":
			_check(e.acts.is_empty(), "Wild Card is any act")

	# --- Two for One ---
	var two = load("res://scenes/events/two_for_one.tscn").instantiate()
	root.add_child(two)
	await process_frame
	var before: int = run.deck.size()
	var inv_before: int = run.equipment_inventory.size()
	two._picked.append(0)
	two._picked.append(1)
	two._confirm()
	two._do()
	_check(run.deck.size() == before + 1, "deck gains one slot (%d -> %d)" % [before, run.deck.size()])
	_check(run.deck[0] == run.config.starting_figure and run.deck[1] == run.config.starting_figure, "the two picked slots are Grunts")
	_check(run.deck_finish[1] == null and run.deck_upgrade[1] == run.NO_UPGRADE, "finish and upgrade are lost")
	_check(run.equipment_inventory.size() == inv_before + 1, "equipment went to storage")
	_check(run.deck[run.deck.size() - 1] == run.config.starting_figure, "the new slot holds a Grunt")
	two.queue_free()
	var two2 = load("res://scenes/events/two_for_one.tscn").instantiate()
	root.add_child(two2)
	await process_frame
	var blocked: bool = two2.frame.content.get_child(0).disabled  # (only one non-Grunt left)
	_check(blocked, "not offered with fewer than two non-Grunt figures")
	two2.queue_free()
	run.add_deck_slot()
	_check(run.deck.size() == before + 2 and run.deck_upgrade.size() == run.deck.size(), "works with Extra Pocket")

	print("ALL OK" if _fails.is_empty() else "FAILED: %s" % str(_fails))
	quit(0 if _fails.is_empty() else 1)
