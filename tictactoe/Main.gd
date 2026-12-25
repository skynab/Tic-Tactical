extends Control

# Generalized to an M x N (cols x rows) board with a configurable "k in a
# row" win length. Three grid modes are selectable from the UI:
#   - "3x3"  : 3x3 board, 3-in-a-row (classic).
#   - "4x4"  : 4x4 board, 4-in-a-row plus 2x2 squares and diamonds
#              (four matching marks surrounding a center cell).
#   - "MNK"  : user-chosen columns (M), rows (N), and line length (K).
#              Pure k-in-a-row (horizontal, vertical, or diagonal), matching
#              the m,n,k-game definition on Wikipedia.
#
# Those are what each mode *seeds*, not a fixed rule set. Win conditions are
# configurable shapes carrying point values — k-in-a-row, four corners, any N
# side squares, 2x2 squares, diamonds — built by GameLogic.build_patterns from
# `pattern_config`. Two round rules use them (see the WinMode enum): classic
# "first completed condition wins", or "first to N points wins", where each
# completed condition banks its points and play continues.
#
# Board is a flat array of length grid_cols * grid_rows, row-major.
# Cell index at column c, row r is `r * grid_cols + c`.
# 0 = empty, 1 = X, 2 = O.
const CellScript = preload("res://Cell.gd")

# Smallest window we'll shrink to when fitting the desktop. Below this the UI
# scales down to the point of being unusable, so it's better to let the window
# run off a truly tiny screen than to keep shrinking. Also used as the window's
# min_size so the user can't drag it smaller.
const MIN_WINDOW_SIZE := Vector2i(400, 500)

# Breathing space left around the window when shrinking it to fit the screen,
# on top of whatever the title bar and borders take.
const SCREEN_FIT_MARGIN := 24

# Use non-negative IDs so OptionButton.add_item(label, id) honors them.
# add_item treats id == -1 as "auto-assign based on item index", which
# silently breaks equality checks against get_selected_id().
enum GridMode { THREE = 3, FOUR = 4, MNK = 5 }

# "Arrow Bonus" mode — controls where (if anywhere) ★ bonus markers spawn
# at the start of each new game. OFF disables the feature entirely;
# CORNERS places a ★ on each of the four corner cells (the classic
# behavior); RANDOM gives every cell an independent 25% chance of being
# armed. Future modes (Center, Edges, …) slot in here.
enum BonusMode { OFF = 0, CORNERS = 1, RANDOM = 2 }

# How a round is decided.
#   FIRST  — classic: the first completed win condition ends the round
#            immediately, whatever it's worth.
#   POINTS — every completed win condition banks its point value and play
#            continues; the first player to reach `points_target` wins.
enum WinMode { FIRST = 0, POINTS = 1 }

var grid_cols := 3   # M
var grid_rows := 3   # N
var win_length := 3  # K
var grid_mode: int = GridMode.THREE
var board: Array = []
var current_player := 1
var game_over := false
var scores := {1: 0, 2: 0, "draw": 0}

# Per-player arrow-click budget. Each player gets `max_shifts` uses per game.
# Configured via the SpinBox in the UI. Applies on the next New Game.
var max_shifts := 3
var shifts_left := {1: 3, 2: 3}

# Scored win conditions for the current board, rebuilt whenever the board
# dimensions, win length, or the pattern config change. Each entry is a
# Dictionary from GameLogic.make_pattern — cells plus a point value.
var win_patterns: Array = []

# Which win conditions are in play and what each is worth. Mirrors the
# checkboxes + point spinboxes in the New Game dialog; consumed by
# GameLogic.build_patterns. Defaults reproduce the classic game: only
# k-in-a-row counts.
var pattern_config: Dictionary = {
	GameLogic.KIND_LINE: {"enabled": true, "points": 3},
	GameLogic.KIND_CORNERS: {"enabled": false, "points": 2},
	GameLogic.KIND_EDGES: {"enabled": false, "points": 1, "count": 3},
	GameLogic.KIND_SQUARE: {"enabled": false, "points": 2},
	GameLogic.KIND_DIAMOND: {"enabled": false, "points": 2},
}

# Round-decision rule and, for WinMode.POINTS, the score needed to take it.
var win_mode: int = WinMode.FIRST
var points_target := 5

# Points banked this round, and the set of pattern ids each player has
# already been paid for. Claiming is what stops a player from farming one
# shape by shifting pieces off it and back on — see
# GameLogic.collect_unclaimed. Both reset on New Game.
var round_points := {1: 0, 2: 0}
var claimed_patterns := {1: {}, 2: {}}

# Short note appended to the status line describing the most recent scoring
# event ("X +2 Four corners"). Cleared at the start of each resolution.
var last_score_note := ""

# "Arrow Bonus" feature: when enabled, a new game arms selected cells with
# a yellow ★ icon. The first time a player places a piece on one of those
# cells, they gain +1 to their arrow-use budget, and the bonus is consumed
# (icon disappears). `bonus_mode` picks which cells get armed (see the
# BonusMode enum above). Default is CORNERS (the classic behavior).
var bonus_mode: int = BonusMode.CORNERS
# Maps armed cell index -> true/false. true means the bonus is still available.
var bonus_armed: Dictionary = {}
# When non-null, the next _on_restart_pressed will use these indices to arm
# the ★ bonuses instead of computing them locally. This is how the Random
# bonus mode stays in sync over networked play: the host rolls the dice
# once, broadcasts the chosen indices, and the client applies them verbatim.
# Always cleared back to null after use so the next local New Game rolls
# fresh values.
var _remote_bonus_indices: Variant = null

# When true (default), pressing an arrow button also ends the current
# player's turn (like placing a piece). When false, only piece placement
# ends a turn; the current player can keep shifting until they run out of
# arrow uses or decide to place.
var arrows_end_turn := true

# ---- Computer opponent ----
# Who plays O. Opponent.HUMAN is hot-seat play; the others hand O to AIPlayer
# at that difficulty (the ids match AIPlayer.EASY / MEDIUM / HARD). Picked in
# the New Game dialog, and set per round during a run. Ignored in networked
# games, where O is always the remote player.
enum Opponent { HUMAN = 0, EASY = 1, MEDIUM = 2, HARD = 3 }
const AI_SIDE := 2
var ai_level: int = Opponent.HUMAN
# Seconds the computer "thinks" before moving, so its move doesn't land the
# same frame as yours. The tests set this to 0, which makes it reply
# synchronously.
var ai_move_delay := 0.45
# Bumped whenever a pending computer move should be dropped (New Game, a run
# starting or ending), so a timer from the old board can't move on the new one.
var _ai_token := 0
# True while the computer's own move is being applied, which is what lets it
# past the "not your turn" gate in _on_cell_pressed and _on_shift.
var _ai_acting := false
var opponent_option: OptionButton

# Every random roll that sets up a board (the Random ★ layout) comes from
# `rng`, and the computer's noise from `ai_rng`. Free play randomizes both. A
# run seeds them from the run seed, so the same seed sets up the same boards.
var rng := RandomNumberGenerator.new()
var ai_rng := RandomNumberGenerator.new()

# ---- Roguelike run ----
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
var run_row: HBoxContainer
var run_round_label: Label
var run_hearts_label: Label
var run_seed_label: Label
var run_button: Button
var run_start_dialog: ConfirmationDialog
var run_intro_label: Label
var run_seed_edit: LineEdit
var run_result_dialog: AcceptDialog
var run_abandon_dialog: ConfirmationDialog

# ---- Progress between runs ----
# Your saved profile: unlocks, difficulty tiers, bests (see Profile.gd).
var profile: Profile
var run_character_option: OptionButton
var run_character_text: Label
var run_tier_option: OptionButton
var run_tier_text: Label
var run_daily_check: CheckBox
var run_profile_label: Label
var run_unlocks_label: Label
# True once the current run's result has gone into the profile.
var _run_recorded := false

# ---- Run build: per-side shapes, relics, items, rewards ----
# During a run each side scores its own shapes: {1: config, 2: config}, each
# a GameLogic.build_patterns config. Empty in free play, where both sides
# share `pattern_config`.
var _round_shape_configs: Dictionary = {}
# Extra placements the player still has this turn, from First Strike or the
# Double Move item. Spent one per placement; dropped when the turn ends.
var _extra_placements := 0
# The item waiting for the player to pick one of O's marks, or "".
var _targeting_item := ""
# True while the reward screen is up, so taking or skipping happens once.
var _reward_open := false
var run_build: VBoxContainer
var run_you_label: Label
var run_cpu_label: Label
var run_relics_label: Label
var run_terrain_label: Label

# ---- Terrain (runs) ----
# The board's terrain tiles (GameLogic.TILE_*), one per cell, "" for plain
# ground. Empty in free play, which always has a plain board.
var tiles: Array = []
# The terrain the next New Game should lay down: set by a run for each of its
# rounds, empty otherwise.
var _round_tiles: Array = []
# Notes from things that happen outside scoring (a trap going off) that the
# next _resolve_board should add to the status line.
var _pending_notes: Array = []

# ---- Rivals and boss rules (runs) ----
# The current run round's rival (RunState.RIVALS id) and boss rule
# (RunState.BOSS_RULES id), "" when it has none.
var _rival := ""
var _boss_rule := ""
var run_rule_label: Label
# The Mirror: where you last placed a mark this turn, for it to answer.
var _last_placement := -1
# The Thief: steals it may still make this round.
var _steals_left := 0
# The Twins: placements they still have this turn after the one in hand,
# whether the next one is the turn's second (which lands at random), and how
# many turns they've had (the extra mark comes every other turn).
var _ai_extra := 0
var _twins_second := false
var _twins_turns := 0
# How much better (in AIPlayer score) the Mirror's own move has to be before
# it stops copying you: a couple of points' worth, so it still copies small
# stuff but deals with threats and takes wins.
const MIRROR_SLACK := 25.0
# Quake: turns until the board lurches, and which way it will go.
var _quake_countdown := 0
var _quake_dir := ""
var _quake_rng := RandomNumberGenerator.new()
# Closing In: turns until the next wall rises.
var _closing_countdown := 0
var _closing_rng := RandomNumberGenerator.new()
const DIRECTION_ARROWS := {"up": "▲", "down": "▼", "left": "◀", "right": "▶"}

# ---- The map, and its shops, events and rests (runs) ----
var map_overlay: Control
var map_hint: Label
var map_layers: VBoxContainer
var map_close_button: Button
var run_map_button: Button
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
var items_row: HBoxContainer
var reward_dialog: AcceptDialog
var reward_intro_label: Label
var reward_cards: HBoxContainer
const PatternIconScript = preload("res://PatternIcon.gd")

var cells: Array = []
var status_label: Label
var score_x: Label
var score_o: Label
var score_draw: Label
var shift_limit_spin: SpinBox
var shift_remaining_x: Label
var shift_remaining_o: Label
var shift_up_button: Button
var shift_down_button: Button
var shift_left_button: Button
var shift_right_button: Button
var grid_size_option: OptionButton
var grid_container: GridContainer
var bonus_option: OptionButton
var arrows_end_turn_checkbox: CheckBox
var points_row: HBoxContainer
var points_label_x: Label
var points_label_o: Label
var win_mode_option: OptionButton
var points_target_spin: SpinBox
var points_target_label: Label
var pattern_warn_label: Label
# Per-pattern-kind dialog controls, keyed by GameLogic.KIND_*. Each entry is
# {"check": CheckBox, "points": SpinBox, "icon": PatternIcon} plus, for the
# edges kind, "count".
var pattern_controls: Dictionary = {}

# Cells to light up in each win condition's little diagram. All drawn on a 3x3
# so the shapes sit side by side and compare directly — they illustrate the
# shape, not the live board size or K value.
const PATTERN_DIAGRAMS := {
	GameLogic.KIND_LINE: [0, 1, 2],        # a row (also stands for cols/diagonals)
	GameLogic.KIND_CORNERS: [0, 2, 6, 8],  # the four corners
	GameLogic.KIND_EDGES: [1, 3, 5],       # three of the four side squares
	GameLogic.KIND_SQUARE: [0, 1, 3, 4],   # a 2x2 block
	GameLogic.KIND_DIAMOND: [1, 3, 5, 7],  # the four cells around the center
	# The run's reward shapes, drawn on their cards.
	GameLogic.KIND_L: [0, 3, 6, 7],
	GameLogic.KIND_T: [0, 1, 2, 4],
	GameLogic.KIND_X: [0, 2, 4, 6, 8],
	GameLogic.KIND_RING: [0, 1, 2, 3, 5, 6, 7, 8],
}
var mnk_row: HBoxContainer
var mnk_m_spin: SpinBox
var mnk_n_spin: SpinBox
var mnk_k_spin: SpinBox
var turn_x_box: Panel
var turn_o_box: Panel
var turn_x_label: Label
var turn_o_label: Label
# "New Game Settings" popup that holds all game-config controls. Opened by
# the New Game button; its OK button ("Start Game") confirms the settings
# and starts a fresh game via _on_restart_pressed.
var config_dialog: ConfirmationDialog

# ---- Multiplayer (WebSocket relay) ----
# When `multiplayer_enabled` is true, input is gated by whose turn it is,
# and every user action is broadcast to the opponent via the Multiplayer
# autoload. `my_side` is the side this instance controls (1 = X, 2 = O).
# `applying_remote` is true while we're processing an inbound network
# message, which suppresses re-broadcasting the action we're applying.
var multiplayer_enabled := false
var is_net_host := false
var my_side := 0
var applying_remote := false

var mp_host_button: Button
var mp_join_button: Button
var mp_lobby_edit: LineEdit
var mp_copy_button: Button
var mp_leave_button: Button
var mp_status_label: Label

