class_name TeamBanner
extends PanelContainer
## The banner of "Test team in sandbox" (Run History): which run's team this is, whether the copy is exact or partial,
## and the relics and power slots as icons. Tap it to fold it to one line.

var _body := VBoxContainer.new()
var _details := VBoxContainer.new()
var _folded := false


## `info` = SandboxSetup.team_info ({title, detail, quality}); `relics` the held relics; `powers` the power slots (null = empty).
static func make(info: Dictionary, relics: Array, powers: Array) -> TeamBanner:
	var banner := TeamBanner.new()
	banner._build(info, relics, powers)
	return banner


func _build(info: Dictionary, relics: Array, powers: Array) -> void:
	var exact: bool = info.get("quality", "") == "exact"
	var accent: Color = Color(0.4, 0.95, 0.5) if exact else UiStyle.ORANGE
	var box := UiStyle.outlined_box(UiStyle.PAPER, 12, accent, 4)
	box.set_content_margin_all(10)
	add_theme_stylebox_override("panel", box)
	set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	offset_top = TopBar.height() + 6.0
	offset_left = 10.0
	offset_right = -10.0
	grow_vertical = Control.GROW_DIRECTION_END
	add_child(_body)
	_body.add_theme_constant_override("separation", 6)
	var title := Label.new()
	title.text = str(info.get("title", ""))
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", accent)
	title.add_to_group("keep_case")
	_body.add_child(title)
	_body.add_child(_details)
	_details.add_theme_constant_override("separation", 6)
	var detail := Label.new()
	detail.text = str(info.get("detail", ""))
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_theme_font_size_override("font_size", 22)
	detail.add_theme_color_override("font_color", UiStyle.INK)
	_details.add_child(detail)
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 6)
	_details.add_child(row)
	for relic in relics:
		var icon := ItemIcon.new()
		icon.custom_minimum_size = Vector2(60.0, 60.0)
		icon.color = relic.rarity_color()
		icon.glyph = UiIcons.relic_glyph(relic.display_name)
		icon.label = relic.label
		icon.border = relic.rarity_color()
		icon.tooltip_text = relic.display_name
		row.add_child(icon)
	for power in powers:
		var icon := ItemIcon.new()
		icon.custom_minimum_size = Vector2(60.0, 60.0)
		if power != null:
			icon.color = power.color
			icon.label = power.display_name.left(2).to_upper()
			icon.tooltip_text = power.display_name
		else:
			icon.locked = true
			icon.label = "-"
		row.add_child(icon)
	mouse_filter = Control.MOUSE_FILTER_STOP
	gui_input.connect(_on_input)


func _on_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed or (event is InputEventMouseButton and event.pressed):
		_folded = not _folded
		_details.visible = not _folded
		reset_size()
