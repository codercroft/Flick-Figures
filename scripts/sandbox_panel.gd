class_name SandboxPanel
extends CanvasLayer
## Sandbox mode's controls on top of the real combat scene: a strip of play controls at the bottom (always
## visible, thumb reach) and a collapsible setup sheet (arena, figures, bosses, fights, relics and powers).
## Edit mode (the Edit button) lets you tap a figure to select it, drag it to move it, or tap empty board to
## place the figure picked in the Figures tab. Structural changes rewrite SandboxSetup and reload the scene.

## Extra height (game units) the combat scene keeps free at the bottom for the strip.
## (the status line and the toolbar; the combat scene keeps this much free above its own bottom bar)
const STRIP_RESERVE := 165.0
## A drawer is at most this share of the screen height (and at least MIN_DRAWER).
const DRAWER_MAX_FRACTION := 0.34
const MIN_DRAWER := 200.0
const MENUS := ["Arena", "Add", "Figure", "Fights", "Items", "Play"]
const EXTRA_FIGURES := ["swarmling", "sniper", "splitter_mini", "skull_ball", "clustling", "slime_small", "slime_medium", "slime_large", "wall_piece", "ultimate_shieldon", "count_downula", "invisible_guy", "evil_wizard", "brainrot_bro_1", "brainrot_bro_2", "brainrot_bro_3", "nunchuck", "expandler", "lil_slugger", "hat_man"]

static var tab := "Arena"
## The Fights drawer's sub-page: "play", "boss", "save" or "load".
static var fights_sub := "play"
static var place_data: FigureData
static var place_team := Figure.Team.PLAYER

var main: Node
var _toolbar := PanelContainer.new()
var _drawer := PanelContainer.new()
var _drawer_title := Label.new()
var _scroll := ScrollContainer.new()
var _menu := ""  # the open drawer ("" = none)
var _content := VBoxContainer.new()
var _status := Label.new()
var _buttons := {}
var _selected: Figure
var _drag_index := -1
var _drag_fig: Figure
var _drag_moved := false
var _press_pos := Vector2.ZERO
var _dirty := false  # relic / power choices changed: "Apply" reloads


func setup(combat: Node) -> void:
	main = combat
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 25
	var bottom: float = SafeArea.insets().bottom
	_build_toolbar(bottom)
	main.ui.skip_button.offset_top = _toolbar.offset_top - 80.0  # (the bonus-flick Skip button sits above the toolbar)
	main.ui.skip_button.offset_bottom = _toolbar.offset_top - 10.0
	_build_drawer()
	if not SandboxSetup.team_info.is_empty():
		add_child(TeamBanner.make(SandboxSetup.team_info, SandboxSetup.player_relics, RunManager.powers))
	_refresh_buttons()
	_update_status()
	if SandboxSetup.pending_convert:
		_convert_loaded()
	elif SandboxSetup.drawer != "":
		open_drawer(SandboxSetup.drawer)


# --- Layout ---------------------------------------------------------------------------------

func _box(color: Color) -> StyleBoxFlat:
	var box := UiStyle.outlined_box(UiStyle.PAPER, 12)
	box.set_content_margin_all(10)
	return box


## The toolbar: a one-line status, the Edit/Play switch and six menu buttons. Always visible, in thumb reach, about 190 px.
func _build_toolbar(bottom: float) -> void:
	_toolbar.anchor_top = 1.0
	_toolbar.anchor_bottom = 1.0
	_toolbar.anchor_right = 1.0
	_toolbar.offset_left = 10.0
	_toolbar.offset_right = -10.0
	_toolbar.offset_bottom = -(maxf(250.0, main.ui.bottom_height() - bottom + 33.0) + bottom + 4.0)
	_toolbar.offset_top = _toolbar.offset_bottom - 152.0
	_toolbar.grow_vertical = Control.GROW_DIRECTION_BEGIN  # (a bigger text size makes it taller, upward)
	_toolbar.add_theme_stylebox_override("panel", _box(Color(0.08, 0.09, 0.13, 0.96)))
	add_child(_toolbar)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	_toolbar.add_child(column)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	column.add_child(top)
	_status.add_theme_font_size_override("font_size", 22)
	_status.add_theme_color_override("font_color", UiStyle.INK)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.custom_minimum_size = Vector2(0, 40)
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(_status)
	var mode := _add_button(top, "mode", "Edit", _toggle_mode)
	mode.size_flags_horizontal = Control.SIZE_SHRINK_END
	mode.custom_minimum_size = Vector2(150, 50)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	column.add_child(row)
	for name in MENUS:
		var button := _add_button(row, "menu_" + name, name, _on_menu_pressed.bind(name))
		button.custom_minimum_size = Vector2(0, 68)


