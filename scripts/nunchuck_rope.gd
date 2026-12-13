class_name NunchuckRope
extends Node2D
## The rope between two Nunchucks. It is NOT a chain of physics bodies (those jitter and keep a board from settling): it is a
## stretchy constraint worked out every physics frame.
## - Pulling: once the two are farther apart than `length`, their relative speed along the rope is pushed toward "closing"
##   (target = stretch x `stiffness`, at most `max_pull`), so a jolt of one is carried into the other and whips it around.
## - Colliding: every other figure that crosses the rope (swept, so fast flicks cannot tunnel) is slingshotted back, and the rope
##   sags and wobbles. A PLAYER figure's hit (mass x its own speed toward the rope) adds damage; the rope has `health` and snaps
##   when it is used up: it is gone and the two (now light and slippery) fight apart. A swinging rope pushes figures it sweeps
##   (`swing_knock`).
## - A PLAYER explosion adds damage too (its push at the rope, Figure.blast -> on_explosion).
## It never touches the settle logic: only the two figures' own movement matters.

signal snapped

var a: Figure
var b: Figure
var length := 270.0
var stiffness := 9.0
var max_pull := 1500.0
var health := 8000.0
var damage := 0.0
var hit_damage_scale := 1.85
var explosion_damage_scale := 3.0
var max_exit_speed := 2800.0
var snapped_mass_multiplier := 0.35
var snapped_damping_multiplier := 0.25
var bounce := 0.85
var swing_knock := 0.5
var pull_share := 0.25
const THICKNESS := 7.0
const HIT_COOLDOWN := 0.12

var slidy_damping := 0.05
var swing_seconds := 1.8
var max_swing_seconds := 3.0
var _snapped := false
var _swinger: Figure  # the partner that is slidy right now (null = none)
var _normal_damp := 0.0
var _swing_time := 0.0
var _fade := 0.0
var _sag_vector := Vector2.ZERO  # the rope's bulge from a hit
var _sag_velocity := Vector2.ZERO
var _sag_at := 0.5
var _last_pos := {}  # figure instance id -> position last frame
var _cooldown := {}  # figure instance id -> seconds left
var _slack_side := 1.0
var _cut_a := Vector2.ZERO
var _cut_b := Vector2.ZERO


func build(first: Figure, second: Figure, ability: NunchuckAbility) -> void:
	a = first
	b = second
	length = ability.rope_length
	stiffness = ability.rope_stiffness
	max_pull = ability.rope_max_pull
	health = ability.rope_health * ability.rope_strength()
	hit_damage_scale = ability.hit_damage_scale
	explosion_damage_scale = ability.explosion_damage_scale
	max_exit_speed = ability.slingshot_max_speed
	snapped_mass_multiplier = ability.snapped_mass_multiplier
	snapped_damping_multiplier = ability.snapped_damping_multiplier
	bounce = ability.rope_bounce
	swing_knock = ability.swing_knock
	pull_share = ability.rope_pull_share
	slidy_damping = ability.slidy_damping
	swing_seconds = ability.swing_seconds
	max_swing_seconds = ability.max_swing_seconds
	add_to_group("nunchuck_ropes")
	for figure in [a, b]:
		var core = figure.core_ability()
		if core is NunchuckAbility:
			core.rope = self
			core.partner = b if figure == a else a


## `flicker` just flicked: its partner gets (almost) no damping until the swing is over (see `_update_swing`).
func begin_swing(flicker: Figure) -> void:
	var partner: Figure = b if flicker == a else a
	if not _alive(partner):
		return
	if _swinger != null and _swinger != partner:
		_end_swing()
	if _swinger == null:
		_normal_damp = partner.linear_damp
	_swinger = partner
	_swing_time = 0.0
	partner.linear_damp = slidy_damping


## The partner's damping goes back to normal.
func _end_swing() -> void:
	if _swinger != null and is_instance_valid(_swinger):
		_swinger.linear_damp = _normal_damp
	_swinger = null


## Ends the swing after `swing_seconds` once every other figure has settled, or at `max_swing_seconds` at the latest.
func _update_swing(delta: float) -> void:
	if _swinger == null:
		return
	if not _alive(_swinger):
		_swinger = null
		return
	_swing_time += delta
	if _swing_time >= max_swing_seconds:
		_end_swing()
		return
	if _swing_time < swing_seconds:
		return
	for node in get_tree().get_nodes_in_group("figures"):
		var other := node as Figure
		if other != null and other != _swinger and not other.knocked_off and not other.is_resting():
			return  # something else is still moving: the swing goes on
	_end_swing()


