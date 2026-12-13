class_name CreatorBox
extends Node2D
## The Mad Creator's box at the top of the table: four BreakableWalls around a floor with four colored spaces
## (one per summonable figure). It builds itself, puts the Creator inside, and answers the questions main.gd asks:
## is the Creator still inside, which space is it on, where can a summoned figure appear in front of the box.

## The box's outer size, the wall thickness and its distance from the top of the board (px).
@export var box_size := 480.0
@export var wall_thickness := 30.0
@export var top_margin := 50.0  # (clear of the glass along the back edge)
## Gap between the floor spaces (px).
@export var tile_gap := 20.0
## How far the Creator's summon flick takes it (px, random in this range).
@export var min_travel := 150.0
@export var max_travel := 520.0

var creator: Figure
var summons: Array[FigureData] = []
var walls: Array[BreakableWall] = []
var _board := Rect2()
var _outer := Rect2()
var _inner := Rect2()
var _tile_size := 0.0


## Builds the walls and the floor and puts `creator_figure` in the middle. `boss` supplies the summons, the wall health
## and the summon cap.
func build(board_rect: Rect2, boss: BossData, creator_figure: Figure) -> void:
	creator = creator_figure
	_board = board_rect
	summons = RunManager.boss_summons if not RunManager.boss_summons.is_empty() else boss.summons
	var origin := Vector2(board_rect.position.x + (board_rect.size.x - box_size) / 2.0, board_rect.position.y + top_margin)
	_outer = Rect2(origin, Vector2(box_size, box_size))
	_inner = _outer.grow(-wall_thickness)
	_tile_size = (_inner.size.x - tile_gap) / 2.0 - 10.0
	var inner_height := box_size - wall_thickness * 2.0
	for spec in [
		[Vector2(box_size / 2.0, wall_thickness / 2.0), Vector2(box_size, wall_thickness)],  # top
		[Vector2(box_size / 2.0, box_size - wall_thickness / 2.0), Vector2(box_size, wall_thickness)],  # bottom
		[Vector2(wall_thickness / 2.0, box_size / 2.0), Vector2(wall_thickness, inner_height)],  # left
		[Vector2(box_size - wall_thickness / 2.0, box_size / 2.0), Vector2(wall_thickness, inner_height)],  # right
	]:
		var wall := BreakableWall.new()
		wall.setup(spec[1], boss.box_wall_health)
		wall.position = origin + spec[0]
		add_child(wall)
		walls.append(wall)
	if is_instance_valid(creator):
		creator.global_position = _inner.get_center()
		creator.linear_velocity = Vector2.ZERO
	queue_redraw()


## True if a circle of `radius` at `point` touches the box (its walls and floor).
func contains(point: Vector2, radius: float) -> bool:
	return _outer.grow(radius).has_point(point)


## Where a figure that would wrap into the box ends up instead: just below it, as near its x as there is a free spot.
func exit_spot(point: Vector2, radius: float, others: Array) -> Vector2:
	var y := _outer.end.y + radius + 24.0
	var step := radius * 2.0 + 24.0
	for i in 12:
		for sign in [1.0, -1.0]:
			var x := clampf(point.x + sign * step * ceil(i / 2.0), _board.position.x + radius, _board.end.x - radius)
			var spot := Vector2(x, y)
			var free := true
			for other in others:
				if is_instance_valid(other) and not other.knocked_off and other.global_position.distance_to(spot) < other.radius + radius + 6.0:
					free = false
					break
			if free:
				return spot
	return Vector2(clampf(point.x, _board.position.x + radius, _board.end.x - radius), y)


## True once any wall is broken: the Creator can leave, and then it flicks back onto the floor spaces to keep summoning.
func is_open() -> bool:
	return intact_wall_count() < walls.size()


## True while the Creator's center is on the box's floor (the four spaces): that is where a summon can happen.
func creator_on_floor() -> bool:
	return is_instance_valid(creator) and not creator.knocked_off and _inner.has_point(creator.global_position)


