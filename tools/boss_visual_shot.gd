extends SceneTree
## Screenshots Trangle and Skull-o-tron with the debug collision shapes on, at rest and while spinning (needs a display: xvfb-run).
##   xvfb-run -a godot --fixed-fps 60 -s tools/boss_visual_shot.gd -- /tmp/shots
var out_dir := "/tmp/shots"


func _initialize() -> void:
	_all()


func _all() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	debug_collisions_hint = args.size() < 2 or args[1] != "plain"
	await create_timer(0.5).timeout
	var run = root.get_node("RunManager")
	run.start_new_run(0)
	var Setup = load("res://scripts/sandbox_setup.gd")
	Setup.begin()
	Setup.lineup_kind = "none"
	Setup.arena = run.config.boss_arena
	Setup.ai_off = true
	for pair in [["trangle", Vector2(330, 800)], ["skull_o_tron", Vector2(760, 800)]]:
		Setup.entries.append({"data": load("res://resources/figures/%s.tres" % pair[0]), "team": 1, "pos": pair[1], "equipment": null, "finish": null, "upgrade": Vector2i(-1, 0), "node": null})
	Setup.prepare()
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 30:
		await process_frame
	root.get_viewport().size = Vector2i(1080, 1920)
	await create_timer(1.0).timeout
	_shot("rest")
	for e in main._enemies:
		e.rotation = 0.6
	await create_timer(0.3).timeout
	_shot("rotated")
	for e in main._enemies:
		e.angular_velocity = 6.0
		e.angular_damp = 0.0
	for k in 3:
		await create_timer(0.17).timeout
		_shot("spin%d" % k)
	quit(0)


func _shot(name: String) -> void:
	var img := root.get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [out_dir, name])
	print("saved ", name, " ", img.get_size())