func _ready() -> void:
	_fit_window_to_screen()
	rng.randomize()
	ai_rng.randomize()

	status_label = $VBox/StatusLabel
	score_x = $VBox/ScoreContainer/ScoreX/ScoreValueX
	score_o = $VBox/ScoreContainer/ScoreO/ScoreValueO
	score_draw = $VBox/ScoreContainer/ScoreDraw/ScoreValueDraw

	grid_container = $VBox/GridRow/GridContainer

	# The New Game button opens the config dialog; pressing its OK button
	# ("Start Game") fires `confirmed`, which is what actually starts a
	# fresh game via _on_restart_pressed.
	$VBox/ButtonRow/RestartButton.pressed.connect(_on_new_game_pressed)
	$VBox/ButtonRow/ResetScoresButton.pressed.connect(_on_reset_scores_pressed)

	shift_up_button = $VBox/ShiftUpRow/ShiftUpButton
	shift_down_button = $VBox/ShiftDownRow/ShiftDownButton
	shift_left_button = $VBox/GridRow/ShiftLeftButton
	shift_right_button = $VBox/GridRow/ShiftRightButton
	shift_up_button.pressed.connect(_on_shift.bind("up"))
	shift_down_button.pressed.connect(_on_shift.bind("down"))
	shift_left_button.pressed.connect(_on_shift.bind("left"))
	shift_right_button.pressed.connect(_on_shift.bind("right"))

	# Config-dialog controls all live under ConfigDialog/ConfigBox in the scene.
	config_dialog = $ConfigDialog
	config_dialog.confirmed.connect(_on_restart_pressed)
	# If the user cancels (X button, Escape, or Cancel), re-sync the dialog's
	# controls to the currently-applied state so stray edits don't leak.
	config_dialog.canceled.connect(_sync_ui_to_applied_state)

	shift_limit_spin = $ConfigDialog/ConfigBox/ShiftLimitRow/ShiftLimitSpinBox
	shift_remaining_x = $VBox/ShiftRemainingRow/ShiftRemainingX
	shift_remaining_o = $VBox/ShiftRemainingRow/ShiftRemainingO
	max_shifts = int(shift_limit_spin.value)
	shifts_left = {1: max_shifts, 2: max_shifts}

	grid_size_option = $ConfigDialog/ConfigBox/GridSizeRow/GridSizeOption
	grid_size_option.clear()
	grid_size_option.add_item("3x3", GridMode.THREE)
	grid_size_option.add_item("4x4", GridMode.FOUR)
	grid_size_option.add_item("MNK (custom)", GridMode.MNK)
	# Default selection matches current grid_mode.
	grid_size_option.select(grid_size_option.get_item_index(grid_mode))
	grid_size_option.item_selected.connect(_on_grid_size_selected)

	mnk_row = $ConfigDialog/ConfigBox/MNKRow
	mnk_m_spin = $ConfigDialog/ConfigBox/MNKRow/MSpin
	mnk_n_spin = $ConfigDialog/ConfigBox/MNKRow/NSpin
	mnk_k_spin = $ConfigDialog/ConfigBox/MNKRow/KSpin
	_refresh_mnk_row_visibility()

	bonus_option = $ConfigDialog/ConfigBox/BonusRow/BonusOption
	bonus_option.clear()
	bonus_option.add_item("Off", BonusMode.OFF)
	bonus_option.add_item("Corners", BonusMode.CORNERS)
	bonus_option.add_item("Random", BonusMode.RANDOM)
	bonus_option.select(bonus_option.get_item_index(bonus_mode))

	arrows_end_turn_checkbox = $ConfigDialog/ConfigBox/ArrowsEndTurnRow/ArrowsEndTurnCheckBox
	arrows_end_turn_checkbox.button_pressed = arrows_end_turn

	opponent_option = $ConfigDialog/ConfigBox/OpponentRow/OpponentOption
	opponent_option.clear()
	opponent_option.add_item("Human (hot-seat)", Opponent.HUMAN)
	opponent_option.add_item("Computer: Easy", Opponent.EASY)
	opponent_option.add_item("Computer: Medium", Opponent.MEDIUM)
	opponent_option.add_item("Computer: Hard", Opponent.HARD)
	opponent_option.select(opponent_option.get_item_index(ai_level))

	points_row = $VBox/PointsRow
	points_label_x = $VBox/PointsRow/PointsX
	points_label_o = $VBox/PointsRow/PointsO

	# Win-condition / scoring controls.
	win_mode_option = $ConfigDialog/ConfigBox/WinRuleRow/WinModeOption
	win_mode_option.clear()
	win_mode_option.add_item("First win condition", WinMode.FIRST)
	win_mode_option.add_item("Points target", WinMode.POINTS)
	win_mode_option.select(win_mode_option.get_item_index(win_mode))
	win_mode_option.item_selected.connect(_on_win_mode_selected)
	points_target_label = $ConfigDialog/ConfigBox/WinRuleRow/PointsTargetLabel
	points_target_spin = $ConfigDialog/ConfigBox/WinRuleRow/PointsTargetSpinBox
	points_target_spin.value = float(points_target)
	pattern_warn_label = $ConfigDialog/ConfigBox/PatternWarnRow/PatternWarnLabel

	var grid := $ConfigDialog/ConfigBox/PatternGrid
	pattern_controls = {
		GameLogic.KIND_LINE: {
			"check": grid.get_node("LineCheck"),
			"points": grid.get_node("LinePointsSpin"),
			"icon": grid.get_node("LineIcon"),
		},
		GameLogic.KIND_CORNERS: {
			"check": grid.get_node("CornersCheck"),
			"points": grid.get_node("CornersPointsSpin"),
			"icon": grid.get_node("CornersIcon"),
		},
		GameLogic.KIND_EDGES: {
			"check": grid.get_node("EdgesCheck"),
			"points": grid.get_node("EdgesPointsSpin"),
			"count": grid.get_node("EdgesExtra/EdgeCountSpin"),
			"icon": grid.get_node("EdgesIcon"),
		},
		GameLogic.KIND_SQUARE: {
			"check": grid.get_node("SquareCheck"),
			"points": grid.get_node("SquarePointsSpin"),
			"icon": grid.get_node("SquareIcon"),
		},
		GameLogic.KIND_DIAMOND: {
			"check": grid.get_node("DiamondCheck"),
			"points": grid.get_node("DiamondPointsSpin"),
			"icon": grid.get_node("DiamondIcon"),
		},
	}
	# Draw each condition's diagram once; the cells never change afterwards.
	for kind in pattern_controls:
		pattern_controls[kind]["icon"].setup(3, 3, PATTERN_DIAGRAMS.get(kind, []))
	# Re-validate the dialog live so the warning line reacts as the user ticks
	# boxes, rather than only once they press Start Game.
	for kind in pattern_controls:
		var controls: Dictionary = pattern_controls[kind]
		controls["check"].toggled.connect(_on_pattern_control_changed.unbind(1))
		if controls.has("count"):
			controls["count"].value_changed.connect(_on_pattern_control_changed.unbind(1))
	_sync_pattern_controls_to_config()

	turn_x_box = $VBox/TurnIndicatorRow/TurnXBox
	turn_o_box = $VBox/TurnIndicatorRow/TurnOBox
	turn_x_label = $VBox/TurnIndicatorRow/TurnXBox/TurnXLabel
	turn_o_label = $VBox/TurnIndicatorRow/TurnOBox/TurnOLabel

	# Run mode: the run bar, the Start Run button and its three dialogs.
	run_row = $VBox/RunRow
	run_round_label = $VBox/RunRow/RunRoundLabel
	run_hearts_label = $VBox/RunRow/RunHeartsLabel
	run_seed_label = $VBox/RunRow/RunSeedLabel
	run_button = $VBox/ButtonRow/RunButton
	run_button.pressed.connect(_on_run_button_pressed)
	run_start_dialog = $RunStartDialog
	run_intro_label = $RunStartDialog/RunStartBox/RunIntroLabel
	run_intro_label.text = _run_intro_text()
	profile = Profile.open()
	run_character_option = $RunStartDialog/RunStartBox/RunCharacterRow/RunCharacterOption
	run_character_text = $RunStartDialog/RunStartBox/RunCharacterText
	run_tier_option = $RunStartDialog/RunStartBox/RunTierRow/RunTierOption
	run_tier_text = $RunStartDialog/RunStartBox/RunTierText
	run_daily_check = $RunStartDialog/RunStartBox/RunDailyCheck
	run_profile_label = $RunStartDialog/RunStartBox/RunProfileLabel
	run_unlocks_label = $RunStartDialog/RunStartBox/RunUnlocksLabel
	run_character_option.item_selected.connect(_refresh_start_texts.unbind(1))
	run_tier_option.item_selected.connect(_refresh_start_texts.unbind(1))
	run_daily_check.toggled.connect(_refresh_start_texts.unbind(1))
	run_seed_edit = $RunStartDialog/RunStartBox/RunSeedRow/RunSeedEdit
	# Enter in the seed box starts the run, like pressing Start Run.
	run_start_dialog.register_text_enter(run_seed_edit)
	run_start_dialog.confirmed.connect(_on_run_start_confirmed)
	run_result_dialog = $RunResultDialog
	# OK and closing the window both move the run on, so it can't get stuck
	# behind a dismissed dialog.
	run_result_dialog.confirmed.connect(_on_run_result_closed)
	run_result_dialog.canceled.connect(_on_run_result_closed)
	run_abandon_dialog = $RunAbandonDialog
	run_abandon_dialog.confirmed.connect(end_run)
	# The run's build readout, item bar, and reward screen.
	run_build = $VBox/RunBuild
	run_you_label = $VBox/RunBuild/RunYouLabel
	run_cpu_label = $VBox/RunBuild/RunCpuLabel
	run_relics_label = $VBox/RunBuild/RunRelicsLabel
	run_terrain_label = $VBox/RunBuild/RunTerrainLabel
	run_rule_label = $VBox/RunBuild/RunRuleLabel
	items_row = $VBox/ItemsRow
	reward_dialog = $RewardDialog
	reward_intro_label = $RewardDialog/RewardBox/RewardIntroLabel
	reward_cards = $RewardDialog/RewardBox/RewardCards
	# The dialog's own button is Skip; closing it skips too, so the run can't
	# get stuck behind a dismissed reward screen.
	reward_dialog.confirmed.connect(_skip_reward)
	reward_dialog.canceled.connect(_skip_reward)
	# The map and its stops.
	map_overlay = $MapOverlay
	map_hint = $MapOverlay/MapCenter/MapPanel/MapBox/MapHint
	map_layers = $MapOverlay/MapCenter/MapPanel/MapBox/MapLayers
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
	run_map_button = $VBox/RunRow/RunMapButton
	run_map_button.pressed.connect(_show_map.bind(false))
	node_dialog = $NodeDialog
	node_text = $NodeDialog/NodeBox/NodeTextLabel
	node_options = $NodeDialog/NodeBox/NodeOptions
	# Leaving (the dialog's button, or closing it) moves on down the road.
	node_dialog.confirmed.connect(_on_node_left)
	node_dialog.canceled.connect(_on_node_left)

	# Multiplayer UI + autoload wiring.
	mp_host_button = $VBox/MPRow/HostButton
	mp_join_button = $VBox/MPRow/JoinButton
	mp_lobby_edit = $VBox/MPRow/LobbyIdEdit
	mp_copy_button = $VBox/MPRow/CopyButton
	mp_leave_button = $VBox/MPRow/LeaveButton
	mp_status_label = $VBox/MPStatusLabel
	mp_host_button.pressed.connect(_on_host_pressed)
	mp_join_button.pressed.connect(_on_join_pressed)
	mp_copy_button.pressed.connect(_on_copy_pressed)
	mp_leave_button.pressed.connect(_on_leave_pressed)
	if Multiplayer != null:
		Multiplayer.hosting_started.connect(_on_mp_hosting_started)
		Multiplayer.opponent_joined.connect(_on_mp_opponent_joined)
		Multiplayer.join_succeeded.connect(_on_mp_join_succeeded)
		Multiplayer.message_received.connect(_on_mp_message)
		Multiplayer.disconnected_from_lobby.connect(_on_mp_disconnected)
		Multiplayer.error_reported.connect(_on_mp_error)
		if not Multiplayer.is_plugin_available():
			mp_status_label.text = "Relay URL not configured — edit RELAY_URL in Multiplayer.gd"
			mp_host_button.disabled = true
			mp_join_button.disabled = true

	_rebuild_board()
	_init_bonuses(_bonus_indices(bonus_mode))
	_refresh_bonus_icons()
	_update_shift_ui()
	_update_points_ui()
	_refresh_turn_indicator()
	_update_run_ui()
	_update_mp_ui()

# ---------------------------------------------------------------------------
# Window sizing
# ---------------------------------------------------------------------------

# The window opens at the design resolution from project.godot, which is sized
# for the layout rather than for any particular monitor. On a screen that can't
# fit it — a laptop panel, or a 1080p desktop once the taskbar and title bar
# come off the 1080 — the window would open taller than the desktop and push
# the bottom row of controls (New Game, Reset Scores) somewhere the user can't
# reach them. Shrink to fit and re-center; the canvas_items stretch mode then
# scales the whole UI down to suit, rather than clipping it.
func _fit_window_to_screen() -> void:
	var window := get_window()
	if window == null:
		return
	var usable: Rect2i = DisplayServer.screen_get_usable_rect(window.current_screen)
	# Headless and some virtual displays report an empty rect; nothing to fit to.
	if usable.size.x <= 0 or usable.size.y <= 0:
		return

	window.min_size = MIN_WINDOW_SIZE
	# Decoration overhead (title bar, borders) counts against the screen too.
	var decorations: Vector2i = window.get_size_with_decorations() - window.size
	var target := clamped_window_size(window.size, usable.size, decorations, SCREEN_FIT_MARGIN)
	if target == window.size:
		return
	window.size = target
	# Shrinking keeps the old top-left, which can leave the window hanging off
	# the bottom of the screen, so re-center it on the usable area.
	var decorated: Vector2i = window.get_size_with_decorations()
	window.position = usable.position + (usable.size - decorated) / 2

