class_name RunController
extends Control

# The roguelike run mode: everything a run adds on top of the board Main.gd
# plays. A run is a ladder of rounds against the computer (RunState holds its
# rules and progress). This script sets up each round on Main's board, applies
# what the run changes while a round is played (relics, items, rivals, boss
# rules), and runs everything between rounds: the result screen, rewards, the
# map and its shops, events and rests, and the Start Run screen and the saved
# profile.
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
var threat_portraits: HBoxContainer
var run_daily_check: CheckBox
var run_profile_label: Label
var run_unlocks_label: Label
# True once the current run's result has gone into the profile, and what the
# result screen says it earned.
var _run_recorded := false
var _run_record_text := ""

# ---- Run build: per-side shapes, relics, items, rewards ----
# During a run each side scores its own shapes: {1: config, 2: config}, each
# a GameLogic.build_patterns config. Empty in free play, where both sides
# share Main's `pattern_config`. Main's _rebuild_patterns reads it.
var round_shape_configs: Dictionary = {}
# The points the computer needs this round, or 0 outside a run (see Main.targets).
var computer_target := 0
# Extra placements the player still has this turn, from First Strike or the
# Double Move item. Spent one per placement; dropped when the turn ends.
var _extra_placements := 0
# True once the item bar has had an item in it this round.
var _bar_kept := false
# The item waiting for the player to pick a mark, or "".
var _targeting_item := ""
# Swap's first pick (one of your marks) while it waits for the second, or -1.
var _swap_from := -1
# The players whose first mark the Anchor relic has bolted this round.
var _anchored: Dictionary = {}
# What each side has left of the items free play hands out (see Main.powers).
var _free_items: Dictionary = {1: {}, 2: {}}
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
# The cell a Nudge has picked, waiting for an arrow to slide its row or
# column, or -1.
var _nudge_cell := -1
# True while the reward screen is up, so taking or skipping happens once.
var _reward_open := false
var run_build: VBoxContainer
var run_chips: HFlowContainer
var rules_button: Button
var info_button: Button
var rules_dialog: AcceptDialog
var rules_box: VBoxContainer
var items_row: HFlowContainer
var reward_dialog: AcceptDialog
var reward_intro_label: Label
var reward_cards: BoxContainer
# What's next, under the cards: icons, with the rest behind a Details button.
var reward_next: PanelContainer
var reward_details: Label
const PatternIconScript = preload("res://PatternIcon.gd")

# ---- What each side scores ----
# A panel that stays up all round: a row of diagrams for you and one for the
# computer. A warning screen also points out the computer's extra shapes (see
# RunState.computer_extra_shapes) when the round first starts.
var shapes_panel: PanelContainer
var you_shapes: HFlowContainer
var cpu_shapes: HFlowContainer
var threat_dialog: AcceptDialog
var threat_dialog_text: Label
var threat_dialog_shapes: HFlowContainer
var threat_dialog_rule: Label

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
# Height of an item button, and so of the item bar.
const ITEM_BUTTON_HEIGHT := 40

# ---- The map, and its shops, events and rests ----
var map_overlay: Control
var map_hint: Label
var map_road: Control
var map_legend: HFlowContainer
var map_close_button: Button
var run_map_button: Button
const MapIconScript = preload("res://MapIcon.gd")
# Height between one stop on the road and the next, and the height the map
# screen needs besides the road (title, hint, legend, button, margins).
const MAP_STEP_MIN := 54.0
const MAP_STEP_MAX := 90.0
const MAP_CHROME := 205.0
const MAP_CHROME_COMPACT := 290.0
# True while the map is waiting for you to pick where to go.
var _choosing := false
# The shop / event / rest screen, and what it's showing.
var node_dialog: AcceptDialog
var node_text: Label
var node_options: VBoxContainer
var _node_open := false
var _node_kind := ""
var _event_id := ""
# True once an event or rest choice has been made, so it can't be made twice.
var _node_done := false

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
	run_abandon_dialog = $RunAbandonDialog
	run_abandon_dialog.confirmed.connect(end_run)

	# The run's build readout and item bar (in Main's layout), and the reward
	# screen.
	run_build = main.get_node("VBox/RunBuild")
	run_chips = main.get_node("VBox/RunBuild/RunChips")
	run_rule_label = main.get_node("VBox/RunRow/RunRuleLabel")
	rules_button = main.get_node("VBox/RunRow/RunRulesButton")
	rules_button.pressed.connect(_show_rules)
	info_button = main.get_node("VBox/RunRow/RunInfoButton")
	info_button.pressed.connect(_on_info_pressed)
	rules_dialog = $RulesDialog
	$RulesDialog/RulesScroll.add_child(TouchScroll.new())
	rules_box = $RulesDialog/RulesScroll/RulesBox
	shapes_panel = main.get_node("VBox/RunShapes")
	you_shapes = main.get_node("VBox/RunShapes/Sides/YouRow/Shapes")
	cpu_shapes = main.get_node("VBox/RunShapes/Sides/CpuRow/Shapes")
	var shapes_style := StyleBoxFlat.new()
	shapes_style.bg_color = Color(0.15, 0.15, 0.2)
	shapes_style.border_color = Color(0.34, 0.34, 0.44)
	shapes_style.set_border_width_all(1)
	shapes_style.set_corner_radius_all(10)
	shapes_panel.add_theme_stylebox_override("panel", shapes_style)
	shapes_panel.gui_input.connect(_on_shapes_panel_input)
	shapes_panel.tooltip_text = "Click for the names and rules"
	threat_dialog = $ThreatDialog
	threat_dialog_text = $ThreatDialog/ThreatDialogBox/ThreatDialogText
	threat_dialog_shapes = $ThreatDialog/ThreatDialogBox/ThreatDialogShapes
	threat_dialog_rule = $ThreatDialog/ThreatDialogBox/ThreatDialogRule
	threat_portraits = HBoxContainer.new()
	threat_portraits.alignment = BoxContainer.ALIGNMENT_CENTER
	threat_portraits.add_theme_constant_override("separation", 16)
	$ThreatDialog/ThreatDialogBox.add_child(threat_portraits)
	$ThreatDialog/ThreatDialogBox.move_child(threat_portraits, 0)
	items_row = main.get_node("VBox/ItemsRow")
	reward_dialog = $RewardDialog
	reward_intro_label = $RewardDialog/RewardBox/RewardIntroLabel
	reward_cards = $RewardDialog/RewardBox/RewardCards
	reward_intro_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reward_intro_label.add_theme_color_override("font_color", COIN_COLOR)
	reward_next = PanelContainer.new()
	reward_next.name = "RewardNext"
	$RewardDialog/RewardBox.add_child(reward_next)
	# The dialog's own button is Skip; closing it skips too, so the run can't
	# get stuck behind a dismissed reward screen.
	_let_scroll(reward_dialog, $RewardDialog/RewardBox)
	reward_dialog.confirmed.connect(_skip_reward)
	reward_dialog.canceled.connect(_skip_reward)

	# The map and its stops.
	map_overlay = $MapOverlay
	map_hint = $MapOverlay/MapCenter/MapPanel/MapBox/MapHint
	map_road = $MapOverlay/MapCenter/MapPanel/MapBox/MapRoad
	map_road.stop_pressed.connect(_on_map_node_pressed)
	map_legend = $MapOverlay/MapCenter/MapPanel/MapBox/MapLegend
	map_close_button = $MapOverlay/MapCenter/MapPanel/MapBox/MapCloseButton
	map_close_button.pressed.connect(_on_map_closed)
	# A solid panel, so the game behind doesn't show through the road.
	var map_style := StyleBoxFlat.new()
	map_style.bg_color = Color(0.11, 0.11, 0.15)
	map_style.border_color = Color(0.34, 0.34, 0.44)
	map_style.set_border_width_all(1)
	map_style.set_corner_radius_all(12)
	map_style.set_content_margin_all(18)
	$MapOverlay/MapCenter/MapPanel.add_theme_stylebox_override("panel", map_style)
	run_map_button = main.get_node("VBox/RunRow/RunMapButton")
	run_map_button.pressed.connect(_show_map.bind(false))
	node_dialog = $NodeDialog
	node_text = $NodeDialog/NodeBox/NodeTextLabel
	node_options = $NodeDialog/NodeBox/NodeOptions
	# Leaving (the dialog's button, or closing it) moves on down the road.
	_let_scroll(node_dialog, $NodeDialog/NodeBox)
	node_dialog.confirmed.connect(_on_node_left)
	node_dialog.canceled.connect(_on_node_left)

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
	return _reward_open or _choosing or _node_open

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
	_bar_kept = false
	_targeting_item = ""
	_swap_from = -1
	_nudge_cell = -1
	_ai_plan = -1
	_anchored = {}
	# Free play's powers, the same for both sides.
	var each: Dictionary = {}
	for id in main.powers:
		if RunState.ITEMS.has(id):
			each[id] = int(main.powers[id])
	_free_items = {1: each.duplicate(), 2: each.duplicate()}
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
	if _targeting_item == "":
		return false
	_use_targeted_item(index)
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
	return _nudge_cell if _targeting_item != "" and _aim_of(_targeting_item) == "cell" else -1

