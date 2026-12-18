extends MenuScreen
## Run History: the stats (overall and per figure, sortable, top figures at a glance) and the list of past
## runs, newest first. Tap a run to expand its details.

const TOP_COUNT := 5

var _sort := "picked"  # "picked" or "win_rate"
var _show_all := false
var _expanded := {}  # run index -> true


func build() -> void:
	title.text = "Run History"
	add_action("Back", go_to_menu)
	_rebuild()


func _rebuild() -> void:
	var offset := scroll.scroll_vertical
	clear_content()
	_build_stats()
	_build_runs()
	_restore_scroll.call_deferred(offset)


func _restore_scroll(offset: int) -> void:
	scroll.scroll_vertical = offset


func _build_stats() -> void:
	var overall := RunHistory.overall_stats()
	add_heading("Stats")
	if overall.runs == 0:
		add_text("No finished runs yet. Win or lose a run and it shows up here.", 32, UiStyle.INK_SOFT)
		return
	add_text("Runs played: %d     Wins: %d     Win rate: %d%%\nFurthest act reached: %d of %d" % [
			overall.runs, overall.wins, roundi(overall.win_rate * 100.0), overall.furthest_act, RunManager.config.acts], 32)
	var by_level := RunHistory.ascension_stats()
	if by_level.size() > 1 or (by_level.size() == 1 and by_level[0].level > 0):
		add_heading("Ascension", 36)
		for record in by_level:
			add_text("%s: %d won of %d (%d%%)" % [record.label, record.wins, record.runs, roundi(100.0 * record.wins / record.runs)], 30)
	add_heading("Figures", 36)
	var sort_row := HBoxContainer.new()
	sort_row.add_theme_constant_override("separation", 12)
	content.add_child(sort_row)
	sort_row.add_child(_sort_button("Most picked", "picked"))
	sort_row.add_child(_sort_button("Win rate", "win_rate"))
	var ranked := RunHistory.ranked_figures(_sort)
	var shown := ranked.size() if _show_all else mini(TOP_COUNT, ranked.size())
	for i in shown:
		var record: Dictionary = ranked[i]
		var rate := "-" if record.win_rate < 0.0 else "%d%% (%d/%d)" % [roundi(record.win_rate * 100.0), record.wins, record.in_deck]
		add_text("%d. %s\n     picked %d  |  in final deck %d  |  win rate %s" % [i + 1, record.name, record.picked, record.in_deck, rate], 30)
	if ranked.size() > TOP_COUNT:
		var toggle := Button.new()
		toggle.text = "Show fewer" if _show_all else "Show all %d figures" % ranked.size()
		toggle.custom_minimum_size = Vector2(0.0, 80.0)
		toggle.add_theme_font_size_override("font_size", 32)
		toggle.pressed.connect(func():
			_show_all = not _show_all
			_rebuild())
		content.add_child(toggle)


func _sort_button(text: String, key: String) -> Button:
	var button := Button.new()
	button.text = text
	button.toggle_mode = true
	button.button_pressed = _sort == key
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = Vector2(0.0, 80.0)
	button.add_theme_font_size_override("font_size", 32)
	button.pressed.connect(func():
		_sort = key
		_rebuild())
	return button


func _build_runs() -> void:
	var runs := RunHistory.runs()
	if runs.is_empty():
		return
	add_heading("Runs")
	for i in runs.size():
		var entry: Dictionary = runs[i]
		var result := "WON" if entry.won else "LOST"
		var where := "all %d acts" % entry.acts if entry.won else "Act %d, %s" % [entry.act, entry.node]
		var header := Button.new()
		var level_text := RunHistory.ascension_label(entry, RunManager.config.ascension)
		header.text = "%s   %s%s\n%s" % [result, entry.date, "   " + level_text if level_text != "" else "", where]
		header.alignment = HORIZONTAL_ALIGNMENT_LEFT
		header.custom_minimum_size = Vector2(0.0, 110.0)
		header.add_theme_font_size_override("font_size", 32)
		header.add_theme_color_override("font_color", Color(0.5, 1.0, 0.6) if entry.won else Color(1.0, 0.6, 0.55))
		header.pressed.connect(func():
			_expanded[i] = not _expanded.get(i, false)
			_rebuild())
		content.add_child(header)
		if _expanded.get(i, false):
			_add_deck_pictures(entry)
			add_text(_details(entry), 28)
			var test := Button.new()
			test.text = "Test team in sandbox"
			test.custom_minimum_size = Vector2(0.0, 100.0)
			test.add_theme_font_size_override("font_size", 32)
			test.pressed.connect(func(): _test_team(entry))
			content.add_child(test)


## The final deck as pictures: each figure's real art with its equipment icon on the corner.
func _add_deck_pictures(entry: Dictionary) -> void:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	for slot in entry.deck:
		var data: FigureData = load(slot.figure) if ResourceLoader.exists(slot.figure) else null
		if data == null:
			continue
		var badge := FigureBadge.new()
		badge.data = data
		badge.item = _equipment_of(slot)
		badge.custom_minimum_size = Vector2(150.0, 150.0)
		flow.add_child(badge)
	content.add_child(flow)