# Largest window size that fits a screen whose usable area is `usable`, once
# `decorations` and a `margin` of breathing space are subtracted, never growing
# past `desired` and never shrinking below MIN_WINDOW_SIZE.
#
# Split out as pure arithmetic so the tests can cover the small-screen cases
# without needing a real display to run on.
static func clamped_window_size(
		desired: Vector2i,
		usable: Vector2i,
		decorations: Vector2i,
		margin: int) -> Vector2i:
	var room := Vector2i(
		maxi(MIN_WINDOW_SIZE.x, usable.x - decorations.x - margin),
		maxi(MIN_WINDOW_SIZE.y, usable.y - decorations.y - margin))
	return Vector2i(mini(desired.x, room.x), mini(desired.y, room.y))

# ---------------------------------------------------------------------------
# Board construction
# ---------------------------------------------------------------------------

# Rebuild the board array, cell buttons, and win-lines for the current
# grid_cols / grid_rows / win_length. Called on startup and on New Game
# (when any of those may have changed via the UI).
func _rebuild_board() -> void:
	# Clear existing cell buttons. remove_child first so the GridContainer
	# layout updates immediately (queue_free alone is deferred).
	for child in grid_container.get_children():
		grid_container.remove_child(child)
		child.queue_free()
	cells.clear()

	grid_container.columns = grid_cols
	var total := grid_cols * grid_rows
	board = []
	board.resize(total)
	for i in range(total):
		board[i] = 0

	# Size cells so the board stays visually comparable across modes.
	# 3x3 and 4x4 presets keep their original sizes; larger MNK boards
	# scale the cell size down.
	var cell_px: int
	var font_px: int
	if grid_cols == 3 and grid_rows == 3:
		cell_px = 110
		font_px = 56
	elif grid_cols == 4 and grid_rows == 4:
		cell_px = 85
		font_px = 44
	else:
		var dim: int = max(grid_cols, grid_rows)
		cell_px = clampi(int(480.0 / float(dim)), 32, 95)
		font_px = clampi(int(cell_px * 0.6), 18, 56)

	for i in range(total):
		var b := Button.new()
		b.set_script(CellScript)
		b.custom_minimum_size = Vector2(cell_px, cell_px)
		grid_container.add_child(b)
		b.setup(i)
		b.add_theme_font_size_override("font_size", font_px)
		b.pressed.connect(_on_cell_pressed.bind(i))
		cells.append(b)

	_rebuild_patterns()

# Regenerate the scored win-condition set for the current dimensions and
# pattern config. Split out from _rebuild_board because the patterns can
# change while the dimensions stay put (the user ticks "Four corners" on the
# same 3x3 board), and clears the round's claim bookkeeping either way — a
# banked pattern id is only meaningful against the set it came from.
#
# In a run each side has its own shapes (`_round_shape_configs`), so each
# side's set is built separately, tagged with its owner, and the two lists
# are joined.
func _rebuild_patterns() -> void:
	if _round_shape_configs.is_empty():
		win_patterns = GameLogic.build_patterns(grid_cols, grid_rows, win_length, pattern_config)
	else:
		win_patterns = []
		for player in [1, 2]:
			win_patterns.append_array(GameLogic.build_patterns(
				grid_cols, grid_rows, win_length, _round_shape_configs.get(player, {}), player))
	# Terrain: no shape through a wall, pit or gap, and +1 per gold cell.
	win_patterns = GameLogic.apply_tiles(win_patterns, tiles)
	# The Crooked Lines curse: your diagonal lines don't count.
	if run != null and run.has_curse("crooked"):
		win_patterns = win_patterns.filter(func(pattern):
			return not (GameLogic.pattern_player(pattern) == RunState.PLAYER
				and GameLogic.is_diagonal_line(pattern, grid_cols)))
	claimed_patterns = {1: {}, 2: {}}

# ---------------------------------------------------------------------------
# Play & shift
# ---------------------------------------------------------------------------

func _on_cell_pressed(index: int) -> void:
	# An item waiting for a target takes the click instead of a placement.
	if _targeting_item != "":
		_use_targeted_item(index)
		return
	if game_over:
		return
	if board[index] != 0:
		# Under fog a hidden mark still blocks the cell; say so.
		if _boss_rule == "fog" and cells[index].fogged and not _ai_acting:
			_show_hint("Something's hidden in the fog there.")
		return
	# Walls, pits and gaps can't take a mark.
	if not GameLogic.is_open(tiles, index):
		return
	# While the computer is on move, clicks are ignored; its own move comes
	# through here with _ai_acting set.
	if _is_ai_turn() and not _ai_acting:
		return
	# In a network game, only the local side's player can initiate a move;
	# moves received from the opponent arrive through _on_mp_message with
	# applying_remote=true and bypass this gate.
	if multiplayer_enabled and not applying_remote:
		if current_player != my_side:
			return
		Multiplayer.send({"t": "click", "i": index})
	# Gravity: the mark falls from where it was placed to where it lands.
	if _boss_rule == "gravity":
		var landing := GameLogic.drop_cell(board, grid_cols, grid_rows, index, tiles)
		if landing < 0:
			if not _ai_acting:
				_show_hint("That mark would fall into the hole.")
			return
		index = landing
	if current_player == RunState.PLAYER:
		_last_placement = index
	board[index] = current_player
	cells[index].set_mark(current_player)
	# A trap hands the other side a point, once, then it's plain ground.
	if GameLogic.tile_at(tiles, index) == GameLogic.TILE_TRAP:
		var other := 3 - current_player
		round_points[other] = int(round_points.get(other, 0)) + 1
		tiles[index] = ""
		cells[index].set_tile("")
		cells[index].set_mark(current_player)
		_pending_notes.append("Trap! %s +1" % ("X" if other == 1 else "O"))
	# If this cell was armed with a bonus ★, grant the current player +1
	# arrow use and consume the bonus. Note: the bonus only triggers on
	# direct placement (cell click), not when a piece is shifted onto an
	# armed cell, because shifts don't call _on_cell_pressed.
	if bonus_armed.get(index, false):
		bonus_armed[index] = false
		# The Star Seeker relic doubles what a ★ gives you.
		var gain := 2 if _player_relic(current_player, "star_seeker") else 1
		shifts_left[current_player] = shifts_left.get(current_player, 0) + gain
	_refresh_bonus_icons()
	# An extra placement (First Strike, Double Move) keeps the turn going.
	var advance := true
	if _extra_placements > 0 and current_player == RunState.PLAYER and run != null:
		_extra_placements -= 1
		advance = false
	elif _ai_extra > 0 and current_player == AI_SIDE:
		# The Twins' first mark of the turn: the second comes next.
		_ai_extra -= 1
		_twins_second = true
		advance = false
	_resolve_board(advance)

# ---------------------------------------------------------------------------
# Resolution & scoring
# ---------------------------------------------------------------------------

# Score whatever the board now shows and decide whether the round is over.
# Called after every piece placement and every arrow shift.
#
# `advance_turn` says whether a non-terminal outcome should hand play to the
# other player: true after placing a piece (unless it was an extra placement),
# and true after an arrow press only when the "arrows end turn" rule is on.
# `by_shift` says the board changed because of an arrow press, which is what
# the Momentum relic checks for.
func _resolve_board(advance_turn: bool, by_shift: bool = false) -> void:
	var mover := current_player
	var points_before: int = int(round_points.get(mover, 0))
	var computer_before: int = int(round_points.get(AI_SIDE, 0))
	# The scoring rules themselves live in GameLogic.resolve_round, shared with
	# the computer opponent. Here we just adopt the result.
	var result: Dictionary = GameLogic.resolve_round(
		board, win_patterns, claimed_patterns, round_points,
		win_mode == WinMode.POINTS, points_target, current_player, tiles)
	round_points = result["points"]
	claimed_patterns = result["claimed"]
	# The payouts arrive most valuable first, so the status note leads with
	# the best of a simultaneous batch.
	var notes: Array = _pending_notes.duplicate()
	_pending_notes.clear()
	for entry in result["awarded"]:
		notes.append(_score_note(int(entry["player"]), entry["pattern"]))
	# The Banker: every time it scores, it takes coins from your purse.
	if _rival == "banker" and run != null and int(round_points.get(AI_SIDE, 0)) > computer_before and run.coins > 0:
		var taken := mini(RunState.BANKER_TAKE, run.coins)
		run.coins -= taken
		notes.append("The Banker takes %d coin%s" % [taken, "" if taken == 1 else "s"])
		_update_run_ui()
	# Momentum: an arrow press of yours that scored gives the arrow back.
	if by_shift and _player_relic(mover, "momentum") and int(round_points.get(mover, 0)) > points_before:
		shifts_left[mover] = int(shifts_left.get(mover, 0)) + 1
		notes.append("Momentum: arrow back")
	last_score_note = ", ".join(notes)

	var winner: int = int(result["winner"])
	if winner != 0:
		_end_round(winner)
		return

	if advance_turn:
		current_player = 2 if current_player == 1 else 1
		# Extra placements are for the turn they were granted in.
		_extra_placements = 0
		_cancel_targeting()
		# The Twins get a second (random) mark every TWINS_EVERY-th turn.
		# Tempo is everything on these boards, so even that is a real edge.
		_ai_extra = 0
		if _rival == "twins" and current_player == AI_SIDE:
			_twins_turns += 1
			if _twins_turns % RunState.TWINS_EVERY == 0:
				_ai_extra = 1
		# Quake: count the turn, and lurch the board when it's time.
		if _boss_rule == "quake":
			_quake_countdown -= 1
			if _quake_countdown <= 0:
				_quake()
				return
		# Closing In: count the turn, and raise a wall when it's time.
		if _boss_rule == "closing":
			_closing_countdown -= 1
			if _closing_countdown <= 0:
				_close_in()
				return
	_update_status()
	_update_shift_ui()
	_update_points_ui()
	_refresh_turn_indicator()
	# Keep this last: with no move delay (the tests) the computer replies
	# synchronously, re-entering this function for its own move.
	_maybe_schedule_ai()

# "X +2 Four corners" — one scoring event, for the status line.
func _score_note(player: int, pattern: Variant) -> String:
	var pname := "X" if player == 1 else "O"
	return "%s +%d %s" % [pname, GameLogic.pattern_points(pattern), GameLogic.pattern_name(pattern)]

# Close out the round: -1 for a draw, otherwise the winning mark.
func _end_round(winner: int) -> void:
	game_over = true
	_extra_placements = 0
	_cancel_targeting()
	# The round's over: lift the fog so the whole board can be seen.
	_apply_fog()
	if winner == -1:
		status_label.text = "It's a draw!"
		status_label.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
		scores["draw"] += 1
		score_draw.text = str(scores["draw"])
	else:
		var pname := "X" if winner == 1 else "O"
		var text := "%s wins!" % pname
		if last_score_note != "":
			text = "%s — %s" % [last_score_note, text]
		status_label.text = text
		var col := Color(0.4, 0.8, 1.0) if winner == 1 else Color(1.0, 0.6, 0.4)
		status_label.add_theme_color_override("font_color", col)
		scores[winner] += 1
		score_x.text = str(scores[1])
		score_o.text = str(scores[2])
		_highlight_winner(winner)
	_disable_all_cells()
	_update_shift_ui()
	_update_points_ui()
	_refresh_turn_indicator()
	if run != null:
		_record_run_round(winner)

# Shift all pieces on the board in a direction, working on any N x N board.
# Pieces that slide off the edge are removed. Uses the current player's
# arrow budget.
func _on_shift(direction: String) -> void:
	if game_over:
		return
	if shifts_left.get(current_player, 0) <= 0:
		return
	if _is_ai_turn() and not _ai_acting:
		return
	# Only the side whose turn it is may press arrows; remote shifts arrive
	# via _on_mp_message with applying_remote=true.
	if multiplayer_enabled and not applying_remote:
		if current_player != my_side:
			return
		Multiplayer.send({"t": "shift", "d": direction})

	_cancel_targeting()
	if current_player == RunState.PLAYER:
		_last_placement = -1
	shifts_left[current_player] -= 1

	# The slide itself is pure board math, shared with the computer opponent.
	# Wraparound pieces come back in on the far edge instead of falling off.
	board = GameLogic.shift_board(board, grid_cols, grid_rows, direction, _wrap_players(), tiles)
	_refresh_cells()
	# After pieces move, update the bonus icons — they should show only on
	# empty, still-armed corner cells.
	_refresh_bonus_icons()

	# After pieces move, score the new board and check for a winner. A shift
	# only ends the turn when the "arrows end turn" rule is on.
	_resolve_board(arrows_end_turn, true)

# ---------------------------------------------------------------------------
# Computer opponent
# ---------------------------------------------------------------------------

# True when the side on move is played by the computer.
func _is_ai_turn() -> bool:
	return (
		ai_level != Opponent.HUMAN
		and not multiplayer_enabled
		and not game_over
		and current_player == AI_SIDE)

