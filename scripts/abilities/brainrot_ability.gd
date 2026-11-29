class_name BrainrotAbility
extends FigureAbility
## A Brainrot Bro: while it moves (on either side's turn) it fires a random move from the roster every 0.5 s (see BrainrotConfig).
## A small icon of the move it just used shows above it. Its partner (the other Bro) can be the target of the Rally nudge.

@export var config: BrainrotConfig

var _abilities: Array[FigureAbility] = []
var _built := false
var _timer := 0.0
var _used := 0
var _icon_figure: FigureData
var _icon_ms := -100000


func _ensure() -> void:
	if _built or config == null:
		return
	_built = true
	for source in config.moves:
		_abilities.append(source.ability.duplicate() if source.ability != null else null)


func on_flicked(_figure: Figure, _impulse: Vector2) -> void:
	_used = 0


func on_round_ticked(_figure: Figure) -> void:
	_used = 0


func on_physics_process(figure: Figure, delta: float) -> void:
	if figure.knocked_off or config == null or figure.on_deck:
		return
	if Time.get_ticks_msec() - _icon_ms < int(config.icon_seconds * 1000.0):
		figure.queue_redraw()  # (the icon fades)
	if figure.linear_velocity.length() < config.min_move_speed:
		_timer = 0.0
		return
	var combat = RunManager.combat
	if combat == null or _used >= config.max_moves_per_flick:
		return
	_timer += delta
	if _timer < config.interval:
		return
	_timer = 0.0
	_ensure()
	var order: Array[int] = []
	for i in _abilities.size():
		order.append(i)
	order.shuffle()
	for index in order:
		if _abilities[index] != null and _use(_abilities[index], figure, combat):
			_used += 1
			_icon_figure = config.moves[index]
			_icon_ms = Time.get_ticks_msec()
			figure.queue_redraw()
			return


func _nearest_foe(figure: Figure) -> Figure:
	var best: Figure = null
	for node in figure.get_tree().get_nodes_in_group("figures"):
		var other := node as Figure
		if other == null or other.knocked_off or other.team == figure.team:
			continue
		if best == null or other.global_position.distance_squared_to(figure.global_position) < best.global_position.distance_squared_to(figure.global_position):
			best = other
	return best


func _partner(figure: Figure) -> Figure:
	for node in figure.get_tree().get_nodes_in_group("figures"):
		var other := node as Figure
		if other != null and other != figure and not other.knocked_off and other.team == figure.team and other.ability is BrainrotAbility:
			return other
	return null


## Runs one borrowed move. Returns false if it could not be used right now (the Bro then tries another).
func _use(borrowed: FigureAbility, figure: Figure, combat) -> bool:
	var ring_at := figure.global_position
	if borrowed is BlastoidAbility:
		var foe := _nearest_foe(figure)
		if foe == null:
			return false
		borrowed.fire_shot_at(figure, foe.global_position)
		return true
	if borrowed is BomboAbility:
		figure.explode(borrowed.explosion_radius, borrowed.explosion_force)
		return true
	if borrowed is AlchemistAbility:
		var hit := false
		for node in figure.get_tree().get_nodes_in_group("figures"):
			var other := node as Figure
			if other != null and not other.knocked_off and other.team != figure.team \
					and other.global_position.distance_to(ring_at) <= borrowed.zone_radius + other.radius:
				other.douse(borrowed.douse_rounds, borrowed.knockback_multiplier)
				hit = true
		if hit:
			SpellRing.spawn(combat.arena, ring_at, borrowed.zone_radius, config.ring_color)
		return hit
	if borrowed is JuicerAbility:
		var push := figure.linear_velocity.normalized()
		for i in config.trail_pieces:
			combat.arena.add_trail_segment(figure, ring_at - push * borrowed.segment_spacing * i, push, borrowed)
		return true
	if borrowed is LandMinerAbility:
		return borrowed.maybe_drop(figure, ring_at)
	if borrowed is MagnetAbility:
		var pushed := false
		for node in figure.get_tree().get_nodes_in_group("figures"):
			var other := node as Figure
			if other == null or other == figure or other.knocked_off or other.team == figure.team or other.on_deck or other.field_immune():
				continue
			var offset := other.global_position - ring_at
			var distance := offset.length()
			if distance > borrowed.pull_radius or distance < 1.0:
				continue
			other.nudge(offset / distance * borrowed.push_speed * (1.0 - 0.5 * distance / borrowed.pull_radius))
			pushed = true
		if pushed:
			SpellRing.spawn(combat.arena, ring_at, borrowed.pull_radius, Color(0.6, 0.85, 1.0))
		return pushed
	if borrowed is PinheadAbility:
		var radius := borrowed.get_pin_radius(figure)
		var behind := -figure.linear_velocity.normalized() * (figure.radius + radius + 70.0)
		return combat.arena.place_temp_pin(figure, ring_at + behind, radius, combat.board.board_rect, borrowed.get_pin_options(figure))
	if borrowed is RallyAbility:
		var partner := _partner(figure)
		if partner == null:
			return false
		var foe := _nearest_foe(partner)
		var direction := Vector2.DOWN if foe == null else (foe.global_position - partner.global_position).normalized()
		partner.nudge(direction * borrowed.nudge_speed)
		return true
	return false


## The icon of the move it just used, above the Bro.
func draw_overlay(figure: Figure) -> void:
	if _icon_figure == null or config == null:
		return
	var age := (Time.get_ticks_msec() - _icon_ms) / 1000.0
	if age >= config.icon_seconds:
		return
	var fade := 1.0 - clampf(age / config.icon_seconds, 0.0, 1.0)
	var center := Vector2(0.0, -figure.radius - 44.0 - 14.0 * (1.0 - fade))
	figure.draw_circle(center, 30.0, Color(0.1, 0.1, 0.14, 0.85 * fade))
	figure.draw_arc(center, 30.0, 0.0, TAU, 24, Color(config.ring_color, fade), 4.0, true)
	FigureIcons.draw(figure, _icon_figure.icon, center, 17.0, Color(1.0, 1.0, 1.0, fade))
