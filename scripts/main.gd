extends Node2D
## Game controller: spawns figures, reads touch input, runs the player/enemy turn loop.

enum State { PLAYER_TURN, AIMING, SETTLING, ENEMY_TURN, GAME_OVER }

const REWARD_SCENE := "res://scenes/reward.tscn"
const MAP_SCENE := "res://scenes/map.tscn"

@export var figure_scene: PackedScene

@export_group("Flick")
## Impulse of a full-strength flick. Launch speed = force * figure's power multiplier / mass.
@export var max_flick_force := 2400.0
## Drag this far, as a fraction of the screen width, for a full-strength flick.
@export_range(0.1, 0.6) var max_pull_fraction := 0.3
## Drags shorter than this (px) are cancelled instead of flicking.
@export var min_pull_distance := 40.0
## Spitter: hold still this long (seconds, within min_pull_distance) to start spraying instead of flicking.
@export var spray_hold_seconds := 0.25
## Enemy Spitter: how long its AI sprays (seconds, at most its water).
@export var enemy_spray_seconds := 1.6
## Extra px around a figure that still counts as touching it.
@export var grab_padding := 30.0

@export_group("Figures")
## (Which figures fight comes from the RunManager autoload: your deck and this combat's enemies.)
## Base damping for all figures; each FigureData multiplies it. Higher = stops sooner.
## Slide distance ~ speed / damping.
@export var figure_damping := 1.5
## Figures slower than this (px/s) count as slow...
@export var stop_speed := 15.0
## ...and stop dead after being slow for this many physics frames in a row.
@export var settle_frames := 5

@export_group("Enemy")
## Pause (seconds) before each enemy flicks.
@export var enemy_think_time := 0.6
## Pause (seconds) after "Bummed out!" before a figure inside a Bummer's aura flicks itself.
@export var takeover_delay := 0.9
## The same enemy can't flick twice in a row (unless it is the only one that can flick).
@export var no_repeat_enemy := true
## Slime and Skull-o-tron fights: the enemy side flicks once per turn for each of its units on the table
## (every slime piece; the core and each Skull Ball), but never more than this many.
@export var max_enemy_flicks := 5

@export_group("Turn")
## Old rule: once every figure has been flicked, the player taps one on the board to reload it
## to the deck. Off (default): all remaining figures simply become flickable again where they
## are. Either way every figure must be flicked before the same one can go again.
@export var reload_enabled := false
## Wait this long (seconds) after a flick before checking that everything has stopped.
@export var settle_delay := 0.3
## Safety net: if figures still move this long (seconds) after a flick, stop them all.
@export var max_settle_time := 6.0
## After this long (seconds) of waiting, show (and print) which figures are still moving.
@export var settle_debug_after := 5.0
@export var settle_debug := true
## Last resort: if a whole turn takes this long (seconds), hand control back to the player.
@export var turn_timeout := 90.0
@export var knock_off_fade_time := 0.4
## Ignore taps this long (seconds) after the run-over screen appears.
@export var restart_tap_delay := 0.5
## Pause (seconds) after the last enemy falls before the reward screen.
@export var reward_delay := 1.2

var _state := State.PLAYER_TURN
var _players: Array[Figure] = []
var _enemies: Array[Figure] = []
## Scapegoat's decoys: player-side Figures that are targets for the enemy but not part of _players (no flicks, no income, no loss check).
var _decoys: Array[Figure] = []
## The Hat Man (an independent figure on neither side's win condition; in no side's list, never a target). null = none.
var _hat_man: Figure
var hat_man_moves := 0  # how many slow moves he has made this fight (the test reads it)
const DECOY_DATA := preload("res://resources/figures/scapegoat_decoy.tres")
var _last_player_flicker: Figure
## What the bonus offer is for: "flick" (a bonus flick), "spray" (a Spitter may spray after its flick) or "toss" (a Cluster may toss
## another clustling). The Skip button ends the offer.
var _bonus_mode := "flick"
var _bonus_figure: Figure  # Speedo: the figure that may take its extra flick right now
var _enemy_flicks := 1  # flicks the enemy side takes per turn (from RunManager; per-unit bosses: see _enemy_flicks_now)
var _last_flicker: Figure  # the enemy that flicked last (for no_repeat_enemy)
var _final_kill_credit   # the player figure that made the latest enemy kill (Coup de Grace: the last one ends the combat)
var _minion_flicked := {}  # Mad Creator fight: the minions that already flicked this enemy turn (each gets its own flick)
var _enemy_cycle := {}  # enemies that have flicked since the enemy side's flicks last reset (instance ids)
var _aim_figure: Figure
var _selected: Figure  # the figure chosen for aiming (highlighted)
var _turn_serial := 0  # bumped by the watchdog so a stuck turn's coroutines stop
var _busy_time := 0.0  # seconds spent settling or in the enemy turn
var _bonus_queue: Array = []  # player figures that get a flick right after the current one settles
var _press_on_selected := false  # the current press landed on the figure that was already selected
var _hold_pending := false  # Spitter: this touch may turn into a spray if it is held still
var _hold_time := 0.0
var _spraying := false
var _last_touch := Vector2.ZERO
var _press_was_empty := false  # the current touch started on empty board (a tap there can place a pin)
var _touch_index := -1
var _touch_start := Vector2.ZERO
var _needs_reload := false  # reload mode only: nothing flickable, tap a board figure to reload it
var _can_restart := false
var _flicker: Figure  # the figure whose flick is in progress (Bloodluster counts the kills it causes)
var _nudge_kills := {}  # Rally-nudged figure -> opposing figures it knocked off (Bloodluster's bonus flick)
var _flick_kills := 0  # opposing figures knocked off since that flick started
## Whose turn it is (a Figure.Team), or -1 when nobody's: turrets fire only on the OPPOSING side's turn, and a
## Ghost only wraps on its own side's.
var turret_side := -1
## Turrets (Engineer) fire during BOTH sides' turns, but only while a turn's movement is in progress: between a
## flick and the moment the board settles, and only while some figure that was not merely nudged by a pellet is still
## moving (`turret_may_fire`, updated every physics frame). Pellets in flight never hold up the settle check.
var turret_may_fire := false
var _settling := false

var _top_bar := TopBar.new()
var _tutorial  # (a TutorialDirector, untyped to avoid a script cycle)  # the tutorial fight's script (Tutorial.active only)
var sandbox: SandboxPanel  # Sandbox mode only (SandboxSetup.active)
var _manual_enemy := false  # Sandbox "AI off": the user is flicking the enemy side this turn

# Relics read these.
## Flicks the player has taken this combat (Opening Act: the first one is boosted).
var player_flicks := 0
## Player turns that are completely over (control passed to the enemy): bonus flicks, Extra Turn and Out the Gate flicks inside
## one turn do not count. Count Downula's countdown reads it.
var player_turns_done := 0
## Second Wind: set once it has brought a figure back this combat.
var second_wind_used := false
var enemy_flicks_made := 0  # enemy flicks this combat (the Opening Act enemy relic doubles the first)
var _player_turns_started := 0  # player turns this combat (an enemy Safety Net acts on the second)
var _gate_pending := false  # Out the Gate: the first player turn still owes its second flick
var _gate_window := false  # the second flick is on offer (Skip button shown)
var combat_first_flicker: Figure  # Safe Landing: the first player figure flicked this combat
var first_flick_window := false  # Safe Landing: true from that flick until the next player turn starts
var _combat_first_flick_done := false
var turn_first_flicker: Figure  # Safe Landing: the first player figure flicked this turn (cleared when the next player turn starts)
var enemy_turns_done := 0  # enemy turns FINISHED this combat (the Expandler's aura and knockback grow with it)
var _enemy_turns_taken := 0  # enemy turns started this combat (relics act on the first)
var _figures_lost := 0  # player figures knocked off for good (Clean Sheet)

# Powers (see "Powers API" below).
## Multiplies the next flick's force (Super Flick sets it to 3; it resets after a flick).
var flick_boost := 1.0
## Extra flicks owed to the player (Extra Turn): taken right after the next flick settles.
var extra_turns := 0
var _power_slot := -1  # the power waiting for a target (-1 = none)
var _painting := false  # a Paint Brush stroke is being drawn
var _paint_left := 0.0  # paint area (px^2) still in the pot
var _paint_last := Vector2.INF
var _paint_used_any := false
var _paint_meter: ProgressBar
var _power_targets: Array = []
var _snapshot := {}  # every figure as it was before the player's last flick (for Rewind)

var _creator_box: CreatorBox  # the Mad Creator's box (only in that boss fight)
var _nunchuck_rope: NunchuckRope  # the rope between the two Nunchucks (Main._link_nunchucks)
var _downula: Figure  # Count Downula (his own flicks at countdown 0, see _downula_turn)
var _wizard: Figure  # The Evil Wizard (his own turn: curse, summon, every summon flicks)
var _fat_man: FatMan  # Fat Man's stomach and hands (only in that boss fight)

@onready var board := $Board
@onready var arena: Arena = $Arena
@onready var figures_root := $Figures
@onready var aim_line := $AimLine
@onready var ui := $UI
@onready var game_feel := $GameFeel
@onready var ai: EnemyAI = $EnemyAI


## Height (px) reserved at the bottom for the turn label, status line and power buttons.
const BOTTOM_UI_HEIGHT := 250.0


func _ready() -> void:
	if Tutorial.active:
		Tutorial.fill_entries(board.board_rect, board.deck_rect)  # (the tutorial fight: 3 Grunts each side, see Tutorial)
	if not SandboxSetup.active:
		RunManager.take_combat_snapshot()  # (Reset button / Lizard's Foot start the fight over from this)
	RunManager.combat = self
	if not SandboxSetup.active:
		MusicManager.set_music_state(RunManager.act + 1, _music_context())
	elif Tutorial.active:
		MusicManager.set_music_state(1, MusicManager.COMBAT)
	add_child(_top_bar)
	var insets := SafeArea.insets()
	ui.apply_bottom_inset(insets.bottom)
	ui.power_pressed.connect(_on_power_slot_pressed)
	ui.bonus_skipped.connect(func(): if _bonus_figure != null and _state == State.PLAYER_TURN: _skip_bonus_flick())
	ui.set_powers(RunManager.powers)
	RunInfo.powers_changed.connect(_on_powers_discarded)
	_update_status()
	var boss_wall := RunManager.node != null and RunManager.node.type == MapNode.Type.BOSS \
			and RunManager.boss != null and RunManager.boss.back_wall
	boss_wall = boss_wall or RunManager.encounter_back_wall  # (Brainrot Bros: a back wall like the boss arenas)
	arena.build(RunManager.arena, board.board_rect, boss_wall)
	if RunManager.node != null and RunManager.node.type == MapNode.Type.BOSS and RunManager.boss != null and RunManager.boss.glass_edges:
		arena.add_glass_edges(board.board_rect.size, RunManager.boss.glass_across, RunManager.boss.glass_down, RunManager.glass_hits_needed)
	var banner: Array[String] = []
	var hat_role := "" if SandboxSetup.active else RunManager.hat_man_role()
	var boss_fight: bool = RunManager.boss != null and RunManager.node != null and RunManager.node.type == MapNode.Type.BOSS
	if boss_fight:
		banner.append(RunManager.boss.display_name)  # the boss announces itself
	if RunManager.encounter_name != "":
		banner.append(RunManager.encounter_name)
	if RunManager.arena != null:
		banner.append("%s (%s)" % [RunManager.arena.display_name, RunManager.arena.difficulty_name()])
	if RunManager.penalty_text != "":
		banner.append(RunManager.penalty_text)
	if hat_role == "hostile":
		banner.append("The Hat Man is here.")
	elif hat_role == "ally":
		banner.append("The Hat Man fights at your side.")
	if not RunManager.enemy_relics.is_empty():
		var relic_names: Array[String] = []
		for relic in RunManager.enemy_relics:
			relic_names.append("%s: %s" % [relic.display_name, relic.description])
		banner.append("Enemy relic - " + ", ".join(relic_names))
		ui.show_enemy_relics("Enemy relic: " + ", ".join(RunManager.enemy_relics.map(func(r): return r.display_name)), TopBar.height() + 8.0)
	if RunManager.boss != null and RunManager.boss.glass_edges and RunManager.node != null and RunManager.node.type == MapNode.Type.BOSS:
		banner.append("Break the glass (%d hits a panel) to knock him off" % RunManager.glass_hits_needed)
	if RunManager.boss != null and RunManager.boss.fat_man and RunManager.node != null and RunManager.node.type == MapNode.Type.BOSS:
		banner.append("Hit his stomach %d times, or knock both hands off the table" % RunManager.fat_man_hits_needed)
	if not banner.is_empty():
		ui.show_banner(banner, Color(1.0, 0.82, 0.25) if (RunManager.encounter_name != "" or boss_fight) else Color.WHITE)
	_fit_world(TopBar.height(), maxf(BOTTOM_UI_HEIGHT, ui.bottom_height() - insets.bottom + 33.0) + insets.bottom + (SandboxPanel.STRIP_RESERVE * UiStyle.text_scale if SandboxSetup.active and not Tutorial.active else 0.0))
	_spawn_players()
	_spawn_enemies()
	if SandboxSetup.active:
		_sandbox_spawn_entries()
	_spawn_decoys()
	if hat_role != "":
		_spawn_hat_man_for_fight(hat_role)
	if RunManager.node != null and RunManager.node.type == MapNode.Type.BOSS and RunManager.boss != null \
			and RunManager.boss.creator_box and not _enemies.is_empty():
		_creator_box = CreatorBox.new()
		arena.add_child(_creator_box)
		_creator_box.build(board.board_rect, RunManager.boss, _enemies[0])
	if RunManager.node != null and RunManager.node.type == MapNode.Type.BOSS and RunManager.boss != null and RunManager.boss.fat_man:
		_fat_man = FatMan.new()
		arena.add_child(_fat_man)
		_fat_man.build(board.board_rect, RunManager.fat_man_hits_needed)
		_fat_man.stomach.burst.connect(func(): _start_phase_two.call_deferred())  # (a physics callback set it off)
		_fat_man.hands_lost.connect(func(): _start_phase_two.call_deferred(true))  # (both hands knocked off: he falls)
		_fat_man.hand_lost.connect(_on_fat_hand_lost)
		_spawn_fat_hands()
	_enemy_flicks = maxi(RunManager.enemy_flicks_per_turn, 1)
	board.show_deck_line = _has_creeper()
	_find_wizard()
	_find_downula()
	_link_nunchucks()
	_raise_opening_shields()
	if RunManager.enemy_goes_first and not (SandboxSetup.active and SandboxSetup.ai_off):
		_state = State.ENEMY_TURN  # the enemy side takes the opening turn (EncounterData.enemy_goes_first)
		_run_enemy_turn()
	else:
		_start_player_turn()
	_place_opening_turrets()
	if not RunManager.powers.is_empty() and RunManager.powers.any(func(power): return power != null):
		Tutorial.tip(self, "powers", "Tap a power to use it. It does not use up your turn.")
	if Tutorial.active:
		ui.power_bar.hide()  # (no powers in the tutorial)
		_tutorial = TutorialDirector.new()
		add_child(_tutorial)
		_tutorial.setup(self)
	elif SandboxSetup.active:
		sandbox = SandboxPanel.new()
		add_child(sandbox)
		sandbox.setup(self)


## Enemy Engineers (Siege) have their turret up from the very start of the combat, before the player's first flick.
func _place_opening_turrets() -> void:
	await get_tree().physics_frame  # the spots are checked in the physics space
	if not is_inside_tree() or _state == State.GAME_OVER:
		return
	_place_enemy_turrets()


## Ultimate Shieldon starts the combat with every intact segment up, facing the nearest player figure (straight down
## if there is none). Called synchronously from _ready and from sandbox_spawn. It looks at the figure's CORE ability,
## because gear (equipment, finish, upgrade) wraps `ability` in a CombinedAbility, which used to skip the shield.
func _raise_opening_shields() -> void:
	for enemy in _enemies:
		raise_opening_shield(enemy)


func raise_opening_shield(enemy: Figure) -> void:
	if _is_alive(enemy) and enemy.core_ability() is UltimateShieldonAbility:
		enemy.core_ability().raise_shield(enemy)


func _exit_tree() -> void:
	if RunInfo.powers_changed.is_connected(_on_powers_discarded):
		RunInfo.powers_changed.disconnect(_on_powers_discarded)
	if RunManager.combat == self:
		RunManager.combat = null


## Wikka Wat: reverses the fastest-moving Wikka Wat of the player's that can be reversed right now. True if one was.
func try_reverse_tap() -> bool:
	var best: Figure = null
	var best_speed := 0.0
	for figure in _players:
		if _is_alive(figure) and figure.ability.can_reverse(figure) and figure.linear_velocity.length() > best_speed:
			best = figure
			best_speed = figure.linear_velocity.length()
	var reversed: bool = best != null and best.ability.use_reverse(best)
	# Magnet's Repel Pulse: the same tap anywhere repels with every moving player Magnet that has a pulse ready.
	var pulsed := false
	for figure in _players:
		if _is_alive(figure):
			var tap: Dictionary = figure.ability.get_tap_ability(figure)
			if not tap.is_empty() and tap.kind == "moving" and tap.ready and figure.ability.use_tap_ability(figure, figure.global_position):
				pulsed = true
	return reversed or pulsed


