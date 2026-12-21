extends SceneTree
## Boss Info: every boss has win / rules / tip text with the real numbers, upgrades only with a config, the view builds,
## the Compendium has a Bosses tab. Run: XDG_DATA_HOME=/tmp/boss_info_test godot --headless -s tools/boss_info_test.gd
func _initialize() -> void:
	_run()

func _run() -> void:
	await create_timer(0.3).timeout
	var run = root.get_node("RunManager")
	var info = load("res://scripts/boss_info.gd")
	var fails := 0
	var bosses: Array = run.config.registry.bosses
	if bosses.size() != 9: print("FAIL 9 bosses, got ", bosses.size()); fails += 1
	for boss in bosses:
		var plain: Dictionary = info.lines(boss, null)
		var full: Dictionary = info.lines(boss, run.config.ascension)
		if plain.win == "" or plain.tip == "" or plain.rules.size() < 1 or plain.rules.size() > 4:
			print("FAIL text ", boss.display_name); fails += 1
		if not plain.upgrades.is_empty() or full.upgrades.is_empty():
			print("FAIL upgrades ", boss.display_name); fails += 1
	var wall: Dictionary = info.lines(bosses.filter(func(b): return b.display_name == "The Wall")[0], null)
	if not wall.win.contains("5"): print("FAIL wall count ", wall.win); fails += 1
	var fat: Dictionary = info.lines(bosses.filter(func(b): return b.display_name == "Fat Man")[0], run.config.ascension)
	if not fat.win.contains("7") or not fat.upgrades[0].contains("10"): print("FAIL fat ", fat); fails += 1
	var jim: Dictionary = info.lines(bosses.filter(func(b): return b.display_name == "Slippery Jim")[0], run.config.ascension)
	if not jim.rules[0].contains("5") or not jim.upgrades[0].contains("7"): print("FAIL jim ", jim); fails += 1
	var view = load("res://scripts/boss_info_view.gd").make(bosses[0], "always")
	root.add_child(view)
	await process_frame
	if view.get_child_count() < 5: print("FAIL view children ", view.get_child_count()); fails += 1
	var comp = load("res://scenes/compendium.tscn").instantiate()
	root.add_child(comp)
	await process_frame
	comp._set_tab("bosses")
	await process_frame
	comp._show_boss_page(bosses[0])
	await process_frame
	print("boss_info_test: ", "OK" if fails == 0 else "%d FAILS" % fails)
	quit(1 if fails > 0 else 0)
