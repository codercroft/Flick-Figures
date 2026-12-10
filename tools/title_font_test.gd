extends SceneTree
## Title font check: the theme variations resolve to Doto, body text does not, long titles shrink.
## Run: XDG_DATA_HOME=/tmp/title_test godot --headless -s tools/title_font_test.gd
func _initialize() -> void:
	_run()

func _run() -> void:
	await create_timer(0.3).timeout
	var fails := 0
	var title := Label.new()
	var body := Label.new()
	root.add_child(title)
	root.add_child(body)
	TitleStyle.label(title, 64, 900.0)
	var doto: Font = load("res://art/fonts/Doto-Black.ttf")
	if title.get_theme_font("font") != doto: print("FAIL title font not Doto"); fails += 1
	if body.get_theme_font("font") == doto: print("FAIL body font is Doto"); fails += 1
	title.text = "A very long title that cannot possibly fit on one line"
	TitleStyle.label(title, 64, 300.0)
	if title.theme_type_variation != &"": print("FAIL long title should fall back to the normal font"); fails += 1
	title.text = "Shop"
	TitleStyle.label(title, 64, 900.0)
	if title.get_theme_font("font") != doto or title.get_theme_font_size("font_size") != 64: print("FAIL short title"); fails += 1
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(menu)
	await process_frame
	for b in menu._bar_buttons:
		if b.get_theme_font("font") != doto or b.get_theme_font_size("font_size") < 32: print("FAIL bar ", b.text, " ", b.get_theme_font_size("font_size")); fails += 1
	print("title_font_test: ", "OK" if fails == 0 else "%d FAILS" % fails)
	quit(1 if fails > 0 else 0)
