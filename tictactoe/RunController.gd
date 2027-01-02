class_name RunController
extends Control

# The roguelike run mode: everything a run adds on top of the board Main.gd
# plays. A run is a ladder of rounds against the computer (RunState holds its
# rules and progress). This script sets up each round on Main's board, applies
# what the run changes while a round is played (relics, rivals, boss rules), and
# has the Start Run screen, the result screen, saving a run and the profile.
#
# Three helpers of its own have the rest: RunItems (`item_bar`) the items,
# RunReadout (`readout`) what's in force and what each side scores, and
# BetweenFights (`between`) the rewards, the map and its stops.
#
# It sits on the RunMode node in Main.tscn, which holds the run's dialogs and
# the map overlay. The run bar, build readout and item bar stay in Main's
# layout among the board's own rows, so they're reached through `main`.
#
# Main calls in (the "Hooks" section below) at the moments a run can change
# how a round plays: a click, a placement, a score, the turn passing, the
# round ending. Outside a run every hook leaves the game as it is, except for
# the powers picked in the New Game dialog: the run's items and some of its
# relics, which free play and online games can give to both sides (Main.powers).
#
# RunMode is a full-screen Control rather than a plain Node so the map overlay
# lays out against the whole screen, as it did as a direct child of Main. The
# scene sets it to ignore the mouse, so the board underneath still gets clicks.

# The board this run plays on. Set by setup(), which Main calls from _ready.
var main: Main

# Non-null while a run is in progress. RunState holds the run's rules and
# progress; this script sets up each of its rounds and reports results back.
var run: RunState = null
# The free-play settings in force when the run started, restored when it ends.
var _free_play_settings: Dictionary = {}
# Seconds between a run round ending and its result screen appearing, so the
# final board can be seen first. The tests set this to 0.
var run_result_delay := 0.8
# Bumped to drop a result screen scheduled for a run that has since ended.
var _run_token := 0
# True while the result screen is up, so closing it moves the run on once.
var _run_result_open := false
var run_row: HFlowContainer
var run_round_label: Label
var run_hearts_label: Label
var run_seed_label: Label
var run_button: Button
var run_start_dialog: ConfirmationDialog
var history_dialog: HistoryDialog
var history_button: Button
var run_intro_label: Label
var run_seed_edit: LineEdit
var run_result_dialog: AcceptDialog
var run_abandon_dialog: ConfirmationDialog
# On a finished daily run's result.
var run_copy_button: Button
var run_go_on_button: Button

# The rest of the run mode: what's in force and what scores, the items, and the
# screens between fights.
var readout: RunReadout
var item_bar: RunItems
var between: BetweenFights

# ---- Progress between runs ----
# Your saved profile: unlocks, difficulty tiers, bests (see Profile.gd).
var profile: Profile
var run_character_option: OptionButton
var run_character_text: Label
var run_tier_option: OptionButton
var run_tier_text: Label
var character_portrait: RunIcon
# The rival or boss in the run bar, and in the announcement as a round starts.
var run_portrait: RunIcon
var run_daily_check: CheckBox
var run_profile_label: Label
var run_unlocks_label: Label
# True once the current run's result has gone into the profile, and what the
# result screen says it earned.
var _run_recorded := false
var _run_record_text := ""

# ---- Run build: per-side shapes and relics ----
# During a run each side scores its own shapes: {1: config, 2: config}, each
# a GameLogic.build_patterns config. Empty in free play, where both sides
# share Main's `pattern_config`. Main's _rebuild_patterns reads it.
var round_shape_configs: Dictionary = {}
# The points the computer needs this round, or 0 outside a run (see Main.targets).
var computer_target := 0
# Extra placements the player still has this turn, from First Strike or the
# Double Move item. Spent one per placement; dropped when the turn ends.
var _extra_placements := 0
# The players whose first mark the Anchor relic has bolted this round.
var _anchored: Dictionary = {}
# True until whoever goes second has had the two-mark first turn that First Strike
# gives them.
var _strike_due := false
# Turns until the Arsonist's next fire, and whether the Mason owes you a wall.
var _arson_countdown := 0
var _mason_due := false
# The Compass has had its press this round.
var _compass_used := false
# Second Wind: 0 until the computer scores, 1 when your next turn is a double
# one, 2 once it's been.
var _second_wind := 0
# Bolts the Riveter has left this round.
var _rivets_left := 0
const PatternIconScript = preload("res://PatternIcon.gd")

# ---- Terrain ----
# The terrain the next New Game should lay down, rolled for each run round.
# Empty outside a run. Main asks for it through terrain_for().
var _round_tiles: Array = []

# ---- Rivals and boss rules ----
# The current run round's rival (RunState.RIVALS id) and boss rule
# (RunState.BOSS_RULES id), "" when it has none.
var rival := ""
var boss_rule := ""
var run_rule_label: Label
# The Mirror: where you last placed a mark this turn, for it to answer.
var _last_placement := -1
# The Thief: steals it may still make this round.
var steals_left := 0
# The Twins: placements they still have this turn after the one in hand,
# whether the next one is the turn's second (which lands at random), and how
# many turns they've had (the extra mark comes every other turn).
var _ai_extra := 0
var _twins_second := false
var _twins_turns := 0
# How much better (in AIPlayer score) the Mirror's own move has to be before
# it stops copying you: one point's worth, so it still copies small stuff but
# deals with threats, takes points and wins, and sets up double threats. (At
# two and a half points' worth, it lost nine fights in ten.)
const MIRROR_SLACK := 10.0
# Quake: turns until the board lurches, and which way it will go.
var _quake_countdown := 0
var _quake_dir := ""
var _quake_rng := RandomNumberGenerator.new()
# Wildfire: turns until the next square catches fire.
var _wildfire_countdown := 0
var _wildfire_rng := RandomNumberGenerator.new()
# Closing In: turns until the next wall rises.
var _closing_countdown := 0
var _closing_rng := RandomNumberGenerator.new()
const DIRECTION_ARROWS := {"up": "▲", "down": "▼", "left": "◀", "right": "▶"}

# Wire up the run's controls. Called from Main's _ready once Main has wired
# its own, so the board exists before anything here touches it.
func setup(board_owner: Main) -> void:
	main = board_owner

	# The run bar and the Start Run button, in Main's layout.
	run_row = main.get_node("VBox/RunRow")
	run_round_label = main.get_node("VBox/RunRow/RunRoundLabel")
	run_hearts_label = main.get_node("VBox/RunRow/RunHeartsLabel")
	run_seed_label = main.get_node("VBox/RunRow/RunSeedLabel")
	run_portrait = RunIcon.make("mirror", 32)
	run_row.add_child(run_portrait)
	run_row.move_child(run_portrait, 0)
	run_button = main.get_node("VBox/ButtonRow/RunButton")
	run_button.pressed.connect(_on_run_button_pressed)

	# The Start Run screen, the result screen and the abandon prompt.
	run_start_dialog = $RunStartDialog
	run_intro_label = $RunStartDialog/RunStartBox/RunIntroLabel
	profile = Profile.open()
	main.size_button.set_pressed_no_signal(profile.big_board)
	run_character_option = $RunStartDialog/RunStartBox/RunCharacterRow/RunCharacterOption
	run_character_text = $RunStartDialog/RunStartBox/RunCharacterText
	run_tier_option = $RunStartDialog/RunStartBox/RunTierRow/RunTierOption
	run_tier_text = $RunStartDialog/RunStartBox/RunTierText
	run_daily_check = $RunStartDialog/RunStartBox/RunDailyCheck
	run_profile_label = $RunStartDialog/RunStartBox/RunProfileLabel
	run_unlocks_label = $RunStartDialog/RunStartBox/RunUnlocksLabel
	run_character_option.add_theme_constant_override("icon_max_width", 30)
	run_character_option.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	run_character_option.get_popup().canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	character_portrait = RunIcon.make("novice", 64)
	$RunStartDialog/RunStartBox/RunCharacterRow.add_child(character_portrait)
	run_character_option.item_selected.connect(_refresh_start_texts.unbind(1))
	run_tier_option.item_selected.connect(_refresh_start_texts.unbind(1))
	run_daily_check.toggled.connect(_refresh_start_texts.unbind(1))
	run_seed_edit = $RunStartDialog/RunStartBox/RunSeedRow/RunSeedEdit
	# Enter in the seed box starts the run, like pressing Start Run.
	run_start_dialog.register_text_enter(run_seed_edit)
	run_start_dialog.confirmed.connect(_on_run_start_confirmed)
	# A phone hasn't always the room for all of it, and the buttons mustn't go
	# off the bottom.
	_let_scroll(run_start_dialog, $RunStartDialog/RunStartBox)
	history_button = run_start_dialog.add_button("History")
	history_button.pressed.connect(_on_history_pressed)
	history_dialog = HistoryDialog.new()
	history_dialog.name = "HistoryDialog"
	add_child(history_dialog)
	history_dialog.setup(main)
	for left in [history_dialog.confirmed, history_dialog.canceled]:
		left.connect(_on_history_closed)
	run_result_dialog = $RunResultDialog
	# OK and closing the window both move the run on, so it can't get stuck
	# behind a dismissed dialog.
	run_result_dialog.confirmed.connect(_on_run_result_closed)
	run_result_dialog.canceled.connect(_on_run_result_closed)
	run_copy_button = run_result_dialog.add_button("Copy result")
	run_copy_button.pressed.connect(func(): HistoryDialog.copy_from(run_copy_button, profile.history[0], profile))
	# For a won run: the dialog's own button, or closing it, finishes instead.
	run_go_on_button = run_result_dialog.add_button("Keep going")
	run_go_on_button.name = "GoOnButton"
	run_go_on_button.pressed.connect(go_on)
	run_abandon_dialog = $RunAbandonDialog
	run_abandon_dialog.confirmed.connect(end_run)

	run_rule_label = main.get_node("VBox/RunRow/RunRuleLabel")

	readout = RunReadout.new()
	item_bar = RunItems.new()
	between = BetweenFights.new()
	for part in [readout, item_bar, between]:
		add_child(part)
		part.setup(self)

