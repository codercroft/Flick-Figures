class_name Tutorial
extends RefCounted
## The TUTORIAL: a short scripted fight (3 Grunts against 3 Grunts on a small arena) plus the one-time TIPS in a real run.
## The fight runs on the real combat scene through the sandbox plumbing (`SandboxSetup.active`, so it touches no run, save, history,
## unlock or analytics) with `Tutorial.active` on; `TutorialDirector` (a node Main adds) scripts the prompts and the enemy.
## Flags live in `user://tutorial.cfg`: `asked` (the first-launch question was answered), `done` (finished OR skipped),
## `tips` (show the one-time tips), `seen` (tip keys already shown). Test: tools/tutorial_test.gd.

const SAVE_PATH := "user://tutorial.cfg"

static var active := false
static var asked := false
static var done := false
static var tips_on := true
static var seen: Array[String] = []
static var _loaded := false

# The practice arena, in board space (900 x 1000, enemies at the top): a short wall in the middle and a wall along each side
# (x = 30 / 870, y 380..740) to bank shots off. The third enemy sits behind the middle wall.
const MID_WALL := Rect2(380.0, 455.0, 140.0, 30.0)
const SIDE_WALL_Y := 560.0
const SIDE_WALL_SIZE := Vector2(36.0, 360.0)
const ENEMY_SPOTS := [Vector2(810.0, 900.0), Vector2(150.0, 200.0), Vector2(450.0, 300.0)]


# --- Saved flags -------------------------------------------------------------------------

static func load_flags() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	asked = bool(cfg.get_value("tutorial", "asked", false))
	done = bool(cfg.get_value("tutorial", "done", false))
	tips_on = bool(cfg.get_value("tutorial", "tips", true))
	seen.clear()
	for key in cfg.get_value("tutorial", "seen", PackedStringArray()):
		seen.append(str(key))


static func save_flags() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("tutorial", "asked", asked)
	cfg.set_value("tutorial", "done", done)
	cfg.set_value("tutorial", "tips", tips_on)
	cfg.set_value("tutorial", "seen", PackedStringArray(seen))
	cfg.save(SAVE_PATH)


## Forget the in-memory flags (tests) so the next call reads the file again.
static func reset_memory() -> void:
	_loaded = false
	asked = false
	done = false
	tips_on = true
	seen.clear()
	active = false


## The first-launch answer: play it, skip it, or skip it and turn the tips off.
static func answer_offer(skip: bool, tips: bool) -> void:
	load_flags()
	asked = true
	if skip:
		done = true
	tips_on = tips
	save_flags()


static func set_tips(on: bool) -> void:
	load_flags()
	tips_on = on
	save_flags()


# --- Starting and leaving ------------------------------------------------------------------

## Opens the tutorial fight (from the first-launch offer, Settings or the menu's "How to play").
static func start(tree: SceneTree) -> void:
	load_flags()
	SandboxSetup.begin()
	SandboxSetup.arena = make_arena()
	SandboxSetup.entries.clear()
	SandboxSetup.sheet_open = false
	SandboxSetup.prepare()
	active = true
	tree.change_scene_to_file(NodeScenes.COMBAT_SCENE)


## Done (`completed`) or skipped: saved as done and back to the menu. Never a run, never in the history.
static func finish(tree: SceneTree, _completed := true) -> void:
	load_flags()
	done = true
	asked = true
	save_flags()
	active = false
	SandboxSetup.end()
	if tree != null:
		tree.change_scene_to_file(NodeScenes.MENU_SCENE)


# --- The practice arena --------------------------------------------------------------------

static func make_arena() -> ArenaData:
	var data := ArenaData.new()
	data.display_name = "Practice Table"
	data.difficulty = ArenaData.Difficulty.EASY
	data.creeper_safe = true
	var walls: Array[ArenaWall] = []
	walls.append(_wall(MID_WALL.get_center(), MID_WALL.size))
	walls.append(_wall(Vector2(30.0, SIDE_WALL_Y), SIDE_WALL_SIZE))
	walls.append(_wall(Vector2(870.0, SIDE_WALL_Y), SIDE_WALL_SIZE))
	data.walls = walls
	return data


