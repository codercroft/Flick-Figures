extends SceneTree
## Run History "Test team in sandbox": the final team lands in the sandbox. Run with XDG_DATA_HOME set to a temp folder.
func _init() -> void:
	await process_frame
	var rm = root.get_node("RunManager")
	var scr := load("res://scripts/run_history_screen.gd")
	var screen = scr.new()
	root.add_child(screen)
	var config = rm.config
	var fig: FigureData = config.starting_figure
	var finish: FinishData = config.finish_pool[0]
	var entry := {"ascension": 2, "act": 2, "relics": [], "deck": [
		{"figure": fig.resource_path, "name": "x", "finish": finish.display_name, "upgrade": "", "equipment": ""},
		{"figure": fig.resource_path, "name": "x", "finish": "", "upgrade": "", "equipment": "", "upgrade_state": [0, 2]}]}
	screen._test_team(entry)
	var ok: bool = SandboxSetup.entries.size() == 2 and SandboxSetup.entries[0].finish == finish and SandboxSetup.entries[1].upgrade == Vector2i(0, 2) and SandboxSetup.active
	print("RESULT ", "ok" if ok else "FAIL", " entries=", SandboxSetup.entries.size())
	quit(0 if ok else 1)