# Put `box`, all there is in `dialog`, in a scroll box of its own, for when it's
# taller than the screen (see ScreenLayout._fit_scroll).
func _let_scroll(dialog: AcceptDialog, box: Control) -> void:
	var scroll := ScrollContainer.new()
	scroll.name = String(box.name).trim_suffix("Box") + "Scroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dialog.add_child(scroll)
	box.reparent(scroll, false)
	scroll.add_child(TouchScroll.new())

# True when a run is on one of the screens between its fights.
func is_between_fights() -> bool:
	return between._reward_open or between._choosing or between._node_open

func is_active() -> bool:
	return run != null

# ---------------------------------------------------------------------------
# Hooks: where Main hands over during play
# ---------------------------------------------------------------------------
#
# Called from Main's board code. Each one is a no-op (or returns the free-play
# answer) when no run is on, or when the round has no relic, item, rival or
# boss rule that cares.

# A new board: drop whatever the last one left behind (an item waiting for a
# target, an extra placement, the rivals' and boss rules' counters). Called
# from Main's New Game; a run round then sets up its own right after.
func reset_round_state() -> void:
	item_bar._bar_kept = false
	item_bar._targeting_item = ""
	item_bar._swap_from = -1
	item_bar._nudge_cell = -1
	item_bar._ai_plan = -1
	_anchored = {}
	# Free play's powers, the same for both sides.
	var each: Dictionary = {}
	for id in main.powers:
		if RunState.ITEMS.has(id):
			each[id] = int(main.powers[id])
	item_bar._free_items = {1: each.duplicate(), 2: each.duplicate()}
	_strike_due = run == null and main.powers.has("first_strike")
	_extra_placements = 1 if _strike_due else 0
	_last_placement = -1
	steals_left = 0
	_rivets_left = 0
	_ai_extra = 0
	_twins_second = false
	_twins_turns = 0
	_quake_countdown = 0
	_closing_countdown = 0
	_wildfire_countdown = 0
	_arson_countdown = 0
	_mason_due = false
	_compass_used = false
	_second_wind = 0

# The terrain for a new board of `cell_count` cells: the run round's tiles,
# or none (a plain board) outside a run.
func terrain_for(cell_count: int) -> Array:
	return _round_tiles.duplicate() if _round_tiles.size() == cell_count else []

# Shapes a curse takes away, applied to every freshly built pattern set. The
# Crooked Lines curse: your diagonal lines don't count.
func apply_curses(patterns: Array) -> Array:
	if run != null and run.has_curse("crooked"):
		return patterns.filter(func(pattern):
			return not (GameLogic.pattern_player(pattern) == RunState.PLAYER
				and GameLogic.is_diagonal_line(pattern, main.grid_cols)))
	return patterns

# A click on the board, before Main treats it as a placement. Returns true
# when the run took it instead: an item waiting for its target.
func take_click(index: int) -> bool:
	if item_bar._targeting_item == "":
		return false
	item_bar._use_targeted_item(index)
	return true

# A click on a cell that already holds a mark. Under fog that mark may be
# hidden, so say why nothing happened.
func on_taken_cell_clicked(index: int) -> void:
	if boss_rule == "fog" and main.cells[index].fogged and not main._ai_acting:
		main._show_hint("Something's hidden in the fog there.")

# Where a mark placed on `index` ends up. Gravity: the mark falls from where
# it was placed to where it lands, and -1 means it would fall into a hole.
func landing_cell(index: int) -> int:
	if boss_rule != "gravity":
		return index
	var landing := GameLogic.drop_cell(main.board, main.grid_cols, main.grid_rows, index, main.tiles)
	if landing < 0 and not main._ai_acting:
		main._show_hint("That mark would fall into the hole.")
	return landing

# A mark is going down on `index`. The Mirror answers your last placement.
func note_placement(index: int, player: int) -> void:
	if player == RunState.PLAYER:
		_last_placement = index

# The cell a Nudge has picked, while it waits for its arrow, or -1. Main
# turns the arrows on for it and previews just that row or column.
func nudge_cell() -> int:
	return item_bar._nudge_cell if item_bar._targeting_item != "" and item_bar._aim_of(item_bar._targeting_item) == "cell" else -1

# An arrow press, before Main treats it as one. Returns true when the run
# took it instead: a Nudge with its cell picked slides just that row or
# column, spends the Nudge rather than an arrow, and (like every item)
# leaves you on turn.
func take_shift(direction: String) -> bool:
	var cell := nudge_cell()
	if cell < 0:
		return false
	if item_bar._can_use_items():
		item_bar._play_item("nudge", cell, -1, direction)
	return true

# A mark has just gone down on `index` (and any trap there has gone off).
# The Anchor relic bolts a side's first one on plain ground each round.
func after_placement(index: int, player: int) -> void:
	# The Riveter bolts its first few.
	if rival == "riveter" and player == Main.AI_SIDE:
		if _rivets_left > 0 and GameLogic.tile_at(main.tiles, index) == "":
			_rivets_left -= 1
			_bolt(index)
		return
	if _anchored.has(player) or not _player_relic(player, "anchor"):
		return
	if GameLogic.tile_at(main.tiles, index) != "":
		return
	_anchored[player] = true
	_bolt(index)
	main._pending_notes.append("Anchored")

# Arrow uses a ★ cell gives `player`: the Star Seeker relic doubles yours.
func star_gain(player: int) -> int:
	return 2 if _player_relic(player, "star_seeker") else 1

# True when `player` still has another placement to make this turn, which
# this spends: from First Strike or Double Move, or the Twins' second
# mark (which comes next, at random).
func use_extra_placement(player: int) -> bool:
	# A full board has nowhere to put one.
	if GameLogic.is_board_full(main.board, main.tiles):
		_extra_placements = 0
		_ai_extra = 0
		return false
	if _extra_placements > 0:
		_extra_placements -= 1
		return true
	if _ai_extra > 0 and player == Main.AI_SIDE:
		_ai_extra -= 1
		_twins_second = true
		return true
	return false