# An arrow press, before Main treats it as one. Returns true when the run
# took it instead: a Nudge with its cell picked slides just that row or
# column, spends the Nudge rather than an arrow, and (like every item)
# leaves you on turn.
func take_shift(direction: String) -> bool:
	var cell := nudge_cell()
	if cell < 0:
		return false
	if _can_use_items():
		_play_item("nudge", cell, -1, direction)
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
	_cancel_targeting()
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
	_cancel_targeting()

# An arrow press by `player`. It cancels an item waiting for a target, and
# leaves the Mirror no placement of yours to answer.
func on_shift(player: int) -> void:
	_cancel_targeting()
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
	if _targeting_item != "":
		var item_name: String = RunState.ITEMS[_targeting_item]["name"]
		return Lang.t("%s: %s (press %s again to cancel)", [item_name, _aim_prompt(), item_name])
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
	_cancel_targeting()
	_apply_fog()

# The Start Run / Abandon Run button. Main calls this along with its own
# multiplayer controls, since `in_lobby` decides whether a run can start.
func update_run_button(in_lobby: bool) -> void:
	if run_button == null:
		return
	run_button.text = "Abandon Run" if run != null else "Continue Run" if profile.has_saved_run() else "Start Run"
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
	_fill_chips()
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
	_fill_chips()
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
	_fill_chips()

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
		main.layout.popup(run_abandon_dialog)
		return
	if main.multiplayer_enabled or resume_run():
		return
	run_seed_edit.text = ""
	_fill_start_dialog()
	main.layout.popup(run_start_dialog)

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
	main._update_mp_ui()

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
	var data := {"run": run.to_save(), "screen": screen}
	if screen == "node":
		data["node_done"] = _node_done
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
	_run_recorded = false
	_run_record_text = ""
	_resuming = true
	_start_run_round(false)
	var screen := String(data.get("screen", ""))
	if screen == "board":
		_restore_board(data)
	_resuming = false
	main._update_mp_ui()
	match screen:
		"board":
			main._maybe_schedule_ai()
		"rewards":
			_show_rewards(run.in_elite and run.picks_left == 1)
		"map":
			_show_map(true)
		"node":
			if bool(data.get("node_done", false)):
				_node_open = true
				_on_node_left()
			else:
				_enter_node(run.current_node())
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
# best.
func _record_finished_run() -> void:
	if _run_recorded or run == null or not run.is_over():
		return
	_run_recorded = true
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

# Set up the run's current round on a fresh board, and `announce` what's
# special about it if this is the first go at it.
func _start_run_round(announce: bool = true) -> void:
	_run_result_open = false
	_reward_open = false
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
		_show_threats()
	_save_run("board")

# Leave the run (finished or abandoned) and go back to free play with the
# settings that were in force before it started.
func end_run() -> void:
	if run == null:
		return
	run = null
	profile.clear_run()
	_run_token += 1
	_run_result_open = false
	_reward_open = false
	if run_result_dialog != null and run_result_dialog.visible:
		run_result_dialog.hide()
	if reward_dialog != null and reward_dialog.visible:
		reward_dialog.hide()
	for dialog in [threat_dialog, rules_dialog]:
		if dialog != null and dialog.visible:
			dialog.hide()
	_choosing = false
	_node_open = false
	if map_overlay != null:
		map_overlay.visible = false
	if node_dialog != null and node_dialog.visible:
		node_dialog.hide()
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
	main._update_mp_ui()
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
	threat_dialog.hide()
	rules_dialog.hide()
	# A round or elite won mid-run goes straight to choosing a reward.
	if run.last_outcome in [RunState.ROUND_WON, RunState.ELITE_WON] and not run.offers.is_empty():
		_show_rewards()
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
			ok = "Back to free play"
		RunState.RUN_LOST:
			title = "Run over"
			text = Lang.t("Out of hearts on round %d of %d: %s.\n\nSeed %d: enter it under Start Run "
				+ "to try the same run again.", [
					run.last_round_index + 1, run.round_count(), played["name"], run.run_seed])
			ok = "Back to free play"
	# Already recorded, unless this is a finished run from an older save.
	_record_finished_run()
	text += _run_record_text
	run_result_dialog.title = title
	run_result_dialog.dialog_text = text
	run_result_dialog.ok_button_text = ok
	run_copy_button.visible = run.is_over() and run.daily_key != "" and _run_recorded and not profile.history.is_empty()
	run_copy_button.text = "Copy result"
	_run_result_open = true
	main.layout.popup(run_result_dialog)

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

# The next fight on the road (not an elite).
func _next_fight_spec() -> Dictionary:
	return run.round_spec(mini(run.round_index, run.round_count() - 1))

# ---- Rewards ----

# The "choose a reward" screen after a round won: one card per offer, each
# with a Take button. The dialog's own button skips.
func _show_rewards(again: bool = false) -> void:
	var next := _next_fight_spec()
	if again:
		reward_dialog.title = "Choose one more"
	elif run.in_elite:
		reward_dialog.title = "Elite beaten! Choose two rewards"
	else:
		reward_dialog.title = "Round won! Choose a reward"
	# Just what the win paid; the cards and icons say the rest.
	var paid: Array = []
	if run.last_coins > 0 and not again:
		paid.append(Lang.t("+%d coin%s · you have %d", [run.last_coins, "" if run.last_coins == 1 else "s", run.coins]))
	if not again:
		paid.append_array(run.last_perks)
	reward_intro_label.text = "\n".join(paid.map(func(line): return Lang.t(line)))
	reward_intro_label.visible = not paid.is_empty()
	for child in reward_cards.get_children():
		reward_cards.remove_child(child)
		child.queue_free()
	# Side by side, or stacked on a phone.
	reward_cards.vertical = main.layout.compact
	for i in range(run.offers.size()):
		reward_cards.add_child(_make_reward_card(i, run.offers[i], next))
	_show_next(next)
	_reward_open = true
	_save_run("rewards")
	main.layout.popup(reward_dialog)
	# Enter shouldn't skip the reward by accident, so start on the first one.
	if reward_cards.get_child_count() > 0:
		reward_cards.get_child(0).find_children("*", "Button", true, false)[0].grab_focus()

const COIN_COLOR := Color(1.0, 0.85, 0.35)
const DIM_COLOR := Color(0.75, 0.75, 0.82)

