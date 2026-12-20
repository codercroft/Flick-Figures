extends SceneTree
## Reset button, extra starting Grunt, No Training Wheels level, Lizard's Foot (2026-12-21).
## godot --headless --fixed-fps 60 -s tools/reset_test.gd (own XDG_DATA_HOME)
var _fails: Array[String] = []
var run


func _initialize() -> void:
	_all()


func _check(ok: bool, what: String) -> void:
	print("  [%s] %s" % ["ok" if ok else "FAIL", what])
	if not ok:
		_fails.append(what)


func _start_combat(level: int):
	run.start_new_run(level)
	var id: int = run.reachable_nodes()[0]
	run.enter_node(id)
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await process_frame
	await physics_frame
	return main


func _all() -> void:
	run = root.get_node("RunManager")
	await process_frame
	var cfg = run.config.ascension

	print("Extra starting Grunt")
	for level in [0, 1, 2, 3]:
		run.start_new_run(level)
		_check(run.deck.size() == 5 and run.deck_equipment.size() == 5 and run.deck_upgrade.size() == 5, "A%d starts with 5 Grunts" % level)
	for level in [4, 5, 14]:
		run.start_new_run(level)
		_check(run.deck.size() == 4, "A%d starts with 4 Grunts" % level)
	_check(cfg.level_name(4) == "No Training Wheels" and cfg.level_training == 4 and cfg.level_economy == 5 and cfg.level_terrain == 14 and cfg.max_level == 14, "level 4 inserted, the rest shifted up")
	_check(cfg.level_descriptions.size() == cfg.level_names.size(), "a description for every level")

	print("Ascension migration")
	var AP = load("res://scripts/ascension_progress.gd")
	_check(AP.VERSION == 4, "version 4")
	_check(AP.migrate_level(3, 3) == 3 and AP.migrate_level(4, 3) == 5 and AP.migrate_level(13, 3) == 14, "version 3 levels: 4+ shift up by one")
	_check(AP.migrate_level(4, 4) == 4, "current version: unchanged")
	_check(AP.migrate_level(5, 1) == 7 and AP.migrate_level(10, 1) == 13 and AP.migrate_level(4, 1) == 5, "old version 1 levels go through every insertion")
	_check(AP.migrate_level(8, 2) == 10, "version 2 level 8 -> 10")
	var RH = load("res://scripts/run_history.gd")
	_check(RH.ascension_label({"ascension": 5, "asc_version": 3, "won": true}, cfg) == "Ascension 5 (old: Upgraded Enemies)", "a version 3 history entry keeps its old name")
	_check(RH.ascension_label({"ascension": 5, "asc_version": 4, "won": true}, cfg) == "Ascension 5", "a version 4 entry is plain")
	_check(RH.ascension_label({"ascension": 3, "asc_version": 3, "won": true}, cfg) == "Ascension 3", "levels below the insertion are unchanged")

	print("Reset restores the start-of-fight state")
	var main = await _start_combat(0)
	_check(run.reset_visible() and run.reset_available() and not run.combat_snapshot.is_empty(), "A0 combat: reset visible and available")
	var money0: int = run.money
	var powers0: int = run.powers.size()
	var power = run.config.power_pool[0]
	var node0 = run.node
	var enemies0: int = run.enemies.size()
	var arena0 = run.arena
	var relic_count0: int = run.relics.size()
	# change things the way a fight does
	run.money += 7
	run.powers[0] = power
	run._sync_flags()
	run.deck_scaler[0].kills = 3
	run.deck_scaler[0].power = 1.5
	run.upgradler_deaths = 4
	run.upgradler_kills = 2
	run.team_power_bonus = 0.2
	run.add_relic(run.config.relic_pool[0])
	run.equipment_inventory.append(run.config.equipment_pool[0])
	_check(run.reset_combat(), "reset works")
	_check(run.money == money0 and run.powers[0] == null and run.powers.size() == powers0, "money and powers restored")
	_check(int(run.scaler_growth(0).kills) == 0 and is_equal_approx(float(run.scaler_growth(0).power), 1.0), "Scaler / Greed growth back to the start")
	_check(run.upgradler_deaths == 0 and run.upgradler_kills == 0 and is_zero_approx(run.team_power_bonus), "Upgradler counters and team bonus back")
	_check(run.relics.size() == relic_count0 and run.equipment_inventory.is_empty(), "relics and equipment inventory back")
	_check(run.node == node0 and run.enemies.size() == enemies0 and run.arena == arena0, "same node, enemies and arena")
	_check(run.deck.size() == 5, "deck restored (5)")
	_check(run.reset_used and not run.reset_available(), "used: greyed out")
	_check(not run.reset_combat(), "a second reset is refused")
	# the reloaded fight keeps the ORIGINAL snapshot
	main.queue_free()
	await process_frame
	run.money += 3
	var again = load("res://scenes/main.tscn").instantiate()
	root.add_child(again)
	current_scene = again
	await process_frame
	_check(not run.resuming_snapshot and int(run.combat_snapshot.money) == money0, "the restarted fight keeps the first snapshot")
	run.money = money0
	_check(run.reset_visible() and not run.reset_available(), "still visible but disabled after use")

	print("Save / load")
	var Save = load("res://scripts/run_save.gd")
	run.act = 0
	run.finish_node()
	Save.save(run)
	run.reset_used = false
	Save.load_into(run)
	_check(run.reset_used, "'used' survives save / load")
	run.start_new_run(0)
	_check(not run.reset_used, "a new run: not used")

	print("Not in No Training Wheels / sandbox")
	var main4 = await _start_combat(4)
	_check(not run.reset_visible() and not run.reset_available() and not run.reset_combat(), "A4: no reset button")
	main4.queue_free()
	await process_frame

	print("Double Boss: resets the current boss")
	run.start_new_run(13)
	run.act = 2
	run.in_second_boss = true
	var second_flag: bool = run.in_second_boss
	run.combat_snapshot = {}
	run.take_combat_snapshot()
	run.in_second_boss = false
	run.combat = null
	_check(true, "(snapshot holds in_second_boss: %s)" % str(run.combat_snapshot.get("in_second_boss")))
	_check(run.combat_snapshot.get("in_second_boss") == second_flag, "the snapshot remembers which boss")

	print("Lizard's Foot")
	var foot = load("res://resources/relics/lizards_foot.tres")
	_check(foot in run.config.relic_pool and foot.rarity == 2, "in the pool, Rare")
	var main2 = await _start_combat(4)
	run.add_relic(foot)
	run.combat_snapshot = {}
	run.resuming_snapshot = false
	run.take_combat_snapshot()  # (as if it had been held at the start of the fight)
	run.money += 5
	var money1: int = int(run.combat_snapshot.money)
	_check(run.lizards_foot() == foot, "found")
	_check(run.reset_visible() == false, "(A4: no Reset, Lizard's Foot still works)")
	main2._end_game(false)
	await create_timer(2.6).timeout
	_check(not run.relics.has(foot) and not run.combat_snapshot.relics.has(foot), "consumed (also gone from the snapshot)")
	_check(run.money == money1 and run.lizards_foot() == null, "state back to the start, no second life")
	_check(current_scene != main2, "the fight was reloaded")
	# a second loss ends the run for real
	var hist_before: int = load("res://scripts/run_history.gd").overall_stats().runs
	var main3 = current_scene
	await process_frame
	main3._end_game(false)
	await create_timer(0.5).timeout
	_check(load("res://scripts/run_history.gd").overall_stats().runs == hist_before + 1, "the second loss ends the run")

	print("Lizard's Foot and Reset are separate")
	var main5 = await _start_combat(0)
	run.add_relic(foot)
	run.combat_snapshot = {}
	run.take_combat_snapshot()
	run.lizard_restart()
	_check(not run.relics.has(foot) and run.reset_available(), "Lizard used: Reset still available")
	_check(run.reset_combat() and not run.relics.has(foot), "Reset after Lizard does not bring the relic back")

	print("reset_test: ", "FAILED (%d)" % _fails.size() if not _fails.is_empty() else "all ok")
	quit(1 if not _fails.is_empty() else 0)