# Whether the arrow press just made by `player` leaves them on turn: the
# Compass relic's first each round.
func free_shift(player: int) -> bool:
	if run == null or player != RunState.PLAYER or _compass_used or not run.has_relic("compass"):
		return false
	_compass_used = true
	main._pending_notes.append("Compass: still your turn")
	return true

# The board has just been scored. `mover` made the move, `before` is the
# round's points from before it, and `by_shift` says an arrow press moved the
# pieces. Returns notes for the status line.
func after_scoring(mover: int, before: Dictionary, by_shift: bool) -> Array:
	var notes: Array = []
	# The Banker: every time it scores, it takes coins from your purse.
	var computer_scored: bool = int(main.round_points.get(Main.AI_SIDE, 0)) > int(before.get(Main.AI_SIDE, 0))
	if rival == "banker" and run != null and computer_scored and run.coins > 0:
		var taken := mini(RunState.BANKER_TAKE, run.coins)
		run.coins -= taken
		notes.append(Lang.t("The Banker takes %d coin%s", [taken, "" if taken == 1 else "s"]))
		update_run_ui()
	# Grudge: you get an arrow whenever the computer scores.
	if run != null and computer_scored and run.has_relic("grudge"):
		main.shifts_left[RunState.PLAYER] = int(main.shifts_left.get(RunState.PLAYER, 0)) + 1
		notes.append("Grudge: +1 arrow")
	# Second Wind: the first time each round, your next turn is a double one.
	if run != null and computer_scored and _second_wind == 0 and run.has_relic("second_wind"):
		_second_wind = 1
		notes.append("Second Wind")
	# The Mason: a wall goes up once the turn is over.
	if rival == "mason" and int(main.round_points.get(RunState.PLAYER, 0)) > int(before.get(RunState.PLAYER, 0)):
		_mason_due = true
	# Momentum: an arrow press of yours that scored gives the arrow back.
	if by_shift and _player_relic(mover, "momentum") and int(main.round_points.get(mover, 0)) > int(before.get(mover, 0)):
		main.shifts_left[mover] = int(main.shifts_left.get(mover, 0)) + 1
		notes.append("Momentum: arrow back")
	return notes

# Why a shape `mover` has just finished paid nothing, or "" when there's nothing
# to explain. `before` is the board before the move, [] to say nothing. Without
# it, a shape the computer scores and you don't, or one made of marks that have
# already paid, looks like a bug.
func unscored_note(mover: int, before: Array, awarded: Array) -> String:
	if before.is_empty() or (run != null and mover != RunState.PLAYER):
		return ""
	return String(unpaid_shape(mover, before, main.board, main.claimed_patterns, awarded).get("why", ""))

# The first shape `mover` finishes between two boards without being paid for
# it, as {"cells", "why"}, or {}. `claimed` and `awarded` are what
# GameLogic.resolve_round gave for `after`, which may be a move only being
# looked at. A kind that did pay isn't mentioned.
func unpaid_shape(mover: int, before: Array, after: Array, claimed: Dictionary, awarded: Array) -> Dictionary:
	if run == null and main.win_mode != Main.WinMode.POINTS:
		return {}
	var paid: Dictionary = {}
	for entry in awarded:
		if int(entry["player"]) == mover:
			paid[String(entry["pattern"]["kind"])] = true
	for pattern in main.win_patterns:
		if paid.has(String(pattern["kind"])):
			continue
		var cells := GameLogic.pattern_cells(pattern)
		if not cells.all(func(idx): return int(after[idx]) == mover) \
				or cells.all(func(idx): return int(before[idx]) == mover):
			continue
		var why := _why_unpaid(mover, pattern, claimed[mover])
		if why != "":
			return {"cells": cells, "why": why}
	return {}

func _why_unpaid(mover: int, pattern: Dictionary, owned: Dictionary) -> String:
	var shape := GameLogic.pattern_name(pattern)
	if GameLogic.has_paid_here(owned, pattern):
		return Lang.t("%s: no points, already scored in these squares", shape)
	if run == null or GameLogic.pattern_player(pattern) == mover:
		if GameLogic.overlaps_paid_copy(owned, pattern):
			return Lang.t("%s: no points, it overlaps one already paid", shape)
		return Lang.t("%s: no points, these marks already scored it", shape)
	if not round_shape_configs.get(mover, {}).has(String(pattern["kind"])):
		return Lang.t("%s: not one of your shapes this round", shape)
	if run.has_curse("crooked") and GameLogic.is_diagonal_line(pattern, main.grid_cols):
		return Lang.t("Crooked Lines: diagonals don't count")
	return ""

# The turn has just passed to Main's current_player. Returns true when a boss
# rule went off and re-scored the board (the Quake's lurch, a Closing In
# wall): that has already finished the turn, so Main stops there.
func on_turn_passed() -> bool:
	# Extra placements are for the turn they were granted in.
	_extra_placements = 0
	item_bar._cancel_targeting()
	# First Strike in free play: the second side's first turn is a double one too.
	if _strike_due and main.current_player != main.first_player:
		_strike_due = false
		_extra_placements = 1
	# The Twins get a second (random) mark every TWINS_EVERY-th turn.
	# Tempo is everything on these boards, so even that is a real edge.
	_ai_extra = 0
	if rival == "twins" and main.current_player == Main.AI_SIDE:
		_twins_turns += 1
		if _twins_turns % RunState.TWINS_EVERY == 0:
			_ai_extra = 1
	if boss_rule == "double_time":
		if main.current_player == Main.AI_SIDE:
			_ai_extra = 1
		else:
			_extra_placements = 1
	if _second_wind == 1 and main.current_player == RunState.PLAYER:
		_second_wind = 2
		_extra_placements += 1
	# The Arsonist: count the turn, and light the ground under a mark of yours.
	if rival == "arsonist":
		_arson_countdown -= 1
		if _arson_countdown <= 0:
			_arson_countdown = RunState.ARSON_EVERY
			_ignite(range(main.board.size()).filter(func(i): return int(main.board[i]) == RunState.PLAYER),
				"The Arsonist lit one of your marks")
	# The Mason: you scored, so an empty square is walled up.
	if _mason_due:
		_mason_due = false
		var empty: Array = range(main.board.size()).filter(func(i):
			return int(main.board[i]) == 0 and GameLogic.is_open(main.tiles, i))
		if not empty.is_empty():
			_raise_wall(empty[_closing_rng.randi_range(0, empty.size() - 1)], "The Mason walls up a square")
			return true
	# Quake: count the turn, and lurch the board when it's time.
	if boss_rule == "quake":
		_quake_countdown -= 1
		if _quake_countdown <= 0:
			_quake()
			return true
	# Closing In: count the turn, and raise a wall when it's time.
	if boss_rule == "closing":
		_closing_countdown -= 1
		if _closing_countdown <= 0:
			_close_in()
			return true
	# Wildfire: count the turn, and light a square when it's time. Nothing on
	# the board moves, so the turn goes on as usual.
	if boss_rule == "wildfire":
		_wildfire_countdown -= 1
		if _wildfire_countdown <= 0:
			_wildfire_countdown = RunState.WILDFIRE_EVERY
			_ignite(range(main.board.size()), "A square caught fire")
	return false

# The side that was up has nothing to play on a full board, so the turn went
# straight to the other one.
func on_turn_skipped() -> void:
	_extra_placements = 0
	_ai_extra = 0
	item_bar._cancel_targeting()

# An arrow press by `player`. It cancels an item waiting for a target, and
# leaves the Mirror no placement of yours to answer.
func on_shift(player: int) -> void:
	item_bar._cancel_targeting()
	if player == RunState.PLAYER:
		_last_placement = -1

# The players whose pieces wrap around the edge when shifted.
func wrap_players() -> Array:
	return [1, 2].filter(func(player): return _player_relic(player, "wraparound"))

# A move a rival makes in place of the computer's own choice, or {} to let the
# computer choose. The Twins: one aims, the other (the turn's second mark)
# lands at random.
func rival_move() -> Dictionary:
	var move: Dictionary = {}
	if rival == "twins" and _ai_extra == 0 and _twins_second:
		move = _random_placement()
	_twins_second = false
	return move

