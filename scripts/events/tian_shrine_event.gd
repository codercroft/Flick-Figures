class_name TianShrineEvent
extends EventScreen
## SHRINE TO TIAN TIAN (any act): sacrifice figures, powers and equipment to fill a meter that lives in the player profile
## (TianShrine, between runs). What you add is PENDING (RunManager.shrine_pending, striped in the meter) until you win this act;
## then it locks. When the LOCKED meter is full, the next visit awakens a base Tian Tian (new deck slot) and the meter resets.
## The meter is shown only here. Values per sacrifice: MinigameConfig "Shrine to Tian Tian". Grunts and Tian himself cannot be sacrificed.

var _sacrificed := false  # at least one offering this visit (the exit button then reads Continue)
var _last_gain := 0


func _cfg() -> MinigameConfig:
	return RunManager.config.minigames if RunManager.config.minigames != null else MinigameConfig.new()


## Meter points a figure is worth (0 = cannot be sacrificed).
static func figure_value(figure: FigureData, cfg: MinigameConfig) -> int:
	if figure == null or figure == RunManager.config.starting_figure or RunManager.config.registry.secret.has(figure):
		return 0
	return [cfg.shrine_common, cfg.shrine_uncommon, cfg.shrine_rare][clampi(figure.rarity, 0, 2)]


## Room left on the meter (locked + pending never passes the full mark).
func room() -> int:
	return maxi(_cfg().shrine_full - TianShrine.locked() - RunManager.shrine_pending, 0)


func _add(points: int) -> void:
	_last_gain = mini(points, room())
	RunManager.shrine_pending += _last_gain
	_sacrificed = true
	AudioManager.play_confirm()


## A NEW meter every time: frame.clear() frees everything in the content, so a reused node would be dead.
func _show_meter() -> void:
	var meter := ShrineMeter.new()
	meter.set_values(TianShrine.locked(), RunManager.shrine_pending)
	frame.content.add_child(meter)


## After an offering: what it was worth, the updated meter, then back to the main screen.
func _result() -> void:
	frame.clear()
	frame.title.text = "The shrine glows"
	frame.subtitle.text = "+%d%% - the shrine glows." % _last_gain
	_show_meter()
	frame.add_action("OK", _main)


func start() -> void:
	if TianShrine.is_full():
		_awaken()
		return
	_main()


func _main() -> void:
	frame.clear()
	frame.title.text = "Shrine to Tian Tian"
	var full := room() == 0
	frame.subtitle.text = "The shrine is full - win the act to awaken it." if full else "Offer figures, powers or equipment. Offerings count only once you win this act."
	_show_meter()
	add_card("Sacrifice a figure", null, 110.0, _figures, full)
	add_card("Sacrifice a power", null, 110.0, _powers, full)
	add_card("Sacrifice equipment", null, 110.0, _equipment, full)
	frame.add_action("Continue" if _sacrificed else "Leave", leave)  # (always a way out, also when the meter is full)


func _figures() -> void:
	frame.clear()
	frame.title.text = "Which figure?"
	frame.subtitle.text = "It becomes a Grunt. Its equipment goes to storage; finish and upgrades are lost."
	_show_meter()
	var cfg := _cfg()
	for slot in RunManager.deck.size():
		var figure: FigureData = RunManager.deck[slot]
		var value := figure_value(figure, cfg)
		if value > 0:
			add_card("%s (%s)  +%d%%\n%s" % [figure.display_name, figure.rarity_name(), value, RunManager.upgrade_summary(slot)], figure, 150.0, _confirm_figure.bind(slot))
	frame.add_action("Back", _main)


func _confirm_figure(slot: int) -> void:
	frame.clear()
	var figure: FigureData = RunManager.deck[slot]
	frame.title.text = "Sacrifice %s?" % figure.display_name
	frame.subtitle.text = "Sacrifice %s? It will be replaced by a Grunt (+%d%%)." % [figure.display_name, figure_value(figure, _cfg())]
	frame.add_action("Sacrifice", sacrifice_figure.bind(slot))
	frame.add_action("Back", _figures)


