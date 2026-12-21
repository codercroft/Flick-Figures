extends MenuScreen
## The Compendium: a grid of every figure, grouped by rarity. A figure is unlocked once the player has met it
## in any way (offered in a draft or shop, owned, or faced as an enemy: RunHistory.mark_seen); locked ones are
## a dark silhouette with "???". Tap an unlocked figure for its page (FigurePage).

const COLUMNS := 3
const CELL_SIZE := Vector2(320.0, 330.0)

var _page := FigurePage.new()
var _tab := "figures"  # figures | relics | equipment | powers | finishes
const TABS := {"figures": "Figures", "relics": "Relics", "equipment": "Equipment", "powers": "Powers", "finishes": "Finishes", "bosses": "Bosses"}


func build() -> void:
	_show_grid()


func _show_grid() -> void:
	title.text = "Compendium"
	clear_content()
	clear_actions()
	_add_tabs()
	if _tab == "bosses":
		_show_bosses()
		add_action("Back", go_to_menu)
		return
	if _tab != "figures":
		_show_items()
		add_action("Back", go_to_menu)
		return
	var figures := _all_figures()
	var unlocked := 0
	for figure in figures:
		if RunHistory.is_seen(figure):
			unlocked += 1
	add_text("%d of %d figures discovered" % [unlocked, figures.size()], 32, UiStyle.INK_SOFT)
	for rarity in 3:
		var group: Array[FigureData] = []
		for figure in figures:
			if figure.rarity == rarity:
				group.append(figure)
		if group.is_empty():
			continue
		group.sort_custom(func(a: FigureData, b: FigureData): return a.display_name < b.display_name)
		add_heading(group[0].rarity_name(), 40)
		var grid := GridContainer.new()
		grid.columns = COLUMNS
		grid.add_theme_constant_override("h_separation", 14)
		grid.add_theme_constant_override("v_separation", 14)
		content.add_child(grid)
		for figure in group:
			grid.add_child(_cell(figure))
	var elites: Array[EncounterData] = RunManager.config.elite_encounters.duplicate()
	if not elites.is_empty():
		elites.sort_custom(func(x: EncounterData, y: EncounterData): return (x.acts[0] if not x.acts.is_empty() else 9) < (y.acts[0] if not y.acts.is_empty() else 9) \
				or ((x.acts[0] if not x.acts.is_empty() else 9) == (y.acts[0] if not y.acts.is_empty() else 9) and x.display_name < y.display_name))
		var met_elites := 0
		for elite in elites:
			if RunHistory.is_elite_seen(elite):
				met_elites += 1
		add_heading("Elites (%d of %d met)" % [met_elites, elites.size()], 40).add_theme_color_override("font_color", UiStyle.INK)
		var elite_grid := GridContainer.new()
		elite_grid.columns = COLUMNS
		elite_grid.add_theme_constant_override("h_separation", 14)
		elite_grid.add_theme_constant_override("v_separation", 14)
		content.add_child(elite_grid)
		for elite in elites:
			elite_grid.add_child(_elite_cell(elite))
	var stranger := load("res://resources/figures/hat_man.tres") as FigureData
	if stranger != null:  # the Stranger: met through the act 2 event (RunHistory.mark_seen)
		add_heading("Stranger (%s)" % ("met" if RunHistory.is_seen(stranger) else "not met"), 40).add_theme_color_override("font_color", UiStyle.INK)
		var stranger_grid := GridContainer.new()
		stranger_grid.columns = COLUMNS
		content.add_child(stranger_grid)
		stranger_grid.add_child(_cell(stranger))
	add_action("Back", go_to_menu)


## The Bosses tab: every boss (a dark silhouette until met); tap one for its Boss Info page.
func _show_bosses() -> void:
	var bosses: Array[BossData] = RunManager.config.registry.bosses
	if not bosses.is_empty():
		var met := 0
		for boss in bosses:
			if RunHistory.is_boss_seen(boss):
				met += 1
		add_text("%d of %d bosses met" % [met, bosses.size()], 32, UiStyle.INK_SOFT)
		var boss_grid := GridContainer.new()
		boss_grid.columns = COLUMNS
		boss_grid.add_theme_constant_override("h_separation", 14)
		boss_grid.add_theme_constant_override("v_separation", 14)
		content.add_child(boss_grid)
		for boss in bosses:
			boss_grid.add_child(_boss_cell(boss))