func _add_button(row: Control, key: String, text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = Vector2(0, 64)
	button.add_theme_font_size_override("font_size", 25)
	button.theme_type_variation = &"SmallSecondaryButton"
	button.pressed.connect(callback)
	row.add_child(button)
	_buttons[key] = button
	return button


## The drawer: a small panel above the toolbar (a third of the screen at most) with a title and a Close button. One at a time.
func _build_drawer() -> void:
	_drawer.anchor_right = 1.0
	_drawer.anchor_top = 1.0
	_drawer.anchor_bottom = 1.0
	_drawer.offset_left = 10.0
	_drawer.offset_right = -10.0
	_drawer.offset_bottom = _toolbar.offset_top - 6.0
	_drawer.offset_top = _drawer.offset_bottom - MIN_DRAWER
	_drawer.add_theme_stylebox_override("panel", _box(Color(0.1, 0.11, 0.16, 0.98)))
	_drawer.visible = false
	add_child(_drawer)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	_drawer.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	_drawer_title.add_theme_font_size_override("font_size", 28)
	_drawer_title.add_theme_color_override("font_color", UiStyle.INK)
	_drawer_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_drawer_title)
	header.add_child(IconTile.make(UiIcons.Glyph.CLOSE, IconTile.Kind.BLACK, 60.0, close_drawer))
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_scroll)
	TouchScroll.attach(_scroll)  # (drag anywhere to scroll, also from a button)
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 6)
	_scroll.add_child(_content)


func _on_menu_pressed(name: String) -> void:
	if _menu == name.to_lower() or (name == "Add" and _menu == "add"):
		close_drawer()
	else:
		open_drawer(name)


## Opens one drawer (closing the one that is open). Accepts the menu names and the old tab names.
func open_drawer(name: String) -> void:
	_show_tab(name)


func close_drawer() -> void:
	_menu = ""
	SandboxSetup.drawer = ""
	_drawer.visible = false
	_refresh_buttons()


func is_over_ui(screen_pos: Vector2) -> bool:
	return _toolbar.get_global_rect().has_point(screen_pos) or (_drawer.visible and _drawer.get_global_rect().has_point(screen_pos))


## Sizes the open drawer to its content (never more than a third of the screen).
func _fit_drawer() -> void:
	if not _drawer.visible:
		return
	await main.get_tree().process_frame
	if not is_instance_valid(main) or not main.is_inside_tree():
		return  # (the scene was reloaded)
	var screen: float = main.get_viewport().get_visible_rect().size.y
	var want: float = _content.get_combined_minimum_size().y + 96.0
	var height := clampf(want, MIN_DRAWER, screen * DRAWER_MAX_FRACTION)
	_drawer.offset_top = _drawer.offset_bottom - height


# --- Strip buttons ----------------------------------------------------------------------------

func _refresh_buttons() -> void:
	_buttons.mode.text = "Play" if SandboxSetup.mode == SandboxSetup.Mode.EDIT else "Edit"
	_style_toggle(_buttons.mode, SandboxSetup.mode == SandboxSetup.Mode.EDIT)
	for name in MENUS:
		var button: Button = _buttons["menu_" + name]
		_style_toggle(button, _menu == name.to_lower())
	if _buttons.has("ai") and is_instance_valid(_buttons.ai):
		_buttons.ai.text = "AI off" if SandboxSetup.ai_off else "AI on"
		_buttons.free.text = "Free on" if SandboxSetup.free_flick else "Free off"
		_buttons.pause.text = "Resume" if main.get_tree().paused else "Pause"
		for key in ["ai", "free"]:
			var on: bool = SandboxSetup.ai_off if key == "ai" else SandboxSetup.free_flick
			_style_toggle(_buttons[key], on)


## Pills: a switched-on / open button is solid black, the rest are outlined.
func _style_toggle(button: Button, on: bool) -> void:
	button.theme_type_variation = &"SmallButton" if on else &"SmallSecondaryButton"


func _update_status() -> void:
	if SandboxSetup.mode == SandboxSetup.Mode.EDIT:
		if place_data != null:
			_status.text = "Placing %s (%s): tap the board or deck." % [place_data.display_name, "Player" if place_team == Figure.Team.PLAYER else "Enemy"]
		elif is_instance_valid(_selected):
			_status.text = "Selected: %s. Drag to move; Figure menu to edit." % _selected.data.display_name
		else:
			_status.text = "Edit: tap a figure to select, drag to move; Add places new ones."
	elif SandboxSetup.free_flick:
		_status.text = "Free flick: flick anything, any time."
	elif SandboxSetup.ai_off:
		_status.text = "AI off: you flick the enemy side too."
	else:
		_status.text = "Sandbox: normal play."


func _toggle_mode() -> void:
	if SandboxSetup.mode == SandboxSetup.Mode.EDIT:
		set_mode_play()
	else:
		SandboxSetup.mode = SandboxSetup.Mode.EDIT
		main._deselect()
		main.aim_line.clear()
	_refresh_buttons()
	_update_status()


func set_mode_play() -> void:
	SandboxSetup.mode = SandboxSetup.Mode.PLAY
	place_data = null
	_select(null)


