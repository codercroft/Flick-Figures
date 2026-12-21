extends SceneTree
## Boss demos: every boss has a demo script (resources/demos/boss_<name>.tres) that loads and runs a full loop without script
## errors, something visibly happens in it, it restarts, pauses when hidden, and the real boss rules fire (creep, splits, glass...):
## godot --headless -s tools/boss_demo_test.gd --fixed-fps 60 2>&1 | grep -E "SCRIPT|FAIL|passed"
## Pass a boss file name (e.g. `-- boss_slime`) to run one demo and print its positions every half second.

var _fails: Array[String] = []
var _peak := 0  # most bodies the stage had at once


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
	var Library = load("res://scripts/demo/demo_library.gd")
	var bosses: Array = run.config.registry.bosses
	_check(bosses.size() == 9, "nine bosses in the registry (%d)" % bosses.size())
	for boss in bosses:
		var file: String = boss.resource_path.get_file().get_basename()
		if only != "" and file != only:
			continue
		var script = Library.script_for_boss(boss)
		_check(script != null, "%s: has a demo script" % boss.display_name)
		if script == null:
			continue
		_check(script.caption != "" and script.loop_seconds >= 6.0 and script.loop_seconds <= 10.0, "%s: caption and loop time (%.1f s)" % [boss.display_name, script.loop_seconds])
		var view = load("res://scripts/demo/demo_view.gd").new()
		root.add_child(view)
		await process_frame
		view.show_boss(boss)
		var stage = view._stage
		_check(stage != null, "%s: the demo started" % boss.display_name)
		if stage == null:
			continue
		var frames := int(script.loop_seconds * 60.0) - 6
		_peak = 0
		for i in frames:
			await physics_frame
			OS.delay_msec(16)  # (real time: Slime's birth grace uses the wall clock)
			if is_instance_valid(stage):
				_peak = maxi(_peak, stage._root.get_child_count())
			if only != "" and i % (int(OS.get_environment("BD_STEP")) if OS.get_environment("BD_STEP") != "" else 30) == 0:
				var line := ""
				for j in stage.figures.size():
					var f = stage.figures[j]
					line += " %d:%s" % [j, "gone" if (not is_instance_valid(f) or f.knocked_off) else "(%d,%d)" % [f.global_position.x, f.global_position.y]]
				print("  t=%.1f%s extra=%d" % [i / 60.0, line, stage._root.get_child_count() - stage.figures.size()])
			for f in stage._root.get_children():
				if f.has_method("is_resting") and f.get("shrunk") != null:
					pass
		var alive := 0
		var changed := 0
		for i in stage.figures.size():
			var f = stage.figures[i]
			if is_instance_valid(f) and not f.knocked_off:
				alive += 1
			var start: Vector2 = script.placements[i].position if i < script.placements.size() else Vector2.INF
			if not is_instance_valid(f) or f.knocked_off or (start != Vector2.INF and f.global_position.distance_to(start) > 20.0):
				changed += 1
		print("  %s: alive %d of %d, changed %d, extra bodies %d" % [boss.display_name, alive, stage.figures.size(), changed, stage._root.get_child_count() - stage.figures.size()])
		_check(changed > 0, "%s: something happened" % boss.display_name)
		_rules(file, stage, script)
		for i in 90:
			await physics_frame
		_check(view._stage != null and view._stage != stage, "%s: it restarted with a fresh stage" % boss.display_name)
		view.hide()
		await process_frame
		_check(view._stage == null, "%s: hiding the view stops the demo" % boss.display_name)
		view.queue_free()
		await process_frame
	if only == "":
		# The Boss Info card carries a demo, and none during a real fight (the boss art stays).
		var card = load("res://scripts/boss_info_view.gd").make(bosses[0], "always")
		root.add_child(card)
		await process_frame
		var has_demo := false
		for child in card.get_children():
			if child.has_method("show_boss"):
				has_demo = true
		_check(has_demo, "Boss Info card shows a demo")
		card.queue_free()
		var fake := Node.new()
		run.combat = fake
		var card2 = load("res://scripts/boss_info_view.gd").make(bosses[0], "always")
		run.combat = null
		var fight_demo := false
		for child in card2.get_children():
			if child.has_method("show_boss"):
				fight_demo = true
		_check(not fight_demo, "no demo during a real fight")
		card2.free()
		_check(Library.script_for_boss(run.config.registry.bosses[0]) != null, "library lookup works")
	print("")
	if _fails.is_empty():
		print("boss_demo_test passed")
		quit(0)
	else:
		print("FAILED: %d" % _fails.size())
		quit(1)


## The real boss rules fired in the loop that just ran.
func _rules(file: String, stage, script) -> void:
	var f = stage.figures
	var gone := func(i: int) -> bool: return not is_instance_valid(f[i]) or f[i].knocked_off
	match file:
		"boss_the_wall":
			_check(gone.call(3), "The Wall: an end piece was knocked off")
			_check(is_instance_valid(f[2]) and f[2].global_position.y > 160.0, "The Wall: the pieces crept toward the deck")
		"boss_sniper_squad":
			var off := 0
			for i in 5:
				if gone.call(i):
					off += 1
			_check(off >= 1, "Sniper Squad: a sniper fell (%d)" % off)
		"boss_slippery_jim":
			_check(gone.call(0), "Slippery Jim: knocked off once bare")
		"boss_trangle":
			_check(gone.call(0), "Trangle: pushed off the table")
		"boss_slime":
			_check(_peak > stage.figures.size(), "Slime: it split into pieces")
		"boss_expandler":
			_check(stage.enemy_turns_done >= 1, "Expandler: the aura grew")
			_check(gone.call(0), "Expandler: pushed off through the glass gap")
		"boss_skull_o_tron":
			_check(_peak > stage.figures.size(), "Skull-o-tron: an arm broke off as a Skull Ball")
		"boss_mad_creator":
			_check(gone.call(0), "Mad Creator: the Creator is off the table")
		"boss_fat_man":
			_check(stage.fat_man != null and stage.fat_man.stomach.hits >= 2, "Fat Man: the stomach took hits (%d)" % (stage.fat_man.stomach.hits if stage.fat_man != null else -1))
