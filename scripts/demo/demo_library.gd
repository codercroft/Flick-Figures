class_name DemoLibrary
extends RefCounted
## Finds the DemoScript of a figure: resources/demos/<figure file name>.tres, or a generic fallback (the figure flicks into 2 Grunts).

const DIR := "res://resources/demos/"
const GRUNT := preload("res://resources/figures/grunt.tres")


static func has_custom(figure: FigureData) -> bool:
	return ResourceLoader.exists(_path(figure))


static func script_for(figure: FigureData) -> DemoScript:
	if has_custom(figure):
		var loaded = load(_path(figure))
		if loaded is DemoScript:
			return loaded
	return fallback()


## A boss's demo: resources/demos/<boss file name>.tres (boss_the_wall.tres...), or null when there is none.
static func script_for_boss(boss: BossData) -> DemoScript:
	var path := DIR + boss.resource_path.get_file().get_basename() + ".tres"
	if ResourceLoader.exists(path):
		var loaded = load(path)
		if loaded is DemoScript:
			return loaded
	return null


static func _path(figure: FigureData) -> String:
	return DIR + figure.resource_path.get_file().get_basename() + ".tres"


## The generic demo: the figure flicks into two Grunts.
static func fallback() -> DemoScript:
	var script := DemoScript.new()
	script.caption = "Flicks into two Grunts"
	script.placements = [_place(true, null, 0, Vector2(280, 330)), _place(false, GRUNT, 1, Vector2(240, 110)), _place(false, GRUNT, 1, Vector2(330, 120))]
	var action := DemoAction.new()
	action.time = 0.6
	action.kind = DemoAction.Kind.FLICK
	action.actor = 0
	action.target_actor = 1
	action.power = 0.0
	script.actions = [action]
	return script


static func _place(subject: bool, figure: FigureData, team: int, position: Vector2) -> DemoPlacement:
	var p := DemoPlacement.new()
	p.is_subject = subject
	p.figure = figure
	p.team = team
	p.position = position
	return p