func _toggle_ai() -> void:
	SandboxSetup.ai_off = not SandboxSetup.ai_off
	if not SandboxSetup.ai_off:
		main.sandbox_resume_ai()
	_refresh_buttons()
	_update_status()


func _toggle_free() -> void:
	SandboxSetup.free_flick = not SandboxSetup.free_flick
	if not SandboxSetup.free_flick:
		main.sandbox_end_free_flick()
	_refresh_buttons()
	_update_status()


func _toggle_pause() -> void:
	main.get_tree().paused = not main.get_tree().paused
	_refresh_buttons()


func _step() -> void:
	var tree := main.get_tree()
	if not tree.paused:
		return
	tree.paused = false
	await tree.create_timer(0.1, true).timeout
	tree.paused = true


func _reset() -> void:
	reload()


func _clear_board() -> void:
	SandboxSetup.lineup_kind = "none"
	SandboxSetup.boss = null
	SandboxSetup.encounter = null
	SandboxSetup.entries.clear()
	reload()


func _leave() -> void:
	main.get_tree().paused = false
	SandboxSetup.end()
	main.get_tree().change_scene_to_file(NodeScenes.MENU_SCENE)


## Rebuilds the combat from the stored setup.
func reload() -> void:
	main.get_tree().paused = false
	SandboxSetup.prepare()
	main.get_tree().reload_current_scene()


# --- Setup sheet -------------------------------------------------------------------------------

func _clear_content() -> void:
	for child in _content.get_children():
		_content.remove_child(child)
		child.queue_free()


## Opens a drawer. Menu names: Arena, Add, Figure, Fights, Items, Play (the old tab names Figures, Boss and Save still work).
func _show_tab(name: String) -> void:
	var key := name.to_lower()
	match key:
		"figures":
			key = "add"
		"boss":
			key = "fights"
			fights_sub = "boss"
		"save":
			key = "fights"
			fights_sub = "save"
	_menu = key
	tab = name
	SandboxSetup.drawer = key
	_clear_content()
	_buttons.erase("ai")  # (the Play drawer registers its own buttons)
	_drawer.visible = true
	_drawer_title.text = {"arena": "Arena", "add": "Add a figure", "figure": "Selected figure", "fights": "Fights", "items": "Relics and powers", "play": "Play controls"}.get(key, key)
	match key:
		"arena":
			_tab_arena()
		"add":
			_tab_add()
		"figure":
			_tab_figure()
		"fights":
			_tab_fights()
		"items":
			_tab_items()
		"play":
			_tab_play()
	_refresh_buttons()
	_fit_drawer()


func _list_button(text: String, callback: Callable, highlighted := false, color := Color.WHITE) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 60)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 24)
	button.clip_text = true
	button.theme_type_variation = &"SmallButton" if highlighted else &"SmallSecondaryButton"
	button.pressed.connect(callback)
	return button


## A palette button for a figure: its real picture (rest frame) on the left, the name on the right.
func _figure_button(data: FigureData, highlighted: bool) -> Button:
	var button := _list_button(data.display_name, _pick_figure.bind(data), highlighted)
	button.custom_minimum_size = Vector2(0, 76)
	button.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	button.add_theme_font_size_override("font_size", 22)
	var badge := FigureBadge.new()
	badge.data = data
	badge.position = Vector2(4.0, 4.0)
	badge.size = Vector2(68.0, 68.0)
	button.add_child(badge)
	return button


func _heading(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 28)
	label.add_theme_color_override("font_color", UiStyle.INK)
	_content.add_child(label)


func _grid(columns := 2) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = columns
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	_content.add_child(grid)
	return grid


func _tab_arena() -> void:
	var grid := _grid(3)
	grid.add_child(_list_button("Auto", _set_arena.bind(null), SandboxSetup.arena == null))
	for arena in RunManager.config.arenas:
		grid.add_child(_list_button(arena.display_name, _set_arena.bind(arena), SandboxSetup.arena == arena, _difficulty_color(arena)))
	grid.add_child(_list_button("Boss field", _set_arena.bind(RunManager.config.boss_arena), SandboxSetup.arena == RunManager.config.boss_arena))


func _difficulty_color(arena: ArenaData) -> Color:
	match arena.difficulty:
		ArenaData.Difficulty.EASY:
			return Color(0.75, 1.0, 0.8)
		ArenaData.Difficulty.HARD:
			return Color(1.0, 0.8, 0.8)
		_:
			return Color.WHITE


func _set_arena(arena: ArenaData) -> void:
	SandboxSetup.arena = arena
	close_drawer()
	reload()


## Every figure that can be placed: Grunt, every draftable figure and the extras (Swarmling, Sniper, boss pieces...).
func placeable_figures() -> Array[FigureData]:
	var list: Array[FigureData] = []
	var registry := RunManager.config.registry
	list.append_array(registry.grunts)
	for data in registry.draftable + registry.secret:
		if not list.has(data):
			list.append(data)
	for file in EXTRA_FIGURES:
		var data := load("res://resources/figures/%s.tres" % file) as FigureData
		if data != null and not list.has(data):
			list.append(data)
	return list