## Enemy Wikka Wats look every few physics frames whether a reverse or redirect would set up a better hit.
func _enemy_wikka_step() -> void:
	if (_state != State.ENEMY_TURN and _state != State.SETTLING) or Engine.get_physics_frames() % 3 != 0:
		return  # (the player's own turn too: an enemy Wikka Wat may reverse once while the player's flick plays out)
	for enemy in _enemies:
		if _is_alive(enemy) and not enemy.ability.get_reverse_stats(enemy).is_empty() and enemy.ability.can_reverse(enemy):
			var direction := ai.choose_wikka_reverse(enemy, _players, board.get_table_rect())
			if direction != Vector2.ZERO:
				enemy.ability.use_reverse(enemy, direction)
		if _is_alive(enemy):  # an enemy Magnet's Repel Pulse
			var tap: Dictionary = enemy.ability.get_tap_ability(enemy)
			if not tap.is_empty() and tap.kind == "moving" and tap.ready and enemy.ability.ai_wants_tap(enemy, _players):
				enemy.ability.use_tap_ability(enemy, enemy.global_position)


func _physics_process(_delta: float) -> void:
	_enemy_wikka_step()
	if SandboxSetup.active and SandboxSetup.free_flick:
		for figure in _all_figures():
			if _is_alive(figure) and not figure.flickable:
				figure.flickable = true
		turret_may_fire = _real_motion()
	_knock_off_fallen_figures()
	if not (SandboxSetup.active and SandboxSetup.free_flick):
		turret_may_fire = _settling and _state != State.GAME_OVER and _real_motion()


## The short instruction for the big hint above the power bar: a selected figure's tap / hold ability (its `get_hint`), a bonus
## flick, or a moving figure's tap ability (Wikka Wat's reverse, Magnet's pulse). "" = none (used, or not available).
func _compute_hint() -> String:
	if _state == State.GAME_OVER or RunInfo.is_open:
		return ""
	if _tutorial != null:
		return _tutorial.prompt()
	if _state == State.PLAYER_TURN or _state == State.AIMING:
		if _spraying:
			return ""
		if _bonus_figure != null or _gate_window:
			if _is_alive(_bonus_figure) and _bonus_mode != "flick":
				return _bonus_figure.ability.get_hint(_bonus_figure)
			return "Flick again, or Skip"
		if _is_alive(_selected):
			return _selected.ability.get_hint(_selected)
		return ""
	if _state == State.SETTLING or _state == State.ENEMY_TURN:
		for figure in _players:
			if _is_alive(figure):
				var hint: String = figure.ability.get_moving_hint(figure)
				if hint != "":
					return hint
	return ""


## Watchdog: the turn loop should always finish, but if it ever gets stuck, recover.
func _process(delta: float) -> void:
	ui.set_powers_enabled(_state == State.PLAYER_TURN)
	ui.set_hint(_compute_hint())
	ui.set_bonus_visible((_bonus_figure != null or _gate_window) and (_state == State.PLAYER_TURN or _state == State.AIMING))
	if _hold_pending and _state == State.AIMING:
		_hold_time += delta
		if _hold_time >= spray_hold_seconds:
			_start_spray()
	if _state != State.SETTLING and _state != State.ENEMY_TURN:
		return
	_busy_time += delta
	if _busy_time > turn_timeout:
		push_error("[turn] stuck for %.0fs in state %d; handing control back to the player" % [_busy_time, _state])
		_turn_serial += 1
		_force_settle()
		_start_player_turn()


# --- Input -------------------------------------------------------------------
# Written against touch events; "emulate touch from mouse" makes the mouse work too.

func _input(event: InputEvent) -> void:
	# Wikka Wat: while things move after the player's flick, a tap anywhere reverses a moving Wikka Wat.
	if (_state == State.SETTLING or _state == State.ENEMY_TURN) and event is InputEventScreenTouch and event.pressed and not RunInfo.is_open \
			and not (ui.is_over_power_bar(event.position) or _top_bar.is_over(event.position)) \
			and not (SandboxSetup.active and sandbox != null and sandbox.is_over_ui(event.position)):
		try_reverse_tap()
		return
	# Only the player's turn (and the run-over screen) takes touches. Everything else is ignored.
	if _state != State.PLAYER_TURN and _state != State.AIMING and _state != State.GAME_OVER:
		return
	# The run info overlay is open: the game behind it ignores touches.
	if RunInfo.is_open:
		return
	if SandboxSetup.active and (SandboxSetup.mode != SandboxSetup.Mode.PLAY or (sandbox != null and sandbox.is_over_ui(event.position) \
			and event is InputEventScreenTouch and event.pressed)):
		return  # (the sandbox's edit mode and its own controls take the touches)
	# Taps on the power buttons and the status bar are for them, not for aiming.
	if event is InputEventScreenTouch and event.pressed and (ui.is_over_power_bar(event.position) or ui.is_over_skip(event.position) or _top_bar.is_over(event.position)):
		return
	if event is InputEventScreenTouch:
		var pos := _to_world(event.position)
		if event.pressed:
			_on_press(event.index, pos)
		elif event.index == _touch_index:
			if event.canceled:
				_cancel_aim()
			else:
				_release_aim(pos)
	elif event is InputEventScreenDrag and event.index == _touch_index:
		_update_aim(_to_world(event.position))


## Places the board and deck between the status bar and the bottom controls, centered, and shrinks
## them if the screen is short. Done with the camera, so every position in the game stays the same.
func _fit_world(top_px: float, bottom_px: float) -> void:
	var view := get_viewport_rect().size
	var margin := 24.0
	var board_rect: Rect2 = board.board_rect
	var block := Rect2(board_rect.position.x - margin, board_rect.position.y - margin,
			board_rect.size.x + margin * 2.0, board.deck_rect.end.y - board_rect.position.y + margin * 2.0)
	var available := view.y - top_px - bottom_px
	var zoom := minf(1.0, minf(available / block.size.y, view.x / block.size.x))
	var screen_center := Vector2(view.x / 2.0, top_px + available / 2.0)
	game_feel.camera.zoom = Vector2(zoom, zoom)
	game_feel.camera.position = block.get_center() - screen_center / zoom


func _to_world(screen_pos: Vector2) -> Vector2:
	return get_canvas_transform().affine_inverse() * screen_pos


func _on_press(index: int, pos: Vector2) -> void:
	match _state:
		State.PLAYER_TURN:
			if _power_slot >= 0:
				if RunManager.powers[_power_slot].effect.target_mode == PowerEffect.Target.DRAW:
					_begin_paint(index, pos)
				else:
					_try_power_target(pos)
			elif _needs_reload:
				_try_reload(pos)
			else:
				_begin_aim(index, pos)
		State.GAME_OVER:
			if _can_restart:
				get_tree().change_scene_to_file(NodeScenes.MENU_SCENE)


# --- Player turn: reload, aim, flick -----------------------------------------

## `new_round` is false for an Extra Turn flick: the round (and the powers that last a round)
## doesn't advance.
## Counts real side changes (a player turn or an enemy turn); bonus flicks and Extra Turns never advance it.
var side_turn_serial := 0


func _start_player_turn(new_round := true) -> void:
	if new_round:
		side_turn_serial += 1
	turn_first_flicker = null
	if _combat_first_flick_done:
		first_flick_window = false  # (Safe Landing ends with the enemy turn that followed the first flick)
	_end_turn_for_all()  # (the enemy's turn is over)
	enemy_turns_done = _enemy_turns_taken  # (counts each finished enemy turn once, never an Extra Turn or Out the Gate flick)
	_clear_temp_buffs(Figure.Team.PLAYER)
	arena.remove_starter_walls()  # Starter Walls: they only last through the enemy turn
	_cancel_power()
	if new_round:
		arena.remove_edge_walls()  # Safety Net: the player's wall only lasts through the enemy's turn
		RunManager.enemy_relic_player_turn_start(self, _player_turns_started)  # an enemy Safety Net covers the top edge
		_player_turns_started += 1
		if _player_turns_started == 1:
			_gate_pending = RunManager.relic_extra_first_flick()  # Out the Gate
	if new_round:
		for figure in _all_figures():
			if _is_alive(figure):
				figure.tick_round()
		arena.tick_round()
		_tick_stabs(Figure.Team.PLAYER)
	_expire_bonus_offer()
	for figure in _players:
		if _is_alive(figure):
			figure.turn_flicks = 0
			figure.bonus_flicks_used = 0
	_bonus_figure = null
	arena.prune_temp_pins()
	arena.prune_turrets()
	turret_side = Figure.Team.PLAYER
	_apply_grip()
	_state = State.PLAYER_TURN
	_busy_time = 0.0
	_touch_index = -1
	_aim_figure = null
	_hold_pending = false
	_spraying = false
	aim_line.clear()
	_deselect()
	ui.show_debug("")
	_needs_reload = false
	if not _has_flickable_figure():
		if reload_enabled or RunManager.relic_enables_reload():
			_needs_reload = true
		else:
			_make_all_flickable()
	if _needs_reload:
		ui.show_your_turn("Your turn: tap a figure to reload")
	else:
		ui.show_your_turn()
	if _fat_man != null and not _players.is_empty() and _fat_man.held_figures().size() >= _players.size():
		_skip_held_turn()


## Everyone has gone: the whole squad can be flicked again from where they stand.
func _make_all_flickable() -> void:
	hat_man_move()  # a new flick cycle: the Hat Man takes his one slow step
	arena.remove_team_pins(Figure.Team.PLAYER)  # the player side's flick cycle reset: its Pinhead pins go
	for figure in _players:
		if _is_alive(figure):
			figure.flickable = figure.stunned_rounds == 0
			figure.ability.on_became_flickable(figure)


func _try_reload(pos: Vector2) -> void:
	var figure := _player_figure_at(pos, false)
	if figure == null:
		return
	figure.return_to_deck()
	_needs_reload = false
	ui.show_your_turn()


## Press on a figure: it is selected and aimed in one motion. Press anywhere else: aims the
## already selected figure. The drag is measured from where this touch started.
func _begin_aim(index: int, pos: Vector2) -> void:
	var previous := _selected
	var figure := _player_figure_at(pos, true) if _bonus_figure == null else null
	if figure == null and _bonus_figure == null:
		# A figure that already went can still be selected for a "tap again" ability (Magnet's push).
		var tapped := _any_player_figure_at(pos)
		if tapped != null and _tap_ability_ready(tapped, "self"):
			figure = tapped
	_press_on_selected = figure != null and figure == previous
	if figure != null:
		_select(figure)
	elif _selected == null:
		return  # nothing selected yet: tap a figure first
	if not _selected.bummer_effect().is_empty():
		_takeover_player_flick(_selected)  # an enemy Bummer's aura: control is taken away
		return
	# A press on ANY of your figures (even one that already went) is not "empty board": it never places or fires.
	_press_was_empty = figure == null and _player_figure_at(pos, false) == null
	_state = State.AIMING
	_touch_index = index
	_aim_figure = _selected
	_touch_start = pos
	_spraying = false
	_hold_time = 0.0
	var spray := _selected.ability.get_spray_stats(_selected)
	_hold_pending = not spray.is_empty() and spray.water > 0.0 and _selected.flickable and (_bonus_figure == null or _bonus_mode == "spray")
	_update_aim(pos)


func _select(figure: Figure) -> void:
	if figure == _selected:
		return  # pressing the selected figure again keeps everything (e.g. its Pinhead pin)
	_deselect()
	_selected = figure
	_selected.selected = true
	ui.show_your_turn("Drag anywhere to flick")


func _deselect() -> void:
	if is_instance_valid(_selected):
		_selected.selected = false
	_selected = null


func _update_aim(pos: Vector2) -> void:
	if _painting:
		_paint_to(pos)
		return
	if _state != State.AIMING:
		return
	_last_touch = pos
	if not _aim_figure.flickable:
		return
	if _spraying:  # Spitter: the stream follows the finger
		_aim_figure.ability.set_spray(_aim_figure, true, pos)
		return
	if _hold_pending and (pos - _touch_start).length() >= min_pull_distance:
		_hold_pending = false  # moved: it is a flick drag
	if _bonus_figure != null and _bonus_mode != "flick":
		return  # (a spray / toss window: no flicking, so no aim line)
	var impulse := _flick_impulse(pos)
	if impulse == Vector2.ZERO:
		aim_line.clear()
		return
	# Roughly where the figure will come to rest (ignores bumping into things).
	var speed := impulse.length() / _aim_figure.mass
	var distance := maxf(speed - stop_speed, 0.0) / _aim_figure.linear_damp
	var direction := impulse.normalized()
	var origin := _aim_figure.global_position + direction * _aim_figure.radius
	var bounce := {}
	if RunManager.relic_shows_aim_bounce():
		bounce = _predict_bounce(_aim_figure, _aim_figure.global_position, direction, distance + _aim_figure.radius)
	aim_line.show_aim(origin, direction, distance, bounce, _steer_preview(_aim_figure, origin, impulse / _aim_figure.mass))


## Homing Homer: the curved path of a flick with `velocity` (empty for figures that fly straight).
func _steer_preview(figure: Figure, origin: Vector2, velocity: Vector2) -> PackedVector2Array:
	var path := PackedVector2Array()
	if not figure.ability.steers_flight(figure):
		return path
	var step := 0.05
	var damping := exp(-figure.linear_damp * step)
	var pos := origin
	var vel := velocity
	path.append(pos)
	figure.ability.steer_reset(figure)
	for i in 120:
		if vel.length() <= stop_speed:
			break
		vel = figure.ability.steer_velocity(figure, pos, vel, step) * damping
		pos += vel * step
		path.append(pos)
	figure.ability.steer_reset(figure)
	return path


func _release_aim(pos: Vector2) -> void:
	if _painting:
		_end_paint()
		return
	if _state != State.AIMING:
		return
	_hold_pending = false
	if _spraying:
		_end_spray()
		return
	var impulse := _flick_impulse(pos)
	if _bonus_figure != null and _bonus_mode != "flick":
		# A spray / toss window: no flicking. A tap on empty board tosses (Cluster); everything else just waits for Skip.
		var was_empty := _press_was_empty
		_cancel_aim()
		if impulse == Vector2.ZERO and was_empty and (_bonus_mode == "toss" or _bonus_mode == "shot"):
			_tap_empty_board(pos)
		return
	if impulse == Vector2.ZERO:
		if _bonus_figure != null:
			_skip_bonus_flick()  # a tap: no extra flick
		else:
			var tapped := _aim_figure
			_cancel_aim()
			if _press_was_empty:
				_tap_empty_board(pos)
			elif is_instance_valid(tapped) and _tap_ability_ready(tapped, "self") and (_press_on_selected or not tapped.flickable):
				_try_self_tap(tapped)
		return
	if not _aim_figure.flickable:  # (selected only for a tap ability: dragging does not flick it)
		_cancel_aim()
		return
	aim_line.clear()
	_bonus_figure = null
	var flicked_figure := _aim_figure
	_take_snapshot()
	_count_player_flick()
	flick_boost = 1.0
	_update_status()
	_aim_figure.launch(impulse)
	_aim_figure = null
	_last_player_flicker = flicked_figure
	_deselect()
	_touch_index = -1
	if SandboxSetup.active and SandboxSetup.free_flick:
		flicked_figure.flickable = true  # Free flick: no turn order, no flick cycle; flick again at once
		_state = State.PLAYER_TURN
		return
	_state = State.SETTLING
	_finish_player_turn()


## A player figure touching an enemy Bummer's aura when you go to flick it: "Bummed out!", then it flicks
## itself with an AI-chosen shot that tries to knock itself off and hit your other figures. It counts as
## that figure's flick (and as a player flick for relics and Rewind).
func _takeover_player_flick(figure: Figure) -> void:
	var serial := _turn_serial
	_state = State.SETTLING  # input is off while it happens
	_touch_index = -1
	_aim_figure = null
	aim_line.clear()
	ui.show_your_turn("Bummed out!")
	figure.show_popup("Bummed out!", Color(0.8, 0.5, 1.0))
	await get_tree().create_timer(takeover_delay).timeout
	if serial != _turn_serial:
		return
	if not _is_alive(figure):
		_start_player_turn()
		return
	await get_tree().physics_frame  # the AI shape-casts in the physics space
	if serial != _turn_serial:
		return
	if not _is_alive(figure):
		_start_player_turn()
		return
	var allies: Array[Figure] = []
	for other in _players:
		if other != figure and _is_alive(other):
			allies.append(other)
	var shot := ai.choose_takeover(figure, allies, board.get_table_rect(), max_flick_force)
	var impulse: Vector2 = shot.impulse if not shot.is_empty() else Vector2.from_angle(randf() * TAU) * figure.mass * 900.0
	_bonus_figure = null
	_take_snapshot()
	_count_player_flick()
	flick_boost = 1.0
	_update_status()
	_on_takeover(figure)
	figure.launch(impulse)
	_last_player_flicker = figure
	_deselect()
	_state = State.SETTLING
	_finish_player_turn()


## Speedo: after its flick settles, the player may flick it again (or tap to skip).
func _offer_bonus_flick(figure: Figure, mode := "flick") -> void:
	_bonus_figure = figure
	_bonus_mode = mode
	ui.skip_button.text = {"flick": "Skip bonus flick", "spray": "Done spraying", "toss": "Done tossing", "shot": "Done shooting"}[mode]
	var bloodlust := mode == "flick" and _bloodlust_ready(figure)
	if bloodlust:
		figure.bonus_flicks_used += 1
		figure.ability.on_bloodlust_bonus(figure)  # its damping stacks up
		figure.show_popup("Bloodlust!", Color(1.0, 0.25, 0.3))
	figure.flickable = true  # (launch() cleared it; the bonus flick needs it, or aiming is rejected)
	_state = State.PLAYER_TURN
	_busy_time = 0.0
	_touch_index = -1
	_aim_figure = null
	aim_line.clear()
	_select(figure)
	ui.show_your_turn(_bonus_text(figure, bloodlust))


func _bonus_text(figure: Figure, bloodlust := false) -> String:
	if _bonus_mode == "spray":
		return "%s can still spray: hold on the board (or Skip to end the turn)" % figure.data.display_name
	if _bonus_mode == "shot":
		return "%s can fire another rocket: tap the board (or Skip to end the turn)" % figure.data.display_name
	if _bonus_mode == "toss":
		return "%s can toss another clustling: tap the board (or Skip to end the turn)" % figure.data.display_name
	return "%sBonus flick! %s can flick again (drag, or Skip to end turn)" % ["Bloodlust! " if bloodlust else "", figure.data.display_name]


