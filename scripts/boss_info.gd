class_name BossInfo
extends RefCounted
## The short rules text of every boss ("HOW TO WIN", "RULES", "TIP", Boss Upgrades changes) for the Boss Info panel and the
## Compendium. Numbers are read from the boss data, its abilities and AscensionConfig, so they stay right when values change.
## `lines(boss, ascension)` -> {win: String, rules: Array[String], tip: String, upgrades: Array[String]}.
## `upgrades` is empty unless `ascension` (an AscensionConfig) is given; the caller decides when to show it.


static func lines(boss: BossData, cfg: AscensionConfig = null) -> Dictionary:
	var body: FigureData = boss.enemies[0] if not boss.enemies.is_empty() else null
	var ability = body.ability if body != null else null
	var count := boss.enemies.size()
	var up: Array[String] = []
	var result := {"win": "Knock %s off the table." % boss.display_name, "rules": [], "tip": "", "upgrades": up}
	match boss.display_name:
		"The Wall":
			result.win = "Knock all %d wall pieces off the table." % count
			result.rules = [
				"The pieces never flick, but the whole wall creeps toward your deck after every enemy turn. If any piece reaches your deck line, you lose.",
				"The pieces are very heavy.",
			]
			result.tip = "Work on one end piece at a time; hitting from an angle beats hitting head-on. Explosives and heavy figures pay off here. Don't waste turns: the clock is the wall."
			if cfg != null:
				up.append("The wall creeps x%s faster." % _num(cfg.wall_creep_multiplier))
		"Sniper Squad":
			result.win = "Knock all %d snipers off." % count
			result.rules = ["Snipers are light and fragile but very accurate, and they flick %s per turn." % _times(boss.enemy_flicks_per_turn)]
			result.tip = "Almost any solid hit knocks a sniper off. Spread your shots, and don't bunch your figures up in a line they can bowl through."
			if cfg != null:
				up.append("%d snipers." % cfg.sniper_count)
		"Slippery Jim":
			var stacks: int = ability.stacks if ability != null and "stacks" in ability else 5
			result.win = "Knock Jim off the table."
			result.rules = [
				"He starts with %d Slippery stacks. While he has stacks, every hit and explosion on him is cancelled and the hitter bounces off; each separate hit uses up a stack." % stacks,
				"Magnets and glue don't work on him while he has stacks.",
			]
			result.tip = "Strip his stacks with cheap, quick hits (many small touches beat one big one), then save your strongest flick for when he's bare."
			if cfg != null:
				up.append("%d Slippery stacks." % (stacks + cfg.jim_extra_stacks))
		"Trangle":
			result.win = "Knock Trangle off the table."
			result.rules = [
				"A heavy spinning triangle that flicks %s per turn." % _times(boss.enemy_flicks_per_turn),
				"It spins after every flick, so its hollow sides sweep up anything nearby.",
			]
			result.tip = "Hit it on a corner, not a flat side, and stay out of reach while it's spinning. It's heavy: combine hits or use explosions near the edge."
			if cfg != null:
				up.append("Spins x%s faster and flicks %s per turn." % [_num(cfg.trangle_spin_multiplier), _times(cfg.trangle_flicks)])
		"Slime":
			var pieces: int = ability.piece_count if ability != null and "piece_count" in ability else 2
			result.win = "Knock every slime piece off."
			result.rules = [
				"The big slime splits into %d medium slimes when hit hard enough or caught in any explosion; medium ones split into %d small ones. Small ones never split." % [pieces, pieces],
				"New pieces ignore hits for a moment.",
			]
			result.tip = "Splitting it makes more targets but each piece is lighter. Split it near an edge so the pieces start close to falling off."
			if cfg != null:
				up.append("Each slime splits into %d." % cfg.slime_pieces)
		"The Expandler":
			var growth: float = ability.growth if ability != null and "growth" in ability else 1.1
			result.win = "Knock the Expandler off the table (through broken back or side glass, or the open bottom)."
			result.rules = [
				"His aura takes over your figures inside it, like a Bummer.",
				"After every enemy turn his aura and his hitting power grow by %d%%, compounding." % roundi((growth - 1.0) * 100.0),
				"Glass panels guard the back and sides until broken (%d hits each)." % boss.glass_hits,
			]
			result.tip = "Speed matters: the longer the fight, the bigger the aura. Break a glass panel early so you have a way to knock him off, and keep your figures out of the aura."
			if cfg != null:
				up.append("Glass panels need %d hits." % (boss.glass_hits + cfg.glass_extra_hits))
		"Skull-o-tron":
			var arms: int = ability.arm_count if ability != null and "arm_count" in ability else 3
			result.win = "Knock off the core and every Skull Ball."
			result.rules = [
				"A very heavy spinning skull with %d arms." % arms,
				"A fast hit on an arm, or any arm touching a pin, breaks it off as a separate Skull Ball.",
				"Without arms, the core is much lighter.",
			]
			result.tip = "Break the arms first (pins help: push an arm into one). A bare core is easy to knock off."
			if cfg != null:
				up.append("%d arms." % cfg.skull_arms)
		"Mad Creator":
			result.win = "Knock the Creator himself off; the fight ends at once."
			result.rules = [
				"He goes FIRST, and EVERY helper he has out gets its own flick each turn: the enemy flicks 1 + one per helper (at most 5).",
				"He starts in a box of breakable walls, and glass guards the back and sides.",
				"Once the box is open, he runs to new spots and summons helpers (up to %d out at once)." % boss.max_summons,
			]
			result.tip = "Ignore the helpers when you can: the Creator is the only target that matters. Break the box on the side you can reach, then go straight for him."
			if cfg != null:
				up.append("Glass panels need %d hits; one helper space summons a Bombo." % (boss.glass_hits + cfg.glass_extra_hits))
		"Fat Man":
			result.win = "Start phase 2 (burst his stomach with %d hits, OR knock both hands off the table), then knock Lil' Slugger off." % boss.fat_man_hits
			result.rules = [
				"His hands grab one of your figures on one turn and throw it on the next.",
				"Hitting a hand hard while it's holding someone makes it drop them.",
				"Thrown figures can hit your figures still on the deck.",
			]
			result.tip = "Any touch on the stomach counts, so cheap quick flicks add up. Knocking both heavy hands off skips the stomach entirely. In phase 2, Lil' Slugger hits back with his bat: hit him from the side."
			if cfg != null:
				up.append("The stomach needs %d hits; Lil' Slugger flicks %s per turn." % [boss.fat_man_hits + cfg.fat_man_extra_hits,
						_times(boss.phase_two_flicks + cfg.slugger_extra_flicks)])
		_:
			result.rules = [boss.description] if boss.description != "" else []
	return result


## The Ascension level that turns the Boss Upgrades on (0 = none).
static func upgrades_level(cfg: AscensionConfig) -> int:
	return cfg.level_bosses if cfg != null else 0


static func _num(value: float) -> String:
	return str(snappedf(value, 0.01))


static func _times(n: int) -> String:
	return "once" if n == 1 else ("twice" if n == 2 else "%d times" % n)
