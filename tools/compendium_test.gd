extends SceneTree
## Compendium tabs + figure page stats. godot --headless -s tools/compendium_test.gd
func _initialize() -> void:
	_all()


func _all() -> void:
	await create_timer(0.5).timeout
	var run = root.get_node("RunManager")
	var fails := 0
	var cfg = run.config
	var RH = load("res://scripts/run_history.gd")
	var scene = load("res://scenes/compendium.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	for tab in ["figures", "relics", "equipment", "powers", "finishes"]:
		scene._set_tab(tab)
		await process_frame
		print("  tab %s: %d content children" % [tab, scene.content.get_child_count()])
		if scene.content.get_child_count() < 3:
			fails += 1
	var relic = cfg.relic_pool[0]
	var before: bool = RH.is_item_seen(relic)
	RH.mark_item_seen(relic)
	print("  seen after mark: ", RH.is_item_seen(relic), " (was ", before, ")")
	var ph = load("res://resources/figures/powerhouse.tres")
	var lines = load("res://scripts/figure_page.gd").knockback_lines(ph)
	print("  powerhouse: ", lines)
	if lines.is_empty():
		fails += 1
	var page = load("res://scripts/figure_page.gd").new()
	root.add_child(page)
	page.show_figure(load("res://resources/figures/duwall.tres"))
	await process_frame
	print("RESULT: ", "PASS" if fails == 0 else "FAIL")
	quit(0 if fails == 0 else 1)
