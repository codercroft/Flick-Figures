class_name GlassPanel
extends StaticBody2D
## A breakable glass panel: a solid, bouncy arena-layer rectangle that shows how many more PLAYER hits break it. Every separate
## hit from a player figure counts 1 (a flick that bounces into the same panel twice counts 2), and so does every
## player explosion that reaches it. One continuous contact (a figure scraping along it) counts once until the figure
## has separated from it. Cracks grow with the damage; at 0 it breaks, the collision goes and that stretch of edge is open.
## Reusable: add `ArenaGlass` entries to an ArenaData (or call Arena.add_glass) and the panel works anywhere.

signal broken(panel: GlassPanel)

## Bounciness (figures bounce off it like off an arena wall).
@export var bounce := 0.8
## A hit needs at least this closing speed (px/s) against the glass (filters micro-contacts of a resting figure).
@export var min_hit_speed := 30.0
## A figure counts as separated once its edge is this far (px) from the panel.
@export var separate_gap := 6.0
@export var glass_color := Color(0.55, 0.85, 0.95, 0.38)
@export var edge_color := Color(0.8, 0.96, 1.0, 0.9)
@export var number_color := Color(1.0, 1.0, 1.0, 0.95)
@export var shard_time := 0.6

var size := Vector2(300.0, 40.0)
var hits_needed := 3
var hits_left := 3
var is_broken := false
var _touching := {}  # instance id -> Figure currently in contact (one continuous contact = one hit)
var _flash := 0.0
var _shards: Array[Dictionary] = []  # {pos, vel, spin, size}
var _shard_t := 0.0


func setup(panel_size: Vector2, hits: int, material_bounce := -1.0) -> void:
	size = panel_size
	hits_needed = maxi(hits, 1)
	hits_left = hits_needed
	collision_layer = Figure.LAYER_ARENA
	collision_mask = 0
	var material := PhysicsMaterial.new()
	material.bounce = bounce if material_bounce < 0.0 else material_bounce
	material.friction = 0.0
	physics_material_override = material
	var rect := RectangleShape2D.new()
	rect.size = size
	var shape := CollisionShape2D.new()
	shape.shape = rect
	add_child(shape)
	add_to_group("glass_panels")
	z_index = 1


## A player figure hit the glass with `velocity` (its velocity just before the impact).
func hit_by(figure: Figure, velocity: Vector2) -> void:
	if is_broken or _touching.has(figure.get_instance_id()):
		return
	var local := to_local(figure.global_position)
	var normal := Vector2.RIGHT if absf(local.x) / (size.x / 2.0) > absf(local.y) / (size.y / 2.0) else Vector2.DOWN
	normal = normal.rotated(global_rotation)
	if absf(velocity.dot(normal)) < min_hit_speed:
		return
	_touching[figure.get_instance_id()] = figure
	register_hit()


## A blast at `center` reaching the panel: a PLAYER explosion counts one hit (the enemy's never do).
func take_explosion(center: Vector2, blast_radius: float, _force: float, source_team: int) -> void:
	if is_broken or source_team != Figure.Team.PLAYER:
		return
	if _gap_to(center) < blast_radius:
		register_hit()


## One counted hit: the number goes down, the glass flashes and cracks; at 0 it breaks.
func register_hit() -> void:
	if is_broken:
		return
	hits_left -= 1
	_flash = 1.0
	AudioManager.play_wall(900.0)
	if hits_left <= 0:
		_break()
	queue_redraw()


func _break() -> void:
	is_broken = true
	set_deferred("collision_layer", 0)  # (physics callbacks can't change physics state directly)
	remove_from_group("glass_panels")
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in 12:
		_shards.append({
			"pos": Vector2(rng.randf_range(-size.x / 2.0, size.x / 2.0), rng.randf_range(-size.y / 2.0, size.y / 2.0)),
			"vel": Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(60.0, 260.0),
			"spin": rng.randf_range(-6.0, 6.0),
			"size": rng.randf_range(10.0, 22.0)})
	broken.emit(self)


