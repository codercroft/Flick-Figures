class_name TopBar
extends CanvasLayer
## The status bar at the top of every screen: a Map button (view-only map overlay), an Inventory button
## (full-screen roster, equipment, powers and relics), which act and map row you are on, the Ascension level
## and your money. It sits below the camera cutout (SafeArea). Add one to a scene with `add_child(TopBar.new())`.

const BAR_HEIGHT := 104.0
var BACKGROUND: Color = UiStyle.PAPER
## The relic row under the bar (only while the run holds relics): its height and the size of each round icon.
const RELIC_ROW_HEIGHT := 72.0
const RELIC_ICON := 56.0
const TILE := 76.0  # the square icon tiles in the bar

var _panel := PanelContainer.new()
var _act_label := Label.new()
var _act_tag: PanelContainer
var _asc_tag: PanelContainer
var _asc_label: Label
var _money_label := Label.new()
var _sound_button: IconTile  # sound on / off, saved between sessions (AudioManager)
var _relic_panel := PanelContainer.new()  # the scrolling row of relic icons below the bar
var _relic_scroll := ScrollContainer.new()
var _relic_box := HBoxContainer.new()
var _relic_info := PanelContainer.new()  # the tapped relic's description
var _relic_info_label := Label.new()
var _relic_shown: Array = []  # the relics the row currently shows
var _info_relic: RelicData
var _reset_tile: IconTile  # the Reset button (combat only, base game): restarts the fight once per run
var _confirm: Control  # the "Reset this fight?" overlay


func _ready() -> void:
	layer = 20
	var insets := SafeArea.insets()
	_panel.anchor_right = 1.0
	_panel.offset_bottom = insets.top + BAR_HEIGHT
	var box := StyleBoxFlat.new()
	box.bg_color = BACKGROUND
	box.border_width_bottom = UiStyle.BORDER
	box.border_color = UiStyle.INK
	box.content_margin_left = 20.0 + insets.left
	box.content_margin_right = 20.0 + insets.right
	box.content_margin_top = insets.top + 8.0
	box.content_margin_bottom = 8.0
	_panel.add_theme_stylebox_override("panel", box)
	add_child(_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	_panel.add_child(row)

	if not SandboxSetup.active:  # (the sandbox has no run: no map, no inventory)
		row.add_child(IconTile.make(UiIcons.Glyph.MAP, IconTile.Kind.BLACK, TILE, RunInfo.open_map))
		row.add_child(IconTile.make(UiIcons.Glyph.BAG, IconTile.Kind.BLACK, TILE, RunInfo.open_inventory))
		row.add_child(IconTile.make(UiIcons.Glyph.BOOK, IconTile.Kind.BLACK, TILE, RunInfo.open_compendium))

	_sound_button = IconTile.make(UiIcons.Glyph.SOUND, IconTile.Kind.BLACK, TILE, AudioManager.toggle_mute)
	_sound_button.add_to_group("no_ui_sound")  # (it plays its own tap when it turns sound on)
	row.add_child(_sound_button)

	# "ACT 2 · ROW 4" outlined pill, the Ascension level an orange pill, money a black pill.
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	_act_tag = UiStyle.tag("", false)
	_act_label = _act_tag.get_child(0)
	_act_label.add_theme_font_size_override("font_size", 24)
	_act_tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_act_tag)
	_asc_tag = UiStyle.tag("", true)
	_asc_label = _asc_tag.get_child(0)
	_asc_label.add_theme_font_size_override("font_size", 24)
	var asc_box := StyleBoxFlat.new()
	asc_box.bg_color = UiStyle.ORANGE
	asc_box.set_corner_radius_all(100)
	asc_box.content_margin_left = 18.0
	asc_box.content_margin_right = 18.0
	asc_box.content_margin_top = 4.0
	asc_box.content_margin_bottom = 4.0
	_asc_tag.add_theme_stylebox_override("panel", asc_box)
	_asc_tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_asc_tag)
	var money_tag := UiStyle.tag("", true)
	_money_label = money_tag.get_child(0)
	_money_label.add_theme_font_size_override("font_size", 30)
	money_tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(money_tag)
	_build_relic_row(insets)
	_build_reset()
	refresh()


## The Reset button (a circular-arrow tile at the right, just under the bar) and its confirm overlay.
func _build_reset() -> void:
	_reset_tile = IconTile.make(UiIcons.Glyph.RESET, IconTile.Kind.BLACK, TILE, _ask_reset)
	_reset_tile.tooltip_text = "Reset this fight"
	_reset_tile.anchor_left = 1.0
	_reset_tile.anchor_right = 1.0
	_reset_tile.offset_left = -TILE - 20.0 - SafeArea.insets().right
	_reset_tile.offset_right = -20.0 - SafeArea.insets().right
	_reset_tile.visible = false
	add_child(_reset_tile)
	_confirm = Control.new()
	_confirm.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_confirm.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirm.visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_confirm.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_confirm.add_child(center)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiStyle.card_box())
	card.custom_minimum_size = Vector2(820.0, 0.0)
	center.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 22)
	card.add_child(column)
	var question := Label.new()
	question.text = "Reset this fight? You can only do this once per run."
	question.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	question.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	question.add_theme_font_size_override("font_size", 38)
	question.add_theme_color_override("font_color", UiStyle.INK)
	column.add_child(question)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 20)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	var yes := UiStyle.action("Reset", _do_reset)
	yes.add_to_group("keep_case")
	buttons.add_child(yes)
	buttons.add_child(UiStyle.action("Cancel", func(): _confirm.visible = false))
	column.add_child(buttons)
	add_child(_confirm)


func _ask_reset() -> void:
	if RunManager.reset_available() and not RunInfo.is_open:
		_confirm.visible = true


