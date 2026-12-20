class_name TianCinematic
extends Node2D
## Tian Tian's effects (see TianTianAbility): the smash, or the Light God, the deer (twice) and the tiger. A throw-away node that
## Main.play_tian adds under Main. While it runs `Main.cinematic_busy` is above 0, so the turn does not move on and the settle wait
## does not run out. The freeze-frames pause the physics server (`PhysicsServer2D.set_active`), so every body keeps its velocity;
## the charges and slashes run with physics live. Everything is drawn here: spirits as sprites, slash lines, light rays, and the
## big Chinese text on a CanvasLayer (Noto Sans SC subset, art/fonts). Every timing goes through `ability.pace`.

const FONT: Font = preload("res://art/fonts/NotoSansSC-Black-subset.ttf")
const DEER: Texture2D = preload("res://art/figures/sprites/spirit_deer.png")
const TIGER: Texture2D = preload("res://art/figures/sprites/spirit_tiger.png")
const LIGHT_GOD: Texture2D = preload("res://art/figures/sprites/spirit_light_god.png")

## `Main.State.GAME_OVER` (Main has no class_name, so the number is repeated here).
const GAME_OVER_STATE := 4

const GOLD := Color(1.0, 0.85, 0.25)
const ORANGE := Color(1.0, 0.55, 0.1)

## Size of a spirit picture on the board (px; the art is 1024 with some empty margin).
@export var spirit_size := 760.0
## Smallest angle (degrees) between the deer's two lanes.
@export var min_lane_gap_degrees := 40.0
## Safety net (real seconds): an effect that is still running after this is cut off, so a turn can never hang.
@export var watchdog_seconds := 45.0

## Speeds every cinematic up (the balance sims and tests set it through `set_speed`; 1 = as designed).
static var speed_multiplier := 1.0

var main
var tian: Figure
var target: Figure
var ab  # the TianTianAbility
var team := 0

var _ui: CanvasLayer
var _dim: ColorRect
var _flash: ColorRect
var _text: Label
var _frozen := false
var _counted := false  # `main.cinematic_busy` was raised by this effect and not yet lowered
var _aborted := false  # the fight ended, Tian Tian is gone or the watchdog fired: every stage returns at once
var _started_ms := 0
var _vanished_layer := 0  # Tian Tian's collision layer / mask while he is hidden (the smash), restored by _finish
var _vanished_mask := 0
var _is_vanished := false
var _hit_dir := Vector2.UP
var _centre := Vector2.ZERO
var _ray_alpha := 0.0
var _ray_rot := 0.0
var _ray_centre := Vector2.ZERO
var _beams: Array[Vector2] = []
var _ray_color := Color(1.0, 0.9, 0.4)


## Runs the whole thing (a coroutine: `await` it, or ignore it: Main just waits for `cinematic_busy` to fall).
func play(main_node, tian_figure: Figure, target_figure: Figure, ability) -> void:
	main = main_node
	tian = tian_figure
	target = target_figure
	ab = ability
	if not is_instance_valid(main) or not is_instance_valid(tian) or not is_instance_valid(target):
		queue_free()
		return
	team = tian.team
	z_index = 60
	_centre = main.board.board_rect.get_center()
	_hit_dir = (target.global_position - tian.global_position).normalized()
	if _hit_dir == Vector2.ZERO:
		_hit_dir = Vector2.UP
	_build_ui()
	main.cinematic_busy += 1
	_counted = true
	_started_ms = Time.get_ticks_msec()
	if ab.deer:
		await _spirits()
	else:
		await _smash()
	_finish()


## Ends the effect whatever state it is in (done, aborted, cut off): the world runs again, `cinematic_busy` goes back down
## exactly once, a hidden Tian Tian is put back, and the node removes itself.
func _finish() -> void:
	_freeze(false)
	if _counted:
		_counted = false
		if is_instance_valid(main):
			main.cinematic_busy = maxi(main.cinematic_busy - 1, 0)
	if _is_vanished and is_instance_valid(tian) and not tian.knocked_off:
		_is_vanished = false
		_vanish(false, _vanished_layer, _vanished_mask)
		tian.visible = true
		tian.modulate.a = 1.0
	if is_inside_tree():
		queue_free()


## True when the effect must stop: the fight ended or was freed, or Tian Tian is gone (knocked off, freed).
func _gone() -> bool:
	if _aborted:
		return true
	if not is_inside_tree() or not is_instance_valid(main) or main.is_queued_for_deletion() or int(main._state) == GAME_OVER_STATE \
			or not is_instance_valid(tian) or tian.knocked_off or tian.is_queued_for_deletion():
		_aborted = true
	return _aborted


