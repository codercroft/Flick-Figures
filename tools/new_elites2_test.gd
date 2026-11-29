extends SceneTree
## The Evil Wizard (enemy first, summon, curse) and the Brainrot Bros: godot --headless -s tools/new_elites2_test.gd --fixed-fps 60

var _fails: Array[String] = []


func _initialize() -> void:
	_all()


func _check(ok: bool, what: String) -> void:
	print("  [%s] %s" % ["ok" if ok else "FAIL", what])
	if not ok:
		_fails.append(what)


func _combat(encounter, relics := []) -> Node:
	var run = root.get_node("RunManager")
	run.start_new_run(0)
	run.act = 2
	for relic in relics:
		run.add_relic(relic)
	# a strong figure with gear so the curse has something to strip
	run.deck[0] = load("res://resources/figures/bombo.tres")
	run.deck_equipment[0] = load("res://resources/equipment/anchor.tres")
	run.deck_finish[0] = run.config.finish_pool[0]
	run.deck_upgrade[0] = Vector2i(0, 1)
	run.sandbox_encounter = encounter
	var node := MapNode.new()
	node.type = MapNode.Type.ELITE
	run.node = node
	run._build_lineup()
	var main = load("res://scenes/main.tscn").instantiate()
	main.enemy_think_time = 0.02
	root.add_child(main)
	current_scene = main
	for i in 4:
		await process_frame
	return main


func _until(cond: Callable, seconds := 40.0) -> bool:
	var t := 0.0
	while t < seconds:
		if cond.call():
			return true
		await create_timer(0.1).timeout
		t += 0.1
	return cond.call()


func _all() -> void:
	await create_timer(0.5).timeout
	var run = root.get_node("RunManager")
	var cfg = run.config
	var wiz_enc = load("res://resources/encounters/evil_wizard.tres")
	var bro_enc = load("res://resources/encounters/brainrot_bros.tres")
	_check(cfg.elite_encounters.filter(func(e): return e.available_in(2)).size() == 3, "act 3 has 3 elites (Mirror Match, Wizard, Bros)")

	print("The Evil Wizard")
	var walls_seen := false
	var main = await _combat(wiz_enc, [load("res://resources/relics/starter_walls.tres"), load("res://resources/relics/out_the_gate.tres"), load("res://resources/relics/opening_act.tres")])
	_check(main._state == main.State.ENEMY_TURN, "the fight starts on the enemy's turn")
	var t := 0.0
	while main._state == main.State.ENEMY_TURN and t < 40.0:
		walls_seen = walls_seen or main.arena._starter_walls.size() > 0
		await create_timer(0.05).timeout
		t += 0.05
	_check(main._state == main.State.PLAYER_TURN, "then it is the player's turn (%.1f s)" % t)
	_check(walls_seen, "Starter Walls covered the opening enemy turn")
	_check(main._gate_pending and main.player_flicks == 0, "Out the Gate still waits for the player's first turn; Opening Act is still unspent")
	var summons: int = main._enemies.size() - 1
	_check(summons == 1, "one summon after turn 1 (%d)" % summons)
	var cursed := false
	for p in main._players:
		if p.data.display_name != "Bombo" and p.deck_slot == 0:
			cursed = true
		if p.deck_slot == 0 and p.data.display_name == "Bombo" and p.equipment == null and p.finish == null and p.upgrade_state.y == 0:
			cursed = true
	_check(cursed, "his curse hit the strongest figure (the geared Bombo)")
	_check(run.deck[0].display_name == "Bombo" and run.deck_equipment[0] != null, "the deck itself is untouched")
	# a second enemy turn: one more summon, and the first summon flicks
	var flicks_before: int = main.enemy_flicks_made
	main._to_enemy_turn()
	await _until(func(): return main._state == main.State.PLAYER_TURN and main._enemy_turns_taken >= 2, 40.0)
	_check(main._enemies.size() == 3, "a second summon (%d enemies)" % main._enemies.size())
	_check(main.enemy_flicks_made - flicks_before == 2, "the Wizard moved and the first summon flicked (%d)" % (main.enemy_flicks_made - flicks_before))
	# the cap
	for i in 6:
		await main._wizard_spells(main._turn_serial)  # (the summon and curse steps alone)
	_check(main._enemies.size() <= 5, "never more than 4 summons (%d enemies)" % main._enemies.size())
	main.force_knock_off(main._wizard)
	main._check_game_over()
	await create_timer(0.3).timeout
	_check(main._state == main.State.GAME_OVER and main._enemies.is_empty(), "knocking off the Wizard wins and removes the summons")
	main.queue_free()
	await process_frame

	print("Brainrot Bros")
	main = await _combat(bro_enc)
	_check(run.encounter_back_wall and not run.enemy_goes_first, "back wall, player first")
	_check(main._state == main.State.PLAYER_TURN and main._enemies.size() == 2, "two Bros")
	_check(main._enemy_flicks_now() == 2, "2 flicks a turn")
	var a = main._enemies[0]
	_check(a.radius == 70.0 and is_equal_approx(a.mass, 1.5), "radius 70, mass 1.5")
	a.launch(Vector2(0, 1500))
	await create_timer(1.7).timeout
	_check(a.ability._used >= 2 and a.ability._icon_figure != null, "while it slides it fires moves (%d)" % a.ability._used)
	var settled := await _until(func(): return main._all_figures_resting(), 25.0)
	_check(settled, "everything settles again")
	main.force_knock_off(main._enemies[1])
	_check(main._enemy_flicks_now() == 1, "one flick when one Bro is left")
	main.queue_free()
	print("\nFAILED: %s" % [_fails] if not _fails.is_empty() else "\nAll checks passed")
	quit(1 if not _fails.is_empty() else 0)
