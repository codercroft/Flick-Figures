class_name EventScreen
extends Control
## Base class for event scenes. Gives you a ScreenFrame (`frame`: title, subtitle, scrolling cards in the
## middle, buttons at the bottom) and `leave()` / `show_result()` to end the event. An event never changes
## the map by itself: finishing it just marks the node as visited and returns to the map.

const MAP_SCENE := "res://scenes/map.tscn"

var frame := ScreenFrame.new()
var _done := false


func _ready() -> void:
	MusicManager.set_music_state(RunManager.act + 1, MusicManager.EVENT)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	start()
	Tutorial.tip(self, "event", "Events are one-time choices. Some cost you something, some pay off.")


## Override: build the first screen of the event.
func start() -> void:
	pass


## Ends the event and goes back to the map.
## Reward steps (e.g. an Upgrade) to show on the reward screen when the event ends; that screen finishes the node.
var follow_up_steps: Array[Dictionary] = []


func leave() -> void:
	if _done:
		return
	_done = true
	if not follow_up_steps.is_empty():
		RunManager.reward_steps = follow_up_steps
		get_tree().change_scene_to_file("res://scenes/reward.tscn")
		return
	RunManager.finish_node()
	get_tree().change_scene_to_file(MAP_SCENE)


## Shows what happened and a Continue button that ends the event.
func show_result(text: String) -> void:
	frame.clear()
	frame.title.text = "Done"
	frame.subtitle.text = text
	Analytics.event_result(text)
	frame.add_action("Continue", leave)


## A tappable card. `figure` (or null) gives the picture and rarity border.
func add_card(text: String, figure: FigureData, height: float, callback: Callable, disabled := false, font_size := 30, item: EquipmentData = null) -> FigureCard:
	var card := FigureCard.new()
	card.equipment = item  # (an equipment item shows its picture)
	card.setup(figure, height, text, font_size)
	card.disabled = disabled
	card.pressed.connect(callback)
	card.pressed.connect(Analytics.event_option.bind(text))
	frame.content.add_child(card)
	return card