func _tab_add() -> void:
	var sides := HBoxContainer.new()
	sides.add_theme_constant_override("separation", 8)
	_content.add_child(sides)
	sides.add_child(_list_button("Player side", _set_team.bind(Figure.Team.PLAYER), place_team == Figure.Team.PLAYER, Color(0.7, 0.85, 1.0)))
	sides.add_child(_list_button("Enemy side", _set_team.bind(Figure.Team.ENEMY), place_team == Figure.Team.ENEMY, Color(1.0, 0.7, 0.7)))
	var grid := _grid(3)
	for data in placeable_figures():
		grid.add_child(_figure_button(data, place_data == data))


## The Figure drawer: gear and delete for the selected figure.
func _tab_figure() -> void:
	if not is_instance_valid(_selected):
		var note := Label.new()
		note.text = "Nothing selected. Switch to Edit and tap a figure."
		note.add_theme_font_size_override("font_size", 24)
		_content.add_child(note)
		return
	_selected_section()


func _set_team(team: int) -> void:
	place_team = team
	_show_tab("Add")


func _pick_figure(data: FigureData) -> void:
	place_data = data
	SandboxSetup.mode = SandboxSetup.Mode.EDIT
	main._deselect()
	_select(null)
	close_drawer()  # the board stays usable: the drawer folds away while you place
	_update_status()


func _entry_of(figure: Figure) -> Dictionary:
	for entry in SandboxSetup.entries:
		if entry.get("node") == figure:
			return entry
	return {}


func _selected_section() -> void:
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	_content.add_child(head)
	var who := Label.new()
	who.text = "%s (%s)" % [_selected.data.display_name, "Player" if _selected.team == Figure.Team.PLAYER else "Enemy"]
	who.add_theme_font_size_override("font_size", 26)
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(who)
	var delete := _list_button("Delete", _delete_selected, false, Color(1.0, 0.6, 0.6))
	delete.size_flags_horizontal = Control.SIZE_SHRINK_END
	delete.custom_minimum_size = Vector2(170, 56)
	head.add_child(delete)
	var entry := _entry_of(_selected)
	if entry.is_empty():
		var note := Label.new()
		note.text = "(From the loaded lineup: it can be moved or deleted. Gear editing is for placed figures.)"
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.add_theme_font_size_override("font_size", 22)
		_content.add_child(note)
		return
	var config := RunManager.config
	var tree := RunManager.tree_for(entry.data)
	if tree != null:
		_content.add_child(_option("Upgrade", _upgrade_names(tree), _upgrade_index(entry.upgrade), _set_upgrade))
	var finishes: Array[String] = ["No finish"]
	for finish in config.finish_pool:
		finishes.append(finish.display_name)
	_content.add_child(_option("Finish", finishes, config.finish_pool.find(entry.finish) + 1, _set_finish))
	var items: Array[String] = ["No equipment"]
	for item in config.equipment_pool:
		items.append(item.display_name)
	var equipment_row := _option("Equipment", items, config.equipment_pool.find(entry.equipment) + 1, _set_equipment)
	var preview := EquipmentIcon.make(entry.equipment, 70.0)  # (the chosen item's picture)
	equipment_row.add_child(preview)
	(equipment_row.get_child(1) as OptionButton).item_selected.connect(func(index: int) -> void:
		preview.item = null if index == 0 else config.equipment_pool[index - 1])
	_content.add_child(equipment_row)


func _option(label: String, items: Array[String], selected: int, callback: Callable) -> Control:
	var row := HBoxContainer.new()
	var text := Label.new()
	text.text = label
	text.custom_minimum_size = Vector2(190, 0)
	text.add_theme_font_size_override("font_size", 26)
	row.add_child(text)
	var option := OptionButton.new()
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	option.custom_minimum_size = Vector2(0, 70)
	option.add_theme_font_size_override("font_size", 24)
	option.get_popup().add_theme_font_size_override("font_size", 28)
	for item in items:
		option.add_item(item)
	option.select(clampi(selected, 0, items.size() - 1))
	option.item_selected.connect(callback)
	row.add_child(option)
	return row


func _upgrade_names(tree: UpgradeTree) -> Array[String]:
	var names: Array[String] = ["None"]
	for path in 2:
		var tiers := tree.tiers(path)
		for i in tiers.size():
			names.append("%s%d: %s" % ["AB"[path], i + 1, tiers[i].display_name])
	return names


func _upgrade_index(state: Vector2i) -> int:
	return 0 if state.x < 0 or (state.y & 3) <= 0 else 1 + state.x * 3 + ((state.y & 3) - 1)


func _set_upgrade(index: int) -> void:
	var entry := _entry_of(_selected)
	entry.upgrade = Vector2i(-1, 0) if index == 0 else Vector2i((index - 1) / 3, (index - 1) % 3 + 1)
	_respawn(entry)


