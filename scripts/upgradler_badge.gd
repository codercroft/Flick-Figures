class_name UpgradlerBadge
extends RefCounted
## The Upgradler's live counters drawn as little chips (icon + "4/10"): ally deaths toward the next squad upgrade, his own kills (Soul
## Harvest) and squad kills (Collective Soul Harvest, the last two only once owned). Shared by the figure in combat
## (`UpgradlerAbility.draw_overlay`) and the roster badges (`FigureBadge.counters_slot`). A counter POPS (grows a little) when it
## ticks up and FLASHES orange when it triggers an upgrade: the timestamps live in `RunManager.counter_pop` / `counter_flash`.

const POP_MS := 350.0
const FLASH_MS := 900.0
const KINDS := ["deaths", "kills", "squad"]


## The counters to show for an Upgradler ability (the upgrade flags may come from a combat copy or from a deck slot).
static func counters(ability, soul_harvest: bool, collective: bool) -> Array[Dictionary]:
	var list: Array[Dictionary] = [{"kind": "deaths", "value": RunManager.upgradler_deaths, "max": ability.deaths_needed}]
	if soul_harvest:
		list.append({"kind": "kills", "value": RunManager.upgradler_kills, "max": ability.kills_needed})
	if collective:
		list.append({"kind": "squad", "value": RunManager.upgradler_squad_kills, "max": ability.squad_kills_needed})
	return list


## The counters of the Upgradler in deck `slot` (empty when that slot is not an Upgradler).
static func for_slot(slot: int) -> Array[Dictionary]:
	if slot < 0 or slot >= RunManager.deck.size():
		return []
	var ability = RunManager.deck[slot].ability
	if ability == null or not "deaths_needed" in ability:
		return []
	return counters(ability, RunManager.slot_has_override(slot, "soul_harvest"), RunManager.slot_has_override(slot, "collective_harvest"))


## True while any counter is popping or flashing (the owner keeps redrawing).
static func animating() -> bool:
	var now := Time.get_ticks_msec()
	for kind in KINDS:
		if now - int(RunManager.counter_pop.get(kind, -100000)) < POP_MS or now - int(RunManager.counter_flash.get(kind, -100000)) < FLASH_MS:
			return true
	return false


## Draws the chips as one row centred on `center`, at most `max_width` wide, `height` tall.
static func draw(canvas: CanvasItem, center: Vector2, max_width: float, height: float, list: Array[Dictionary]) -> void:
	if list.is_empty():
		return
	var font := UiStyle.ui_font()
	# Natural size first (chips as wide as their text), then everything shrinks together if the row would not fit.
	var texts: Array[String] = []
	var widths: Array[float] = []
	var total := 0.0
	var gap := height * 0.15
	for entry in list:
		var text := "%d/%d" % [entry.value, entry.max]
		texts.append(text)
		var w := height * 1.0 + font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(height * 0.62)).x + height * 0.2
		widths.append(w)
		total += w
	total += gap * (list.size() - 1)
	var k := minf(max_width / total, 1.0)
	height *= k
	gap *= k
	total *= k
	var font_size := UiStyle.ts_capped(height * 0.62)
	var now := Time.get_ticks_msec()
	var x := center.x - total / 2.0
	for i in list.size():
		var kind: String = list[i].kind
		var chip_w: float = widths[i] * k
		var pop_age := (now - int(RunManager.counter_pop.get(kind, -100000))) / POP_MS
		var flash_age := (now - int(RunManager.counter_flash.get(kind, -100000))) / FLASH_MS
		var grow := 1.0 + (0.3 * sin(clampf(pop_age, 0.0, 1.0) * PI) if pop_age < 1.0 else 0.0)
		var flash := clampf(1.0 - flash_age, 0.0, 1.0)
		var rect := Rect2(x, center.y - height / 2.0, chip_w, height)
		rect = Rect2(rect.get_center() - rect.size * grow / 2.0, rect.size * grow)
		var fill := UiStyle.CARD.lerp(UiStyle.ORANGE, flash)
		var ink := UiStyle.INK.lerp(UiStyle.ON_ORANGE, flash)
		var box := StyleBoxFlat.new()
		box.bg_color = fill
		box.set_corner_radius_all(int(height * 0.3))
		box.set_border_width_all(maxi(int(height * 0.07), 2))
		box.border_color = UiStyle.ORANGE if flash > 0.0 else UiStyle.INK
		canvas.draw_style_box(box, rect)
		var icon_c := Vector2(rect.position.x + rect.size.y * 0.5, rect.get_center().y)
		_icon(canvas, kind, icon_c, rect.size.y * 0.3, ink)
		var text_x := rect.position.x + rect.size.y * 0.9
		canvas.draw_string(font, Vector2(text_x, rect.get_center().y + font_size * 0.35 * grow), texts[i], HORIZONTAL_ALIGNMENT_LEFT, -1, int(font_size * grow), ink)
		x += chip_w + gap


static func _icon(canvas: CanvasItem, kind: String, c: Vector2, r: float, color: Color) -> void:
	var w := maxf(r * 0.35, 1.5)
	match kind:
		"deaths":  # a ring with a cross through it (an ally lost)
			canvas.draw_arc(c, r * 0.8, 0.0, TAU, 20, color, w)
			canvas.draw_line(c + Vector2(-r, -r), c + Vector2(r, r), color, w)
			canvas.draw_line(c + Vector2(-r, r), c + Vector2(r, -r), color, w)
		"kills":  # a skull
			canvas.draw_circle(c + Vector2(0.0, -r * 0.15), r * 0.9, color)
			canvas.draw_rect(Rect2(c + Vector2(-r * 0.5, r * 0.5), Vector2(r, r * 0.6)), color)
			var eye := UiStyle.CARD
			canvas.draw_circle(c + Vector2(-r * 0.35, -r * 0.2), r * 0.25, eye)
			canvas.draw_circle(c + Vector2(r * 0.35, -r * 0.2), r * 0.25, eye)
		_:  # squad: three figures
			canvas.draw_circle(c + Vector2(0.0, -r * 0.55), r * 0.45, color)
			canvas.draw_circle(c + Vector2(-r * 0.6, r * 0.45), r * 0.45, color)
			canvas.draw_circle(c + Vector2(r * 0.6, r * 0.45), r * 0.45, color)