## A flick bonus that is still on offer when the turn ends is gone: the figure is not flickable any more and the
## charge (Jet Pack) is spent, so it cannot flick again next turn.
func _expire_bonus_offer() -> void:
	var figure = _bonus_figure
	if _bonus_mode == "flick" and _is_alive(figure) and figure.team == Figure.Team.PLAYER:
		figure.ability.on_bonus_expired(figure)
		figure.flickable = false
	_bonus_figure = null


func _skip_bonus_flick() -> void:
	if _gate_window and _bonus_figure == null:  # Out the Gate: no second flick, the enemy is next
		_gate_window = false
		aim_line.clear()
		_aim_figure = null
		_touch_index = -1
		_deselect()
		_state = State.SETTLING
		_to_enemy_turn()
		return
	var figure := _bonus_figure
	_bonus_figure = null
	aim_line.clear()
	_aim_figure = null
	_touch_index = -1
	_deselect()
	_flick_kills = 0  # (a skipped Bloodlust bonus is not offered again)
	if is_instance_valid(figure):
		if _bonus_mode == "flick":
			if _is_alive(figure):
				figure.ability.on_bonus_expired(figure)  # (Jet Pack spends its charge)
			figure.turn_flicks = figure.ability.get_flicks_per_turn(figure)
			figure.flickable = false  # the offer made it flickable: an unused bonus must not carry into the next turn
		else:
			figure.flickable = false  # (a spray / toss window: its action is done)
	_bonus_mode = "flick"
	_state = State.SETTLING
	_finish_player_turn()


## True if this figure still has a flick left this turn.
## A bonus flick: a Speedo-style extra flick, or a Bloodluster whose flick just knocked an opposing figure off.
func _bonus_available(figure) -> bool:
	return _has_flick_left(figure) or _bloodlust_ready(figure)


func _bloodlust_ready(figure) -> bool:
	if not _is_alive(figure) or not figure.data.can_flick or figure != _flicker:
		return false
	var cap: int = figure.ability.get_bloodlust_cap(figure)
	return cap > 0 and _flick_kills > 0 and figure.bonus_flicks_used < cap


func _has_flick_left(figure) -> bool:
	return _is_alive(figure) and figure.data.can_flick \
			and figure.turn_flicks < figure.ability.get_flicks_per_turn(figure)


## Gives up this drag. The figure stays selected, so you can drag again.
## Blastoid fires at the tapped spot instead of moving. Like a flick, that is its action for the cycle.
func _fire_shot(figure: Figure, pos: Vector2) -> void:
	_take_snapshot()
	_count_player_flick()
	flick_boost = 1.0
	_update_status()
	figure.shoot_at(pos)
	_on_any_flick(figure, Vector2.ZERO)
	_last_player_flicker = figure
	_bonus_figure = null
	_bonus_mode = "flick"
	_deselect()
	_state = State.SETTLING
	_finish_player_turn()


func _any_player_figure_at(pos: Vector2) -> Figure:
	var best: Figure = null
	var best_distance := INF
	for figure in _flick_pool():
		var distance := figure.global_position.distance_to(pos)
		if _is_alive(figure) and distance <= figure.radius + grab_padding and distance < best_distance:
			best = figure
			best_distance = distance
	return best


func _tap_ability_ready(figure: Figure, kind: String) -> bool:
	var tap := figure.ability.get_tap_ability(figure)
	return not tap.is_empty() and tap.kind == kind and tap.ready


## Magnet's push, ...: tapping the selected figure again uses its ability.
func _try_self_tap(figure: Figure) -> void:
	var tap := figure.ability.get_tap_ability(figure)
	if figure.ability.use_tap_ability(figure, figure.global_position):
		_after_tap_ability(figure, tap)


## After a tap ability ran: if it uses the action the turn goes on like after a flick, otherwise nothing is used up.
func _after_tap_ability(figure: Figure, tap: Dictionary) -> void:
	if tap.get("uses_action", false):
		_take_snapshot()
		figure.flickable = false
		figure.turn_flicks = figure.ability.get_flicks_per_turn(figure)
		_on_any_flick(figure, Vector2.ZERO)
		_last_player_flicker = figure
		_bonus_figure = null
		_cancel_aim()
		_deselect()
		_state = State.SETTLING
		_finish_player_turn()
	else:
		_cancel_aim()
		ui.show_your_turn(tap.get("hint", "Done. Drag anywhere to flick"))


## Spitter: the touch was held still: start spraying toward the finger (instead of flicking).
func _start_spray() -> void:
	_hold_pending = false
	if not is_instance_valid(_aim_figure):
		return
	_spraying = true
	aim_line.clear()
	_aim_figure.ability.set_spray(_aim_figure, true, _last_touch)
	ui.show_your_turn("Spraying: release to stop")


## Spitter: the finger lifted. Spraying does NOT use up its action: it can spray again, flick, or you can pick another figure.
func _end_spray() -> void:
	var figure := _aim_figure
	_spraying = false
	if is_instance_valid(figure):
		figure.ability.set_spray(figure, false)
	_cancel_aim()
	if _bonus_figure != null and _bonus_mode == "spray":
		ui.show_your_turn(_bonus_text(_bonus_figure))
	else:
		ui.show_your_turn("Drag to flick, or hold to spray again")


## Enemy Spitter: sprays toward `point` for a while (before its flick, which it still takes).
func _enemy_spray(enemy: Figure, point: Vector2, seconds: float) -> void:
	enemy.show_popup("Spray!", Color(0.5, 0.75, 1.0))
	enemy.ability.set_spray(enemy, true, point)
	await get_tree().create_timer(seconds).timeout
	if is_instance_valid(enemy):
		enemy.ability.set_spray(enemy, false)


## Alchemist: placing its zone is its whole action this cycle (like a flick, without launching it).
func _use_up_turn_placing(figure: Figure) -> void:
	_take_snapshot()
	figure.flickable = false
	figure.turn_flicks = figure.ability.get_flicks_per_turn(figure)
	figure.show_popup("Zone placed!", Color(0.8, 0.6, 1.0))
	_last_player_flicker = figure
	_bonus_figure = null
	_cancel_aim()
	_deselect()
	_state = State.SETTLING
	_finish_player_turn()


## A tap on empty board with a figure selected: Pinhead places (or takes back) its temporary pin.
func _tap_empty_board(pos: Vector2) -> void:
	if not _is_alive(_selected) or not _selected.flickable:
		return
	var turret := _selected.ability.get_turret_stats(_selected)
	var pin_options := _selected.ability.get_pin_options(_selected)
	var places := not turret.is_empty() or not _selected.ability.get_zone_stats(_selected).is_empty() \
			or _selected.ability.get_pin_radius(_selected) > 0.0
	if places and _selected.placed_this_turn:  # one placement per turn, and it can't be moved again
		ui.show_your_turn("Already placed this turn. Drag anywhere to flick")
		return
	if not turret.is_empty():  # Engineer
		match arena.toggle_turret(_selected, pos, turret, board.board_rect):
			"placed":
				_selected.placed_count += 1
				if _selected.placed_count >= int(turret.get("max_turrets", 1)):
					_selected.placed_this_turn = true
				ui.show_your_turn("Turret placed. Drag anywhere to flick")
			"removed":
				ui.show_your_turn("Turret removed. Drag anywhere to flick")
			_:
				ui.show_your_turn("Can't place a turret there")
		return
	var tap := _selected.ability.get_tap_ability(_selected)
	if not tap.is_empty() and tap.kind == "point":  # Ghost's teleport...
		if not tap.ready:
			ui.show_your_turn("Not ready")
		elif _selected.ability.use_tap_ability(_selected, pos):
			_after_tap_ability(_selected, tap)
		else:
			ui.show_your_turn("Can't go there: pick a free spot on the table")
		return
	var toss := _selected.ability.get_toss_stats(_selected)
	if not toss.is_empty():  # Cluster: tap = toss a clustling toward that spot (instead of flicking)
		if toss.can and toss.get("keeps_action", false):
			_selected.ability.fire_shot_at(_selected, pos)  # Toss and Flick: tossing does not use up the flick
			if _bonus_figure != null and _bonus_mode == "toss":
				ui.show_your_turn("Tossed. Toss another, or Skip to end the turn")
			else:
				ui.show_your_turn("Tossed. Drag anywhere to flick (or toss more)")
		elif toss.can:
			_fire_shot(_selected, pos)
		else:
			ui.show_your_turn("Can't toss its last clustling")
		return
	if not _selected.ability.get_shot_stats(_selected).is_empty():  # Blastoid: tap = fire at that spot
		_fire_shot(_selected, pos)
		return
	var zone := _selected.ability.get_zone_stats(_selected)
	if not zone.is_empty():  # Alchemist: placing a zone is its action (it cannot also flick); one per turn
		if arena.place_zone(_selected, pos, zone, board.board_rect):
			_selected.placed_this_turn = true
			if zone.get("keeps_action", false):  # Quick Mix: place a zone and still flick
				ui.show_your_turn("Zone placed. Drag anywhere to flick")
			else:
				_use_up_turn_placing(_selected)
		else:
			ui.show_your_turn("Can't place a zone there")
		return
	var radius := _selected.ability.get_pin_radius(_selected)  # Pinhead: placing the pin does NOT use its flick
	if radius <= 0.0:
		return
	match arena.toggle_temp_pin(_selected, pos, radius, board.board_rect, pin_options):
		"placed":
			_selected.placed_count += 1
			if _selected.placed_count >= int(pin_options.get("per_turn", 1)):
				_selected.placed_this_turn = true
			ui.show_your_turn("Pin placed. Drag anywhere to flick")
		"removed":
			ui.show_your_turn("Pin removed. Drag anywhere to flick")
		_:
			ui.show_your_turn("Can't place a pin there")


func _cancel_aim() -> void:
	if _painting:
		_end_paint()
		return
	_hold_pending = false
	if _spraying and is_instance_valid(_aim_figure):
		_aim_figure.ability.set_spray(_aim_figure, false)
		_spraying = false
	aim_line.clear()
	_aim_figure = null
	_touch_index = -1
	if _state == State.AIMING:
		_state = State.PLAYER_TURN


## The flick is opposite the drag, in any direction: drag down = flick up, drag up = flick down.
## Zero means "no flick".
func _flick_impulse(pos: Vector2) -> Vector2:
	var drag := pos - _touch_start
	var max_pull := get_viewport_rect().size.x * max_pull_fraction
	var pull := minf(drag.length(), max_pull)
	if pull < min_pull_distance:
		return Vector2.ZERO
	var full_force := max_flick_force * _aim_figure.data.flick_power_multiplier * flick_boost \
			* _aim_figure.ability.get_flick_power_multiplier(_aim_figure) * _aim_figure.aura_flick_multiplier() \
			* RunManager.relic_flick_multiplier(self, _aim_figure)
	return -drag.normalized() * (pull / max_pull) * full_force


## The figures the user may flick right now: the player's, the enemy's in a Sandbox "AI off" enemy turn, or both
## in Sandbox "Free flick".
func _flick_pool() -> Array[Figure]:
	if SandboxSetup.active and SandboxSetup.free_flick:
		return _all_figures()
	if _manual_enemy:
		return _enemies
	if _fat_man != null:  # figures in Fat Man's hands cannot be picked
		var free: Array[Figure] = []
		for figure in _players:
			if not figure.held:
				free.append(figure)
		return free
	return _players


func _player_figure_at(pos: Vector2, flickable: bool) -> Figure:
	var best: Figure = null
	var best_distance := INF
	for figure in _flick_pool():
		var distance := figure.global_position.distance_to(pos)
		if figure.flickable == flickable and distance <= figure.radius + grab_padding and distance < best_distance:
			best = figure
			best_distance = distance
	return best


func _has_flickable_figure() -> bool:
	for figure in _flick_pool():
		if figure.flickable:
			return true
	return false


# --- Turn loop ---------------------------------------------------------------

func _finish_player_turn() -> void:
	var serial := _turn_serial
	await _wait_until_settled()
	if serial != _turn_serial:
		return
	if _check_game_over():
		return
	if _bonus_available(_last_player_flicker) and _last_player_flicker.team == Figure.Team.PLAYER:
		_offer_bonus_flick(_last_player_flicker)
		return
	for nudged in _nudge_kills.keys():  # a Rally-nudged Bloodluster that knocked something off gets its bonus flick too
		var kills: int = _nudge_kills[nudged]
		_nudge_kills.erase(nudged)
		if _is_alive(nudged) and nudged.team == Figure.Team.PLAYER:
			_flicker = nudged
			_flick_kills = kills
			if _bloodlust_ready(nudged):
				_offer_bonus_flick(nudged)
				return
	# After its action settles a Spitter may still spray, and a Cluster that tossed may toss again (never flick).
	var last = _last_player_flicker
	if _is_alive(last) and last.team == Figure.Team.PLAYER:
		var post: String = last.ability.wants_post_action(last)
		if post != "":
			_offer_bonus_flick(last, post)
			return
	while not _bonus_queue.is_empty():  # figures granted a flick right now (Energizer's Instant Recharge...)
		var queued = _bonus_queue.pop_front()
		if _is_alive(queued) and queued.team == Figure.Team.PLAYER:
			queued.turn_flicks = 0
			queued.flickable = true
			_offer_bonus_flick(queued)
			return
	if _manual_enemy:  # Sandbox AI off: the user's enemy flick is done, back to the player
		_manual_enemy = false
		_start_player_turn()
		return
	if extra_turns > 0:
		extra_turns -= 1
		_update_status()
		_start_player_turn(false)
		return
	if _gate_pending:  # Out the Gate: the first turn's SECOND flick (normal cycle rules, can be skipped)
		_gate_pending = false
		_gate_window = true
		ui.skip_button.text = "Skip second flick"
		_start_player_turn(false)
		ui.show_your_turn("Out the Gate! Flick a second figure (or Skip)")
		return
	_to_enemy_turn()


func _to_enemy_turn() -> void:
	_expire_bonus_offer()
	player_turns_done += 1
	if SandboxSetup.active and SandboxSetup.ai_off:
		_begin_manual_enemy_turn()
		return
	await _run_enemy_turn()


## Sandbox "AI off": the enemy side's turn is the user's: flick ONE enemy figure, then it is the player's turn.
func _begin_manual_enemy_turn() -> void:
	side_turn_serial += 1
	if _fat_man != null and _fat_man.slugger_pending:
		_spawn_slugger()  # (the sandbox's manual enemy turn: Lil' Slugger bursts out first)
	_end_turn_for_all()
	_clear_temp_buffs(Figure.Team.ENEMY)
	_manual_enemy = true
	turret_side = Figure.Team.ENEMY
	_apply_grip()
	for enemy in _enemies:
		if _is_alive(enemy):
			enemy.turn_flicks = 0
			enemy.flickable = true
	_state = State.PLAYER_TURN
	_busy_time = 0.0
	_touch_index = -1
	_aim_figure = null
	_deselect()
	ui.show_enemy_turn("AI off: flick an enemy figure")


## A figure can be knocked off and freed while we wait, so always check before using one.
func _is_alive(figure) -> bool:  # untyped on purpose: a freed Figure can't be passed as a Figure
	return is_instance_valid(figure) and not figure.knocked_off


## A turn ended (the player's or the enemy's): per-turn counters (Aggro-bom) reset.
func _clear_temp_buffs(team: int) -> void:
	for figure in _all_figures():
		if _is_alive(figure) and figure.temp_taken_team == team:
			figure.temp_dealt = 0.0
			figure.temp_taken = 1.0
			figure.temp_taken_team = -1


## Assassin: at the start of `team`'s turn its stabbed figures lose mass and size; below the minimum they bleed out.
func _tick_stabs(team: int) -> void:
	for figure in _all_figures():
		if _is_alive(figure) and figure.team == team and figure.is_stabbed() and figure.tick_stab():
			figure.show_popup("Bled out!", Color(0.95, 0.25, 0.25))
			force_knock_off(figure, figure.stab_source)


func _end_turn_for_all() -> void:
	for figure in _all_figures():
		if _is_alive(figure):
			figure.ability.on_turn_ended(figure)
			figure.placed_this_turn = false  # pins, zones and turrets can be placed again next turn
			figure.placed_count = 0


