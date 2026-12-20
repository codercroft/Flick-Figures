class_name UpgradlerAbility
extends FigureAbility
## Upgradler: a Grunt that hands out upgrades. Every `flicks_needed` (20) flicks your squad makes (counted across the whole run
## while an Upgradler is in the deck: `RunManager.upgradler_flicks`, saved) one random squad figure with an open upgrade slot earns a
## PERMANENT upgrade of your choice, taken on the reward screen after the combat (`RunManager.upgrade_grants`; with no eligible
## figure the grant waits). One path only: XP Gamble, Soul Harvest, Collective Soul Harvest (the second path is empty).
## The kill counters only count while an Upgradler with that upgrade is ON the table (his hooks run).

## Squad flicks per permanent upgrade.
@export var flicks_needed := 20
## XP Gamble (tier 1): at the start of each combat one random eligible figure gets one random next-tier upgrade for that combat only.
@export var xp_gamble := false
## Soul Harvest (tier 2): every `kills_needed` kills HE makes also earns a permanent upgrade.
@export var soul_harvest := false
@export var kills_needed := 10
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