## The Creator's summon flick: {direction, distance}. With the box shut it wanders in a random direction (`min_travel`-
## `max_travel`). Once the box is open it aims straight at the center of a floor space (never the one it is on), so it stops
## there and summons: the nearest space whose path is not blocked by an intact wall or another figure. The stopping point is
## always on the floor, so it never goes near a table edge. `others` are the figures on the table.
func plan_move(others: Array) -> Dictionary:
	var random_move := {"direction": Vector2.from_angle(randf() * TAU), "distance": randf_range(min_travel, max_travel)}
	if not is_instance_valid(creator) or not is_open():
		return random_move
	var from := creator.global_position
	var best := {}
	var best_score := INF
	for i in 4:
		var target := _tile_center(i)
		var distance := from.distance_to(target)
		if distance < 40.0:
			continue  # it is standing on this space already
		var score := distance
		if _wall_in_the_way(from, target):
			score += 5000.0
		for other in others:
			if other == creator or not is_instance_valid(other) or other.knocked_off:
				continue
			if _segment_distance(other.global_position, from, target) < other.radius + creator.radius:
				score += 800.0
		if score < best_score:
			best_score = score
			best = {"direction": (target - from) / distance, "distance": distance}
	return best if not best.is_empty() else random_move


func _wall_in_the_way(from: Vector2, to: Vector2) -> bool:
	for wall in walls:
		if not is_instance_valid(wall) or wall.is_broken:
			continue
		var rect := Rect2(wall.global_position - wall.size / 2.0, wall.size).grow(creator.radius)
		for step in range(1, 21):
			if rect.has_point(from.lerp(to, step / 20.0)):
				return true
	return false


func _segment_distance(point: Vector2, a: Vector2, b: Vector2) -> float:
	return point.distance_to(Geometry2D.get_closest_point_to_segment(point, a, b))


## True while the Creator's center is inside the box (it can only leave through a broken wall).
func creator_inside() -> bool:
	return is_instance_valid(creator) and not creator.knocked_off and _outer.has_point(creator.global_position)


func intact_wall_count() -> int:
	var count := 0
	for wall in walls:
		if is_instance_valid(wall) and not wall.is_broken:
			count += 1
	return count


## Index (0-3) of the floor space under `point`; between spaces, the nearest one.
func tile_index_at(point: Vector2) -> int:
	var best := 0
	var best_distance := INF
	for i in 4:
		var distance := _tile_center(i).distance_to(point)
		if distance < best_distance:
			best_distance = distance
			best = i
	return best


## What the space under the Creator summons (null if the box has no such space).
func summon_for(point: Vector2) -> FigureData:
	var index := tile_index_at(point)
	return summons[index] if index < summons.size() else null


## A free spot in front of the box (below it) for a summoned figure, or Vector2.INF if there is no room.
## `others` are the figures already on the table.
func free_spot_in_front(board_rect: Rect2, new_radius: float, others: Array) -> Vector2:
	var spots: Array[Vector2] = []
	for row in 2:
		var y := _outer.end.y + 110.0 + 130.0 * row
		var x := board_rect.position.x + 110.0
		while x <= board_rect.end.x - 110.0:
			spots.append(Vector2(x, y))
			x += 140.0
	spots.shuffle()
	for spot in spots:
		var free := true
		for other in others:
			if is_instance_valid(other) and not other.knocked_off \
					and other.global_position.distance_to(spot) < other.radius + new_radius + 20.0:
				free = false
				break
		if free:
			return spot
	return Vector2.INF


func _tile_center(index: int) -> Vector2:
	var column := index % 2
	var row := index / 2
	var step := _tile_size + tile_gap
	var first := _inner.get_center() - Vector2(step, step) / 2.0
	return first + Vector2(column, row) * step


func _draw() -> void:
	draw_rect(_inner, Color(0.12, 0.1, 0.16))
	var font := ThemeDB.fallback_font
	for i in 4:
		if i >= summons.size():
			continue
		var center := _tile_center(i)
		var rect := Rect2(center - Vector2(_tile_size, _tile_size) / 2.0, Vector2(_tile_size, _tile_size))
		draw_rect(rect, Color(summons[i].color, 0.55))
		draw_rect(rect, summons[i].color.lightened(0.3), false, 4.0)
		draw_string(font, center + Vector2(-_tile_size / 2.0, 12.0), summons[i].display_name,
				HORIZONTAL_ALIGNMENT_CENTER, _tile_size, 30, Color(1, 1, 1, 0.9))