## The row of tab buttons at the top (Figures, Relics, Equipment, Powers, Finishes).
func _add_tabs() -> void:
	var row := GridContainer.new()
	row.columns = 3
	row.add_theme_constant_override("h_separation", 10)
	row.add_theme_constant_override("v_separation", 10)
	content.add_child(row)
	for key in TABS:
		var button := Button.new()
		button.text = TABS[key]
		button.theme_type_variation = &"" if key == _tab else &"SecondaryButton"
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(0.0, 84.0)
		button.add_theme_font_size_override("font_size", 32)
		button.pressed.connect(_set_tab.bind(key))
		row.add_child(button)


func _set_tab(key: String) -> void:
	_tab = key
	_show_grid()


## One of the item tabs: every entry with its icon, name, rarity and description (a dark silhouette until seen in a run).
func _show_items() -> void:
	var config: RunConfig = RunManager.config
	var items: Array = []
	match _tab:
		"relics":
			items = config.relic_pool.duplicate()
		"equipment":
			items = config.equipment_pool.duplicate()
		"powers":
			items = config.power_pool.duplicate()
		"finishes":
			items = config.finish_pool.duplicate()
	var found := 0
	for item in items:
		if RunHistory.is_item_seen(item):
			found += 1
	add_text("%d of %d discovered" % [found, items.size()], 32, UiStyle.INK_SOFT)
	var has_rarity := _tab == "relics" or _tab == "equipment"
	if has_rarity:  # grouped by rarity, then by name
		items.sort_custom(func(a, b): return a.rarity < b.rarity or (a.rarity == b.rarity and a.display_name < b.display_name))
	else:
		items.sort_custom(func(a, b): return a.display_name < b.display_name)
	var last_rarity := -1
	for item in items:
		if has_rarity and item.rarity != last_rarity:
			last_rarity = item.rarity
			var rarity_name: String = item.rarity_name()
			add_heading(rarity_name, 40)
		content.add_child(_item_row(item, RunHistory.is_item_seen(item)))


func _item_row(item: Resource, seen: bool) -> Control:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := StyleBoxFlat.new()
	box.bg_color = UiStyle.CARD if seen else UiStyle.SHADE
	box.set_corner_radius_all(10)
	box.set_border_width_all(4)
	box.border_color = UiStyle.INK if seen else UiStyle.GREY
	box.set_content_margin_all(14)
	panel.add_theme_stylebox_override("panel", box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	panel.add_child(row)
	if _tab == "equipment" and seen:  # equipment shows its animated picture on the dark square
		row.add_child(EquipmentIcon.make(item, 110.0))
	else:
		row.add_child(_item_icon(item, seen))
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(text)
	var title_text: String = item.display_name if seen else "???"
	if seen and (_tab == "relics" or _tab == "equipment"):
		title_text += " (%s)" % item.rarity_name()
	text.add_child(_boss_label(title_text, 36, UiStyle.INK if seen else UiStyle.GREY))
	text.add_child(_boss_label(item.description if seen else "Not found yet. Meet it in a run to unlock it.", 28, UiStyle.INK_SOFT if seen else UiStyle.GREY))
	return panel


func _elite_cell(elite: EncounterData) -> Button:
	var seen := RunHistory.is_elite_seen(elite)
	var button := _cell(elite.badge_figure(), seen, UiStyle.INK, elite.display_name)
	if seen:
		button.pressed.connect(_show_elite_page.bind(elite))
	return button


## An elite's page: picture, name, act, what the fight is and its figures' own ability text.
func _show_elite_page(elite: EncounterData) -> void:
	title.text = "Compendium"
	clear_content()
	clear_actions()
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(column)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 20)
	column.add_child(header)
	var badge := FigureBadge.new()
	badge.data = elite.badge_figure()
	badge.custom_minimum_size = Vector2(190.0, 190.0)
	header.add_child(badge)
	var names := VBoxContainer.new()
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(names)
	names.add_child(_boss_label(elite.display_name, 56, UiStyle.INK))
	names.add_child(_boss_label("Elite, act %s" % ", ".join(elite.acts.map(func(a): return str(a))), 38, UiStyle.INK))
	column.add_child(_boss_label("The fight", 38, UiStyle.INK))
	var text := elite.description
	if text == "":
		var listed_names: Array[String] = []
		for entry in elite.enemies:
			if entry.figure != null:
				listed_names.append(("%dx " % entry.count if entry.count > 1 else "") + entry.figure.display_name)
		text = "Enemies: " + ", ".join(listed_names) + "."
	column.add_child(_boss_label(text, 32, UiStyle.INK_SOFT))
	var abilities: Array[String] = []
	for entry in elite.enemies:
		if entry.figure != null and entry.figure.description != "" and not abilities.has(entry.figure.description):
			abilities.append(entry.figure.description)
	if not abilities.is_empty():
		column.add_child(_boss_label("Figures", 38, UiStyle.INK))
		for line in abilities:
			column.add_child(_boss_label(line, 32, UiStyle.INK_SOFT))
	scroll.scroll_vertical = 0
	add_action("Back", _show_grid)


