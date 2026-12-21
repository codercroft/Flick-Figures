extends SceneTree
## Screenshots of the art screens (developer tool). Use a temp user dir so no real save is touched:
## XDG_DATA_HOME=/tmp/art_shot xvfb-run -a godot --rendering-driver opengl3 --resolution 1080x2400 -s tools/art_shot.gd -- out.png [menu|combat]
func _initialize() -> void:
	_run()

func _run() -> void:
	await create_timer(0.6).timeout
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/art_shot.png"
	var what: String = args[1] if args.size() > 1 else "menu"
	if OS.get_environment("TEXT") != "":  # TEXT=3: the Largest text size
		root.get_node("UiTheme").set_text_scale(int(OS.get_environment("TEXT")))
	if OS.get_environment("DAY") == "1":
		root.get_node("UiTheme").set_night(false)
	var run = root.get_node("RunManager")
	if what == "inventory":
		run.start_new_run(0)
		for i in 2:
			run.replace_figure(i + 1, load("res://resources/figures/bumper.tres") if i == 0 else load("res://resources/figures/duwall.tres"))
		var scene = load("res://scenes/map.tscn").instantiate()
		root.add_child(scene)
		current_scene = scene
		await create_timer(0.5).timeout
		root.get_node("RunInfo").open_inventory()
	elif what == "reward":
		run.start_new_run(0)
		run.enter_node(run.map.nodes[0].id)
		run.combat_won()
		var scene = load("res://scenes/reward.tscn").instantiate()
		root.add_child(scene)
		current_scene = scene
	elif what == "reward_long":
		run.start_new_run(0)
		run.enter_node(run.map.nodes[0].id)
		run.combat_won()
		var scene = load("res://scenes/reward.tscn").instantiate()
		root.add_child(scene)
		current_scene = scene
		await create_timer(0.3).timeout
		var offers: Array[FigureData] = []
		for f in ["shieldon_ooper", "sneaky_bomber", "bloodluster", "wikka_wat"]:
			offers.append(load("res://resources/figures/%s.tres" % f))
		scene._offers = offers
		scene._show_offers()
		await create_timer(0.4).timeout
	elif what == "boss":
		run.start_new_run(0)
		run.enter_node(run.map.boss_id)
		var main = load("res://scenes/main.tscn").instantiate()
		root.add_child(main)
		current_scene = main
		await create_timer(0.9).timeout
	elif what == "tutorial":
		root.get_node("Analytics").mark_noticed()
		load("res://scripts/tutorial.gd").start(self)
		await create_timer(1.6).timeout
	elif what == "tutorialoffer":
		root.get_node("Analytics").mark_noticed()
		var menu = load("res://scenes/main_menu.tscn").instantiate()
		root.add_child(menu)
		current_scene = menu
		await create_timer(0.6).timeout
	elif what == "bossinfo" or what == "mapboss":
		run.start_new_run(11)
		var scene = load("res://scenes/map.tscn").instantiate()
		root.add_child(scene)
		current_scene = scene
		await create_timer(0.5).timeout
		scene.scroll.scroll_vertical = 0
		await create_timer(0.2).timeout
		if what == "bossinfo":
			root.get_node("RunInfo").open_boss_info()
			await create_timer(0.3).timeout
	elif what == "map" or what == "shop" or what == "trader" or what == "compendium" or what == "history" or what == "equip_offer":
		run.start_new_run(5)
		for i in 2:
			run.replace_figure(i + 1, load("res://resources/figures/bumper.tres") if i == 0 else load("res://resources/figures/duwall.tres"))
		run.money = 24
		for r in run.config.relic_pool.slice(0, 5):
			run.add_relic(r)
		var path: String = {"map": "res://scenes/map.tscn", "shop": "res://scenes/shop.tscn", "trader": "res://scenes/events/trader.tscn",
				"compendium": "res://scenes/compendium.tscn", "history": "res://scenes/run_history.tscn", "equip_offer": "res://scenes/map.tscn"}[what]
		if what == "shop":
			run.map.nodes[0].type = MapNode.Type.SHOP
			run.enter_node(run.map.nodes[0].id)
		var scene = load(path).instantiate()
		root.add_child(scene)
		current_scene = scene
		await create_timer(0.5).timeout
	elif what == "ascension" or what == "settings":
		var menu = load("res://scenes/main_menu.tscn").instantiate()
		root.add_child(menu)
		current_scene = menu
		await create_timer(0.3).timeout
		if what == "ascension":
			menu._show_ascension_select(3)
		else:
			menu._show_settings()
	elif what == "menu":
		var menu = load("res://scenes/main_menu.tscn").instantiate()
		root.add_child(menu)
		current_scene = menu
	else:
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
	for i in 30:
		await process_frame
	if what == "banner":
		current_scene.ui.show_banner(["The Wall", "Open Field (Easy)"] as Array[String], Color(1.0, 0.82, 0.25))
		await create_timer(0.7).timeout
	var img := root.get_texture().get_image()
	img.save_png(out)
	print("saved ", out, " ", img.get_size())
	quit()
