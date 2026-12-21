class_name MapMini
extends Control
## A small copy of the current act's map for the run info overlay: your position, what you have done
## and what you can reach next. Tap a stop to read what it is.

signal node_picked(node: MapNode)

var _time := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _center(node: MapNode) -> Vector2:
	var map := RunManager.map
	var radius := _radius(node)
	var y := lerpf(size.y - radius - 14.0, radius + 14.0, float(node.column) / map.columns)
	var x := size.x * 0.5
	if node.type != MapNode.Type.BOSS:
		x = lerpf(size.x * 0.14, size.x * 0.86, float(node.lane) / maxf(map.lanes - 1, 1))
	return Vector2(x, y)


func _radius(node: MapNode) -> float:
	return minf(size.x, size.y) * (0.06 if node.type == MapNode.Type.BOSS else 0.042)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var best: MapNode = null
		var best_distance := INF
		for node in RunManager.map.nodes:
			var distance: float = event.position.distance_to(_center(node))
			if distance <= _radius(node) + 22.0 and distance < best_distance:
				best = node
				best_distance = distance
		if best != null:
			node_picked.emit(best)


func _draw() -> void:
	var font := UiStyle.ui_font()
	var map := RunManager.map
	var reachable := RunManager.reachable_nodes()
	for node in map.nodes:
		for id in node.next:
			var open := reachable.has(id) and node.id == RunManager.current_node
			var color := UiStyle.ORANGE if open else (UiStyle.INK if node.visited and map.nodes[id].visited else UiStyle.GREY)
			draw_line(_center(node), _center(map.nodes[id]), color, 4.0, false)
	for node in map.nodes:
		var is_reachable := reachable.has(node.id)
		var state := "visited" if node.visited else ("reachable" if is_reachable else "locked")
		MapIcons.draw_tile(self, font, node.type, _center(node), _radius(node), state, node.id == RunManager.current_node,
				2.0 * (0.5 + 0.5 * sin(_time * 4.0 + node.id)), RunManager.boss.map_label, RunManager.boss.map_icon)
	var second := RunManager.second_boss()
	if second != null:  # Double Boss: the second boss beside the first
		var boss_node := map.boss()
		MapIcons.draw_tile(self, font, MapNode.Type.BOSS, _center(boss_node) + Vector2(-_radius(boss_node) * 2.3, 0.0), _radius(boss_node) * 0.7,
				"locked", false, 0.0, second.map_label, second.map_icon)
	# "You are here": a marker at the start of the act, or the ringed node.
	if RunManager.current_node == -1:
		draw_string(font, Vector2(8.0, size.y - 6.0), "Start of the act", HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.ts(24), UiStyle.INK_SOFT)
