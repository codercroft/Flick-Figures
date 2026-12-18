class_name FatStomach
extends StaticBody2D
## Fat Man's stomach: a huge fixed circle at the top of the table (a static body, it can never be knocked off). A hit counts
## when a PLAYER figure touches it on the player's turn (however lightly) or a player-side explosion reaches it. Every SEPARATE hit
## counts, with no cap per turn (a figure bouncing back into him counts again); one continuous contact (resting or scraping) counts
## once until the figure is `separate_gap` away from him. Reaching `hits_needed` BURSTS it: Fat
## Man does not die, phase 2 starts (see FatMan). A burst stomach stays as a solid, torn-open piece of scenery.

signal hit_counted(remaining: int)
## The last hit landed: the stomach has burst (phase 2 begins).
signal burst

@export var bounce := 0.6
## A figure counts as separated once its edge is this far (px) from the stomach.
@export var separate_gap := 6.0
@export var skin_color := Color(0.96, 0.76, 0.62)
@export var outline_color := Color(0.62, 0.38, 0.3)

var radius := 280.0
var hits_needed := 4
var hits := 0
var _touching := {}  # instance id -> Figure in continuous contact (counts once until it separates)
var bursting := false  # true from the burst on
var _rest_position := Vector2.ZERO
var _fall_tween: Tween
var _burst_t := 0.0:
	set(value):
		_burst_t = value
		queue_redraw()
var _wobble := 0.0:
	set(value):
		_wobble = value
		queue_redraw()


func setup(stomach_radius: float, needed: int) -> void:
	radius = stomach_radius
	hits_needed = needed
	collision_layer = Figure.LAYER_ARENA
	collision_mask = 0
	var material := PhysicsMaterial.new()
	material.bounce = bounce
	material.friction = 0.0
	physics_material_override = material
	var circle := CircleShape2D.new()
	circle.radius = radius
	var shape := CollisionShape2D.new()
	shape.shape = circle
	add_child(shape)
	add_to_group("fat_stomach")
	queue_redraw()


func remaining() -> int:
	return maxi(hits_needed - hits, 0)


func defeated() -> bool:
	return hits >= hits_needed  # (burst: the fight itself goes on, see FatMan.defeated)


func _player_turn() -> bool:
	var combat = RunManager.combat
	return combat != null and combat.turret_side == Figure.Team.PLAYER


## A player figure hit the stomach with `velocity` (just before the impact).
func hit_by(figure: Figure, _velocity: Vector2) -> void:
	if figure.team != Figure.Team.PLAYER or not _player_turn():
		return
	if _touching.has(figure.get_instance_id()):
		return
	_touching[figure.get_instance_id()] = figure
	_register()


func _physics_process(_delta: float) -> void:
	for id in _touching.keys():
		var figure = _touching[id]
		if not is_instance_valid(figure) or figure.knocked_off \
				or figure.global_position.distance_to(global_position) - radius - figure.radius > separate_gap:
			_touching.erase(id)


## An explosion at `center`; only the player's side counts.
func take_explosion(center: Vector2, blast_radius: float, force: float, source_team: int) -> void:
	if source_team != Figure.Team.PLAYER or not _player_turn():
		return
	var gap := maxf(center.distance_to(global_position) - radius, 0.0)
	if gap >= blast_radius:
		return
	_register()


func _register() -> void:
	if defeated():
		return
	hits += 1
	hit_counted.emit(remaining())
	var tween := create_tween()
	tween.tween_property(self, "_wobble", 1.0, 0.08)
	tween.tween_property(self, "_wobble", 0.0, 0.4)
	if remaining() > 0:
		_popup("HIT!  %d left" % remaining())
	else:
		_burst_open()


## The stomach bursts: a flash, a shockwave and flying chunks, then it stays torn open.
func _burst_open() -> void:
	bursting = true
	_popup("BURST!")
	var effect := create_tween()
	effect.tween_property(self, "_burst_t", 1.0, 0.9).from(0.0)
	var combat = RunManager.combat
	if combat != null and combat.get("game_feel") != null:
		combat.game_feel.burst_at(global_position + Vector2(0.0, radius * 0.5), Color(0.9, 0.3, 0.25), 40, 900.0, 40.0)
	burst.emit()


