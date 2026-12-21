class_name ExpandlerAbility
extends FigureAbility
## The Expandler (act 2 boss): a Bummer aura plus extra knockback that both GROW. After every enemy turn the aura radius AND
## the knockback he deals multiply by `growth` (1.1, compounding: about 2.6x after 10 turns, 6.7x after 20), up to `max_multiplier`
## (100x). The aura works exactly like a Bummer's (an opposing figure whose body touches it is taken over when its side
## flicks it); `FigureData.boss_body` keeps his own takeovers boss-safe. The growth is read from `Main.enemy_turns_done`, so it
## survives Rewind. Drawn: a bright pulsing ring that eases out to each new radius, and the multiplier above him.

## Aura radius at the start (px, from his center).
@export var start_aura_radius := 220.0
## Both the aura radius and the knockback dealt multiply by this after every enemy turn.
@export var growth := 1.1
## Neither goes past this multiple of its start value.
@export var max_multiplier := 100.0
## How fast the drawn ring eases toward the real radius (share per second).
@export var ring_ease := 5.0
## Enemy AI: extra score per player figure inside his aura at the end of a shot (instead of the normal Bummer bonus), and for
## hitting a player figure within `bottom_reach` px of the open bottom edge (scaled by how close it is).
@export var ai_aura_bonus := 90.0
@export var ai_bottom_bonus := 160.0
@export var bottom_reach := 450.0

var _shown_radius := 0.0
var _pulse := 0.0
var _last_mult := 1.0


## The current multiplier (1 at the start of the fight).
func multiplier() -> float:
	var combat = RunManager.combat  # (Main, or a demo stage: untyped, may lack the counter)
	var turns = combat.get("enemy_turns_done") if combat != null else null
	return minf(pow(growth, float(turns if turns != null else 0)), max_multiplier)


func current_radius() -> float:
	return start_aura_radius * multiplier()


func get_bummer_stats(_figure: Figure) -> Dictionary:
	return {"radius": current_radius(), "knockback": 0.0, "linger": 0}


func get_dealt_knockback_bonus(_figure: Figure, _other: Figure) -> float:
	return multiplier() - 1.0


func get_ai_expandler(_figure: Figure) -> Dictionary:
	return {"aura_bonus": ai_aura_bonus, "bottom_bonus": ai_bottom_bonus, "bottom_reach": bottom_reach}


func on_physics_process(figure: Figure, delta: float) -> void:
	var target := current_radius()
	if _shown_radius <= 0.0:
		_shown_radius = target
	var mult := multiplier()
	if not is_equal_approx(mult, _last_mult):
		_last_mult = mult
		_pulse = 1.0
		figure.show_popup("Aura x%.1f" % mult, Color(0.8, 0.45, 1.0))
	if absf(_shown_radius - target) > 0.5 or _pulse > 0.0:
		_shown_radius = lerpf(_shown_radius, target, clampf(ring_ease * delta, 0.0, 1.0))
		_pulse = maxf(_pulse - delta * 1.5, 0.0)
		figure.queue_redraw()


func draw_overlay(figure: Figure) -> void:
	var radius := _shown_radius if _shown_radius > 0.0 else current_radius()
	var mult := multiplier()
	var strength := clampf(0.1 + 0.05 * log(mult) / log(growth) / 10.0, 0.1, 0.3)
	figure.draw_circle(Vector2.ZERO, radius, Color(0.6, 0.2, 0.8, strength))
	figure.draw_arc(Vector2.ZERO, radius, 0.0, TAU, 96, Color(0.85, 0.5, 1.0, 0.75 + 0.25 * _pulse), 6.0 + 8.0 * _pulse, true)
	figure.draw_arc(Vector2.ZERO, radius * 0.5, 0.0, TAU, 64, Color(0.8, 0.45, 1.0, 0.2), 3.0, true)  # an inner ring marks the growth
	var font := ThemeDB.fallback_font
	var text := "x%.1f" % mult
	var size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, 40)
	var at := Vector2(-size.x / 2.0, -figure.radius - 14.0)
	figure.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, 8, Color(0.1, 0.0, 0.15))
	figure.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.ts_capped(40), Color(0.95, 0.75, 1.0))
