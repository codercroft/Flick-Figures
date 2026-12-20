class_name UiIcons
extends RefCounted
## The UI icon set: bold geometric glyphs drawn in code (thick strokes with square caps, no gradients, no
## textures), so they stay sharp at any size. All original. `draw()` paints one glyph inside a rect.
## Glyphs sit in square tiles (`IconTile`); change a glyph here and every tile follows.

enum Glyph { BACK, NEXT, OPEN, CLOSE, CHECK, PLUS, MENU, MAP, BAG, SOUND, MUTE, STAR, SUN, COIN, SHIELD, DROP, AURA, LOCK,
		DIAMOND, BOLT, TARGET, HOME, GEAR, SKULL, FLAG, CHEST, DOLLAR, BOOK, RESET }

## Glyphs used for relic tiles (a relic always gets the same one, picked from its name).
const RELIC_GLYPHS := [Glyph.STAR, Glyph.SUN, Glyph.COIN, Glyph.SHIELD, Glyph.DROP, Glyph.BOLT, Glyph.DIAMOND, Glyph.AURA,
		Glyph.TARGET, Glyph.FLAG]


static func relic_glyph(relic_name: String) -> int:
	return RELIC_GLYPHS[absi(relic_name.hash()) % RELIC_GLYPHS.size()]