func _do_reset() -> void:
	_confirm.visible = false
	if RunManager.reset_combat():
		get_tree().reload_current_scene()


## The relic row: small round icons (same look as the Inventory's Relics tab) in a sideways-scrolling strip.
## Tap one for its description (tap it again, or anywhere else on the row, to hide it).
func _build_relic_row(insets: Dictionary) -> void:
	_relic_panel.anchor_right = 1.0
	_relic_panel.offset_top = insets.top + BAR_HEIGHT
	_relic_panel.offset_bottom = insets.top + BAR_HEIGHT + RELIC_ROW_HEIGHT
	var box := StyleBoxFlat.new()
	box.bg_color = UiStyle.PAPER
	box.border_width_bottom = 2
	box.border_color = UiStyle.GREY
	box.content_margin_left = 16.0 + insets.left
	box.content_margin_right = 16.0 + insets.right
	box.content_margin_top = 6.0
	box.content_margin_bottom = 6.0
	_relic_panel.add_theme_stylebox_override("panel", box)
	_relic_panel.visible = false
	add_child(_relic_panel)
	_relic_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_relic_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_relic_panel.add_child(_relic_scroll)
	_relic_box.add_theme_constant_override("separation", 10)
	_relic_scroll.add_child(_relic_box)
	_relic_info.anchor_right = 1.0
	_relic_info.offset_top = insets.top + BAR_HEIGHT + RELIC_ROW_HEIGHT
	_relic_info.offset_bottom = _relic_info.offset_top + 96.0
	var info_box: StyleBoxFlat
	info_box = UiStyle.card_box()
	info_box.set_content_margin_all(12.0)
	_relic_info.add_theme_stylebox_override("panel", info_box)
	_relic_info_label.add_theme_font_size_override("font_size", 26)
	_relic_info_label.add_theme_color_override("font_color", UiStyle.INK)
	_relic_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_relic_info.add_child(_relic_info_label)
	_relic_info.visible = false
	add_child(_relic_info)


func _rebuild_relics() -> void:
	_relic_shown = RunManager.relics.duplicate()
	for child in _relic_box.get_children():
		child.queue_free()
	for relic in _relic_shown:
		var tile := IconTile.make(UiIcons.relic_glyph(relic.display_name), IconTile.Kind.OUTLINE, RELIC_ICON, _on_relic_pressed.bind(relic))
		tile.accent = relic.rarity_color()
		_relic_box.add_child(tile)
	if _info_relic != null and not _relic_shown.has(_info_relic):
		_relic_info.visible = false


func _on_relic_pressed(relic: RelicData) -> void:
	if _relic_info.visible and _info_relic == relic:
		_relic_info.visible = false
		return
	_info_relic = relic
	_relic_info_label.text = "%s (%s): %s" % [relic.display_name, relic.rarity_name(), relic.description]
	_relic_info.visible = true


func _has_relic_row() -> bool:
	return not SandboxSetup.active and not RunManager.relics.is_empty()


func _process(_delta: float) -> void:
	refresh()


## Updates the texts (cheap: called every frame).
func refresh() -> void:
	if not SandboxSetup.active and (RunManager.relics.size() != _relic_shown.size()):
		_rebuild_relics()
	_relic_panel.visible = _has_relic_row()
	_reset_tile.visible = RunManager.reset_visible()
	_reset_tile.disabled = not RunManager.reset_available()
	_reset_tile.offset_top = height() + 10.0
	_reset_tile.offset_bottom = _reset_tile.offset_top + TILE
	if not _reset_tile.visible:
		_confirm.visible = false
	if not _relic_panel.visible:
		_relic_info.visible = false
	var where := _where_text()
	_act_label.text = where.replace("  ", " · ").to_upper()
	var level := SandboxSetup.ascension if SandboxSetup.active else RunManager.ascension
	_asc_tag.visible = (level > 0 or SandboxSetup.active) and not Tutorial.active
	_asc_label.text = "A%d" % level
	_money_label.text = "" if SandboxSetup.active else "$ %d" % RunManager.money
	_money_label.get_parent().visible = not SandboxSetup.active
	_sound_button.glyph = UiIcons.Glyph.MUTE if AudioManager.muted else UiIcons.Glyph.SOUND


## "Act 2/3  Row 4  A5": the act, the map row you are on (the node being played, else the last one you finished)
## and the Ascension level.
func _where_text() -> String:
	if Tutorial.active:
		return "TUTORIAL"
	if SandboxSetup.active:
		return "SANDBOX  Act %d" % (SandboxSetup.act + 1)
	var text := "Act %d/%d" % [RunManager.act + 1, RunManager.config.acts]
	var shown: MapNode = RunManager.node
	if shown == null and RunManager.current_node >= 0 and RunManager.map != null:
		shown = RunManager.map.nodes[RunManager.current_node]
	if shown != null:
		text += "  Boss" if shown.type == MapNode.Type.BOSS else "  Row %d" % (shown.column + 1)
	return text


## How tall the bar is on this device (including the cutout), in game units.
static func height() -> float:
	var extra := RELIC_ROW_HEIGHT if (not SandboxSetup.active and not RunManager.relics.is_empty()) else 0.0
	return SafeArea.insets().top + BAR_HEIGHT + extra


## True if a screen position is over the bar (so combat doesn't treat it as aiming).
func is_over(screen_pos: Vector2) -> bool:
	return _confirm.visible or (_reset_tile.visible and _reset_tile.get_global_rect().has_point(screen_pos)) \
			or _panel.get_global_rect().has_point(screen_pos) \
			or (_relic_panel.visible and _relic_panel.get_global_rect().has_point(screen_pos)) \
			or (_relic_info.visible and _relic_info.get_global_rect().has_point(screen_pos))
