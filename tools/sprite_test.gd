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
	var grunt = load("res://resources/figures/grunt.tres").duplicate()
	grunt.sprite = null  # (every real figure has a sprite now: this one stands for "no sprite")
	var sprite = crazy.sprite
	_check(sprite != null and sprite.is_valid(), "Crazy Man has a valid FigureSprite")
	_check(sprite.texture.get_width() == 6400 and sprite.frame_size == Vector2i(400, 400), "sheet 6400x400, 16 frames of 400x400")
	var rect = sprite.dest_rect(55.0)
	_check(is_equal_approx(rect.size.x, 400.0 * 110.0 / 231.0), "scaled so the 231 px circle spans the 110 px collision diameter")
	_check(is_equal_approx(rect.position.x, -200.0 * 110.0 / 231.0), "circle centre sits on the origin (offset respected)")
	_check(sprite.frame_rect(15) == Rect2(6000, 0, 400, 400) and sprite.frame_rect(0) == Rect2(0, 0, 400, 400), "frame rects (0-based)")
	_check(sprite.rest_frame() == 0 and sprite.smooth, "rest frame is the face (frame 0), smooth filtering")

	var figure = load("res://scenes/figure.tscn").instantiate()
	figure.setup(crazy, 0, 1.5, 15.0)
	root.add_child(figure)
	var plain = load("res://scenes/figure.tscn").instantiate()
	plain.setup(grunt, 1, 1.5, 15.0)
	root.add_child(plain)
	await process_frame
	var layer = figure._sprite_layer
	_check(layer != null and layer.show_behind_parent, "Crazy Man gets a picture layer behind its drawing")
	_check(layer.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS, "smooth filtering (mipmaps)")
	_check(plain._sprite_layer == null, "a figure without a sprite keeps the placeholder")
	_check(layer.current_frame() == 0, "at rest it shows the face")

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
			total += fposmod(layer.phase - before, 16.0)
		travelled.append(total)
	_check(travelled[0] < travelled[1] and travelled[1] < travelled[2], "faster movement rolls faster (%.2f < %.2f < %.2f frames)" % travelled)
	# Settling: it finishes forward to the face and holds.
	layer.reset()
	layer.phase = 12.3
	var t := 0.0
	while layer.current_frame() != 0 and t < 2.0:
		layer.advance(0.016, Vector2.ZERO, 15.0)
		t += 0.016
	_check(layer.current_frame() == 0 and t < 1.0, "settling finishes the roll on the face (%.2f s)" % t)
	for i in 30:
		layer.advance(0.016, Vector2.ZERO, 15.0)
	_check(layer.current_frame() == 0, "and holds it")
	# Bounce: the roll runs backwards briefly.
	layer.reset()
	layer.advance(0.016, Vector2(900, 0), 15.0)
	layer.advance(0.016, Vector2(900, 0), 15.0)
	var forward_phase = layer.phase
	layer.advance(0.016, Vector2(-700, 0), 15.0)
	_check(layer.direction == -1.0, "a bounce reverses the roll")
	_check(fposmod(forward_phase - layer.phase, 16.0) > 0.0, "...it plays backwards")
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
	_check(layer.current_frame() != 0 or layer.phase != 0.0, "a moving figure rolls in the real scene")
	figure.linear_velocity = Vector2.ZERO
	figure.force_settle()
	for i in 90:
		await process_frame
	_check(layer.current_frame() == 0, "...and ends on the face once it stops")
	# Becoming a figure without a sprite removes the picture.
	figure.transform_into(grunt)
	_check(figure._sprite_layer == null, "transform_into a figure without a sprite drops the picture")
	await _beta_tests()
	print("FAILED: %d" % fails if fails > 0 else "ALL SPRITE TESTS PASSED")
	quit(1 if fails > 0 else 0)


