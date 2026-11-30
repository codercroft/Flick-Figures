extends SceneTree
## Ultimate Shieldon opens with its shield up (every seed, with and without gear, sandbox too) and Count Downula's
## corner layout: godot --headless -s tools/shieldon_opening_test.gd --fixed-fps 60 (exit 1 on failure).
var _fails: Array[String] = []
const SEEDS := 40


func _initialize() -> void:
	_all()


func _check(ok: bool, what: String) -> void:
	if not ok:
		print("  [FAIL] ", what)
		_fails.append(what)


func _combat(encounter, level: int, rng_seed: int) -> Node:
	var run = root.get_node("RunManager")
	run.start_new_run(level)
	run.act = 1
	seed(rng_seed)
	run.sandbox_encounter = encounter
	var node := MapNode.new()
	node.type = MapNode.Type.ELITE
	run.node = node
	run._build_lineup()
	return load("res://scenes/main.tscn").instantiate()


func _shield_ok(main: Node, tag: String) -> void:
	var found := false
	for enemy in main._enemies:
		if enemy.core_ability().get_script().resource_path.ends_with("ultimate_shieldon_ability.gd"):
			found = true
			var ab = enemy.core_ability()
			_check(ab.has_shield(), tag + ": shield is up")
			var shapes := 0
			for child in enemy.get_children():
				if child is CollisionPolygon2D:
					shapes += 1
			_check(shapes == ab.intact_count() and shapes == 3, tag + ": all 3 segments exist (%d)" % shapes)
			var nearest = null
			for p in main._players:
				if nearest == null or p.global_position.distance_to(enemy.global_position) < nearest.global_position.distance_to(enemy.global_position):
					nearest = p
			var want: float = (nearest.global_position - enemy.global_position).angle() if nearest != null else Vector2.DOWN.angle()
			_check(absf(angle_difference(ab.shield_angle(), want)) < 0.05, tag + ": faces the nearest player figure")
	_check(found, tag + ": has an Ultimate Shieldon")


func _all() -> void:
	await create_timer(0.5).timeout
	var run = root.get_node("RunManager")
	var shieldon = load("res://resources/encounters/ultimate_shieldon.tres")
	# Normal combats, flat and with gear (Ascension 11 rolls enemy gear), checked the moment the scene is ready.
	for i in SEEDS:
		for level in [0, 11]:
			var main = _combat(shieldon, level, i * 7 + 1)
			root.add_child(main)
			current_scene = main
			_shield_ok(main, "seed %d A%d" % [i, level])
			main.queue_free()
			await process_frame
	# Gear wrapper: force an equipment item and a finish on the Shieldon.
	var pool: Array = run.config.equipment_pool
	var finish_pool: Array = run.config.finish_pool
	for i in 10:
		var main = _combat(shieldon, 0, i)
		for g in run.enemy_gear.size():
			run.enemy_gear[g] = {"equipment": pool[i % pool.size()], "finish": finish_pool[i % finish_pool.size()], "upgrade": Vector2i(-1, 0)}
		root.add_child(main)
		current_scene = main
		_shield_ok(main, "gear %d" % i)
		main.queue_free()
		await process_frame
	# Sandbox: the encounter from the sandbox lineup.
	var Setup = load("res://scripts/sandbox_setup.gd")
	for i in 5:
		Setup.begin()
		Setup.lineup_kind = "none"
		Setup.arena = run.config.boss_arena
		Setup.entries.append({"data": load("res://resources/figures/ultimate_shieldon.tres"), "team": 1, "pos": Vector2(450, 250),
				"equipment": null, "finish": null, "upgrade": Vector2i(-1, 0), "node": null})
		Setup.entries.append({"data": run.config.starting_figure, "team": 0, "pos": Vector2(200 + 100 * i, 700),
				"equipment": null, "finish": null, "upgrade": Vector2i(-1, 0), "node": null})
		Setup.prepare()
		var main = load("res://scenes/main.tscn").instantiate()
		root.add_child(main)
		current_scene = main
		_shield_ok(main, "sandbox %d" % i)
		main.queue_free()
		await process_frame
	Setup.active = false
	Setup.entries.clear()
	# Count Downula: Corner Posts, minions in the corners, nothing overlapping a wall.
	var downula = load("res://resources/encounters/count_downula.tres")
	var bottom_sides := {}
	for i in SEEDS:
		var main = _combat(downula, 0, i * 3 + 2)
		_check(run.arena != null and run.arena.display_name == "Corner Posts", "downula %d: Corner Posts (%s)" % [i, run.arena.display_name if run.arena else "none"])
		root.add_child(main)
		current_scene = main
		var by_name := {}
		for e in main._enemies:
			by_name[e.data.display_name] = e.global_position - main.board.board_rect.position
		_check(by_name.size() == 4, "downula %d: four figures %s" % [i, str(by_name)])
		for e in main._enemies:
			var local: Vector2 = e.global_position - main.board.board_rect.position
			_check(not run.arena.blocks_circle(local, e.radius), "downula %d: %s clear of the walls" % [i, e.data.display_name])
		var pos_names := by_name.keys()
		for n in pos_names:
			var v: Vector2 = by_name[n]
			if "Downula" in n:
				_check(v.distance_to(Vector2(450, 250)) < 1.0, "Downula stays in the middle")
			elif "Shieldon" in n:
				_check(v.x < 450 and v.y < 300, "Shieldon in the top-left corner")
			elif "Ghost" in n:
				_check(v.x > 450 and v.y < 300, "Ghost in the top-right corner")
			elif "Miner" in n:
				_check(v.y > 700 and (v.x < 200 or v.x > 700), "Land Miner in a bottom corner")
				bottom_sides[int(v.x > 450)] = true
		main.queue_free()
		await process_frame
	_check(bottom_sides.size() == 2, "the Land Miner used both bottom corners over %d seeds" % SEEDS)
	# Rarities.
	for pair in [["energizer", 0], ["absorber", 0], ["cluster", 0], ["pusher", 0], ["ghost", 1], ["spitter", 1]]:
		_check(load("res://resources/figures/%s.tres" % pair[0]).rarity == pair[1], "%s rarity" % pair[0])
	print("shieldon_opening_test: ", "FAILED (%d)" % _fails.size() if not _fails.is_empty() else "all ok")
	quit(1 if not _fails.is_empty() else 0)
