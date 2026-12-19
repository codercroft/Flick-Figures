class_name ShieldWall
extends StaticBody2D
## A short immovable wall propped up by a Shieldon Ooper (the Arena adds the collision shape). It is drawn as a
## small shield-like slab in the owner's team color.

var size := Vector2(170.0, 24.0)
var owner_figure: Figure
## Walls with no owner figure (Safety Net) use this team for their ring color.
var team := -1
## Spikes path: x speed a figure leaves with after it hits the wall; whether opponents that hit it get Doused.
var launch := 1.0
var douses := false
## Breakable walls (Shieldon Ooper's): cumulative damage like Duwall's shell and the Nunchuck rope: (1 + restitution) x
## the hitter's mass x its closing speed, plus explosion pushes. 0 health = unbreakable (Starter Walls, Safety Net).
signal broken(wall: ShieldWall)
var health := 0.0
var damage := 0.0
var is_broken := false
## Explosion pushes count as damage times this.
var explosion_damage_scale := 3.0
var wall_bounce := 0.8
var _pop := 1.0  # 0 to 1: the pop-up animation (only the picture grows, the collision shape is there at once)


## A quick "pop up": the wall rises from nothing with a little overshoot.
func pop_up(duration := 0.25) -> void:
	_pop = 0.0
	var tween := create_tween()
	tween.tween_method(func(value: float):
		_pop = value
		queue_redraw(), 0.0, 1.0, duration).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(lerpf(0.6, 1.0, clampf(_pop, 0.0, 1.0)), maxf(_pop, 0.02)))
	var wall_team: int = owner_figure.team if owner_figure != null else team
	var team_color := Figure.ENEMY_RING if wall_team == Figure.Team.ENEMY else Figure.PLAYER_RING
	var rect := Rect2(-size / 2.0, size)
	draw_rect(rect, Color(0.45, 0.55, 0.7))
	draw_rect(rect, Color(0.8, 0.88, 1.0), false, 4.0)
	draw_rect(rect.grow(-7.0), Color(0.3, 0.4, 0.55), false, 3.0)
	draw_line(Vector2(-size.x / 2.0, size.y / 2.0 + 6.0), Vector2(size.x / 2.0, size.y / 2.0 + 6.0), Color(team_color, 0.7), 4.0)
	_draw_cracks(rect)


## Cracks show the damage: light at 1/3 of the health, heavy at 2/3 (the same look as the Mad Creator's box).
func _draw_cracks(rect: Rect2) -> void:
	var fraction := damage_fraction()
	if health <= 0.0 or fraction < 1.0 / 3.0:
		return
	var heavy := fraction >= 2.0 / 3.0
	var rng := RandomNumberGenerator.new()
	rng.seed = get_instance_id()  # the same cracks every frame
	var count := 6 if heavy else 3
	for i in count:
		var along := rect.position.x + rect.size.x * (i + rng.randf()) / count
		var points := PackedVector2Array([Vector2(along, rect.position.y)])
		for step in 3:
			points.append(Vector2(along + rng.randf_range(-7.0, 7.0), rect.position.y + rect.size.y * (step + 1) / 3.0))
		draw_polyline(points, Color(0.08, 0.08, 0.12, 0.9), 4.0 if heavy else 2.5, true)


func damage_fraction() -> float:
	return clampf(damage / health, 0.0, 1.0) if health > 0.0 else 0.0


## Makes this wall breakable with `wall_health` (called by the Arena for a Shieldon's wall).
func make_breakable(wall_health: float) -> void:
	health = wall_health
	if health > 0.0:
		add_to_group("shield_walls")


## An OPPOSING figure hit the wall with `velocity` (just before the impact).
func hit_by(figure: Figure, velocity: Vector2) -> void:
	if health <= 0.0 or is_broken:
		return
	var normal := Vector2.from_angle(rotation + PI / 2.0)  # the wall's face (its short axis)
	var closing := absf(velocity.dot(normal))
	var restitution := clampf(figure.data.bounce + wall_bounce, 0.0, 1.0)
	add_damage((1.0 + restitution) * figure.mass * closing)


## An explosion at `center` pushes with `force` at its middle, fading to 0 at `radius` (only the other side's explosions).
func take_explosion(center: Vector2, blast_radius: float, force: float, source_team: int) -> void:
	if health <= 0.0 or is_broken or source_team == _wall_team():
		return
	var local := to_local(center)
	var half := size / 2.0
	var gap := Vector2(maxf(absf(local.x) - half.x, 0.0), maxf(absf(local.y) - half.y, 0.0)).length()
	if gap >= blast_radius:
		return
	add_damage(force * (1.0 - gap / blast_radius) * explosion_damage_scale)


func _wall_team() -> int:
	return owner_figure.team if is_instance_valid(owner_figure) else team


func add_damage(amount: float) -> void:
	if health <= 0.0 or is_broken:
		return
	damage += amount
	queue_redraw()
	if damage >= health:
		_shatter()


func _shatter() -> void:
	is_broken = true
	set_deferred("collision_layer", 0)  # (physics callbacks can't change physics state directly)
	remove_from_group("shield_walls")
	if is_instance_valid(owner_figure):
		owner_figure.show_popup("Wall broken!", Color(0.8, 0.9, 1.0))
	broken.emit(self)
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.35)
	tween.tween_callback(queue_free)


## A figure touched the wall (called by Figure).
func on_figure_hit(figure: Figure) -> void:
	if is_broken:
		return
	if not is_instance_valid(owner_figure) or figure.team == owner_figure.team:
		return
	if douses:
		figure.douse(2, 1.5)
	if launch > 1.0:
		figure.linear_velocity *= launch