func _run_enemy_turn() -> void:
	side_turn_serial += 1
	_end_turn_for_all()  # (the player's turn is over)
	arena.remove_edge_walls()  # an enemy Safety Net only lasts through the player's turn
	_clear_temp_buffs(Figure.Team.ENEMY)
	_tick_stabs(Figure.Team.ENEMY)
	var serial := _turn_serial
	_state = State.ENEMY_TURN
	turret_side = Figure.Team.ENEMY
	_apply_grip()
	ui.show_enemy_turn()
	ai.clear_debug()
	for enemy in _enemies:
		if _is_alive(enemy):
			enemy.turn_flicks = 0
			enemy.bonus_flicks_used = 0
	await get_tree().physics_frame  # turret spots are checked in the physics space
	if serial != _turn_serial:
		return
	_place_enemy_turrets()
	_place_enemy_zones()
	_enemy_tap_abilities()
	var wait := RunManager.relic_enemy_turn_start(self, _enemy_turns_taken)  # Safety Net: the wall for the second turn
	if _enemy_turns_taken == 0:
		wait = maxf(wait, RunManager.relic_first_enemy_turn(self))  # Starter Walls: walls pop up before the first shot
	if wait > 0.0:
		await get_tree().create_timer(wait).timeout
		if serial != _turn_serial:
			return
	_enemy_turns_taken += 1
	_minion_flicked.clear()
	if _fat_man != null and _fat_man.slugger_pending:  # phase 2: this turn is Lil' Slugger's entrance
		_spawn_slugger()
		ui.show_enemy_turn("Lil' Slugger bursts out!")
		await _wait_until_settled()
		if serial != _turn_serial:
			return
		if not _check_game_over():
			_start_player_turn()
		return
	if _wizard != null:  # the Evil Wizard's own turn order (see _wizard_turn); it replaces the flick loop
		if await _wizard_turn(serial):
			return
		_start_player_turn()
		return
	if _is_alive(_downula) and await _downula_turn(serial):  # Count Downula's own flicks come first (the minions flick after)
		return
	# The enemy side takes _enemy_flicks flicks. Each one is the best shot of ANY enemy figure.
	# The total is read every round: in the per-unit boss fights it changes as pieces appear or fall off.
	var flicks_taken := 0
	while flicks_taken < _enemy_flicks_now():
		if not is_inside_tree():
			return  # (the sandbox reloaded the scene under us)
		flicks_taken += 1
		var total := _enemy_flicks_now()
		if total > 1:
			var left_text := " - %d left" % (total - flicks_taken) if _creator_box != null else ""
			ui.show_enemy_turn("Enemy flicks: %d/%d%s" % [flicks_taken, total, left_text])
		_refresh_enemy_cycle()
		if _fat_man != null and _fat_man.phase == 1:
			if await _fat_man_turn(serial):  # Fat Man's whole action: grab or throw
				return
			continue
		if _creator_box != null and flicks_taken == 1 and _is_alive(_creator_box.creator):
			if await _creator_turn(serial):  # the Mad Creator's summon flick is the first flick of the turn
				return
			continue
		await get_tree().physics_frame  # the AI shape-casts in the physics space
		if serial != _turn_serial:
			return
		var choice: Dictionary = _tutorial.enemy_choice() if _tutorial != null else ai.choose_flick(_flick_candidates(), _targets(), board.get_table_rect(), max_flick_force)
		await get_tree().create_timer(enemy_think_time).timeout
		if serial != _turn_serial:
			return
		if choice.is_empty() or not _is_alive(choice.enemy):
			break  # nothing good and nothing safe: the enemy side passes
		_last_flicker = choice.enemy
		_enemy_cycle[choice.enemy.get_instance_id()] = true
		_minion_flicked[choice.enemy.get_instance_id()] = true
		choice = await _takeover_choice(choice, serial)  # a Bummer's aura replaces the shot
		if serial != _turn_serial or not _is_alive(choice.enemy):
			return
		if choice.has("pin_only"):
			# An enemy Pinhead's whole action is placing a pin (for an ally's bank shot): no flick this time.
			arena.place_temp_pin(choice.enemy, choice.pin, choice.pin_radius, board.board_rect, choice.enemy.ability.get_pin_options(choice.enemy))
			choice.enemy.placed_this_turn = true
			choice.enemy.show_popup("Pin!", Color(0.75, 0.85, 0.95))
			choice.enemy.turn_flicks = choice.enemy.ability.get_flicks_per_turn(choice.enemy)
			await _wait_until_settled()
			if serial != _turn_serial:
				return
			continue
		if choice.has("spray_point") and (choice.has("impulse") or choice.has("shot_point")):
			# an enemy Spitter sprays first and then still flicks
			await _enemy_spray(choice.enemy, choice.spray_point, choice.spray_seconds)
			if serial != _turn_serial or not _is_alive(choice.enemy):
				return
		if choice.has("pass"):  # a taken-over boss with no safe shot: the flick is wasted
			choice.enemy.turn_flicks = choice.enemy.ability.get_flicks_per_turn(choice.enemy)
		elif choice.has("spray_point") and not choice.has("impulse") and not choice.has("shot_point"):
			# an enemy Spitter with nothing to flick: spray only (that counts as its turn)
			await _enemy_spray(choice.enemy, choice.spray_point, choice.spray_seconds)
			if serial != _turn_serial:
				return
			choice.enemy.turn_flicks = choice.enemy.ability.get_flicks_per_turn(choice.enemy)
			_on_any_flick(choice.enemy, Vector2.ZERO)
		elif choice.has("shot_point"):  # an enemy Blastoid fires (or a Cluster tosses) instead of moving
			choice.enemy.shoot_at(choice.shot_point)
			_on_any_flick(choice.enemy, Vector2.ZERO)
		else:
			choice.enemy.launch(choice.impulse)
		enemy_flicks_made += 1
		await _wait_until_settled()
		if serial != _turn_serial:
			return
		if _check_game_over():
			return
		# Speedo-style extra flicks: only taken when the shot scores well.
		var shooter = choice.enemy  # untyped on purpose: it may have split or fallen off and been freed
		while _bonus_available(shooter):
			await get_tree().physics_frame
			if serial != _turn_serial:
				return
			if not _is_alive(shooter):
				break
			var bloodlust := _bloodlust_ready(shooter)
			if bloodlust:
				shooter.ability.on_bloodlust_bonus(shooter)  # stack first: the AI then plans with the longer slide
			var extra: Dictionary
			if not bloodlust and shooter.ability.get_flicks_per_turn(shooter) > 1:  # Speedo: always takes the extra flicks
				extra = ai.choose_aggressive_flick(shooter, _targets(), board.get_table_rect(), max_flick_force)
			else:
				extra = ai.choose_flick([shooter], _targets(), board.get_table_rect(), max_flick_force, ai.bonus_flick_min_score)
			await get_tree().create_timer(enemy_think_time).timeout
			if serial != _turn_serial:
				return
			if extra.is_empty() or extra.has("pin_only") or extra.has("shot_point") or extra.has("spray_point") or not _is_alive(shooter):
				break
			if bloodlust:
				shooter.bonus_flicks_used += 1
				shooter.show_popup("Bloodlust!", Color(1.0, 0.25, 0.3))
			extra = await _takeover_choice(extra, serial)
			if serial != _turn_serial:
				return
			if not _is_alive(shooter) or extra.has("pass"):
				break
			shooter.launch(extra.impulse)
			await _wait_until_settled()
			if serial != _turn_serial:
				return
			if _check_game_over():
				return
	# Creepers (like The Wall's pieces) all slide toward your deck TOGETHER at the end of every
	# enemy turn, each by the same distance from wherever it is now.
	var creepers: Array[Figure] = []
	for enemy in _enemies:
		if _is_alive(enemy) and enemy.data.creep_distance > 0.0 and not enemy.is_frozen():
			creepers.append(enemy)
	if not creepers.is_empty():
		await get_tree().create_timer(enemy_think_time).timeout
		if serial != _turn_serial:
			return
		for enemy in creepers:
			if _is_alive(enemy):
				_creep(enemy)
		await _wait_until_settled()
		if serial != _turn_serial:
			return
		if _check_game_over():
			return
	_start_player_turn()


## Fat Man's action for this turn: a hand grabs a figure or throws the one it holds, then the board settles.
## Returns true if the turn (or the fight) is over and the caller should stop.
func _fat_man_turn(serial: int) -> bool:
	await get_tree().create_timer(enemy_think_time).timeout
	if serial != _turn_serial:
		return true
	var message: String = await _fat_man.take_turn(aggro_filter(_players), board.get_table_rect(), ai)
	if serial != _turn_serial:
		return true
	ui.show_enemy_turn(message)
	await _wait_until_settled()
	if serial != _turn_serial:
		return true
	_fat_man.finish_throw()
	return _check_game_over()


## Fat Man's stomach burst: phase 2 begins at once (the hands go limp and a held figure is dropped safely, the banner shows), and
## Lil' Slugger bursts out of the stomach toward the player's side when the player's move is over (`_spawn_slugger`, at the start of
## the enemy turn: spawning it mid-flick let the very flick that burst the stomach knock it off). The burst turn is its entrance, so
## it does not flick that turn. The burst stomach and the limp hands stay as solid scenery. Without a phase 2 figure the burst ends
## the fight.
func _start_phase_two(by_hands := false) -> void:
	if _fat_man == null or _fat_man.phase == 2:
		return
	_fat_man.start_phase_two(by_hands)
	if RunManager.boss == null or RunManager.boss.phase_two_figure == null:
		_fat_man.slugger_pending = false
		_check_game_over()
		return
	_fat_man.slugger_pending = true
	var lines: Array[String] = ["Phase 2!", "Knock Lil' Slugger off the table"]
	if by_hands:
		lines.insert(0, "Fat Man loses his grip and falls back!")
	ui.show_banner(lines, Color(1.0, 0.6, 0.3))


## Spawns Fat Man's two hands as very heavy enemy figures (they stay where they land; knock both off and he falls).
func _spawn_fat_hands() -> void:
	var data: FigureData = RunManager.boss.fat_hand
	if data == null:
		data = load("res://resources/figures/fat_hand.tres")
	for spot in _fat_man.hand_spots:
		var body := _spawn_figure(Figure.Team.ENEMY, data, spot, null, null, RunManager.NO_UPGRADE, {})
		_enemies.append(body)
		_fat_man.bind_hand(body)


func _on_fat_hand_lost(remaining: int) -> void:
	if remaining > 0:
		var lines: Array[String] = ["A hand is knocked off!", "One more and he falls"]
		ui.show_banner(lines, Color(1.0, 0.7, 0.4))


## Lil' Slugger bursts out below the stomach, toward the player's side, and becomes the only enemy.
func _spawn_slugger() -> void:
	_fat_man.slugger_pending = false
	var data: FigureData = RunManager.boss.phase_two_figure
	var stomach := _fat_man.stomach
	var want := stomach.global_position + Vector2(0.0, stomach.radius + data.radius + 12.0)
	var spot := _free_spot_nearest(want, data.radius)
	var slugger := _spawn_figure(Figure.Team.ENEMY, data, spot if spot != Vector2.INF else want, null, null, RunManager.NO_UPGRADE, RunManager.enemy_scale())
	slugger.linear_velocity = Vector2(0.0, 520.0)  # (not an impulse: its mass was just changed by setup_body and the body still has the old one)
	slugger.show_popup("Phase 2!", Color(1.0, 0.6, 0.3))
	game_feel.burst_at(slugger.global_position, Color(0.95, 0.55, 0.35), 24, 600.0, 12.0)
	_enemies.append(slugger)
	_fat_man.slugger = slugger
	_enemy_flicks = maxi(RunManager.phase_two_deaths_needed, 1)


## Every living player figure is in Fat Man's hands: there is nothing to flick, so the turn passes after a moment.
func _skip_held_turn() -> void:
	var serial := _turn_serial
	ui.show_your_turn("Your figure is held! Fat Man's turn...")
	await get_tree().create_timer(1.0).timeout
	if serial != _turn_serial or _state != State.PLAYER_TURN or _fat_man == null:
		return
	if _fat_man.held_figures().size() >= _players.size():
		_to_enemy_turn()


## The Mad Creator's flick: it flicks itself around inside its box (random direction and distance), and the floor
## space it comes to rest on summons that figure in front of the box (if fewer than the cap are on the table).
## Returns true if the turn (or the fight) is over and the caller should stop.
func _creator_turn(serial: int) -> bool:
	var creator: Figure = _creator_box.creator
	await get_tree().create_timer(enemy_think_time).timeout
	if serial != _turn_serial:
		return true
	if not _is_alive(creator):
		return _check_game_over()
	_last_flicker = creator
	var plan := _creator_box.plan_move(_all_figures())  # (box shut: a random wander; box open: back onto a floor space)
	var speed: float = plan.distance * creator.linear_damp + creator.stop_speed
	creator.launch(plan.direction * speed * creator.mass)
	await _wait_until_settled()
	if serial != _turn_serial:
		return true
	if _check_game_over():
		return true
	if not _is_alive(creator) or not _creator_box.creator_on_floor():
		return false  # it is not on a floor space (knocked out of the box): no summon this turn
	var summoned: FigureData = _creator_box.summon_for(creator.global_position)
	if summoned == null:
		return false
	var count := 0
	for enemy in _enemies:
		if _is_alive(enemy) and enemy != creator:
			count += 1
	if count >= RunManager.boss.max_summons:
		creator.show_popup("Too many!", Color(0.8, 0.8, 0.9))
		return false
	var spot := _creator_box.free_spot_in_front(board.board_rect, summoned.radius, _all_figures())
	if spot == Vector2.INF:
		return false
	creator.show_popup("Summon: %s!" % summoned.display_name, Color(0.85, 0.6, 1.0))
	_enemies.append(_spawn_figure(Figure.Team.ENEMY, summoned, spot, null, null, RunManager.NO_UPGRADE, RunManager.enemy_scale(0)))
	await get_tree().create_timer(enemy_think_time).timeout
	return serial != _turn_serial


## The Evil Wizard's whole turn (he replaces the normal flick loop). He stays put: (0) only if he is within `edge_margin` of a
## table edge he flicks himself `edge_move_distance` away from it; then (1) DEMOTE a player figure into a random plain
## Common figure for this combat, (2) SUMMON a Grunt, Speedo or Powerhouse next to him (the nearest free spot anywhere if
## none is free there; skipped only at `max_summons` living summons, he still curses) and (3) EVERY living summon, the new
## one included, gets one flick. Each step waits for the board to settle and is written to `wizard_log` / the console
## ("[wizard] ..."). Returns true if the turn (or the fight) is over and the caller should stop.
func _wizard_turn(serial: int) -> bool:
	_find_wizard()  # (he may be a new figure: Rewind respawns everyone)
	var wizard := _wizard
	if not _is_alive(wizard):
		_wizard_note("turn skipped: the Wizard is not on the table")
		return _check_game_over()
	var ability: WizardAbility = wizard.core_ability()  # (gear wraps `ability` in a CombinedAbility)
	_wizard_note("turn %d starts: %d summons, %d player figures" % [_enemy_turns_taken, _wizard_summons().size(), _players.size()])
	await get_tree().physics_frame  # the AI and the spot search use the physics space
	if serial != _turn_serial:
		_wizard_note("turn cut short: the turn was handed back before it started")
		return true
	# 0. step away from a nearby edge (his only flick)
	var away := _wizard_edge_escape(wizard, ability)
	if away != Vector2.ZERO:
		ui.show_enemy_turn("Evil Wizard: stepping away from the edge")
		var speed := ability.edge_move_distance * wizard.linear_damp + wizard.stop_speed
		wizard.launch(away * speed * wizard.mass)
		enemy_flicks_made += 1
		_wizard_note("edge step toward %s" % str(away.snapped(Vector2(0.01, 0.01))))
		await _wait_until_settled()
		if serial != _turn_serial:
			_wizard_note("turn cut short after the edge step")
			return true
		if _check_game_over() or not _is_alive(wizard):
			return true
	# 1. CURSE (a coin flip between DOWNGRADE and TRANSFIGURE)
	_busy_time = 0.0  # (the watchdog counts a long wizard turn from each step)
	var curse := _wizard_plan_curse(ability)
	var curse_name: String = curse.get("curse", "CURSE")
	ui.show_enemy_turn("Evil Wizard 1/3: %s!" % curse_name)
	wizard.show_popup("%s!" % curse_name, Color(1.0, 0.35, 0.5))
	await get_tree().create_timer(enemy_think_time).timeout
	if serial != _turn_serial:
		_wizard_note("turn cut short before the curse")
		return true
	_wizard_cast_curse(wizard, ability, curse)
	await get_tree().create_timer(enemy_think_time * 1.5).timeout
	if serial != _turn_serial:
		_wizard_note("turn cut short after the curse")
		return true
	# 2. SUMMON
	_busy_time = 0.0
	ui.show_enemy_turn("Evil Wizard 2/3: SUMMON")
	var alive_summons := _wizard_summons().size()
	if alive_summons >= ability.max_summons:
		wizard.show_popup("Too many!", Color(0.8, 0.8, 0.9))
		_wizard_note("summon skipped: %d living summons (cap %d)" % [alive_summons, ability.max_summons])
	elif ability.summon_pool.is_empty():
		_wizard_note("summon skipped: the summon pool is empty")
	else:
		wizard.show_popup("SUMMON!", ability.summon_color)
		SpellRing.spawn(arena, wizard.global_position, 220.0, ability.summon_color)
		await get_tree().create_timer(enemy_think_time).timeout
		if serial != _turn_serial:
			_wizard_note("turn cut short before the summon")
			return true
		if not _is_alive(wizard):
			return _check_game_over()
		var data: FigureData = ability.summon_pool.pick_random()
		var spot := _free_spot_near(wizard, data.radius, ability.summon_gap)
		var how := "next to him"
		if spot == Vector2.INF:
			spot = _free_spot_nearest(wizard.global_position, data.radius)
			how = "at the nearest free spot (none next to him)"
		if spot != Vector2.INF:
			var summoned := _spawn_figure(Figure.Team.ENEMY, data, spot, null, null, RunManager.NO_UPGRADE, RunManager.enemy_scale(0))
			_enemies.append(summoned)
			_enemy_cycle[summoned.get_instance_id()] = true
			summoned.show_popup("%s!" % data.display_name, ability.summon_color)
			SpellRing.spawn(arena, spot, 110.0, ability.summon_color)
			_wizard_note("summoned %s %s at %s" % [data.display_name, how, str(spot.snapped(Vector2(1, 1)))])
		else:
			wizard.show_popup("No room!", Color(0.8, 0.8, 0.9))
			_wizard_note("summon FAILED: no free spot anywhere on the table")
	await get_tree().create_timer(enemy_think_time * 1.5).timeout
	if serial != _turn_serial:
		_wizard_note("turn cut short after the summon")
		return true
	# 3. every living summon flicks once (the one just summoned too)
	var flickers := _wizard_summons()
	var index := 0
	for summon in flickers:
		index += 1
		_busy_time = 0.0
		if not _is_alive(summon) or summon.is_frozen():
			_wizard_note("summon %d/%d skipped: %s" % [index, flickers.size(), "gone" if not _is_alive(summon) else "frozen"])
			continue
		ui.show_enemy_turn("Evil Wizard 3/3: summon flick %d/%d" % [index, flickers.size()])
		await get_tree().physics_frame
		if serial != _turn_serial:
			_wizard_note("turn cut short before summon flick %d" % index)
			return true
		var choice := ai.choose_flick([summon], _targets(), board.get_table_rect(), max_flick_force)
		await get_tree().create_timer(enemy_think_time).timeout
		if serial != _turn_serial:
			_wizard_note("turn cut short before summon flick %d" % index)
			return true
		if not _is_alive(summon):
			_wizard_note("summon %d/%d fell before its flick" % [index, flickers.size()])
			continue
		var reason := "AI shot"
		if choice.is_empty() or not choice.has("impulse"):  # the AI found nothing: a gentle flick toward the nearest player figure
			choice = {"enemy": summon, "impulse": _wizard_fallback_impulse(summon)}
			reason = "fallback flick (the AI found no shot)"
		choice = await _takeover_choice(choice, serial)  # a Bummer's aura replaces the shot
		if serial != _turn_serial:
			_wizard_note("turn cut short during summon flick %d" % index)
			return true
		if not _is_alive(summon):
			continue
		_last_flicker = summon
		_enemy_cycle[summon.get_instance_id()] = true
		if choice.has("impulse"):
			summon.launch(choice.impulse)
		else:
			reason += " (taken over: no flick)"
		enemy_flicks_made += 1
		_wizard_note("summon %d/%d (%s) flicked: %s" % [index, flickers.size(), summon.data.display_name, reason])
		await _wait_until_settled()
		if serial != _turn_serial:
			_wizard_note("turn cut short while the board settled after flick %d" % index)
			return true
		if _check_game_over():
			return true
	_wizard_note("turn done")
	return _check_game_over()