# The next fight at a glance: the board and the computer in a line, what each
# side scores as diagrams, and a chip for each kind of tile and any twist.
# Details has it all in words.
func _show_next(next: Dictionary) -> void:
	next = run._tuned(next)
	for child in reward_next.get_children():
		reward_next.remove_child(child)
		child.queue_free()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.13, 0.13, 0.17)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(10)
	reward_next.add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	reward_next.add_child(box)

	var head := HBoxContainer.new()
	box.add_child(head)
	if next.has("icon"):
		head.add_child(RunIcon.make(String(next["icon"]), 32))
	var title := _small_label(Lang.t("Next: %s (%d of %d)", [next["name"], run.round_number(), run.round_count()]), 18, Color.WHITE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_child(title)
	var more := Button.new()
	more.name = "RewardDetails"
	more.text = "Details"
	more.toggle_mode = true
	more.add_theme_font_size_override("font_size", main.layout.text_px(16))
	more.custom_minimum_size = Vector2(84, ScreenLayout.TOUCH_HEIGHT if main.layout.compact else 34)
	head.add_child(more)
	var goal := Lang.t("first to %d", next["target"]) if RunState.computer_target(next) == int(next["target"]) \
		else Lang.t("you need %d, CPU %d", [next["target"], RunState.computer_target(next)])
	box.add_child(_small_label(Lang.t("%dx%d · %d in a row · %s · %s computer", [next["cols"], next["rows"], next["k"],
		goal, AIPlayer.NAMES.get(int(next["ai"]), "?")]), 16, DIM_COLOR))

	for side in [["You", Main.CellScript.color_x, run.player_shape_config(next), run.player_arrows(next)],
			["CPU", Main.CellScript.color_o, run.computer_shape_config(next), run.enemy_arrows(next)]]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		box.add_child(row)
		var who := _small_label(side[0], 16, side[1])
		who.custom_minimum_size.x = CAPTION_WIDTH
		row.add_child(who)
		var arrows := _small_label("▲ %d" % side[3], 16, side[1])
		arrows.tooltip_text = "Arrow uses"
		arrows.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(arrows)
		var shapes := HFlowContainer.new()
		shapes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		shapes.add_theme_constant_override("h_separation", 10)
		row.add_child(shapes)
		_fill_shapes(shapes, _shape_points(side[2]), 24, 15, side[0] == "CPU", false)

	var chips := HFlowContainer.new()
	chips.add_theme_constant_override("h_separation", 6)
	chips.add_theme_constant_override("v_separation", 6)
	var tiles := RunState.terrain_counts(next)
	for kind in tiles:
		chips.add_child(_tile_chip(kind, int(tiles[kind])))
	var twist := run.rival_for(next)
	var rule := run.boss_rule_for(next)
	if twist != "":
		chips.add_child(_make_chip(_rule_entry("Rival", twist, RunState.RIVALS[twist])))
	elif String(next.get("rival", "")) == "random":
		chips.add_child(_make_chip({"group": "Rival", "name": "Rival: ?", "text": "Depends on the road you take."}))
	if rule != "":
		chips.add_child(_make_chip(_rule_entry("Boss rule", rule, RunState.BOSS_RULES[rule])))
	if chips.get_child_count() > 0:
		box.add_child(chips)

	reward_details = _small_label(run.describe(next), 16, DIM_COLOR)
	reward_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reward_details.custom_minimum_size.x = 440
	reward_details.visible = false
	box.add_child(reward_details)
	more.toggled.connect(func(on: bool):
		reward_details.visible = on
		main.layout.refit(reward_dialog))

func _small_label(text: String, px: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", main.layout.text_px(px))
	label.add_theme_color_override("font_color", color)
	return label

# A tile as it looks on the board, and how many there'll be.
func _tile_chip(kind: String, count: int) -> Control:
	var look: Dictionary = Main.CellScript.TILE_LOOKS.get(kind, {"bg": Color(0, 0, 0, 0), "border": Color(0.34, 0.34, 0.42)})
	var chip := HBoxContainer.new()
	chip.tooltip_text = Lang.t("%s: %s", [GameLogic.TILE_NAMES[kind], GameLogic.TILE_TEXT[kind]])
	var swatch := Panel.new()
	var style := StyleBoxFlat.new()
	style.bg_color = look["bg"]
	style.border_color = look["border"]
	style.set_border_width_all(2)
	style.set_corner_radius_all(5)
	swatch.add_theme_stylebox_override("panel", style)
	swatch.custom_minimum_size = Vector2(24, 24)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(swatch)
	var label := _small_label(Lang.t("%s ×%d", [GameLogic.TILE_NAMES[kind], count]), 16, DIM_COLOR)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.add_child(label)
	return chip

# One reward card: a diagram for shape rewards, the headline, what it does,
# and a Take button. On a phone it's a row, with the button on the right.
func _make_reward_card(index: int, reward: Dictionary, next: Dictionary) -> Control:
	var panel := PanelContainer.new()
	var row: bool = main.layout.compact
	panel.custom_minimum_size = Vector2(ScreenLayout.COMPACT_CONTENT if row else 180, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.17, 0.17, 0.22)
	style.border_color = Color(0.36, 0.36, 0.46)
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)
	var box := BoxContainer.new()
	box.vertical = not row
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)

	box.add_child(_reward_picture(reward, 52, row))

	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 2 if row else 8)
	box.add_child(words)

	var title := Label.new()
	title.text = RunState.reward_title(reward)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if row else HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.custom_minimum_size = Vector2(160 if row else 205, 0)
	title.add_theme_font_size_override("font_size", main.layout.text_px(18))
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35))
	words.add_child(title)

	var desc := Label.new()
	desc.text = run.reward_text(reward, next)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(160 if row else 205, 0)
	desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	desc.add_theme_font_size_override("font_size", main.layout.text_px(16))
	words.add_child(desc)

	var take := Button.new()
	take.text = "Take"
	take.add_theme_font_size_override("font_size", main.layout.text_px(18))
	if row:
		take.custom_minimum_size = Vector2(76, 0)
	take.pressed.connect(_take_reward.bind(index))
	box.add_child(take)
	return panel

# What a reward looks like: a shape's diagram, or the picture of a relic, item,
# curse or heart. A bargain is all three of its parts, smaller, one above the
# other if `stacked`.
func _reward_picture(reward: Dictionary, px: int, stacked := false) -> Control:
	var kind := String(reward.get("kind", ""))
	if Main.PATTERN_DIAGRAMS.has(kind):
		var icon := Control.new()
		icon.set_script(PatternIconScript)
		icon.custom_minimum_size = Vector2(px, px)
		icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.setup(3, 3, Main.PATTERN_DIAGRAMS[kind])
		return icon
	if String(reward["type"]) == "bargain":
		var parts := BoxContainer.new()
		parts.vertical = stacked
		parts.alignment = BoxContainer.ALIGNMENT_CENTER
		parts.custom_minimum_size.x = px if stacked else 0
		parts.add_theme_constant_override("separation", 8)
		for part in reward["rewards"] + [{"type": "cleanse", "curse": reward["curse"]}]:
			parts.add_child(_reward_picture(part, int(px * 0.7)))
		return parts
	return RunIcon.make(String(reward.get("id", reward.get("curse", "heart"))), px)

func _take_reward(index: int) -> void:
	if not _reward_open or run == null:
		return
	run.take_offer(index)
	update_run_ui()
	# After an elite there's a second pick to make.
	if not run.offers.is_empty():
		_show_rewards(true)
		return
	_reward_open = false
	reward_dialog.hide()
	_after_rewards()

func _skip_reward() -> void:
	if not _reward_open or run == null:
		return
	_reward_open = false
	run.skip_offers()
	# The dialog's own button already closes it; this covers being called
	# any other way, so it can't linger over the next screen.
	if reward_dialog.visible:
		reward_dialog.hide()
	_after_rewards()

# Rewards settled: after an elite, on to the next fight; after a round, to
# the fork in the road.
func _after_rewards() -> void:
	if run.in_elite:
		run.finish_node()
		_start_run_round()
	elif run.at_fork():
		_show_map(true)
	else:
		_start_run_round()

# ---- The map ----

# Show the road: every fight and fork, where you've been, and (when
# `choosing`) the stops you can pick now. Opened by the Map button just to
# look, in which case it can be closed.
func _show_map(choosing: bool) -> void:
	if run == null:
		return
	_choosing = choosing
	if choosing:
		_save_run("map")
	map_hint.text = "Where you've been, and what's ahead."
	if choosing and run.round_number() == run.round_count():
		map_hint.text = "One last stop before the boss."
	elif choosing:
		map_hint.text = Lang.t("Pick where to go before round %d, %s. Your road decides who you fight, and where you can go after.", [
			run.round_number(), run.current_round()["name"]])
	map_close_button.visible = not choosing
	_build_map()
	map_overlay.visible = true

func _on_map_closed() -> void:
	if _choosing:
		return
	map_overlay.visible = false

# Lay out the road (see MapRoad) as tall as the screen has room for, and the
# legend that says what each picture means.
func _build_map() -> void:
	var compact: bool = main.layout.compact
	_clear(map_legend)
	# The fights have their rival's or boss's face on them, so the legend does too.
	var faces := {"boss": run.boss_icon()}
	for step_ahead in run.map:
		if step_ahead.has("rivals"):
			faces["rival"] = step_ahead["rivals"][0]
	for entry in [["fight", "Fight"], ["rival", "Rival"], ["elite", "Elite"], ["shop", "Shop"], ["event", "Event"],
			["rest", "Rest"], ["boss", "Boss"]]:
		var pair := HBoxContainer.new()
		pair.add_theme_constant_override("separation", 6)
		var icon := Button.new()
		icon.set_script(MapIconScript)
		icon.portrait = String(faces.get(entry[0], ""))
		icon.setup("fight" if entry[0] == "rival" else entry[0], "ahead", 24 if icon.portrait != "" else 20, "", true)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pair.add_child(icon)
		var label := Label.new()
		label.text = entry[1]
		label.add_theme_font_size_override("font_size", main.layout.text_px(16))
		label.add_theme_color_override("font_color", Color(0.75, 0.75, 0.82))
		pair.add_child(label)
		map_legend.add_child(pair)
	var room := main.get_viewport_rect().size.y - (MAP_CHROME_COMPACT if compact else MAP_CHROME)
	var step := clampf(room / run.map.size(), MAP_STEP_MIN, MAP_STEP_MAX)
	map_road.setup(run, _choosing, int(minf(step - 18, 60)), step, main.layout.text_px(16))

# You picked stop `index` at the fork.
func _on_map_node_pressed(index: int) -> void:
	if not _choosing or run == null:
		return
	_choosing = false
	map_overlay.visible = false
	_enter_node(run.choose_node(index))

# Arrive at a stop: open its screen, or start its fight.
func _enter_node(node: Dictionary) -> void:
	match String(node.get("type", "")):
		"elite":
			_start_run_round()
		"shop":
			_open_shop()
		"event":
			_open_event(String(node["event"]))
		"rest":
			_open_rest()
		_:
			_start_run_round()