func _set_finish(index: int) -> void:
	var entry := _entry_of(_selected)
	entry.finish = null if index == 0 else RunManager.config.finish_pool[index - 1]
	_respawn(entry)


func _set_equipment(index: int) -> void:
	var entry := _entry_of(_selected)
	entry.equipment = null if index == 0 else RunManager.config.equipment_pool[index - 1]
	_respawn(entry)


## Gear changed: the figure is rebuilt in place with the new gear.
func _respawn(entry: Dictionary) -> void:
	var old: Figure = entry.node
	entry.pos = old.global_position
	var slot: int = old.deck_slot
	main.sandbox_remove(old)
	entry.slot = slot
	var figure: Figure = main.sandbox_spawn(entry)
	_select(figure)
	_show_tab("Figure")


func _delete_selected() -> void:
	var figure := _selected
	_select(null)
	var entry := _entry_of(figure)
	if not entry.is_empty():
		SandboxSetup.entries.erase(entry)
	main.sandbox_remove(figure)
	close_drawer()
	_update_status()


## Act and Ascension (shown on the Play and Bosses pages of the Fights drawer).
func _act_level_rows() -> void:
	var acts := HBoxContainer.new()
	acts.add_theme_constant_override("separation", 6)
	_content.add_child(acts)
	for i in RunManager.config.acts:
		acts.add_child(_list_button("Act %d" % (i + 1), _set_act.bind(i), SandboxSetup.act == i))
	var levels: Array[String] = []
	for level in RunManager.config.ascension.max_level + 1:
		levels.append("Ascension %d" % level)
	_content.add_child(_option("Level", levels, SandboxSetup.ascension, _set_ascension))


func _tab_boss() -> void:
	_act_level_rows()
	var grid := _grid(2)
	for boss in RunManager.config.registry.bosses:
		grid.add_child(_list_button(boss.display_name, _pick_boss.bind(boss), SandboxSetup.lineup_kind == "boss" and SandboxSetup.boss == boss))


func _set_act(act: int) -> void:
	SandboxSetup.act = act
	reload()


func _set_ascension(level: int) -> void:
	SandboxSetup.ascension = level
	reload()


func _pick_boss(boss: BossData) -> void:
	SandboxSetup.lineup_kind = "boss"
	SandboxSetup.boss = boss
	SandboxSetup.encounter = null
	close_drawer()
	reload()


func _tab_fights() -> void:
	var subs := HBoxContainer.new()
	subs.add_theme_constant_override("separation", 6)
	_content.add_child(subs)
	for sub in [["play", "Play"], ["boss", "Bosses"], ["save", "Save"], ["load", "Load"]]:
		subs.add_child(_list_button(sub[1], _set_fights_sub.bind(sub[0]), fights_sub == sub[0], Color(0.8, 0.9, 1.0)))
	match fights_sub:
		"boss":
			_tab_boss()
		"save":
			_tab_save()
		"load":
			_tab_load()
		_:
			_tab_encounters()


func _set_fights_sub(sub: String) -> void:
	fights_sub = sub
	_show_tab("Fights")


## Play a named encounter as it is in the game (the three pools).
func _tab_encounters() -> void:
	_act_level_rows()
	_heading("Regular")
	var grid := _grid(2)
	for encounter in RunManager.config.regular_encounters:
		grid.add_child(_list_button("%s (A%s)" % [encounter.display_name, ",".join(encounter.acts.map(func(a): return str(a)))], _pick_encounter.bind(encounter), SandboxSetup.encounter == encounter))
	if not RunManager.config.easy_encounters.is_empty():
		_heading("Easy pool")
		var easy := _grid(2)
		for encounter in RunManager.config.easy_encounters:
			easy.add_child(_list_button("%s (A%s)" % [encounter.display_name, ",".join(encounter.acts.map(func(a): return str(a)))], _pick_encounter.bind(encounter), SandboxSetup.encounter == encounter, Color(0.7, 1.0, 0.8)))
	_heading("Elites")
	var elites := _grid(2)
	for encounter in RunManager.config.elite_encounters:
		elites.add_child(_list_button("%s (A%s)" % [encounter.display_name, ",".join(encounter.acts.map(func(a): return str(a)))], _pick_encounter.bind(encounter), SandboxSetup.encounter == encounter, Color(1.0, 0.85, 0.5)))


func _pick_encounter(encounter: EncounterData) -> void:
	SandboxSetup.lineup_kind = "encounter"
	SandboxSetup.encounter = encounter
	SandboxSetup.boss = null
	close_drawer()
	reload()


var _relic_side := Figure.Team.PLAYER

