class_name BossInfoView
extends VBoxContainer
## One boss's info card: a tile in its map colour, its name and act, then HOW TO WIN, RULES, TIP and (when wanted) the Boss
## Upgrades changes. Text comes from BossInfo. Used by RunInfo's Boss Info panel and by the Compendium's boss page.


## `upgrades`: "active" = only when the run's Ascension has Boss Upgrades on, "always" = always (the Compendium), "never".
static func make(boss: BossData, upgrades := "active", demo := true) -> BossInfoView:
	var view := BossInfoView.new()
	view.build(boss, upgrades, demo)
	return view


func build(boss: BossData, upgrades: String, demo := true) -> void:
	add_theme_constant_override("separation", 14)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cfg: AscensionConfig = RunManager.config.ascension
	var show := upgrades == "always" or (upgrades == "active" and RunManager.asc(cfg.level_bosses))
	var info := BossInfo.lines(boss, cfg if show else null)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 20)
	add_child(header)
	var tile := _Tile.new()
	tile.boss = boss
	tile.custom_minimum_size = Vector2(150.0, 150.0)
	header.add_child(tile)
	var names := VBoxContainer.new()
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(names)
	names.add_child(NameFit.label(boss.display_name, 52, UiStyle.INK))
	names.add_child(NameFit.label("Boss, act %d" % _act_of(boss), 32, UiStyle.INK_SOFT))
	# A looping live demo of the boss's key mechanic (never during a real fight: the picture above stays then).
	if demo and (RunManager.combat == null or RunManager.combat is DemoStage):
		var view := DemoView.new()
		view.show_boss(boss)
		add_child(view)
	_section("HOW TO WIN", [info.win])
	var rules: Array = info.rules
	if not rules.is_empty():
		_section("RULES", rules, true)
	if info.tip != "":
		_section("TIP", [info.tip])
	var ups: Array = info.upgrades
	if show and not ups.is_empty():
		_section("ASCENSION %d: BOSS UPGRADES" % cfg.level_bosses, ups, true)


func _section(heading: String, lines: Array, bullets := false) -> void:
	var tag := UiStyle.tag(heading, true)
	tag.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add_child(tag)
	for line in lines:
		var label := NameFit.label(("- " if bullets else "") + str(line), 32, UiStyle.INK, 900.0, 200.0)
		add_child(label)


static func _act_of(boss: BossData) -> int:
	var reg: FigureRegistry = RunManager.config.registry
	for i in 3:
		if [reg.bosses_act1, reg.bosses_act2, reg.bosses_act3][i].has(boss):
			return i + 1
	return 1


## The boss's map tile in its map colour.
class _Tile extends Control:
	var boss: BossData

	func _draw() -> void:
		var r := minf(size.x, size.y) * 0.5
		var c := size * 0.5
		draw_rect(Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), boss.map_color)
		draw_rect(Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), UiStyle.INK, false, 5.0)
		var ink := Color.WHITE
		var font := UiStyle.ui_font()
		if boss.map_icon != FigureIcons.Icon.NONE:
			FigureIcons.draw(self, boss.map_icon, c + Vector2(0.0, -r * 0.28), r * 0.42, ink)
			draw_string(font, c + Vector2(-r, r * 0.62), boss.map_label, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, int(r * 0.5), ink)
		else:
			draw_string(font, c + Vector2(-r, r * 0.3), boss.map_label, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, int(r * 0.9), ink)