func _exit_tree() -> void:
	if _frozen:
		_frozen = false
		PhysicsServer2D.set_active(true)  # (never leave the world stopped)
	if _counted and is_instance_valid(main):
		_counted = false
		main.cinematic_busy = maxi(main.cinematic_busy - 1, 0)


func _process(delta: float) -> void:
	if not _aborted and _started_ms > 0 and Time.get_ticks_msec() - _started_ms > int(watchdog_seconds * 1000.0):
		push_warning("[tian] cut off by the watchdog after %.0fs" % watchdog_seconds)
		_aborted = true
	if _ray_alpha > 0.0 or not _beams.is_empty():
		_ray_rot += delta * 0.6
		queue_redraw()


func _draw() -> void:
	if _ray_alpha > 0.01:
		var centre := to_local(_ray_centre)
		var rays := 18
		for i in rays:
			var angle := _ray_rot + TAU * i / rays
			var left := centre + Vector2.from_angle(angle - 0.07) * 1500.0
			var right := centre + Vector2.from_angle(angle + 0.07) * 1500.0
			draw_colored_polygon(PackedVector2Array([centre, left, right]), Color(_ray_color, _ray_alpha * 0.45))
	for point in _beams:
		draw_line(to_local(_ray_centre), to_local(point), Color(1.0, 0.95, 0.6, _ray_alpha), 10.0)


# --- Base: the smash -------------------------------------------------------------------------------------------------

func _smash() -> void:
	_pop_text("首领模式", GOLD, 170, 0.35)
	_flash_screen(Color.WHITE, 0.8, 0.3)
	_shake(26.0)
	await _hit_stop(true, 0.3)
	if _gone():
		return
	var spot := tian.global_position
	var old_layer := tian.collision_layer
	var old_mask := tian.collision_mask
	_vanished_layer = old_layer
	_vanished_mask = old_mask
	_is_vanished = true
	_vanish(true, old_layer, old_mask)
	_freeze(false)
	await _wait(ab.smash_delay)  # the first hit plays out: the target flies
	if _gone():
		return
	if not is_instance_valid(target) or target.knocked_off:
		_land(spot, old_layer, old_mask)
		return
	var dir := _hit_dir
	var start: Vector2 = target.global_position - dir * ab.approach_distance
	tian.visible = true
	tian.modulate.a = 1.0
	var trail := Line2D.new()
	trail.width = 40.0
	trail.default_color = Color(GOLD, 0.8)
	trail.z_index = 59
	add_child(trail)
	var time := 0.0
	var here := start
	while time < ab.smash_flight and is_instance_valid(target) and not target.knocked_off:
		await _frame()
		if _gone():
			return
		time += get_process_delta_time() * _pace()
		var ease_t := pow(clampf(time / ab.smash_flight, 0.0, 1.0), 2.0)
		here = start.lerp(target.global_position, ease_t)
		tian.teleport_to(here)
		trail.add_point(to_local(here))
		if trail.get_point_count() > 8:
			trail.remove_point(0)
	trail.queue_free()
	if is_instance_valid(target) and not target.knocked_off:
		var hit_at: Vector2 = target.global_position
		var push := (hit_at - here).normalized()
		if push == Vector2.ZERO:
			push = dir
		target.take_knockback(push * ab.smash_impulse, tian)
		target.last_touched_by = tian
		target.play_squash(push, -0.4, 0.3)
		target.show_popup("SMASH!", ORANGE)
		main.game_feel.burst_at(hit_at, GOLD, 34, 750.0, 34.0)
		_flash_screen(Color.WHITE, 0.9, 0.3)
		await _hit_stop(true, 0.09)
		if _gone():
			return
		_freeze(false)
		_land(hit_at - push * (target.radius + tian.radius + 4.0), old_layer, old_mask)
	else:
		_land(here, old_layer, old_mask)


func _vanish(on: bool, layer: int, mask: int) -> void:
	if not is_instance_valid(tian):
		return
	tian.held = on  # (frozen scenery as far as the turn is concerned: counts as resting, ignored by blasts)
	tian.visible = not on
	tian.linear_velocity = Vector2.ZERO
	tian.collision_layer = 0 if on else layer
	tian.collision_mask = 0 if on else mask


