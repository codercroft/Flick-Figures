extends SceneTree
## Run analytics: consent gating, summary contents, the disk queue (200 cap, oldest dropped), no sending without an endpoint.
## Run: XDG_DATA_HOME=/tmp/analytics_test godot --headless --fixed-fps 60 -s tools/analytics_test.gd
func _initialize() -> void:
	_run()

func _check(ok: bool, what: String) -> int:
	if not ok:
		print("FAIL ", what)
	return 0 if ok else 1

func _run() -> void:
	await create_timer(0.3).timeout
	var fails := 0
	var a = root.get_node("Analytics")
	var run = root.get_node("RunManager")
	a.launch_delay = 0.0
	a.endpoint_override = ""
	a.clear_queue()
	fails += _check(a.consent and not a.asked, "sharing is on by default, notice not yet shown")
	# consent off: nothing is logged or queued
	a.set_consent(false)
	run.start_new_run(3)
	a.enqueue({"x": 1})
	fails += _check(a.queue_size() == 0, "no queue without consent")
	# consent on, endpoint empty: queued, not sent
	a.set_consent(true)
	run.start_new_run(3)
	var grunt = load("res://resources/figures/grunt.tres")
	var bumper = load("res://resources/figures/bumper.tres")
	run.replace_figure(1, bumper)
	run.take_upgrade(1, 0)
	run.add_relic(run.config.relic_pool[0])
	run.money = 17
	a.offered("figure", ["bumper", "duwall", "rally"])
	a.shop_offers(["Relic: X", "Power: Y"])
	a.shop_bought("Relic: X", 10)
	a.event_started("the_trader")
	a.event_option("Low trade\nGive a power")
	a.event_result("Traded.")
	a.shrine("power", "freeze_ray")
	a.power_used("freeze_ray")
	a.flag("lizards_foot")
	run.reset_used = true
	run.enter_node(run.map.nodes[0].id)
	var fake_main := Node.new()
	fake_main.set_script(load("res://tools/analytics_fake_main.gd"))
	a.fight_ended(fake_main, false)
	var s: Dictionary = a.build_summary(run, "loss")
	for key in ["v", "run_id", "player", "game_version", "platform", "ts", "ascension", "result", "act", "row", "ended_by", "team", "relics",
			"powers_held", "powers_used", "money", "deck_slots", "fights", "choices", "settings"]:
		fails += _check(s.has(key), "summary key " + key)
	fails += _check(s.ascension == 3 and s.result == "loss" and s.money == 17, "basic values")
	fails += _check(s.team.size() == run.deck.size() and s.deck_slots == run.deck.size(), "team size")
	fails += _check(s.team[1].figure == "bumper" and s.team[1].rarity == "Rare", "figure + rarity")
	fails += _check(s.team[1].upgrade.tiers == 1 and s.team[1].upgrade.path == 0, "upgrade path and tiers")
	for key in ["equipment", "equipment2", "finish", "wild_card", "growth"]:
		fails += _check(s.team[0].has(key), "team field " + key)
	fails += _check(s.relics.size() == 1, "relics")
	fails += _check(s.fights.size() == 1 and s.fights[0].won == false and s.fights[0].turns == 4 and s.fights[0].figures_lost == 2, "fight record")
	fails += _check(s.ended_by.encounter == s.fights[0].encounter, "ended_by")
	fails += _check(s.settings.reset_used and s.settings.lizards_foot_triggered, "settings flags")
	fails += _check(s.choices.offered.size() >= 1 and s.choices.picked.size() >= 2, "offered / picked logged")
	fails += _check(s.choices.shop[0].bought[0].price == 10 and s.choices.events[0].options[0] == "Low trade" and s.choices.shrine.size() == 1, "shop / event / shrine")
	fails += _check(s.powers_used == ["freeze_ray"], "powers used")
	fails += _check(s.player != "" and not JSON.stringify(s).contains("@"), "anonymous id")
	fails += _check(JSON.parse_string(JSON.stringify(s)) is Dictionary, "valid JSON")
	# queue + cap
	a.max_queue = 200
	a.clear_queue()
	for i in 205:
		a.enqueue({"n": i})
	fails += _check(a.queue_size() == 200, "queue capped at 200: %d" % a.queue_size())
	var first: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("%s/%s" % [a.QUEUE_DIR, a.queue_files()[0]]))
	fails += _check(int(first.n) == 5, "oldest dropped (first is %s)" % str(first.n))
	# abandon: starting a new run sends the old one's last snapshot as "abandoned"
	a.clear_queue()
	a.snapshot(run)
	run.start_new_run(0)
	fails += _check(a.queue_size() == 1, "abandoned run queued")
	var ab: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("%s/%s" % [a.QUEUE_DIR, a.queue_files()[0]]))
	fails += _check(ab.result == "abandoned", "abandoned result")
	# end of run: win queues a summary
	a.clear_queue()
	run.end_run(true)
	fails += _check(a.queue_size() == 1, "run end queued")
	# turning consent off clears the queue
	a.set_consent(false)
	fails += _check(a.queue_size() == 0, "queue cleared when consent off")
	print("analytics_test: ", "OK" if fails == 0 else "%d FAILS" % fails)
	quit(1 if fails > 0 else 0)
