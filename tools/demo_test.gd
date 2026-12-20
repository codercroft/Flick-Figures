extends SceneTree
## Figure demos: every draftable figure's demo runs its full loop without script errors, restarts, and pauses when hidden:
## godot --headless -s tools/demo_test.gd --fixed-fps 60 2>&1 | grep -E "SCRIPT|FAIL|passed" (exit 1 on failure).
## Pass a figure file name (e.g. `-- bombo`) to run one demo and print what happened.

var _fails: Array[String] = []


func _initialize() -> void:
	_all()


func _check(ok: bool, what: String) -> void:
	print("  [%s] %s" % ["ok" if ok else "FAIL", what])
	if not ok:
		_fails.append(what)


func _all() -> void:
	await create_timer(0.5).timeout
	var run = root.get_node("RunManager")
	run.start_new_run(0)
	var only := ""
	for arg in OS.get_cmdline_user_args():
		only = arg
	var fallbacks: Array[String] = []
	var customs := 0
	for figure in run.config.registry.draftable + run.config.registry.secret:
		var file: String = figure.resource_path.get_file().get_basename()
		if only != "" and file != only:
			continue
		var Library = load("res://scripts/demo/demo_library.gd")
		var custom: bool = Library.has_custom(figure)
		if custom:
			customs += 1
		else:
			fallbacks.append(figure.display_name)
		var view = load("res://scripts/demo/demo_view.gd").new()
		root.add_child(view)
		await process_frame
		view.show_figure(figure)
		var script = Library.script_for(figure)
		_check(script.placements.size() >= 2 and not script.actions.is_empty(), "%s: %s demo (%d figures, %d actions)" % [figure.display_name, "its own" if custom else "fallback", script.placements.size(), script.actions.size()])
		var stage = view._stage
		var frames := int(script.loop_seconds * 60.0) - 6
		for i in frames:
			await physics_frame
		var alive := 0
		var moved := 0
		for f in stage.figures:
			if is_instance_valid(f) and not f.knocked_off:
				alive += 1
		for i in stage.figures.size():
			var f = stage.figures[i]
			if not is_instance_valid(f) or f.knocked_off or f.global_position.distance_to(script.placements[i].position) > 20.0:
				moved += 1
		if true:
			print("  %s alive %d of %d, changed %d, caption: %s" % [figure.display_name, alive, stage.figures.size(), moved, script.caption])
		_check(moved > 0, "%s: something happened" % figure.display_name)
		# the loop restarts after the fade
		for i in 90:
			await physics_frame
		_check(view._stage != null and view._stage != stage, "%s: it restarted with a fresh stage" % figure.display_name)
		view.hide()
		await process_frame
		_check(view._stage == null, "%s: hiding the view stops the demo" % figure.display_name)
		view.queue_free()
		await process_frame
	print("Fallback demos: %s" % [fallbacks])
	if only == "":
		var bombo = load("res://resources/figures/bombo.tres")
		var page = load("res://scripts/figure_page.gd").new()
		root.add_child(page)
		page.show_figure(bombo)
		await process_frame
		var found = null
		for child in page.get_children():
			if child.get_script() == load("res://scripts/demo/demo_view.gd"):
				found = child
		_check(found != null and found._stage != null, "the Compendium page plays the demo")
		found.show_figure(bombo, Vector2i(0, 3))
		await process_frame
		_check(found._stage != null and found._stage.figures[0].upgrades.size() == 3, "the preview button shows path A tier 3 (%d upgrades)" % found._stage.figures[0].upgrades.size())
		page.queue_free()
		await process_frame
		var inventory = load("res://scripts/inventory_screen.gd").new()
		root.add_child(inventory)
		await process_frame
		inventory.open()
		inventory._on_slot_pressed(0)
		await process_frame
		_check(inventory._demo._stage != null, "the Inventory plays the demo of the selected figure")
		inventory.hide()
		await process_frame
		_check(inventory._demo._stage == null, "closing the Inventory stops it")
		inventory.show()
		var fake := Node.new()
		root.add_child(fake)
		run.combat = fake  # (pretend a fight is on)
		inventory._demo.show_figure(bombo)
		await process_frame
		_check(inventory._demo._stage == null, "no demo during a fight")
		run.combat = null
		fake.queue_free()
		inventory.queue_free()
		await process_frame
	print("\nFAILED: %s" % [_fails] if not _fails.is_empty() else "\nAll demo checks passed")
	quit(1 if not _fails.is_empty() else 0)