## He lands where he hit (kept on the table) and is a normal figure again.
func _land(at: Vector2, layer: int, mask: int) -> void:
	if not is_instance_valid(tian):
		return
	var rect: Rect2 = main.board.get_table_rect().grow(-(tian.radius + 6.0))
	at = Vector2(clampf(at.x, rect.position.x, rect.end.x), clampf(at.y, rect.position.y, rect.end.y))
	tian.teleport_to(at)
	_is_vanished = false
	_vanish(false, layer, mask)
	tian.visible = true
	tian.modulate.a = 1.0
	tian.linear_velocity = Vector2.ZERO


# --- Spirits ---------------------------------------------------------------------------------------------------------

func _spirits() -> void:
	await _hit_stop(true)  # time stops
	if _gone():
		return
	_flash_screen(Color.WHITE, 0.9, 0.35)
	_shake(32.0)
	await _pop_text("首领模式", GOLD, 220, 0.8)
	if _gone():
		return
	if ab.light_god:
		await _light_god()
		if _gone():
			return
	await _deer()
	if _gone():
		return
	if ab.tiger:
		await _tiger()
		if _gone():
			return


func _light_god() -> void:
	_ray_centre = _centre + Vector2(0.0, -120.0)
	_ray_color = Color(1.0, 0.9, 0.4)
	var god := _spirit(LIGHT_GOD, _ray_centre, 0.2)
	create_tween().tween_property(self, "_ray_alpha", 1.0, 0.4 / _pace())
	var grow := create_tween().set_parallel()
	grow.tween_property(god, "modulate:a", 1.0, 0.35 / _pace())
	grow.tween_property(god, "scale", Vector2.ONE * spirit_size / 1024.0 * 1.1, 0.5 / _pace()).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_flash_screen(Color(1.0, 0.95, 0.6), 0.8, 0.4)
	await _pop_text("光神", Color(1.0, 0.95, 0.5), 260, 0.7)
	if _gone():
		return
	# Every opposing figure shrinks (the ones that can be: see Figure.shrinkable).
	var foes: Array[Figure] = main.opposing_figures(team)
	for foe in foes:
		if foe.shrinkable():
			_beams.append(foe.global_position)
	await _wait(0.25)
	if _gone():
		return
	for foe in foes:
		if is_instance_valid(foe) and not foe.knocked_off and foe.shrinkable():
			foe.shrink(ab.shrink_factor, ab.shrink_factor)
			foe.show_popup("Shrunk!", Color(1.0, 0.95, 0.5))
			SpellRing.spawn(foe.get_parent(), foe.global_position, foe.radius * 2.6, Color(1.0, 0.9, 0.4), 0.5)
	_shake(16.0)
	await _wait(0.6)
	if _gone():
		return
	_beams.clear()
	var out := create_tween().set_parallel()
	out.tween_property(god, "modulate:a", 0.0, 0.4 / _pace())
	out.tween_property(self, "_ray_alpha", 0.0, 0.4 / _pace())
	await out.finished
	if _gone():
		return
	god.queue_free()


func _deer() -> void:
	await _pop_text("鹿", Color(0.98, 0.93, 0.8), 300, 0.6)
	if _gone():
		return
	_dim_screen(false)
	_freeze(false)
	var anchor := _hit_anchor()
	var first := _best_lane(anchor, Vector2.ZERO)
	await _charge(anchor, first)
	if _gone():
		return
	await _wait(0.5)
	if _gone():
		return
	anchor = _foe_centre()
	await _charge(anchor, _best_lane(anchor, first))
	if _gone():
		return
	await _wait(0.45)
	if _gone():
		return


## The direction of the lane through `anchor` that holds the most opposing figures. `avoid` (a direction, ZERO = none) keeps the
## second lane at least `min_lane_gap_degrees` away from the first. The sign points the deer toward where the figures are pushed
## (first lane: from Tian toward his target; second: from the anchor toward the middle of the figures' side).
func _best_lane(anchor: Vector2, avoid: Vector2) -> Vector2:
	var foes: Array[Figure] = main.opposing_figures(team)
	var best := _hit_dir
	var best_score := -1.0
	for i in 24:
		var dir := Vector2.from_angle(TAU * i / 24.0)
		if avoid != Vector2.ZERO and rad_to_deg(acos(clampf(absf(dir.dot(avoid)), 0.0, 1.0))) < min_lane_gap_degrees:
			continue
		var score := 0.0
		for foe in foes:
			var off := absf((foe.global_position - anchor).cross(dir))
			if off <= ab.deer_radius + foe.radius:
				score += 1.0 - off / (ab.deer_radius + foe.radius) * 0.4  # (nearer the middle of the lane counts a little more)
		if score > best_score:
			best_score = score
			best = dir
	var side := _hit_dir if avoid == Vector2.ZERO else (anchor - _centre)
	if best.dot(side) < 0.0:
		best = -best
	return best