# The computer's chosen `move`, as the round's rival would play it. The Mirror
# answers your placement on the opposite cell when it's free, unless its own
# best move beats the mirrored one by MIRROR_SLACK or more: then it plays that.
func adjust_ai_move(state: Dictionary, move: Dictionary) -> Dictionary:
	if rival == "mirror" and _last_placement >= 0 and String(move.get("type", "")) != "":
		var mirror := GameLogic.mirror_cell(_last_placement, main.grid_cols, main.grid_rows)
		if main.board[mirror] == 0 and GameLogic.is_open(main.tiles, mirror):
			var mirrored := {"type": "place", "index": mirror}
			var ai_profile: Dictionary = AIPlayer.PROFILES.get(main.ai_level, AIPlayer.PROFILES[AIPlayer.MEDIUM])
			if AIPlayer.score_move(state, move, ai_profile) - AIPlayer.score_move(state, mirrored, ai_profile) < MIRROR_SLACK:
				move = mirrored
	_last_placement = -1
	return move

# The Thief turns one of your marks into its own; that's its turn.
func ai_steal(index: int) -> void:
	if steals_left <= 0 or int(main.board[index]) != RunState.PLAYER:
		return
	steals_left -= 1
	var before: Array = main.board.duplicate()
	main.board[index] = Main.AI_SIDE
	main._refresh_cells()
	main.board_fx.play_flip(before, index, RunState.PLAYER, Main.AI_SIDE)
	main._refresh_bonus_icons()
	main._pending_notes.append("O stole a mark!")
	main.placed_cell = index
	main._resolve_board(true)

# What the status line should ask of `pname` (the side on move) when the run
# is waiting on something: a target for an item, or more than one mark this
# turn. "" when it's an ordinary turn.
func turn_prompt(pname: String) -> String:
	if item_bar._targeting_item != "":
		var item_name: String = RunState.ITEMS[item_bar._targeting_item]["name"]
		return Lang.t("%s: %s (press %s again to cancel)", [item_name, item_bar._aim_prompt(), item_name])
	if _extra_placements > 0:
		return Lang.t("%s's turn: place %d marks", [pname, _extra_placements + 1])
	return ""

# Every move passes through Main's _update_status, which calls this: it's
# where fog and the rule line (the quake countdown) catch up with the board.
func sync_to_board() -> void:
	_apply_fog()
	_update_rule_label()

# The round has just been decided (Main has set game_over): drop a pending
# item or extra placement, and lift the fog so the whole board can be seen.
func on_round_ending() -> void:
	_extra_placements = 0
	item_bar._cancel_targeting()
	_apply_fog()

# The Start Run / Abandon Run button (Finish Run past the boss). Main calls this along with its own
# multiplayer controls, since `in_lobby` decides whether a run can start.
func update_run_button(in_lobby: bool) -> void:
	if run_button == null:
		return
	run_button.text = ("Finish Run" if run.endless else "Abandon Run") if run != null else "Continue Run" if profile.has_saved_run() else "Start Run"
	# Runs are single-player: none can start while connected to a room.
	run_button.disabled = (in_lobby and run == null) or main.tutorial.active or main.puzzle.active

# ---------------------------------------------------------------------------
# Rivals and boss rules in play
# ---------------------------------------------------------------------------

# A placement on a random free cell (the Twins' second mark), or {} if the
# board has no free cell.
func _random_placement() -> Dictionary:
	var free: Array = []
	for i in range(main.board.size()):
		if int(main.board[i]) == 0 and GameLogic.is_open(main.tiles, i):
			if boss_rule != "gravity" or GameLogic.drop_cell(main.board, main.grid_cols, main.grid_rows, i, main.tiles) == i:
				free.append(i)
	if free.is_empty():
		return {}
	return {"type": "place", "index": int(free[main.ai_rng.randi_range(0, free.size() - 1)])}

# The Quake boss rule: the board lurches the announced way, no arrow spent.
# Called from on_turn_passed as the turn changes hands.
func _quake() -> void:
	var lurch := _quake_dir
	main._pending_notes.append(Lang.t("Quake! The board lurched %s", DIRECTION_ARROWS.get(lurch, lurch)))
	_quake_countdown = RunState.QUAKE_EVERY
	_quake_dir = _roll_quake_dir()
	main.slide_board(lurch, true)
	main._refresh_bonus_icons()
	main._resolve_board(false)

# The Closing In boss rule: a wall rises on an empty cell as close to the
# edge as any is, picked at random among those. Shapes through it are gone
# for the rest of the round (what's already banked stays banked).
func _close_in() -> void:
	_closing_countdown = RunState.CLOSING_EVERY
	var cols: int = main.grid_cols
	var rows: int = main.grid_rows
	var best_ring := 1 << 30
	var choices: Array = []
	for i in range(main.board.size()):
		if int(main.board[i]) != 0 or not GameLogic.is_open(main.tiles, i):
			continue
		var r := i / cols
		var c := i % cols
		var ring := mini(mini(r, c), mini(rows - 1 - r, cols - 1 - c))
		if ring < best_ring:
			best_ring = ring
			choices = []
		if ring == best_ring:
			choices.append(i)
	if choices.is_empty():
		main._resolve_board(false)
	else:
		_raise_wall(int(choices[_closing_rng.randi_range(0, choices.size() - 1)]), "A wall rises")

# A wall goes up on the empty `cell`, and `note` says so.
func _raise_wall(cell: int, note: String) -> void:
	_ensure_tiles()
	var old_tile := GameLogic.tile_at(main.tiles, cell)
	main.tiles[cell] = GameLogic.TILE_WALL
	main.cells[cell].set_tile(GameLogic.TILE_WALL, String(GameLogic.TILE_TEXT[GameLogic.TILE_WALL]))
	main.board_fx.play_wall(cell, old_tile)
	main.bonus_armed.erase(cell)
	readout._fill_chips()
	main.win_patterns = GameLogic.drop_blocked(main.win_patterns, main.tiles)
	main._refresh_bonus_icons()
	main._pending_notes.append(note)
	# The new wall can leave no room to play, so let the round settle.
	main._resolve_board(false)

# One of the squares `from` that's plain ground catches fire, with whatever
# mark is on it, and `note` says so (the Wildfire boss rule, the Arsonist).
func _ignite(from: Array, note: String) -> void:
	_ensure_tiles()
	var plain: Array = from.filter(func(i): return String(main.tiles[i]) == "")
	if plain.is_empty():
		return
	var cell := int(plain[_wildfire_rng.randi_range(0, plain.size() - 1)])
	main.tiles[cell] = GameLogic.TILE_FIRE
	main.cells[cell].set_tile(GameLogic.TILE_FIRE, String(GameLogic.TILE_TEXT[GameLogic.TILE_FIRE]))
	var piece := int(main.board[cell])
	if piece != 0:
		main.fires[cell] = [GameLogic.FIRE_TURNS, piece]
	main._refresh_cells()
	main._refresh_bonus_icons()
	main.board_fx.play_ignite(cell)
	readout._fill_chips()
	note = Lang.t(note)
	main.last_score_note = note if main.last_score_note == "" else "%s, %s" % [main.last_score_note, note]

# A plain board has no tiles array at all; give it one before laying terrain.
func _ensure_tiles() -> void:
	if main.tiles.size() != main.board.size():
		var plain: Array = []
		plain.resize(main.board.size())
		plain.fill("")
		main.tiles = plain

# Lay a bolt under the mark on `cell` (the Pin item, the Anchor relic): it
# stays put when the board shifts, and so do the pieces behind it. The round's
# own terrain comes back next round, so the bolt lasts this round only.
func _bolt(cell: int) -> void:
	_ensure_tiles()
	main.tiles[cell] = GameLogic.TILE_BOLT
	main.cells[cell].set_tile(GameLogic.TILE_BOLT, String(GameLogic.TILE_TEXT[GameLogic.TILE_BOLT]))
	if int(main.board[cell]) != 0:
		main.cells[cell].set_mark(int(main.board[cell]))
	main.board_fx.play_pin(cell)
	readout._fill_chips()