# ---- Shops, events, rests ----

# Put the stop screen up (or refresh it if it's already up) with a title,
# some text, and no options yet; options are added with _add_node_option.
func _open_node(kind: String, title: String, text: String, leave_text: String) -> void:
	_node_kind = kind
	node_dialog.title = title
	node_text.text = text
	node_dialog.ok_button_text = leave_text
	for child in node_options.get_children():
		node_options.remove_child(child)
		child.queue_free()

func _show_node() -> void:
	_node_open = true
	_save_run("node")
	if node_dialog.visible:
		main.layout.refit(node_dialog)
	else:
		main.layout.popup(node_dialog)

# One row on the stop screen: a picture if there is one, a headline, a line of
# detail, and a button.
func _add_node_option(headline: String, detail: String, button_text: String, enabled: bool, on_press: Callable, picture: Control = null) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var words_width := 340 if main.layout.compact else 480
	if picture != null:
		words_width -= 56
		picture.modulate.a = 1.0 if enabled else 0.45
		row.add_child(picture)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head := Label.new()
	head.text = headline
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.custom_minimum_size = Vector2(words_width, 0)
	head.add_theme_font_size_override("font_size", main.layout.text_px(18))
	head.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35) if enabled else Color(0.55, 0.55, 0.6))
	words.add_child(head)
	if detail != "":
		var body := Label.new()
		body.text = detail
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.custom_minimum_size = Vector2(words_width, 0)
		body.add_theme_font_size_override("font_size", main.layout.text_px(16))
		body.add_theme_color_override("font_color", Color(0.75, 0.75, 0.8))
		words.add_child(body)
	row.add_child(words)
	var b := Button.new()
	b.text = button_text
	b.custom_minimum_size = Vector2(96, 34)
	b.disabled = not enabled
	b.pressed.connect(on_press)
	row.add_child(b)
	node_options.add_child(row)

func _open_shop() -> void:
	_node_done = false
	_open_node("shop", "Shop", Lang.t("You have %d coins. Everything's one of a kind.", run.coins), "Leave")
	var next := _next_fight_spec()
	for i in range(run.shop.size()):
		var slot: Dictionary = run.shop[i]
		var sold := bool(slot["sold"])
		var price := int(slot["price"])
		_add_node_option(RunState.reward_title(slot["reward"]), run.reward_text(slot["reward"], next),
			"Sold" if sold else Lang.t("Buy: %d", price), not sold and run.coins >= price, _on_buy.bind(i),
			_reward_picture(slot["reward"], 44))
	_show_node()

func _on_buy(index: int) -> void:
	if run == null or not run.buy(index):
		return
	update_run_ui()
	_open_shop()

func _open_event(id: String) -> void:
	_event_id = id
	_node_done = false
	var event: Dictionary = RunState.EVENTS[id]
	_open_node("event", String(event["title"]), String(event["text"]), "Leave")
	var choices: Array = event["choices"]
	for c in range(choices.size()):
		_add_node_option(String(choices[c]), "", "Choose", run.event_choice_open(id, c), _on_event_choice.bind(c))
	_show_node()

func _on_event_choice(choice: int) -> void:
	if _node_done or run == null:
		return
	_node_done = true
	var outcome := run.resolve_event(_event_id, choice)
	_open_node("event", node_dialog.title, outcome, "Continue")
	update_run_ui()
	_show_node()

func _open_rest() -> void:
	_node_done = false
	_open_node("rest", "Rest", Lang.t("A quiet spot to catch your breath (♥ %d/%d).", [run.hearts, run.max_hearts]), "Leave")
	for option in run.rest_options():
		_add_node_option(String(option["label"]), "", "Choose", true, _on_rest_choice.bind(option),
			_reward_picture({"type": "heart"} if option["action"] == "heal" else {"type": "upgrade", "kind": option["kind"]}, 44))
	_show_node()

func _on_rest_choice(option: Dictionary) -> void:
	if _node_done or run == null:
		return
	_node_done = true
	var outcome := run.take_rest(option)
	_open_node("rest", "Rest", outcome, "Continue")
	update_run_ui()
	_show_node()

# The stop screen was left: on to the next fight.
func _on_node_left() -> void:
	if not _node_open or run == null:
		return
	_node_open = false
	if node_dialog.visible:
		node_dialog.hide()
	run.finish_node()
	_start_run_round()

# ---- Relics and items ----

# True when `player` has relic `id`: in a run they're yours (X's), and in free
# play the ones switched on work for both sides.
func _player_relic(player: int, id: String) -> bool:
	if run == null:
		return main.powers.has(id)
	return player == RunState.PLAYER and run.has_relic(id)

# The items `player` holds, id -> how many. In a run only you have any.
func _items_of(player: int) -> Dictionary:
	if run == null:
		return _free_items.get(player, {})
	return run.items if player == RunState.PLAYER else {}

func _item_count(id: String) -> int:
	return int(_items_of(main.current_player).get(id, 0))

# Use up one of the current player's `id`. False if they have none.
func _spend_item(id: String) -> bool:
	if run != null:
		return run.use_item(id)
	var held := _items_of(main.current_player)
	var n := int(held.get(id, 0))
	if n > 1:
		held[id] = n - 1
	else:
		held.erase(id)
	return n > 0

# The side that isn't on move: whose marks an Eraser or Convert takes.
func _them() -> int:
	return 3 - main.current_player

# Whose items the item bar shows: yours against the computer or online, and
# whoever's turn it is when two people share the screen.
func _bar_player() -> int:
	if main.multiplayer_enabled:
		return main.my_side if main.my_side != 0 else main.current_player
	return main.current_player if main.ai_level == Main.Opponent.HUMAN and run == null else 3 - main.ai_side

# True when the person at this screen is on move, and so can use an item.
func _can_use_items() -> bool:
	if main.game_over or main._is_ai_turn():
		return false
	if main.multiplayer_enabled:
		return main.current_player == main.my_side and not main.mp_paused
	return true

# What power `id` does, worded for a game between any two players.
static func power_text(id: String) -> String:
	var info: Dictionary = RunState.ITEMS[id] if RunState.ITEMS.has(id) else RunState.RELICS[id]
	return String(info["text"]).replace("the computer's", "your opponent's")

# What's left of the free-play powers, for an online game's snapshot or Undo, and
# putting it back from one that came by way of JSON.
func power_state() -> Dictionary:
	return {
		"items": [_free_items[1], _free_items[2]],
		"anchored": [_anchored.has(1), _anchored.has(2)],
		"extra": _extra_placements,
		"strike": _strike_due,
	}

func restore_power_state(raw: Variant) -> void:
	if not raw is Dictionary:
		return
	var items: Variant = raw.get("items")
	var anchored: Variant = raw.get("anchored")
	if not items is Array or items.size() != 2 or not anchored is Array or anchored.size() != 2:
		return
	_anchored = {}
	for player in [1, 2]:
		var held: Dictionary = {}
		if items[player - 1] is Dictionary:
			for id in RunState.ITEMS:
				var n := int(items[player - 1].get(id, 0))
				if n > 0:
					held[id] = n
		_free_items[player] = held
		if anchored[player - 1]:
			_anchored[player] = true
	_extra_placements = maxi(0, int(raw.get("extra", 0)))
	_strike_due = bool(raw.get("strike", false))
	_ai_plan = -1

# Whether item `id` would do anything right now.
func _item_usable(id: String) -> bool:
	match id:
		"eraser", "convert":
			return main.board.has(_them())
		"rotate":
			return main.grid_cols == main.grid_rows
		"pin":
			for i in range(main.board.size()):
				if _takes_aim(id, i):
					return true
			return false
		"swap":
			return main.board.has(1) and main.board.has(2)
		"nudge":
			return main.board.has(1) or main.board.has(2)
	return true

# Whose marks item `id` is aimed at: "theirs", "mine", "swap" or "cell".
func _aim_of(id: String) -> String:
	return String(RunState.ITEMS[id].get("aim", "theirs"))

# True when aimed item `id` would take a click on `index` right now: one of
# the other side's marks you can see, or for Pin one of your marks on plain ground. Swap
# wants one of your marks first, then one of theirs; Nudge takes any cell that
# can hold a mark.
func _takes_aim(id: String, index: int) -> bool:
	var piece := int(main.board[index])
	var aim := _aim_of(id)
	if aim == "cell":
		return GameLogic.is_open(main.tiles, index)
	if aim == "mine":
		return piece == main.current_player and GameLogic.tile_at(main.tiles, index) == ""
	if aim == "swap" and _swap_from < 0:
		return piece == main.current_player
	return piece == _them() and not main.cells[index].fogged