# If the computer is on move, have it move: after `ai_move_delay` seconds, or
# right away when the delay is 0.
func _maybe_schedule_ai() -> void:
	if not _is_ai_turn():
		return
	_ai_token += 1
	var token := _ai_token
	if ai_move_delay <= 0.0 or not is_inside_tree():
		_take_ai_turn(token)
	else:
		get_tree().create_timer(ai_move_delay).timeout.connect(_take_ai_turn.bind(token))

# Ask AIPlayer for a move and play it through the normal handlers. `token`
# drops a move scheduled for a board that has since been replaced.
func _take_ai_turn(token: int) -> void:
	if token != _ai_token or not _is_ai_turn():
		return
	var armed: Array = []
	for idx in bonus_armed:
		if bonus_armed[idx]:
			armed.append(int(idx))
	var state := _ai_state(armed)
	var move: Dictionary = {}
	# The Twins: one aims, the other (the turn's second mark) lands at random.
	if _rival == "twins" and _ai_extra == 0 and _twins_second:
		move = _random_placement()
	_twins_second = false
	if move.is_empty():
		move = AIPlayer.choose_move(state, ai_rng)
	# The Mirror answers your placement on the opposite cell when it's free,
	# unless that would mean ignoring a threat or a win: when its own best
	# move beats the mirrored one by MIRROR_SLACK or more, it plays that.
	if _rival == "mirror" and _last_placement >= 0 and String(move.get("type", "")) != "":
		var mirror := GameLogic.mirror_cell(_last_placement, grid_cols, grid_rows)
		if board[mirror] == 0 and GameLogic.is_open(tiles, mirror):
			var mirrored := {"type": "place", "index": mirror}
			var profile: Dictionary = AIPlayer.PROFILES.get(ai_level, AIPlayer.PROFILES[AIPlayer.MEDIUM])
			if AIPlayer.score_move(state, move, profile) - AIPlayer.score_move(state, mirrored, profile) < MIRROR_SLACK:
				move = mirrored
	_last_placement = -1
	if move.is_empty():
		return
	_ai_acting = true
	match String(move["type"]):
		"shift":
			_on_shift(String(move["dir"]))
		"steal":
			_ai_steal(int(move["index"]))
		_:
			_on_cell_pressed(int(move["index"]))
	_ai_acting = false

# What AIPlayer is told about the round, with its rival and boss rule.
func _ai_state(armed: Array) -> Dictionary:
	return {
		"board": board,
		"cols": grid_cols,
		"rows": grid_rows,
		"patterns": win_patterns,
		"claimed": claimed_patterns,
		"round_points": round_points,
		"points_mode": win_mode == WinMode.POINTS,
		"target": points_target,
		"player": AI_SIDE,
		"shifts_left": shifts_left,
		"arrows_end_turn": arrows_end_turn,
		"difficulty": ai_level,
		"bonus_cells": armed,
		"wrap_players": _wrap_players(),
		"tiles": tiles,
		"gravity": _boss_rule == "gravity",
		"steals_left": _steals_left,
		"shift_cost": RunState.SHIFTER_SHIFT_COST if _rival == "shifter" else AIPlayer.SHIFT_COST,
	}

# A placement on a random free cell (the Twins' second mark), or {} if the
# board has no free cell.
func _random_placement() -> Dictionary:
	var free: Array = []
	for i in range(board.size()):
		if int(board[i]) == 0 and GameLogic.is_open(tiles, i):
			if _boss_rule != "gravity" or GameLogic.drop_cell(board, grid_cols, grid_rows, i, tiles) == i:
				free.append(i)
	if free.is_empty():
		return {}
	return {"type": "place", "index": int(free[ai_rng.randi_range(0, free.size() - 1)])}

# The Thief turns one of your marks into its own; that's its turn.
func _ai_steal(index: int) -> void:
	if _steals_left <= 0 or int(board[index]) != RunState.PLAYER:
		return
	_steals_left -= 1
	board[index] = AI_SIDE
	_refresh_cells()
	_refresh_bonus_icons()
	_pending_notes.append("O stole a mark!")
	_resolve_board(true)

# The Quake boss rule: the board lurches the announced way, no arrow spent.
# Called from _resolve_board as the turn changes hands.
func _quake() -> void:
	board = GameLogic.shift_board(board, grid_cols, grid_rows, _quake_dir, _wrap_players(), tiles)
	_pending_notes.append("Quake! The board lurched %s" % DIRECTION_ARROWS.get(_quake_dir, _quake_dir))
	_quake_countdown = RunState.QUAKE_EVERY
	_quake_dir = _roll_quake_dir()
	_refresh_cells()
	_refresh_bonus_icons()
	_resolve_board(false)

# The Closing In boss rule: a wall rises on an empty cell as close to the
# edge as any is, picked at random among those. Shapes through it are gone
# for the rest of the round (what's already banked stays banked).
func _close_in() -> void:
	_closing_countdown = RunState.CLOSING_EVERY
	var best_ring := 1 << 30
	var choices: Array = []
	for i in range(board.size()):
		if int(board[i]) != 0 or not GameLogic.is_open(tiles, i):
			continue
		var r := i / grid_cols
		var c := i % grid_cols
		var ring := mini(mini(r, c), mini(grid_rows - 1 - r, grid_cols - 1 - c))
		if ring < best_ring:
			best_ring = ring
			choices = []
		if ring == best_ring:
			choices.append(i)
	if not choices.is_empty():
		var cell := int(choices[_closing_rng.randi_range(0, choices.size() - 1)])
		if tiles.size() != board.size():
			tiles = []
			tiles.resize(board.size())
			tiles.fill("")
		tiles[cell] = GameLogic.TILE_WALL
		cells[cell].set_tile(GameLogic.TILE_WALL, String(GameLogic.TILE_TEXT[GameLogic.TILE_WALL]))
		bonus_armed.erase(cell)
		win_patterns = GameLogic.drop_blocked(win_patterns, tiles)
		_refresh_bonus_icons()
		_pending_notes.append("A wall rises")
	# The new wall can leave no room to play, so let the round settle.
	_resolve_board(false)

func _roll_quake_dir() -> String:
	return GameLogic.SHIFT_DIRECTIONS[_quake_rng.randi_range(0, GameLogic.SHIFT_DIRECTIONS.size() - 1)]

# A head start of marks on random plain, empty cells (the Hoarder, and
# the Sudden Death boss rule).
func _place_hoard() -> void:
	var hoard_rng := RandomNumberGenerator.new()
	hoard_rng.seed = hash("%d:hoard" % run.round_seed())
	var free: Array = []
	for i in range(board.size()):
		if int(board[i]) == 0 and GameLogic.tile_at(tiles, i) == "" and not bonus_armed.get(i, false):
			free.append(i)
	for n in range(RunState.HOARDER_MARKS):
		if free.is_empty():
			break
		board[int(free.pop_at(hoard_rng.randi_range(0, free.size() - 1)))] = AI_SIDE
	_refresh_cells()
	_refresh_bonus_icons()

# A one-off line in the status bar that doesn't change the game.
func _show_hint(text: String) -> void:
	status_label.text = text
	status_label.add_theme_color_override("font_color", Color(0.8, 0.8, 0.85))

# ---------------------------------------------------------------------------
# Roguelike run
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
		run_abandon_dialog.popup_centered()
		return
	if multiplayer_enabled:
		return
	run_seed_edit.text = ""
	_fill_start_dialog()
	run_start_dialog.popup_centered()

# Fill the Start Run screen from the profile: the characters and tiers you've
# unlocked, your record, and what's still to unlock.
func _fill_start_dialog() -> void:
	run_character_option.clear()
	var ids: Array = profile.characters()
	for i in range(ids.size()):
		run_character_option.add_item(String(RunState.CHARACTERS[ids[i]]["name"]), i)
		run_character_option.set_item_metadata(i, ids[i])
	run_character_option.select(0)
	run_tier_option.clear()
	for t in range(profile.tier_unlocked + 1):
		run_tier_option.add_item(String(RunState.TIERS[t]["name"]), t)
	# Default to the highest tier you've opened: that's the climb.
	run_tier_option.select(profile.tier_unlocked)
	run_daily_check.button_pressed = false
	var today := RunState.today_key()
	var best := profile.daily_best(today)
	run_profile_label.text = "Runs %d · Wins %d · Best score %d · Today's daily best: %s" % [
		profile.runs_finished, profile.runs_won, profile.best_score,
		str(best) if best >= 0 else "none yet"]
	var pending: Array = []
	for m in profile.pending_milestones():
		pending.append("%s (%s)" % [m["label"], String(m["goal"]).trim_suffix(".").to_lower()])
	run_unlocks_label.text = ("Still to unlock: " + "; ".join(pending) + ".") if not pending.is_empty() else "Everything's unlocked."
	_refresh_start_texts()

func _refresh_start_texts() -> void:
	var daily := run_daily_check.button_pressed
	# A daily run is the same for everyone: no character, tier or seed choice.
	run_character_option.disabled = daily
	run_tier_option.disabled = daily
	run_seed_edit.editable = not daily
	var character := _picked_character()
	run_character_text.text = String(RunState.CHARACTERS[character]["text"])
	var t := _picked_tier()
	var lines: Array = []
	for i in range(1, t + 1):
		lines.append(String(RunState.TIERS[i]["text"]))
	run_tier_text.text = " ".join(lines) if not lines.is_empty() else String(RunState.TIERS[0]["text"])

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
	if run != null or multiplayer_enabled:
		return
	if seed_value == 0:
		seed_value = RunState.random_seed(rng)
	_free_play_settings = _capture_settings()
	run = RunState.new(seed_value, options)
	_run_recorded = false
	profile.record_start()
	profile.save()
	_start_run_round()
	_update_mp_ui()

# Put a finished run into the profile (once) and say what it earned: the
# score, anything unlocked, a new difficulty tier, a daily best.
func _record_finished_run() -> String:
	if _run_recorded or run == null or not run.is_over():
		return ""
	_run_recorded = true
	var record := profile.record_run(run)
	profile.save()
	var text := "\n\nScore: %d" % int(record["score"])
	if bool(record["daily_best"]):
		text += " (your best for today's daily run)"
	elif run.daily_key == "" and int(record["score"]) >= profile.best_score:
		text += " (your best yet)"
	text += "."
	for m in record["unlocked"]:
		text += "\nUnlocked %s." % m["label"]
	if int(record["tier_up"]) > 0:
		text += "\nNew difficulty open: %s." % RunState.TIERS[int(record["tier_up"])]["name"]
	return text

# Set up the run's current round on a fresh board.
func _start_run_round() -> void:
	_run_result_open = false
	_reward_open = false
	var spec: Dictionary = run.current_round()
	var round_seed: int = run.round_seed()
	rng.seed = round_seed
	ai_rng.seed = hash("%d:ai" % round_seed)
	# Each side scores its own shapes: yours from your build, the computer's
	# from the round. _rebuild_patterns picks these up during New Game.
	_round_shape_configs = {
		RunState.PLAYER: run.player_shape_config(spec),
		RunState.COMPUTER: run.computer_shape_config(spec),
	}
	_rival = run.rival_for(spec)
	_boss_rule = run.boss_rule_for(spec)
	# The round's terrain, rolled from the round seed; New Game lays it down.
	_round_tiles = run.round_tiles(spec)
	_apply_settings(_run_round_settings(spec))
	# New Game gives both sides the same arrow budget; a run round may not:
	# the Quiver adds one to yours, Short Quiver takes one, and the Shifter
	# carries plenty.
	shifts_left = {
		RunState.PLAYER: run.player_arrows(spec),
		RunState.COMPUTER: run.enemy_arrows(spec),
	}
	# Relics and curses that act at the start of a round.
	if run.has_relic("head_start"):
		round_points[RunState.PLAYER] = 1
	if run.has_curse("rival_edge"):
		round_points[RunState.COMPUTER] = 1
	if run.has_relic("first_strike"):
		_extra_placements = 1
	# Rivals and boss rules that set up the round.
	match _rival:
		"hoarder":
			_place_hoard()
		"thief":
			_steals_left = 1
	if _boss_rule == "quake":
		_quake_rng.seed = hash("%d:quake" % round_seed)
		_quake_countdown = RunState.QUAKE_EVERY
		_quake_dir = _roll_quake_dir()
	if _boss_rule == "closing":
		_closing_rng.seed = hash("%d:closing" % round_seed)
		_closing_countdown = RunState.CLOSING_EVERY
	# Sudden Death: one shape decides it, and you'd usually finish first
	# (you move first), so the computer gets a mark's head start.
	if _boss_rule == "sudden_death":
		_place_hoard()
	_update_shift_ui()
	_update_points_ui()
	_update_status()
	_update_run_ui()

# Leave the run (finished or abandoned) and go back to free play with the
# settings that were in force before it started.
func end_run() -> void:
	if run == null:
		return
	run = null
	_run_token += 1
	_run_result_open = false
	_reward_open = false
	if run_result_dialog != null and run_result_dialog.visible:
		run_result_dialog.hide()
	if reward_dialog != null and reward_dialog.visible:
		reward_dialog.hide()
	_choosing = false
	_node_open = false
	if map_overlay != null:
		map_overlay.visible = false
	if node_dialog != null and node_dialog.visible:
		node_dialog.hide()
	# Back to both sides sharing the free-play shapes, with no twists.
	_round_shape_configs = {}
	_rival = ""
	_boss_rule = ""
	_round_tiles = []
	# Free play shouldn't keep replaying the run's last seed.
	rng.randomize()
	ai_rng.randomize()
	var restore := _free_play_settings
	_free_play_settings = {}
	if not restore.is_empty():
		_apply_settings(restore)
	_update_run_ui()
	_update_mp_ui()