func _tab_items() -> void:
	_content.add_child(_list_button("Apply and reload" if _dirty else "Apply (no changes)", _apply, _dirty))
	var sides := HBoxContainer.new()
	sides.add_theme_constant_override("separation", 8)
	_content.add_child(sides)
	sides.add_child(_list_button("Relics: Player", _set_relic_side.bind(Figure.Team.PLAYER), _relic_side == Figure.Team.PLAYER, Color(0.7, 0.85, 1.0)))
	sides.add_child(_list_button("Relics: Enemy", _set_relic_side.bind(Figure.Team.ENEMY), _relic_side == Figure.Team.ENEMY, Color(1.0, 0.7, 0.7)))
	var config := RunManager.config
	var pool: Array = config.relic_pool if _relic_side == Figure.Team.PLAYER else config.elite_config.enemy_relic_pool
	var held: Array = SandboxSetup.player_relics if _relic_side == Figure.Team.PLAYER else SandboxSetup.enemy_relics
	var grid := _grid(2)
	for relic in pool:
		var on := held.has(relic)
		grid.add_child(_list_button(("[x] " if on else "[ ] ") + relic.display_name, _toggle_relic.bind(relic), on))
	_heading("Powers (player only, %d slots; the enemy has no powers)" % RunManager.power_slot_count())
	var powers := _grid(2)
	for power in config.power_pool:
		var on := SandboxSetup.player_powers.has(power)
		powers.add_child(_list_button(("[x] " if on else "[ ] ") + power.display_name, _toggle_power.bind(power), on))


## Play controls: AI, free flick, pause / step, reset, clear, menu.
func _tab_play() -> void:
	var grid := _grid(3)
	for item in [["ai", "AI on", _toggle_ai], ["free", "Free off", _toggle_free], ["pause", "Pause", _toggle_pause], ["step", "Step", _step],
			["reset", "Reset", _reset], ["clear", "Clear", _clear_board], ["menu", "Main menu", _leave]]:
		var button := _list_button(item[1], item[2])
		grid.add_child(button)
		_buttons[item[0]] = button


func _set_relic_side(team: int) -> void:
	_relic_side = team
	_show_tab("Items")


func _toggle_relic(relic: RelicData) -> void:
	var list: Array = SandboxSetup.player_relics if _relic_side == Figure.Team.PLAYER else SandboxSetup.enemy_relics
	if list.has(relic):
		list.erase(relic)
	else:
		list.append(relic)
	_dirty = true
	_show_tab("Items")


func _toggle_power(power: PowerData) -> void:
	var list := SandboxSetup.player_powers
	if list.has(power):
		list.erase(power)
	elif list.has(null):  # (an exact team copy keeps empty slots as nulls)
		list[list.find(null)] = power
	elif list.size() < RunManager.power_slot_count():
		list.append(power)
	_dirty = true
	_show_tab("Items")


func _apply() -> void:
	reload()


# --- Edit mode: select, move, place ----------------------------------------------------------------

func _select(figure: Figure) -> void:
	if is_instance_valid(_selected):
		_selected.selected = false
	_selected = figure
	if is_instance_valid(figure):
		figure.selected = true
	_update_status()


func _figure_at(world: Vector2) -> Figure:
	var best: Figure = null
	var best_distance := INF
	for figure in main.get_all_figures():
		var distance: float = figure.global_position.distance_to(world)
		if not figure.knocked_off and distance <= figure.radius + 24.0 and distance < best_distance:
			best = figure
			best_distance = distance
	return best


func _input(event: InputEvent) -> void:
	# Tapping the board closes the open drawer (the touch still goes on to place, move or flick).
	if event is InputEventScreenTouch and event.pressed and _menu != "" and not is_over_ui(event.position) and not RunInfo.is_open:
		close_drawer()
	if SandboxSetup.mode != SandboxSetup.Mode.EDIT or RunInfo.is_open:
		return
	if event is InputEventScreenTouch:
		var world: Vector2 = main._to_world(event.position)
		if event.pressed:
			if is_over_ui(event.position) or _drag_index != -1:
				return
			_drag_index = event.index
			_drag_moved = false
			_press_pos = event.position
			_drag_fig = _figure_at(world)
		elif event.index == _drag_index:
			_drag_index = -1
			_finish_touch(world)
	elif event is InputEventScreenDrag and event.index == _drag_index:
		if is_instance_valid(_drag_fig) and (_drag_moved or event.position.distance_to(_press_pos) > 14.0):
			_drag_moved = true
			var world: Vector2 = main._to_world(event.position)
			_move_figure(_drag_fig, world)


func _move_figure(figure: Figure, world: Vector2) -> void:
	var table: Rect2 = main.board.get_table_rect()
	world = Vector2(clampf(world.x, table.position.x + 20.0, table.end.x - 20.0), clampf(world.y, table.position.y + 20.0, table.end.y - 20.0))
	figure.global_position = world
	figure.linear_velocity = Vector2.ZERO
	figure.angular_velocity = 0.0
	if figure.team == Figure.Team.PLAYER:
		figure.on_deck = main.board.deck_rect.has_point(world)
		figure.deck_position = world
	var entry := _entry_of(figure)
	if not entry.is_empty():
		entry.pos = world


