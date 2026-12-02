extends SceneTree
## Elite Relics Ascension: act 3 maps have more elites and sometimes an all-elite row: godot --headless -s tools/map_elites_test.gd (exit 1 on failure).
var _fails: Array[String] = []
const MAPS := 600


func _initialize() -> void:
	_all()


func _check(ok: bool, what: String) -> void:
	if not ok:
		print("  [FAIL] ", what)
		_fails.append(what)


## The fewest elites on any path from the first column to the boss.
func _min_elites(map, id: int, memo: Dictionary) -> int:
	if memo.has(id):
		return memo[id]
	var node = map.nodes[id]
	var own := 1 if node.type == MapNode.Type.ELITE else 0
	var best := 0
	if not node.next.is_empty():
		best = 1000
		for n in node.next:
			best = mini(best, _min_elites(map, n, memo))
	memo[id] = own + best
	return own + best


func _stats(config, mult: float, row_chance: float, tag: String) -> Dictionary:
	var elites := 0
	var rows := 0
	var shops := 0
	var events := 0
	for i in MAPS:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([tag, i])
		var map = ActMap.generate(config, rng, mult, row_chance)
		for node in map.nodes:
			if node.type == MapNode.Type.ELITE:
				elites += 1
			elif node.type == MapNode.Type.SHOP:
				shops += 1
			elif node.type == MapNode.Type.EVENT:
				events += 1
		# the chest row is always all chests
		for id in map.column_ids(config.chest_column):
			_check(map.nodes[id].type == MapNode.Type.TREASURE, "%s %d: chest row intact" % [tag, i])
		var memo := {}
		var fewest := 1000
		for id in map.column_ids(0):
			fewest = mini(fewest, _min_elites(map, id, memo))
		if map.elite_row >= 0:
			rows += 1
			_check(map.elite_row >= config.elite_from_column and map.elite_row != config.chest_column, "%s %d: elite row in a legal column (%d)" % [tag, i, map.elite_row])
			for id in map.column_ids(map.elite_row):
				_check(map.nodes[id].type == MapNode.Type.ELITE, "%s %d: the whole row is elites" % [tag, i])
			_check(fewest >= 1, "%s %d: every path fights an elite" % [tag, i])
		else:
			_check(map.elites_are_optional(), "%s %d: elites avoidable without the row" % [tag, i])
			_check(fewest >= 0, "")
		var has_elite := false
		for node in map.nodes:
			has_elite = has_elite or node.type == MapNode.Type.ELITE
		_check(has_elite, "%s %d: at least one elite" % [tag, i])
	return {"elites": float(elites) / MAPS, "rows": float(rows) / MAPS, "shops": float(shops) / MAPS, "events": float(events) / MAPS}


func _all() -> void:
	await create_timer(0.5).timeout
	var run = root.get_node("RunManager")
	var config = run.config.map
	var base := _stats(config, 1.0, 0.0, "base")
	var hard := _stats(config, run.config.ascension.act3_elite_chance_multiplier, run.config.ascension.act3_elite_row_chance, "hard")
	print("base: %s\nhard: %s" % [str(base), str(hard)])
	_check(base.rows == 0.0, "no elite row without the Ascension")
	_check(hard.rows > 0.4 and hard.rows < 0.6, "about half of the hard maps have an elite row (%.2f)" % hard.rows)
	_check(hard.elites > base.elites * 1.7, "far more elites (%.1f vs %.1f per map)" % [hard.elites, base.elites])
	_check(hard.shops > 1.5 and hard.events > 1.5, "shops and events still appear (%.2f / %.2f)" % [hard.shops, hard.events])
	# through the run manager: only act 3 at Ascension 8
	for case in [[8, 2, true], [8, 1, false], [7, 2, false], [12, 2, true]]:
		var rows := 0
		var maps := 0
		for i in 40:
			run.start_new_run(case[0])
			run.run_seed = i * 13 + 5
			run.act = case[1]
			run._start_act()
			maps += 1
			if run.map.elite_row >= 0:
				rows += 1
		if case[2]:
			_check(rows > 8 and rows < 32, "A%d act %d: elite rows on about half the maps (%d/%d)" % [case[0], case[1] + 1, rows, maps])
		else:
			_check(rows == 0, "A%d act %d: never an elite row (%d)" % [case[0], case[1] + 1, rows])
	print("map_elites_test: ", "FAILED (%d)" % _fails.size() if not _fails.is_empty() else "all ok")
	quit(1 if not _fails.is_empty() else 0)