func _roll_quake_dir() -> String:
	return GameLogic.SHIFT_DIRECTIONS[_quake_rng.randi_range(0, GameLogic.SHIFT_DIRECTIONS.size() - 1)]

# The Hoarder's head start of marks, on random plain, empty cells.
func _place_hoard() -> void:
	var hoard_rng := RandomNumberGenerator.new()
	hoard_rng.seed = hash("%d:hoard" % run.round_seed())
	var free: Array = []
	for i in range(main.board.size()):
		if int(main.board[i]) == 0 and GameLogic.tile_at(main.tiles, i) == "" and not main.bonus_armed.get(i, false):
			free.append(i)
	for n in range(RunState.HOARDER_MARKS):
		if free.is_empty():
			break
		main.board[int(free.pop_at(hoard_rng.randi_range(0, free.size() - 1)))] = Main.AI_SIDE
	main._refresh_cells()
	main._refresh_bonus_icons()

# The marks the computer starts a round past the boss with, on random plain,
# empty cells where a mark can rest. They never make a shape for it, so there
# are fewer if there's nowhere left to put them.
func _place_head_marks(count: int) -> void:
	var marks_rng := RandomNumberGenerator.new()
	marks_rng.seed = hash("%d:head_marks" % run.round_seed())
	var barred: Array = []
	while count > 0:
		var free: Array = range(main.board.size()).filter(func(i):
			return int(main.board[i]) == 0 and GameLogic.tile_at(main.tiles, i) == "" and not main.bonus_armed.get(i, false) \
				and not barred.has(i) and (boss_rule != "gravity" \
				or GameLogic.drop_cell(main.board, main.grid_cols, main.grid_rows, i, main.tiles) == i))
		if free.is_empty():
			break
		var cell := int(free[marks_rng.randi_range(0, free.size() - 1)])
		main.board[cell] = Main.AI_SIDE
		if GameLogic.completed_patterns(main.board, main.win_patterns).is_empty():
			count -= 1
		else:
			main.board[cell] = 0
			barred.append(cell)
	main._refresh_cells()
	main._refresh_bonus_icons()

# Fog: hide each of the computer's marks that isn't next to one of yours.
# Lifted (everything shown) outside fog rounds and once the round is over.
func _apply_fog() -> void:
	for i in range(main.cells.size()):
		main.cells[i].set_fog(fog_hides(main.board, i))

# True when the Fog would hide cell `index` of `board`, which may be a board
# from a moment ago (the board's animations ask, so as not to draw a mark the
# fog is hiding).
func fog_hides(board: Array, index: int) -> bool:
	return boss_rule == "fog" and not main.game_over and not _near_player_mark(board, index)

# True when cell `index` of `board` or one of the eight around it holds your
# mark.
func _near_player_mark(board: Array, index: int) -> bool:
	var cols: int = main.grid_cols
	var rows: int = main.grid_rows
	if board.size() != cols * rows:
		return false
	var r0 := index / cols
	var c0 := index % cols
	for r in range(maxi(0, r0 - 1), mini(rows, r0 + 2)):
		for c in range(maxi(0, c0 - 1), mini(cols, c0 + 2)):
			if int(board[r * cols + c]) == RunState.PLAYER:
				return true
	return false

# What's changing turn by turn: the quake or wall countdown, or the Thief's
# steal. It sits in the run bar, so it shows even with the info hidden.
func _update_rule_label() -> void:
	if run_rule_label == null:
		return
	var text := ""
	if run != null and rival == "thief":
		text = Lang.t("Thief: steal %s", ("ready" if steals_left > 0 else "used"))
	elif run != null and not main.game_over and boss_rule == "quake":
		text = Lang.t("Quake: %s in %s", [DIRECTION_ARROWS.get(_quake_dir, _quake_dir), _turns_text(_quake_countdown)])
	elif run != null and not main.game_over and boss_rule == "closing":
		text = Lang.t("Next wall in %s", _turns_text(_closing_countdown))
	elif run != null and not main.game_over and boss_rule == "wildfire":
		text = Lang.t("Next fire in %s", _turns_text(_wildfire_countdown))
	elif run != null and not main.game_over and rival == "arsonist":
		text = Lang.t("Next fire in %s", _turns_text(_arson_countdown))
	run_rule_label.text = text
	run_rule_label.visible = text != ""

func _turns_text(n: int) -> String:
	return Lang.t("%d turn%s", [n, "" if n == 1 else "s"])

# ---------------------------------------------------------------------------
# Starting and ending a run
# ---------------------------------------------------------------------------
#
# A run is a ladder of rounds against the computer (see RunState for the
# rules and the ladder itself). Each round is set up by pushing its settings
# onto the New Game dialog's controls and starting a game, the same way an
# inbound network "new_game" message does, so a run round is an ordinary game
# with ordinary rules. The free-play settings are saved when the run starts and
# put back when it ends. While a run is on, New Game, Reset Scores and the
# multiplayer controls are locked.

func _on_run_button_pressed() -> void:
	if run != null:
		_fill_abandon_dialog()
		main.layout.popup(run_abandon_dialog)
		return
	if main.multiplayer_enabled or resume_run():
		return
	run_seed_edit.text = ""
	_fill_start_dialog()
	main.layout.popup(run_start_dialog)

# Past the boss there's nothing to lose by stopping, and it says so.
func _fill_abandon_dialog() -> void:
	run_abandon_dialog.title = "Finish Run?" if run.endless else "Abandon Run?"
	run_abandon_dialog.ok_button_text = "Finish" if run.endless else "Abandon"
	run_abandon_dialog.dialog_text = Lang.t("Finish here? Your win and its score are kept. Fights won past the boss: %d.",
		run.endless_wins()) if run.endless else "Abandon this run? Your progress in it will be lost."

# The history takes the Start Run screen's place, and gives it back as it was.
func _on_history_pressed() -> void:
	run_start_dialog.hide()
	history_dialog.open()

func _on_history_closed() -> void:
	history_dialog.hide()
	main.layout.popup(run_start_dialog)

# Fill the Start Run screen from the profile: the characters and tiers you've
# unlocked, your record, and what's still to unlock.
const UNLOCKS_SHOWN := 5

func _fill_start_dialog() -> void:
	run_intro_label.text = _run_intro_text()
	run_character_option.clear()
	var ids: Array = profile.characters()
	for i in range(ids.size()):
		run_character_option.add_item(String(RunState.CHARACTERS[ids[i]]["name"]), i)
		run_character_option.set_item_metadata(i, ids[i])
		run_character_option.set_item_icon(i, RunIcon.texture_of(ids[i]))
		run_character_option.get_popup().set_item_icon_max_width(i, 30)
	run_character_option.select(0)
	run_tier_option.clear()
	for t in range(profile.tier_unlocked + 1):
		run_tier_option.add_item(String(RunState.TIERS[t]["name"]), t)
	# Default to the highest tier you've opened: that's the climb.
	run_tier_option.select(profile.tier_unlocked)
	run_daily_check.button_pressed = false
	var today := RunState.today_key()
	var best := profile.daily_best(today)
	run_profile_label.text = Lang.t("Runs %d · Wins %d · Best score %d · Today's daily best: %s", [
		profile.runs_finished, profile.runs_won, profile.best_score,
		str(best) if best >= 0 else "none yet"])
	var streak := profile.daily_streak(today)
	if streak > 0:
		run_profile_label.text += Lang.t(" · Daily streak: %d day%s", [streak, "" if streak == 1 else "s"])
	var pending: Array = []
	for m in profile.pending_milestones().slice(0, UNLOCKS_SHOWN):
		pending.append("%s (%s)" % [Lang.t(m["label"]), Lang.t(m["goal"]).trim_suffix(Lang.t(".")).to_lower()])
	run_unlocks_label.text = Lang.t("Still to unlock: %s.", "; ".join(pending)) if not pending.is_empty() else "Everything's unlocked."
	var others := profile.pending_milestones().size() - pending.size()
	if others > 0:
		run_unlocks_label.text += Lang.t(" And %d more after that.", others)
	_refresh_start_texts()

