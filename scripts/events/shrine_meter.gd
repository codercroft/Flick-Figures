class_name ShrineMeter
extends Control
## The Shrine to Tian Tian's meter: LOCKED part solid, PENDING part striped and lighter (at stake until the act is won).
## Only shown inside the shrine event.

var locked := 0
var pending := 0


func _init() -> void:
	custom_minimum_size = Vector2(0.0, 150.0)


func set_values(locked_value: int, pending_value: int) -> void:
	locked = clampi(locked_value, 0, 100)
	pending = clampi(pending_value, 0, 100 - locked)
	queue_redraw()


func _draw() -> void:
	var bar := Rect2(10.0, 54.0, size.x - 20.0, 56.0)
	draw_rect(bar, UiStyle.CARD)
	var locked_w := bar.size.x * locked / 100.0
	var pending_w := bar.size.x * pending / 100.0
	if locked_w > 0.0:
		draw_rect(Rect2(bar.position, Vector2(locked_w, bar.size.y)), UiStyle.ORANGE)
	if pending_w > 0.0:
		var area := Rect2(bar.position + Vector2(locked_w, 0.0), Vector2(pending_w, bar.size.y))
		var light := Color(UiStyle.ORANGE, 0.35)
		draw_rect(area, light)
		var stripe := Color(UiStyle.ORANGE, 0.9)
		var x := -bar.size.y  # diagonal stripes, clipped to the pending area
		while x < area.size.x:
			var a := Vector2(x, area.size.y)
			var b := Vector2(x + area.size.y, 0.0)
			var clip_a := _clip(a, b, area.size)
			if clip_a.size() == 2:
				draw_line(area.position + clip_a[0], area.position + clip_a[1], stripe, 4.0)
			x += 22.0
	draw_rect(bar, UiStyle.INK, false, 4.0)
	var font := UiStyle.body_font()
	var text := "Locked %d%%" % locked
	if pending > 0:
		text += "   +%d%% pending" % pending
	draw_string(font, Vector2(10.0, 36.0), text, HORIZONTAL_ALIGNMENT_LEFT, size.x - 20.0, UiStyle.ts(30), UiStyle.INK)
	draw_string(font, Vector2(10.0, 142.0), "Pending is lost unless you win this act.", HORIZONTAL_ALIGNMENT_LEFT, size.x - 20.0, UiStyle.ts(26), UiStyle.INK_SOFT)


## The part of the segment a-b inside (0,0)-size (a diagonal stripe), as [from, to] or [].
func _clip(a: Vector2, b: Vector2, box: Vector2) -> Array:
	var t0 := 0.0
	var t1 := 1.0
	var d := b - a
	for axis in 2:
		var lo := 0.0
		var hi := box[axis]
		if absf(d[axis]) < 0.0001:
			if a[axis] < lo or a[axis] > hi:
				return []
			continue
		var ta := (lo - a[axis]) / d[axis]
		var tb := (hi - a[axis]) / d[axis]
		t0 = maxf(t0, minf(ta, tb))
		t1 = minf(t1, maxf(ta, tb))
	if t0 >= t1:
		return []
	return [a + d * t0, a + d * t1]
