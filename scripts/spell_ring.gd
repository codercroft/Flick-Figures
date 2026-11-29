class_name SpellRing
extends Node2D
## A short expanding ring in a color: the picture of a spell, a summon or an ability burst (no physics).

var radius := 160.0
var color := Color(0.75, 0.5, 1.0)
var seconds := 0.5
var progress := 0.0:
	set(value):
		progress = value
		queue_redraw()


func start(ring_radius: float, ring_color: Color, duration := 0.5) -> void:
	radius = ring_radius
	color = ring_color
	seconds = duration
	z_index = 6
	var tween := create_tween()
	tween.tween_property(self, "progress", 1.0, seconds).from(0.0)
	tween.tween_callback(queue_free)


func _draw() -> void:
	var alpha := 1.0 - progress
	draw_circle(Vector2.ZERO, radius * progress, Color(color, 0.18 * alpha))
	draw_arc(Vector2.ZERO, radius * progress, 0.0, TAU, 48, Color(color, alpha), 8.0, true)


## A ring at `at` under `parent`.
static func spawn(parent: Node, at: Vector2, ring_radius: float, ring_color: Color, duration := 0.5) -> void:
	if parent == null:
		return
	var ring := SpellRing.new()
	ring.position = at
	parent.add_child(ring)
	ring.start(ring_radius, ring_color, duration)
