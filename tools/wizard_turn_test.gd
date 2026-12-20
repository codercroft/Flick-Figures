extends SceneTree
## Evil Wizard turns, through the real turn flow (Main._to_enemy_turn), over many seeds and awkward situations. Every turn must
## curse a figure (DOWNGRADE or TRANSFIGURE), summon (unless at the cap) and flick every living summon. The checks read `Main.wizard_log`.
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


func _combat(rng_seed: int, gear := false, arena_override = null) -> Node:
	var run = root.get_node("RunManager")
	run.start_new_run(0)
	run.act = 1
	seed(rng_seed)
	run.sandbox_encounter = load("res://resources/encounters/evil_wizard.tres")
	var node := MapNode.new()
	node.type = MapNode.Type.ELITE
	run.node = node
	run._build_lineup()
	if arena_override != null:
		run.arena = arena_override
	if gear:  # gear wraps the Wizard's ability in a CombinedAbility
		run.enemy_gear[0] = {"equipment": run.config.equipment_pool[0], "finish": run.config.finish_pool[0], "upgrade": Vector2i(-1, 0)}
	var main = load("res://scenes/main.tscn").instantiate()
	main.enemy_think_time = 0.02
	main.max_flick_force = 400.0  # weak flicks: nobody falls off, so every turn is countable
	root.add_child(main)
	current_scene = main
	await process_frame
	return main


## Runs enemy turn number `n` (turn 1 is the opening one) and returns its log lines.
func _turn(main, n: int) -> Array:
	var from: int = main.wizard_log.size() if n > 1 else 0
	if n > 1:
		main._to_enemy_turn()
	var ok := await _until(func(): return main._state == main.State.PLAYER_TURN and main._enemy_turns_taken >= n)
	_check(ok, "turn %d finished" % n)
	return main.wizard_log.slice(from)


func _count(log: Array, needle: String) -> int:
	var n := 0
	for line in log:
		if str(line).contains(needle):
			n += 1
	return n


## The rules of one turn, read from its log. `summons_before` = living summons at its start.
func _check_turn(log: Array, summons_before: int, tag: String) -> void:
	var cursed := _count(log, "curse DOWNGRADE") + _count(log, "curse TRANSFIGURE")
	_check(cursed == 1, "%s: exactly one curse (%d) %s" % [tag, cursed, str(log) if cursed != 1 else ""])
	var summoned := _count(log, "summoned ")
	if summons_before >= 4:
		_check(summoned == 0 and _count(log, "summon skipped") == 1, "%s: at the cap the summon is skipped" % tag)
	else:
		_check(summoned == 1, "%s: exactly one summon (%d) %s" % [tag, summoned, str(log) if summoned != 1 else ""])
	var expected := summons_before + summoned
	var flicked := _count(log, " flicked:")
	_check(flicked == expected, "%s: every living summon flicked (%d of %d) %s" % [tag, flicked, expected, str(log) if flicked != expected else ""])
	_check(_count(log, "cut short") == 0 and _count(log, "FAILED") == 0, "%s: nothing cut short or failed" % tag)


func _run_turns(main, turns: int, tag: String) -> void:
	var summons := 0
	for turn in range(1, turns + 1):
		var log := await _turn(main, turn)
		_check_turn(log, summons, "%s turn %d" % [tag, turn])
		summons = main._enemies.size() - 1


