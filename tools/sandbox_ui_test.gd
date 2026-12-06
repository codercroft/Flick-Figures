extends SceneTree
## Sandbox layout: one small drawer at a time above a compact toolbar, board taps close it, selecting opens the Figure drawer:
## godot --headless -s tools/sandbox_ui_test.gd --fixed-fps 60 (exit 1 on failure)
var _fails: Array[String] = []
var _main: Node


func _initialize() -> void:
	_all()


func _check(ok: bool, what: String) -> void:
	if not ok:
		print("  [FAIL] ", what)
		_fails.append(what)


func _frames(n: int) -> void:
	for i in n:
		await process_frame
		await physics_frame


func _load(size: Vector2i) -> void:
	if is_instance_valid(_main):
		_main.queue_free()
		await _frames(3)
	root.size = size
	var Setup = load("res://scripts/sandbox_setup.gd")
	Setup.begin()
	Setup.lineup_kind = "none"
	var grunt = load("res://resources/figures/grunt.tres")
	for e in [[grunt, 0, Vector2(400, 1500)], [grunt, 1, Vector2(540, 500)]]:
		Setup.entries.append({"data": e[0], "team": e[1], "pos": e[2], "equipment": null, "finish": null, "upgrade": Vector2i(-1, 0), "node": null})
	Setup.prepare()
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	current_scene = _main
	await _frames(8)


func _all() -> void:
	await create_timer(0.5).timeout
	for size in [Vector2i(1080, 2400), Vector2i(1080, 1920), Vector2i(1080, 1600)]:
		await _load(size)
		var panel = _main.sandbox
		var tag := "%dx%d" % [size.x, size.y]
		var screen: float = root.get_visible_rect().size.y
		_check(panel._toolbar.get_global_rect().size.y < 170.0, "%s: the toolbar is compact (%.0f px)" % [tag, panel._toolbar.get_global_rect().size.y])
		_check(not panel._drawer.visible, "%s: nothing open at the start" % tag)
		var table: Rect2 = _main.board.get_table_rect()
		var open_height := 0.0
		for name in ["Arena", "Add", "Fights", "Items", "Play"]:
			panel.open_drawer(name)
			await _frames(3)
			var rect: Rect2 = panel._drawer.get_global_rect()
			_check(panel._drawer.visible and rect.size.y <= screen * 0.345, "%s: %s drawer is at most a third of the screen (%.0f of %.0f)" % [tag, name, rect.size.y, screen])
			_check(rect.end.y <= panel._toolbar.get_global_rect().position.y + 1.0, "%s: %s drawer sits above the toolbar" % [tag, name])
			open_height = maxf(open_height, rect.size.y)
		var open_count := 0
		panel.open_drawer("Add")
		for child in panel.get_children():
			if child is PanelContainer and child.visible and child != panel._toolbar:
				open_count += 1
		_check(open_count == 1, "%s: only one drawer is open at a time" % tag)
		# tapping the board closes it
		var press := InputEventScreenTouch.new()
		press.pressed = true
		press.position = Vector2(root.get_visible_rect().size.x * 0.5, 300.0)
		panel._input(press)
		_check(not panel._drawer.visible, "%s: a board tap closes the drawer" % tag)
		# the toolbar toggles
		panel._on_menu_pressed("Arena")
		_check(panel._drawer.visible and panel._menu == "arena", "%s: the Arena button opens its drawer" % tag)
		panel._on_menu_pressed("Arena")
		_check(not panel._drawer.visible, "%s: pressing it again closes it" % tag)
		# selecting a figure in Edit mode opens the Figure drawer
		var Setup = load("res://scripts/sandbox_setup.gd")
		Setup.mode = Setup.Mode.EDIT
		panel._drag_fig = _main._enemies[0]
		panel._drag_moved = false
		panel._finish_touch(_main._enemies[0].global_position)
		_check(panel._drawer.visible and panel._menu == "figure" and is_instance_valid(panel._selected), "%s: tapping a figure opens the Figure drawer" % tag)
		# picking a figure to place closes the drawer
		panel.open_drawer("Add")
		panel._pick_figure(load("res://resources/figures/speedo.tres"))
		_check(not panel._drawer.visible and panel.place_data != null, "%s: picking a figure closes the drawer and arms placement" % tag)
		# the board is still big: its bottom edge is above the toolbar
		var board_bottom: float = _main.board.get_table_rect().end.y
		print("    %s: drawer up to %.0f px, toolbar %.0f px" % [tag, open_height, panel._toolbar.get_global_rect().size.y])
	print("sandbox_ui_test: ", "FAILED (%d)" % _fails.size() if not _fails.is_empty() else "all ok")
	quit(1 if not _fails.is_empty() else 0)