## The equipment item a saved deck slot wore (by path, else by name), or null.
func _equipment_of(slot: Dictionary) -> EquipmentData:
	if slot.get("equipment_path", "") != "" and ResourceLoader.exists(slot.equipment_path):
		return load(slot.equipment_path)
	if slot.get("equipment", "") != "":
		for e in RunManager.config.equipment_pool:
			if e.display_name == slot.equipment:
				return e
	return null


func _details(entry: Dictionary) -> String:
	var lines: PackedStringArray = []
	if entry.boss != "":
		lines.append("Ended by: %s" % entry.boss)
	lines.append("Final deck:")
	for slot in entry.deck:
		var extras: PackedStringArray = []
		for key in ["finish", "upgrade", "equipment"]:
			if slot[key] != "":
				extras.append(slot[key])
		lines.append("  - %s%s" % [slot.name, " (%s)" % ", ".join(extras) if not extras.is_empty() else ""])
	lines.append("Relics: %s" % (", ".join(entry.relics) if not entry.relics.is_empty() else "none"))
	var picked: PackedStringArray = []
	for pick in entry.picked:
		picked.append(pick.name)
	lines.append("Figures picked: %s" % (", ".join(picked) if not picked.is_empty() else "none"))
	return "\n".join(lines)


## Opens the sandbox with this run's final team: every figure with its upgrade path and tier, equipment (both Two Handed items,
## permanent attachment), finish, Battle Hardened bonus and Scaler growth; the relics, the power slots, the Scaler team bonus,
## the Ascension level and the act. A banner in the sandbox says whether the copy is exact or partial (older history entries).
func _test_team(entry: Dictionary) -> void:
	var config := RunManager.config
	SandboxSetup.begin()
	SandboxSetup.ascension = int(entry.get("ascension", 0))
	SandboxSetup.act = clampi(int(entry.act) - 1, 0, config.acts - 1)
	var quality := RunHistory.copy_quality(entry)
	var deck_area := Rect2(90, 1360, 900, 300)  # (the Board's default deck strip)
	var count: int = entry.deck.size()
	for i in count:
		var slot: Dictionary = entry.deck[i]
		var data: FigureData = load(slot.figure) if ResourceLoader.exists(slot.figure) else null
		if data == null:
			continue
		var finish: FinishData = null
		var item: EquipmentData = null
		if slot.get("finish_path", "") != "" and ResourceLoader.exists(slot.finish_path):
			finish = load(slot.finish_path)
		elif slot.finish != "":
			for f in config.finish_pool:
				if f.display_name == slot.finish:
					finish = f
		if slot.get("equipment_path", "") != "" and ResourceLoader.exists(slot.equipment_path):
			item = load(slot.equipment_path)
		elif slot.equipment != "":
			for e in config.equipment_pool:
				if e.display_name == slot.equipment:
					item = e
		var item2: EquipmentData = null
		if slot.get("equipment2_path", "") != "" and ResourceLoader.exists(slot.equipment2_path):
			item2 = load(slot.equipment2_path)
		var state := RunManager.NO_UPGRADE
		if slot.has("upgrade_state"):
			state = Vector2i(int(slot.upgrade_state[0]), int(slot.upgrade_state[1]))
		var growth := RunManager.new_growth()
		if slot.get("growth", null) is Dictionary:
			var saved: Dictionary = slot.growth
			growth = {"kills": int(saved.get("kills", 0)), "power": float(saved.get("power", 1.0)),
					"mass": float(saved.get("mass", 0.0)), "knock": float(saved.get("knock", 0.0))}
		var pos := Vector2(deck_area.position.x + deck_area.size.x / count * (i + 0.5), deck_area.get_center().y)
		SandboxSetup.entries.append({"data": data, "team": Figure.Team.PLAYER, "pos": pos, "equipment": item, "equipment2": item2,
				"finish": finish, "upgrade": state, "node": null, "locked": bool(slot.get("locked", false)),
				"hardened": float(slot.get("hardened", 0.0)), "growth": growth})
	for relic in config.relic_pool:
		var held: bool = entry.get("relic_paths", []).has(relic.resource_path) or (not entry.has("relic_paths") and entry.relics.has(relic.display_name))
		if held:
			SandboxSetup.player_relics.append(relic)
	for path in entry.get("power_paths", []):
		SandboxSetup.player_powers.append(load(path) if path != "" and ResourceLoader.exists(path) else null)  # (empty slots stay empty)
	SandboxSetup.team_power_bonus = float(entry.get("team_power_bonus", 0.0))
	SandboxSetup.team_knock_bonus = float(entry.get("team_knock_bonus", 0.0))
	var detail := "%s, Act %d/%d" % ["Won" if entry.won else "Lost", int(entry.act), int(entry.get("acts", 3))]
	var level_text := RunHistory.ascension_label(entry, config.ascension)
	if level_text != "":
		detail += ", " + level_text
	var title := "RUN #%d TEAM - EXACT COPY" % int(entry.get("number", 0))
	match quality:
		"no_powers":
			title = "RUN #%d TEAM - PARTIAL COPY - saved before powers and growth were recorded" % int(entry.get("number", 0))
		"names":
			title = "RUN #%d TEAM - PARTIAL COPY - this run was saved before upgrades were recorded" % int(entry.get("number", 0))
	SandboxSetup.team_info = {"title": title, "detail": detail, "quality": quality}
	SandboxSetup.prepare()
	get_tree().change_scene_to_file(NodeScenes.COMBAT_SCENE)