# What the status line asks for while an item is aimed.
func _aim_prompt() -> String:
	match _aim_of(_targeting_item):
		"mine":
			return "pick one of your marks"
		"swap":
			if _swap_from >= 0:
				return Lang.t("pick one of %s's marks to trade with", ("X" if _them() == 1 else "O"))
			return "pick one of your marks to trade"
		"cell":
			if _nudge_cell >= 0:
				return "now press an arrow"
			return "pick a cell to slide its row or column"
	return Lang.t("pick one of %s's marks", ("X" if _them() == 1 else "O"))

# Outline the cells the aimed item takes a click on, in the color of whose
# mark it is, and switch every other cell off. Swap's first pick stays lit,
# and clicking it again takes it back. Nudge takes a click anywhere, so
# rather than outline everything it lights up the row and column through
# its pick: the lines an arrow can now slide.
func _show_targets() -> void:
	main._refresh_cells()
	main._refresh_bonus_icons()
	var nudging := _aim_of(_targeting_item) == "cell"
	for i in range(main.cells.size()):
		var target := _takes_aim(_targeting_item, i) or i == _swap_from
		main.cells[i].disabled = not target
		if not target:
			continue
		if not nudging:
			main.cells[i].set_target(true, int(main.board[i]))
		elif _nudge_cell >= 0 and (i / main.grid_cols == _nudge_cell / main.grid_cols
				or i % main.grid_cols == _nudge_cell % main.grid_cols):
			main.cells[i].set_target(true, main.current_player)

func _on_item_pressed(id: String) -> void:
	if not _can_use_items():
		return
	# Pressing the item you're aiming cancels it.
	if _targeting_item == id:
		_cancel_targeting()
		main._update_status()
		update_items_ui()
		return
	if _item_count(id) <= 0 or not _item_usable(id):
		return
	_cancel_targeting()
	if bool(RunState.ITEMS[id]["target"]):
		# Wait for a click on a mark the item can take; only those cells take
		# clicks, and they're outlined so they stand out.
		_targeting_item = id
		_show_targets()
		main._update_status()
		update_items_ui()
		return
	_play_item(id)

# The click that an aimed item (Eraser, Convert, Pin, Swap) was waiting for.
func _use_targeted_item(index: int) -> void:
	var id := _targeting_item
	if not _can_use_items():
		return
	# Swap's first pick, clicked again: take it back.
	if _aim_of(id) == "swap" and index == _swap_from:
		_swap_from = -1
		_show_targets()
		main._update_status()
		return
	# Anything the item can't take isn't a target (a mark hidden by fog
	# included); keep waiting.
	if not _takes_aim(id, index):
		return
	# Nudge: pick the cell (clicking it again takes it back), then wait for
	# an arrow; see take_shift.
	if _aim_of(id) == "cell":
		_nudge_cell = -1 if index == _nudge_cell else index
		_show_targets()
		main._update_status()
		main._update_shift_ui()
		return
	if _aim_of(id) == "swap" and _swap_from < 0:
		_swap_from = index
		_show_targets()
		main._update_status()
		return
	_play_item(id, index, _swap_from)

# Use up one of the current player's `id` and do what it does. `index` is the
# cell it's aimed at, `from` is Swap's first pick and `direction` Nudge's
# arrow. The turn carries on, but most items can complete shapes.
func _play_item(id: String, index: int = -1, from: int = -1, direction: String = "") -> void:
	_targeting_item = ""
	_swap_from = -1
	_nudge_cell = -1
	if _item_count(id) > 0:
		main.remember_position()
	if not _spend_item(id):
		main._refresh_cells()
		main._refresh_bonus_icons()
		main._update_shift_ui()
		return
	if main.multiplayer_enabled and not main.applying_remote:
		Multiplayer.send({"t": "item", "id": id, "i": index, "from": from, "d": direction, "g": main.mp_game})
	var me: int = main.current_player
	var before: Array = main.board.duplicate()
	match id:
		"double_move":
			_extra_placements += 1
			main._update_status()
			update_items_ui()
			main._save_online_game()
			save_board()
			return
		"rotate":
			main.board = GameLogic.rotate_board(main.board, main.grid_cols, main.tiles)
			var trips := BoardMotion.rotate_moves(before, main.grid_cols, main.tiles)
			main.carry_claims(BoardMotion.moved_cells(trips))
			main._refresh_cells()
			main.board_fx.play_rotate(before, trips, main.grid_cols)
		"nudge":
			_last_placement = -1
			main.slide_board(direction, false, index)
		"eraser":
			main.board[index] = 0
			main._refresh_cells()
			main.board_fx.play_erase(before, index)
		"convert":
			main.board[index] = me
			main._refresh_cells()
			main.board_fx.play_flip(before, index, _them(), me)
			main.placed_cell = index
		"swap":
			main.board[from] = _them()
			main.board[index] = me
			main.carry_claims({from: index, index: from})
			main._refresh_cells()
			main.board_fx.play_swap(before, from, index)
			main.placed_cell = index
		"pin":
			main._refresh_cells()
			_bolt(index)
	main._refresh_bonus_icons()
	# Not `by_shift` for a Nudge: Momentum gives back an arrow, and none was
	# spent.
	main._resolve_board(false)
	main._save_online_game()

# Where the computer means to put the first mark of a Double Move, or -1.
var _ai_plan := -1

# Have the computer use one of its free-play items, if one would help. It's
# still its turn afterwards, so it gets to think again: about another item, or
# its move. `pause` is as in AIPlayer.think_move.
func ai_use_item(state: Dictionary, pause: Callable) -> bool:
	# Half way through a double turn, just finish it.
	if run != null or _extra_placements > 0:
		return false
	var use := await AIPlayer.think_item(state, _items_of(main.current_player), main.ai_rng, pause)
	if use.is_empty():
		return false
	var id := String(use["id"])
	_ai_plan = int(use.get("then", -1))
	main._pending_notes.append(Lang.t("%s used %s", ["X" if main.current_player == 1 else "O", RunState.ITEMS[id]["name"]]))
	_play_item(id, int(use.get("index", -1)), int(use.get("from", -1)), String(use.get("dir", "")))
	# The others settle the board, which has the computer move again.
	if id == "double_move":
		main._maybe_schedule_ai()
	return true

# The first mark of the Double Move the computer has just used, or {}.
func ai_planned_move() -> Dictionary:
	var cell := _ai_plan
	_ai_plan = -1
	if cell < 0 or cell >= main.board.size() or int(main.board[cell]) != 0:
		return {}
	return {"type": "place", "index": cell}

# An item the other side of an online game has used, checked as if it were
# picked here: only what they hold, on a target it can take.
func play_remote_item(data: Dictionary) -> void:
	var id := str(data.get("id", ""))
	var index := int(data.get("i", -1))
	var from := int(data.get("from", -1))
	var direction := str(data.get("d", ""))
	if not RunState.ITEMS.has(id) or _item_count(id) <= 0 or not _item_usable(id):
		return
	if bool(RunState.ITEMS[id]["target"]):
		if index < 0 or index >= main.board.size():
			return
		if id == "swap":
			if from < 0 or from >= main.board.size() or int(main.board[from]) != main.current_player:
				return
			_swap_from = from
		var fits := _takes_aim(id, index)
		_swap_from = -1
		if not fits or (id == "nudge" and not GameLogic.SHIFT_DIRECTIONS.has(direction)):
			return
	_play_item(id, index, from, direction)

# Stop waiting for an item's target and put the board's clicks back to normal.
func _cancel_targeting() -> void:
	if _targeting_item == "":
		return
	var was_nudging := _nudge_cell >= 0
	_targeting_item = ""
	_swap_from = -1
	_nudge_cell = -1
	# The arrows were on for the Nudge; put them back as the turn has them.
	if was_nudging:
		main._update_shift_ui()
	if main.cells.size() == main.board.size():
		main._refresh_cells()
		main._refresh_bonus_icons()

# Escape: stop aiming, as pressing the item again does. False if none is.
func put_item_away() -> bool:
	if _targeting_item == "":
		return false
	_on_item_pressed(_targeting_item)
	return true