func _boss_cell(boss: BossData) -> Button:
	var seen := RunHistory.is_boss_seen(boss)
	var button := _cell(boss.badge_figure(), seen, UiStyle.INK, boss.display_name)
	if seen:
		button.pressed.connect(_show_boss_page.bind(boss))
	return button


## A boss's page: picture, name, what the fight is, and the bodies' own ability text.
func _show_boss_page(boss: BossData) -> void:
	title.text = "Compendium"
	clear_content()
	clear_actions()
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(column)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 20)
	column.add_child(header)
	var badge := FigureBadge.new()
	badge.data = boss.badge_figure()
	badge.custom_minimum_size = Vector2(190.0, 190.0)
	header.add_child(badge)
	var names := VBoxContainer.new()
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(names)
	names.add_child(_boss_label(boss.display_name, 56, UiStyle.INK))
	names.add_child(_boss_label("Boss", 38, UiStyle.INK))
	column.add_child(_boss_label(boss.description, 32, UiStyle.INK_SOFT))
	column.add_child(BossInfoView.make(boss, "always"))
	var listed: Array[String] = []
	for body in boss.enemies:
		if body.description != "" and not listed.has(body.description):
			listed.append(body.description)
	if not listed.is_empty():
		column.add_child(_boss_label("Bodies", 38, UiStyle.INK))
		for text in listed:
			column.add_child(_boss_label(text, 32, UiStyle.INK_SOFT))
	scroll.scroll_vertical = 0
	add_action("Back", _show_grid)


## The tile of a relic, power or finish (or a locked item) in the Compendium list.
func _item_icon(item, seen: bool) -> ItemIcon:
	var icon := ItemIcon.new()
	icon.locked = not seen
	match _tab:
		"relics":
			icon.color = item.rarity_color()
			icon.glyph = UiIcons.relic_glyph(item.display_name)
			icon.label = item.label
			icon.border = item.rarity_color()
		"equipment":
			icon.color = item.rarity_color()
			icon.label = item.label
			icon.border = item.rarity_color()
		"powers":
			icon.color = item.color
			icon.label = item.display_name.left(2).to_upper()
			icon.square = true
		_:
			icon.color = item.color
			icon.label = item.display_name.left(1).to_upper()
	return icon


func _boss_label(text: String, size: int, color: Color) -> Label:
	return NameFit.label(text, size, color)


func _cell(figure: FigureData, seen := RunHistory.is_seen(figure), border := Color.WHITE, label := "") -> Button:
	var button := Button.new()
	button.custom_minimum_size = CELL_SIZE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var box := StyleBoxFlat.new()
		box.bg_color = UiStyle.CARD if seen else UiStyle.SHADE
		box.set_corner_radius_all(10)
		box.set_border_width_all(4)
		box.border_color = UiStyle.INK if seen else UiStyle.GREY
		button.add_theme_stylebox_override(state, box)
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(column)
	var badge := FigureBadge.new()
	badge.data = figure
	badge.locked = not seen
	badge.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(badge)
	var name_label := Label.new()
	NameFit.apply(name_label, (label if label != "" else figure.display_name) if seen else "???", 30, CELL_SIZE.x - 40.0, 100.0)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.add_theme_color_override("font_color", UiStyle.INK if seen else UiStyle.GREY)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(name_label)
	if seen:
		if label == "":
			button.pressed.connect(_show_page.bind(figure))
	else:
		button.focus_mode = Control.FOCUS_NONE
	return button


func _show_page(figure: FigureData) -> void:
	title.text = "Compendium"
	clear_content()
	clear_actions()
	_page = FigurePage.new()
	content.add_child(_page)
	_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page.show_figure(figure)
	scroll.scroll_vertical = 0
	add_action("Back", _show_grid)


## Every figure a player can meet: the Grunt and the draftable ones.
func _all_figures() -> Array[FigureData]:
	var registry: FigureRegistry = RunManager.config.registry
	var list: Array[FigureData] = []
	for figure in registry.grunts:
		list.append(figure)
	for figure in registry.draftable + registry.secret:
		if not list.has(figure):
			list.append(figure)
	return list