## Every wizard step is remembered here (and printed) so a turn that did less than it should can be explained.
var wizard_log: Array[String] = []


func _wizard_note(text: String) -> void:
	wizard_log.append(text)
	print("[wizard] ", text)


## Ties two Nunchucks that are not joined yet with a rope (at the start of the fight, after Rewind, and when the sandbox places them).
func _link_nunchucks() -> void:
	if is_instance_valid(_nunchuck_rope) and _nunchuck_rope.is_intact():
		return
	var pair: Array[Figure] = []
	for enemy in _enemies:
		if _is_alive(enemy) and enemy.core_ability() is NunchuckAbility and enemy.core_ability().rope == null:
			pair.append(enemy)
	if pair.size() < 2:
		return
	_nunchuck_rope = NunchuckRope.new()
	arena.add_child(_nunchuck_rope)
	_nunchuck_rope.build(pair[0], pair[1], pair[0].core_ability())


## Finds Count Downula (by his CORE ability: gear wraps `ability`).
func _find_downula() -> void:
	if _is_alive(_downula):
		return
	for enemy in _enemies:
		if _is_alive(enemy) and enemy.core_ability() is DownulaAbility:
			_downula = enemy
			return


## Count Downula's own flicks at the start of an enemy turn: `burst_flicks` in a row the first turn his countdown is at 0,
## then `flicks_after` per turn (none while it counts down, or once he is released: then he is a normal candidate).
## Returns true if the turn (or the fight) is over and the caller should stop.
func _downula_turn(serial: int) -> bool:
	var ability := _downula.core_ability() as DownulaAbility
	var total := ability.flicks_this_turn()
	for i in total:
		if not _is_alive(_downula) or ability.released:
			break
		ui.show_enemy_turn("Count Downula: flick %d/%d" % [i + 1, total])
		ability.begin_flick(_downula)
		await get_tree().physics_frame  # the AI shape-casts in the physics space
		if serial != _turn_serial:
			return true
		var choice := ai.choose_flick([_downula], _targets(), board.get_table_rect(), max_flick_force)
		await get_tree().create_timer(enemy_think_time).timeout
		if serial != _turn_serial:
			return true
		if choice.is_empty() or not _is_alive(_downula) or not choice.has("impulse"):
			ability.end_flick(_downula)
			continue
		_downula.launch(choice.impulse)
		enemy_flicks_made += 1
		await _wait_until_settled()
		if serial != _turn_serial:
			return true
		if is_instance_valid(_downula):
			ability.end_flick(_downula)
		if _check_game_over():
			return true
	return false


## Finds (or re-finds) the Evil Wizard among the enemies: by his CORE ability, because gear wraps `ability`, and again after
## Rewind has respawned every figure.
func _find_wizard() -> void:
	if _is_alive(_wizard):
		return
	for enemy in _enemies:
		if _is_alive(enemy) and enemy.core_ability() is WizardAbility:
			_wizard = enemy
			return


## The living enemy figures that are not the Wizard.
func _wizard_summons() -> Array:
	var list: Array = []
	for enemy in _enemies:
		if _is_alive(enemy) and enemy != _wizard:
			list.append(enemy)
	return list


## Direction (unit vector) he should step in to get away from a table edge he is within `edge_margin` of, or ZERO if he is fine.
func _wizard_edge_escape(wizard: Figure, ability: WizardAbility) -> Vector2:
	var table: Rect2 = board.board_rect
	var p := wizard.global_position
	var away := Vector2.ZERO
	if p.x - table.position.x < ability.edge_margin + wizard.radius:
		away.x += 1.0
	if table.end.x - p.x < ability.edge_margin + wizard.radius:
		away.x -= 1.0
	if p.y - table.position.y < ability.edge_margin + wizard.radius:
		away.y += 1.0
	if table.end.y - p.y < ability.edge_margin + wizard.radius:
		away.y -= 1.0
	return away.normalized()


## His curse targets, strongest first: figures that were not cursed yet come before cursed ones.
func _wizard_curse_targets() -> Array[Figure]:
	var targets: Array[Figure] = []
	for figure in _players:
		if _is_alive(figure) and not figure.held:
			targets.append(figure)
	targets = aggro_filter(targets)
	targets.sort_custom(func(a: Figure, b: Figure) -> bool:
		var a_fresh := not a.has_meta("demoted")
		var b_fresh := not b.has_meta("demoted")
		if a_fresh != b_fresh:
			return a_fresh
		return WizardAbility.strength_of(a) > WizardAbility.strength_of(b))
	return targets


## Step 1, planning: the victim (the strongest figure not cursed yet) and the curse (a coin flip, `downgrade_chance`). DOWNGRADE
## on a figure with no upgrades and no equipment becomes TRANSFIGURE. Returns {} when there is no player figure on the table.
func _wizard_plan_curse(ability: WizardAbility) -> Dictionary:
	var targets := _wizard_curse_targets()
	if targets.is_empty():
		return {}
	var target := targets[0]
	var curse := "DOWNGRADE" if randf() < ability.downgrade_chance else "TRANSFIGURE"
	if curse == "DOWNGRADE" and not WizardAbility.can_downgrade(target):
		curse = "TRANSFIGURE"
	return {"target": target, "curse": curse}


## Casts the planned curse. DOWNGRADE: same figure, all upgrades gone and equipment stripped (its finish stays). TRANSFIGURE: a
## random plain Common figure (never the same one) with the SAME upgrade path and tier on the new figure's tree, and the
## equipment and finish carried over. Both last for this combat only (the deck is never touched). Fallbacks: another target when
## the first has no different form to turn into, then a DOWNGRADE of anyone who has upgrades or equipment. Logs what happened.
func _wizard_cast_curse(wizard: Figure, ability: WizardAbility, plan: Dictionary) -> void:
	var targets := _wizard_curse_targets()
	if targets.is_empty():
		_wizard_note("curse skipped: no player figure on the table")
		return
	if plan.get("curse", "") == "DOWNGRADE" and _is_alive(plan.get("target")) and WizardAbility.can_downgrade(plan.target):
		_wizard_downgrade(plan.target, ability)
		return
	var options := TransfigureEffect.candidates()
	var first := plan.get("target") as Figure
	if _is_alive(first):  # (the planned victim goes first)
		targets.erase(first)
		targets.push_front(first)
	for target in targets:
		var forms: Array[FigureData] = []
		for form in options:
			if form != target.base_data and form != target.data:
				forms.append(form)
		if forms.is_empty():
			continue
		var at := target.global_position
		var radius := target.radius
		var old_name: String = target.data.display_name
		var form: FigureData = forms.pick_random()
		var state := target.upgrade_state if RunManager.tree_for(form) != null else RunManager.NO_UPGRADE
		var again := target.has_meta("demoted")
		var item_text := "kept" if target.equipment != null else "none"
		var finish_text := "kept" if target.finish != null else "none"
		var made := rebuild_figure(target, form, target.equipment, target.finish, state)
		SpellRing.spawn(arena, at, radius + 90.0, ability.transform_color)
		if made != null:
			made.set_meta("demoted", true)
			made.show_popup("Now a %s!" % form.display_name, ability.transform_color)
		_wizard_note("curse TRANSFIGURE: %s -> %s, upgrades %s kept, equipment %s, finish %s%s" % [old_name, form.display_name,
				str(state), item_text, finish_text, " (already cursed once)" if again else ""])
		return
	# no different Common form for anyone: downgrade the best figure that has upgrades or equipment
	for target in targets:
		if WizardAbility.can_downgrade(target):
			_wizard_downgrade(target, ability)
			return
	_wizard_note("curse FAILED: no Common form differs from any player figure and none has upgrades or equipment (%d targets, %d forms)" % [targets.size(), options.size()])


func _wizard_downgrade(target: Figure, ability: WizardAbility) -> void:
	var at := target.global_position
	var radius := target.radius
	var tiers := RunManager.state_total(target.upgrade_state)
	var name_text: String = target.data.display_name
	var had_item := target.equipment != null
	var made := rebuild_figure(target, target.base_data, null, target.finish, RunManager.NO_UPGRADE)
	SpellRing.spawn(arena, at, radius + 90.0, ability.strip_color)
	if made != null:
		made.set_meta("demoted", true)
		made.show_popup("Downgraded!", ability.strip_color)
	_wizard_note("curse DOWNGRADE: %s lost %d upgrade tiers%s" % [name_text, tiers, " and its equipment" if had_item else ""])


## A gentle flick toward the nearest player figure (or straight down) for a summon whose AI found nothing.
func _wizard_fallback_impulse(summon: Figure) -> Vector2:
	var direction := Vector2.DOWN
	var best := INF
	for p in _players:
		if _is_alive(p):
			var d: float = p.global_position.distance_to(summon.global_position)
			if d < best:
				best = d
				direction = (p.global_position - summon.global_position).normalized()
	return direction * 0.4 * max_flick_force


## The player figure the Wizard fears most (see WizardAbility.strength_of), or null.
func _strongest_player_figure(skip_demoted := false) -> Figure:
	var best: Figure = null
	var best_score := -INF
	for figure in _players:
		if _is_alive(figure) and not figure.held and not (skip_demoted and figure.has_meta("demoted")):
			var score := WizardAbility.strength_of(figure)
			if score > best_score:
				best = figure
				best_score = score
	return best


## A free spot next to `figure` (gap px from its edge, then farther rings) where a figure of `radius` fits on the table, or Vector2.INF.
func _free_spot_near(figure: Figure, radius: float, gap: float) -> Vector2:
	var table: Rect2 = board.board_rect
	var space := get_world_2d().direct_space_state
	for ring in 4:
		var start := randf() * TAU
		for i in 24:
			var angle := start + TAU * i / 24.0
			var spot := figure.global_position + Vector2.from_angle(angle) * (figure.radius + radius + gap * (1.0 + ring))
			if table.grow(-radius).has_point(spot) and arena.is_spot_free(space, table, spot, radius):
				return spot
	return Vector2.INF


## The free spot nearest to `from` anywhere on the table (a grid search, nearest first), or Vector2.INF.
func _free_spot_nearest(from: Vector2, radius: float) -> Vector2:
	var table: Rect2 = board.board_rect
	var space := get_world_2d().direct_space_state
	var best := Vector2.INF
	var best_distance := INF
	var step := 30.0
	var y := table.position.y + radius + 10.0
	while y <= table.end.y - radius - 10.0:
		var x := table.position.x + radius + 10.0
		while x <= table.end.x - radius - 10.0:
			var spot := Vector2(x, y)
			var d := spot.distance_to(from)
			if d < best_distance and arena.is_spot_free(space, table, spot, radius):
				best = spot
				best_distance = d
			x += step
		y += step
	return best


## Any free spot on the enemy half of the board (the last resort when nothing is free next to the Wizard).
func _free_spot_anywhere(radius: float) -> Vector2:
	var table: Rect2 = board.board_rect
	var space := get_world_2d().direct_space_state
	for i in 60:
		var spot := Vector2(randf_range(table.position.x + radius + 20.0, table.end.x - radius - 20.0),
				randf_range(table.position.y + radius + 20.0, table.position.y + table.size.y * 0.5))
		if arena.is_spot_free(space, table, spot, radius):
			return spot
	return Vector2.INF


## How many flicks the enemy side takes this turn: the fight's fixed number, or (Slime, Skull-o-tron) one per
## enemy unit currently on the table, capped at `max_enemy_flicks`.
func _enemy_flicks_now() -> int:
	if not RunManager.enemy_flick_per_unit:
		return _enemy_flicks
	var units := 0
	for enemy in _enemies:
		if _is_alive(enemy):
			units += 1
	return clampi(units, 1, max_enemy_flicks)


## A taken-over flick starts: Gloom's bonuses (more knockback, staying bummed one more flick).
func _on_takeover(figure: Figure) -> void:
	var in_aura := not figure.bummer_effect_at(figure.global_position).is_empty()
	var stats := figure.bummer_effect()
	if in_aura:
		figure.bummed_extra = stats.get("linger", 0)
		figure.bummed_stats = stats
	elif figure.bummed_extra > 0:
		figure.bummed_extra -= 1
	var bonus: float = stats.get("knockback", 0.0)
	if bonus > 0.0:
		figure.temp_dealt = maxf(figure.temp_dealt, bonus)
		figure.temp_taken_team = figure.team


## An enemy figure touching a player Bummer's aura is taken over when the AI goes to flick it: "Bummed out!",
## then a shot that tries to knock itself off and hit its own teammates replaces the planned one.
func _takeover_choice(choice: Dictionary, serial: int) -> Dictionary:
	var enemy = choice.enemy  # untyped: it may fall off and be freed while we wait
	if choice.has("pin_only") or not _is_alive(enemy) or enemy.bummer_effect().is_empty():
		return choice
	enemy.show_popup("Bummed out!", Color(0.8, 0.5, 1.0))
	await get_tree().create_timer(takeover_delay).timeout
	if serial != _turn_serial or not _is_alive(enemy):
		return choice
	var allies: Array[Figure] = []
	for other in _enemies:
		if other != enemy and _is_alive(other):
			allies.append(other)
	_on_takeover(enemy)
	var shot := ai.choose_takeover(enemy, allies, board.get_table_rect(), max_flick_force)
	if shot.is_empty():
		return choice
	if shot.get("pass", false):  # a boss body with no safe shot: the takeover just wastes the flick
		enemy.show_popup("Passes", Color(0.8, 0.5, 1.0))
		return {"enemy": enemy, "pass": true}
	return {"enemy": enemy, "impulse": shot.impulse}


## Enemy figures with a tap ability (Magnet's push / implode, Ghost's teleport) use it at the start of
## their turn when the AI thinks it pays (the abilities' `ai_wants_tap` / `ai_tap_point`).
func _enemy_tap_abilities() -> void:
	var opponents: Array = []
	for player in _players:
		if _is_alive(player):
			opponents.append(player)
	for enemy in _enemies:
		if not _is_alive(enemy):
			continue
		var tap: Dictionary = enemy.ability.get_tap_ability(enemy)
		if tap.is_empty() or not tap.ready:
			continue
		var used := false
		if tap.kind == "self" and enemy.ability.ai_wants_tap(enemy, opponents):
			used = enemy.ability.use_tap_ability(enemy, enemy.global_position)
		elif tap.kind == "point":
			var point: Vector2 = enemy.ability.ai_tap_point(enemy, opponents)
			if point != Vector2.INF:
				used = enemy.ability.use_tap_ability(enemy, point)
		if used and tap.get("uses_action", false):
			_enemy_cycle[enemy.get_instance_id()] = true
			enemy.turn_flicks = enemy.ability.get_flicks_per_turn(enemy)
	_refresh_enemy_cycle()


## Enemy Engineers put their turret where it covers the player's flick lanes (before the flicks).
func _place_enemy_turrets() -> void:
	for enemy in _enemies:
		if not _is_alive(enemy):
			continue
		var stats := enemy.ability.get_turret_stats(enemy)
		if stats.is_empty():
			continue
		var spot := ai.choose_turret_spot(enemy, _targets(), _enemies, stats, arena, board.board_rect, board.get_table_rect())
		if spot != Vector2.INF:
			if arena.place_turret(enemy, spot, stats, board.board_rect):
				enemy.placed_this_turn = true


## Enemy Alchemists put their debuff zone where it catches the most player figures: at the start of the enemy turn,
## at most once per turn, and it does not cost a flick (like the player's).
func _place_enemy_zones() -> void:
	for enemy in _enemies:
		if not _is_alive(enemy) or enemy.placed_this_turn or _enemy_cycle.has(enemy.get_instance_id()):
			continue
		var stats := enemy.ability.get_zone_stats(enemy)
		if stats.is_empty():
			continue
		var spot := ai.choose_zone_spot(enemy, _targets())
		if spot != Vector2.INF and arena.place_zone(enemy, spot, stats, board.board_rect):
			enemy.placed_this_turn = true
			if not stats.get("keeps_action", false):
				_enemy_cycle[enemy.get_instance_id()] = true  # placing is its action this cycle (it does not flick too)
			enemy.show_popup("Zone!", Color(0.8, 0.6, 1.0))
			_refresh_enemy_cycle()