# Rebuild the item bar: one button per item held, usable on your turn. Main
# calls this whenever the arrows' state changes, since both follow the turn.
func update_items_ui() -> void:
	if items_row == null:
		return
	for child in items_row.get_children():
		items_row.remove_child(child)
		child.queue_free()
	# Once it has shown items the bar keeps its height for the round, even with
	# nothing left in it: hiding it then would shift the board mid-round.
	var player := _bar_player()
	var held := _items_of(player)
	_bar_kept = _bar_kept or run != null and not held.is_empty()
	var shown := _bar_kept if run != null else not main.powers.is_empty()
	if items_row.visible != shown and main.layout != null:
		main.layout.queue_fit()
	items_row.visible = shown
	var height := ScreenLayout.TOUCH_HEIGHT if main.layout != null and main.layout.compact else ITEM_BUTTON_HEIGHT
	items_row.custom_minimum_size = Vector2(0, height)
	var my_turn: bool = _can_use_items() and main.current_player == player
	for id in held:
		var info: Dictionary = RunState.ITEMS[id]
		var b := Button.new()
		b.text = Lang.t("%s ×%d", [info["name"], int(held[id])])
		if _targeting_item == id:
			b.text = Lang.t("Cancel %s", info["name"])
		RunIcon.put_on(b, id, 22)
		b.tooltip_text = String(info["text"]) if run != null else power_text(id)
		b.custom_minimum_size = Vector2(0, height)
		b.add_theme_font_size_override("font_size", main.layout.text_px(17))
		b.disabled = not my_turn or not _item_usable(id)
		b.pressed.connect(_on_item_pressed.bind(id))
		items_row.add_child(b)
	# The relics that are on in free play just work; say which they are.
	var always: Array = main.powers.keys().filter(func(id): return run == null and RunState.RELICS.has(id))
	if not always.is_empty():
		var label := Label.new()
		label.text = Lang.t("On: %s", Lang.list(always.map(func(id): return RunState.RELICS[id]["name"])))
		label.tooltip_text = "\n".join(always.map(func(id): return Lang.t("%s: %s", [RunState.RELICS[id]["name"], power_text(id)])))
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		label.custom_minimum_size.y = height
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", main.layout.text_px(16) if main.layout != null else 16)
		label.add_theme_color_override("font_color", RULE_COLORS["Relic"])
		items_row.add_child(label)

# The screen changed between the phone and desktop layouts: rebuild what's
# laid out in code.
func relayout() -> void:
	update_items_ui()
	if run == null:
		# The layout has resized its text, so lay it out again.
		_free_shown = ""
		update_free_shapes()
		return
	_keep_two_lines()
	if map_overlay.visible:
		_build_map()
	_update_shapes_panel()
	_fill_chips()
	if reward_dialog.visible:
		_show_rewards()
	if threat_dialog.visible:
		_show_threats()
	rules_dialog.hide()

# ---- The run bar ----

# The run bar and build readout: filled in during a run, hidden otherwise.
func update_run_ui() -> void:
	if run_row == null:
		return
	var active := run != null
	run_row.visible = active
	run_map_button.visible = active
	if main.layout != null:
		main.layout.sync_run()
	if not active:
		_update_rule_label()
	_update_shapes_panel()
	update_items_ui()
	if not active:
		return
	var spec: Dictionary = run.current_round()
	if run.in_elite:
		run_round_label.text = String(spec["name"])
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
	_fill_chips()

# On a phone the run bar is two lines between the corner buttons. A short
# title mustn't let it close up to one, or what's below goes under them.
func _keep_two_lines() -> void:
	var compact: bool = main.layout != null and main.layout.compact
	run_row.custom_minimum_size.y = 50 if compact else 0
	run_round_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	run_round_label.custom_minimum_size.x = 340 if compact and not run_portrait.visible else 0

# True while an item is waiting to be aimed at a square.
func is_aiming() -> bool:
	return _targeting_item != ""

# Show the readout and what each side scores, or not: as the player last chose,
# or if they haven't, the readout only when there's `room`.
func show_info(room: bool) -> void:
	var choice := profile.run_info
	run_build.visible = run != null and (choice == "show" or choice == "" and room)
	shapes_panel.visible = choice != "hide" if run != null else room
	info_button.text = "Hide info" if run_build.visible else "Show info"

func _on_info_pressed() -> void:
	profile.run_info = "hide" if run_build.visible else "show"
	profile.save()
	show_info(true)
	main.layout.queue_fit()

# ---- What's in force this round ----

const RULE_COLORS := {
	"Rival": Color(0.95, 0.6, 0.9),
	"Boss rule": Color(0.95, 0.6, 0.9),
	"Relic": Color(1.0, 0.85, 0.35),
	"Curse": Color(1.0, 0.45, 0.5),
	"Tile": Color(0.78, 0.78, 0.86),
	"Character": Color(0.4, 0.8, 1.0),
}

# Everything bending the rules right now, as {"group", "name", "text", "icon"}:
# the rival, boss rule, relics, curses, who you are, and each kind of tile on the board. Gaps
# are left out: they're just the board's shape.
func rule_entries() -> Array:
	var out: Array = []
	if run == null:
		return out
	if rival != "":
		out.append(_rule_entry("Rival", rival, RunState.RIVALS[rival]))
	if boss_rule != "":
		out.append(_rule_entry("Boss rule", boss_rule, RunState.BOSS_RULES[boss_rule]))
	for id in run.relics:
		out.append(_rule_entry("Relic", id, RunState.RELICS[id]))
	for id in run.curses:
		out.append(_rule_entry("Curse", id, RunState.CURSES[id]))
	if run.character != "novice":
		out.append(_rule_entry("Character", run.character, RunState.CHARACTERS[run.character]))
	out.append_array(_tile_entries())
	return out

# One entry for each kind of tile on the board.
func _tile_entries() -> Array:
	var out: Array = []
	var seen: Array = []
	for t in main.tiles:
		var kind := String(t)
		if kind != "" and kind != GameLogic.TILE_VOID and not seen.has(kind):
			seen.append(kind)
			out.append({"group": "Tile", "name": GameLogic.TILE_NAMES[kind], "text": GameLogic.TILE_TEXT[kind]})
	return out

func _rule_entry(group: String, id: String, info: Dictionary) -> Dictionary:
	return {"group": group, "name": info["name"], "text": info["text"], "icon": id}

# One small button per rule in force: hover it or press it to see what it does.
func _fill_chips() -> void:
	if run_chips == null:
		return
	_clear(run_chips)
	for entry in rule_entries():
		var chip := _make_chip(entry)
		chip.pressed.connect(_show_rule.bind(entry))
		run_chips.add_child(chip)

func _make_chip(entry: Dictionary) -> Button:
	var color: Color = RULE_COLORS[entry["group"]]
	var chip := Button.new()
	chip.text = entry["name"]
	chip.tooltip_text = Lang.t("%s: %s", [entry["group"], entry["text"]])
	if entry.has("icon"):
		RunIcon.put_on(chip, entry["icon"], 24)
	chip.focus_mode = Control.FOCUS_NONE
	chip.add_theme_font_size_override("font_size", main.layout.text_px(16) if main.layout != null else 16)
	for state in ["font_color", "font_hover_color", "font_pressed_color"]:
		chip.add_theme_color_override(state, color)
	for state in ["normal", "hover", "pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(color, 0.22 if state != "normal" else 0.08)
		style.border_color = Color(color, 0.6)
		style.set_border_width_all(1)
		style.set_corner_radius_all(8)
		style.set_content_margin_all(5)
		style.content_margin_left = 10
		style.content_margin_right = 10
		chip.add_theme_stylebox_override(state, style)
	return chip

func _clear(box: Container) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()

# Just the one rule, from its chip.
func _show_rule(entry: Dictionary) -> void:
	_clear(rules_box)
	rules_dialog.title = Lang.t("%s: %s", [entry["group"], entry["name"]])
	if entry.has("icon"):
		rules_box.add_child(RunIcon.make(entry["icon"], 88))
	_add_rules_text(entry["text"], 19)
	main.layout.popup(rules_dialog)

# Everything about the round: how it's won, what each side scores, and what
# every rule in force does.
func _show_rules() -> void:
	if run == null:
		_show_free_rules()
		return
	_clear(rules_box)
	rules_dialog.title = "Rules this round"
	var spec: Dictionary = run.current_round()
	var goal := "The first shape completed wins." if boss_rule == "sudden_death" else Lang.t("%s.", RunState.target_text(spec))
	_add_rules_text(Lang.t("%s A line is %d in a row.", [goal, main.win_length]), 18)
	for side in [
			["You score", run.player_shape_config(spec), false],
			["The computer scores", run.computer_shape_config(spec), true]]:
		_add_rules_text(side[0], 19, Main.CellScript.color_o if side[2] else Main.CellScript.color_x)
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 18)
		flow.add_theme_constant_override("v_separation", 8)
		rules_box.add_child(flow)
		_fill_shapes(flow, _shape_points(side[1]), 36, 17, side[2])
	_add_paid_shapes()
	for entry in rule_entries():
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 12)
		rules_box.add_child(line)
		if entry.has("icon"):
			line.add_child(RunIcon.make(entry["icon"], 44))
		var pair := VBoxContainer.new()
		pair.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pair.add_theme_constant_override("separation", 0)
		line.add_child(pair)
		_add_rules_text(Lang.t("%s: %s", [entry["group"], entry["name"]]), 18, RULE_COLORS[entry["group"]], pair)
		_add_rules_text(entry["text"], 17, Color.WHITE, pair)
	_add_rules_text(run_seed_label.text, 16, Color(0.74, 0.74, 0.82))
	main.layout.popup(rules_dialog)

const NOTAKTO_RULES := "Both players place X, on any live board. Three in a row kills a board, and nobody can play there again. Whoever kills the last board loses."
const NOTAKTO_ARROW_RULES := " An arrow slides the marks on every live board one step. Marks pushed off a board are gone, and dead boards stay as they are."