func is_snapped() -> bool:
	return _snapped


## Still tying two living Nunchucks.
func is_intact() -> bool:
	return not _snapped and _alive(a) and _alive(b)


func _alive(figure) -> bool:
	return is_instance_valid(figure) and not figure.knocked_off


## The velocities after one rope constraint step (also used by the enemy AI to simulate a jolt): [va, vb].
static func constrain(pa: Vector2, va: Vector2, ma: float, pb: Vector2, vb: Vector2, mb: float, rope_length: float, rope_stiffness: float, rope_max_pull: float) -> Array:
	var offset := pb - pa
	var d := offset.length()
	if d <= rope_length + 1.0 or d < 0.001:
		return [va, vb]
	var n := offset / d
	var target := -minf((d - rope_length) * rope_stiffness, rope_max_pull)  # wanted relative speed along the rope (negative = closing)
	var vrel := (vb - va).dot(n)
	if vrel <= target:
		return [va, vb]
	var j := (target - vrel) / (1.0 / ma + 1.0 / mb)
	return [va - n * j / ma, vb + n * j / mb]


func _physics_process(delta: float) -> void:
	if _snapped:
		_fade -= delta
		queue_redraw()
		if _fade <= 0.0:
			queue_free()
		return
	if not _alive(a) or not _alive(b):
		_cut(a.global_position if is_instance_valid(a) else Vector2.ZERO, b.global_position if is_instance_valid(b) else Vector2.ZERO, false)
		return
	_update_swing(delta)
	var velocities := constrain(a.global_position, a.linear_velocity, a.mass, b.global_position, b.linear_velocity, b.mass, length, stiffness, max_pull)
	if velocities[0] != a.linear_velocity or velocities[1] != b.linear_velocity:
		a.linear_velocity = velocities[0]
		b.linear_velocity = velocities[1]
		a._slow_frames = 0
		b._slow_frames = 0
	_collide(delta)
	_sag_velocity += -_sag_vector * 380.0 * delta - _sag_velocity * 7.0 * delta  # a damped spring
	_sag_vector += _sag_velocity * delta
	queue_redraw()


## The nearest point on the rope's centre line to `point`: {t, point}.
func _closest(point: Vector2) -> Dictionary:
	var from := a.global_position
	var line := b.global_position - from
	var len_sq := maxf(line.length_squared(), 0.001)
	var t := clampf((point - from).dot(line) / len_sq, 0.0, 1.0)
	return {"t": t, "point": from + line * t}


func _collide(delta: float) -> void:
	for key in _cooldown.keys():
		_cooldown[key] -= delta
		if _cooldown[key] <= 0.0:
			_cooldown.erase(key)
	for node in get_tree().get_nodes_in_group("figures"):
		var other := node as Figure
		if other == null or other == a or other == b or other.knocked_off or other.on_deck or other.held:
			continue
		var id := other.get_instance_id()
		var now := other.global_position
		var before: Vector2 = _last_pos.get(id, now)
		_last_pos[id] = now
		if _cooldown.has(id):
			continue
		var steps := clampi(int(ceil(before.distance_to(now) / 18.0)), 1, 10)
		for i in range(1, steps + 1):
			var q := before.lerp(now, float(i) / steps)
			var near := _closest(q)
			var offset: Vector2 = q - near.point
			var reach := other.radius + THICKNESS
			if offset.length() >= reach:
				continue
			if _hit(other, q, near, offset):
				break


## One figure touches the rope at `q`. Returns true if it was handled (snap or bounce).
func _hit(other: Figure, q: Vector2, near: Dictionary, offset: Vector2) -> bool:
	var normal := offset.normalized() if offset.length() > 0.01 else (b.global_position - a.global_position).orthogonal().normalized()
	var rope_velocity := a.linear_velocity.lerp(b.linear_velocity, near.t)
	var relative := (other.linear_velocity - rope_velocity).dot(normal)
	if relative >= -25.0:
		return false  # separating
	var own_in := maxf(-other.linear_velocity.dot(normal), 0.0)  # its OWN speed toward the rope (a swept resting figure has none)
	var impulse := other.mass * own_in
	if other.team != a.team:
		damage += impulse * hit_damage_scale
		if damage >= health:
			_cut(a.global_position, b.global_position, true, near.point)
			return true
	var share := clampf(own_in / maxf(absf(relative), 1.0), 0.0, 1.0)
	var factor := lerpf(swing_knock, 1.0, share)
	other.linear_velocity += -(1.0 + bounce) * relative * normal * factor
	if other.linear_velocity.length() > max_exit_speed:
		other.linear_velocity = other.linear_velocity.normalized() * max_exit_speed  # (a slingshot, not a cannon)
	other._slow_frames = 0
	# push it out of the rope so it cannot sit inside
	var out_to: Vector2 = near.point + normal * (other.radius + THICKNESS + 2.0)
	var moved: Vector2 = out_to - q
	PhysicsServer2D.body_set_state(other.get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(other.rotation, other.global_position + moved))
	_cooldown[other.get_instance_id()] = HIT_COOLDOWN
	# the rope stretches: it bulges away from the hit and pulls both nunchucks toward it
	var j := other.mass * absf(relative) * (1.0 + bounce)
	_sag_vector = -normal * minf(j / 45.0, 70.0)
	_sag_velocity = Vector2.ZERO
	_sag_at = near.t
	for end in [a, b]:
		var toward: Vector2 = (near.point - end.global_position).normalized()
		end.apply_central_impulse(toward * j * pull_share * 0.5)
	AudioManager.play_wall(clampf(j, 400.0, 2400.0))
	return true


