class_name TransfigureEffect
extends PowerEffect
## Tap an enemy: it turns into a random plain Common figure (no upgrades, finish or equipment), keeping its position, speed and
## side. Economy figures are never picked. Boss bodies, boss pieces and unique enemies cannot be targeted (the tap is refused and
## the power is kept).


func _init() -> void:
	target_mode = Target.ENEMY
	prompt = "Tap an enemy to transfigure it"


func target_problem(_main, figure, _first) -> String:
	if figure.data.unique_enemy:
		return "Unique enemies can't be transfigured"
	if figure.swap_immune() or figure.data.uneatable:
		return "Boss figures can't be transfigured"
	if figure.held:
		return "It is being held"
	return ""


## The Common, non-economy figures it can turn something into.
static func candidates() -> Array[FigureData]:
	var found: Array[FigureData] = []
	var registry := RunManager.config.registry
	for figure in registry.draftable:
		if figure.rarity == 0 and not registry.economy.has(figure):
			found.append(figure)
	return found


func apply(main, targets: Array) -> bool:
	var figure: Figure = targets[0]
	var problem := target_problem(main, figure, null)
	if problem != "":
		main.notice(problem)
		return false
	var options := candidates()
	if options.is_empty():
		main.notice("Nothing to turn it into")
		return false
	var choice: FigureData = options.pick_random()
	if options.size() > 1:  # (a different figure when there is a choice)
		while choice == figure.data:
			choice = options.pick_random()
	main.transfigure(figure, choice)
	return true