# Called from _end_round for every round played in a run.
func _record_run_round(winner: int) -> void:
	if run == null or run.is_over():
		return
	# The margin sets what a win pays and what a loss costs.
	var margin := 0
	if winner == RunState.PLAYER:
		margin = int(round_points.get(1, 0)) - int(round_points.get(2, 0))
	elif winner == RunState.COMPUTER:
		margin = int(round_points.get(2, 0)) - int(round_points.get(1, 0))
	run.record_result(winner, margin)
	# Hearts and coins have changed: show it now, not at the next round.
	_update_run_ui()
	_run_token += 1
	var token := _run_token
	if run_result_delay <= 0.0 or not is_inside_tree():
		_show_run_result(token)
	else:
		get_tree().create_timer(run_result_delay).timeout.connect(_show_run_result.bind(token))

func _show_run_result(token: int) -> void:
	if token != _run_token or run == null:
		return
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
			text = "You beat %s.\n\nNext, round %d of %d: %s\n%s" % [
				played["name"], run.round_number(), run.round_count(), next["name"],
				run.describe(next)]
			ok = "Next round"
		RunState.ROUND_LOST, RunState.ELITE_LOST:
			var elite: bool = run.last_outcome == RunState.ELITE_LOST
			title = "Elite lost" if elite else "Round lost"
			var lost_to: String = run.current_round()["name"] if elite else played["name"]
			if run.heart_saved:
				text = ("%s took this one, but your Lucky Charm saved your hearts (%s). The charm "
					+ "is used up.") % [lost_to, hearts]
			else:
				text = "%s took this one: %s (%s left)." % [
					lost_to, _hearts_text(_last_damage()), hearts]
			text += "\n\nOn down the road." if elite else "\n\nPlay the round again."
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
			text = ("You beat all %d rounds with %s left.\n\nSeed %d: share it and someone "
				+ "else can play the exact same run.") % [run.round_count(), hearts, run.run_seed]
			ok = "Back to free play"
		RunState.RUN_LOST:
			title = "Run over"
			text = ("Out of hearts on round %d of %d: %s.\n\nSeed %d: enter it under Start Run "
				+ "to try the same run again.") % [
					run.last_round_index + 1, run.round_count(), played["name"], run.run_seed]
			ok = "Back to free play"
	# A finished run goes into your profile: score, unlocks, a new tier.
	text += _record_finished_run()
	run_result_dialog.title = title
	run_result_dialog.dialog_text = text
	run_result_dialog.ok_button_text = ok
	_run_result_open = true
	run_result_dialog.popup_centered()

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
	return "you lose %d heart%s" % [n, "" if n == 1 else "s"]

# Hearts the last loss cost, worked out from the margin it was lost by.
func _last_damage() -> int:
	return RunState.loss_damage(int(round_points.get(2, 0)) - int(round_points.get(1, 0)))

# The next fight on the road (not an elite).
func _next_fight_spec() -> Dictionary:
	return RunState.ROUNDS[mini(run.round_index, RunState.ROUNDS.size() - 1)]

# ---- Rewards ----

# The "choose a reward" screen after a round won: one card per offer, each
# with a Take button. The dialog's own button skips.
func _show_rewards(again: bool = false) -> void:
	var next := _next_fight_spec()
	var beaten: String = run.current_round()["name"] if run.in_elite else run.last_round()["name"]
	if again:
		reward_dialog.title = "Choose one more"
	elif run.in_elite:
		reward_dialog.title = "Elite beaten! Choose two rewards"
	else:
		reward_dialog.title = "Round won! Choose a reward"
	var pay := "+%d coins (you have %d). " % [run.last_coins, run.coins] if run.last_coins > 0 and not again else ""
	reward_intro_label.text = "You beat %s. %sPick %s to keep for the rest of the run.\n\nNext, round %d of %d: %s\n%s" % [
		beaten, pay, "two" if run.picks_left > 1 else "one",
		run.round_number(), run.round_count(), next["name"], run.describe(next)]
	for child in reward_cards.get_children():
		reward_cards.remove_child(child)
		child.queue_free()
	for i in range(run.offers.size()):
		reward_cards.add_child(_make_reward_card(i, run.offers[i], next))
	_reward_open = true
	reward_dialog.popup_centered()

# One reward card: a diagram for shape rewards, the headline, what it does,
# and a Take button.
func _make_reward_card(index: int, reward: Dictionary, next: Dictionary) -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(180, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.17, 0.17, 0.22)
	style.border_color = Color(0.36, 0.36, 0.46)
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)

	var kind := String(reward.get("kind", ""))
	if PATTERN_DIAGRAMS.has(kind):
		var icon := Control.new()
		icon.set_script(PatternIconScript)
		icon.custom_minimum_size = Vector2(48, 48)
		icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		box.add_child(icon)
		icon.setup(3, 3, PATTERN_DIAGRAMS[kind])

	var title := Label.new()
	title.text = RunState.reward_title(reward)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.custom_minimum_size = Vector2(160, 0)
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35))
	box.add_child(title)

	var desc := Label.new()
	desc.text = run.reward_text(reward, next)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(160, 0)
	desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	desc.add_theme_font_size_override("font_size", 13)
	box.add_child(desc)

	var take := Button.new()
	take.text = "Take"
	take.add_theme_font_size_override("font_size", 15)
	take.pressed.connect(_take_reward.bind(index))
	box.add_child(take)
	return panel

func _take_reward(index: int) -> void:
	if not _reward_open or run == null:
		return
	run.take_offer(index)
	_update_run_ui()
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
	map_hint.text = ("The road forks. Pick where to go before the next fight."
		if choosing else "Where you've been, and what's ahead.")
	map_close_button.visible = not choosing
	_build_map_rows()
	map_overlay.visible = true

func _on_map_closed() -> void:
	if _choosing:
		return
	map_overlay.visible = false

func _build_map_rows() -> void:
	for child in map_layers.get_children():
		map_layers.remove_child(child)
		child.queue_free()
	for i in range(run.map.size()):
		var layer: Dictionary = run.map[i]
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 10)
		if String(layer["kind"]) == "fight":
			var k := int(layer["round"])
			var label := "%d. %s" % [k + 1, RunState.ROUNDS[k]["name"]]
			var done := k < run.round_index
			var here := i == run.layer and not run.in_elite
			row.add_child(_map_chip(("✓ " if done else "") + label, here, done, false, Callable()))
		else:
			var picked := int(layer["picked"])
			var nodes: Array = layer["nodes"]
			for j in range(nodes.size()):
				var open := _choosing and i == run.layer and picked < 0
				var text := RunState.node_label(nodes[j])
				if j == picked:
					text = "✓ " + text
				var dim := picked >= 0 and j != picked or i < run.layer and picked < 0
				row.add_child(_map_chip(text, open, dim, open, _on_map_node_pressed.bind(j)))
		map_layers.add_child(row)

# One stop on the map. `lit` highlights it (where you are, or a stop you can
# pick), `dim` greys it (passed by), and `clickable` makes it a button.
func _map_chip(text: String, lit: bool, dim: bool, clickable: bool, on_press: Callable) -> Control:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(150, 34)
	b.add_theme_font_size_override("font_size", 14)
	b.disabled = not clickable
	if clickable:
		b.pressed.connect(on_press)
	var style := StyleBoxFlat.new()
	style.set_corner_radius_all(8)
	style.set_border_width_all(2 if lit else 1)
	style.bg_color = Color(0.2, 0.24, 0.32) if lit else Color(0.15, 0.15, 0.19)
	style.border_color = Color(1.0, 0.85, 0.35) if lit else Color(0.32, 0.32, 0.4)
	for state in ["normal", "disabled", "hover", "pressed"]:
		var st: StyleBoxFlat = style.duplicate()
		if state == "hover":
			st.bg_color = st.bg_color.lightened(0.1)
		b.add_theme_stylebox_override(state, st)
	var font := Color(0.5, 0.5, 0.56) if dim else Color(0.92, 0.92, 0.96)
	b.add_theme_color_override("font_color", font)
	b.add_theme_color_override("font_disabled_color", font)
	return b

# You picked stop `index` at the fork.
func _on_map_node_pressed(index: int) -> void:
	if not _choosing or run == null:
		return
	_choosing = false
	map_overlay.visible = false
	var node := run.choose_node(index)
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
	if node_dialog.visible:
		node_dialog.reset_size()
		node_dialog.move_to_center()
	else:
		node_dialog.popup_centered()

# One row on the stop screen: a headline, a line of detail, and a button.
func _add_node_option(headline: String, detail: String, button_text: String, enabled: bool, on_press: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head := Label.new()
	head.text = headline
	head.add_theme_font_size_override("font_size", 15)
	head.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35) if enabled else Color(0.55, 0.55, 0.6))
	words.add_child(head)
	if detail != "":
		var body := Label.new()
		body.text = detail
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.custom_minimum_size = Vector2(400, 0)
		body.add_theme_font_size_override("font_size", 12)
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
	_open_node("shop", "Shop", "You have %d coins. Everything's one of a kind." % run.coins, "Leave")
	var next := _next_fight_spec()
	for i in range(run.shop.size()):
		var slot: Dictionary = run.shop[i]
		var sold := bool(slot["sold"])
		var price := int(slot["price"])
		_add_node_option(RunState.reward_title(slot["reward"]), run.reward_text(slot["reward"], next),
			"Sold" if sold else "Buy: %d" % price, not sold and run.coins >= price, _on_buy.bind(i))
	_show_node()

func _on_buy(index: int) -> void:
	if run == null or not run.buy(index):
		return
	_update_run_ui()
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
	_update_run_ui()
	_show_node()

func _open_rest() -> void:
	_node_done = false
	_open_node("rest", "Rest", "A quiet spot to catch your breath (♥ %d/%d)." % [run.hearts, run.max_hearts], "Leave")
	for option in run.rest_options():
		_add_node_option(String(option["label"]), "", "Choose", true, _on_rest_choice.bind(option))
	_show_node()

func _on_rest_choice(option: Dictionary) -> void:
	if _node_done or run == null:
		return
	_node_done = true
	var outcome := run.take_rest(option)
	_open_node("rest", "Rest", outcome, "Continue")
	_update_run_ui()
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

# True when `player` holds relic `id`. Relics are the run player's (X's).
func _player_relic(player: int, id: String) -> bool:
	return run != null and player == RunState.PLAYER and run.has_relic(id)

# The players whose pieces wrap around the edge when shifted.
func _wrap_players() -> Array:
	return [RunState.PLAYER] if _player_relic(RunState.PLAYER, "wraparound") else []

# Whether item `id` would do anything right now.
func _item_usable(id: String) -> bool:
	match id:
		"eraser", "convert":
			return board.has(AI_SIDE)
		"rotate":
			return grid_cols == grid_rows
	return true

func _on_item_pressed(id: String) -> void:
	if run == null or game_over or current_player != RunState.PLAYER or _is_ai_turn():
		return
	# Pressing the item you're aiming cancels it.
	if _targeting_item == id:
		_cancel_targeting()
		_update_status()
		_update_items_ui()
		return
	if run.item_count(id) <= 0 or not _item_usable(id):
		return
	_cancel_targeting()
	if bool(RunState.ITEMS[id]["target"]):
		# Wait for a click on one of O's marks; only those cells take clicks,
		# and they're outlined so they stand out from yours.
		_targeting_item = id
		for i in range(cells.size()):
			var target: bool = int(board[i]) == AI_SIDE and not cells[i].fogged
			cells[i].disabled = not target
			if target:
				cells[i].set_target(true)
		_update_status()
		_update_items_ui()
		return
	run.use_item(id)
	match id:
		"double_move":
			_extra_placements += 1
			_update_status()
			_update_items_ui()
		"rotate":
			board = GameLogic.rotate_board(board, grid_cols, tiles)
			_refresh_cells()
			_refresh_bonus_icons()
			# The turn carries on, but a rotation can complete shapes.
			_resolve_board(false)

# The click that an aimed item (Eraser, Convert) was waiting for.
func _use_targeted_item(index: int) -> void:
	var id := _targeting_item
	# Anything but one of O's marks isn't a target, and neither is a mark
	# you can't see for fog; keep waiting.
	if game_over or run == null or int(board[index]) != AI_SIDE or cells[index].fogged:
		return
	_targeting_item = ""
	if run.use_item(id):
		match id:
			"eraser":
				board[index] = 0
			"convert":
				board[index] = RunState.PLAYER
	_refresh_cells()
	_refresh_bonus_icons()
	# The turn carries on, but a converted mark can complete shapes.
	_resolve_board(false)

# Stop waiting for an item's target and put the board's clicks back to normal.
func _cancel_targeting() -> void:
	if _targeting_item == "":
		return
	_targeting_item = ""
	if cells.size() == board.size():
		_refresh_cells()
		_refresh_bonus_icons()

# Rebuild the item bar: one button per item held, usable on your turn.
func _update_items_ui() -> void:
	if items_row == null:
		return
	for child in items_row.get_children():
		items_row.remove_child(child)
		child.queue_free()
	var show_bar := run != null and not run.items.is_empty()
	items_row.visible = show_bar
	if not show_bar:
		return
	var my_turn := not game_over and current_player == RunState.PLAYER and not _is_ai_turn()
	for id in run.items:
		var info: Dictionary = RunState.ITEMS[id]
		var b := Button.new()
		b.text = "%s ×%d" % [info["name"], run.item_count(id)]
		if _targeting_item == id:
			b.text = "Cancel %s" % info["name"]
		b.tooltip_text = String(info["text"])
		b.custom_minimum_size = Vector2(0, 34)
		b.add_theme_font_size_override("font_size", 14)
		b.disabled = not my_turn or not _item_usable(id)
		b.pressed.connect(_on_item_pressed.bind(id))
		items_row.add_child(b)