## When every enemy that can flick has flicked, the enemy side's cycle resets (they could all flick again):
## their Pinhead pins go away. (The player side does the same in _make_all_flickable.)
func _refresh_enemy_cycle() -> void:
	arena.prune_temp_pins()
	for enemy in _enemies:
		if _is_alive(enemy) and enemy.data.can_flick and not enemy.is_frozen() \
				and not _enemy_cycle.has(enemy.get_instance_id()):
			return
	_enemy_cycle.clear()
	arena.remove_team_pins(Figure.Team.ENEMY)
	for enemy in _enemies:
		if _is_alive(enemy):
			enemy.ability.on_became_flickable(enemy)


## The enemies allowed to flick right now: alive, able to flick, and not the one that flicked
## last (unless it is the only one).
func _flick_candidates() -> Array:
	var able: Array = []
	for enemy in _enemies:
		if _is_alive(enemy) and enemy.data.can_flick and not enemy.is_frozen() and enemy.stunned_rounds == 0:
			if _creator_box != null and enemy == _creator_box.creator:
				continue  # the Creator only makes its own summon flick (_creator_turn)
			if _creator_box != null and _minion_flicked.has(enemy.get_instance_id()):
				continue  # Mad Creator fight: each minion flicks once per enemy turn
			able.append(enemy)
	if _creator_box == null and no_repeat_enemy and able.size() > 1 and _is_alive(_last_flicker):
		able.erase(_last_flicker)
	return able


## Slides the figure straight toward the deck by its creep_distance (same maths as the aim line:
## slide distance = (speed - stop_speed) / damping).
func _creep(enemy: Figure) -> void:
	var speed := enemy.data.creep_distance * enemy.linear_damp + enemy.stop_speed
	enemy.launch(Vector2.DOWN * speed * enemy.mass)


func _has_creeper() -> bool:
	for enemy in _enemies:
		if enemy.data.creep_distance > 0.0:
			return true
	return false


## A creeper has reached the deck line when its front edge touches the top of the deck.
func _deck_line_breached() -> bool:
	var line: float = board.deck_rect.position.y
	for enemy in _enemies:
		if enemy.data.creep_distance > 0.0 and enemy.global_position.y + enemy.radius >= line:
			return true
	return false


## Waits until every figure has stopped. Gives up after max_settle_time and stops them all.
func _wait_until_settled() -> void:
	_settling = true
	await _wait_until_settled_inner()
	_settling = false


## True while something other than pellet nudges is moving (a flick, a slide, a projectile in flight).
func _real_motion() -> bool:
	if cinematic_busy > 0:
		return true
	if not get_tree().get_nodes_in_group("projectiles").is_empty():
		return true
	for figure in _all_figures():
		if _is_alive(figure) and not figure.is_resting() and not figure.is_pellet_driven():
			return true
	return false


func _wait_until_settled_inner() -> void:
	await get_tree().create_timer(settle_delay).timeout
	var waited := settle_delay
	var next_print := settle_debug_after
	while true:
		while not _all_figures_resting():
			if waited >= max_settle_time:
				var report := _moving_report()
				push_warning("[settle] forced after %.1fs, still moving: %s" % [waited, report])
				print("[settle] forced after %.1fs, still moving: %s" % [waited, report])
				_force_settle()
				break
			if settle_debug and waited >= settle_debug_after:
				var report := _moving_report()
				ui.show_debug("Waiting %.1fs for: %s" % [waited, report])
				if waited >= next_print:
					print("[settle] waiting %.1fs, still moving: %s" % [waited, report])
					next_print += 1.0
			await get_tree().physics_frame
			if not is_inside_tree():
				return
			if cinematic_busy == 0:  # (the cinematic's own time does not count toward the forced settle)
				waited += get_physics_process_delta_time()
		# A figure's `on_stopped` runs deferred, right AFTER the physics frame in which it came to rest (Sneaky Bomber's
		# blast, Absorber...). Look once more a frame later so that blast, and everything it moves, belongs to THIS turn.
		await get_tree().physics_frame
		waited += get_physics_process_delta_time()
		if _all_figures_resting() or waited >= max_settle_time:
			break
	ui.show_debug("")


func _force_settle() -> void:
	for figure in _all_figures():
		figure.force_settle()


## "Magnet 12px/s, Pusher 40px/s" for the figures that have not settled.
func _moving_report() -> String:
	var parts: PackedStringArray = []
	for figure in _all_figures():
		if not figure.is_resting():
			parts.append(figure.describe_motion())
	return ", ".join(parts)


func _all_figures_resting() -> bool:
	if not is_inside_tree():
		return true  # (the scene is being torn down)
	if cinematic_busy > 0:
		return false  # Tian Tian's effects are playing
	if not get_tree().get_nodes_in_group("projectiles").is_empty():
		return false  # a Blastoid shot is still flying
	for figure in _all_figures():
		if not figure.is_resting():
			return false
	return true


func _check_game_over() -> bool:
	if SandboxSetup.active and not Tutorial.active:
		return false  # the sandbox never ends: no rewards, no run end
	if _state == State.GAME_OVER:
		return true  # (already ended, e.g. the Mad Creator fell mid-turn: the turn loops that check later must not end it twice)
	if cinematic_busy > 0:
		return false  # Tian Tian's effects are playing: the fight ends only after they finish (the turn loop checks again then)
	if _fat_man != null:
		if _fat_man.defeated():  # (phase 2 and Lil' Slugger is off the table)
			_end_game(true)
			return true
	elif _wizard != null and not _is_alive(_wizard):
		# The Evil Wizard is off the table: his summons vanish.
		for enemy in _enemies:
			if _is_alive(enemy):
				enemy.knock_off(knock_off_fade_time, true)
		_enemies.clear()
	elif _creator_box != null and not _is_alive(_creator_box.creator):
		# The Mad Creator is off the table: everything it summoned vanishes.
		for enemy in _enemies:
			if _is_alive(enemy):
				enemy.knock_off(knock_off_fade_time, true)
		_enemies.clear()
	if _enemies.is_empty() and _fat_man == null:
		_end_game(true)
		return true
	if _players.is_empty() or _deck_line_breached():
		_end_game(false)
		return true
	return false


## Grippy Table: the player's figures only slide shorter during the ENEMY's turns.
func _apply_grip() -> void:
	var factor := RunManager.relic_player_damping() if turret_side == Figure.Team.ENEMY else 1.0
	for figure in _players:
		if _is_alive(figure):
			figure.set_grip(factor)


## The music state of this fight (see MusicManager).
func _music_context() -> String:
	if RunManager.node != null and RunManager.node.type == MapNode.Type.BOSS:
		if RunManager.boss != null and RunManager.boss.music_id != "":
			return MusicManager.BOSS + ":" + RunManager.boss.music_id  # (a boss with its own track, e.g. "boss:the_wall")
		return MusicManager.BOSS
	if RunManager.node != null and RunManager.node.type == MapNode.Type.ELITE:
		if RunManager.current_encounter != null and RunManager.current_encounter.music_id != "":
			return MusicManager.ELITE + ":" + RunManager.current_encounter.music_id  # (an elite with its own track, e.g. "elite:nunchucks")
		return MusicManager.ELITE
	return MusicManager.COMBAT


func _end_game(won: bool) -> void:
	_state = State.GAME_OVER
	turret_side = -1
	if _tutorial != null:  # the tutorial fight: no income, rewards, history or run end
		if won:
			AudioManager.play_fanfare()
		_tutorial.finished(won)
		return
	if not won and RunManager.lizards_foot() != null:  # Lizard's Foot: the loss is undone, the fight starts over
		var foot_lines: Array[String] = ["Lizard's Foot!", "The fight starts over."]
		ui.show_banner(foot_lines, Color(0.55, 0.9, 0.4))
		AudioManager.play_fanfare()
		await get_tree().create_timer(2.2).timeout
		RunManager.lizard_restart()
		get_tree().reload_current_scene()
		return
	Analytics.fight_ended(self, won)  # (opt-in run analytics)
	if won:
		AudioManager.play_fanfare()
		# Money for every win (elites and bosses pay a bonus on top: see RewardConfig).
		var on_table: Array[FigureData] = []
		var equipment_bonus := 0
		for figure in _players:
			if figure.data.pays_income:
				on_table.append(figure.data)
			if figure.equipment != null:
				equipment_bonus += figure.equipment.income_bonus
		RunManager.pending_choice_bonus = 0
		for figure in _players:  # Cha-ching's Extra Option: extra figure choices for surviving
			if _is_alive(figure):
				RunManager.pending_choice_bonus += figure.ability.get_reward_choice_bonus(figure)
		RunManager.award_income(on_table, equipment_bonus)
		if _is_alive(_final_kill_credit):  # Coup de Grace: the player figure that made the last kill
			_final_kill_credit.ability.on_final_kill(_final_kill_credit)
		RunManager.notify_combat_won({"figures_lost": _figures_lost})
		var income: int = RunManager.last_income.total
		var run_complete := RunManager.combat_won()
		if not run_complete and RunManager.in_second_boss and RunManager.node.type == MapNode.Type.BOSS and RunManager.is_last_act() \
				and RunManager.reward_steps.is_empty():
			# Ascension 10: the other act 3 boss comes straight after (no rewards in between).
			ui.show_your_turn("Boss beaten! Now: %s" % RunManager.boss.display_name)
			await get_tree().create_timer(reward_delay).timeout
			get_tree().reload_current_scene()
			return
		if not run_complete:
			ui.show_your_turn("Combat cleared! +$%d" % income)
			await get_tree().create_timer(reward_delay).timeout
			get_tree().change_scene_to_file(REWARD_SCENE)
			return
	MusicManager.set_music_state(RunManager.act + 1, MusicManager.VICTORY if won else MusicManager.DEFEAT)
	RunManager.end_run(won)  # the run is over: it goes into the history and its save is deleted
	ui.show_result(RunManager.run_over_text(won))
	await get_tree().create_timer(restart_tap_delay).timeout
	_can_restart = true


# --- Figures -----------------------------------------------------------------

func _spawn_players() -> void:
	if SandboxSetup.active:
		return  # (the sandbox spawns its own figures)
	var deck: Rect2 = board.deck_rect
	var slot_width := deck.size.x / RunManager.deck.size()
	RunManager.enforce_equipment_slots()  # (Two Handed: without it second items are in storage)
	var lucky_dip := RunManager.roll_temporary_equipment()  # Lucky Dip: an item for this combat only
	var gamble := RunManager.roll_xp_gamble()  # Upgradler's XP Gamble: {slot: upgrade state, "name": text} for this combat only
	for i in RunManager.deck.size():
		var pos := Vector2(deck.position.x + slot_width * (i + 0.5), deck.get_center().y)
		var bruised := RunManager.is_bruised(i)
		var figure := _spawn_figure(Figure.Team.PLAYER, RunManager.deck[i], pos, lucky_dip.get(i, RunManager.slot_equipment(i)),
				RunManager.deck_finish[i], gamble.get(i, RunManager.deck_upgrade[i]), {"power": RunManager.config.minigames.bruised_power} if bruised else {})
		figure.bruised = bruised
		figure.battle_bonus = RunManager.hardened_bonus(i)  # Battle Hardened
		figure.growth = RunManager.scaler_growth(i).duplicate()  # Scaler
		figure.equipment_locked = RunManager.is_locked(i)
		figure.deck_position = pos
		figure.deck_slot = i
		_players.append(figure)
		if gamble.has(i):
			figure.show_popup("XP Gamble: %s" % gamble.name, Color(0.45, 0.95, 0.6))


## Sandbox: spawns the hand-placed figures (and records the live Figure in each entry).
func _sandbox_spawn_entries() -> void:
	for entry in SandboxSetup.entries:
		entry.erase("slot")
		sandbox_spawn(entry)


## Sandbox: one placed figure. Player figures inside the deck strip start on deck; everything else on the board.
func sandbox_spawn(entry: Dictionary) -> Figure:
	var team: int = entry.team
	var worn: EquipmentData = entry.equipment
	var second: EquipmentData = entry.get("equipment2", null)
	if worn != null and second != null and RunManager.equipment_slots() >= 2:
		worn = EquipmentData.merged(worn, second)  # Two Handed: the exact team keeps both items
	if entry.data.neutral:  # the Hat Man: an independent figure (hostile = enemy side, ally = player side), in neither list
		var stranger := _spawn_hat_man(team, entry.pos)
		entry.node = stranger
		return stranger
	var figure := _spawn_figure(team, entry.data, entry.pos, worn, entry.finish, entry.upgrade, entry.get("boost", {}))
	entry.node = figure
	figure.growth = entry.get("growth", RunManager.new_growth()).duplicate()  # Scaler (an exact team copy keeps its growth)
	if team == Figure.Team.PLAYER:
		figure.battle_bonus = float(entry.get("hardened", 0.0))
		figure.equipment_locked = bool(entry.get("locked", false))
		figure.on_deck = board.deck_rect.has_point(entry.pos)
		figure.deck_position = entry.pos
		var slot: int = entry.get("slot", -1)
		if slot >= 0 and slot < RunManager.deck.size():  # (a rebuilt figure keeps its deck slot)
			RunManager.deck[slot] = entry.data
			RunManager.deck_equipment[slot] = entry.equipment
			RunManager.deck_finish[slot] = entry.finish
			RunManager.deck_upgrade[slot] = entry.upgrade
		else:
			slot = RunManager.deck.size()
			RunManager.deck.append(entry.data)
			RunManager.deck_equipment.append(entry.equipment)
			RunManager.deck_finish.append(entry.finish)
			RunManager.deck_upgrade.append(entry.upgrade)
		figure.deck_slot = slot
		RunManager.commit_growth(slot, figure.growth)
		RunManager.deck_equipment2[slot] = second
		RunManager.deck_locked[slot] = figure.equipment_locked
		RunManager.deck_hardened[slot] = figure.battle_bonus
		_players.append(figure)
	else:
		_enemies.append(figure)
		raise_opening_shield(figure)
		_link_nunchucks()
	return figure


## Sandbox: "AI off" was switched back on: if it was the user's enemy turn, the AI takes it now.
func sandbox_resume_ai() -> void:
	if _manual_enemy and _state == State.PLAYER_TURN:
		_manual_enemy = false
		await _run_enemy_turn()


## Sandbox: "Free flick" was switched off: back to the normal turn flow.
func sandbox_end_free_flick() -> void:
	if _state == State.PLAYER_TURN or _state == State.AIMING:
		_cancel_aim()
		_start_player_turn(false)


## Sandbox: removes a figure from play without any knock-off bookkeeping.
func sandbox_remove(figure: Figure) -> void:
	if not is_instance_valid(figure):
		return
	_players.erase(figure)
	_enemies.erase(figure)
	if figure == _hat_man:
		_hat_man = null
	if _selected == figure:
		_selected = null
	figure.queue_free()


func _spawn_enemies() -> void:
	if RunManager.enemies.is_empty():
		return  # (Fat Man has no bodies)
	var rect: Rect2 = board.board_rect
	var slot_width := rect.size.x / RunManager.enemies.size()
	for i in RunManager.enemies.size():
		# Stagger every other enemy so they are not in a straight line.
		# Big figures start a bit lower so they don't overlap the arena's top wall.
		var top_margin := maxf(160.0, RunManager.enemies[i].radius + 45.0)
		if RunManager.enemies[i].spawn_margin > 0.0:
			top_margin = RunManager.enemies[i].spawn_margin
		var stagger := 0.0 if RunManager.enemies_in_row else 120.0 * (i % 2)
		var pos := Vector2(rect.position.x + slot_width * (i + 0.5), rect.position.y + top_margin + stagger)
		if i < RunManager.enemy_positions.size() and RunManager.enemy_positions[i] != Vector2.INF:
			pos = rect.position + RunManager.enemy_positions[i]  # a hand-made encounter's spot
		var gear: Dictionary = RunManager.enemy_gear[i]
		var enemy := _spawn_figure(Figure.Team.ENEMY, RunManager.enemies[i], pos, gear.equipment, gear.finish,
				gear.upgrade, RunManager.enemy_scale(i), RunManager.enemy_elite[i])
		# A boss fight's own bodies (not Sniper Squad's snipers) cannot be swapped.
		enemy.boss_unit = RunManager.node != null and RunManager.node.type == MapNode.Type.BOSS and RunManager.boss != null \
				and (RunManager.enemies[i].boss_body or not RunManager.boss.body_radius.is_empty())
		_enemies.append(enemy)


func _spawn_figure(team: Figure.Team, data: FigureData, pos: Vector2, item: EquipmentData = null,
		finish: FinishData = null, upgrade_state := Vector2i(-1, 0), scale := {}, elite := false) -> Figure:
	if team == Figure.Team.PLAYER and not data.decoy and not scale.has("relic_mass"):  # Big Backed: more mass for every player figure
		var mass_bonus := RunManager.relic_player_mass()
		if mass_bonus != 1.0:
			scale = scale.duplicate()
			scale["mass"] = float(scale.get("mass", 1.0)) * mass_bonus
			scale["relic_mass"] = true  # (Rewind and Splitter pieces reuse this scale: do not multiply twice)
	var figure: Figure = figure_scene.instantiate()
	var damping := figure_damping * (1.0 if team == Figure.Team.PLAYER else RunManager.enemy_relic_damping())  # (Grippy Table acts per turn: _apply_grip)
	figure.setup(data, team, damping, stop_speed, settle_frames, item, finish, RunManager.owned_upgrades(data, upgrade_state), scale, elite)
	figure.upgrade_state = upgrade_state
	figure.flicked.connect(game_feel.on_flicked)
	figure.flicked.connect(_on_any_flick)
	figure.impacted.connect(game_feel.on_impact)
	figure.fell_off.connect(game_feel.on_fell_off)
	figure.split_requested.connect(_on_split_requested)
	figure.shed_requested.connect(_on_shed_requested)
	figure.on_deck = team == Figure.Team.PLAYER
	figure.position = pos
	figures_root.add_child(figure)
	if team == Figure.Team.PLAYER and turret_side == Figure.Team.ENEMY:
		figure.set_grip(RunManager.relic_player_damping())
	return figure