func _hit_anchor() -> Vector2:
	if is_instance_valid(target) and not target.knocked_off:
		return target.global_position
	return _foe_centre()


func _foe_centre() -> Vector2:
	var foes: Array[Figure] = main.opposing_figures(team)
	if foes.is_empty():
		return _centre
	var sum := Vector2.ZERO
	for foe in foes:
		sum += foe.global_position
	return sum / foes.size()


## One charge of the deer along `dir` through `anchor` (passes through walls, pins and our own side; slams every opposing figure
## within `deer_radius` of its centre once).
func _charge(anchor: Vector2, dir: Vector2) -> void:
	var start := anchor - dir * 1500.0
	var end := anchor + dir * 1500.0
	var deer := _spirit(DEER, start, 1.0)
	deer.scale = Vector2.ONE * spirit_size / 1024.0 * 0.9
	deer.rotation = dir.angle() - PI / 2.0  # (the picture faces down)
	var hit := {}
	var time := 0.0
	var ghost_clock := 0.0
	var before := start
	while time < ab.deer_seconds:
		await _frame()
		if _gone():
			return
		var dt: float = get_process_delta_time() * _pace()
		time += dt
		ghost_clock += dt
		var here := start.lerp(end, pow(clampf(time / ab.deer_seconds, 0.0, 1.0), 1.4))
		deer.global_position = here
		var closest_to := func(point: Vector2) -> float:  # (the whole step is checked, so a slow frame cannot skip a figure)
			return Geometry2D.get_closest_point_to_segment(point, before, here).distance_to(point)
		if ghost_clock > 0.045:
			ghost_clock = 0.0
			_afterimage(deer)
		for foe in main.opposing_figures(team):
			if hit.has(foe.get_instance_id()):
				continue
			if not is_instance_valid(foe) or foe.knocked_off:
				continue
			if closest_to.call(foe.global_position) <= ab.deer_radius + foe.radius:
				hit[foe.get_instance_id()] = true
				foe.take_knockback(dir * ab.deer_impulse, tian)
				foe.last_touched_by = tian
				foe.play_squash(dir, -0.4, 0.3)
				main.game_feel.burst_at(foe.global_position, Color(0.98, 0.93, 0.8), 24, 650.0, 24.0)
				_shake(22.0)
				foe.show_popup("鹿!", Color(0.98, 0.93, 0.8))
		before = here
	deer.queue_free()


func _tiger() -> void:
	_freeze(true)
	_dim_screen(true)
	_flash_screen(ORANGE, 0.7, 0.3)
	_shake(26.0)
	await _pop_text("虎", ORANGE, 300, 0.6)
	if _gone():
		return
	var cat := _spirit(TIGER, _centre, 0.2)
	var grow := create_tween().set_parallel()
	grow.tween_property(cat, "modulate:a", 1.0, 0.25 / _pace())
	grow.tween_property(cat, "scale", Vector2.ONE * spirit_size / 1024.0, 0.35 / _pace()).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await _wait(0.5)
	if _gone():
		return
	# Claw slashes: three strokes, then the same the other way.
	for angle_degrees in [35.0, 145.0]:
		var dir := Vector2.from_angle(deg_to_rad(angle_degrees))
		for i in 3:
			_slash(_centre + dir.orthogonal() * (i - 1) * 70.0, dir)
			await _wait(0.07)
			if _gone():
				return
		await _wait(0.12)
		if _gone():
			return
		_flash_screen(Color(1.0, 0.8, 0.5), 0.55, 0.2)
		_shake(30.0)
	_dim_screen(false)
	_freeze(false)
	# Everything opposing is thrown away from the middle.
	for foe in main.opposing_figures(team):
		var away: Vector2 = foe.global_position - _centre
		if away.length() < 20.0:
			away = Vector2.from_angle(randf() * TAU)
		foe.take_knockback(away.normalized() * ab.tiger_impulse, tian)
		foe.last_touched_by = tian
		foe.play_squash(away.normalized(), -0.4, 0.3)
		main.game_feel.burst_at(foe.global_position, ORANGE, 22, 600.0, 18.0)
		foe.show_popup("虎!", ORANGE)
	SpellRing.spawn(main, _centre, 700.0, ORANGE, 0.6)
	await _wait(0.5)
	if _gone():
		return
	var out := create_tween()
	out.tween_property(cat, "modulate:a", 0.0, 0.4 / _pace())
	await out.finished
	if _gone():
		return
	cat.queue_free()


