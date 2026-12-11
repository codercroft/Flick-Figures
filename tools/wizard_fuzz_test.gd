extends SceneTree
## Evil Wizard turns, through the real turn flow (Main._to_enemy_turn), over many seeds and awkward situations. Every turn must
## demote a figure, summon (unless at the cap) and flick every living summon. The checks read `Main.wizard_log`.
## godot --headless -s tools/wizard_turn_test.gd --fixed-fps 60 (exit 1 on failure)
var _fails: Array[String] = []
const SEEDS := 8
const TURNS := 6


func _initialize() -> void:
	_all()


func _check(ok: bool, what: String) -> void:
	if not ok:
		print("  [FAIL] ", what)
		_fails.append(what)


func _until(cond: Callable, seconds := 90.0) -> bool:
	var t := 0.0
	while t < seconds:
		if cond.call():
			return true
		await create_timer(0.05).timeout
		t += 0.05
	return cond.call()


func _count(log: Array, needle: String) -> int:
	var n := 0
	for line in log:
		if str(line).contains(needle):
			n += 1
	return n


func _combat(rng_seed: int, figure, upgrade, equip) -> Node:
	var run = root.get_node("RunManager")
	run.start_new_run(0)
	run.deck[0] = figure
	run.deck_upgrade[0] = upgrade
	run.deck_equipment[0] = equip
	while run.deck.size() > 1:  # only this figure: the Wizard has to demote it
		run.remove_deck_slot(run.deck.size() - 1)
	run.act = 1
	seed(rng_seed)
	run.sandbox_encounter = load("res://resources/encounters/evil_wizard.tres")
	var node := MapNode.new()
	node.type = MapNode.Type.ELITE
	run.node = node
	run._build_lineup()
	var main = load("res://scenes/main.tscn").instantiate()
	main.enemy_think_time = 0.02
	main.max_flick_force = 400.0
	root.add_child(main)
	current_scene = main
	await process_frame
	return main


func _all() -> void:
	await create_timer(0.5).timeout
	Engine.time_scale = 4.0
	var run = root.get_node("RunManager")
	var figures: Array = run.config.registry.draftable.duplicate()
	figures.append(run.config.registry.grunts[0])
	var gear = run.config.equipment_pool
	var n := 0
	for figure in figures:
		for variant in 3:
			var upgrade := Vector2i(-1, 0)
			if variant > 0 and run.tree_for(figure) != null:
				upgrade = Vector2i(variant - 1, 3)
			var item = gear[n % gear.size()] if variant == 2 else null
			n += 1
			var main = await _combat(n, figure, upgrade, item)
			var log: Array = []
			var turn_ok := true
			for turn in 3:
				var from: int = main.wizard_log.size()
				if turn > 0:
					main._to_enemy_turn()
				var ok := await _until(func(): return main._state == main.State.PLAYER_TURN and main._enemy_turns_taken >= turn + 1, 60.0)
				var lines: Array = main.wizard_log.slice(from)
				var demoted := _count(lines, "demoted ") + _count(lines, "demote fallback")
				var summoned := _count(lines, "summoned ") + _count(lines, "summon skipped")
				if not ok or demoted != 1 or summoned != 1 or _count(lines, "cut short") > 0 or _count(lines, "FAILED") > 0 or _count(lines, " flicked:") < 1:
					_check(false, "%s variant %d turn %d (finished %s): %s" % [figure.display_name, variant, turn + 1, str(ok), str(lines)])
					turn_ok = false
					break
			if turn_ok:
				print("ok ", figure.display_name, " v", variant)
			main.queue_free()
			await process_frame
			await process_frame
	Engine.time_scale = 1.0
	print("wizard_fuzz: ", "FAILED (%d)" % _fails.size() if not _fails.is_empty() else "all ok")
	quit(1 if not _fails.is_empty() else 0)