func _finish_touch(world: Vector2) -> void:
	if is_instance_valid(_drag_fig):
		if not _drag_moved:
			place_data = null
			_select(_drag_fig)
			_show_tab("Figure")  # its options open in the small drawer
		_drag_fig = null
		return
	if _drag_moved:
		return
	var table: Rect2 = main.board.get_table_rect()
	if place_data != null and table.has_point(world):
		var entry := {"data": place_data, "team": place_team, "pos": world, "equipment": null, "finish": null, "upgrade": Vector2i(-1, 0), "node": null}
		SandboxSetup.entries.append(entry)
		var figure: Figure = main.sandbox_spawn(entry)
		_select(figure)
	else:
		_select(null)
		if _menu == "figure":
			close_drawer()
	_update_status()


# --- Save / load encounters -------------------------------------------------------------------------

var _name_edit: LineEdit
var _save_button: Button
static var _result_text := ""
static var _result_note := ""


func _tab_save() -> void:
	var form := SandboxSetup.form
	var config := RunManager.config
	_heading("Save this fight as an encounter")
	var note := Label.new()
	note.text = "Saves every ENEMY figure on the board: type, exact position, upgrade, finish and equipment. Player figures are ignored (real fights use your deck). Regular and easy fights are topped up with Grunts or trimmed to the act's enemy count (4 at Ascension 0); elites keep exactly what you place."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 22)
	_content.add_child(note)
	_name_edit = LineEdit.new()
	_name_edit.text = form.name
	_name_edit.placeholder_text = "Encounter name"
	_name_edit.custom_minimum_size = Vector2(0, 70)
	_name_edit.add_theme_font_size_override("font_size", 28)
	_name_edit.text_changed.connect(_on_name_changed)
	_content.add_child(_name_edit)
	var acts: Array[String] = ["Act 1", "Act 2", "Act 3"]
	var types: Array[String] = ["Regular", "Easy pool", "Elite"]
	var flicks: Array[String] = ["1 per turn", "2 per turn", "3 per turn", "4 per turn", "5 per turn"]
	var orders: Array[String] = ["Player first", "Enemy first"]
	var arena_name: String = SandboxSetup.arena.display_name if SandboxSetup.arena != null else "none picked"
	var arenas: Array[String] = ["Fixed: " + arena_name, "Random by difficulty"]
	_content.add_child(_option("Act", acts, int(form.act) - 1, func(i): SandboxSetup.form.act = i + 1))
	_content.add_child(_option("Type", types, EncounterStore.POOLS.find(form.pool), func(i): SandboxSetup.form.pool = EncounterStore.POOLS[i]))
	_content.add_child(_option("Flicks", flicks, int(form.flicks) - 1, func(i): SandboxSetup.form.flicks = i + 1))
	_content.add_child(_option("Order", orders, 1 if form.enemy_first else 0, func(i): SandboxSetup.form.enemy_first = i == 1))
	_content.add_child(_option("Arena", arenas, 0 if form.arena_fixed else 1, func(i): SandboxSetup.form.arena_fixed = i == 0))
	_save_button = _list_button("Save encounter", _save_encounter, false, UiStyle.INK)
	_content.add_child(_save_button)
	_update_save_button()
	if _result_note != "":
		var result := Label.new()
		result.text = _result_note
		result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		result.add_theme_font_size_override("font_size", 22)
		result.add_theme_color_override("font_color", UiStyle.INK)
		_content.add_child(result)
	if _result_text != "":
		_content.add_child(_list_button("Copy export text", _copy_export))
		var box := TextEdit.new()
		box.text = _result_text
		box.editable = false
		box.custom_minimum_size = Vector2(0, 260)
		box.add_theme_font_size_override("font_size", 18)
		_content.add_child(box)


## Load page: every encounter (tap to load it into the sandbox for editing) and, for encounters saved from the sandbox, Delete.
func _tab_load() -> void:
	if _result_note != "":
		var note := Label.new()
		note.text = _result_note
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.add_theme_font_size_override("font_size", 22)
		note.add_theme_color_override("font_color", UiStyle.INK)
		_content.add_child(note)
	var grid := _grid(2)
	for item in EncounterStore.all_encounters(RunManager.config):
		var encounter: EncounterData = item.encounter
		grid.add_child(_list_button("%s (%s)" % [encounter.display_name, item.pool], _load_for_edit.bind(encounter), SandboxSetup.edit_source == encounter))
	var deletable: Array = EncounterStore.all_encounters(RunManager.config).filter(func(i): return EncounterStore.can_delete(i.encounter))
	if not deletable.is_empty():
		_heading("Delete a saved encounter (tap twice)")
		var dels := _grid(2)
		for item in deletable:
			var encounter: EncounterData = item.encounter
			var armed: bool = _delete_armed == encounter
			dels.add_child(_list_button(("Really delete %s?" if armed else "Delete %s") % encounter.display_name, _delete_encounter.bind(encounter), armed, Color(1.0, 0.6, 0.6)))


