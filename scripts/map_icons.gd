class_name MapIcons
extends RefCounted
## Placeholder pictures for map nodes (shared by the map and the run info overlay).

const COMBAT_COLOR := Color(0.75, 0.3, 0.3)
const ELITE_COLOR := Color(0.9, 0.45, 0.1)
const SHOP_COLOR := Color(0.85, 0.7, 0.15)
const TREASURE_COLOR := Color(0.6, 0.4, 0.2)
const EVENT_COLOR := Color(0.5, 0.35, 0.8)

const DESCRIPTIONS := {
	MapNode.Type.COMBAT: "Combat: a normal fight. Win it for money and a figure to pick.",
	MapNode.Type.ELITE: "Elite: a tougher fight (optional). Wins pay more and give a relic.",
	MapNode.Type.SHOP: "Shop: spend your money on figures, relics, powers, equipment and upgrades.",
	MapNode.Type.TREASURE: "Treasure chest: every path passes exactly one. It always holds a relic.",
	MapNode.Type.BOSS: "Boss: the end of the act.",
	MapNode.Type.EVENT: "Event: something unusual happens. Take a chance, or not.",
}


## The glyph for a node type (the boss uses its own icon / label).
static func glyph_for(node_type: MapNode.Type) -> int:
	match node_type:
		MapNode.Type.ELITE:
			return UiIcons.Glyph.STAR
		MapNode.Type.SHOP:
			return UiIcons.Glyph.DOLLAR
		MapNode.Type.TREASURE:
			return UiIcons.Glyph.CHEST
		MapNode.Type.EVENT:
			return -2  # a bold question mark
	return UiIcons.Glyph.CLOSE  # combat: crossed strokes


## One map node as a square tile. `state`: "reachable" (orange, pulses), "visited" (black, with a tick) or anything else
## (white outlined, a stop you cannot reach yet). `current` rings the node you are on.
static func draw_tile(canvas: CanvasItem, font: Font, node_type: MapNode.Type, c: Vector2, r: float, state: String, current: bool,
		pulse := 0.0, boss_label := "B", boss_icon := FigureIcons.Icon.NONE) -> void:
	var rect := Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0)
	var fill := UiStyle.CARD
	var ink := UiStyle.INK_SOFT
	if state == "reachable":
		fill = UiStyle.ORANGE
		ink = UiStyle.ON_ORANGE
		canvas.draw_rect(rect.grow(7.0 + pulse), UiStyle.ORANGE, false, 5.0)
	elif state == "visited":
		fill = UiStyle.INK
		ink = UiStyle.ON_INK
	canvas.draw_rect(rect, fill)
	if state == "locked" or state == "":
		canvas.draw_rect(rect.grow(-2.0), UiStyle.INK_SOFT, false, 4.0)
	if current:
		canvas.draw_rect(rect.grow(8.0), UiStyle.INK, false, 5.0)
	var glyph := glyph_for(node_type)
	if node_type == MapNode.Type.BOSS:
		if boss_icon != FigureIcons.Icon.NONE:
			FigureIcons.draw(canvas, boss_icon, c + Vector2(0.0, -r * 0.28), r * 0.42, ink)
			canvas.draw_string(font, c + Vector2(-r, r * 0.62), boss_label, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, int(r * 0.5), ink)
		else:
			canvas.draw_string(font, c + Vector2(-r, r * 0.3), boss_label, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, int(r * 0.9), ink)
	elif glyph == -2:
		canvas.draw_string(UiStyle.body_font(), c + Vector2(-r, r * 0.42), "?", HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, int(r * 1.45), ink)
	else:
		UiIcons.draw(canvas, glyph, rect, ink, fill)
	if state == "visited":
		var badge := Rect2(rect.end - Vector2(r, r) * 0.7, Vector2(r, r) * 0.7)
		canvas.draw_rect(badge, UiStyle.ORANGE)
		UiIcons.draw(canvas, UiIcons.Glyph.CHECK, badge.grow(r * 0.06), UiStyle.ON_ORANGE, UiStyle.ORANGE)