func damage_fraction() -> float:
	return clampf(1.0 - float(hits_left) / float(hits_needed), 0.0, 1.0)


## Distance from `point` (world) to the panel's rectangle (0 inside).
func _gap_to(point: Vector2) -> float:
	var local := to_local(point)
	var half := size / 2.0
	return Vector2(maxf(absf(local.x) - half.x, 0.0), maxf(absf(local.y) - half.y, 0.0)).length()


func _physics_process(delta: float) -> void:
	for id in _touching.keys():
		var figure = _touching[id]
		if not is_instance_valid(figure) or figure.knocked_off or _gap_to(figure.global_position) - figure.radius > separate_gap:
			_touching.erase(id)
	if _flash > 0.0:
		_flash = maxf(_flash - delta * 4.0, 0.0)
		queue_redraw()
	if is_broken:
		_shard_t += delta
		queue_redraw()
		if _shard_t >= shard_time:
			queue_free()


func _draw() -> void:
	if is_broken:
		var fade := clampf(1.0 - _shard_t / shard_time, 0.0, 1.0)
		for shard in _shards:
			var p: Vector2 = shard.pos + shard.vel * _shard_t
			var a: float = shard.spin * _shard_t
			var s: float = shard.size
			var pts := PackedVector2Array([p + Vector2(0, -s).rotated(a), p + Vector2(s * 0.8, s * 0.6).rotated(a), p + Vector2(-s * 0.8, s * 0.6).rotated(a)])
			draw_colored_polygon(pts, Color(glass_color.r, glass_color.g, glass_color.b, 0.7 * fade))
		return
	var rect := Rect2(-size / 2.0, size)
	draw_rect(rect, glass_color.lerp(Color.WHITE, _flash * 0.6))
	draw_rect(rect, edge_color, false, 3.0)
	var long_side := maxf(size.x, size.y)
	var horizontal := size.x >= size.y
	# A few diagonal glints so it reads as glass.
	for i in 2:
		var t := (i + 1) / 3.0 * long_side - long_side / 2.0
		var a := Vector2(t - 10.0, -size.y / 2.0) if horizontal else Vector2(-size.x / 2.0, t - 10.0)
		var b := a + (Vector2(20.0, size.y) if horizontal else Vector2(size.x, 20.0))
		draw_line(a, b, Color(1, 1, 1, 0.25), 3.0)
	var fraction := damage_fraction()
	if fraction > 0.0:
		var rng := RandomNumberGenerator.new()
		rng.seed = get_instance_id()  # the same cracks every frame; more of them as it takes damage
		var count := 2 + int(round(fraction * 7.0))
		for i in count:
			var along := -long_side / 2.0 + long_side * (i + rng.randf()) / count
			var start := Vector2(along, -size.y / 2.0) if horizontal else Vector2(-size.x / 2.0, along)
			var points := PackedVector2Array([start])
			for step in 3:
				var wobble := rng.randf_range(-10.0, 10.0)
				var depth := minf(size.x, size.y) * (step + 1) / 3.0
				points.append(start + (Vector2(wobble, depth) if horizontal else Vector2(depth, wobble)))
			draw_polyline(points, Color(0.92, 0.98, 1.0, 0.55 + 0.4 * fraction), 2.0 + 3.0 * fraction, true)
	# The hits still needed, upright whatever the panel's rotation.
	draw_set_transform(Vector2.ZERO, -global_rotation, Vector2.ONE)
	var font := ThemeDB.fallback_font
	var text := str(hits_left)
	var font_size := UiStyle.ts_capped(clampf(minf(size.x, size.y) * 0.8, 18.0, 34.0))
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
	var at := Vector2(-text_size.x / 2.0, font_size * 0.35)
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 6, Color(0.05, 0.15, 0.2, 0.9))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, number_color)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
