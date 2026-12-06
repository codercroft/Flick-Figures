class_name FigureIcons
extends RefCounted
## Tiny line icons drawn on figures to hint at what they do. Pure drawing code: add a new
## entry to the enum and a new case in draw() to make another icon.

enum Icon { NONE, ARROW, SHIELD, POWER, BOMB, SPRING, BONK, BURST, MAGNET, BUMPER, MINE, SLIME, COIN,
		DOUBLE, GHOST, GLUE, SPLIT, RALLY, PIGGY, PINATA, PIN, DROPLET, SKULL, TURRET, FROWN, WALL, FLASK, ROCKET, BOLT, JAWS, FANG,
		TRIANGLE, BOX, CLUSTER, SPRAYER, MAW, REVERSE, SLICK, TWINS, BELLY, NUNCHUCK, EXPAND, BAT }


## Draws `icon` centered at `center`, roughly `size` px from the middle to the edge.
## Call from inside a CanvasItem's _draw().
static func draw(canvas: CanvasItem, icon: Icon, center: Vector2, size: float, color: Color) -> void:
	var w := maxf(size * 0.28, 2.5)  # line width
	var s := size
	match icon:
		Icon.ARROW:  # moves far: speed lines and an arrowhead
			canvas.draw_line(center + Vector2(-s, 0), center + Vector2(s, 0), color, w)
			canvas.draw_line(center + Vector2(s * 0.3, -s * 0.6), center + Vector2(s, 0), color, w)
			canvas.draw_line(center + Vector2(s * 0.3, s * 0.6), center + Vector2(s, 0), color, w)
			canvas.draw_line(center + Vector2(-s, -s * 0.6), center + Vector2(-s * 0.3, -s * 0.6), color, w)
			canvas.draw_line(center + Vector2(-s, s * 0.6), center + Vector2(-s * 0.3, s * 0.6), color, w)
		Icon.SHIELD:  # heavy, takes less knockback
			var points := PackedVector2Array([
				center + Vector2(-s, -s), center + Vector2(s, -s), center + Vector2(s, s * 0.2),
				center + Vector2(0, s), center + Vector2(-s, s * 0.2), center + Vector2(-s, -s)])
			canvas.draw_polyline(points, color, w)
		Icon.POWER:  # strong flick: two stacked chevrons
			for y in [-s * 0.5, s * 0.3]:
				canvas.draw_polyline(PackedVector2Array([
					center + Vector2(-s, y + s * 0.5), center + Vector2(0, y - s * 0.3),
					center + Vector2(s, y + s * 0.5)]), color, w)
		Icon.BOMB:  # explodes on hit
			canvas.draw_arc(center + Vector2(0, s * 0.25), s * 0.7, 0.0, TAU, 24, color, w)
			canvas.draw_line(center + Vector2(s * 0.45, -s * 0.3), center + Vector2(s * 0.8, -s * 0.8), color, w)
			canvas.draw_circle(center + Vector2(s * 0.9, -s * 0.95), w * 0.9, color)
		Icon.SPRING:  # very bouncy: zigzag
			canvas.draw_polyline(PackedVector2Array([
				center + Vector2(-s, s * 0.6), center + Vector2(-s * 0.5, -s * 0.6),
				center + Vector2(0, s * 0.6), center + Vector2(s * 0.5, -s * 0.6),
				center + Vector2(s, s * 0.6)]), color, w)
		Icon.BONK:  # takes double knockback from teammates
			canvas.draw_string(ThemeDB.fallback_font, center + Vector2(-s * 2.0, s * 0.7), "x2",
					HORIZONTAL_ALIGNMENT_CENTER, s * 4.0, int(s * 2.0), color)
		Icon.BURST:  # sneaky explosion: radial lines around a dot
			for i in 8:
				var direction := Vector2.from_angle(TAU * i / 8.0)
				canvas.draw_line(center + direction * s * 0.45, center + direction * s, color, w)
			canvas.draw_circle(center, s * 0.22, color)
		Icon.MAGNET:  # a horseshoe
			canvas.draw_arc(center + Vector2(0, s * 0.1), s * 0.7, 0.0, PI, 16, color, w)
			canvas.draw_line(center + Vector2(-s * 0.7, s * 0.1), center + Vector2(-s * 0.7, -s * 0.8), color, w)
			canvas.draw_line(center + Vector2(s * 0.7, s * 0.1), center + Vector2(s * 0.7, -s * 0.8), color, w)
		Icon.BUMPER:  # a ring with ticks pushing outward
			canvas.draw_arc(center, s * 0.55, 0.0, TAU, 20, color, w)
			for i in 4:
				var direction := Vector2.from_angle(TAU * i / 4.0 + PI / 4.0)
				canvas.draw_line(center + direction * s * 0.8, center + direction * s * 1.15, color, w)
		Icon.SLIME:  # a blob face
			canvas.draw_circle(center + Vector2(-s * 0.45, -s * 0.3), w * 0.9, color)
			canvas.draw_circle(center + Vector2(s * 0.45, -s * 0.3), w * 0.9, color)
			canvas.draw_arc(center + Vector2(0, s * 0.05), s * 0.6, 0.3, PI - 0.3, 12, color, w)
		Icon.COIN:  # a coin with a dollar sign
			canvas.draw_arc(center, s * 0.95, 0.0, TAU, 24, color, w)
			canvas.draw_string(ThemeDB.fallback_font, center + Vector2(-s, s * 0.55), "$",
					HORIZONTAL_ALIGNMENT_CENTER, s * 2.0, int(s * 1.7), color)
		Icon.MINE:  # a round mine with spikes
			canvas.draw_circle(center, s * 0.5, color)
			for i in 8:
				var spike := Vector2.from_angle(TAU * i / 8.0)
				canvas.draw_line(center + spike * s * 0.5, center + spike * s * 0.95, color, w)
		Icon.REVERSE:  # a U-turn arrow
			canvas.draw_arc(center + Vector2(s * 0.1, 0), s * 0.6, -PI / 2.0, PI / 2.0, 14, color, w)
			canvas.draw_line(center + Vector2(s * 0.1, -s * 0.6), center + Vector2(-s * 0.5, -s * 0.6), color, w)
			canvas.draw_polyline(PackedVector2Array([center + Vector2(-s * 0.1, s * 0.25), center + Vector2(-s * 0.55, s * 0.6),
					center + Vector2(-s * 0.1, s * 0.95)]), color, w)
		Icon.DOUBLE:  # two chevrons: two flicks
			for x in [-s * 0.5, s * 0.3]:
				canvas.draw_polyline(PackedVector2Array([
					center + Vector2(x, -s * 0.7), center + Vector2(x + s * 0.6, 0),
					center + Vector2(x, s * 0.7)]), color, w)
		Icon.GHOST:  # a sheet ghost
			canvas.draw_arc(center + Vector2(0, -s * 0.1), s * 0.7, PI, TAU, 14, color, w)
			canvas.draw_line(center + Vector2(-s * 0.7, -s * 0.1), center + Vector2(-s * 0.7, s * 0.8), color, w)
			canvas.draw_line(center + Vector2(s * 0.7, -s * 0.1), center + Vector2(s * 0.7, s * 0.8), color, w)
			canvas.draw_polyline(PackedVector2Array([
				center + Vector2(-s * 0.7, s * 0.8), center + Vector2(-s * 0.35, s * 0.5),
				center + Vector2(0, s * 0.8), center + Vector2(s * 0.35, s * 0.5),
				center + Vector2(s * 0.7, s * 0.8)]), color, w)
		Icon.GLUE:  # two circles stuck together
			canvas.draw_arc(center + Vector2(-s * 0.5, 0), s * 0.5, 0.0, TAU, 14, color, w)
			canvas.draw_arc(center + Vector2(s * 0.5, 0), s * 0.5, 0.0, TAU, 14, color, w)
		Icon.SPLIT:  # one stem splitting in two
			canvas.draw_line(center + Vector2(0, s), center + Vector2(0, 0), color, w)
			canvas.draw_line(center, center + Vector2(-s * 0.8, -s * 0.8), color, w)
			canvas.draw_line(center, center + Vector2(s * 0.8, -s * 0.8), color, w)
		Icon.RALLY:  # an arrow up with side ticks: the team moves up
			canvas.draw_line(center + Vector2(0, s), center + Vector2(0, -s), color, w)
			canvas.draw_line(center + Vector2(-s * 0.5, -s * 0.4), center + Vector2(0, -s), color, w)
			canvas.draw_line(center + Vector2(s * 0.5, -s * 0.4), center + Vector2(0, -s), color, w)
			canvas.draw_line(center + Vector2(-s * 0.9, s * 0.3), center + Vector2(-s * 0.9, -s * 0.4), color, w)
			canvas.draw_line(center + Vector2(s * 0.9, s * 0.3), center + Vector2(s * 0.9, -s * 0.4), color, w)
		Icon.PIGGY:  # a round body with a coin slot
			canvas.draw_arc(center + Vector2(0, s * 0.15), s * 0.85, 0.0, TAU, 20, color, w)
			canvas.draw_line(center + Vector2(-s * 0.35, -s * 0.3), center + Vector2(s * 0.35, -s * 0.3), color, w)
		Icon.PINATA:  # a hanging diamond
			canvas.draw_line(center + Vector2(0, -s), center + Vector2(0, -s * 0.5), color, w)
			canvas.draw_polyline(PackedVector2Array([
				center + Vector2(0, -s * 0.5), center + Vector2(s * 0.8, s * 0.1),
				center + Vector2(0, s * 0.9), center + Vector2(-s * 0.8, s * 0.1),
				center + Vector2(0, -s * 0.5)]), color, w)
		Icon.PIN:  # a map pin: a round head on a needle
			canvas.draw_circle(center + Vector2(0, -s * 0.35), s * 0.5, color)
			canvas.draw_line(center + Vector2(0, s * 0.1), center + Vector2(0, s), color, w)
		Icon.DROPLET:  # a juice drop with a trail dash
			canvas.draw_arc(center + Vector2(s * 0.2, s * 0.2), s * 0.6, 0.0, TAU, 20, color, w)
			canvas.draw_line(center + Vector2(s * 0.2, -s * 0.4), center + Vector2(s * 0.2, -s * 0.95), color, w)
			canvas.draw_line(center + Vector2(-s, s * 0.2), center + Vector2(-s * 0.6, s * 0.2), color, w)
		Icon.WALL:  # a short wall with two feet
			canvas.draw_line(center + Vector2(-s, -s * 0.2), center + Vector2(s, -s * 0.2), color, w * 2.2)
			canvas.draw_line(center + Vector2(-s * 0.7, s * 0.1), center + Vector2(-s * 0.7, s * 0.9), color, w)
			canvas.draw_line(center + Vector2(s * 0.7, s * 0.1), center + Vector2(s * 0.7, s * 0.9), color, w)
		Icon.FLASK:  # a round flask with a neck
			canvas.draw_arc(center + Vector2(0, s * 0.35), s * 0.6, 0.0, TAU, 16, color, w)
			canvas.draw_line(center + Vector2(0, -s * 0.25), center + Vector2(0, -s), color, w)
			canvas.draw_line(center + Vector2(-s * 0.3, -s), center + Vector2(s * 0.3, -s), color, w)
		Icon.ROCKET:  # a small rocket pointing up
			canvas.draw_polyline(PackedVector2Array([center + Vector2(0, -s), center + Vector2(s * 0.45, s * 0.3), center + Vector2(-s * 0.45, s * 0.3), center + Vector2(0, -s)]), color, w)
			canvas.draw_line(center + Vector2(0, s * 0.45), center + Vector2(0, s), color, w)
		Icon.BOLT:  # a lightning bolt
			canvas.draw_polyline(PackedVector2Array([center + Vector2(s * 0.3, -s), center + Vector2(-s * 0.4, s * 0.1), center + Vector2(s * 0.2, s * 0.1), center + Vector2(-s * 0.3, s)]), color, w)
		Icon.JAWS:  # open jaws with teeth
			canvas.draw_arc(center + Vector2(0, -s * 0.1), s * 0.8, PI, TAU, 12, color, w)
			canvas.draw_arc(center + Vector2(0, s * 0.1), s * 0.8, 0.0, PI, 12, color, w)
			for i in 3:
				canvas.draw_line(center + Vector2(-s * 0.4 + i * s * 0.4, -s * 0.1), center + Vector2(-s * 0.4 + i * s * 0.4, s * 0.15), color, w * 0.6)
		Icon.FANG:  # two fangs
			canvas.draw_polyline(PackedVector2Array([center + Vector2(-s * 0.6, -s * 0.6), center + Vector2(-s * 0.4, s * 0.8), center + Vector2(-s * 0.1, -s * 0.6)]), color, w)
			canvas.draw_polyline(PackedVector2Array([center + Vector2(s * 0.1, -s * 0.6), center + Vector2(s * 0.4, s * 0.8), center + Vector2(s * 0.6, -s * 0.6)]), color, w)
		Icon.FROWN:  # a round face with a downturned mouth
			canvas.draw_arc(center, s * 0.9, 0.0, TAU, 20, color, w)
			canvas.draw_circle(center + Vector2(-s * 0.3, -s * 0.2), w * 0.8, color)
			canvas.draw_circle(center + Vector2(s * 0.3, -s * 0.2), w * 0.8, color)
			canvas.draw_arc(center + Vector2(0, s * 0.7), s * 0.4, PI * 1.15, PI * 1.85, 10, color, w)
		Icon.TURRET:  # a round base with a gun barrel
			canvas.draw_arc(center + Vector2(0, s * 0.35), s * 0.55, 0.0, TAU, 16, color, w)
			canvas.draw_line(center + Vector2(0, s * 0.1), center + Vector2(0, -s * 0.95), color, w * 1.5)
			canvas.draw_line(center + Vector2(-s * 0.8, s * 0.95), center + Vector2(s * 0.8, s * 0.95), color, w)
		Icon.TRIANGLE:  # a triangle with curved-in sides (Trangle)
			var tips := [Vector2(0, -s), Vector2(s * 0.95, s * 0.8), Vector2(-s * 0.95, s * 0.8)]
			var outline := PackedVector2Array()
			for i in 3:
				var a: Vector2 = tips[i]
				var b: Vector2 = tips[(i + 1) % 3]
				var control := (a + b) * 0.5 * 0.15
				for step in 7:
					var t := step / 7.0
					outline.append(center + a * (1.0 - t) * (1.0 - t) + control * 2.0 * t * (1.0 - t) + b * t * t)
			outline.append(outline[0])
			canvas.draw_polyline(outline, color, w)
		Icon.BOX:  # a square box with a diamond inside (Mad Creator)
			canvas.draw_rect(Rect2(center - Vector2(s, s) * 0.85, Vector2(s, s) * 1.7), color, false, w)
			canvas.draw_polyline(PackedVector2Array([center + Vector2(0, -s * 0.45), center + Vector2(s * 0.45, 0), center + Vector2(0, s * 0.45), center + Vector2(-s * 0.45, 0), center + Vector2(0, -s * 0.45)]), color, w * 0.8)
		Icon.CLUSTER:  # three small balls together
			canvas.draw_arc(center + Vector2(-s * 0.45, s * 0.4), s * 0.42, 0.0, TAU, 12, color, w)
			canvas.draw_arc(center + Vector2(s * 0.45, s * 0.4), s * 0.42, 0.0, TAU, 12, color, w)
			canvas.draw_arc(center + Vector2(0, -s * 0.45), s * 0.42, 0.0, TAU, 12, color, w)
		Icon.SPRAYER:  # a nozzle with three spray lines
			canvas.draw_line(center + Vector2(-s, 0), center + Vector2(-s * 0.3, 0), color, w * 1.6)
			for a in [-0.5, 0.0, 0.5]:
				canvas.draw_line(center + Vector2(-s * 0.1, 0), center + Vector2(s, 0).rotated(a), color, w * 0.7)
		Icon.SLICK:  # a glossy drop with a shine (Slippery Jim)
			canvas.draw_polyline(PackedVector2Array([center + Vector2(0, -s), center + Vector2(s * 0.7, s * 0.3), center + Vector2(s * 0.45, s * 0.8),
					center + Vector2(-s * 0.45, s * 0.8), center + Vector2(-s * 0.7, s * 0.3), center + Vector2(0, -s)]), color, w)
			canvas.draw_arc(center + Vector2(0, s * 0.2), s * 0.4, deg_to_rad(110.0), deg_to_rad(190.0), 8, color, w * 0.7)
		Icon.TWINS:  # two round bombs side by side with fuses (Bomb Duo)
			canvas.draw_arc(center + Vector2(-s * 0.5, s * 0.3), s * 0.5, 0.0, TAU, 14, color, w)
			canvas.draw_arc(center + Vector2(s * 0.5, s * 0.3), s * 0.5, 0.0, TAU, 14, color, w)
			canvas.draw_line(center + Vector2(-s * 0.5, -s * 0.2), center + Vector2(-s * 0.3, -s * 0.8), color, w * 0.7)
			canvas.draw_line(center + Vector2(s * 0.5, -s * 0.2), center + Vector2(s * 0.7, -s * 0.8), color, w * 0.7)
		Icon.NUNCHUCK:  # two knobs joined by a rope
			canvas.draw_circle(center + Vector2(-s * 0.6, 0), s * 0.32, color)
			canvas.draw_circle(center + Vector2(s * 0.6, 0), s * 0.32, color)
			canvas.draw_polyline(PackedVector2Array([center + Vector2(-s * 0.3, 0), center + Vector2(-s * 0.1, -s * 0.3), center + Vector2(s * 0.1, s * 0.3), center + Vector2(s * 0.3, 0)]), color, w * 0.7)
		Icon.EXPAND:  # an aura: a body with two growing rings (the Expandler)
			canvas.draw_circle(center, s * 0.28, color)
			canvas.draw_arc(center, s * 0.58, 0.0, TAU, 16, color, w * 0.8)
			canvas.draw_arc(center, s * 0.92, 0.0, TAU, 20, color, w * 0.6)
		Icon.BAT:  # a small body with a bat swinging out
			canvas.draw_arc(center + Vector2(-s * 0.35, s * 0.3), s * 0.38, 0.0, TAU, 12, color, w)
			canvas.draw_line(center + Vector2(-s * 0.1, s * 0.05), center + Vector2(s * 0.8, -s * 0.8), color, w * 1.6)
		Icon.BELLY:  # a big round belly with a belly button (Fat Man)
			canvas.draw_arc(center, s * 0.9, 0.0, TAU, 20, color, w)
			canvas.draw_arc(center + Vector2(0, s * 0.1), s * 0.2, 0.0, TAU, 10, color, w * 0.8)
		Icon.MAW:  # a big open mouth ring with a dot inside
			canvas.draw_arc(center, s * 0.9, 0.0, TAU, 20, color, w)
			canvas.draw_circle(center, s * 0.28, color)
		Icon.SKULL:  # a skull: round head, two eyes, jaw
			canvas.draw_arc(center + Vector2(0, -s * 0.15), s * 0.75, 0.0, TAU, 20, color, w)
			canvas.draw_circle(center + Vector2(-s * 0.3, -s * 0.2), w * 0.9, color)
			canvas.draw_circle(center + Vector2(s * 0.3, -s * 0.2), w * 0.9, color)
			canvas.draw_line(center + Vector2(-s * 0.35, s * 0.75), center + Vector2(s * 0.35, s * 0.75), color, w)
			canvas.draw_line(center + Vector2(0, s * 0.45), center + Vector2(0, s * 0.95), color, w * 0.7)
