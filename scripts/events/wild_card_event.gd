class_name WildCardEvent
extends EventScreen
## Wild Card (any act): pick one of your figures; it gets ONE random upgrade from the pool of every figure's upgrades that
## work on another figure (`WildCard.ENTRIES`). It is shown as a third one-box path on the figure's upgrade tree and does
## not use its normal upgrade slots. A figure holds one Wild Card at most. You can leave without picking.

## Seconds of "shuffling" before the rolled upgrade is shown.
@export var reveal_seconds := 0.8


func start() -> void:
	frame.clear()
	frame.title.text = "Wild Card"
	frame.subtitle.text = "Pick a figure: it gets one random upgrade from ANY figure's tree, as an extra path (its normal upgrades stay open)."
	for slot in RunManager.deck.size():
		var figure: FigureData = RunManager.deck[slot]
		var held := RunManager.state_wild(RunManager.deck_upgrade[slot]) > 0
		var text := "%s (%s)" % [figure.display_name, figure.rarity_name()]
		text += "\nAlready holds a Wild Card" if held else "\n" + RunManager.upgrade_summary(slot)
		add_card(text, figure, 150.0, _pick.bind(slot), held)
	frame.add_action("Leave", leave)


func _pick(slot: int) -> void:
	var id := RunManager.give_wild_card(slot)
	frame.clear()
	if id <= 0:
		show_result("Nothing happened.")
		return
	frame.title.text = "Wild Card"
	frame.subtitle.text = "Shuffling..."
	await get_tree().create_timer(reveal_seconds).timeout
	var upgrade := WildCard.upgrade(id)
	var source := WildCard.source_figure(id)
	frame.title.text = upgrade.display_name
	frame.subtitle.text = "%s now holds %s, from %s.\n%s" % [RunManager.deck[slot].display_name, upgrade.display_name,
			source.display_name if source != null else "another figure", upgrade.description]
	add_card("%s\n(%s)" % [upgrade.display_name, source.display_name if source != null else ""], source, 150.0, leave)
	frame.add_action("Continue", leave)