## A player explosion: wears the rope down by its push where it reaches the rope (x `explosion_damage_scale`).
func on_explosion(center: Vector2, radius: float, force: float, source_team: int) -> void:
	if _snapped or not _alive(a) or not _alive(b) or source_team == a.team or source_team < 0:
		return
	var near := _closest(center)
	var distance := center.distance_to(near.point)
	if distance >= radius:
		return
	damage += force * (1.0 - distance / radius) * explosion_damage_scale
	queue_redraw()
	if damage >= health:
		_cut(a.global_position, b.global_position, true, near.point)


func _cut(from_a: Vector2, from_b: Vector2, show_snap: bool, at := Vector2.ZERO) -> void:
	if _snapped:
		return
	_end_swing()  # (separate figures again: normal damping)
	_snapped = true
	for figure in [a, b]:  # no rope: each one turns light and slippery so it is knocked far and easy to finish off
		if _alive(figure):
			figure.mass *= snapped_mass_multiplier
			figure.linear_damp *= snapped_damping_multiplier
	_fade = 0.45
	_cut_a = from_a
	_cut_b = from_b
	remove_from_group("nunchuck_ropes")
	for figure in [a, b]:
		if is_instance_valid(figure):
			var core = figure.core_ability()
			if core is NunchuckAbility:
				core.rope = null
	if show_snap:
		SpellRing.spawn(get_parent(), at, 90.0, Color(1.0, 0.8, 0.4))
		if is_instance_valid(a):
			a.show_popup("Snap!", Color(1.0, 0.8, 0.4))
	snapped.emit()


func _points() -> PackedVector2Array:
	var from := a.global_position if not _snapped else _cut_a
	var to := b.global_position if not _snapped else _cut_b
	var span := to - from
	var d := span.length()
	var dir := span / maxf(d, 0.001)
	var normal := dir.orthogonal()
	var slack := sqrt(maxf(length * length - d * d, 0.0)) * 0.55  # a slack rope bows
	var points := PackedVector2Array()
	var count := 14
	for i in count + 1:
		var u := float(i) / count
		var p := from + span * u
		p += normal * slack * _slack_side * sin(PI * u)
		var bump := exp(-pow((u - _sag_at) / 0.28, 2.0))
		p += _sag_vector * bump
		points.append(p)
	return points


func _draw() -> void:
	if not is_instance_valid(a) or not is_instance_valid(b):
		return
	var pts := _points()
	var local := PackedVector2Array()
	for p in pts:
		local.append(to_local(p))
	var alpha := 1.0 if not _snapped else clampf(_fade / 0.45, 0.0, 1.0)
	var stretch := clampf((a.global_position.distance_to(b.global_position) - length) / 120.0, 0.0, 1.0)
	var color := Color(0.62, 0.45, 0.25, alpha).lerp(Color(0.95, 0.55, 0.3, alpha), stretch)
	var worn := clampf(damage / maxf(health, 1.0), 0.0, 1.0)  # a worn rope turns red and thin
	color = color.lerp(Color(0.85, 0.25, 0.2, alpha), worn * 0.7)
	if _snapped:  # two frayed halves drifting apart
		var half := local.size() / 2
		draw_polyline(local.slice(0, half), color, THICKNESS * 0.8, true)
		draw_polyline(local.slice(half), color, THICKNESS * 0.8, true)
	else:
		draw_polyline(local, color, THICKNESS * (1.0 - 0.3 * worn), true)
		draw_polyline(local, Color(0.85, 0.7, 0.45, alpha * 0.6), THICKNESS * 0.35, true)