static func _wall(center: Vector2, size: Vector2) -> ArenaWall:
	var wall := ArenaWall.new()
	wall.position = center
	wall.size = size
	return wall


## The figures for this fight (called by Main once the board exists): 3 player Grunts on the deck, 3 enemy Grunts.
static func fill_entries(board_rect: Rect2, deck_rect: Rect2) -> void:
	var grunt: FigureData = RunManager.config.starting_figure
	SandboxSetup.entries.clear()
	var slot_width := deck_rect.size.x / 3.0
	for i in 3:
		SandboxSetup.entries.append(_entry(grunt, Figure.Team.PLAYER, Vector2(deck_rect.position.x + slot_width * (i + 0.5), deck_rect.get_center().y)))
	for spot in ENEMY_SPOTS:
		SandboxSetup.entries.append(_entry(grunt, Figure.Team.ENEMY, board_rect.position + spot))


static func _entry(data: FigureData, team: int, pos: Vector2) -> Dictionary:
	return {"data": data, "team": team, "pos": pos, "equipment": null, "finish": null, "upgrade": RunManager.NO_UPGRADE}


## The direction (unit, world space) of a bank shot from `from` to `target` off the nearest usable side wall, for a figure of
## `radius`: aim at the mirror image of the target in the wall face. Returns Vector2.ZERO if no side wall gives a good bounce.
static func bank_direction(board_rect: Rect2, from: Vector2, target: Vector2, radius: float) -> Vector2:
	var best := Vector2.ZERO
	var best_error := INF
	for side in [-1.0, 1.0]:
		var face_x: float = board_rect.position.x + (48.0 if side < 0.0 else 852.0) + (radius if side < 0.0 else -radius)
		var mirror := Vector2(2.0 * face_x - target.x, target.y)
		var dir := (mirror - from).normalized()
		if absf(dir.x) < 0.01:
			continue
		var t := (face_x - from.x) / dir.x
		if t <= 0.0:
			continue
		var hit_y := from.y + dir.y * t - board_rect.position.y
		var middle := SIDE_WALL_Y
		var error := absf(hit_y - middle)
		if error < SIDE_WALL_SIZE.y * 0.5 - 20.0 and error < best_error:
			best_error = error
			best = dir
	return best


# --- One-time tips in a real run ------------------------------------------------------------

## Shows a short dismissible tip once (never in the tutorial or the sandbox, never when tips are off or the key was seen).
## `host` is the screen to put it on.
static func tip(host: Node, key: String, text: String, layer_number := 90) -> void:
	load_flags()
	if active or SandboxSetup.active or not tips_on or seen.has(key) or host == null or not host.is_inside_tree():
		return
	seen.append(key)
	save_flags()
	var layer := CanvasLayer.new()
	layer.layer = layer_number
	layer.add_to_group("tutorial_tip")
	var insets := SafeArea.insets()
	var panel := PanelContainer.new()
	panel.anchor_left = 0.0
	panel.anchor_right = 1.0
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = 30.0 + insets.left
	panel.offset_right = -(30.0 + insets.right)
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_top = -(260.0 + insets.bottom)
	panel.offset_bottom = -(260.0 + insets.bottom)
	var backing := StyleBoxFlat.new()
	backing.bg_color = UiStyle.INK if not UiStyle.night else Color.BLACK
	if UiStyle.night:
		backing.border_color = UiStyle.INK
		backing.set_border_width_all(4)
	backing.set_corner_radius_all(48)
	backing.content_margin_left = 16.0
	backing.content_margin_right = 24.0
	backing.content_margin_top = 14.0
	backing.content_margin_bottom = 14.0
	panel.add_theme_stylebox_override("panel", backing)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	panel.add_child(row)
	row.add_child(IconTile.make(UiIcons.Glyph.STAR, IconTile.Kind.ORANGE, 76.0))
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.add_theme_font_size_override("font_size", 32)
	label.add_theme_color_override("font_color", UiStyle.ON_INK if not UiStyle.night else UiStyle.INK)
	row.add_child(label)
	var ok := IconTile.make(UiIcons.Glyph.CLOSE, IconTile.Kind.ORANGE, 76.0, layer.queue_free)
	ok.tooltip_text = "Got it"
	row.add_child(ok)
	layer.add_child(panel)
	host.add_child(layer)