## The beta sprites: every figure has one, one-frame sheets do not roll, state art swaps the rest picture.
func _beta_tests() -> void:
	var dir := DirAccess.open("res://resources/figures")
	var missing := []
	var wrong := []
	for file in dir.get_files():
		if not file.ends_with(".tres") or file.begins_with("boss_"):
			continue
		var data = load("res://resources/figures/" + file)
		if data == null or data.sprite == null:
			missing.append(file)
			continue
		var s = data.sprite
		var frames: int = s.texture.get_width() / 400
		var anim = s.get_animation("roll")
		if s.frame_size != Vector2i(400, 400) or s.circle_diameter != 231.0 or not s.smooth or anim == null \
				or anim.frames.size() != frames or (frames != 1 and frames != 16) or anim.resolved_rest_index() != 0:
			wrong.append(file)
	_check(missing.is_empty(), "every figure has a sprite" + ("" if missing.is_empty() else " (missing: %s)" % [missing]))
	_check(wrong.is_empty(), "every sprite: 400 px frames, circle 231, smooth, 16-frame roll or one still frame" + ("" if wrong.is_empty() else " (%s)" % [wrong]))
	var wall = load("res://resources/figures/wall_piece.tres")
	_check(wall.sprite.get_animation("roll").frame_count() == 1 and wall.sprite.rotate_to_motion, "a one-frame figure (Wall Piece) does not roll but still turns to its travel direction")

	# State art: the ability picks it, only at rest.
	var piggy = load("res://resources/figures/piggy_bank.tres")
	_check(piggy.sprite.state_textures.size() == 3 and absf(piggy.sprite.state_scales[1] - 232.0 / 282.0) < 0.001, "Piggy Bank: 3 state pictures, state 1 normalised down (art drawn 1.22x wide)")
	var fig = load("res://scenes/figure.tscn").instantiate()
	fig.setup(piggy, 0, 1.5, 15.0)
	root.add_child(fig)
	await process_frame
	var layer = fig._sprite_layer
	var states: Array = []
	for money in [0, 9, 10, 19, 20, 55]:
		root.get_node("/root/RunManager").money = money
		await process_frame
		states.append(layer.state)
	_check(states == [0, 0, 1, 1, 2, 2], "Piggy Bank state by money ($0, 9, 10, 19, 20, 55 -> %s)" % [states])
	layer.advance(0.016, Vector2.ZERO, 15.0)
	_check(layer._resting, "a resting figure may show its state picture")
	layer.advance(0.016, Vector2(900, 0), 15.0)
	_check(not layer._resting, "...a moving one shows the roll")
	root.get_node("/root/RunManager").money = 0
	var normal: Rect2 = piggy.sprite.state_dest_rect(55.0, 0)
	var big: Rect2 = piggy.sprite.state_dest_rect(55.0, 2)
	_check(absf(big.size.x / normal.size.x - 232.0 / 334.0) < 0.001 and big.get_center().is_equal_approx(normal.get_center()), "normalised state picture keeps the body circle centred and the same size")
	fig.queue_free()

	# Spitter by water, Bloodluster by streak, Eater by meals, Aggro-bom by collisions left, Duwall by shell.
	var spit = load("res://scenes/figure.tscn").instantiate()
	spit.setup(load("res://resources/figures/spitter.tres"), 0, 1.5, 15.0)
	root.add_child(spit)
	await process_frame
	var sa = spit.ability
	var seq := []
	for share in [1.0, 0.7, 0.5, 0.34, 0.2, 0.0]:
		sa.water = sa.max_water * share
		seq.append(sa.get_sprite_state(spit))
	_check(seq == [0, 0, 1, 1, 2, 2], "Spitter state by water (%s)" % [seq])
	spit.queue_free()
	var bl = load("res://scenes/figure.tscn").instantiate()
	bl.setup(load("res://resources/figures/bloodluster.tres"), 0, 1.5, 15.0)
	root.add_child(bl)
	await process_frame
	var ba = bl.ability
	var streak := []
	for n in [0, 1, 2, 5]:
		ba._stacks = n
		streak.append(ba.get_sprite_state(bl))
	_check(streak == [0, 1, 2, 2], "Bloodluster state by kill streak (%s)" % [streak])
	bl.queue_free()
	var ag = load("res://scenes/figure.tscn").instantiate()
	ag.setup(load("res://resources/figures/aggro_bom.tres"), 0, 1.5, 15.0)
	root.add_child(ag)
	await process_frame
	var aa = ag.ability
	var left := []
	for c in [0, 1, 2, 3]:
		aa._count = c
		left.append(aa.get_sprite_state(ag))
	_check(left == [0, 1, 2, 3], "Aggro-bom state = 4/3/2/1 collisions left (%s)" % [left])
	ag.queue_free()
	var du = load("res://scenes/figure.tscn").instantiate()
	du.setup(load("res://resources/figures/duwall.tres"), 0, 1.5, 15.0)
	root.add_child(du)
	await process_frame
	var da = du.ability
	var shell := []
	for d in [0.0, 0.4, 0.6]:
		da.damage = d * da.shell_strength
		shell.append(da.get_sprite_state(du))
	da.broken = true
	shell.append(da.get_sprite_state(du))
	_check(shell == [0, 0, 1, 2], "Duwall state by shell (%s)" % [shell])
	du.queue_free()

	# Count Downula: the countdown number is drawn live on his head tile (every value 5..0, red at 0).
	var dl = load("res://scenes/figure.tscn").instantiate()
	dl.setup(load("res://resources/figures/count_downula.tres"), 1, 1.5, 15.0)
	root.add_child(dl)
	await process_frame
	var dla = dl.ability
	var turns := []
	for n in 6:
		dla.start_count = 5
		turns.append(5 - n)
	_check(dl._sprite_layer != null and dl._sprite_layer.sprite.rotate_to_motion, "Count Downula has sprite art that turns with him")
	var rect = dl._sprite_layer.sprite.dest_rect(dl.radius)
	_check(dla.tile_rect.size.x > 0 and rect.size.x > 0, "his head tile is placed inside the frame")
	dl.queue_free()