func _refresh_start_texts() -> void:
	var daily := run_daily_check.button_pressed
	# A daily run is the same for everyone: no character, tier or seed choice.
	run_character_option.disabled = daily
	run_tier_option.disabled = daily
	run_seed_edit.editable = not daily
	var character := _picked_character()
	character_portrait.texture = RunIcon.texture_of(character)
	run_character_text.text = String(RunState.CHARACTERS[character]["text"])
	var t := _picked_tier()
	var lines: Array = []
	for i in range(1, t + 1):
		lines.append(Lang.t(RunState.TIERS[i]["text"]))
	run_tier_text.text = " ".join(lines) if not lines.is_empty() else String(RunState.TIERS[0]["text"])
	if run_start_dialog.visible:
		main.layout.refit(run_start_dialog)

func _picked_character() -> String:
	if run_daily_check.button_pressed or run_character_option.selected < 0:
		return "novice"
	return String(run_character_option.get_item_metadata(run_character_option.selected))

func _picked_tier() -> int:
	if run_daily_check.button_pressed or run_tier_option.selected < 0:
		return 0
	return run_tier_option.get_selected_id()

func _on_run_start_confirmed() -> void:
	# OK closes the dialog itself; this covers being called any other way.
	if run_start_dialog.visible:
		run_start_dialog.hide()
	if run_daily_check.button_pressed:
		var today := RunState.today_key()
		start_run(RunState.daily_seed(today), {"character": "novice", "tier": 0, "locked": [], "daily": today})
		return
	start_run(RunState.parse_seed(run_seed_edit.text), {
		"character": _picked_character(),
		"tier": _picked_tier(),
		"locked": profile.locked_ids(),
	})

# Begin a run from `seed_value`, or from a random seed when it's 0, with
# RunState `options` (character, tier, locks, daily).
func start_run(seed_value: int = 0, options: Dictionary = {}) -> void:
	if run != null or main.multiplayer_enabled:
		return
	if seed_value == 0:
		seed_value = RunState.random_seed(main.rng)
	_free_play_settings = main._capture_settings()
	run = RunState.new(seed_value, options)
	_run_recorded = false
	_run_record_text = ""
	profile.record_start()
	profile.save()
	_start_run_round()
	main.online._update_mp_ui()

# ---- Saving a run in progress ----
#
# The run is saved at every screen and after every move, with the board and the
# state of every dice roll, so closing the game and coming back changes
# nothing: a round going badly is still going badly.

# Which of this script's variables a round in play depends on.
const SAVED_ROUND := [
	"_extra_placements", "_anchored", "_last_placement", "steals_left", "_ai_extra", "_twins_second",
	"_twins_turns", "_quake_countdown", "_quake_dir", "_closing_countdown",
	"_wildfire_countdown", "_arson_countdown", "_mason_due", "_compass_used", "_second_wind", "_rivets_left",
]
# And of Main's.
const SAVED_BOARD := [
	"board", "tiles", "fires", "bonus_armed", "current_player", "shifts_left", "round_points",
	"claimed_patterns", "last_score_note", "paid_shapes",
]
# True while a saved run is being put back, when nothing should be saved.
var _resuming := false

# Save the run as it stands on `screen`: "board", "result", "rewards", "map" or
# "node" (a shop, event or rest).
func _save_run(screen: String) -> void:
	if run == null or _resuming:
		return
	var data := {"run": run.to_save(), "screen": screen, "recorded": _run_recorded, "record_text": _run_record_text}
	if screen == "node":
		data["node_done"] = between._node_done
	if screen == "board":
		data["round"] = {}
		for field in SAVED_ROUND:
			data["round"][field] = get(field)
		data["board"] = {}
		for field in SAVED_BOARD:
			data["board"][field] = main.get(field)
		data["dice"] = [main.rng.state, main.ai_rng.state, _quake_rng.state, _closing_rng.state, _wildfire_rng.state]
	profile.save_run(data)

# Main calls this whenever a move has settled.
func save_board() -> void:
	if not main.game_over:
		_save_run("board")

# Pick up the saved run where it was left. False if there isn't one.
func resume_run() -> bool:
	if run != null or main.multiplayer_enabled:
		return false
	var data := profile.saved_run()
	var saved := RunState.from_save(data.get("run"))
	if saved == null:
		profile.clear_run()
		return false
	_free_play_settings = main._capture_settings()
	run = saved
	# A won run that can go on is saved after it has been counted.
	_run_recorded = bool(data.get("recorded", false))
	_run_record_text = String(data.get("record_text", ""))
	_resuming = true
	_start_run_round(false)
	var screen := String(data.get("screen", ""))
	if screen == "board":
		_restore_board(data)
	_resuming = false
	main.online._update_mp_ui()
	match screen:
		"board":
			main._maybe_schedule_ai()
		"rewards":
			between._show_rewards(run.in_elite and run.picks_left == 1)
		"map":
			between._show_map(true)
		"node":
			if bool(data.get("node_done", false)):
				between._node_open = true
				between._on_node_left()
			else:
				between._enter_node(run.current_node())
		_:
			if run.is_over() or not run.offers.is_empty():
				_show_run_result(_run_token)
			else:
				_run_result_open = true
				_on_run_result_closed()
	return true

func _restore_board(data: Dictionary) -> void:
	for field in SAVED_ROUND:
		if data["round"].has(field):
			set(field, data["round"][field])
	for field in SAVED_BOARD:
		if field not in ["claimed_patterns", "paid_shapes"] and data["board"].has(field):
			main.set(field, data["board"][field])
	var dice: Array = data["dice"]
	main.rng.state = dice[0]
	main.ai_rng.state = dice[1]
	_quake_rng.state = dice[2]
	_closing_rng.state = dice[3]
	# A run saved before there was a Wildfire has no dice for it.
	if dice.size() > 4:
		_wildfire_rng.state = dice[4]
	# The tiles may have changed since the round began (a wall, a bolt).
	main._rebuild_patterns()
	main.claimed_patterns = data["board"]["claimed_patterns"]
	main.paid_shapes = data["board"].get("paid_shapes", [])
	main._apply_tile_visuals()
	main._refresh_cells()
	main._refresh_bonus_icons()
	main._update_shift_ui()
	main._update_points_ui()
	main._refresh_turn_indicator()
	main._update_status()
	update_run_ui()

# Put a finished run into the profile (once), and note what it earned for the
# result screen: the score, anything unlocked, a new difficulty tier, a daily
# best. A run that went on past the boss was counted when it was won, so all
# that's left is how far it got.
func _record_finished_run() -> void:
	if run == null or not run.is_over():
		return
	if run.endless:
		_record_endless()
		return
	if _run_recorded:
		return
	_run_recorded = true
	# A won run is kept until you've chosen whether to go on. It's saved as
	# counted first, so that it can't be counted twice.
	if run.can_go_on():
		_save_run("result")
	else:
		profile.clear_run()
	var record := profile.record_run(run)
	profile.save()
	main.achievements.earn(Achievements.for_run(profile.history[0], profile))
	var text := Lang.t("\n\nScore: %d", int(record["score"]))
	if bool(record["daily_best"]):
		text += Lang.t(" (your best for today's daily run)")
	elif run.daily_key == "" and int(record["score"]) >= profile.best_score:
		text += Lang.t(" (your best yet)")
	text += Lang.t(".")
	var streak := profile.daily_streak(run.daily_key) if run.daily_key != "" else 0
	if streak > 1:
		text += Lang.t("\n%d days in a row!", streak)
	for m in record["unlocked"]:
		text += Lang.t("\nUnlocked %s.", m["label"])
	if int(record["tier_up"]) > 0:
		text += Lang.t("\nNew difficulty open: %s.", RunState.TIERS[int(record["tier_up"])]["name"])
	_run_record_text = text
	if run.can_go_on():
		_save_run("result")

func _record_endless() -> void:
	profile.clear_run()
	profile.record_endless(run)
	profile.save()
	var wins := run.endless_wins()
	_run_record_text = Lang.t("\n\nFights won past the boss: %d", wins)
	if wins > 0 and wins >= profile.best_endless:
		_run_record_text += Lang.t(" (your best yet)")
	_run_record_text += Lang.t(".") + Lang.t("\nYour win still stands, with its score of %d.", run.score())