## One claw stroke: a thick bright line drawn across the board along `dir` through `point`, then fading.
func _slash(point: Vector2, dir: Vector2) -> void:
	var line := Line2D.new()
	line.width = 34.0
	line.default_color = Color(1.0, 0.92, 0.7)
	line.z_index = 61
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	line.add_point(to_local(point - dir * 700.0))
	line.add_point(to_local(point - dir * 700.0))
	add_child(line)
	var tween := create_tween()
	tween.tween_method(func(v: float) -> void: line.set_point_position(1, to_local(point - dir * 700.0 + dir * 1400.0 * v)), 0.0, 1.0, 0.1 / _pace())
	tween.tween_property(line, "modulate:a", 0.0, 0.35 / _pace())
	tween.tween_callback(line.queue_free)


# --- Pieces ----------------------------------------------------------------------------------------------------------

func _spirit(texture: Texture2D, at: Vector2, start_scale: float) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.global_position = at
	sprite.scale = Vector2.ONE * spirit_size / 1024.0 * start_scale
	sprite.modulate.a = 0.0 if texture != DEER else 1.0
	sprite.z_index = 58
	add_child(sprite)
	return sprite


func _afterimage(source: Sprite2D) -> void:
	var ghost := Sprite2D.new()
	ghost.texture = source.texture
	ghost.global_position = source.global_position
	ghost.rotation = source.rotation
	ghost.scale = source.scale
	ghost.modulate = Color(1.0, 1.0, 1.0, 0.45)
	ghost.z_index = 57
	add_child(ghost)
	var tween := create_tween()
	tween.tween_property(ghost, "modulate:a", 0.0, 0.3 / _pace())
	tween.tween_callback(ghost.queue_free)


func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 60
	add_child(_ui)
	_dim = _fullscreen_rect(Color(0, 0, 0, 0))
	_flash = _fullscreen_rect(Color(1, 1, 1, 0))
	_text = Label.new()
	_text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.add_theme_font_override("font", FONT)
	_text.add_theme_constant_override("outline_size", 24)
	_text.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.0))
	_text.modulate.a = 0.0
	_ui.add_child(_text)


func _fullscreen_rect(color: Color) -> ColorRect:
	var rect := ColorRect.new()
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.color = color
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(rect)
	return rect


## Big text that punches in (scale 2.4 -> 1), holds, then fades. Returns when it has finished fading.
func _pop_text(text: String, color: Color, size: int, hold: float) -> void:
	_text.text = text
	_text.add_theme_font_size_override("font_size", size)
	_text.add_theme_color_override("font_color", color)
	_text.pivot_offset = _ui.get_viewport().get_visible_rect().size / 2.0
	_text.scale = Vector2.ONE * 2.4
	_text.modulate.a = 0.0
	var tween := create_tween().set_parallel()
	tween.tween_property(_text, "scale", Vector2.ONE, 0.2 / _pace()).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_text, "modulate:a", 1.0, 0.1 / _pace())
	await tween.finished
	await _wait(hold)
	var out := create_tween()
	out.tween_property(_text, "modulate:a", 0.0, 0.25 / _pace())
	await out.finished


func _flash_screen(color: Color, peak: float, duration: float) -> void:
	_flash.color = Color(color, peak)
	var tween := create_tween()
	tween.tween_property(_flash, "color:a", 0.0, duration / _pace())


func _dim_screen(on: bool) -> void:
	create_tween().tween_property(_dim, "color:a", 0.5 if on else 0.0, 0.2 / _pace())


func _shake(amount: float) -> void:
	main.game_feel.shake(amount)


## A freeze-frame: the physics world stops (every body keeps its velocity) and the screen dims.
func _hit_stop(on: bool, seconds := 0.0) -> void:
	_freeze(on)
	_dim_screen(on)
	if seconds > 0.0:
		await _wait(seconds)
		_dim_screen(false)
	else:
		await _frame()


func _freeze(on: bool) -> void:
	if on != _frozen:
		_frozen = on
		PhysicsServer2D.set_active(not on)


func _wait(seconds: float) -> void:
	if not is_inside_tree():
		return
	await get_tree().create_timer(seconds / _pace()).timeout


func _frame() -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame


func _pace() -> float:
	return maxf(float(ab.pace) * speed_multiplier, 0.01)


static func set_speed(value: float) -> void:
	speed_multiplier = value