func _all() -> void:
	await create_timer(0.5).timeout
	var run = root.get_node("RunManager")
	var enc = load("res://resources/encounters/evil_wizard.tres")
	_check(enc.arena.display_name == "Fortress Walls", "the fight is on Fortress Walls")

	print("The real lineup always picks Fortress Walls (never a random layout such as the Gauntlet)")
	for seed_i in 25:
		var r = root.get_node("RunManager")
		r.start_new_run(0)
		r.act = 1
		seed(seed_i + 100)
		r.sandbox_encounter = null
		r.fought_elites.clear()
		var elite := MapNode.new()
		elite.type = MapNode.Type.ELITE
		r.node = elite
		r._build_lineup()
		if r.current_encounter == enc:
			_check(r.arena.display_name == "Fortress Walls", "seed %d: Wizard fight on %s" % [seed_i, r.arena.display_name])

	print("Gauntlet (if it ever is the layout): start and spots clear of its walls")
	var gauntlet = load("res://resources/arenas/gauntlet.tres")
	var gmain = await _combat(7, false, gauntlet)
	var gwiz = gmain._enemies[0]
	var gtable: Rect2 = gmain.board.board_rect
	_check(not gauntlet.blocks_circle(gwiz.global_position - gtable.position, gwiz.radius), "Gauntlet: start spot clear")
	for i in 150:
		var gp := Vector2(randf_range(gtable.position.x + 80.0, gtable.end.x - 80.0), randf_range(gtable.position.y + 80.0, gtable.end.y - 300.0))
		gwiz.global_position = gp
		for spot in [gmain._free_spot_near(gwiz, 45.0, 40.0), gmain._free_spot_nearest(gp, 45.0)]:
			if spot != Vector2.INF:
				_check(not gauntlet.blocks_circle(spot - gtable.position, 45.0), "Gauntlet: free spot %s clear" % str(spot))
	gmain.queue_free()
	await process_frame

	print("Plain turns")
	for seed_i in SEEDS:
		var main = await _combat(seed_i * 5 + 3)
		var wiz = main._enemies[0]
		var local: Vector2 = wiz.global_position - main.board.board_rect.position
		_check(not run.arena.blocks_circle(local, wiz.radius), "seed %d: start clear of the walls and bunkers" % seed_i)
		_check(is_equal_approx(wiz.mass, 3.2), "mass 3.2")
		await _run_turns(main, TURNS, "seed %d" % seed_i)
		main.queue_free()
		await process_frame

	print("Spots: next to him and the nearest free spot, anywhere he stands")
	var main = await _combat(1)
	var table: Rect2 = main.board.board_rect
	var space_tested := 0
	for i in 150:
		var p := Vector2(randf_range(table.position.x + 80.0, table.end.x - 80.0), randf_range(table.position.y + 80.0, table.end.y - 300.0))
		main._enemies[0].global_position = p
		for spot in [main._free_spot_near(main._enemies[0], 45.0, 40.0), main._free_spot_nearest(p, 45.0)]:
			if spot != Vector2.INF:
				space_tested += 1
				_check(not run.arena.blocks_circle(spot - table.position, 45.0), "free spot %s is clear of the walls and bunkers" % str(spot))
	_check(space_tested > 200, "many spots checked (%d)" % space_tested)
	main.queue_free()
	await process_frame

	print("Wizard wearing gear (a CombinedAbility)")
	main = await _combat(11, true)
	_check(main._wizard != null, "he is found even with gear on")
	await _run_turns(main, 4, "gear")
	main.queue_free()
	await process_frame

	print("After a Rewind")
	main = await _combat(12)
	await _run_turns(main, 2, "rewind pre")
	main._take_snapshot()
	var old_wizard = main._wizard
	_check(main.rewind(), "rewind works")
	await process_frame
	await process_frame
	_check(main._wizard != old_wizard and main._is_alive(main._wizard), "the Wizard is the new figure after Rewind")
	var summons: int = main._enemies.size() - 1
	var log: Array = await _turn(main, 3)
	_check_turn(log, summons, "after rewind")
	main.queue_free()
	await process_frame

	print("Bummer beside him")
	main = await _combat(13)
	var bummer = load("res://resources/figures/bummer.tres")
	main._players.append(main._spawn_figure(0, bummer, main._enemies[0].global_position + Vector2(0, 160)))
	await _run_turns(main, 3, "bummer")
	main.queue_free()
	await process_frame

	print("Starting at an edge (edge step, then the rest)")
	main = await _combat(14)
	await _turn(main, 1)
	main._enemies[0].global_position = Vector2(main.board.board_rect.position.x + 70.0, main.board.board_rect.position.y + 300.0)
	var edge_log: Array = await _turn(main, 2)
	_check(_count(edge_log, "edge step") == 1, "he stepped away from the edge")
	_check_turn(edge_log, 1, "edge")
	main.queue_free()
	await process_frame

	print("Every spot next to him is blocked")
	main = await _combat(15)
	await _turn(main, 1)
	var wizard = main._enemies[0]
	for ring in [wizard.radius + 70.0, wizard.radius + 150.0]:
		for i in 20:
			var f = main._spawn_figure(0, load("res://resources/figures/grunt.tres"), wizard.global_position + Vector2.from_angle(TAU * i / 20.0) * ring)
			main._players.append(f)
	var blocked: Array = await _turn(main, 2)
	_check(_count(blocked, "nearest free spot") == 1, "summoned at the nearest free spot: %s" % str(blocked))
	_check_turn(blocked, 1, "blocked")
	main.queue_free()
	await process_frame

	print("All the player's figures on the board, all already plain, Gear Man items")
	main = await _combat(16)
	for p in main._players:
		p.on_deck = false
		p.equipment_locked = true
	await _run_turns(main, 8, "plain")  # 4 figures: every one is demoted, then demoted again
	main.queue_free()
	await process_frame

	await _curses()

	print("wizard_turn_test: ", "FAILED (%d)" % _fails.size() if not _fails.is_empty() else "all ok")
	quit(1 if not _fails.is_empty() else 0)


