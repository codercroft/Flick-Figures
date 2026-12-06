extends SceneTree
## Sandbox screenshots (developer tool): xvfb-run -a godot --rendering-driver opengl3 --resolution 540x1200 -s tools/shot_tool.gd -- out.png [Arena|Add|Figure|Fights|Items|Play]
func _initialize() -> void:
	_run()

func _run() -> void:
	await create_timer(0.6).timeout
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/shots/x.png"
	var drawer: String = args[1] if args.size() > 1 else ""
	var run = root.get_node("RunManager")
	var Setup = load("res://scripts/sandbox_setup.gd")
	Setup.begin()
	Setup.lineup_kind = "none"
	var grunt = load("res://resources/figures/grunt.tres")
	var bumper = load("res://resources/figures/bumper.tres")
	var duwall = load("res://resources/figures/duwall.tres")
	for e in [[grunt, 0, Vector2(330, 1500)], [bumper, 0, Vector2(540, 1500)], [duwall, 0, Vector2(750, 1500)], [grunt, 1, Vector2(330, 500)], [bumper, 1, Vector2(540, 420)], [duwall, 1, Vector2(750, 500)]]:
		Setup.entries.append({"data": e[0], "team": e[1], "pos": e[2], "equipment": null, "finish": null, "upgrade": Vector2i(-1, 0), "node": null})
	Setup.prepare()
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 20:
		await process_frame
	if drawer != "" and main.sandbox != null:
		if drawer == "Figure":
			Setup.mode = Setup.Mode.EDIT
			main.sandbox._select(main._enemies[0])
		main.sandbox.open_drawer(drawer)
	for i in 20:
		await process_frame
	var img := root.get_texture().get_image()
	img.save_png(out)
	print("saved ", out, " ", img.get_size())
	quit()
