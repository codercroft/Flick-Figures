extends SceneTree
## Sprite system test: godot --headless -s tools/sprite_test.gd
## Checks the FigureSprite maths (scale to the collision radius, frame rects), the roll animation (rest face, speed
## dependent rolling, finishing to the face, bounce reversal, turning to the direction of travel) and that only
## figures with a sprite get the picture layer.
var fails := 0


func _check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _initialize() -> void:
	await process_frame
	var crazy = load("res://resources/figures/crazy_man.tres")
	var grunt = load("res://resources/figures/grunt.tres")
	var sprite = crazy.sprite
	_check(sprite != null and sprite.is_valid(), "Crazy Man has a valid FigureSprite")
	_check(sprite.texture.get_width() == 2448 and sprite.frame_size == Vector2i(272, 272), "sheet 2448x272, frames 272x272")
	var rect = sprite.dest_rect(55.0)
	_check(is_equal_approx(rect.size.x, 272.0 * 110.0 / 268.0), "scaled so the 268 px circle spans the 110 px collision diameter")
	_check(is_equal_approx(rect.position.x, -(136.0 - 4.0) * 110.0 / 268.0), "circle centre sits on the origin (offset respected)")
	_check(sprite.frame_rect(8) == Rect2(2176, 0, 272, 272) and sprite.frame_rect(0) == Rect2(0, 0, 272, 272), "frame rects (0-based)")
	_check(sprite.rest_frame() == 8, "rest frame is the face (9th frame)")

	var figure = load("res://scenes/figure.tscn").instantiate()
	figure.setup(crazy, 0, 1.5, 15.0)
	root.add_child(figure)
	var plain = load("res://scenes/figure.tscn").instantiate()
	plain.setup(grunt, 1, 1.5, 15.0)
	root.add_child(plain)
	await process_frame
	var layer = figure._sprite_layer
	_check(layer != null and layer.show_behind_parent, "Crazy Man gets a picture layer behind its drawing")
	_check(layer.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "nearest-neighbor filtering")
	_check(plain._sprite_layer == null, "a figure without a sprite keeps the placeholder")
	_check(layer.current_frame() == 8, "at rest it shows the face")

	# Rolling: faster = quicker.
	var speeds := [300.0, 900.0, 1800.0]
	var travelled := []
	for speed in speeds:
		layer.reset()
		layer.phase = 0.0
		var start = layer.phase
		var total := 0.0
		for i in 6:
			var before = layer.phase
			layer.advance(0.01, Vector2(speed, 0.0), 15.0)
			total += fposmod(layer.phase - before, 9.0)
		travelled.append(total)
	_check(travelled[0] < travelled[1] and travelled[1] < travelled[2], "faster movement rolls faster (%.2f < %.2f < %.2f frames)" % travelled)
	# Settling: it finishes forward to the face and holds.
	layer.reset()
	layer.phase = 2.3
	var t := 0.0
	while layer.current_frame() != 8 and t < 2.0:
		layer.advance(0.016, Vector2.ZERO, 15.0)
		t += 0.016
	_check(layer.current_frame() == 8 and t < 1.0, "settling finishes the roll on the face (%.2f s)" % t)
	for i in 30:
		layer.advance(0.016, Vector2.ZERO, 15.0)
	_check(layer.current_frame() == 8, "and holds it")
	# Bounce: the roll runs backwards briefly.
	layer.reset()
	layer.advance(0.016, Vector2(900, 0), 15.0)
	layer.advance(0.016, Vector2(900, 0), 15.0)
	var forward_phase = layer.phase
	layer.advance(0.016, Vector2(-700, 0), 15.0)
	_check(layer.direction == -1.0, "a bounce reverses the roll")
	_check(fposmod(forward_phase - layer.phase, 9.0) > 0.0, "...it plays backwards")
	for i in 20:
		layer.advance(0.016, Vector2(-700, 0), 15.0)
	_check(layer.direction == 1.0, "...then rolls forward again")
	# Facing the direction of travel (the art rolls toward 'down').
	layer.reset()
	for i in 90:
		layer.advance(0.016, Vector2(0, 900), 15.0)
	_check(absf(layer.angle) < 0.05, "moving down: the picture is upright")
	for i in 120:
		layer.advance(0.016, Vector2(900, 0), 15.0)
	_check(absf(angle_difference(layer.angle, -PI / 2)) < 0.05, "moving right: turned a quarter turn")
	for i in 120:
		layer.advance(0.016, Vector2.ZERO, 15.0)
	_check(absf(layer.angle) < 0.05, "at rest it turns back upright")

	# Running in the real tree (draw calls included) and a moving figure rolls.
	figure.global_position = Vector2(400, 400)
	figure.linear_velocity = Vector2(900, 0)
	figure.linear_damp = 0.0
	for i in 20:
		await physics_frame
		await process_frame
	_check(layer.current_frame() != 8 or layer.phase != 8.0, "a moving figure rolls in the real scene")
	figure.linear_velocity = Vector2.ZERO
	figure.force_settle()
	for i in 90:
		await process_frame
	_check(layer.current_frame() == 8, "...and ends on the face once it stops")
	# Becoming a Grunt removes the picture.
	figure.transform_into(grunt)
	_check(figure._sprite_layer == null, "transform_into a figure without a sprite drops the picture")
	print("FAILED: %d" % fails if fails > 0 else "ALL SPRITE TESTS PASSED")
	quit(1 if fails > 0 else 0)