# The same for a free-play game: how it's won, its shapes by name, and what its
# tiles and always-on powers do.
func _show_free_rules() -> void:
	_clear(rules_box)
	rules_dialog.title = "Rules of this game"
	var scored: bool = main.win_mode == Main.WinMode.POINTS
	_add_rules_text(Lang.t(NOTAKTO_RULES) + (Lang.t(NOTAKTO_ARROW_RULES) if main.has_arrows() else "") if main.is_notakto()
		else Lang.t("First to %d points wins. Both players score these:", main.points_target) if scored
		else "The first player to make any of these wins:", 18)
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 18)
	flow.add_theme_constant_override("v_separation", 8)
	rules_box.add_child(flow)
	var points := _free_points()
	_fill_shapes(flow, points, 36, 17, false)
	_name_free_shapes(flow, points, scored, true)
	_add_paid_shapes()
	var entries := _tile_entries()
	for id in main.powers:
		if RunState.RELICS.has(id):
			entries.append({"group": "Relic", "name": RunState.RELICS[id]["name"], "text": power_text(id)})
	for entry in entries:
		var pair := VBoxContainer.new()
		pair.add_theme_constant_override("separation", 0)
		rules_box.add_child(pair)
		_add_rules_text(entry["name"], 18, RULE_COLORS[entry["group"]], pair)
		_add_rules_text(entry["text"], 17, Color.WHITE, pair)
	main.layout.popup(rules_dialog)

# In Rules: each shape that has paid this round, on a little board where it was
# made.
func _add_paid_shapes() -> void:
	if main.win_mode != Main.WinMode.POINTS:
		return
	for player in [1, 2]:
		var paid: Array = main.paid_shapes.filter(func(shape): return int(shape["player"]) == player)
		if paid.is_empty():
			continue
		_add_rules_text(Lang.t("%s: %d points so far, from", [main.player_name(player), main.round_points[player]]), 18,
			Main.CellScript.color_x if player == 1 else Main.CellScript.color_o)
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 18)
		flow.add_theme_constant_override("v_separation", 8)
		rules_box.add_child(flow)
		for shape in paid:
			var entry := HBoxContainer.new()
			entry.add_theme_constant_override("separation", 8)
			var board := Control.new()
			board.set_script(PatternIconScript)
			board.custom_minimum_size = Vector2(60, 60)
			board.for_cpu = player == 2
			entry.add_child(board)
			board.setup(main.grid_cols, main.grid_rows, shape["at"])
			var label := Label.new()
			label.text = Lang.t("%s\n+%d", [shape["name"], shape["points"]])
			label.add_theme_font_size_override("font_size", main.layout.text_px(16))
			entry.add_child(label)
			flow.add_child(entry)

const HELP := [
	["The goal", "Take turns placing marks. Make a shape that counts, such as three in a row, to win or to score its points. New Game sets which shapes count, and whether the first one wins or you play to a points target. Against the computer you can play either side, and you choose who goes first."],
	["Arrows", "Instead of placing, press an arrow beside the board to push every piece one step that way. Pieces pushed off the edge are gone. You only get a few, and an arrow usually takes your turn."],
	["★ squares", "Place on one to earn an extra arrow."],
	["Scoring again", "In a points game, a shape needs at least one mark that hasn't already scored that kind of shape. Sliding a finished shape along earns nothing. Point at a square or an arrow (on a touch screen, hold a finger on it) to see what it would score: what pays lights up with its points, and what doesn't turns grey and says why."],
	["Undo", "The curved arrow in the top right corner takes back your last move, along with the computer's reply. It's not there in runs or online."],
	["Special tiles", "Some boards have walls, pits, ice and more. More options in New Game lists what each one does."],
	["Notakto", "A game of its own, among the presets in New Game: both players place X, three in a row kills a board, and whoever kills the last board loses."],
	["Bonus powers", "Items such as Swap and Eraser are used on your turn, before you place. Press one above or beside the board, then pick its target. Powers that are always on just work."],
	["Runs", "Start Run is a climb against the computer. Win rounds to earn coins and rewards, choose your road on the map, and make your hearts last to the boss. Your run is saved as you play, so you can close the game and continue later."],
	["Settings", "The gear button has the sound, the speed of the animations and the computer, and high-contrast colors."],
	["Keyboard", "Arrow keys move around the board and Enter places a mark. Go past the edge to reach the arrow there, or hold Shift and press an arrow key to push the board right away. Ctrl+Z or U is undo, 1 to 9 use items, N is New Game, B makes the board bigger, M is the run's map, S is Settings and H is this help. Tab reaches the other buttons."],
	["Gamepad", "The D-pad or left stick moves around the board, and A places a mark. Push the right stick to push the board. X is undo, Y goes through your items, B puts one away, LB and RB reach the other buttons, Start is New Game and Back is the run's map."],
	["Online", "Open Online play, host a game and send the link to a friend."],
]

# The ? button: how the game works, in short.
func show_help() -> void:
	_clear(rules_box)
	rules_dialog.title = "How to play"
	if main.tutorial.can_start():
		var play := Button.new()
		play.name = "TutorialButton"
		play.text = "Play the tutorial"
		play.custom_minimum_size.y = ScreenLayout.TOUCH_HEIGHT
		play.pressed.connect(func():
			rules_dialog.hide()
			main.tutorial.start())
		rules_box.add_child(play)
	for part in HELP:
		if part[0] == "Keyboard" and main.layout.compact:
			continue
		if part[0] == "Gamepad" and main.layout.compact and Input.get_connected_joypads().is_empty():
			continue
		var pair := VBoxContainer.new()
		pair.add_theme_constant_override("separation", 0)
		rules_box.add_child(pair)
		_add_rules_text(part[0], 19, Main.CellScript.color_x, pair)
		_add_rules_text(part[1], 17, Color.WHITE, pair)
	main.layout.popup(rules_dialog)

func _add_rules_text(text: String, px: int, color: Color = Color.WHITE, into: Container = rules_box) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 460 if main.layout.compact else 560
	if into != rules_box:
		# Beside its picture.
		label.custom_minimum_size.x -= 56
	label.add_theme_font_size_override("font_size", main.layout.text_px(px))
	label.add_theme_color_override("font_color", color)
	into.add_child(label)

# ---- What each side scores ----

func _update_shapes_panel() -> void:
	if run != null:
		var spec: Dictionary = run.current_round()
		var yours := _shape_points(run.player_shape_config(spec))
		var theirs := _shape_points(run.computer_shape_config(spec))
		_set_shapes_caption("You", Main.CellScript.color_x)
		cpu_shapes.get_parent().visible = true
		_free_shown = ""
		_lay_out_shapes(func(icon_px: int, text_px: int):
			_fill_shapes(you_shapes, yours, icon_px, text_px, false, false)
			_fill_shapes(cpu_shapes, theirs, icon_px, text_px, true, false))
	else:
		update_free_shapes()
	show_info(main.layout == null or not main.layout.build_folded)

# What the panel shows for the free-play game, so it's only redone on a change.
var _free_shown := ""
# With no more shapes than this, there's room for their names.
const FREE_NAMES_MAX := 3
# The sizes the panel's shapes can be drawn at, largest first, as [diagram,
# text, space between shapes, whether there's a caption]. It takes the first
# that gets everything on one line. The largest is for a wide screen, and the
# smallest are for a phone: a side panel has height to spare for a second line.
const SHAPE_SIZES := [[30, 17, 12, true], [26, 17, 10, true], [24, 15, 8, true], [22, 14, 6, true],
	[22, 13, 6, false], [20, 13, 4, false]]
# Between your shapes and the computer's when they share a line.
const SIDES_GAP := 18
const CAPTION_WIDTH := 42

# The same panel in free play: one row, since both sides score the same shapes.
# When the first shape made wins, what they're worth makes no difference, so
# it gives their names instead.
func update_free_shapes() -> void:
	if run != null or shapes_panel == null:
		return
	var points := _free_points()
	var compact: bool = main.layout != null and main.layout.compact
	var shown := str([points, main.win_mode, main.win_length, compact])
	if shown == _free_shown:
		return
	_free_shown = shown
	_set_shapes_caption("Avoid" if main.is_notakto() else "Shapes", Color(0.75, 0.75, 0.82))
	cpu_shapes.get_parent().visible = false
	var scored: bool = main.win_mode == Main.WinMode.POINTS
	_lay_out_shapes(func(icon_px: int, text_px: int):
		_fill_shapes(you_shapes, points, icon_px, text_px, false, false)
		_name_free_shapes(you_shapes, points, scored, not scored and points.size() <= FREE_NAMES_MAX))
	if main.layout != null:
		main.layout.queue_fit()

