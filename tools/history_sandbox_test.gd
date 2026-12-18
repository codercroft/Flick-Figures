extends SceneTree
## Run History "Test team in sandbox": every recorded field round-trips into the sandbox, and old entries are flagged partial.
## Run with XDG_DATA_HOME set to a temp folder: godot --headless --fixed-fps 60 -s tools/history_sandbox_test.gd
var _fails := 0


func _check(ok: bool, what: String) -> void:
	print("  [%s] %s" % ["ok" if ok else "FAIL", what])
	if not ok:
		_fails += 1


func _init() -> void:
	_go()


func _go() -> void:
	await process_frame
	await process_frame
	var rm = root.get_node("RunManager")
	var config = rm.config
	var scr := load("res://scripts/run_history_screen.gd")
	var screen = scr.new()
	root.add_child(screen)

	# Build a rich final state in a real run, record it, read it back from the history file.
	rm.start_new_run(3)
	rm.act = 1
	var scaler: FigureData = load("res://resources/figures/scaler.tres")
	var finish: FinishData = config.finish_pool[0]
	var item1: EquipmentData = config.equipment_pool[0]
	var item2: EquipmentData = config.equipment_pool[1]
	rm.replace_figure(1, scaler)
	rm._sync_flags()
	rm.deck_finish[0] = finish
	rm.deck_equipment[0] = item1
	rm.deck_equipment2[0] = item2
	rm.deck_locked[0] = true
	rm.deck_hardened[0] = 0.06
	rm.deck_upgrade[1] = Vector2i(1, 2)
	rm.deck_scaler[1] = {"kills": 7, "power": 1.4071, "mass": 0.1, "knock": 0.05}
	rm.deck_upgrade[2] = Vector2i(0, 3)
	rm.team_power_bonus = 0.04
	rm.team_knock_bonus = 0.06
	var relic: RelicData = config.relic_pool[0]
	var relic2: RelicData = config.relic_pool[1]
	rm.relics.assign([relic, relic2])
	var power_a: PowerData = config.power_pool[0]
	var power_b: PowerData = config.power_pool[1]
	rm.powers.clear()
	for p in [power_a, null, power_b]:
		rm.powers.append(p)
	rm.node = null
	RunHistory.record_run(rm, true)
	var entry: Dictionary = RunHistory.runs()[0]
	_check(RunHistory.copy_quality(entry) == "exact" and int(entry.number) >= 1, "a fresh record is an exact copy and has a run number (#%d)" % int(entry.number))

	var deck_size: int = rm.deck.size()
	var deck0: FigureData = rm.deck[0]
	var power_slots: int = rm.powers.size()
	screen._test_team(entry)
	var e: Array = SandboxSetup.entries
	_check(SandboxSetup.active and e.size() == deck_size, "every figure is in the sandbox (%d)" % e.size())
	_check(e[0].data == deck0 and e[0].finish == finish and e[0].equipment == item1 and e[0].equipment2 == item2, "figure 1: figure, finish, both items")
	_check(e[0].locked == true and absf(float(e[0].hardened) - 0.06) < 0.0001, "figure 1: permanent attachment and Battle Hardened")
	_check(e[1].data == scaler and e[1].upgrade == Vector2i(1, 2), "figure 2: Scaler with upgrade path 1 tier 2")
	_check(int(e[1].growth.kills) == 7 and absf(float(e[1].growth.power) - 1.4071) < 0.0001 and absf(float(e[1].growth.mass) - 0.1) < 0.0001 and absf(float(e[1].growth.knock) - 0.05) < 0.0001, "figure 2: Scaler growth")
	_check(e[2].upgrade == Vector2i(0, 3), "figure 3: upgrade path 0 tier 3")
	_check(SandboxSetup.ascension == 3 and SandboxSetup.act == 1, "Ascension level 3 and act 2")
	_check(SandboxSetup.player_relics.has(relic) and SandboxSetup.player_relics.has(relic2) and SandboxSetup.player_relics.size() == 2, "both relics")
	_check(SandboxSetup.player_powers.size() == 3 and SandboxSetup.player_powers.has(power_a) and SandboxSetup.player_powers.has(power_b), "both powers")
	_check(absf(rm.team_power_bonus - 0.04) < 0.0001 and absf(rm.team_knock_bonus - 0.06) < 0.0001, "the Scaler team bonus")
	_check(SandboxSetup.team_info.quality == "exact" and str(SandboxSetup.team_info.title).contains("EXACT COPY") and str(SandboxSetup.team_info.title).contains("#%d" % int(entry.number)), "banner: " + str(SandboxSetup.team_info.title))
	_check(str(SandboxSetup.team_info.detail).begins_with("Won, Act 2"), "banner detail: " + str(SandboxSetup.team_info.detail))
	# The banner node builds with the icons.
	var banner := TeamBanner.make(SandboxSetup.team_info, SandboxSetup.player_relics, rm.powers)
	root.add_child(banner)
	await process_frame
	_check(banner.find_children("*", "ItemIcon", true, false).size() == 2 + power_slots, "banner icons: relics + power slots")
	banner.queue_free()

	# The sandbox figures really carry it all (a combat is built from the setup).
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await process_frame
	await process_frame
	await physics_frame
	var fig = main._players[0]
	_check(fig.finish == finish and fig.equipment != null and fig.equipment_locked and absf(fig.battle_bonus - 0.06) < 0.0001, "figure 1 in the combat: finish, merged items, lock, Battle Hardened")
	var sc = main._players[1]
	_check(sc.upgrade_state == Vector2i(1, 2) and int(sc.growth.kills) == 7, "Scaler in the combat: upgrade and growth")
	_check(rm.powers[0] == power_a and rm.powers[1] == null and rm.powers[2] == power_b, "power slots keep their places")
	main.queue_free()
	await process_frame

	# Older entries are flagged.
	var old_mid := entry.duplicate(true)
	old_mid.erase("exact")
	_check(RunHistory.copy_quality(old_mid) == "no_powers", "an entry saved before powers were recorded is partial (no_powers)")
	var old := {"ascension": 1, "act": 1, "acts": 3, "won": false, "number": 4, "relics": [], "deck": [
		{"figure": config.starting_figure.resource_path, "name": "x", "finish": "", "upgrade": "", "equipment": ""}]}
	_check(RunHistory.copy_quality(old) == "names", "a names-only entry is partial (names)")
	screen._test_team(old)
	_check(SandboxSetup.team_info.quality == "names" and str(SandboxSetup.team_info.title).contains("PARTIAL COPY - this run was saved before upgrades were recorded"), "banner: " + str(SandboxSetup.team_info.title))
	_check(SandboxSetup.entries.size() == 1, "the partial copy still loads what it has")
	print("ALL OK" if _fails == 0 else "FAILED %d" % _fails)
	quit(0 if _fails == 0 else 1)
