extends Node2D
## Dotted aim line shown while dragging. main.gd tells it where to draw.

@export var dot_spacing := 36.0
@export var dot_radius := 8.0
@export var dot_color := Color(0.05, 0.12, 0.45, 0.95)  # dark blue, readable on the light table art
@export var bounce_color := Color(0.15, 0.3, 0.75, 0.85)  # Aim Assist's bounce leg (lighter blue)

var _active := false
var _origin := Vector2.ZERO
var _direction := Vector2.UP
var _distance := 0.0
var _path := PackedVector2Array()  # Homing Homer: the curved flight
var _bounce := {}  # Aim Assist relic: {point, direction, length} of the first bounce


func show_aim(origin: Vector2, direction: Vector2, distance: float, bounce := {}, path := PackedVector2Array()) -> void:
	_active = true
	_path = path
	_origin = origin
	_direction = direction
	_distance = distance
	_bounce = bounce
	if not bounce.is_empty():
		_distance = origin.distance_to(bounce.point)  # the first leg ends where it hits something
	queue_redraw()


func clear() -> void:
	_active = false
	queue_redraw()


func _draw() -> void:
	if not _active:
		return
	if _path.size() > 1:  # a curved flight: dots along the polyline
		var total := 0.0
		for i in range(1, _path.size()):
			total += _path[i].distance_to(_path[i - 1])
		var walked := 0.0
		var next_dot := dot_spacing
		for i in range(1, _path.size()):
			var seg := _path[i].distance_to(_path[i - 1])
			while next_dot <= walked + seg and seg > 0.0:
				var t := next_dot / maxf(total, 1.0)
				draw_circle(_path[i - 1].lerp(_path[i], (next_dot - walked) / seg), dot_radius * lerpf(1.0, 0.5, t), Color(dot_color, dot_color.a * lerpf(1.0, 0.3, t)))
				next_dot += dot_spacing
			walked += seg
		return
	# Dots shrink and fade along the line; the last one marks where it should stop.
	var along := dot_spacing
	while along <= _distance:
		var t := along / _distance
		var dot := Color(dot_color, dot_color.a * lerpf(1.0, 0.3, t))
		draw_circle(_origin + _direction * along, dot_radius * lerpf(1.0, 0.5, t), dot)
		along += dot_spacing
	# Aim Assist: a second, fainter leg showing where it bounces to.
	if not _bounce.is_empty():
		var step := dot_spacing
		while step <= _bounce.length:
			draw_circle(_bounce.point + _bounce.direction * step, dot_radius * 0.7 * lerpf(1.0, 0.5, step / _bounce.length), bounce_color)
			step += dot_spacing
		draw_circle(_bounce.point, dot_radius * 1.2, bounce_color)
