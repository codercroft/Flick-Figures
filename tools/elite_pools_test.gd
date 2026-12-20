extends SceneTree
## Elite pools by act and the Evil Wizard's arenas / spawn spots: godot --headless -s tools/elite_pools_test.gd --fixed-fps 60 (exit 1 on failure).
var _fails: Array[String] = []


func _initialize() -> void:
	_all()


func _check(ok: bool, what: String) -> void:
	if not ok:
		print("  [FAIL] ", what)
		_fails.append(what)


func _names(pool: Array, act_index: int) -> Array:
	return pool.filter(func(e): return e.available_in(act_index)).map(func(e): return e.display_name)


func _all() -> void:
	await create_timer(0.5).timeout
	var run = root.get_node("RunManager")
	var pool: Array = run.config.elite_encounters
	var a2 := _names(pool, 1)
	var a3 := _names(pool, 2)
	for n in ["Ultimate Shieldon", "The Invisible Guy", "The Evil Wizard"]:
		_check(a2.has(n), "act 2 has " + n)
	for n in ["Mirror Match", "Count Downula", "Brainrot Bros"]:
		_check(a3.has(n), "act 3 has " + n)
	_check(not a2.has("Count Downula") and not a3.has("The Evil Wizard"), "Downula left act 2, Wizard left act 3")
	var wiz = load("res://resources/encounters/evil_wizard.tres")
	var seen := {}
	var radius_ok := true
	for i in 60:
		run.start_new_run(0)
		run.act = 2
		seed(i)
		run.sandbox_encounter = wiz
		var node := MapNode.new()
		node.type = MapNode.Type.ELITE
		run.node = node
		run._build_lineup()
		seen[run.arena.display_name] = true
		var main = load("res://scenes/main.tscn").instantiate()
		root.add_child(main)
		current_scene = main
		var wizard = main._enemies[0]
		_check(is_equal_approx(wizard.mass, 3.2), "wizard mass doubled (%f)" % wizard.mass)
		var local: Vector2 = wizard.global_position - main.board.board_rect.position
		_check(not run.arena.blocks_circle(local, wizard.radius), "wizard start clear of walls on " + run.arena.display_name)
		# summons around him (several tries, as the real spell does)
		for k in 6:
			var spot: Vector2 = main._free_spot_near(wizard, 60.0, 40.0)
			if spot != Vector2.INF:
				var l: Vector2 = spot - main.board.board_rect.position
				_check(not run.arena.blocks_circle(l, 60.0), "summon spot clear of walls on " + run.arena.display_name)
		main.queue_free()
		await process_frame
	_check(seen.size() == 1 and seen.has("Fortress Walls"), "always Fortress Walls: %s" % str(seen.keys()))
	# Brainrot Bros never plays on Side Rails (random arena, Side Rails excluded), at several Ascension levels.
	var brain = load("res://resources/encounters/brainrot_bros.tres")
	var rails_seen := false
	var other_arenas := {}
	for level in [0, 5, 10]:
		for i in 80:
			run.start_new_run(level)
			run.act = 2
			seed(i + 1000 * level)
			run.sandbox_encounter = brain
			var bnode := MapNode.new()
			bnode.type = MapNode.Type.ELITE
			run.node = bnode
			run._build_lineup()
			if run.arena != null:
				rails_seen = rails_seen or run.arena.display_name == "Side Rails"
				other_arenas[run.arena.display_name] = true
	_check(not rails_seen, "Brainrot Bros is never on Side Rails (%d other layouts seen)" % other_arenas.size())
	_check(other_arenas.size() > 3, "and still rolls a variety of arenas")
	print("elite_pools_test: ", "FAILED (%d)" % _fails.size() if not _fails.is_empty() else "all ok")
	quit(1 if not _fails.is_empty() else 0)