var _delete_armed: EncounterData


func _delete_encounter(encounter: EncounterData) -> void:
	if _delete_armed != encounter:
		_delete_armed = encounter
		_show_tab("Fights")
		return
	_delete_armed = null
	var result := EncounterStore.delete(RunManager.config, encounter)
	_result_note = ("Deleted %s." % encounter.display_name) if result.ok else result.error
	if SandboxSetup.edit_source == encounter:
		SandboxSetup.edit_source = null
	_show_tab("Fights")


func _on_name_changed(text: String) -> void:
	SandboxSetup.form.name = text
	_update_save_button()


func _update_save_button() -> void:
	if _save_button == null:
		return
	var name: String = SandboxSetup.form.name.strip_edges()
	var exists := name != "" and EncounterStore.find_by_name(RunManager.config, name) != null
	_save_button.text = ("Overwrite \"%s\"" % name) if exists else "Save encounter"
	_save_button.theme_type_variation = &"SmallSecondaryButton" if exists else &"SmallButton"


## The enemy figures now on the board, as EncounterStore.build_enemies wants them.
func _board_enemies() -> Array:
	var list: Array = []
	for enemy in main._enemies:
		if not main._is_alive(enemy):
			continue
		var entry := _entry_of(enemy)
		list.append({"data": enemy.base_data, "position": enemy.global_position - main.board.board_rect.position,
				"upgrade": enemy.upgrade_state, "finish": enemy.finish, "equipment": enemy.equipment, "boost": entry.get("boost", {})})
	return list


func _save_encounter() -> void:
	var form := SandboxSetup.form
	var name: String = form.name.strip_edges()
	if name == "":
		_result_note = "Give the encounter a name first."
		_show_tab("Fights")
		return
	var figures := _board_enemies()
	if figures.is_empty():
		_result_note = "There are no enemy figures on the board."
		_show_tab("Fights")
		return
	var config := RunManager.config
	var base: EncounterData = EncounterStore.find_by_name(config, name)
	if base == null:
		base = SandboxSetup.edit_source
	var arena: ArenaData = SandboxSetup.arena if form.arena_fixed else null
	var encounter := EncounterStore.build(figures, {"name": name, "act": form.act, "pool": form.pool, "flicks": form.flicks,
			"enemy_first": form.enemy_first, "arena": arena}, base)
	var result := EncounterStore.save(config, encounter, form.pool)
	if not result.ok:
		_result_note = result.error
		_result_text = ""
	else:
		_result_note = ("Saved to %s and added to the %s pool." % [result.path, form.pool]) + (" " + result.error if result.error != "" else "")
		if result.where == "device":
			_result_note += " (A copy of the text is next to it as .txt.) It is in the game on this device; paste the text into Claude Code to add it to the repo."
		_result_text = result.text
		SandboxSetup.edit_source = encounter
	_show_tab("Fights")


func _copy_export() -> void:
	DisplayServer.clipboard_set(_result_text)
	_result_note = "Copied to the clipboard."
	_show_tab("Fights")


## Load encounter: its enemies become editable entries (drag, gear, delete) once the scene has spawned them.
func _load_for_edit(encounter: EncounterData) -> void:
	var form := SandboxSetup.form
	form.name = encounter.display_name
	form.act = encounter.acts[0] if not encounter.acts.is_empty() else 1
	var pool := EncounterStore.pool_of(RunManager.config, encounter)
	form.pool = pool if pool != "" else "regular"
	form.flicks = clampi(encounter.enemy_flicks_per_turn, 1, 5)
	form.enemy_first = encounter.enemy_goes_first
	form.arena_fixed = encounter.arena != null
	SandboxSetup.edit_source = encounter
	SandboxSetup.entries.clear()
	SandboxSetup.lineup_kind = "encounter"
	SandboxSetup.encounter = encounter
	SandboxSetup.boss = null
	SandboxSetup.pending_convert = true
	if encounter.arena != null:
		SandboxSetup.arena = encounter.arena
	_result_note = "Loaded %s for editing. Drag figures in Edit mode, change gear in the Figure menu, then Fights > Save (same name = Overwrite)." % encounter.display_name
	_result_text = ""
	fights_sub = "save"
	SandboxSetup.drawer = "fights"
	reload()


## The loaded encounter's live enemies are turned into plain entries so they can be edited and saved.
func _convert_loaded() -> void:
	SandboxSetup.pending_convert = false
	for enemy in main._enemies:
		if main._is_alive(enemy):
			SandboxSetup.entries.append({"data": enemy.base_data, "team": Figure.Team.ENEMY, "pos": enemy.global_position,
					"equipment": enemy.equipment, "finish": enemy.finish, "upgrade": enemy.upgrade_state,
					"boost": enemy.scale_factors.duplicate(true), "node": null})
	SandboxSetup.arena = RunManager.arena
	SandboxSetup.lineup_kind = "none"
	SandboxSetup.encounter = null
	reload.call_deferred()
