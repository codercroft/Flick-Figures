class_name TouchScroll
extends Node
## Lets a ScrollContainer scroll by dragging ANYWHERE, also when the finger starts on a button or card.
## (Godot gives a press to the button under it, so a drag that starts on one never reaches the scroll.)
## Attach with `TouchScroll.attach(scroll)`. A press over a tappable control is held back; if the finger
## moves more than `slop` it scrolls and the control never sees the touch, otherwise the press and the
## release are replayed to it as a normal tap. Sliders, text fields, drop-down lists and drag-and-drop
## sources are left alone (they keep their own drag).

## How far (px) the finger may move and still count as a tap.
@export var slop := 16.0

var scroll: ScrollContainer
var _held: InputEventMouseButton = null
var _start := Vector2.ZERO
var _dragging := false

const REPLAY := "touch_scroll_replay"


static func attach(target: ScrollContainer) -> TouchScroll:
	var node := TouchScroll.new()
	node.scroll = target
	target.add_child(node)
	return node


func _input(event: InputEvent) -> void:
	if scroll == null or not is_instance_valid(scroll) or event.has_meta(REPLAY):
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_held = null
			if not _usable() or not _inside(event.position):
				return
			var target := _target_at(event.position)
			if target == null or not _intercept(target):
				return
			_held = event.duplicate()
			_start = event.position
			_dragging = false
			get_viewport().set_input_as_handled()
		elif _held != null:
			get_viewport().set_input_as_handled()
			if not _dragging:
				_replay(_held, event)
			_held = null
			_dragging = false
	elif event is InputEventMouseMotion and _held != null:
		get_viewport().set_input_as_handled()
		if not _dragging and event.position.distance_to(_start) > slop:
			_dragging = true
		if _dragging:
			scroll.scroll_vertical -= int(event.relative.y)


func _usable() -> bool:
	if not scroll.is_visible_in_tree():
		return false
	var info := get_tree().root.get_node_or_null("RunInfo")
	return info == null or not info.get("is_open")


func _inside(point: Vector2) -> bool:
	var local := scroll.get_global_transform_with_canvas().affine_inverse() * point
	return Rect2(Vector2.ZERO, scroll.size).has_point(local)


## The control that would get this press: the last (topmost) visible one under the point that stops mouse events.
func _target_at(point: Vector2) -> Control:
	var found: Control = null
	var stack: Array = [scroll]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.append(child)
		var control := node as Control
		if control == null or control == scroll or not control.is_visible_in_tree():
			continue
		if control.mouse_filter != Control.MOUSE_FILTER_STOP:
			continue
		var local := control.get_global_transform_with_canvas().affine_inverse() * point
		if Rect2(Vector2.ZERO, control.size).has_point(local):
			# later in the tree = drawn on top (the stack walks children in reverse, so compare order)
			if found == null or _is_above(control, found):
				found = control
	return found


func _is_above(a: Node, b: Node) -> bool:
	if b.is_ancestor_of(a):
		return true
	if a.is_ancestor_of(b):
		return false
	# different branches: the one that comes later in the tree is on top
	var pa: Array = _path(a)
	var pb: Array = _path(b)
	var i := 0
	while i < pa.size() and i < pb.size() and pa[i] == pb[i]:
		i += 1
	if i >= pa.size() or i >= pb.size():
		return pa.size() > pb.size()
	return pa[i] > pb[i]


func _path(node: Node) -> Array:
	var indexes: Array = []
	var current := node
	while current != null and current != scroll:
		indexes.push_front(current.get_index())
		current = current.get_parent()
	return indexes


## Only plain tappable controls are intercepted.
func _intercept(target: Control) -> bool:
	if target is Slider or target is LineEdit or target is TextEdit or target is OptionButton or target is ScrollContainer or target is SpinBox:
		return false
	var node: Node = target
	while node != null and node != scroll:
		if node.has_method("_get_drag_data"):
			return false
		node = node.get_parent()
	return true


func _replay(press: InputEventMouseButton, release: InputEventMouseButton) -> void:
	press.set_meta(REPLAY, true)
	release.set_meta(REPLAY, true)
	# (the events are already in viewport coordinates, so push them in as local)
	get_viewport().push_input(press, true)
	get_viewport().push_input(release, true)
