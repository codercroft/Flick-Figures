class_name DemoView
extends VBoxContainer
## A looping live demo of one figure: a small SubViewport that runs a DemoScript with the real physics (see DemoStage).
## `show_figure(data)` starts it. It plays only while it is visible in the tree (pauses and frees the stage otherwise), one demo
## at a time, muted, and never during a real combat (the Inventory can be opened mid-fight: it shows a note instead).
## `preview_upgrades` adds Base / Path A tier 3 / Path B tier 3 buttons to show an upgraded version.

@export var view_height := 300.0
## Fade out / in time at every restart (seconds).
@export var fade_time := 0.18
@export var show_preview_buttons := false

static var _active: DemoView  # the one demo that is playing

var _figure: FigureData
var _state := Vector2i(-1, 0)
var _viewport := SubViewport.new()
var _picture := TextureRect.new()
var _fade := ColorRect.new()
var _caption := Label.new()
var _note := Label.new()
var _buttons := HBoxContainer.new()
var _stage: DemoStage
var _script: DemoScript
var _building := false
var _boss: BossData  # set = a boss demo (bigger table, scaled to the panel width)
var _holder: Control


func _ready() -> void:
	add_theme_constant_override("separation", 6)
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(0.0, view_height)
	holder.clip_contents = true
	add_child(holder)
	_holder = holder
	holder.resized.connect(_fit_height)
	_viewport.world_2d = World2D.new()  # its own physics space, so a demo never touches anything else
	_viewport.disable_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_viewport.size = Vector2i(560, 400)
	add_child(_viewport)
	_picture.texture = _viewport.get_texture()
	_picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(_picture)
	_fade.color = Color(0.0, 0.0, 0.0, 0.0)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(_fade)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_note.add_theme_font_size_override("font_size", 26)
	_note.add_theme_color_override("font_color", Color(0.6, 0.63, 0.72))
	_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(_note)
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.add_theme_font_size_override("font_size", 26)
	_caption.add_theme_color_override("font_color", Color(0.8, 0.83, 0.92))
	add_child(_caption)
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_buttons.add_theme_constant_override("separation", 10)
	add_child(_buttons)
	visibility_changed.connect(_refresh)
	_refresh()


## Shows the demo of `figure`. `state` = (path, tier) of an upgrade preview ((-1, 0) = the plain figure).
func show_figure(figure: FigureData, state := Vector2i(-1, 0)) -> void:
	_figure = figure
	_state = state
	_boss = null
	_script = DemoLibrary.script_for(figure)
	_caption.text = _script.caption
	_build_buttons()
	_stop()
	_refresh()


## Shows the demo of a boss (resources/demos/boss_<name>.tres). Does nothing visible when the boss has no script.
func show_boss(boss: BossData) -> void:
	_boss = boss
	_figure = boss.badge_figure()
	_state = Vector2i(-1, 0)
	_script = DemoLibrary.script_for_boss(boss)
	if _script == null:
		_script = DemoLibrary.fallback()
	_caption.text = _script.caption
	_build_buttons()
	_fit_height()
	_stop()
	_refresh()


## A boss table is big: the picture is as wide as the panel and as tall as the table's shape needs.
func _fit_height() -> void:
	if _boss == null or _script == null or _holder == null or _holder.size.x < 50.0:
		return
	_holder.custom_minimum_size.y = _holder.size.x * _script.arena_size.y / _script.arena_size.x


func _build_buttons() -> void:
	for child in _buttons.get_children():
		child.queue_free()
	if not show_preview_buttons or _figure == null or RunManager.tree_for(_figure) == null:
		return
	for entry in [["Base", Vector2i(-1, 0)], ["Path A, tier 3", Vector2i(0, 3)], ["Path B, tier 3", Vector2i(1, 3)]]:
		var button := Button.new()
		button.text = entry[0]
		button.toggle_mode = true
		button.button_pressed = _state == entry[1]
		button.add_theme_font_size_override("font_size", 24)
		button.pressed.connect(_on_preview.bind(entry[1]))
		_buttons.add_child(button)


func _on_preview(state: Vector2i) -> void:
	show_figure(_figure, state)


func _refresh() -> void:
	if _figure != null and is_visible_in_tree():
		if RunManager.combat != null and not (RunManager.combat is DemoStage):
			_note.text = "Demos are not available during a fight."
			_stop()
			return
		_note.text = ""
		if _stage == null and not _building:
			_start()
	else:
		_stop()


func _start() -> void:
	if _active != null and _active != self:
		_active._stop()
	_active = self
	_building = true
	AudioManager.demo_muted = true
	_viewport.size = Vector2i(_script.arena_size)
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_stage = DemoStage.new()
	_viewport.add_child(_stage)
	_stage.start(_script, null if _boss != null else _figure, _state, _boss)
	_stage.finished.connect(_on_finished)
	_building = false


func _stop() -> void:
	if _stage != null:
		_stage.queue_free()
		_stage = null
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if _active == self:
		_active = null
		AudioManager.demo_muted = false


func _on_finished() -> void:
	var tween := create_tween()
	tween.tween_property(_fade, "color:a", 1.0, fade_time)
	tween.tween_callback(_restart)
	tween.tween_property(_fade, "color:a", 0.0, fade_time)


func _restart() -> void:
	if _stage == null:
		return
	_stage.queue_free()
	_stage = null
	if is_visible_in_tree():
		# (the old stage frees at the end of the frame: wait so two stages never overlap)
		await get_tree().process_frame
		if _stage == null and is_visible_in_tree() and _figure != null:
			_start()


func _exit_tree() -> void:
	_stop()
