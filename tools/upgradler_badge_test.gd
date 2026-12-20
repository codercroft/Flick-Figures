extends SceneTree
## Upgradler counters (2026-12-21): which chips show, pop / flash stamps, drawn on the table figure and the roster badge.
## godot --headless --fixed-fps 60 -s tools/upgradler_badge_test.gd (own XDG_DATA_HOME)
var _fails: Array[String] = []
var run


func _initialize() -> void:
	_all()


func _check(ok: bool, what: String) -> void:
	print("  [%s] %s" % ["ok" if ok else "FAIL", what])
	if not ok:
		_fails.append(what)


func _all() -> void:
	run = root.get_node("RunManager")
	var Badge = load("res://scripts/upgradler_badge.gd")
	await process_frame
	run.start_new_run(0)
	var upg = load("res://resources/figures/upgradler.tres")
	run.replace_figure(1, upg)
	var kinds := func(): return Badge.for_slot(1).map(func(c): return c.kind)
	_check(kinds.call() == ["flicks"], "tier 0: only the flicks counter")
	run.deck_upgrade[1] = Vector2i(0, 2)
	_check(kinds.call() == ["flicks", "kills"], "Soul Harvest adds the own-kills counter")
	run.deck_upgrade[1] = Vector2i(0, 3)
	_check(kinds.call() == ["flicks", "kills", "squad"], "Collective Soul Harvest adds the squad counter")
	_check(Badge.for_slot(0).is_empty(), "a Grunt shows no counters")
	_check(Badge.for_slot(1)[0].max == 20 and Badge.for_slot(1)[1].max == 10 and Badge.for_slot(1)[2].max == 20, "20 / 10 / 20 needed")
	# ticks
	run.upgradler_flicks = 6
	run.note_squad_flick()
	_check(Badge.for_slot(1)[0].value == 7, "flicks 7/20")
	_check(run.counter_pop.has("flicks") and not run.counter_flash.has("flicks"), "a tick pops but does not flash")
	_check(Badge.animating(), "animating right after a tick")
	run.upgradler_flicks = 19
	run.note_squad_flick()
	_check(run.counter_flash.has("flicks") and run.upgradler_flicks == 0 and run.upgrade_grants == 1, "reaching 20 flashes, wraps to 0 and grants an upgrade")
	run.add_upgradler_kill(10)
	run.add_squad_kill(20)
	_check(run.counter_pop.has("kills") and run.counter_pop.has("squad") and Badge.for_slot(1)[1].value == 1, "kill counters pop too")
	run.upgradler_kills = 9
	run.add_upgradler_kill(10)
	_check(run.counter_flash.has("kills"), "kills flash on trigger")
	var t0 := Time.get_ticks_msec()
	while Badge.animating() and Time.get_ticks_msec() - t0 < 3000:
		await process_frame  # (real clock: the headless fixed-fps timers run on game time)
	_check(not Badge.animating(), "the animation ends within 3 real seconds")

	# drawn: roster badge and table figure redraw while animating (smoke: no errors)
	var strip = load("res://scripts/deck_strip.gd").new()
	strip.size = Vector2(900, 200)
	root.add_child(strip)
	await process_frame
	_check(strip._badges[1].counters_slot == 1 and strip._badges[0].counters_slot == -1, "roster: only the Upgradler badge carries counters")
	run.note_squad_flick()
	await process_frame
	await process_frame
	strip.queue_free()
	var Setup = load("res://scripts/sandbox_setup.gd")
	Setup.begin()
	Setup.lineup_kind = "none"
	Setup.arena = run.config.boss_arena
	Setup.ai_off = true
	Setup.entries.append({"data": upg, "team": 0, "pos": Vector2(540, 1000), "equipment": null, "finish": null, "upgrade": Vector2i(0, 3), "node": null})
	Setup.prepare()
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 20:
		await physics_frame
	run.note_squad_flick()
	for i in 10:
		await physics_frame
	_check(is_instance_valid(main._players[0]), "the table figure draws its counters without errors")
	print("upgradler_badge_test: ", "FAILED (%d)" % _fails.size() if not _fails.is_empty() else "all ok")
	quit(1 if not _fails.is_empty() else 0)
