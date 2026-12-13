extends SceneTree
## UI style sheet (developer tool), like the mockup: top bar, buttons, reward card, status icons, hint bar.
## XDG_DATA_HOME=/tmp/art_shot xvfb-run -a godot --rendering-driver opengl3 --resolution 540x960 -s tools/ui_sheet.gd -- out.png
func _initialize() -> void:
	_run()

func _run() -> void:
	await create_timer(0.5).timeout
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "/tmp/ui_sheet.png"
	var bg := ColorRect.new()
	bg.color = UiStyle.PAPER
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.offset_left = 40
	col.offset_right = -40
	col.offset_top = 30
	col.add_theme_constant_override("separation", 22)
	root.add_child(col)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	col.add_child(row)
	for g in [UiIcons.Glyph.MAP, UiIcons.Glyph.BAG, UiIcons.Glyph.SOUND, UiIcons.Glyph.MUTE]:
		row.add_child(IconTile.make(g, IconTile.Kind.BLACK, 84.0))
	row.add_child(UiStyle.tag("Act 2 · Row 4", false))
	row.add_child(UiStyle.tag("A5", true))
	var relics := HBoxContainer.new()
	relics.add_theme_constant_override("separation", 8)
	col.add_child(relics)
	for g in UiIcons.RELIC_GLYPHS:
		var t := IconTile.make(g, IconTile.Kind.OUTLINE, 64.0)
		relics.add_child(t)
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 12)
	col.add_child(nav)
	nav.add_child(IconTile.make_back(Callable(), 96))
	nav.add_child(IconTile.make_next(Callable(), 96))
	nav.add_child(IconTile.make(UiIcons.Glyph.OPEN, IconTile.Kind.OUTLINE, 96))
	nav.add_child(UiStyle.pill("Take"))
	nav.add_child(UiStyle.pill("Skip +$6", true))
	var dis := UiStyle.pill("Sold out")
	dis.disabled = true
	nav.add_child(dis)
	var icons := HBoxContainer.new()
	icons.add_theme_constant_override("separation", 8)
	col.add_child(icons)
	for g in UiIcons.Glyph.values():
		if icons.get_child_count() >= 13:
			break
		icons.add_child(IconTile.make(g, IconTile.Kind.BLACK, 36.0))
	var icons2 := HBoxContainer.new()
	icons2.add_theme_constant_override("separation", 8)
	col.add_child(icons2)
	for g in UiIcons.Glyph.values():
		if g >= 13:
			icons2.add_child(IconTile.make(g, IconTile.Kind.BLACK, 36.0))
	var seals := HBoxContainer.new()
	seals.add_theme_constant_override("separation", 12)
	col.add_child(seals)
	for r in 3:
		seals.add_child(RaritySeal.make(r, 130.0))
	for _i in 4:
		await process_frame
	var img := root.get_texture().get_image()
	img.save_png(out)
	print("saved ", out)
	quit()
