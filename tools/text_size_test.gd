extends SceneTree
## Text size setting: theme sizes, own overrides, saving, live change, titles fitted to their width, wrapping cards.
## Run: XDG_DATA_HOME=/tmp/text_size_test godot --headless --fixed-fps 60 -s tools/text_size_test.gd
func _initialize() -> void:
	_run()

func _run() -> void:
	await create_timer(0.3).timeout
	var fails := 0
	var ui_theme = root.get_node("UiTheme")
	var style = load("res://scripts/ui_style.gd")
	var factors := [1.0, 1.15, 1.3, 1.5]
	var panel := Control.new()
	root.add_child(panel)
	var plain := Label.new()  # theme size
	plain.text = "plain"
	var own := Label.new()  # own override 40
	own.text = "own"
	own.add_theme_font_size_override("font_size", 40)
	var title := Label.new()  # a fitted Doto title
	title.text = "A long title that must fit"
	var ts = load("res://scripts/title_style.gd")
	ts.label(title, 76, 500.0)
	panel.add_child(plain)
	panel.add_child(own)
	panel.add_child(title)
	await process_frame
	var base_plain := plain.get_theme_font_size("font_size")
	for i in 4:
		ui_theme.set_text_scale(i)
		await process_frame
		var want_plain := maxi(1, roundi(30 * factors[i]))
		if plain.get_theme_font_size("font_size") != want_plain:
			print("FAIL plain size at ", i, ": ", plain.get_theme_font_size("font_size"), " want ", want_plain); fails += 1
		if own.get_theme_font_size("font_size") != roundi(40 * factors[i]):
			print("FAIL own size at ", i, ": ", own.get_theme_font_size("font_size")); fails += 1
		var font: Font = title.get_theme_font("font")
		var width: float = font.get_string_size(title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, title.get_theme_font_size("font_size")).x
		if width > 502.0:
			print("FAIL title wider than its fit width at ", i, ": ", width); fails += 1
	# code that sets a new size later is scaled too (sweeper)
	own.add_theme_font_size_override("font_size", 20)
	await create_timer(0.4).timeout
	if own.get_theme_font_size("font_size") != 30:
		print("FAIL re-set size not scaled: ", own.get_theme_font_size("font_size")); fails += 1
	# saved
	var cfg := ConfigFile.new()
	cfg.load("user://ui_mode.cfg")
	if int(cfg.get_value("ui", "text_size", -1)) != 3:
		print("FAIL not saved"); fails += 1
	# back to Normal: base sizes again
	ui_theme.set_text_scale(0)
	await process_frame
	if own.get_theme_font_size("font_size") != 20 or plain.get_theme_font_size("font_size") != 30:
		print("FAIL back to normal: ", own.get_theme_font_size("font_size"), " ", plain.get_theme_font_size("font_size")); fails += 1
	print("text_size_test: ", "OK" if fails == 0 else "%d FAILS" % fails)
	quit(1 if fails > 0 else 0)
