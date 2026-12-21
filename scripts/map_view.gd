class_name MapView
extends Control
## Draws the act map (nodes, paths, icons) and reports taps on the stops you can go to. It sits inside
## a ScrollContainer: it is as tall as the map needs (comfortable spacing between the rows), so on a
## small screen the map scrolls, and on a tall phone it simply fills the screen.

signal node_tapped(id: int)

const NODE_RADIUS := 38.0
const BOSS_RADIUS := 56.0
## Extra px around a node that still counts as tapping it.
const TAP_PADDING := 26.0
## Fewest px between two rows of nodes before the map starts to scroll.
const MIN_ROW_SPACING := 150.0
const EDGE_PADDING := 100.0
## A press that moves further than this (px) is a scroll, not a tap.
const TAP_SLOP := 24.0

@export var done_color := UiStyle.INK
@export var reachable_ring := UiStyle.ORANGE
@export var line_color := UiStyle.GREY
@export var text_color := UiStyle.INK
@export var dim_text_color := UiStyle.INK_SOFT

var _time := 0.0
var _press_position := Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS  # let the ScrollContainer see drags


## The height the map wants, given the height of the area it lives in.
func required_height(available: float) -> float:
	var rows := RunManager.map.columns + 1
	return maxf(available, MIN_ROW_SPACING * rows + EDGE_PADDING * 2.0)


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()  # the reachable nodes pulse


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press_position = event.position
		elif event.position.distance_to(_press_position) < TAP_SLOP:
			for id in RunManager.reachable_nodes():
				var node := RunManager.map.nodes[id]
				if event.position.distance_to(node_center(node)) <= _node_radius(node) + TAP_PADDING:
					node_tapped.emit(id)
					return


func _node_radius(node: MapNode) -> float:
	return BOSS_RADIUS if node.type == MapNode.Type.BOSS else NODE_RADIUS


## Where a node is drawn: the first column near the bottom, the boss at the top, lanes across.
func node_center(node: MapNode) -> Vector2:
	var map := RunManager.map
	var y := lerpf(size.y - EDGE_PADDING, EDGE_PADDING, float(node.column) / map.columns)
	var x := size.x * 0.5
	if node.type != MapNode.Type.BOSS:
		x = lerpf(170.0, size.x - 170.0, float(node.lane) / maxf(map.lanes - 1, 1))
	return Vector2(x, y)


func _draw() -> void:
	var font := UiStyle.ui_font()
	var map := RunManager.map
	var reachable := RunManager.reachable_nodes()
	# Paths first, so the nodes sit on top of them.
	for node in map.nodes:
		for id in node.next:
			var target := map.nodes[id]
			var open := reachable.has(id) and node.id == RunManager.current_node
			var color := reachable_ring if open else (done_color if node.visited and target.visited else line_color)
			draw_line(node_center(node), node_center(target), color, 9.0 if open else 5.0, false)
	if RunManager.current_node == -1:
		for id in reachable:
			var start := node_center(map.nodes[id])
			draw_line(start + Vector2(0.0, 80.0), start, reachable_ring, 8.0, true)
	for node in map.nodes:
		_draw_node(font, node, reachable.has(node.id))
	var boss_node := map.boss()
	var second := RunManager.second_boss()
	var boss_center := node_center(boss_node)
	if second == null:
		draw_string(font, boss_center + Vector2(BOSS_RADIUS + 18.0, 14.0), "Boss: %s" % RunManager.boss.display_name,
				HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.ts_capped(34, 1.15), dim_text_color)
	else:  # Double Boss: both bosses of the final act, the second one drawn smaller beside the first
		MapIcons.draw_tile(self, font, MapNode.Type.BOSS, boss_center + Vector2(-BOSS_RADIUS - 70.0, 0.0), BOSS_RADIUS * 0.7, "locked", false,
				0.0, second.map_label, second.map_icon)
		draw_string(font, boss_center + Vector2(BOSS_RADIUS + 18.0, -6.0), "Boss: %s" % RunManager.boss.display_name,
				HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.ts_capped(30, 1.15), dim_text_color)
		draw_string(font, boss_center + Vector2(BOSS_RADIUS + 18.0, 32.0), "then: %s" % second.display_name,
				HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.ts_capped(30, 1.15), dim_text_color)


func _draw_node(font: Font, node: MapNode, is_reachable: bool) -> void:
	var state := "visited" if node.visited else ("reachable" if is_reachable else "locked")
	var pulse := 4.0 * (0.5 + 0.5 * sin(_time * 4.0 + node.id)) if is_reachable else 0.0
	MapIcons.draw_tile(self, font, node.type, node_center(node), _node_radius(node), state, node.id == RunManager.current_node,
			pulse, RunManager.boss.map_label, RunManager.boss.map_icon)
