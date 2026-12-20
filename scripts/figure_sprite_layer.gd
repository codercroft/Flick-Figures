class_name FigureSpriteLayer
extends Node2D
## Draws a figure's sprite BEHIND the figure's own drawing, so the team ring, selection ring, pips, badges, Douse tint
## and every other overlay stay on top and lined up (they are drawn by Figure._draw). It is a child of the figure,
## created by `Figure._refresh_sprite()`, and owns the animation state (roll position, direction, angle).

var sprite: FigureSprite
var figure: Figure

## Where we are in the roll animation (a position in `animation.frames`, fractional).
var phase := 0.0
## +1 rolling forward, -1 backwards (briefly, after a bounce).
var direction := 1.0
## Current turn of the picture (radians).
var angle := 0.0

## Which state picture to show at rest (from the ability's `get_sprite_state`, -1 = the sheet's rest frame).
var state := -1

var _resting := false  # settled on the rest frame (the state picture may replace it)
var _animation: SpriteAnimation
var _reverse_left := 0.0
var _previous_velocity := Vector2.ZERO
var _ping_dir := 1.0

## Speeds under this are not counted as a bounce turn-around.
const BOUNCE_MIN_SPEED := 120.0


func setup(figure_node: Figure, figure_sprite: FigureSprite) -> void:
	figure = figure_node
	sprite = figure_sprite
	show_behind_parent = true
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if sprite.smooth else CanvasItem.TEXTURE_FILTER_NEAREST
	_animation = sprite.get_animation(sprite.roll_animation)
	reset()


## Back to the resting picture.
func reset() -> void:
	phase = float(_animation.resolved_rest_index()) if _animation != null else 0.0
	direction = 1.0
	angle = 0.0
	_reverse_left = 0.0


func _process(delta: float) -> void:
	if figure == null or sprite == null:
		return
	state = figure.ability.get_sprite_state(figure) if figure.ability != null else -1
	advance(delta, figure.linear_velocity, figure.stop_speed)
	queue_redraw()


## Moves the animation on by `delta` seconds for a figure moving at `velocity` (kept separate from the node so a test
## can drive it).
func advance(delta: float, velocity: Vector2, stop_speed: float) -> void:
	var speed := velocity.length()
	var moving := speed >= stop_speed
	# A bounce: the velocity turned around, so the roll runs backwards for a moment.
	if moving and _previous_velocity.length() >= BOUNCE_MIN_SPEED and speed >= BOUNCE_MIN_SPEED \
			and velocity.normalized().dot(_previous_velocity.normalized()) < -0.2:
		_reverse_left = sprite.bounce_reverse_seconds
	_previous_velocity = velocity if moving else Vector2.ZERO
	_reverse_left = maxf(_reverse_left - delta, 0.0)
	if _animation != null and _animation.frame_count() > 0:
		if moving:
			_roll(delta, speed)
		else:
			_reverse_left = 0.0
			_finish_roll(delta)
	_resting = not moving and _animation != null and is_equal_approx(phase, float(_animation.resolved_rest_index()))
	_turn(delta, velocity, moving)


func _roll(delta: float, speed: float) -> void:
	var rate := clampf(speed / maxf(sprite.reference_speed, 1.0), sprite.min_rate, sprite.max_rate)
	var step := _animation.fps * rate * delta
	var count := _animation.frame_count()
	var dir := -1.0 if _reverse_left > 0.0 else 1.0
	direction = dir
	match _animation.loop:
		SpriteAnimation.Loop.LOOP:
			phase = fposmod(phase + dir * step, float(count))
		SpriteAnimation.Loop.PING_PONG:
			phase += dir * _ping_dir * step
			if phase >= count - 1:
				phase = count - 1 - (phase - (count - 1))
				_ping_dir = -_ping_dir
			elif phase <= 0.0:
				phase = -phase
				_ping_dir = -_ping_dir
			phase = clampf(phase, 0.0, float(count - 1))
		_:
			phase = clampf(phase + dir * step, 0.0, float(count - 1))


## Settled: keep rolling forward until the rest frame (the face), then hold.
func _finish_roll(delta: float) -> void:
	direction = 1.0
	var count := float(_animation.frame_count())
	var rest := float(_animation.resolved_rest_index())
	var looping := _animation.loop == SpriteAnimation.Loop.LOOP
	var gap := fposmod(rest - phase, count) if looping else rest - phase
	var step := _animation.fps * sprite.settle_rate * delta
	if absf(gap) <= 0.0001 or step >= absf(gap):
		phase = rest
		return
	phase += signf(gap) * step
	if looping:
		phase = fposmod(phase, count)


func _turn(delta: float, velocity: Vector2, moving: bool) -> void:
	if sprite.follow_body_rotation:
		angle = 0.0  # (the body's own rotation is added when drawing)
		return
	var target := angle
	if moving and sprite.rotate_to_motion:
		target = velocity.angle() - deg_to_rad(sprite.travel_angle_degrees)
	elif not moving and sprite.upright_at_rest:
		target = 0.0
	angle = lerp_angle(angle, target, 1.0 - exp(-sprite.turn_speed * delta))


## The sheet frame being shown right now.
func current_frame() -> int:
	if _animation == null or _animation.frame_count() == 0:
		return 0
	var index := clampi(int(floor(phase + 0.0001)), 0, _animation.frame_count() - 1)
	return _animation.frames[index]


func _draw() -> void:
	if figure == null or sprite == null or not sprite.is_valid():
		return
	var tint := Color.WHITE
	if figure.team == Figure.Team.PLAYER and not figure.flickable:
		tint = Color.WHITE.lerp(Figure.GREYED_OUT, 0.55)  # unflickable player figures are greyed out, like the placeholder
	# Same squash / pop as the placeholder body, then the sprite's own turn inside it.
	draw_set_transform_matrix(figure.body_transform() * Transform2D(angle + (figure.rotation if sprite.follow_body_rotation else 0.0), Vector2.ZERO))
	var rect := sprite.dest_rect(figure.radius)
	if _resting and sprite.has_state(state):
		rect = sprite.state_dest_rect(figure.radius, state)
		var picture := sprite.state_textures[state]
		draw_texture_rect_region(picture, rect, Rect2(Vector2.ZERO, picture.get_size()), tint)
	else:
		draw_texture_rect_region(sprite.texture, rect, sprite.frame_rect(current_frame()), tint)
	if figure.ability != null:
		figure.ability.draw_sprite_overlay(figure, self, rect)
	draw_set_transform_matrix(Transform2D.IDENTITY)