func _update_run_ui() -> void:
	if run_row == null:
		return
	var active := run != null
	run_row.visible = active
	run_build.visible = active
	if not active:
		_update_rule_label()
	# Multiplayer is off-limits during a run, so its controls step aside and
	# leave the room to the run bar.
	for path in ["VBox/MPLabel", "VBox/MPRow", "VBox/MPStatusLabel"]:
		get_node(path).visible = not active
	_update_items_ui()
	if not active:
		return
	var spec: Dictionary = run.current_round()
	if run.in_elite:
		run_round_label.text = String(spec["name"])
	else:
		run_round_label.text = "Round %d/%d: %s" % [run.round_number(), run.round_count(), spec["name"]]
	run_hearts_label.text = "♥ %d/%d   ·   %d coins" % [run.hearts, run.max_hearts, run.coins]
	var who := ""
	if run.daily_key != "":
		who = "Daily %s" % run.daily_key
	else:
		who = String(RunState.CHARACTERS[run.character]["name"])
		if run.tier > 0:
			who += " · Tier %d" % run.tier
	run_seed_label.text = "Seed %d · %s" % [run.run_seed, who]
	run_you_label.text = "You score: %s" % run.player_shapes_text(spec)
	run_cpu_label.text = "CPU scores: %s" % run.enemy_shapes_text(spec)
	var relic_names: Array = []
	for id in run.relics:
		relic_names.append(RunState.RELICS[id]["name"])
	var curse_names: Array = []
	for id in run.curses:
		curse_names.append(RunState.CURSES[id]["name"])
	var build_parts: Array = []
	if not relic_names.is_empty():
		build_parts.append("Relics: %s" % ", ".join(relic_names))
	if not curse_names.is_empty():
		build_parts.append("Curses: %s" % ", ".join(curse_names))
	run_relics_label.text = "   ·   ".join(build_parts)
	run_relics_label.visible = not build_parts.is_empty()
	_update_rule_label()
	run_terrain_label.text = _terrain_legend()
	run_terrain_label.visible = run_terrain_label.text != ""

# "Ice — A piece slid onto ice keeps sliding.   ·   Gold — ..." for each kind
# of tile on the board, or "" for a plain board. Gaps are left out: they're just
# the board's shape.
func _terrain_legend() -> String:
	var seen: Array = []
	for t in tiles:
		var kind := String(t)
		if kind != "" and kind != GameLogic.TILE_VOID and not seen.has(kind):
			seen.append(kind)
	if seen.is_empty():
		return ""
	var parts: Array = []
	for kind in seen:
		parts.append("%s — %s" % [GameLogic.TILE_NAMES[kind], GameLogic.TILE_TEXT[kind]])
	return "   ·   ".join(parts)

func _run_intro_text() -> String:
	return ("Take on %d rounds against the computer, each tougher than the last. You're X "
		+ "and you move first; you start scoring only lines. Win a round to pick a reward, "
		+ "then choose your road: a shop, an event, a rest, or an elite fight.\n\n"
		+ "You have %d hearts. A loss costs 1 to %d of them (more the worse you lose) and "
		+ "replays the round; run out and the run is over.\n\n"
		+ "Every run is rolled from its seed. Finish runs to unlock characters, shapes, "
		+ "relics and harder tiers.") % [
			RunState.ROUNDS.size(), RunState.STARTING_HEARTS, RunState.MAX_LOSS_DAMAGE]

# The settings a run round plays under, in the shape _apply_settings takes.
# The scoring itself comes from `_round_shape_configs` (each side's own
# shapes); the dialog-side `pattern_config` built here just mirrors which of
# the dialog's shapes either side scores, so the dialog reads sensibly.
func _run_round_settings(spec: Dictionary) -> Dictionary:
	var shapes: Dictionary = spec["shapes"]
	var mine: Dictionary = run.player_shape_config(spec) if run != null else {}
	var config: Dictionary = {}
	# Every known shape is listed, off unless this round scores it.
	for kind in pattern_config:
		var entry: Dictionary = {
			"enabled": shapes.has(kind) or mine.has(kind),
			"points": int(shapes.get(kind, GameLogic.DEFAULT_POINTS.get(kind, 1))),
		}
		if kind == GameLogic.KIND_EDGES:
			entry["count"] = int(spec.get("edge_count", 3))
		config[kind] = entry
	var bonus := BonusMode.OFF
	match String(spec.get("bonus", "off")):
		"corners":
			bonus = BonusMode.CORNERS
		"random":
			bonus = BonusMode.RANDOM
	# The Gambler finds ★ cells everywhere.
	if run != null and run.has_perk("random_stars"):
		bonus = BonusMode.RANDOM
	return {
		# MNK covers every board size, 3x3 included.
		"grid_mode": GridMode.MNK,
		"rows": int(spec["rows"]),
		"cols": int(spec["cols"]),
		"k": int(spec["k"]),
		"max_shifts": int(spec["player_arrows"]),
		"bonus_mode": bonus,
		"arrows_end_turn": true,
		# Sudden Death: the first shape completed takes the round.
		"win_mode": WinMode.FIRST if run != null and run.boss_rule_for(spec) == "sudden_death" else WinMode.POINTS,
		"points_target": int(spec["target"]),
		"pattern_config": config,
		"ai_level": int(spec["ai"]),
	}

# The game settings currently applied, in the shape _apply_settings takes.
func _capture_settings() -> Dictionary:
	return {
		"grid_mode": grid_mode,
		"rows": grid_rows,
		"cols": grid_cols,
		"k": win_length,
		"max_shifts": max_shifts,
		"bonus_mode": bonus_mode,
		"arrows_end_turn": arrows_end_turn,
		"win_mode": win_mode,
		"points_target": points_target,
		"pattern_config": pattern_config.duplicate(true),
		"ai_level": ai_level,
	}

# Push `settings` onto the New Game dialog's controls and start a game with
# them. Going through the controls means the game starts by exactly the path
# a player's Start Game click takes.
func _apply_settings(settings: Dictionary) -> void:
	grid_size_option.select(grid_size_option.get_item_index(int(settings["grid_mode"])))
	# M = rows, N = columns, as in _on_restart_pressed.
	mnk_m_spin.value = float(int(settings["rows"]))
	mnk_n_spin.value = float(int(settings["cols"]))
	mnk_k_spin.value = float(int(settings["k"]))
	shift_limit_spin.value = float(int(settings["max_shifts"]))
	bonus_option.select(bonus_option.get_item_index(int(settings["bonus_mode"])))
	arrows_end_turn_checkbox.button_pressed = bool(settings["arrows_end_turn"])
	win_mode_option.select(win_mode_option.get_item_index(int(settings["win_mode"])))
	points_target_spin.value = float(int(settings["points_target"]))
	pattern_config = (settings["pattern_config"] as Dictionary).duplicate(true)
	_sync_pattern_controls_to_config()
	opponent_option.select(opponent_option.get_item_index(int(settings["ai_level"])))
	_refresh_mnk_row_visibility()
	_on_restart_pressed()

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _refresh_cells() -> void:
	for i in range(cells.size()):
		cells[i].reset()
		cells[i].apply_base_style()
		if board[i] != 0:
			cells[i].set_mark(board[i])

# Highlight every cell of every win condition the winner currently holds.
# In classic mode that's the one line they just completed; in points mode it
# shows the whole set of shapes they banked and still hold. On a
# points-on-a-full-board win the winner may hold nothing right now, in which
# case nothing highlights.
func _highlight_winner(winner: int) -> void:
	for entry in GameLogic.completed_patterns(board, win_patterns):
		if int(entry["player"]) != winner:
			continue
		for idx in GameLogic.pattern_cells(entry["pattern"]):
			cells[idx].highlight_win(winner)

func _disable_all_cells() -> void:
	for cell in cells:
		cell.disabled = true

func _update_status() -> void:
	var pname := "X" if current_player == 1 else "O"
	var text := "%s's turn" % pname
	if _is_ai_turn():
		text = "%s is thinking…" % pname
	elif _targeting_item != "":
		var item_name: String = RunState.ITEMS[_targeting_item]["name"]
		text = "%s: pick one of O's marks (press %s again to cancel)" % [item_name, item_name]
	elif _extra_placements > 0 and current_player == RunState.PLAYER and run != null:
		text = "%s's turn: place %d marks" % [pname, _extra_placements + 1]
	# Lead with what just scored, if anything, so a point payout doesn't
	# vanish the instant play passes to the other side.
	if last_score_note != "":
		text = "%s — %s" % [last_score_note, text]
	status_label.text = text
	var col := Color(0.4, 0.8, 1.0) if current_player == 1 else Color(1.0, 0.6, 0.4)
	status_label.add_theme_color_override("font_color", col)
	# Every move passes through here, so it's where fog and the rule line
	# (the quake countdown) catch up with the board.
	_apply_fog()
	_update_rule_label()

# Fog: hide each of the computer's marks that isn't next to one of yours.
# Lifted (everything shown) outside fog rounds and once the round is over.
func _apply_fog() -> void:
	var foggy := _boss_rule == "fog" and not game_over
	for i in range(cells.size()):
		cells[i].set_fog(foggy and not _near_player_mark(i))

# True when cell `index` or one of the eight around it holds your mark.
func _near_player_mark(index: int) -> bool:
	var r0 := index / grid_cols
	var c0 := index % grid_cols
	for r in range(maxi(0, r0 - 1), mini(grid_rows, r0 + 2)):
		for c in range(maxi(0, c0 - 1), mini(grid_cols, c0 + 2)):
			if int(board[r * grid_cols + c]) == RunState.PLAYER:
				return true
	return false

# The run bar's rival / boss-rule line, with the quake countdown.
func _update_rule_label() -> void:
	if run_rule_label == null:
		return
	var lines: Array = []
	if run != null and _rival != "":
		lines.append("Rival: %s. %s" % [RunState.RIVALS[_rival]["name"], RunState.RIVALS[_rival]["text"]])
		if _rival == "thief":
			lines[-1] += " (%s)" % ("steal ready" if _steals_left > 0 else "steal used")
	if run != null and _boss_rule != "":
		var line := "Boss rule: %s. %s" % [RunState.BOSS_RULES[_boss_rule]["name"], RunState.BOSS_RULES[_boss_rule]["text"]]
		if _boss_rule == "quake" and not game_over:
			line += " Next: %s in %d turn%s." % [
				DIRECTION_ARROWS.get(_quake_dir, _quake_dir), _quake_countdown,
				"" if _quake_countdown == 1 else "s"]
		if _boss_rule == "closing" and not game_over:
			line += " Next wall in %d turn%s." % [_closing_countdown, "" if _closing_countdown == 1 else "s"]
		lines.append(line)
	run_rule_label.text = "\n".join(lines)
	run_rule_label.visible = not lines.is_empty()

func _on_reset_scores_pressed() -> void:
	# A run sets up its own rounds; resetting mid-run would restart one.
	if run != null:
		return
	# In a network game, only the host may reset the shared scores.
	if multiplayer_enabled and not applying_remote:
		if not is_net_host:
			return
		Multiplayer.send({"t": "reset_scores"})
	scores = {1: 0, 2: 0, "draw": 0}
	score_x.text = "0"
	score_o.text = "0"
	score_draw.text = "0"
	_on_restart_pressed()

