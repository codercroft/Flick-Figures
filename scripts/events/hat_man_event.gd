class_name HatManEvent
extends EventScreen
## The Hat Man (act 2 event): a stranger in a fedora. Take his $5, or meet him: from then on he is in every REGULAR fight for
## the rest of act 2 as an independent figure on neither side, and he joins you for act 3 (`RunManager.hat_man`).


func start() -> void:
	frame.clear()
	frame.title.text = "The Hat Man"
	frame.subtitle.text = "A stranger in a fedora stands by the road. He holds out a few coins and tips his hat."
	var money: int = (RunManager.config.minigames.hat_man_money if RunManager.config.minigames != null else 5)
	add_card("Take $%d" % money, null, 120.0, _take_money.bind(money))
	add_card("Meet the stranger", null, 120.0, _meet)
	frame.add_action("Leave", leave)


func _take_money(amount: int) -> void:
	RunManager.money += amount
	show_result("You take $%d. The stranger shrugs and walks on." % amount)


func _meet() -> void:
	RunManager.hat_man = RunManager.HAT_HOSTILE
	var data := load("res://resources/figures/hat_man.tres") as FigureData
	if data != null:
		RunHistory.mark_seen(data)
	show_result("He shakes your hand, grins, and wanders off. You have a feeling you will be seeing him again.")
