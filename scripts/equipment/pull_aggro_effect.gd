class_name PullAggroEffect
extends FigureAbility
## Pull Aggro: while the figure wearing it is on the table, every enemy action targets it (flicks, placements, Fat Man's grab,
## the Evil Wizard's curse...). Enemies only consider shots at it; when none can reach it they move toward it. When it is gone
## they go back to normal. See `Main.aggro_filter`.


func pulls_aggro(_figure: Figure) -> bool:
	return true