func _on_restart_pressed() -> void:
	# In a network game, only the host may start a new game. Clients reach
	# this function only via _on_mp_message (applying_remote=true), which
	# means we should skip the broadcast branch and apply settings locally.
	if multiplayer_enabled and not applying_remote and not is_net_host:
		return

	# Compute pending settings for the new game. Grid dimensions have to be
	# resolved BEFORE we compute bonus indices, because RANDOM mode rolls
	# against the new cell count, not the previous board's.
	var selected_mode := int(grid_size_option.get_selected_id())
	var new_cols: int
	var new_rows: int
	var new_k: int
	match selected_mode:
		GridMode.THREE:
			new_cols = 3; new_rows = 3; new_k = 3
		GridMode.FOUR:
			new_cols = 4; new_rows = 4; new_k = 4
		GridMode.MNK, _:
			# M = rows, N = columns (matches the m,n,k-game convention on
			# Wikipedia: "played on an m-by-n board").
			new_rows = int(mnk_m_spin.value)
			new_cols = int(mnk_n_spin.value)
			new_k = int(mnk_k_spin.value)
			# K can't exceed the longest dimension or there'd be no possible win.
			new_k = mini(new_k, maxi(new_cols, new_rows))
	var dimensions_changed: bool = (
		selected_mode != grid_mode
		or new_cols != grid_cols
		or new_rows != grid_rows
		or new_k != win_length
	)
	grid_mode = selected_mode
	grid_cols = new_cols
	grid_rows = new_rows
	win_length = new_k
	# Terrain comes before the patterns are built (they skip closed cells and
	# pay extra for gold). Only a run supplies any; free play stays plain.
	tiles = _round_tiles.duplicate() if _round_tiles.size() == grid_cols * grid_rows else []
	_pending_notes.clear()

	# Read the win-condition settings before (re)generating patterns, since
	# both the dimensions and the enabled shapes feed into them.
	_read_win_rule_settings()

	if dimensions_changed:
		_rebuild_board()
	else:
		# Same dimensions: just reset the board contents and regenerate the
		# patterns in case the enabled shapes or their point values changed.
		for i in range(board.size()):
			board[i] = 0
		for cell in cells:
			cell.reset()
		_apply_cell_styles()
		_rebuild_patterns()
	_apply_tile_visuals()

	round_points = {1: 0, 2: 0}
	last_score_note = ""

	if shift_limit_spin != null:
		max_shifts = int(shift_limit_spin.value)
	shifts_left = {1: max_shifts, 2: max_shifts}

	# Resolve the bonus-mode selection and roll (or inherit) the ★ indices.
	# When we're applying an inbound "new_game" message, _remote_bonus_indices
	# is set to the host's rolled indices and we use those verbatim — this is
	# what keeps RANDOM in sync across host/client.
	if bonus_option != null:
		bonus_mode = int(bonus_option.get_selected_id())
	var new_bonus_indices: Array
	if applying_remote and _remote_bonus_indices != null:
		new_bonus_indices = _remote_bonus_indices
	else:
		new_bonus_indices = _bonus_indices(bonus_mode)

	# Host-side broadcast. Runs AFTER the new dims + bonus indices have been
	# computed so we can include the exact indices the client should arm.
	if multiplayer_enabled and not applying_remote:
		Multiplayer.send({
			"t": "new_game",
			"grid_mode": int(grid_size_option.get_selected_id()),
			"mnk_m": int(mnk_m_spin.value),
			"mnk_n": int(mnk_n_spin.value),
			"mnk_k": int(mnk_k_spin.value),
			"max_shifts": int(shift_limit_spin.value),
			"bonus_mode": int(bonus_option.get_selected_id()),
			"bonus_indices": new_bonus_indices,
			"arrows_end_turn": arrows_end_turn_checkbox.button_pressed,
			# Win conditions are deterministic given the dimensions plus this
			# config, so the client rebuilds the same pattern set from it —
			# no need to ship the patterns themselves.
			"win_mode": win_mode,
			"points_target": points_target,
			"pattern_config": pattern_config,
		})

	_init_bonuses(new_bonus_indices)
	_refresh_bonus_icons()

	# Apply the "arrows end turn" rule for the new game.
	if arrows_end_turn_checkbox != null:
		arrows_end_turn = arrows_end_turn_checkbox.button_pressed

	# The computer only ever plays in local games. A connected game always
	# pits the two players against each other, whatever this machine had set.
	if multiplayer_enabled:
		ai_level = Opponent.HUMAN
	elif opponent_option != null:
		ai_level = int(opponent_option.get_selected_id())
	# Drop any computer move still pending from the previous board, and any
	# item or extra placement left over from it.
	_ai_token += 1
	_targeting_item = ""
	_extra_placements = 0
	_last_placement = -1
	_steals_left = 0
	_ai_extra = 0
	_twins_second = false
	_twins_turns = 0
	_quake_countdown = 0
	_closing_countdown = 0

	current_player = 1
	game_over = false
	_update_shift_ui()
	_update_points_ui()
	_update_status()
	_refresh_turn_indicator()
	_update_mp_ui()
	_maybe_schedule_ai()

func _apply_cell_styles() -> void:
	for cell in cells:
		cell.apply_base_style()

# ---------------------------------------------------------------------------
# Win-condition settings
# ---------------------------------------------------------------------------

# Pull the win-mode, points target, and per-shape config out of the dialog
# controls into the applied game state. Called from _on_restart_pressed before
# the patterns are regenerated.
func _read_win_rule_settings() -> void:
	if win_mode_option != null:
		win_mode = int(win_mode_option.get_selected_id())
	if points_target_spin != null:
		points_target = int(points_target_spin.value)

	for kind in pattern_controls:
		var controls: Dictionary = pattern_controls[kind]
		var entry: Dictionary = pattern_config.get(kind, {})
		entry["enabled"] = bool(controls["check"].button_pressed)
		entry["points"] = int(controls["points"].value)
		if controls.has("count"):
			entry["count"] = int(controls["count"].value)
		pattern_config[kind] = entry

	# A round with no enabled win condition can never be won, so fall back to
	# plain k-in-a-row rather than hand the players an unwinnable board.
	if not _any_pattern_enabled():
		pattern_config[GameLogic.KIND_LINE]["enabled"] = true
	_sync_pattern_controls_to_config()

# True when at least one win condition is ticked AND will actually generate
# patterns on the current board. The side-squares condition can be ticked but
# produce nothing (too few edge cells, or too many combinations), so it only
# counts when it's really available.
func _any_pattern_enabled() -> bool:
	for kind in pattern_config:
		if not bool(pattern_config[kind].get("enabled", false)):
			continue
		if kind == GameLogic.KIND_EDGES:
			var count: int = int(pattern_config[kind].get("count", 3))
			if not GameLogic.edge_patterns_available(grid_cols, grid_rows, count):
				continue
		return true
	return false

# Push the applied pattern config back onto the dialog controls.
func _sync_pattern_controls_to_config() -> void:
	for kind in pattern_controls:
		var controls: Dictionary = pattern_controls[kind]
		var entry: Dictionary = pattern_config.get(kind, {})
		controls["check"].button_pressed = bool(entry.get("enabled", false))
		controls["points"].value = float(int(entry.get("points", 1)))
		if controls.has("count"):
			controls["count"].value = float(int(entry.get("count", 3)))
	_refresh_win_rule_visibility()

func _on_win_mode_selected(_index: int) -> void:
	_refresh_win_rule_visibility()

func _on_pattern_control_changed() -> void:
	_refresh_win_rule_visibility()

# Grey out the points target when it doesn't apply, and surface any warning
# about the shapes the user has ticked. Runs live as the dialog is edited.
func _refresh_win_rule_visibility() -> void:
	if win_mode_option == null:
		return
	var points_active: bool = int(win_mode_option.get_selected_id()) == WinMode.POINTS
	if points_target_spin != null:
		# Only editable when it applies, and never by a connected client —
		# rules belong to the host.
		points_target_spin.editable = points_active and not _is_client_locked()
	if points_target_label != null:
		points_target_label.modulate = Color(1, 1, 1, 1.0 if points_active else 0.45)
	if pattern_warn_label != null:
		pattern_warn_label.text = _win_rule_warning()
	# Fade the diagram of any condition that isn't in play, so which shapes
	# actually count is readable from the diagrams alone.
	for kind in pattern_controls:
		var controls: Dictionary = pattern_controls[kind]
		var on: bool = bool(controls["check"].button_pressed)
		controls["icon"].modulate = Color(1, 1, 1, 1.0 if on else 0.3)

# True while this instance is a connected non-host, in which case the host
# owns every rule setting and our copies of those controls are read-only.
func _is_client_locked() -> bool:
	return multiplayer_enabled and not is_net_host

