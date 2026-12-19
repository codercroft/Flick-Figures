class_name TradeInEvent
extends EventScreen
## Trade-in (act 2): give up ONE deck slot for good (your team size, Extra Pocket included, goes down by 1 for the rest of the
## run) and get `MinigameConfig.trade_in_upgrades` (3) Upgrade steps that you place yourself (all on one figure or spread out;
## the normal path rules apply). Because every slot always holds a figure, you first choose the figure to let go (its
## equipment goes to storage, its finish and upgrades are lost). Not offered at `trade_in_min_deck` (3) figures or fewer.


func _cfg() -> MinigameConfig:
	return RunManager.config.minigames if RunManager.config.minigames != null else MinigameConfig.new()


func start() -> void:
	frame.clear()
	var cfg := _cfg()
	frame.title.text = "Trade-in"
	var allowed: bool = RunManager.deck.size() > cfg.trade_in_min_deck
	frame.subtitle.text = "A dealer offers to buy a place on your team: give up one slot (your team stays one smaller for the rest of the run) for %d Upgrades." % cfg.trade_in_upgrades
	if not allowed:
		frame.subtitle.text = "A dealer offers upgrades for a team slot, but your team is already down to %d." % cfg.trade_in_min_deck
	add_card("Trade a slot for %d Upgrades" % cfg.trade_in_upgrades, null, 130.0, _choose_figure, not allowed)
	frame.add_action("Leave", leave)


func _choose_figure() -> void:
	frame.clear()
	frame.title.text = "Who goes?"
	frame.subtitle.text = "Pick the figure to let go. Its equipment goes back to storage."
	for slot in RunManager.deck.size():
		var figure: FigureData = RunManager.deck[slot]
		add_card("%s (%s)\n%s" % [figure.display_name, figure.rarity_name(), RunManager.upgrade_summary(slot)], figure, 150.0, _give_up.bind(slot))
	frame.add_action("Back", start)


func _give_up(slot: int) -> void:
	var cfg := _cfg()
	if RunManager.deck.size() <= cfg.trade_in_min_deck:
		return
	var name: String = RunManager.deck[slot].display_name
	if not RunManager.remove_deck_slot(slot):
		return
	for i in cfg.trade_in_upgrades:
		follow_up_steps.append({"kind": "upgrade"})
	show_result("%s leaves the team (%d figures now). Choose %d Upgrades next." % [name, RunManager.deck.size(), cfg.trade_in_upgrades])