## Paints `glyph` inside `rect` (with some padding) in `color`; `bg` is the tile color (for cut-outs).
static func draw(ci: CanvasItem, glyph: int, rect: Rect2, color: Color, bg: Color) -> void:
	var side := minf(rect.size.x, rect.size.y)
	var box := Rect2(rect.get_center() - Vector2(side, side) * 0.5, Vector2(side, side)).grow(-side * 0.2)
	var t := side * 0.13  # stroke thickness
	var s := func(a: Vector2, b: Vector2) -> void: _stroke(ci, _at(box, a), _at(box, b), t, color)
	match glyph:
		Glyph.BACK:
			s.call(Vector2(0.0, 0.5), Vector2(1.0, 0.5))
			s.call(Vector2(0.0, 0.5), Vector2(0.45, 0.05))
			s.call(Vector2(0.0, 0.5), Vector2(0.45, 0.95))
		Glyph.NEXT:
			s.call(Vector2(0.0, 0.5), Vector2(1.0, 0.5))
			s.call(Vector2(1.0, 0.5), Vector2(0.55, 0.05))
			s.call(Vector2(1.0, 0.5), Vector2(0.55, 0.95))
		Glyph.OPEN:
			s.call(Vector2(0.05, 0.95), Vector2(0.95, 0.05))
			s.call(Vector2(0.3, 0.05), Vector2(0.95, 0.05))
			s.call(Vector2(0.95, 0.05), Vector2(0.95, 0.7))
		Glyph.CLOSE:
			s.call(Vector2(0.05, 0.05), Vector2(0.95, 0.95))
			s.call(Vector2(0.95, 0.05), Vector2(0.05, 0.95))
		Glyph.CHECK:
			s.call(Vector2(0.0, 0.55), Vector2(0.35, 0.9))
			s.call(Vector2(0.35, 0.9), Vector2(1.0, 0.1))
		Glyph.PLUS:
			s.call(Vector2(0.0, 0.5), Vector2(1.0, 0.5))
			s.call(Vector2(0.5, 0.0), Vector2(0.5, 1.0))
		Glyph.MENU:
			s.call(Vector2(0.0, 0.1), Vector2(1.0, 0.1))
			s.call(Vector2(0.0, 0.5), Vector2(1.0, 0.5))
			s.call(Vector2(0.0, 0.9), Vector2(1.0, 0.9))
		Glyph.MAP:
			var nodes := [Vector2(0.14, 0.5), Vector2(0.86, 0.14), Vector2(0.86, 0.86)]
			s.call(nodes[0], nodes[1])
			s.call(nodes[0], nodes[2])
			for n in nodes:
				var c := _at(box, n)
				ci.draw_rect(Rect2(c - Vector2(t, t) * 1.1, Vector2(t, t) * 2.2), color)
		Glyph.BAG:
			ci.draw_rect(Rect2(_at(box, Vector2(0.0, 0.32)), box.size * Vector2(1.0, 0.68)), color)
			s.call(Vector2(0.3, 0.3), Vector2(0.3, 0.02))
			s.call(Vector2(0.3, 0.02), Vector2(0.7, 0.02))
			s.call(Vector2(0.7, 0.02), Vector2(0.7, 0.3))
			ci.draw_rect(Rect2(_at(box, Vector2(0.42, 0.52)), box.size * Vector2(0.16, 0.16)), bg)
		Glyph.SOUND, Glyph.MUTE:
			ci.draw_colored_polygon(_pts(box, [Vector2(0.0, 0.34), Vector2(0.24, 0.34), Vector2(0.55, 0.06), Vector2(0.55, 0.94),
					Vector2(0.24, 0.66), Vector2(0.0, 0.66)]), color)
			if glyph == Glyph.SOUND:
				s.call(Vector2(0.72, 0.3), Vector2(0.88, 0.5))
				s.call(Vector2(0.88, 0.5), Vector2(0.72, 0.7))
			else:
				s.call(Vector2(0.72, 0.3), Vector2(1.0, 0.7))
				s.call(Vector2(1.0, 0.3), Vector2(0.72, 0.7))
		Glyph.STAR:
			s.call(Vector2(0.0, 0.5), Vector2(1.0, 0.5))
			s.call(Vector2(0.5, 0.0), Vector2(0.5, 1.0))
			s.call(Vector2(0.12, 0.12), Vector2(0.88, 0.88))
			s.call(Vector2(0.88, 0.12), Vector2(0.12, 0.88))
		Glyph.SUN:
			var c := box.get_center()
			ci.draw_circle(c, box.size.x * 0.24, color)
			for i in 8:
				var d := Vector2.RIGHT.rotated(i * PI / 4.0)
				_stroke(ci, c + d * box.size.x * 0.38, c + d * box.size.x * 0.52, t, color)
		Glyph.DOLLAR:  # a bold, angular dollar sign (shop nodes)
			s.call(Vector2(0.5, -0.05), Vector2(0.5, 0.2))
			s.call(Vector2(0.5, 0.8), Vector2(0.5, 1.05))
			s.call(Vector2(0.82, 0.2), Vector2(0.2, 0.2))
			s.call(Vector2(0.2, 0.2), Vector2(0.2, 0.5))
			s.call(Vector2(0.2, 0.5), Vector2(0.8, 0.5))
			s.call(Vector2(0.8, 0.5), Vector2(0.8, 0.8))
			s.call(Vector2(0.8, 0.8), Vector2(0.18, 0.8))
		Glyph.COIN:
			var c := box.get_center()
			ci.draw_arc(c, box.size.x * 0.46, 0.0, TAU, 40, color, t)
			s.call(Vector2(0.64, 0.34), Vector2(0.36, 0.34))
			s.call(Vector2(0.36, 0.34), Vector2(0.36, 0.5))
			s.call(Vector2(0.36, 0.5), Vector2(0.64, 0.5))
			s.call(Vector2(0.64, 0.5), Vector2(0.64, 0.66))
			s.call(Vector2(0.64, 0.66), Vector2(0.36, 0.66))
		Glyph.SHIELD:
			ci.draw_colored_polygon(_pts(box, [Vector2(0.06, 0.02), Vector2(0.94, 0.02), Vector2(0.94, 0.5), Vector2(0.5, 1.0),
					Vector2(0.06, 0.5)]), color)
		Glyph.DROP:
			var c := _at(box, Vector2(0.5, 0.64))
			ci.draw_circle(c, box.size.x * 0.36, color)
			ci.draw_colored_polygon(_pts(box, [Vector2(0.5, 0.0), Vector2(0.15, 0.55), Vector2(0.85, 0.55)]), color)
		Glyph.AURA:
			var cell := box.size.x / 4.0
			for gx in 4:
				for gy in 4:
					ci.draw_rect(Rect2(box.position + Vector2(gx, gy) * cell + Vector2(cell, cell) * 0.12, Vector2(cell, cell) * 0.76), color)
		Glyph.LOCK:
			ci.draw_rect(Rect2(_at(box, Vector2(0.05, 0.42)), box.size * Vector2(0.9, 0.58)), color)
			s.call(Vector2(0.28, 0.42), Vector2(0.28, 0.1))
			s.call(Vector2(0.28, 0.1), Vector2(0.72, 0.1))
			s.call(Vector2(0.72, 0.1), Vector2(0.72, 0.42))
		Glyph.DIAMOND:
			ci.draw_colored_polygon(_pts(box, [Vector2(0.5, 0.0), Vector2(1.0, 0.5), Vector2(0.5, 1.0), Vector2(0.0, 0.5)]), color)
		Glyph.BOLT:
			ci.draw_colored_polygon(_pts(box, [Vector2(0.62, 0.0), Vector2(0.1, 0.58), Vector2(0.45, 0.58), Vector2(0.34, 1.0),
					Vector2(0.9, 0.38), Vector2(0.55, 0.38)]), color)
		Glyph.TARGET:
			var c := box.get_center()
			ci.draw_arc(c, box.size.x * 0.44, 0.0, TAU, 40, color, t)
			ci.draw_rect(Rect2(c - Vector2(t, t) * 0.9, Vector2(t, t) * 1.8), color)
		Glyph.HOME:
			ci.draw_colored_polygon(_pts(box, [Vector2(0.5, 0.0), Vector2(1.0, 0.45), Vector2(0.0, 0.45)]), color)
			ci.draw_rect(Rect2(_at(box, Vector2(0.14, 0.45)), box.size * Vector2(0.72, 0.55)), color)
			ci.draw_rect(Rect2(_at(box, Vector2(0.42, 0.65)), box.size * Vector2(0.16, 0.35)), bg)
		Glyph.GEAR:
			var c := box.get_center()
			for i in 4:
				var d := Vector2.RIGHT.rotated(i * PI / 4.0) * box.size.x * 0.5
				_stroke(ci, c - d, c + d, t * 1.5, color)
			ci.draw_circle(c, box.size.x * 0.3, color)
			ci.draw_circle(c, box.size.x * 0.13, bg)
		Glyph.SKULL:
			ci.draw_rect(Rect2(_at(box, Vector2(0.05, 0.0)), box.size * Vector2(0.9, 0.7)), color)
			ci.draw_rect(Rect2(_at(box, Vector2(0.25, 0.7)), box.size * Vector2(0.5, 0.3)), color)
			ci.draw_rect(Rect2(_at(box, Vector2(0.2, 0.25)), box.size * Vector2(0.2, 0.22)), bg)
			ci.draw_rect(Rect2(_at(box, Vector2(0.6, 0.25)), box.size * Vector2(0.2, 0.22)), bg)
		Glyph.FLAG:
			s.call(Vector2(0.15, 0.0), Vector2(0.15, 1.0))
			ci.draw_colored_polygon(_pts(box, [Vector2(0.15, 0.04), Vector2(0.95, 0.24), Vector2(0.15, 0.5)]), color)
		Glyph.BOOK:  # an open book: two pages and a spine
			ci.draw_colored_polygon(_pts(box, [Vector2(0.0, 0.12), Vector2(0.46, 0.2), Vector2(0.46, 0.95), Vector2(0.0, 0.85)]), color)
			ci.draw_colored_polygon(_pts(box, [Vector2(1.0, 0.12), Vector2(0.54, 0.2), Vector2(0.54, 0.95), Vector2(1.0, 0.85)]), color)
			s.call(Vector2(0.1, 0.38), Vector2(0.38, 0.44))
			s.call(Vector2(0.9, 0.38), Vector2(0.62, 0.44))
		Glyph.RESET:  # a circular arrow (restart the fight)
			var c := box.get_center()
			var r := box.size.x * 0.4
			ci.draw_arc(c, r, deg_to_rad(-60.0), deg_to_rad(235.0), 32, color, t)
			var tip := c + Vector2.from_angle(deg_to_rad(-60.0)) * r
			ci.draw_colored_polygon(PackedVector2Array([tip + Vector2(t * 1.9, -t * 0.4), tip + Vector2(-t * 0.4, -t * 1.9), tip + Vector2(-t * 1.2, t * 1.6)]), color)
		Glyph.CHEST:
			ci.draw_rect(Rect2(_at(box, Vector2(0.0, 0.3)), box.size * Vector2(1.0, 0.7)), color)
			ci.draw_rect(Rect2(_at(box, Vector2(0.0, 0.3)), box.size * Vector2(1.0, 0.12)), bg)
			ci.draw_rect(Rect2(_at(box, Vector2(0.42, 0.5)), box.size * Vector2(0.16, 0.2)), bg)
			ci.draw_colored_polygon(_pts(box, [Vector2(0.1, 0.3), Vector2(0.9, 0.3), Vector2(0.7, 0.02), Vector2(0.3, 0.02)]), color)


static func _at(box: Rect2, unit: Vector2) -> Vector2:
	return box.position + box.size * unit


static func _pts(box: Rect2, units: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for u in units:
		out.append(_at(box, u))
	return out


## A thick line with square caps (drawn as a rotated rectangle that sticks out half a thickness at each end).
static func _stroke(ci: CanvasItem, a: Vector2, b: Vector2, width: float, color: Color) -> void:
	var dir := (b - a).normalized()
	if dir == Vector2.ZERO:
		return
	var side := dir.orthogonal() * width * 0.5
	var ext := dir * width * 0.5
	ci.draw_colored_polygon(PackedVector2Array([a - ext + side, b + ext + side, b + ext - side, a - ext - side]), color)