# Keep going past the boss, from the won run's result screen: on to the reward
# for beating it.
func go_on() -> void:
	if run == null or not run.go_on():
		return
	_run_token += 1
	_run_result_open = false
	if run_result_dialog.visible:
		run_result_dialog.hide()
	update_run_ui()
	main.online._update_mp_ui()
	between._show_rewards()

# Set up the run's current round on a fresh board, and `announce` what's
# special about it if this is the first go at it.
func _start_run_round(announce: bool = true) -> void:
	_run_result_open = false
	between._reward_open = false
	var spec: Dictionary = run.current_round()
	var round_seed: int = run.round_seed()
	main.rng.seed = round_seed
	main.ai_rng.seed = hash("%d:ai" % round_seed)
	# Each side scores its own shapes: yours from your build, the computer's
	# from the round. Main's _rebuild_patterns picks these up during New Game.
	round_shape_configs = {
		RunState.PLAYER: run.player_shape_config(spec),
		RunState.COMPUTER: run.computer_shape_config(spec),
	}
	rival = run.rival_for(spec)
	boss_rule = run.boss_rule_for(spec)
	# The round's terrain, rolled from the round seed; New Game lays it down.
	_round_tiles = run.round_tiles(spec)
	computer_target = RunState.computer_target(spec)
	main._apply_settings(_run_round_settings(spec))
	# New Game gives both sides the same arrow budget; a run round may not:
	# the Quiver adds one to yours, Short Quiver takes one, and the Shifter
	# carries plenty.
	main.shifts_left = {
		RunState.PLAYER: run.player_arrows(spec),
		RunState.COMPUTER: run.enemy_arrows(spec),
	}
	# Relics and curses that act at the start of a round.
	if run.has_relic("head_start"):
		main.round_points[RunState.PLAYER] = 1
	if run.has_curse("rival_edge"):
		main.round_points[RunState.COMPUTER] = 1
	if run.has_relic("first_strike"):
		_extra_placements = 1
	# Rivals and boss rules that set up the round.
	match rival:
		"hoarder":
			_place_hoard()
		"thief":
			steals_left = 1
		"riveter":
			_rivets_left = RunState.RIVETS
		"arsonist":
			_wildfire_rng.seed = hash("%d:arson" % round_seed)
			_arson_countdown = RunState.ARSON_EVERY
		"mason":
			_closing_rng.seed = hash("%d:mason" % round_seed)
	_place_head_marks(int(spec.get("head_marks", 0)))
	if boss_rule == "quake":
		_quake_rng.seed = hash("%d:quake" % round_seed)
		_quake_countdown = RunState.QUAKE_EVERY
		_quake_dir = _roll_quake_dir()
	if boss_rule == "closing":
		_closing_rng.seed = hash("%d:closing" % round_seed)
		_closing_countdown = RunState.CLOSING_EVERY
	if boss_rule == "wildfire":
		_wildfire_rng.seed = hash("%d:wildfire" % round_seed)
		_wildfire_countdown = RunState.WILDFIRE_EVERY
	main._update_shift_ui()
	main._update_points_ui()
	main._update_status()
	update_run_ui()
	main.layout.queue_fit()
	# A replay is the same fight, so it isn't announced again.
	if announce and (run.attempt == 0 or run.in_elite):
		readout._show_threats()
	_save_run("board")

# Leave the run (finished or abandoned) and go back to free play with the
# settings that were in force before it started.
func end_run() -> void:
	if run == null:
		return
	# Stopping past the boss is how you finish there, and counts as far as you got.
	if run.endless:
		_record_endless()
	run = null
	profile.clear_run()
	_run_token += 1
	_run_result_open = false
	between._reward_open = false
	if run_result_dialog != null and run_result_dialog.visible:
		run_result_dialog.hide()
	if between.reward_dialog != null and between.reward_dialog.visible:
		between.reward_dialog.hide()
	for dialog in [readout.threat_dialog, readout.rules_dialog]:
		if dialog != null and dialog.visible:
			dialog.hide()
	between._choosing = false
	between._node_open = false
	if between.map_overlay != null:
		between.map_overlay.visible = false
	if between.node_dialog != null and between.node_dialog.visible:
		between.node_dialog.hide()
	# Back to both sides sharing the free-play shapes, with no twists.
	round_shape_configs = {}
	computer_target = 0
	rival = ""
	boss_rule = ""
	_round_tiles = []
	# Free play shouldn't keep replaying the run's last seed.
	main.rng.randomize()
	main.ai_rng.randomize()
	var restore := _free_play_settings
	_free_play_settings = {}
	if not restore.is_empty():
		main._apply_settings(restore)
	update_run_ui()
	main.online._update_mp_ui()
	main.layout.queue_fit()

# ---- Round results ----

# Called from Main's _end_round for every round played, once the result is
# on the board. A run round is recorded and its result screen follows.
func on_round_over(winner: int) -> void:
	if run == null or run.is_over():
		return
	# The margin sets what a win pays and what a loss costs.
	var margin := 0
	if winner == RunState.PLAYER:
		margin = int(main.round_points.get(1, 0)) - int(main.round_points.get(2, 0))
	elif winner == RunState.COMPUTER:
		margin = int(main.round_points.get(2, 0)) - int(main.round_points.get(1, 0))
	run.record_result(winner, margin)
	_save_run("result")
	# A finished run goes into your profile now, not when the result screen
	# comes up: the run can be left before then.
	_record_finished_run()
	# Hearts and coins have changed: show it now, not at the next round.
	update_run_ui()
	_run_token += 1
	var token := _run_token
	if run_result_delay <= 0.0 or not is_inside_tree():
		_show_run_result(token)
	else:
		get_tree().create_timer(run_result_delay).timeout.connect(_show_run_result.bind(token))

func _show_run_result(token: int) -> void:
	if token != _run_token or run == null:
		return
	readout.threat_dialog.hide()
	readout.rules_dialog.hide()
	# A round or elite won mid-run goes straight to choosing a reward.
	if run.last_outcome in [RunState.ROUND_WON, RunState.ELITE_WON] and not run.offers.is_empty():
		between._show_rewards()
		return
	var played: Dictionary = run.last_round()
	var hearts := "♥ %d/%d" % [run.hearts, run.max_hearts]
	var title := ""
	var text := ""
	var ok := ""
	match run.last_outcome:
		RunState.ROUND_WON:
			var next: Dictionary = run.current_round()
			title = "Round won!"
			text = Lang.t("You beat %s.\n\nNext, round %d of %d: %s\n%s", [
				played["name"], run.round_number(), run.round_count(), next["name"],
				run.describe(next)])
			if run.endless:
				text = Lang.t("You beat %s.\n\nNext, endless fight %d: %s\n%s", [
					played["name"], run.endless_wins() + 1, next["name"], run.describe(next)])
			ok = "Next round"
		RunState.ROUND_LOST, RunState.ELITE_LOST:
			var elite: bool = run.last_outcome == RunState.ELITE_LOST
			title = "Elite lost" if elite else "Round lost"
			var lost_to: String = run.current_round()["name"] if elite else played["name"]
			if run.heart_saved:
				text = Lang.t("%s took this one, but your Lucky Charm saved your hearts (%s). The charm "
					+ "is used up.", [lost_to, hearts])
			elif run.revived:
				text = Lang.t("%s took this one, and your last heart with it. Your Phoenix Feather burns up "
					+ "and brings you back (%s).", [lost_to, hearts])
			else:
				text = Lang.t("%s took this one: %s (%s left).", [
					lost_to, _hearts_text(_last_damage()), hearts])
			text += Lang.t("\n\nOn down the road.") if elite else Lang.t("\n\nPlay the round again.")
			ok = "Continue" if elite else "Try again"
		RunState.ELITE_DRAWN:
			title = "Elite: draw"
			text = "Nobody came out ahead. No hearts lost, but no reward either.\n\nOn down the road."
			ok = "Continue"
		RunState.ROUND_DRAWN:
			title = "Draw"
			text = "Nobody came out ahead, so no heart is lost. Play the round again."
			ok = "Replay"
		RunState.RUN_WON:
			title = "Run complete!"
			text = Lang.t("You beat all %d rounds with %s left.\n\nSeed %d: share it and someone "
				+ "else can play the exact same run.", [run.round_count(), hearts, run.run_seed])
			ok = "Finish here" if run.can_go_on() else "Back to free play"
		RunState.RUN_LOST:
			title = "Run over"
			text = Lang.t("Out of hearts on round %d of %d: %s.\n\nSeed %d: enter it under Start Run "
				+ "to try the same run again.", [
					run.last_round_index + 1, run.round_count(), played["name"], run.run_seed])
			if run.endless:
				text = Lang.t("Out of hearts on endless fight %d: %s.\n\nSeed %d: enter it under Start Run "
					+ "to try the same run again.", [run.endless_wins() + 1, played["name"], run.run_seed])
			ok = "Back to free play"
	# Already recorded, unless this is a finished run from an older save.
	_record_finished_run()
	text += _run_record_text
	if run.can_go_on():
		text += Lang.t("\n\nKeep going to see how far you get: the fights get harder, and your hearts and build "
			+ "stay as they are. This win is safe either way.")
	run_go_on_button.visible = run.can_go_on()
	run_result_dialog.title = title
	run_result_dialog.dialog_text = text
	run_result_dialog.ok_button_text = ok
	run_copy_button.visible = run.is_over() and run.daily_key != "" and _run_recorded and not profile.history.is_empty()
	run_copy_button.text = "Copy result"
	_run_result_open = true
	main.layout.popup(run_result_dialog)
	# Enter shouldn't end the run by accident.
	if run.can_go_on():
		run_go_on_button.grab_focus()

