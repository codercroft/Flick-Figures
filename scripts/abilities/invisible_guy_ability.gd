class_name InvisibleGuyAbility
extends DuwallAbility
## The Invisible Guy: a Duwall-style shell (about twice as strong) and he is not drawn at all. He flashes visible for `reveal_seconds`
## (fading) whenever he collides with a figure, stays visible while Doused, and is visible for good once his shell breaks (then he is a
## Grunt, like Duwall). In the sandbox he is drawn faintly so he can be found.

## How long he shows (fading out) after bumping into a figure.
@export var reveal_seconds := 0.2
## Sandbox only: how visible he is (0 = not at all).
@export var sandbox_alpha := 0.35

var revealed := false  # the shell broke: visible for good
var _hit_ms := -100000


func setup_body(figure: Figure) -> void:
	figure.modulate.a = _alpha(figure)


func on_impact(figure: Figure, other: Figure, speed: float, point: Vector2) -> void:
	_hit_ms = Time.get_ticks_msec()
	super.on_impact(figure, other, speed, point)


func _break(figure: Figure) -> void:
	revealed = true
	super._break(figure)


func on_physics_process(figure: Figure, _delta: float) -> void:
	if figure.knocked_off:
		return
	figure.modulate.a = _alpha(figure)


func _alpha(figure: Figure) -> float:
	if revealed or figure.doused_rounds > 0:
		return 1.0
	var age := (Time.get_ticks_msec() - _hit_ms) / 1000.0
	var flash := clampf(1.0 - age / maxf(reveal_seconds, 0.01), 0.0, 1.0)
	if SandboxSetup.active:
		return maxf(flash, sandbox_alpha)
	return flash