## A strong, fully geared figure to be cursed (Bombo, path A tier 2, an item and a finish).
func _geared(main) -> Figure:
	var run = root.get_node("RunManager")
	for p in main._players:
		p.queue_free()
	main._players.clear()
	var f = main._spawn_figure(0, load("res://resources/figures/bombo.tres"), main.board.board_rect.position + Vector2(450, 900),
		run.config.equipment_pool[0], run.config.finish_pool[0], Vector2i(0, 2))
	main._players.append(f)
	return f


func _find_cursed(main) -> Figure:
	for p in main._players:
		if is_instance_valid(p) and p.has_meta("demoted"):
			return p
	return null


func _curses() -> void:
	print("Curses: DOWNGRADE, TRANSFIGURE with equivalent upgrades, the fallback")
	var run = root.get_node("RunManager")
	# DOWNGRADE: same figure, no upgrades, no equipment, finish kept
	var main = await _combat(21)
	await _turn(main, 1)
	main._wizard.core_ability().downgrade_chance = 1.0
	var f := _geared(main)
	var base = f.base_data
	var log: Array = await _turn(main, 2)
	_check(_count(log, "curse DOWNGRADE") == 1, "DOWNGRADE cast: %s" % str(log))
	var c := _find_cursed(main)
	_check(c != null and c.base_data == base, "DOWNGRADE keeps the same figure")
	if c != null:
		_check(c.upgrade_state == run.NO_UPGRADE, "DOWNGRADE removed all upgrades")
		_check(c.equipment == null, "DOWNGRADE stripped the equipment")
		_check(c.finish != null, "DOWNGRADE keeps the finish")
	main.queue_free()
	await process_frame

	# TRANSFIGURE: a different Common figure, same path and tier, gear carried over
	main = await _combat(22)
	await _turn(main, 1)
	main._wizard.core_ability().downgrade_chance = 0.0
	f = _geared(main)
	base = f.base_data
	log = await _turn(main, 2)
	_check(_count(log, "curse TRANSFIGURE") == 1, "TRANSFIGURE cast: %s" % str(log))
	c = _find_cursed(main)
	_check(c != null and c.base_data != base, "TRANSFIGURE gives a different figure")
	if c != null:
		var tree = run.tree_for(c.base_data)
		if tree != null:
			_check(c.upgrade_state == Vector2i(0, 2), "same path and tier on the new tree (%s)" % str(c.upgrade_state))
		else:
			_check(c.upgrade_state == run.NO_UPGRADE, "no tree, no upgrades")
		_check(c.equipment != null and c.finish != null, "equipment and finish carried over")
	main.queue_free()
	await process_frame

	# DOWNGRADE with nothing to strip becomes TRANSFIGURE
	main = await _combat(23)
	await _turn(main, 1)
	main._wizard.core_ability().downgrade_chance = 1.0
	for p in main._players:
		_check(p.equipment == null and p.upgrade_state == run.NO_UPGRADE, "starting figures are plain")
	log = await _turn(main, 2)
	_check(_count(log, "curse TRANSFIGURE") == 1 and _count(log, "curse DOWNGRADE") == 0, "plain target falls back to TRANSFIGURE: %s" % str(log))
	main.queue_free()
	await process_frame