## Both hands are gone: Fat Man loses his grip and falls back (it shrinks and fades away, nothing can touch it any more).
func fall_back() -> void:
	_rest_position = global_position
	collision_layer = 0
	remove_from_group("fat_stomach")  # (blasts no longer count)
	_touching.clear()
	_popup("HE FALLS!")
	if _fall_tween != null:
		_fall_tween.kill()
	_fall_tween = create_tween().set_parallel(true)
	_fall_tween.tween_property(self, "scale", Vector2(0.55, 0.55), 1.1).set_trans(Tween.TRANS_QUAD)
	_fall_tween.tween_property(self, "global_position:y", _rest_position.y - 200.0, 1.1).set_trans(Tween.TRANS_QUAD)
	_fall_tween.tween_property(self, "modulate:a", 0.0, 1.1)
	_fall_tween.chain().tween_callback(func(): visible = false)


## Back to a whole stomach with `new_hits` hits counted (Rewind to before the burst).
func restore(new_hits: int) -> void:
	if _fall_tween != null:
		_fall_tween.kill()
		_fall_tween = null
		global_position = _rest_position
	scale = Vector2.ONE
	modulate = Color.WHITE
	visible = true
	collision_layer = Figure.LAYER_ARENA
	add_to_group("fat_stomach")
	hits = clampi(new_hits, 0, hits_needed)
	bursting = defeated()
	_burst_t = 0.0
	_touching.clear()
	queue_redraw()


func _popup(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.position = Vector2(-220.0, radius * 0.45)
	label.size = Vector2(440.0, 70.0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 56)
	label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.3))
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 12)
	label.z_index = 10
	add_child(label)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(label, "position:y", label.position.y - 80.0, 1.0)
	tween.tween_property(label, "modulate:a", 0.0, 1.0).set_delay(0.4)
	tween.chain().tween_callback(label.queue_free)


func _draw() -> void:
	var squash := 1.0 + 0.06 * sin(_wobble * PI)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(squash, 1.0 / squash))
	draw_circle(Vector2.ZERO, radius, skin_color)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 64, outline_color, 8.0, true)
	draw_arc(Vector2(-radius * 0.35, -radius * 0.35), radius * 0.45, deg_to_rad(190.0), deg_to_rad(250.0), 12, Color(1, 1, 1, 0.35), 10.0, true)
	# the belly button, in the middle
	var navel := Vector2(0.0, radius * 0.05)
	draw_circle(navel, radius * 0.07, outline_color.darkened(0.2))
	draw_arc(navel, radius * 0.1, 0.0, TAU, 20, outline_color, 5.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if bursting:
		_draw_burst()
		return
	# the hits left: one big number and a row of pips under the belly button
	var font := ThemeDB.fallback_font
	var text := str(remaining())
	var size := 120
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, size).x
	draw_string(font, Vector2(-width / 2.0, radius * 0.55), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0.45, 0.15, 0.1))
	var spacing := 44.0
	var start_x := -spacing * (hits_needed - 1) / 2.0
	for i in hits_needed:
		var center := Vector2(start_x + spacing * i, radius * 0.68)
		if i < remaining():
			draw_circle(center, 15.0, Color(0.85, 0.2, 0.15))
		else:
			draw_arc(center, 13.0, 0.0, TAU, 14, Color(0.45, 0.15, 0.1, 0.6), 4.0, true)


## Burst: the skin torn open at the bottom (a dark ragged hole toward the player's side), a shockwave ring and flying chunks.
func _draw_burst() -> void:
	var dark := Color(0.35, 0.08, 0.08)
	var hole_center := Vector2(0.0, radius * 0.45)
	var points := PackedVector2Array()
	for i in 17:  # a half-moon torn edge
		var angle := PI * i / 16.0
		var jag := 1.0 if i % 2 == 0 else 0.78
		points.append(hole_center + Vector2(cos(angle), sin(angle)) * radius * 0.5 * jag)
	draw_colored_polygon(points, dark)
	draw_polyline(points, outline_color, 6.0, true)
	var font := ThemeDB.fallback_font
	var text := "BURST"
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, 70).x
	draw_string(font, Vector2(-width / 2.0, -radius * 0.2), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 70, Color(0.55, 0.15, 0.1, 0.6))
	if _burst_t > 0.0 and _burst_t < 1.0:
		var fade := 1.0 - _burst_t
		draw_arc(Vector2.ZERO, radius * (1.0 + 0.7 * _burst_t), 0.0, TAU, 64, Color(1.0, 0.6, 0.4, fade), 14.0 * fade + 2.0, true)
		draw_circle(hole_center, radius * 0.6 * fade, Color(1.0, 0.9, 0.7, 0.5 * fade))
		for i in 14:
			var angle := TAU * i / 14.0 + 0.3
			var spot := hole_center + Vector2.from_angle(angle) * radius * (0.3 + 1.1 * _burst_t)
			draw_circle(spot, 22.0 * fade + 4.0, Color(0.9, 0.35, 0.3, fade))
