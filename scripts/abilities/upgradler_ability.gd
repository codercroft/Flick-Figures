class_name UpgradlerAbility
extends FigureAbility
## Upgradler: a Grunt that hands out upgrades. Every `deaths_needed` (10) ally deaths (your figures knocked off, counted across the whole run
## while an Upgradler is in the deck: `RunManager.upgradler_deaths`, saved) one random squad figure with an open upgrade slot earns a
## PERMANENT upgrade of your choice, taken on the reward screen after the combat (`RunManager.upgrade_grants`; with no eligible
## figure the grant waits). One path only: XP Gamble, Soul Harvest, Soul Harvest, Coup de Grace (the second path is empty).
## The kill counters only count while an Upgradler with that upgrade is ON the table (his hooks run).

## Ally deaths (your figures knocked off) per permanent upgrade.
@export var deaths_needed := 10
## XP Gamble (tier 1): at the start of each combat one random eligible figure gets one random next-tier upgrade for that combat only.
@export var xp_gamble := false
## Soul Harvest (tier 2): every `squad_kills_needed` kills YOUR TEAM makes (any squad figure, the whole run, saved) also earns a permanent upgrade.
@export var soul_harvest := false
@export var squad_kills_needed := 15
## Coup de Grace (tier 3): if he makes the FINAL kill of a combat, he also earns a permanent upgrade (a grant on the reward screen).
@export var coup_de_grace := false


func on_kill_made(figure: Figure, _victim: Figure) -> void:
	if figure.team != Figure.Team.PLAYER or SandboxSetup.active:
		return
	if soul_harvest:
		RunManager.add_squad_kill(squad_kills_needed)


func on_team_kill(figure: Figure, _killer: Figure, _victim: Figure) -> void:
	if figure.team != Figure.Team.PLAYER or SandboxSetup.active or figure.knocked_off:
		return
	if soul_harvest:
		RunManager.add_squad_kill(squad_kills_needed)


func on_final_kill(figure: Figure) -> void:
	if coup_de_grace and figure.team == Figure.Team.PLAYER and not SandboxSetup.active:
		RunManager.add_final_kill_grant()


## Live counters under the figure on the table (his own side only): "4/10" ally deaths, then team kills once owned.
func draw_overlay(figure: Figure) -> void:
	if figure.team != Figure.Team.PLAYER:
		return
	var height := 34.0
	UpgradlerBadge.draw(figure, Vector2(0.0, figure.radius + height * 0.6), maxf(figure.radius * 5.0, 240.0), height,
			UpgradlerBadge.counters(self, soul_harvest))


func on_physics_process(figure: Figure, _delta: float) -> void:
	if UpgradlerBadge.animating() or _shown != [RunManager.upgradler_deaths, RunManager.upgradler_kills, RunManager.upgradler_squad_kills]:
		_shown = [RunManager.upgradler_deaths, RunManager.upgradler_kills, RunManager.upgradler_squad_kills]
		figure.queue_redraw()


var _shown: Array = []