# Rebuild a pattern config from an inbound network message. The relay forwards
# JSON, so numbers arrive as floats and any key could be missing or the wrong
# type; this pins every field back to the expected shape and ignores kinds we
# don't know about. Unlisted kinds fall back to disabled.
func _sanitize_pattern_config(raw: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for kind in [
			GameLogic.KIND_LINE, GameLogic.KIND_CORNERS, GameLogic.KIND_EDGES,
			GameLogic.KIND_SQUARE, GameLogic.KIND_DIAMOND]:
		var incoming: Variant = raw.get(kind, null)
		var defaults: Dictionary = pattern_config.get(kind, {})
		var entry: Dictionary = {
			"enabled": false,
			"points": int(defaults.get("points", GameLogic.DEFAULT_POINTS.get(kind, 1))),
		}
		if kind == GameLogic.KIND_EDGES:
			entry["count"] = int(defaults.get("count", 3))
		if typeof(incoming) == TYPE_DICTIONARY:
			entry["enabled"] = bool(incoming.get("enabled", false))
			entry["points"] = maxi(1, int(incoming.get("points", entry["points"])))
			if kind == GameLogic.KIND_EDGES:
				entry["count"] = maxi(1, int(incoming.get("count", entry["count"])))
		out[kind] = entry
	return out

# A one-line note about a ticked shape that won't do anything on the board the
# user is about to start. Empty string when everything checks out.
func _win_rule_warning() -> String:
	if pattern_controls.is_empty():
		return ""
	# Warn against the dimensions the dialog will actually apply, not the
	# board currently on screen.
	var cols := grid_cols
	var rows := grid_rows
	if grid_size_option != null:
		match int(grid_size_option.get_selected_id()):
			GridMode.THREE:
				cols = 3; rows = 3
			GridMode.FOUR:
				cols = 4; rows = 4
			GridMode.MNK:
				rows = int(mnk_m_spin.value)
				cols = int(mnk_n_spin.value)

	var edges: Dictionary = pattern_controls[GameLogic.KIND_EDGES]
	if bool(edges["check"].button_pressed):
		var count := int(edges["count"].value)
		var available: int = GameLogic.edge_indices(cols, rows).size()
		if available < count:
			return ("Side squares: a %dx%d board has only %d non-corner edge cells, "
				+ "so \"any %d\" can never happen — that condition will be skipped.") % [
					cols, rows, available, count]
		if not GameLogic.edge_patterns_available(cols, rows, count):
			return ("Side squares: \"any %d of %d\" edge cells is %d combinations, over the "
				+ "%d limit — that condition will be skipped. Lower the count or the board size.") % [
					count, available, GameLogic.edge_combination_count(cols, rows, count),
					GameLogic.MAX_EDGE_COMBINATIONS]

	var any_ticked := false
	for kind in pattern_controls:
		if bool(pattern_controls[kind]["check"].button_pressed):
			any_ticked = true
			break
	if not any_ticked:
		return "No win condition ticked — \"K in a row\" will be turned back on so the round can be won."
	return ""

# Called when the user clicks the "New Game" button. Pre-fills the config
# dialog's controls with the currently-applied game settings, then shows
# the dialog. The actual reset happens when the user clicks "Start Game"
# (the dialog's OK button), which fires `confirmed` and calls
# `_on_restart_pressed`.
func _on_new_game_pressed() -> void:
	# In a network game, only the host can change settings / start a new game.
	if multiplayer_enabled and not is_net_host:
		return
	# A run picks each round's settings itself.
	if run != null:
		return
	_sync_ui_to_applied_state()
	config_dialog.popup_centered()

# Reset every dialog control so it shows the game's currently-applied state.
# Called on dialog open (so opening always reflects reality) and on cancel
# (so a discarded edit doesn't stick around for the next open).
func _sync_ui_to_applied_state() -> void:
	if grid_size_option != null:
		var idx := grid_size_option.get_item_index(grid_mode)
		if idx >= 0:
			grid_size_option.select(idx)
	if mnk_m_spin != null:
		mnk_m_spin.value = float(grid_rows)
		mnk_n_spin.value = float(grid_cols)
		mnk_k_spin.value = float(win_length)
	if shift_limit_spin != null:
		shift_limit_spin.value = float(max_shifts)
	if arrows_end_turn_checkbox != null:
		arrows_end_turn_checkbox.button_pressed = arrows_end_turn
	if bonus_option != null:
		var bidx := bonus_option.get_item_index(bonus_mode)
		if bidx >= 0:
			bonus_option.select(bidx)
	if win_mode_option != null:
		var widx := win_mode_option.get_item_index(win_mode)
		if widx >= 0:
			win_mode_option.select(widx)
	if points_target_spin != null:
		points_target_spin.value = float(points_target)
	if opponent_option != null:
		var oidx := opponent_option.get_item_index(ai_level)
		if oidx >= 0:
			opponent_option.select(oidx)
	_sync_pattern_controls_to_config()
	_refresh_mnk_row_visibility()

func _on_grid_size_selected(_index: int) -> void:
	# The M/N/K spinboxes are always visible in the dialog, but we grey them
	# out (disabled) whenever the selected mode isn't MNK — a visual cue that
	# the values only take effect when MNK is chosen. The actual grid rebuild
	# happens when the user presses Start Game.
	_refresh_mnk_row_visibility()
	_apply_grid_mode_pattern_defaults(int(grid_size_option.get_selected_id()))
	_refresh_win_rule_visibility()

# Picking a grid size re-seeds the shape checkboxes to that preset's classic
# rule set: the 4x4 preset has always included 2x2 squares and diamonds, while
# 3x3 and MNK are strict k-in-a-row. The user is free to tick anything back on
# afterwards — this only fires when the dropdown actually changes.
func _apply_grid_mode_pattern_defaults(mode: int) -> void:
	if pattern_controls.is_empty():
		return
	var extras_on: bool = mode == GridMode.FOUR
	pattern_controls[GameLogic.KIND_SQUARE]["check"].button_pressed = extras_on
	pattern_controls[GameLogic.KIND_DIAMOND]["check"].button_pressed = extras_on

# The M/N/K row is always visible in the popup so the settings are
# discoverable regardless of grid mode, but the spinboxes are editable only
# when MNK is the selected mode. In non-MNK modes the values are ignored.
func _refresh_mnk_row_visibility() -> void:
	if mnk_row == null or grid_size_option == null:
		return
	var mnk_active: bool = int(grid_size_option.get_selected_id()) == GridMode.MNK
	if mnk_m_spin != null:
		mnk_m_spin.editable = mnk_active
		mnk_n_spin.editable = mnk_active
		mnk_k_spin.editable = mnk_active

# ---------------------------------------------------------------------------
# Arrow-bonus helpers
# ---------------------------------------------------------------------------

# Returns the four corner indices for the current board (top-left, top-right,
# bottom-left, bottom-right). Thin wrapper around GameLogic.corner_indices so
# the instance-free computation can be unit tested without the scene tree.
func _corner_indices() -> Array:
	return GameLogic.corner_indices(grid_cols, grid_rows)

# Returns the set of board indices that should be armed with a ★ for the
# given bonus mode. Called fresh each New Game — RANDOM re-rolls every cell
# at a 25% chance, so each game gets a different pattern. The roll comes from
# `rng`, so a seeded run gets the same layout every time. Add future modes
# by extending this match.
func _bonus_indices(mode: int) -> Array:
	match mode:
		BonusMode.CORNERS:
			return _corner_indices()
		BonusMode.RANDOM:
			var indices: Array = []
			var total := grid_cols * grid_rows
			for i in range(total):
				if rng.randf() < 0.25:
					indices.append(i)
			return indices
		_:
			return []

# Arm the given cell indices with ★ bonuses. Called on New Game, after the
# board has been rebuilt for the current dimensions. The caller (usually
# `_on_restart_pressed`) computes the index list once (via `_bonus_indices`
# for local games, or from the inbound multiplayer message on the client)
# and passes it in here — that way RANDOM mode is only rolled once per new
# game, not both by the host and the client.
func _init_bonuses(indices: Array) -> void:
	bonus_armed.clear()
	for idx in indices:
		# A ★ can't sit on a wall, pit or gap.
		if GameLogic.is_open(tiles, int(idx)):
			bonus_armed[int(idx)] = true

# Draw each cell's terrain tile, with what it does as the tooltip.
func _apply_tile_visuals() -> void:
	for i in range(cells.size()):
		var kind := GameLogic.tile_at(tiles, i)
		cells[i].set_tile(kind, String(GameLogic.TILE_TEXT.get(kind, "")))

# Update the yellow ★ icon on every cell. A cell shows its bonus icon
# only when it's still armed AND empty — so shifts that move pieces onto
# or off a ★ cell are reflected immediately.
func _refresh_bonus_icons() -> void:
	for i in range(cells.size()):
		var visible_bonus: bool = bonus_armed.get(i, false) and board[i] == 0
		cells[i].set_bonus(visible_bonus)

# ---------------------------------------------------------------------------
# Turn indicator
# ---------------------------------------------------------------------------

# Update the two X/O chips so the active player's chip is highlighted
# (bright player-colored border, full-color letter) and the other is dim.
# When the game is over, both chips are dimmed.
func _refresh_turn_indicator() -> void:
	if turn_x_box == null or turn_o_box == null:
		return
	var x_active: bool = not game_over and current_player == 1
	var o_active: bool = not game_over and current_player == 2
	_apply_turn_chip(turn_x_box, turn_x_label, x_active, Color(0.4, 0.8, 1.0))
	_apply_turn_chip(turn_o_box, turn_o_label, o_active, Color(1.0, 0.6, 0.4))
	# Mark which side the local user controls in a networked game, and which
	# side is the computer in a game against it.
	if multiplayer_enabled:
		_label_turn_chips("X (You)" if my_side == 1 else "X", "O (You)" if my_side == 2 else "O")
	elif ai_level != Opponent.HUMAN:
		_label_turn_chips("X (You)", "O (CPU)")
	else:
		_label_turn_chips("X", "O")

# Set the turn chips' text. A bare "X"/"O" is drawn large in a square chip;
# a labeled one like "O (CPU)" gets a smaller font and a wider chip so the
# text stays inside it.
func _label_turn_chips(x_text: String, o_text: String) -> void:
	var labeled := x_text.length() > 1 or o_text.length() > 1
	var font_px := 20 if labeled else 36
	var chip := Vector2(108 if labeled else 70, 70)
	turn_x_label.text = x_text
	turn_o_label.text = o_text
	turn_x_label.add_theme_font_size_override("font_size", font_px)
	turn_o_label.add_theme_font_size_override("font_size", font_px)
	turn_x_box.custom_minimum_size = chip
	turn_o_box.custom_minimum_size = chip

func _apply_turn_chip(panel: Panel, label: Label, active: bool, player_color: Color) -> void:
	var style := StyleBoxFlat.new()
	style.corner_radius_top_left = 12
	style.corner_radius_top_right = 12
	style.corner_radius_bottom_left = 12
	style.corner_radius_bottom_right = 12
	if active:
		# Darker tinted background with a bright player-colored border.
		style.bg_color = Color(
			player_color.r * 0.25,
			player_color.g * 0.25,
			player_color.b * 0.25,
			1.0)
		style.border_color = player_color
		style.border_width_left = 3
		style.border_width_right = 3
		style.border_width_top = 3
		style.border_width_bottom = 3
		label.add_theme_color_override("font_color", player_color)
	else:
		style.bg_color = Color(0.15, 0.15, 0.18, 1.0)
		style.border_color = Color(0.28, 0.28, 0.34, 1.0)
		style.border_width_left = 1
		style.border_width_right = 1
		style.border_width_top = 1
		style.border_width_bottom = 1
		label.add_theme_color_override("font_color", Color(0.4, 0.4, 0.45))
	panel.add_theme_stylebox_override("panel", style)

# The points readout only means anything when the round is decided on points,
# so the row is hidden in classic mode.
func _update_points_ui() -> void:
	if points_row == null:
		return
	points_row.visible = win_mode == WinMode.POINTS
	if not points_row.visible:
		return
	points_label_x.text = "X points: %d / %d" % [round_points.get(1, 0), points_target]
	points_label_o.text = "O points: %d / %d" % [round_points.get(2, 0), points_target]

func _update_shift_ui() -> void:
	if shift_remaining_x != null:
		shift_remaining_x.text = "X arrows: %d" % shifts_left.get(1, 0)
	if shift_remaining_o != null:
		shift_remaining_o.text = "O arrows: %d" % shifts_left.get(2, 0)
	var out_of_shifts: bool = shifts_left.get(current_player, 0) <= 0
	var disabled: bool = game_over or out_of_shifts
	# In a network game, the opponent's arrows are locked on your machine, and
	# the computer's arrows are never yours to press.
	if multiplayer_enabled and current_player != my_side:
		disabled = true
	if _is_ai_turn():
		disabled = true
	if shift_up_button != null:
		shift_up_button.disabled = disabled
	if shift_down_button != null:
		shift_down_button.disabled = disabled
	if shift_left_button != null:
		shift_left_button.disabled = disabled
	if shift_right_button != null:
		shift_right_button.disabled = disabled
	# The item bar follows the same turn changes as the arrows.
	_update_items_ui()

# ---------------------------------------------------------------------------
# Multiplayer button / signal handlers
# ---------------------------------------------------------------------------

func _on_host_pressed() -> void:
	mp_status_label.text = "Connecting to relay..."
	Multiplayer.host()

func _on_join_pressed() -> void:
	var id_str := mp_lobby_edit.text.strip_edges()
	if id_str == "":
		mp_status_label.text = "Paste a room code first."
		return
	mp_status_label.text = "Joining room..."
	Multiplayer.join(id_str)

func _on_copy_pressed() -> void:
	if mp_lobby_edit.text == "":
		return
	DisplayServer.clipboard_set(mp_lobby_edit.text)
	mp_status_label.text = "Room code copied to clipboard."

func _on_leave_pressed() -> void:
	Multiplayer.leave()
	# Local teardown; _on_mp_disconnected will handle UI refresh.

func _on_mp_hosting_started(lobby_id_str: String) -> void:
	mp_lobby_edit.text = lobby_id_str
	mp_status_label.text = "Hosting — share this room code, then wait for opponent."
	mp_leave_button.disabled = false

func _on_mp_opponent_joined() -> void:
	multiplayer_enabled = true
	is_net_host = true
	my_side = 1  # host = X
	_set_opponent_human()
	mp_status_label.text = "Opponent joined. You are X."
	_update_mp_ui()
	# Start a fresh game; _on_restart_pressed broadcasts the settings.
	_on_restart_pressed()

func _on_mp_join_succeeded() -> void:
	multiplayer_enabled = true
	is_net_host = false
	my_side = 2  # client = O
	_set_opponent_human()
	mp_status_label.text = "Connected. You are O. Waiting for host to start..."
	_update_mp_ui()

# A connected game is always person against person, so connecting switches
# the computer off, and leaves it off after disconnecting too: nobody gets a
# surprise CPU taking over their opponent's side mid-game.
func _set_opponent_human() -> void:
	ai_level = Opponent.HUMAN
	_ai_token += 1
	if opponent_option != null:
		opponent_option.select(opponent_option.get_item_index(Opponent.HUMAN))

func _on_mp_disconnected(reason: String) -> void:
	multiplayer_enabled = false
	is_net_host = false
	my_side = 0
	mp_status_label.text = reason
	_update_mp_ui()
	_refresh_turn_indicator()
	_update_shift_ui()

func _on_mp_error(msg: String) -> void:
	mp_status_label.text = msg

# Handle a message from the opponent. Each message describes one user
# action; we re-apply it locally with `applying_remote=true` so the same
# handlers run but don't echo the action back over the network.
func _on_mp_message(data: Variant) -> void:
	if typeof(data) != TYPE_DICTIONARY:
		return
	applying_remote = true
	var t := str(data.get("t", ""))
	match t:
		"click":
			var i := int(data.get("i", -1))
			if i >= 0 and i < cells.size():
				_on_cell_pressed(i)
		"shift":
			var d := str(data.get("d", ""))
			if d in ["up", "down", "left", "right"]:
				_on_shift(d)
		"new_game":
			# Only the client needs to sync settings from the host.
			if not is_net_host:
				var gm := int(data.get("grid_mode", grid_mode))
				var idx := grid_size_option.get_item_index(gm)
				if idx >= 0:
					grid_size_option.select(idx)
				mnk_m_spin.value = float(int(data.get("mnk_m", int(mnk_m_spin.value))))
				mnk_n_spin.value = float(int(data.get("mnk_n", int(mnk_n_spin.value))))
				mnk_k_spin.value = float(int(data.get("mnk_k", int(mnk_k_spin.value))))
				shift_limit_spin.value = float(int(data.get("max_shifts", max_shifts)))
				var bm := int(data.get("bonus_mode", bonus_mode))
				var bidx := bonus_option.get_item_index(bm)
				if bidx >= 0:
					bonus_option.select(bidx)
				arrows_end_turn_checkbox.button_pressed = bool(data.get("arrows_end_turn", arrows_end_turn))
				arrows_end_turn = arrows_end_turn_checkbox.button_pressed
				# Win conditions: adopt the host's rule set verbatim, then push
				# it onto our dialog controls so _read_win_rule_settings (run
				# from _on_restart_pressed just below) reads back the same
				# values rather than whatever this machine had selected.
				var wm := int(data.get("win_mode", win_mode))
				var widx := win_mode_option.get_item_index(wm)
				if widx >= 0:
					win_mode_option.select(widx)
				points_target_spin.value = float(int(data.get("points_target", points_target)))
				var raw_cfg: Variant = data.get("pattern_config", null)
				if typeof(raw_cfg) == TYPE_DICTIONARY:
					pattern_config = _sanitize_pattern_config(raw_cfg)
				_sync_pattern_controls_to_config()
				_refresh_mnk_row_visibility()
			# Copy the host's rolled ★ indices so _on_restart_pressed uses
			# them verbatim instead of rolling new ones on our end. Without
			# this the RANDOM mode would produce different patterns on each
			# machine.
			var raw_indices: Variant = data.get("bonus_indices", null)
			if raw_indices is Array:
				var copied: Array = []
				for v in raw_indices:
					copied.append(int(v))
				_remote_bonus_indices = copied
			else:
				_remote_bonus_indices = null
			_on_restart_pressed()
			_remote_bonus_indices = null
		"reset_scores":
			# Only zero the scores here — don't trigger a full New Game.
			# The host is about to (or just did) send a separate "new_game"
			# message with the freshly-rolled bonus indices, and we need to
			# wait for that so the client applies the host's pattern rather
			# than rolling its own.
			scores = {1: 0, 2: 0, "draw": 0}
			score_x.text = "0"
			score_o.text = "0"
			score_draw.text = "0"
	applying_remote = false

# Update enabled/disabled state for every multiplayer-affected control.
func _update_mp_ui() -> void:
	if mp_host_button == null:
		return
	var plugin_ok := Multiplayer != null and Multiplayer.is_plugin_available()
	var in_lobby := multiplayer_enabled or (Multiplayer != null and Multiplayer.is_connected_in_lobby())
	var run_active := run != null
	# A run is single-player, so hosting or joining waits until it's over.
	mp_host_button.disabled = (not plugin_ok) or in_lobby or run_active
	mp_join_button.disabled = (not plugin_ok) or in_lobby or run_active
	mp_lobby_edit.editable = not in_lobby
	mp_leave_button.disabled = not in_lobby
	# When connected as the non-host, lock all rule-setting controls — only
	# the host decides grid size, arrow rules, etc.
	var client_locked: bool = multiplayer_enabled and not is_net_host
	grid_size_option.disabled = client_locked
	shift_limit_spin.editable = not client_locked
	bonus_option.disabled = client_locked
	arrows_end_turn_checkbox.disabled = client_locked
	if mnk_m_spin != null:
		mnk_m_spin.editable = not client_locked
		mnk_n_spin.editable = not client_locked
		mnk_k_spin.editable = not client_locked
	if win_mode_option != null:
		win_mode_option.disabled = client_locked
	for kind in pattern_controls:
		var controls: Dictionary = pattern_controls[kind]
		controls["check"].disabled = client_locked
		controls["points"].editable = not client_locked
		if controls.has("count"):
			controls["count"].editable = not client_locked
	# Owns the points-target spinbox's editable state (it also depends on the
	# selected win mode), so run it after the lock flags above.
	_refresh_win_rule_visibility()
	# A connected game is always two people, so the opponent can't be changed.
	if opponent_option != null:
		opponent_option.disabled = multiplayer_enabled
	$VBox/ButtonRow/RestartButton.disabled = client_locked or run_active
	$VBox/ButtonRow/ResetScoresButton.disabled = client_locked or run_active
	if run_button != null:
		run_button.text = "Abandon Run" if run_active else "Start Run"
		# Runs are single-player: none can start while connected to a room.
		run_button.disabled = in_lobby and not run_active
