class_name UpgradlerAbility
extends FigureAbility
## Upgradler: a Grunt that hands out upgrades. Every `deaths_needed` (10) ally deaths (your figures knocked off, counted across the whole run
## while an Upgradler is in the deck: `RunManager.upgradler_deaths`, saved) one random squad figure with an open upgrade slot earns a
## PERMANENT upgrade of your choice, taken on the reward screen after the combat (`RunManager.upgrade_grants`; with no eligible
## figure the grant waits). One path only: XP Gamble, Soul Harvest, Collective Soul Harvest (the second path is empty).
## The kill counters only count while an Upgradler with that upgrade is ON the table (his hooks run).

## Ally deaths (your figures knocked off) per permanent upgrade.
@export var deaths_needed := 10
## XP Gamble (tier 1): at the start of each combat one random eligible figure gets one random next-tier upgrade for that combat only.
@export var xp_gamble := false
## Soul Harvest (tier 2): every `kills_needed` kills HE makes also earns a permanent upgrade.
@export var soul_harvest := false
@export var kills_needed := 5
## Collective Soul Harvest (tier 3): every `squad_kills_needed` kills the whole squad makes also earns a permanent upgrade.
@export var collective_harvest := false
@export var squad_kills_needed := 20


func on_kill_made(figure: Figure, _victim: Figure) -> void:
	if figure.team != Figure.Team.PLAYER or SandboxSetup.active:
		return
	if soul_harvest:
		RunManager.add_upgradler_kill(kills_needed)
	if collective_harvest:
		RunManager.add_squad_kill(squad_kills_needed)


func on_team_kill(figure: Figure, _killer: Figure, _victim: Figure) -> void:
	if figure.team != Figure.Team.PLAYER or SandboxSetup.active or figure.knocked_off:
		return
	if collective_harvest:
		RunManager.add_squad_kill(squad_kills_needed)


## Live counters under the figure on the table (his own side only): "4/10" ally deaths, then kills and squad kills once owned.
func draw_overlay(figure: Figure) -> void:
	if figure.team != Figure.Team.PLAYER:
		return
	var height := 34.0
	UpgradlerBadge.draw(figure, Vector2(0.0, figure.radius + height * 0.6), maxf(figure.radius * 5.0, 240.0), height,
			UpgradlerBadge.counters(self, soul_harvest, collective_harvest))


func on_physics_process(figure: Figure, _delta: float) -> void:
	if UpgradlerBadge.animating() or _shown != [RunManager.upgradler_deaths, RunManager.upgradler_kills, RunManager.upgradler_squad_kills]:
		_shown = [RunManager.upgradler_deaths, RunManager.upgradler_kills, RunManager.upgradler_squad_kills]
		figure.queue_redraw()


var _shown: Array = []