## A figure sheds pieces but stays (Skull-o-tron loses an arm): the pieces join its team as new figures.
func _on_shed_requested(parent: Figure, pieces: Array, grants_flicks: bool) -> void:
	if not _is_alive(parent):
		return
	for piece in pieces:
		var spawned := _spawn_figure(parent.team, piece.data, piece.position, piece.get("equipment", null), piece.get("finish", null), RunManager.NO_UPGRADE, parent.scale_factors)
		spawned.apply_central_impulse(piece.velocity * spawned.mass)
		if parent.team == Figure.Team.ENEMY:
			_enemies.append(spawned)
		else:
			spawned.on_deck = false
			spawned.flickable = piece.get("flickable", false)  # (a tossed clustling is fresh and flickable)
			spawned.deck_position = parent.deck_position
			_players.append(spawned)
		if piece.has("on_spawn"):
			piece.on_spawn.call(spawned)


## A figure (a Slime) splits: spawn its pieces on its team, then remove it. The pieces are new
## enemies, so they take their own turns from the next enemy turn on.
func _on_split_requested(parent: Figure, pieces: Array, grants_flicks: bool) -> void:
	if not _is_alive(parent):
		return
	for piece in pieces:
		var spawned := _spawn_figure(parent.team, piece.data, piece.position, piece.get("equipment", null), piece.get("finish", null), RunManager.NO_UPGRADE, parent.scale_factors)
		spawned.apply_central_impulse(piece.velocity * spawned.mass)
		spawned.impact_group = parent.hit_group()  # (Slippery Jim: the pieces and the original are ONE hit)
		if parent.team == Figure.Team.ENEMY:
			_enemies.append(spawned)
		else:
			# Born out on the board: not on deck, but fresh and unflicked: it can be flicked this same round.
			spawned.on_deck = false
			spawned.flickable = true
			spawned.deck_position = parent.deck_position
			_players.append(spawned)
		if piece.has("on_spawn"):
			piece.on_spawn.call(spawned)
	_players.erase(parent)
	_enemies.erase(parent)
	parent.knock_off(knock_off_fade_time, true)


## Mad Creator fight: true if a circle at `point` would be inside the box.
func creator_box_contains(point: Vector2, radius: float) -> bool:
	return _creator_box != null and _creator_box.contains(point, radius)


## A wrap (Ghost, Wings, Wrap Gift) that would land inside the Mad Creator's box lands just below it instead.
func adjust_wrap(figure: Figure, point: Vector2) -> Vector2:
	if _creator_box != null and _creator_box.contains(point, figure.radius):
		return _creator_box.exit_spot(point, figure.radius, _all_figures())
	return point


## Transfigure: `figure` is replaced by a fresh, plain `data` figure at the same spot, with the same speed and side.
func transfigure(figure: Figure, data: FigureData) -> Figure:
	return rebuild_figure(figure, data, null, null, RunManager.NO_UPGRADE)


## Replaces `figure` by a fresh one in the same place, same speed and side, built from `data` with the given equipment, finish and
## upgrade state (a plain Transfigure passes none). The old figure is retired.
func rebuild_figure(figure: Figure, data: FigureData, item: EquipmentData, finish: FinishData, upgrade_state: Vector2i) -> Figure:
	var velocity := figure.linear_velocity
	var spawned := _spawn_figure(figure.team, data, figure.position, item, finish, upgrade_state, figure.scale_factors)
	spawned.linear_velocity = velocity
	spawned.on_deck = figure.on_deck
	if figure.team == Figure.Team.ENEMY:
		_enemies.append(spawned)
	else:
		spawned.flickable = figure.flickable
		spawned.deck_position = figure.deck_position
		spawned.deck_slot = figure.deck_slot
		_players.append(spawned)
	spawned.show_popup("Transfigured!", Color(0.8, 0.65, 1.0))
	retire_figure(figure)
	return spawned


## What the enemy aims at: the player's figures plus Scapegoat's decoys.
func _targets() -> Array[Figure]:
	var all: Array[Figure] = []
	all.append_array(_players)
	for decoy in _decoys:
		if _is_alive(decoy):
			all.append(decoy)
	return aggro_filter(all)


## Pull Aggro: if any figure in `list` wears it (and is alive on the table), ONLY those figures stay in the list: every enemy
## action (flicks, placements, Fat Man's grab, the Wizard's curse) then targets them. Otherwise the list is unchanged.
func aggro_filter(list: Array[Figure]) -> Array[Figure]:
	var pulled: Array[Figure] = []
	for figure in list:
		if _is_alive(figure) and figure.team == Figure.Team.PLAYER and figure.ability.pulls_aggro(figure):
			pulled.append(figure)
	return pulled if not pulled.is_empty() else list


## Enemy turns started this combat (1 during the first one). Smoke Screen counts it.
func enemy_turn_number() -> int:
	return _enemy_turns_taken


## Scapegoat: the decoy appears next to a random enemy (or anywhere free on the enemy half). `at` = a remembered spot (Rewind).
func _spawn_decoys() -> void:
	var mass := RunManager.relic_decoy_mass()
	if mass <= 0.0:
		return
	await get_tree().physics_frame  # (the enemies are in the physics space by now: the free-spot check sees them)
	var radius: float = DECOY_DATA.radius
	var spot := Vector2.INF
	var candidates: Array[Figure] = _enemies.duplicate()
	candidates.shuffle()
	for enemy in candidates:
		if _is_alive(enemy):
			spot = _free_spot_near(enemy, radius, 25.0)
			if spot != Vector2.INF:
				break
	if spot == Vector2.INF:
		spot = _free_spot_anywhere(radius)
	if spot != Vector2.INF:
		_spawn_decoy(spot, mass)


func _spawn_decoy(spot: Vector2, mass: float) -> Figure:
	var decoy := _spawn_figure(Figure.Team.PLAYER, DECOY_DATA, spot)
	decoy.on_deck = false
	decoy.flickable = false
	decoy.set_size(decoy.radius, mass)
	decoy.modulate.a = 0.85
	_decoys.append(decoy)
	return decoy


## The Hat Man (a stranger, an independent figure): hostile in act 2 regular fights (enemy team physics, near the top), your ally
## in act 3 regular fights and elites (player team physics, near the bottom). He is in NEITHER side's list, so he never counts
## for the win, is never flicked or targeted by the AI, and a fall only removes him for this fight.
func _spawn_hat_man_for_fight(role: String) -> void:
	await get_tree().physics_frame  # (the others are in the physics space: the free-spot check sees them)
	if not is_inside_tree() or _state == State.GAME_OVER:
		return
	_spawn_hat_man(Figure.Team.ENEMY if role == "hostile" else Figure.Team.PLAYER)
	hat_man_move()  # (the fight starts a flick cycle)


func _spawn_hat_man(team: int, pos := Vector2.INF) -> Figure:
	var data := load("res://resources/figures/hat_man.tres") as FigureData
	if is_instance_valid(_hat_man):
		_hat_man.queue_free()
	if pos == Vector2.INF:
		pos = _hat_man_spot(team == Figure.Team.ENEMY, data.radius)
	var figure := _spawn_figure(team, data, pos)
	figure.on_deck = false  # (a normal board figure: everyone's flicks and shoves hit him)
	figure.flickable = false
	_hat_man = figure
	if not SandboxSetup.active:
		RunHistory.mark_seen(data)
	return figure


## A free spot along the top (hostile) or bottom (ally) edge of the board, middle first.
func _hat_man_spot(top: bool, radius: float) -> Vector2:
	var rect: Rect2 = board.board_rect
	var y := rect.position.y + radius + 20.0 if top else rect.end.y - radius - 20.0
	var space := get_world_2d().direct_space_state
	for fraction in [0.5, 0.35, 0.65, 0.2, 0.8, 0.12, 0.88]:
		var spot := Vector2(rect.position.x + rect.size.x * fraction, y)
		if arena.is_spot_free(space, rect, spot, radius):
			return spot
	var fallback := _free_spot_nearest(Vector2(rect.get_center().x, y), radius)
	return fallback if fallback != Vector2.INF else Vector2(rect.get_center().x, y)


## The Hat Man's one slow move per player flick cycle: a gentle push toward the nearest opposing figure (hostile: a player
## figure; ally: an enemy). Not a flick. Returns whether he moved.
func hat_man_move() -> bool:
	if not _is_alive(_hat_man):
		return false
	var foes: Array[Figure] = _players if _hat_man.team == Figure.Team.ENEMY else _enemies
	var best: Figure = null
	var best_distance := INF
	for foe in foes:
		if _is_alive(foe) and foe.global_position.distance_to(_hat_man.global_position) < best_distance:
			best = foe
			best_distance = foe.global_position.distance_to(_hat_man.global_position)
	if best == null:
		return false
	var direction := (best.global_position - _hat_man.global_position).normalized()
	var speed: float = _hat_man.ability.move_speed if "move_speed" in _hat_man.ability else 240.0
	_hat_man.nudge(direction * speed)
	hat_man_moves += 1
	return true


func _count_player_flick() -> void:
	player_flicks += 1


## Upgradler: an upgrade was earned mid-fight (taken on the reward screen after the combat).
func announce_upgrade_grant(text: String) -> void:
	var holder: Figure = null
	for figure in _players:
		if _is_alive(figure) and figure.data.ability != null and "deaths_needed" in figure.data.ability:
			holder = figure
			break
	if holder == null and not _players.is_empty() and _is_alive(_players[0]):
		holder = _players[0]
	if holder != null:
		holder.show_popup(text, Color(0.45, 0.95, 0.6))


## Tian Tian's effects (TianCinematic) are playing: the board counts as busy and the settle wait does not run out.
var cinematic_busy := 0


## Living figures of the side opposing `team` (the targets of Tian Tian's spirits).
func opposing_figures(team: int) -> Array[Figure]:
	var found: Array[Figure] = []
	for figure in (_enemies if team == Figure.Team.PLAYER else _players):
		if _is_alive(figure) and not figure.held and not figure.inert:
			found.append(figure)
	return found


## Tian Tian hit `target` during his flick: plays the smash or the spirits (see tian_cinematic.gd). Not awaited: the settle
## wait holds until `cinematic_busy` is back to 0.
func play_tian(tian: Figure, target: Figure, ability) -> void:
	var cinematic := TianCinematic.new()
	add_child(cinematic)
	cinematic.play(self, tian, target, ability)


func _all_figures() -> Array[Figure]:
	var all: Array[Figure] = []
	all.append_array(_players)
	all.append_array(_enemies)
	return all


func _knock_off_fallen_figures() -> void:
	var table: Rect2 = board.get_table_rect()
	var fallen_enemies: Array[Figure] = []
	var fallen_players: Array[Figure] = []
	var everyone := _all_figures()
	everyone.append_array(_decoys)
	if _is_alive(_hat_man):
		everyone.append(_hat_man)
	for figure in everyone:
		if not table.has_point(figure.global_position) and not figure.held:
			if figure.bubble_rounds > 0:
				_stop_at_edge(figure, table)  # Bubble Shield
				continue
			if figure.has_meta("ghost_wrap") and turret_side == figure.team:  # an ally a Ghost passed through (Wrap Gift): one wrap, on its own side's turn only
				figure.remove_meta("ghost_wrap")
				var wrapped := figure.global_position
				wrapped.x = table.position.x + fposmod(wrapped.x - table.position.x, table.size.x)
				wrapped.y = table.position.y + fposmod(wrapped.y - table.position.y, table.size.y)
				figure.global_position = adjust_wrap(figure, wrapped)
				figure.show_popup("Boo!", Color(0.85, 0.9, 1.0))
				continue
			if figure.ability.on_left_table(figure, table):
				continue  # saved (e.g. Ghost wrapped around)
			if figure.data.neutral:  # the Hat Man: gone for this fight only, no kill, no loss, no reaction
				if figure == _hat_man:
					_hat_man = null
				figure.knock_off(knock_off_fade_time)
				continue
			if figure.team == Figure.Team.PLAYER and not figure.data.decoy and RunManager.relic_saves_figure(self, figure):
				continue  # saved by a relic (Second Wind)
			if figure.team == Figure.Team.PLAYER and not figure.data.decoy:
				_figures_lost += 1  # (a decoy is not one of your figures)
				if not SandboxSetup.active:
					RunManager.note_ally_death()  # Upgradler: counts every figure of yours knocked off for good
			_count_kill(figure)
			_players.erase(figure)
			_enemies.erase(figure)
			_decoys.erase(figure)
			figure.knock_off(knock_off_fade_time)
			if figure.team == Figure.Team.ENEMY:
				fallen_enemies.append(figure)
			else:
				fallen_players.append(figure)
	for victim in fallen_players:  # (enemy figures react too, e.g. a Speedo's Kill Rush)
		for enemy in _enemies:
			if _is_alive(enemy):
				enemy.ability.on_opponent_knocked_off(enemy, victim)
	# Cha-ching and friends: your surviving figures react to each enemy that fell.
	for victim in fallen_enemies:
		for player in _players:
			if _is_alive(player):
				player.ability.on_opponent_knocked_off(player, victim)
	if _creator_box != null and _state != State.GAME_OVER and not _is_alive(_creator_box.creator):
		_check_game_over()  # the Mad Creator fell: you win at once (its summons vanish, no waiting for the board to settle)


## A flick started (any figure): Bloodluster counts the opposing figures knocked off from now on.
func _on_any_flick(figure: Figure, _impulse: Vector2) -> void:
	if figure.team == Figure.Team.PLAYER and not is_instance_valid(turn_first_flicker):
		turn_first_flicker = figure
	if figure.team == Figure.Team.PLAYER and not _combat_first_flick_done:
		_combat_first_flick_done = true
		combat_first_flicker = figure
		first_flick_window = true
	_flicker = figure
	_flick_kills = 0
	_nudge_kills.clear()
	_gate_window = false  # (Out the Gate: the second flick has been taken)


func _count_kill(fallen: Figure, credit: Figure = null) -> void:
	if fallen.team == Figure.Team.ENEMY and not fallen.data.decoy:
		_final_kill_credit = null  # (set again below when a player figure gets this kill)
		if is_instance_valid(credit) and credit.team == Figure.Team.PLAYER:
			_final_kill_credit = credit
		elif credit == null and is_instance_valid(_flicker) and _flicker.team == Figure.Team.PLAYER and turret_side == Figure.Team.PLAYER:
			_final_kill_credit = _flicker
	if credit != null:  # a kill that is not a flick's (an Assassin's bleed-out): straight to its owner
		if is_instance_valid(credit) and not credit.knocked_off and fallen.team != credit.team and not fallen.data.decoy:
			credit.ability.on_kill_made(credit, fallen)
			for friend in (_players if credit.team == Figure.Team.PLAYER else _enemies):
				if _is_alive(friend) and friend != credit:
					friend.ability.on_team_kill(friend, credit, fallen)
		return
	var by: Figure = fallen.last_touched_by
	if is_instance_valid(by) and by.nudged_flick and by.team == Figure.Team.PLAYER and fallen.team != by.team:
		_nudge_kills[by] = int(_nudge_kills.get(by, 0)) + 1  # a Rally-nudged Bloodluster's kill
	if is_instance_valid(_flicker) and fallen.team != _flicker.team:
		_flick_kills += 1
		if turret_side == _flicker.team and not fallen.data.decoy:  # Scaler: a kill only counts on the flicker's own side's turn
			_flicker.ability.on_kill_made(_flicker, fallen)
			for friend in (_players if _flicker.team == Figure.Team.PLAYER else _enemies):
				if _is_alive(friend) and friend != _flicker:
					friend.ability.on_team_kill(friend, _flicker, fallen)


## Eater: removes a figure outright, with the same bookkeeping as falling off the table (it counts as knocked off).
func force_knock_off(figure: Figure, credit: Figure = null) -> void:
	if not _is_alive(figure):
		return
	if figure.team == Figure.Team.PLAYER and not figure.data.decoy:
		_figures_lost += 1
		if not SandboxSetup.active:
			RunManager.note_ally_death()
	_count_kill(figure, credit)
	_players.erase(figure)
	_enemies.erase(figure)
	_decoys.erase(figure)
	figure.knock_off(knock_off_fade_time)
	if figure.team == Figure.Team.ENEMY:
		for player in _players:
			if _is_alive(player):
				player.ability.on_opponent_knocked_off(player, figure)


## Energizer: the figure can be flicked again this cycle.
## Costume Change: true on the player's own turn while nothing moves and no flick is half done.
func can_swap_equipment() -> bool:
	return _state == State.PLAYER_TURN and _bonus_figure == null


## Costume Change: puts the deck slot's current equipment on its figure on the board (or on deck).
func refresh_equipment(slot: int) -> void:
	for figure in _players:
		# (only the slot's own figure: Splitter minis share the slot number, and a demoted figure is no longer that figure)
		if figure.deck_slot == slot and _is_alive(figure) and figure.base_data == RunManager.deck[slot]:
			figure.set_equipment(RunManager.slot_equipment(slot))




## The player's figure gets a flick right after the current flick settles (like Speedo's second flick).
func grant_bonus_flick(figure: Figure) -> void:
	if figure.team == Figure.Team.PLAYER and not _bonus_queue.has(figure):
		_bonus_queue.append(figure)


## A figure leaves play without counting as knocked off (a clustling rejoining its cluster).
func retire_figure(figure: Figure) -> void:
	if not _is_alive(figure):
		return
	_players.erase(figure)
	_enemies.erase(figure)
	_decoys.erase(figure)
	figure.knock_off(knock_off_fade_time, true)


