extends SceneTree
## Relic row, Bloodluster stacks, Bumper Duo arena, rarity pick bonus: godot --headless -s tools/misc_changes_test.gd (exit 1 on failure).
var _fails: Array[String] = []
var _main: Node


func _initialize() -> void:
	_all()


func _check(ok: bool, what: String) -> void:
	print("  [%s] %s" % ["ok" if ok else "FAIL", what])
	if not ok:
		_fails.append(what)


func _frames(n: int) -> void:
	for i in n:
		await process_frame
		await physics_frame


func _entry(data, team: int, pos: Vector2) -> Dictionary:
	return {"data": data, "team": team, "pos": pos, "equipment": null, "finish": null, "upgrade": Vector2i(-1, 0), "node": null}


func _start(entries: Array) -> void:
	if is_instance_valid(_main):
		_main.queue_free()
		await _frames(3)
	var Setup = load("res://scripts/sandbox_setup.gd")
	Setup.begin()
	Setup.lineup_kind = "none"
	Setup.arena = root.get_node("RunManager").config.boss_arena
	Setup.ai_off = true
	for e in entries:
		Setup.entries.append(e)
	Setup.prepare()
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	current_scene = _main
	await _frames(6)



func _all() -> void:
	await _frames(3)
	var run = root.get_node("RunManager")
	var cfg = run.config
	print("Relic row")
	run.start_new_run(0)
	var base_h: float = load("res://scripts/top_bar.gd").height()
	for r in cfg.relic_pool.slice(0, 12):
		run.relics.append(r)
	var with_h: float = load("res://scripts/top_bar.gd").height()
	_check(with_h - base_h > 40.0 and with_h - base_h < 90.0, "the relic row adds a compact strip (%.0f px)" % (with_h - base_h))
	var bar = load("res://scripts/top_bar.gd").new()
	root.add_child(bar)
	await _frames(3)
	_check(bar._relic_panel.visible and bar._relic_box.get_child_count() == 12, "12 relic icons shown in the row")
	_check(bar._relic_scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO, "the row scrolls sideways")
	bar._on_relic_pressed(run.relics[0])
	_check(bar._relic_info.visible and run.relics[0].display_name in bar._relic_info_label.text, "tapping a relic shows its description")
	bar._on_relic_pressed(run.relics[0])
	_check(not bar._relic_info.visible, "tapping it again hides it")
	bar.queue_free()
	run.relics.clear()

	print("Bloodluster damping stacks")
	var bl = load("res://scripts/abilities/bloodluster_ability.gd").new()
	_check(is_equal_approx(bl.damping_multiplier_per_kill, 2.5), "x2.5 damping per kill at base (compounding)")
	_check(is_equal_approx(load("res://resources/upgrades/bloodluster/a1.tres").ability_overrides["damping_multiplier_per_kill"], 1.3), "Frenzy tier 1: x1.3")
	_check(is_equal_approx(load("res://resources/upgrades/bloodluster/a3.tres").ability_overrides["damping_multiplier_per_kill"], 1.0), "tier 3: none")

	print("Bumper Duo arena")
	var duo = load("res://resources/encounters/bumper_duo.tres")
	var seen_low := {}
	for level in [0, 6, 7, 9, 13]:
		for i in 25:
			run.start_new_run(level)
			run.act = 0
			seed(i * 11 + level)
			run.sandbox_encounter = duo
			var node := MapNode.new()
			node.type = MapNode.Type.ELITE
			run.node = node
			run._build_lineup()
			if level >= 7:
				_check(run.arena.display_name == "Corner Posts", "A%d seed %d: Corner Posts (%s)" % [level, i, run.arena.display_name])
			else:
				seen_low[run.arena.display_name] = true
	_check(seen_low.size() > 1, "below the Hardened Elites level the arena stays random (%s)" % str(seen_low.keys()))

	print("Rarity pick bonus")
	await _start([_entry(load("res://resources/figures/grunt.tres"), 0, Vector2(540, 1000)), _entry(load("res://resources/figures/grunt.tres"), 1, Vector2(300, 600)),
			_entry(load("res://resources/figures/aggro_bom.tres"), 1, Vector2(540, 600)), _entry(load("res://resources/figures/bumper.tres"), 1, Vector2(780, 600)),
			_entry(load("res://resources/figures/duwall.tres"), 1, Vector2(100, 400))])
	var ai = _main.ai
	run.node = null
	run.encounter_fixed_order = false
	var bonus: Array = _main._enemies.map(func(e): return ai._rarity_pick_bonus(e))
	_check(bonus == [0.0, ai.rarity_pick_bonus_common, ai.rarity_pick_bonus_rare, ai.rarity_pick_bonus_uncommon], "Grunt 0 < Common < Uncommon < Rare weights: %s" % str(bonus))
	_check(ai.rarity_pick_bonus_common < ai.rarity_pick_bonus_uncommon and ai.rarity_pick_bonus_uncommon < ai.rarity_pick_bonus_rare, "weights are ordered")
	run.encounter_fixed_order = true
	_check(ai._rarity_pick_bonus(_main._enemies[2]) == 0.0, "none in a fixed-order encounter (Wizard, Downula)")
	run.encounter_fixed_order = false
	var bnode := MapNode.new()
	bnode.type = MapNode.Type.BOSS
	run.node = bnode
	_check(ai._rarity_pick_bonus(_main._enemies[2]) == 0.0, "none in a boss fight")
	run.node = null
	_check(ai._rarity_pick_bonus(_main._players[0]) == 0.0, "none for the player side")

	if _fails.is_empty():
		print("ALL OK")
		quit(0)
	else:
		print("FAILED: ", _fails)
		quit(1)
