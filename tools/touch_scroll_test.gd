extends SceneTree
## A drag that starts on a button scrolls the list (and does not press it); a plain tap still presses it.
## Run: godot --headless --fixed-fps 60 -s tools/touch_scroll_test.gd

var _fails := []
var _taps := []


func _check(ok: bool, what: String) -> void:
	print("  [%s] %s" % ["ok" if ok else "FAIL", what])
	if not ok:
		_fails.append(what)


func _mouse(pos: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	e.global_position = pos
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	root.push_input(e, true)


func _move(pos: Vector2, rel: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	e.relative = rel
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(e, true)


func _initialize() -> void:
	_all.call_deferred()


func _all() -> void:
	await process_frame
	var frame = load("res://scripts/screen_frame.gd").new()
	root.add_child(frame)
	await process_frame
	for i in 30:
		var b := Button.new()
		b.text = "Item %d" % i
		b.custom_minimum_size = Vector2(0, 120)
		b.pressed.connect(func(): _taps.append(i))
		frame.content.add_child(b)
	await process_frame
	await process_frame
	var scroll: ScrollContainer = frame.scroll
	var rect := scroll.get_global_rect()
	print("rect ", rect, " first button ", frame.content.get_child(0).get_global_rect(), " vis ", scroll.is_visible_in_tree())
	var start := rect.position + Vector2(rect.size.x * 0.5, 200.0)
	_check(scroll.get_v_scroll_bar().max_value > 500.0, "list is longer than the view")
	# drag up by 300 px starting on a button
	_mouse(start, true)
	await process_frame
	var pos := start
	for step in 10:
		pos += Vector2(0, -30)
		_move(pos, Vector2(0, -30))
		await process_frame
	_mouse(pos, false)
	await process_frame
	await process_frame
	_check(scroll.scroll_vertical > 150, "drag from a button scrolled (%d)" % scroll.scroll_vertical)
	_check(_taps.is_empty(), "the drag did not press a button (%s)" % [_taps])
	# plain tap
	var before := scroll.scroll_vertical
	_mouse(start, true)
	await process_frame
	_mouse(start, false)
	await process_frame
	await process_frame
	_check(_taps.size() == 1, "a tap still presses (%s)" % [_taps])
	_check(scroll.scroll_vertical == before, "a tap does not scroll")
	print("FAILED: %s" % [_fails] if not _fails.is_empty() else "ALL OK")
	quit(1 if not _fails.is_empty() else 0)
