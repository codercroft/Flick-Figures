extends SceneTree
## Main menu check: six bars exist in place, Continue is disabled without a save, sub pages open and Back returns.
## Run: XDG_DATA_HOME=/tmp/menu_test godot --headless -s tools/menu_test.gd
func _initialize() -> void:
	_run()

func _run() -> void:
	await create_timer(0.3).timeout
	root.get_node("Analytics").mark_noticed()  # the one-time notices would hide the bars
	load("res://scripts/tutorial.gd").answer_offer(true, true)
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(menu)
	for i in 3:
		await process_frame
	var fails := 0
	var names := ["Continue", "New Run", "Sandbox", "Compendium", "Run History", "Settings"]
	var centers := [270.0, 457.0, 651.0, 839.0, 1036.0, 1255.0]
	for i in 6:
		var b: Button = menu._bar_buttons[i]
		var pill: PanelContainer = menu._label_pills[i]
		var word: Label = pill.get_child(0)
		var bar_top: float = centers[i] - 34.7
		# the label sits ABOVE the bar, the tap area covers label + bar, the bar itself is where it always was
		if word.text != names[i] or pill.get_global_rect().end.y > bar_top or b.position.x != 487.0 \
				or b.position.y > pill.get_global_rect().position.y or b.position.y + b.size.y < centers[i] + 34.7:
			print("FAIL bar ", i, " ", word.text, b.position, pill.get_global_rect()); fails += 1
		if absf(pill.get_global_rect().get_center().x - (487.0 + 255.0)) > 1.0:
			print("FAIL label not centred over bar ", i); fails += 1
	if not menu._bar_buttons[0].disabled: print("FAIL continue should be disabled"); fails += 1
	if menu._bars.visible == false: print("FAIL bars hidden"); fails += 1
	menu._bar_buttons[5].pressed.emit()
	await process_frame
	if menu._bars.visible or not menu._overlay.visible: print("FAIL settings page"); fails += 1
	menu._show_main()
	if not menu._bars.visible or menu._overlay.visible: print("FAIL back to main"); fails += 1
	menu._bar_buttons[1].pressed.emit()  # no save: straight to the Ascension selector
	await process_frame
	if menu._bars.visible: print("FAIL ascension page"); fails += 1
	print("menu_test: ", "OK" if fails == 0 else "%d FAILS" % fails)
	quit(1 if fails > 0 else 0)
