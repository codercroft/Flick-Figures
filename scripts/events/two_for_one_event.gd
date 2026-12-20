class_name TwoForOneEvent
extends EventScreen
## Two for One (act 2 only): trade in TWO of your figures (never Grunts) for two Grunts and one extra deck slot for the
## rest of the run (filled with a Grunt, like Extra Pocket). The two figures' equipment goes back to storage; their
## finishes, upgrades and Wild Cards are lost. Not offered with fewer than two non-Grunt figures.

var _picked: Array[int] = []


func _candidates() -> Array[int]:
	var slots: Array[int] = []
	for slot in RunManager.deck.size():
		if RunManager.deck[slot] != RunManager.config.starting_figure:
			slots.append(slot)
	return slots


func start() -> void:
	frame.clear()
	_picked.clear()
	frame.title.text = "Two for One"
	var allowed := _candidates().size() >= 2
	frame.subtitle.text = "Hand over two figures for two Grunts AND a bigger team (+1 deck slot, for the rest of the run)."
	if not allowed:
		frame.subtitle.text = "A dealer wants two of your figures, but you have fewer than two besides Grunts."
	add_card("Trade two figures", null, 130.0, _choose, not allowed)
	frame.add_action("Leave", leave)


func _choose() -> void:
	frame.clear()
	frame.title.text = "Pick two"
	frame.subtitle.text = "Tap two figures to hand over (%d/2)." % _picked.size()
	for slot in _candidates():
		var figure: FigureData = RunManager.deck[slot]
		var mark := "[X] " if _picked.has(slot) else ""
		add_card("%s%s (%s)\n%s" % [mark, figure.display_name, figure.rarity_name(), RunManager.upgrade_summary(slot)], figure, 150.0, _toggle.bind(slot))
	frame.add_action("Back", start)
	if _picked.size() == 2:
		frame.add_action("Next", _confirm)


func _toggle(slot: int) -> void:
	if _picked.has(slot):
		_picked.erase(slot)
	elif _picked.size() < 2:
		_picked.append(slot)
	_choose()


func _confirm() -> void:
	frame.clear()
	frame.title.text = "Are you sure?"
	var names := []
	var lost := 0
	for slot in _picked:
		names.append(RunManager.deck[slot].display_name)
		if RunManager.deck_finish[slot] != null or RunManager.state_total(RunManager.deck_upgrade[slot]) > 0 or RunManager.state_wild(RunManager.deck_upgrade[slot]) > 0:
			lost += 1
	frame.subtitle.text = "%s and %s become Grunts and you gain one more Grunt slot.\nTheir equipment goes to storage. Their finishes, upgrades and Wild Cards are LOST." % [names[0], names[1]]
	frame.add_action("Confirm", _do)
	frame.add_action("Back", _choose)


func _do() -> void:
	if _picked.size() != 2:
		return
	for slot in _picked:
		RunManager.replace_figure(slot, RunManager.config.starting_figure)
	RunManager.add_deck_slot()
	show_result("Two Grunts and a new slot: your team has %d figures now." % RunManager.deck.size())