## Replaces the figure with a Grunt (equipment to storage) and adds its points.
func sacrifice_figure(slot: int) -> void:
	var value := figure_value(RunManager.deck[slot], _cfg())
	if value <= 0:
		return
	Analytics.shrine("figure", Analytics.resource_id(RunManager.deck[slot]))
	RunManager.replace_figure(slot, RunManager.config.starting_figure)
	_add(value)
	_result()


func _powers() -> void:
	frame.clear()
	frame.title.text = "Which power?"
	frame.subtitle.text = "Each is worth +%d%%." % _cfg().shrine_power
	_show_meter()
	for i in RunManager.powers.size():
		var power: PowerData = RunManager.powers[i]
		if power != null:
			add_card("%s  +%d%%\n%s" % [power.display_name, _cfg().shrine_power, power.description], null, 130.0, sacrifice_power.bind(i))
	frame.add_action("Back", _main)


func sacrifice_power(slot: int) -> void:
	if slot < 0 or slot >= RunManager.powers.size() or RunManager.powers[slot] == null:
		return
	Analytics.shrine("power", Analytics.resource_id(RunManager.powers[slot]))
	RunManager.use_power(slot)
	_add(_cfg().shrine_power)
	_result()


## Every equipment item that can go: [{item, slot (-1 = storage), second}].
func equipment_choices() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for item in RunManager.equipment_inventory:
		list.append({"item": item, "slot": -1, "second": false})
	for slot in RunManager.deck.size():
		if RunManager.is_locked(slot):
			continue  # (permanently attached)
		if RunManager.deck_equipment[slot] != null:
			list.append({"item": RunManager.deck_equipment[slot], "slot": slot, "second": false})
		if RunManager.deck_equipment2[slot] != null:
			list.append({"item": RunManager.deck_equipment2[slot], "slot": slot, "second": true})
	return list


func _equipment() -> void:
	frame.clear()
	frame.title.text = "Which item?"
	frame.subtitle.text = "Worn or stored. Each is worth +%d%%." % _cfg().shrine_equipment
	_show_meter()
	for choice in equipment_choices():
		var item: EquipmentData = choice.item
		var where := "stored" if choice.slot < 0 else "on %s" % RunManager.deck[choice.slot].display_name
		add_card("%s (%s)  +%d%%" % [item.display_name, where, _cfg().shrine_equipment], null, 120.0, sacrifice_equipment.bind(choice), false, 30, item)
	frame.add_action("Back", _main)


func sacrifice_equipment(choice: Dictionary) -> void:
	var item: EquipmentData = choice.item
	var slot: int = choice.slot
	Analytics.shrine("equipment", Analytics.resource_id(item))
	if slot < 0:
		var index := RunManager.equipment_inventory.find(item)
		if index < 0:
			return
		RunManager.equipment_inventory.remove_at(index)
	elif choice.second:
		if RunManager.deck_equipment2[slot] != item:
			return
		RunManager.deck_equipment2[slot] = null
	else:
		if RunManager.deck_equipment[slot] != item:
			return
		RunManager.deck_equipment[slot] = null
	_add(_cfg().shrine_equipment)
	_result()


## The meter was full: the reward, then the meter starts over.
func _awaken() -> void:
	frame.clear()
	var tian: FigureData = RunManager.config.registry.secret[0] if not RunManager.config.registry.secret.is_empty() else null
	TianShrine.take_full()
	if tian != null:
		RunManager.add_deck_slot()
		RunManager.replace_figure(RunManager.deck.size() - 1, tian)
	AudioManager.play_fanfare()
	frame.title.text = "Tian Tian awakens!"
	frame.subtitle.text = "The shrine's power is spent. He joins your team (a new slot). The meter starts over."
	frame.content.add_child(ShrineReveal.new())
	if tian != null:
		add_card("%s (%s)" % [tian.display_name, tian.rarity_name()], tian, 150.0, leave)
	frame.add_action("Continue", leave)
