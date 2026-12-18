extends SceneTree
## No fight twice in a row: many simulated runs, each fight's line-up must differ from the one before.
## godot --headless -s tools/no_repeat_fight_test.gd (exit 1 on failure)

func _initialize() -> void:
	_go()


func _go() -> void:
	await process_frame
	await process_frame
	var run = root.get_node("RunManager")
	var fails := 0
	var fights := 0
	var retried := 0
	for r in 300:
		run.start_new_run(r % 4)
		seed(r * 7919 + 13)
		var prev := ""
		for act in 3:
			run.act = act
			for i in 14:
				var node := MapNode.new()
				node.id = i
				node.column = i % 6
				node.type = MapNode.Type.ELITE if i % 5 == 4 else MapNode.Type.COMBAT
				run.node = node
				run._rejected_encounters.clear()
				run._lineup_retries = 0
				run._build_lineup()
				var sig: String = run._lineup_signature()
				fights += 1
				retried += run._lineup_retries
				if prev != "" and sig == prev:
					fails += 1
					print("  [FAIL] run ", r, " act ", act + 1, " fight ", i, " repeats: ", run.encounter_name)
				prev = sig
				run.last_fight_signature = sig  # (what combat_won records)
				run.node = null
	# Plain Grunts equal a Grunt-only encounter's line-up (names do not matter).
	run.start_new_run(0)
	run.act = 0
	var n := MapNode.new()
	n.type = MapNode.Type.COMBAT
	run.node = n
	run.first_combat_played = false
	run._build_lineup()
	var grunts: String = run._lineup_signature()
	run.last_fight_signature = grunts
	run.regular_combats_played = 5
	run._build_lineup()
	if run._lineup_signature() == grunts:
		fails += 1
		print("  [FAIL] plain Grunts followed by identical Grunts")
	# The signature survives a save: it is in the save data.
	run.last_fight_signature = "abc"
	RunSave.save(run)
	run.last_fight_signature = ""
	RunSave.load_into(run)
	if run.last_fight_signature != "abc":
		fails += 1
		print("  [FAIL] signature not saved with the run")
	RunSave.delete()
	print("fights ", fights, ", re-rolls ", retried, ", failures ", fails)
	print("ALL OK" if fails == 0 else "FAILED")
	quit(0 if fails == 0 else 1)