# The result screen was dismissed: on to the next round, a replay, or, if
# the run is over, back to free play.
func _on_run_result_closed() -> void:
	if not _run_result_open or run == null:
		return
	_run_result_open = false
	if run_result_dialog.visible:
		run_result_dialog.hide()
	if run.is_over():
		end_run()
	elif run.last_outcome in [RunState.ELITE_LOST, RunState.ELITE_DRAWN]:
		# An elite is played once: on to the next fight.
		run.finish_node()
		_start_run_round()
	else:
		_start_run_round()

# "lose 3 hearts", for the result screen.
func _hearts_text(n: int) -> String:
	return Lang.t("you lose %d heart%s", [n, "" if n == 1 else "s"])

# Hearts the last loss cost, worked out from the margin it was lost by.
func _last_damage() -> int:
	return run.damage_for(int(main.round_points.get(2, 0)) - int(main.round_points.get(1, 0)))

# ---- Relics ----

# True when `player` has relic `id`: in a run they're yours (X's), and in free
# play the ones switched on work for both sides.
func _player_relic(player: int, id: String) -> bool:
	if run == null:
		return main.powers.has(id)
	return player == RunState.PLAYER and run.has_relic(id)

# The screen changed between the phone and desktop layouts: rebuild what's
# laid out in code.
func relayout() -> void:
	item_bar.update_items_ui()
	if run == null:
		# The layout has resized its text, so lay it out again.
		readout._free_shown = ""
		readout.update_free_shapes()
		return
	_keep_two_lines()
	if between.map_overlay.visible:
		between._build_map()
	readout._update_shapes_panel()
	readout._fill_chips()
	if between.reward_dialog.visible:
		between._show_rewards()
	if readout.threat_dialog.visible:
		readout._show_threats()
	readout.rules_dialog.hide()

# ---- The run bar ----

# The run bar and build readout: filled in during a run, hidden otherwise.
func update_run_ui() -> void:
	if run_row == null:
		return
	var active := run != null
	run_row.visible = active
	between.run_map_button.visible = active
	if main.layout != null:
		main.layout.sync_run()
	if not active:
		_update_rule_label()
	readout._update_shapes_panel()
	item_bar.update_items_ui()
	if not active:
		return
	var spec: Dictionary = run.current_round()
	if run.in_elite:
		run_round_label.text = String(spec["name"])
	elif run.endless:
		run_round_label.text = run.round_title(run.round_index)
	else:
		run_round_label.text = Lang.t("Round %d/%d: %s", [run.round_number(), run.round_count(), spec["name"]])
	# Who you're playing: the boss, or the round's rival.
	var face := String(spec.get("icon", rival))
	run_portrait.visible = face != ""
	run_portrait.texture = RunIcon.texture_of(face)
	_keep_two_lines()
	run_hearts_label.text = Lang.t("♥ %d/%d   ·   %d coins", [run.hearts, run.max_hearts, run.coins])
	var who := ""
	if run.daily_key != "":
		who = Lang.t("Daily %s", run.daily_key)
	else:
		who = Lang.t(RunState.CHARACTERS[run.character]["name"])
		if run.tier > 0:
			who += Lang.t(" · Tier %d", run.tier)
	run_seed_label.text = Lang.t("Seed %d · %s", [run.run_seed, who])
	_update_rule_label()
	readout._fill_chips()

# On a phone the run bar is two lines between the corner buttons. A short
# title mustn't let it close up to one, or what's below goes under them.
func _keep_two_lines() -> void:
	var compact: bool = main.layout != null and main.layout.compact
	run_row.custom_minimum_size.y = 50 if compact else 0
	run_round_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	run_round_label.custom_minimum_size.x = 340 if compact and not run_portrait.visible else 0

# ---- Texts and settings ----

func _run_intro_text() -> String:
	return Lang.t("Take on %d rounds against the computer, each tougher than the last. You're X "
		+ "and you move first; you start scoring only lines. Win a round to pick a reward, "
		+ "then choose your road: a shop, an event, a rest, or an elite fight.\n\n"
		+ "You have %d hearts. A loss costs 1 to %d of them (more the worse you lose) and "
		+ "replays the round; run out and the run is over.\n\n"
		+ "Every run is rolled from its seed. Finish runs to unlock characters, shapes, "
		+ "relics and harder tiers.", [
			RunState.ROUNDS.size(), RunState.STARTING_HEARTS, RunState.MAX_LOSS_DAMAGE])

# The settings a run round plays under, in the shape Main's _apply_settings
# takes. The scoring itself comes from `round_shape_configs` (each side's own
# shapes); the dialog-side `pattern_config` built here just mirrors which of
# the dialog's shapes either side scores, so the dialog reads sensibly.
func _run_round_settings(spec: Dictionary) -> Dictionary:
	var shapes: Dictionary = spec["shapes"]
	var mine: Dictionary = run.player_shape_config(spec) if run != null else {}
	var config: Dictionary = {}
	# Every known shape is listed, off unless this round scores it.
	for kind in main.pattern_config:
		var entry: Dictionary = {
			"enabled": shapes.has(kind) or mine.has(kind),
			"points": int(shapes.get(kind, GameLogic.DEFAULT_POINTS.get(kind, 1))),
		}
		if kind == GameLogic.KIND_EDGES:
			entry["count"] = int(spec.get("edge_count", 3))
		config[kind] = entry
	var bonus := Main.BonusMode.OFF
	match String(spec.get("bonus", "off")):
		"corners":
			bonus = Main.BonusMode.CORNERS
		"random":
			bonus = Main.BonusMode.RANDOM
	# The Gambler finds ★ cells everywhere, as does anyone with a Star Map.
	if run != null and (run.has_perk("random_stars") or run.has_relic("star_map")):
		bonus = Main.BonusMode.RANDOM
	return {
		# MNK covers every board size, 3x3 included.
		"grid_mode": Main.GridMode.MNK,
		"rows": int(spec["rows"]),
		"cols": int(spec["cols"]),
		"k": int(spec["k"]),
		"max_shifts": int(spec["player_arrows"]),
		"bonus_mode": bonus,
		"arrows_end_turn": true,
		# Sudden Death: the first shape completed takes the round.
		"win_mode": Main.WinMode.FIRST if run != null and run.boss_rule_for(spec) == "sudden_death" else Main.WinMode.POINTS,
		"points_target": int(spec["target"]),
		"pattern_config": config,
		"ai_level": int(spec["ai"]),
	}