func recharge_figure(figure: Figure) -> void:
	if not _is_alive(figure):
		return
	# The figure that is flicking RIGHT NOW (it hit an Energizer in flight) goes back in the cycle for the NEXT turn only:
	# resetting its flick count would offer it an immediate flick (only Instant Recharge, via grant_bonus_flick, does that).
	var flicking_now: bool = figure == _last_player_flicker and figure.team == Figure.Team.PLAYER and _state == State.SETTLING
	if not flicking_now:
		figure.turn_flicks = 0
	figure.ability.on_became_flickable(figure)
	if figure.team == Figure.Team.PLAYER:
		figure.flickable = true
	else:
		_enemy_cycle.erase(figure.get_instance_id())


## Bubble Shield: the figure stops right at the table edge instead of falling off.
func _stop_at_edge(figure: Figure, table: Rect2) -> void:
	var inner := table.grow(-figure.radius)
	var pos := figure.global_position
	figure.global_position = Vector2(clampf(pos.x, inner.position.x, inner.end.x), clampf(pos.y, inner.position.y, inner.end.y))
	figure.linear_velocity = Vector2.ZERO


# --- Powers API --------------------------------------------------------------
# Powers (PowerData + PowerEffect) are used on the player's turn and don't use up the flick.
# Effects call these functions on the Main node.

## Every figure still in the game.
func get_all_figures() -> Array[Figure]:
	var alive: Array[Figure] = []
	for figure in _all_figures():
		if _is_alive(figure):
			alive.append(figure)
	return alive


## A short message in the turn label (until the next one replaces it).
func notice(text: String) -> void:
	ui.show_your_turn(text)


## Explosion at a point (Bomb Drop).
func explode_at(point: Vector2, radius: float, force: float) -> void:
	radius *= RunManager.relic_explosion_multiplier()  # Blast Cap
	var picture := BlastEffect.new()
	picture.position = point
	add_child(picture)
	picture.start(radius)
	Figure.blast(get_tree(), point, radius, force, null, null, Figure.Team.PLAYER)  # (a power: the player's explosion)


## Swaps two figures' positions (Swap).
## Swaps two figures' positions exactly and stops both. Returns false (nothing changed) if the pair is not valid.
func swap_figures(a: Figure, b: Figure) -> bool:
	if a == b or not _is_alive(a) or not _is_alive(b) or a.is_glued() or b.is_glued():
		return false
	var pos_a := a.global_position
	var pos_b := b.global_position
	if (a.team == Figure.Team.PLAYER and creator_box_contains(pos_b, a.radius)) or (b.team == Figure.Team.PLAYER and creator_box_contains(pos_a, b.radius)):
		return false  # (never into the Mad Creator's box)
	a.teleport_to(pos_b)
	b.teleport_to(pos_a)
	for figure in [a, b]:
		if figure.team == Figure.Team.PLAYER:
			figure.on_deck = board.deck_rect.has_point(figure.global_position)
			figure._update_collision()
	return a.global_position.distance_to(pos_b) < 1.0 and b.global_position.distance_to(pos_a) < 1.0


func can_rewind() -> bool:
	return not _snapshot.is_empty()


## Remembers every figure before the player's flick (called right before each flick).
func _take_snapshot() -> void:
	var list: Array[Dictionary] = []
	for figure in get_all_figures():
		list.append({
			"data": figure.base_data, "team": figure.team, "position": figure.global_position,
			"on_deck": figure.on_deck, "flickable": figure.flickable, "turn_flicks": figure.turn_flicks,
			"deck_position": figure.deck_position, "radius": figure.radius, "mass": figure.mass,
			"shrunk": figure.shrunk, "shrunk_power": figure.shrunk_power, "frozen": figure.frozen_rounds, "bubble": figure.bubble_rounds,
			"equipment": figure.equipment, "finish": figure.finish, "upgrade": figure.upgrade_state,
			"scale": figure.scale_factors, "elite": figure.elite, "battle_bonus": figure.battle_bonus,
			"growth": figure.growth.duplicate(), "deck_slot": figure.deck_slot,
		})
	var decoy_spots: Array[Vector2] = []
	for decoy in _decoys:
		if _is_alive(decoy):
			decoy_spots.append(decoy.global_position)
	var fat_held: Array = []
	if _fat_man != null:  # (which player figure each hand holds: where the hand was, and the index in `_players`)
		for hand in _fat_man.hands:
			if hand.is_alive() and hand.is_holding():
				fat_held.append({"at": hand.global_position, "player": _players.find(hand.held)})
	_snapshot = {"team_power": RunManager.team_power_bonus, "team_knock": RunManager.team_knock_bonus, "fat_held": fat_held, "decoys": decoy_spots, "fat_phase": _fat_man.phase if _fat_man != null else 0, "fat_hits": _fat_man.stomach.hits if _fat_man != null else 0, "player_flicks": player_flicks, "turns_done": player_turns_done, "figures": list, "boost": flick_boost, "extra": extra_turns, "enemy_flicks": _enemy_flicks}


## Rewind: replaces every figure with a fresh copy from before the last flick (so knocked-off
## figures come back). Per-figure ability state starts over.
func rewind() -> bool:
	if _snapshot.is_empty():
		return false
	_deselect()
	_selected = null
	_aim_figure = null
	for child in figures_root.get_children():
		if child is Figure:
			child.remove_from_group("figures")
			child.knocked_off = true
			child.collision_layer = 0
			child.collision_mask = 0
		child.hide()
		child.queue_free()
	_players.clear()
	_enemies.clear()
	_decoys.clear()
	for spot in _snapshot.get("decoys", []):
		_spawn_decoy(spot, RunManager.relic_decoy_mass())
	for entry in _snapshot.figures:
		var figure := _spawn_figure(entry.team, entry.data, entry.position, entry.equipment, entry.finish, entry.upgrade,
				entry.scale, entry.elite)
		figure.set_size(entry.radius, entry.mass)
		figure.shrunk = entry.shrunk
		figure.shrunk_power = entry.get("shrunk_power", 1.0)
		figure.deck_position = entry.deck_position
		figure.battle_bonus = entry.get("battle_bonus", 0.0)
		figure.growth = entry.get("growth", RunManager.new_growth()).duplicate()  # Scaler: the gains of the rewound turn are undone
		figure.deck_slot = entry.get("deck_slot", -1)
		if float(figure.growth.mass) > 0.0:
			figure.mass = entry.mass / (1.0 + float(figure.growth.mass))  # (the ability multiplies the growth back in on its first frame)
		if entry.team == Figure.Team.PLAYER and figure.deck_slot >= 0:
			RunManager.commit_growth(figure.deck_slot, figure.growth)
		figure.turn_flicks = entry.turn_flicks
		if entry.team == Figure.Team.PLAYER:
			figure.on_deck = entry.on_deck
			figure.flickable = entry.flickable
			_players.append(figure)
		else:
			_enemies.append(figure)
		if entry.frozen > 0:
			figure.freeze_for(entry.frozen)
		if entry.bubble > 0:
			figure.set_bubble(entry.bubble)
	RunManager.team_power_bonus = _snapshot.get("team_power", RunManager.team_power_bonus)
	RunManager.team_knock_bonus = _snapshot.get("team_knock", RunManager.team_knock_bonus)
	player_flicks = _snapshot.player_flicks
	player_turns_done = _snapshot.get("turns_done", player_turns_done)
	flick_boost = _snapshot.boost
	extra_turns = _snapshot.extra
	_enemy_flicks = _snapshot.enemy_flicks
	_last_flicker = null
	_last_player_flicker = null
	_bonus_figure = null
	for figure in _players:
		if figure.turn_flicks > 0 and _has_flick_left(figure):
			_bonus_figure = figure  # it was Speedo's extra flick: offer it again
			figure.flickable = true
	if _fat_man != null:  # Fat Man: back to the snapshot's phase (a burst or a fall can be rewound; the hands and Lil' Slugger are new figures)
		if _snapshot.get("fat_phase", 1) == 1:
			if _fat_man.phase == 2 or _fat_man.stomach.hits != _snapshot.get("fat_hits", 0):
				_fat_man.restore_phase_one(_snapshot.get("fat_hits", 0))
		_fat_man.slugger = null
		for enemy in _enemies:
			if enemy.data == RunManager.boss.phase_two_figure or enemy.base_data == RunManager.boss.phase_two_figure:
				_fat_man.slugger = enemy
		var holds: Array = []
		for entry in _snapshot.get("fat_held", []):
			if entry.player >= 0 and entry.player < _players.size():
				holds.append({"at": entry.at, "figure": _players[entry.player]})
		_fat_man.rebind_hands(_enemies, holds)
	_snapshot = {}
	_find_wizard()  # (the Wizard is a new figure now)
	_downula = null
	_find_downula()
	_link_nunchucks()  # (and so are the Nunchucks)
	_update_status()
	return true


func _on_power_slot_pressed(slot: int) -> void:
	if _state != State.PLAYER_TURN:
		return
	if slot == _power_slot:
		_cancel_power()
		_resume_player_turn()
		return
	var power: PowerData = RunManager.powers[slot] if slot < RunManager.powers.size() else null
	if power == null or power.effect == null:
		return
	_cancel_power()
	var reason := power.effect.can_use(self)
	if reason != "":
		notice(reason)
		return
	if power.effect.target_mode == PowerEffect.Target.NONE:
		_activate_power(slot, [])
		return
	_power_slot = slot
	ui.set_powers(RunManager.powers, slot)
	if power.effect.target_mode == PowerEffect.Target.DRAW:
		_show_paint_meter(power.effect)
	notice(power.effect.prompt if power.effect.prompt != "" else "Tap a target")


## A power was discarded in the Inventory: drop any pending targeting and redraw the power bar.
func _on_powers_discarded() -> void:
	_cancel_power()
	ui.set_powers(RunManager.powers)


## Gives up choosing a target (the power is not used up).
func _cancel_power() -> void:
	_painting = false
	if _paint_meter != null:
		_paint_meter.hide()
	for target in _power_targets:
		if target is Figure and is_instance_valid(target):
			target.selected = false
	_power_targets.clear()
	if _power_slot >= 0:
		_power_slot = -1
		ui.set_powers(RunManager.powers)


## Paint Brush: the meter shows the paint left (it is full at the start of every use).
func _show_paint_meter(effect: PaintBrushEffect) -> void:
	_paint_left = effect.paint_area
	_paint_used_any = false
	if _paint_meter == null:
		_paint_meter = ProgressBar.new()
		_paint_meter.show_percentage = false
		_paint_meter.anchor_top = 1.0
		_paint_meter.anchor_bottom = 1.0
		_paint_meter.anchor_left = 0.0
		_paint_meter.anchor_right = 1.0
		_paint_meter.offset_left = 140.0
		_paint_meter.offset_right = -140.0
		_paint_meter.offset_top = -262.0 - SafeArea.insets().bottom
		_paint_meter.offset_bottom = -232.0 - SafeArea.insets().bottom
		ui.add_child(_paint_meter)
	_paint_meter.max_value = effect.paint_area
	_paint_meter.value = _paint_left
	_paint_meter.show()


func _begin_paint(index: int, pos: Vector2) -> void:
	if _painting or not board.board_rect.has_point(pos):
		return
	_painting = true
	_touch_index = index
	_paint_last = Vector2.INF
	_paint_to(pos)


## Adds paint along the finger's path; every dot costs brush width x distance of the paint area.
func _paint_to(pos: Vector2) -> void:
	if _power_slot < 0 or _paint_left <= 0.0:
		return
	var effect: PaintBrushEffect = RunManager.powers[_power_slot].effect
	pos = Vector2(clampf(pos.x, board.board_rect.position.x, board.board_rect.end.x), clampf(pos.y, board.board_rect.position.y, board.board_rect.end.y))
	var step := effect.brush_width * 0.3
	var from := _paint_last if _paint_last != Vector2.INF else pos
	var distance := from.distance_to(pos)
	var dots := maxi(1, int(ceil(distance / step))) if _paint_last != Vector2.INF else 1
	for i in dots:
		var point := from.lerp(pos, float(i + 1) / dots) if _paint_last != Vector2.INF else pos
		var cost := effect.brush_width * (distance / dots if _paint_last != Vector2.INF else effect.brush_width * 0.5)
		if _paint_left < cost:
			_paint_left = 0.0
			break
		_paint_left -= cost
		arena.add_paint_dot(point, effect.brush_width, effect.douse_knockback, effect.douse_rounds)
		_paint_used_any = true
	_paint_last = pos
	_paint_meter.value = _paint_left


## Lift: the power is used up if anything was painted (the paint stays for the combat).
func _end_paint() -> void:
	_painting = false
	_touch_index = -1
	if _paint_used_any and _power_slot >= 0:
		_paint_used_any = false
		_activate_power(_power_slot, [])
	else:
		_paint_left = RunManager.powers[_power_slot].effect.paint_area if _power_slot >= 0 else 0.0
		if _paint_meter != null and _power_slot >= 0:
			_paint_meter.value = _paint_left


## A tap while a power waits for its target.
func _try_power_target(pos: Vector2) -> void:
	var effect: PowerEffect = RunManager.powers[_power_slot].effect
	match effect.target_mode:
		PowerEffect.Target.ENEMY:
			var enemy := _figure_at(pos, Figure.Team.ENEMY)
			if enemy != null:
				var problem := effect.target_problem(self, enemy, null)
				if problem != "":
					notice(problem)  # an invalid target: the power is not used up
					return
				_activate_power(_power_slot, [enemy])
		PowerEffect.Target.OWN_FIGURE:
			var own := _figure_at(pos, Figure.Team.PLAYER)
			if own != null:
				_activate_power(_power_slot, [own])
		PowerEffect.Target.TWO_FIGURES:
			var figure := _figure_at(pos, -1)
			if figure == null:  # empty space: cancel, the power is kept
				_cancel_power()
				_resume_player_turn()
				notice("Cancelled")
				return
			var first = _power_targets[0] if not _power_targets.is_empty() else null
			if figure == first:  # the same figure again: unselect it
				figure.selected = false
				_power_targets.clear()
				notice(effect.prompt)
				return
			var problem := effect.target_problem(self, figure, first)
			if problem != "":
				notice(problem)
				return
			_power_targets.append(figure)
			figure.selected = true
			if _power_targets.size() == 2:
				_activate_power(_power_slot, _power_targets.duplicate())
			else:
				notice("%s selected: tap the second figure (tap empty space to cancel)" % figure.data.display_name)
		PowerEffect.Target.POINT:
			if board.board_rect.has_point(pos):
				_activate_power(_power_slot, [pos])


## The figure nearest to a tap (of one team, or -1 for either), or null.
func _figure_at(pos: Vector2, team: int) -> Figure:
	var best: Figure = null
	var best_distance := INF
	for figure in get_all_figures():
		if team != -1 and figure.team != team:
			continue
		var distance := figure.global_position.distance_to(pos)
		if distance <= figure.radius + grab_padding and distance < best_distance:
			best = figure
			best_distance = distance
	return best


func _activate_power(slot: int, targets: Array) -> void:
	var serial := _turn_serial
	var power: PowerData = RunManager.powers[slot]
	_cancel_power()
	if not power.effect.apply(self, targets):
		notice("That did not work: the power is kept")
		return  # it could not be done: the power is kept
	RunManager.use_power(slot)
	ui.set_powers(RunManager.powers)
	_update_status()
	if power.effect.settle_after:
		_state = State.SETTLING
		_busy_time = 0.0
		await _wait_until_settled()
		if serial != _turn_serial:
			return
		if _check_game_over():
			return
	_resume_player_turn()


## Back to waiting for the player after a power (without starting a new turn).
func _resume_player_turn() -> void:
	_state = State.PLAYER_TURN
	_busy_time = 0.0
	if not _is_alive(_selected):
		_selected = null
	if _bonus_figure != null and _is_alive(_bonus_figure):
		_select(_bonus_figure)
		ui.show_your_turn(_bonus_text(_bonus_figure))
	elif _needs_reload:
		ui.show_your_turn("Your turn: tap a figure to reload")
	else:
		ui.show_your_turn()


## The small line under the turn label: which combat, plus any power waiting to take effect.
func _update_status() -> void:
	var text := "Practice fight" if Tutorial.active else RunManager.progress_text()
	if flick_boost > 1.0:
		text += "  |  Super Flick ready"
	if extra_turns > 0:
		text += "  |  Extra flick x%d" % extra_turns
	ui.show_progress(text)


## Relics read these.
func get_player_count() -> int:
	return _players.size()


func get_enemy_count() -> int:
	return _enemies.size()


## Aim Assist: where the shot from `start` along `direction` (up to `distance`) first hits something,
## and where it bounces to. Returns {} if it hits nothing, else {point, direction, length}.
func _predict_bounce(figure: Figure, start: Vector2, direction: Vector2, distance: float) -> Dictionary:
	var space := get_world_2d().direct_space_state
	var shape := CircleShape2D.new()
	shape.radius = figure.radius
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, start)
	query.motion = direction * distance
	query.collision_mask = Figure.LAYER_FLICKED | Figure.LAYER_ENEMY | Figure.LAYER_ARENA
	query.exclude = [figure.get_rid()]
	var fractions := space.cast_motion(query)
	if fractions.size() < 2 or fractions[1] >= 1.0:
		return {}
	var contact := start + direction * distance * fractions[1]
	query.transform = Transform2D(0.0, contact)
	query.motion = Vector2.ZERO
	var rest := space.get_rest_info(query)
	if rest.is_empty():
		return {}
	var normal: Vector2 = rest.normal
	if normal.dot(direction) > 0.0:
		normal = -normal
	var travelled := distance * fractions[1]
	return {"point": contact, "direction": direction.bounce(normal), "length": (distance - travelled) * 0.6,
			"travelled": travelled}
