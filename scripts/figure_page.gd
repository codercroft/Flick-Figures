class_name FigurePage
extends VBoxContainer
## One figure's Compendium page: picture, rarity, the empty 3D viewer slot (FigureInspector), the ability
## description, key stats, its figure-specific upgrade and the player's personal stats from the run history.
## `show_figure(data)` fills it; the Compendium screen adds the Back button.


func show_figure(data: FigureData) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	add_theme_constant_override("separation", 12)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 20)
	add_child(header)
	var badge := FigureBadge.new()
	badge.data = data
	badge.custom_minimum_size = Vector2(190.0, 190.0)
	header.add_child(badge)
	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	header.add_child(names)
	names.add_child(_label(data.display_name, 56, UiStyle.INK))
	names.add_child(_label(data.rarity_name(), 38, data.rarity_color()))

	var inspector := FigureInspector.new()  # (the slot for a future 3D viewer)
	add_child(inspector)
	inspector.show_figure(data)
	var demo := DemoView.new()  # a looping live demo, with buttons to preview an upgrade path
	demo.show_preview_buttons = true
	add_child(demo)
	demo.show_figure(data)

	add_child(_label("Ability", 38, UiStyle.INK))
	add_child(_label(data.description if data.description != "" else "No special ability.", 32, UiStyle.INK_SOFT))

	add_child(_label("Stats", 38, UiStyle.INK))
	var lines: Array[String] = [
		"Size (radius): %s" % _number(data.radius),
		"Mass: %s" % _number(data.mass),
		"Flick power: x%s" % _number(data.flick_power_multiplier),
		"Knockback dealt: x%s" % _number(knockback_dealt(data)),
		"Knockback taken: x%s" % _number(data.knockback_taken_multiplier),
		"Bounce: %s" % _number(data.bounce),
	]
	lines.append_array(knockback_lines(data, ["knockback_dealt"]))
	for line in lines:
		add_child(_label(line, 32, UiStyle.INK_SOFT))

	add_child(_label("Upgrades", 38, UiStyle.INK))
	if RunManager.tree_for(data) == null:
		add_child(_label("No upgrades for this figure.", 32, UiStyle.INK_SOFT))
	else:
		var view := UpgradeTreeView.new()
		add_child(view)
		view.setup(data, Vector2i(-1, 0))  # (everything shows as available / locked: tap a box to read it)
		var wild: Array[String] = []  # upgrades of this figure the Wild Card event can give to other figures
		for i in WildCard.count():
			if WildCard.source_figure(i + 1) == data:
				wild.append(WildCard.upgrade(i + 1).display_name)
		if not wild.is_empty():
			add_child(_label("Wild Card pool: %s" % ", ".join(wild), 28, UiStyle.INK_SOFT))

	if data.ability != null and "hype_rate" in data.ability and RunManager.in_run_screen():  # Scaler: its growth in the current run
		var growth_lines: Array[String] = []
		for slot in RunManager.deck.size():
			if RunManager.deck[slot] == data:
				var text := RunManager.growth_text(RunManager.scaler_growth(slot))
				growth_lines.append("Your Scaler #%d: %s" % [growth_lines.size() + 1, text if text != "" else "no kills yet"])
		if not growth_lines.is_empty():
			add_child(_label("Growth this run", 38, UiStyle.INK))
			for line in growth_lines:
				add_child(_label(line, 32, UiStyle.INK_SOFT))
		if RunManager.team_bonus_text() != "":
			add_child(_label(RunManager.team_bonus_text(), 32, UiStyle.INK_SOFT))
	if RunManager.in_run_screen() and (data.greed_factor > 0.0 or (data.ability != null and "deaths_needed" in data.ability)):
		var progress_lines: Array[String] = []  # Upgradler's counters, Greedy Gus' Greed level
		for slot in RunManager.deck.size():
			if RunManager.deck[slot] == data:
				progress_lines.append("Your %s #%d: %s" % [data.display_name, progress_lines.size() + 1, RunManager.slot_progress_text(slot)])
		if not progress_lines.is_empty():
			add_child(_label("This run", 38, UiStyle.INK))
			for line in progress_lines:
				add_child(_label(line, 32, UiStyle.INK_SOFT))
	add_child(_label("Your stats", 38, UiStyle.INK))
	var stats := RunHistory.stats_for(data)
	add_child(_label("Times picked: %d" % stats.picked, 32, UiStyle.INK_SOFT))
	add_child(_label("In the final deck: %d runs" % stats.in_deck, 32, UiStyle.INK_SOFT))
	var rate := "no finished run with it yet" if stats.win_rate < 0.0 else "%d%% (%d of %d)" % [roundi(stats.win_rate * 100.0), stats.wins, stats.in_deck]
	add_child(_label("Win rate with it: %s" % rate, 32, UiStyle.INK_SOFT))


## Every knockback modifier the figure's ability has, read from its exported numbers whose name mentions knockback
## (e.g. "Enemy knockback multiplier: x2" for Powerhouse), so new abilities show up without editing this page.
## The plain "knockback dealt" multiplier shown for EVERY figure: 1 unless its ability has a `knockback_dealt` number (Splitter's Mini).
static func knockback_dealt(data: FigureData) -> float:
	if data.ability != null and "knockback_dealt" in data.ability:
		return float(data.ability.get("knockback_dealt"))
	return 1.0


static func knockback_lines(data: FigureData, skip: Array = []) -> Array[String]:
	var lines: Array[String] = []
	if data.ability == null:
		return lines
	for property in data.ability.get_property_list():
		var name: String = property.name
		if skip.has(name) or not name.contains("knockback") or not (property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE) or not (property.usage & PROPERTY_USAGE_EDITOR):
			continue
		var value = data.ability.get(name)
		if not (value is float or value is int) or is_equal_approx(float(value), 1.0 if name.ends_with("multiplier") else 0.0):
			continue
		var shown := "x%s" % str(snappedf(float(value), 0.01)) if name.ends_with("multiplier") or name.ends_with("ratio") \
				else ("+%d%%" % roundi(float(value) * 100.0) if name.ends_with("bonus") else str(snappedf(float(value), 0.01)))
		var words := name.replace("_", " ")
		lines.append("%s: %s" % [words.left(1).to_upper() + words.substr(1), shown])
	return lines


func _label(text: String, size: int, color: Color) -> Label:
	return NameFit.label(text, size, color, 560.0)


func _number(value: float) -> String:
	return str(snappedf(value, 0.01))