# Draw the panel's shapes with `fill` (which takes the diagrams' size and the
# text's), as large as gets them all on one line, a run's two sides next to each
# other. When even the smallest doesn't, each side has a line of its own, and one
# too long for that wraps.
func _lay_out_shapes(fill: Callable) -> void:
	var compact: bool = main.layout != null and main.layout.compact
	var style := shapes_panel.get_theme_stylebox("panel")
	style.set_content_margin_all(4 if compact else 8)
	var room: float = (ScreenLayout.COMPACT_SIZE.x - 2 * ScreenLayout.MARGIN if compact else ScreenLayout.SIDE_WIDTH) \
		- style.get_minimum_size().x
	var sides: BoxContainer = you_shapes.get_parent().get_parent()
	var flows := [you_shapes, cpu_shapes].filter(func(flow): return flow.get_parent().visible)
	var sizes := SHAPE_SIZES.slice(1) if compact else SHAPE_SIZES.slice(0, 4)
	for apart in [false, true] if flows.size() > 1 else [false]:
		sides.vertical = apart
		sides.add_theme_constant_override("separation", 4 if apart else SIDES_GAP)
		for size in sizes:
			var widths := _size_shapes(fill, size, flows, apart)
			var longest: float = widths.max() if apart else widths.reduce(func(a, b): return a + b) + SIDES_GAP * (flows.size() - 1)
			if longest <= room:
				_center_shapes(flows, room, apart)
				return
	sides.vertical = true
	_size_shapes(fill, sizes[-1], flows, true)
	_center_shapes(flows, room, true)

# Draw the shapes at one of SHAPE_SIZES. Returns how wide each side then is on
# one line, its caption included.
func _size_shapes(fill: Callable, size: Array, flows: Array, apart: bool) -> Array:
	fill.call(size[0], size[1])
	var widths: Array = []
	for flow in flows:
		flow.add_theme_constant_override("h_separation", size[2])
		var caption: Label = flow.get_parent().get_node("Caption")
		caption.visible = size[3]
		caption.custom_minimum_size.x = CAPTION_WIDTH if apart else 0
		var width: float = size[2] * maxi(0, flow.get_child_count() - 1)
		for entry in flow.get_children():
			width += entry.get_combined_minimum_size().x
		widths.append(width + _caption_width(flow))
	return widths

func _caption_width(flow: Control) -> float:
	var caption: Label = flow.get_parent().get_node("Caption")
	if not caption.visible:
		return 0.0
	return caption.get_combined_minimum_size().x + flow.get_parent().get_theme_constant("separation")

# Center the panel's lines, captions included. When the sides are on lines of
# their own (`apart`) both get the width the longer needs, so they still line up.
func _center_shapes(flows: Array, room: float, apart: bool) -> void:
	var needed: Array = []
	for flow in flows:
		# The longest line there will be, wrapping as the row does.
		var longest := 0.0
		var line := 0.0
		for entry in flow.get_children():
			var width: float = entry.get_combined_minimum_size().x
			var longer: float = line + flow.get_theme_constant("h_separation") + width if line > 0.0 else width
			line = longer if longer <= room - _caption_width(flow) else width
			longest = maxf(longest, line)
		needed.append(ceilf(longest))
	for i in range(flows.size()):
		flows[i].get_parent().alignment = BoxContainer.ALIGNMENT_CENTER
		flows[i].size_flags_horizontal = Control.SIZE_FILL
		flows[i].custom_minimum_size.x = needed.max() if apart else needed[i]
	(you_shapes.get_parent().get_parent() as BoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER

# Put free play's words on the shapes _fill_shapes has laid out in `into`: what
# each pays if that counts (`scored`), and its name if there's room (`names`).
func _name_free_shapes(into: Container, points: Dictionary, scored: bool, names: bool) -> void:
	var kinds: Array = points.keys()
	for i in range(kinds.size()):
		var title := Lang.t("%d in a row", main.win_length) if kinds[i] == GameLogic.KIND_LINE \
			else Lang.t(GameLogic.KIND_NAMES[kinds[i]])
		var worth := "+%d" % int(points[kinds[i]]) if scored else ""
		var entry := into.get_child(i)
		entry.tooltip_text = "%s %s" % [title, worth] if scored else title
		var label: Label = entry.get_child(1)
		label.text = ("%s %s" % [title if names else "", worth]).strip_edges()
		label.visible = label.text != ""

# The shapes that count in the free-play game and can be made on its board.
func _free_points() -> Dictionary:
	var on: Dictionary = {}
	for pattern in main.win_patterns:
		var kind := String(pattern["kind"])
		if not on.has(kind) and main.pattern_config.has(kind):
			on[kind] = main.pattern_config[kind]
	return _shape_points(on)

func _set_shapes_caption(text: String, color: Color) -> void:
	var caption: Label = you_shapes.get_parent().get_node("Caption")
	caption.text = text
	caption.visible = true
	caption.add_theme_color_override("font_color", color)

# A side's shape config as kind -> points, always in the same order, so your
# shapes and the computer's are easy to compare.
func _shape_points(config: Dictionary) -> Dictionary:
	var points: Dictionary = {}
	for kind in Main.PATTERN_DIAGRAMS:
		if config.has(kind):
			points[kind] = int(config[kind]["points"])
	return points

func _on_shapes_panel_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_show_rules()

# One diagram, name and value per shape in `shapes` (kind -> points), in the
# computer's color or yours. Without `names` there's just the diagram and
# value; `notes` adds a line under each saying whose shape it is.
func _fill_shapes(into: Container, shapes: Dictionary, icon_px: int, text_size: int, cpu: bool, names: bool = true, notes: bool = false) -> void:
	for child in into.get_children():
		into.remove_child(child)
		child.queue_free()
	var copied: String = run.copied_shape(run.current_round()) if run != null else ""
	for kind in shapes:
		var entry := HBoxContainer.new()
		entry.add_theme_constant_override("separation", 8 if names else 5)
		entry.tooltip_text = Lang.t("%s: %d", [GameLogic.KIND_NAMES[kind], int(shapes[kind])])
		var icon := Control.new()
		icon.set_script(PatternIconScript)
		icon.custom_minimum_size = Vector2(icon_px, icon_px)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.for_cpu = cpu
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		entry.add_child(icon)
		icon.setup(3, 3, Main.PATTERN_DIAGRAMS[kind])
		var label := Label.new()
		label.text = Lang.t("%s +%d", [GameLogic.KIND_NAMES[kind], int(shapes[kind])]) if names else "+%d" % int(shapes[kind])
		if notes:
			label.text += Lang.t("\nCopied from you") if kind == copied else Lang.t("\nOnly the computer")
		label.add_theme_font_size_override("font_size", main.layout.text_px(text_size) if main.layout != null else text_size)
		entry.add_child(label)
		into.add_child(entry)

# The announcement as a round starts: the computer's extra ways to score, and
# its rival's twist or the boss rule. Nothing to say when it has none.
func _show_threats() -> void:
	var spec: Dictionary = run.current_round()
	var extra: Dictionary = run.computer_extra_shapes(spec)
	var twists: Array = rule_entries().filter(func(entry): return entry["group"] in ["Rival", "Boss rule"])
	if extra.is_empty() and twists.is_empty() and RunState.computer_target(spec) == int(spec["target"]):
		return
	threat_dialog.title = String(spec["name"]) if run.in_elite else Lang.t("Round %d: %s", [run.round_number(), spec["name"]])
	var goal := "Sudden Death: the first shape completed wins!" if boss_rule == "sudden_death" \
		else Lang.t("%s.", RunState.target_text(spec))
	if not extra.is_empty():
		goal = Lang.t("Watch out! The computer has %s to score this round.\n%s", [
			"an extra way" if extra.size() == 1 else Lang.t("%d extra ways", extra.size()), goal])
	threat_dialog_text.text = goal
	# A long list goes two to a line on a phone, without the notes.
	var many := extra.size() > 2
	_fill_shapes(threat_dialog_shapes, extra, 52 if many else 72, 18, true, true, not many)
	threat_dialog_shapes.visible = not extra.is_empty()
	_show_portraits(spec, twists)
	var lines: Array = []
	for entry in twists:
		lines.append(Lang.t("%s: %s\n%s", [entry["group"], entry["name"], entry["text"]]))
	threat_dialog_rule.text = "\n\n".join(lines)
	threat_dialog_rule.visible = not lines.is_empty()
	main.layout.popup(threat_dialog)

# Who you're up against, at the top of the announcement: the rival, or the boss
# and the rule it brings.
func _show_portraits(spec: Dictionary, twists: Array) -> void:
	_clear(threat_portraits)
	if spec.has("icon"):
		threat_portraits.add_child(RunIcon.make(spec["icon"], 104))
	for entry in twists:
		threat_portraits.add_child(RunIcon.make(entry["icon"], 104 if entry["group"] == "Rival" else 60))
	threat_portraits.visible = threat_portraits.get_child_count() > 0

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
