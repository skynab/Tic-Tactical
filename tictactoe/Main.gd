class_name Main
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
# side squares, 2x2 squares, diamonds, and the run's reward shapes — built by GameLogic.build_patterns from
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
# NOTAKTO: both sides place X on `notakto_boards` 3x3 boards, three in a row
#          kills a board, and killing the last one loses. No ★ cells, tiles or
#          powers; arrows are optional, and leave dead boards alone. See GameLogic's Notakto section.
enum WinMode { FIRST = 0, POINTS = 1, NOTAKTO = 2 }

var grid_cols := 3   # M
var grid_rows := 3   # N
var win_length := 3  # K
var grid_mode: int = GridMode.THREE
var board: Array = []
var current_player := 1
var game_over := false
# Who took the finished round: 1, 2, or -1 for a draw.
var round_winner := 0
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
	GameLogic.KIND_L: {"enabled": false, "points": 2},
	GameLogic.KIND_T: {"enabled": false, "points": 2},
	GameLogic.KIND_X: {"enabled": false, "points": 3},
	GameLogic.KIND_RING: {"enabled": false, "points": 4},
	GameLogic.KIND_KNIGHT: {"enabled": false, "points": 3},
}

# Round-decision rule and, for WinMode.POINTS, the score needed to take it.
var win_mode: int = WinMode.FIRST
var points_target := 5
var notakto_boards := 1
# The boards already dead (GameLogic.notakto_dead).
var _dead_boards: Dictionary = {}
# The last free-play game that wasn't Notakto, which clears the settings it has
# no use for: they come back from here when another rule is picked.
var _before_notakto: Dictionary = {}
# The arrows the dialog had when Notakto was picked in it, or -1. Notakto starts
# from none.
var _arrows_aside := -1

# Points banked this round, and which marks each player has already been paid
# for. That's what stops a player from farming one shape by shifting it about
# (see GameLogic.is_banked), so whatever moves marks has to go through
# `slide_board` or `carry_claims`. Both reset on New Game.
var round_points := {1: 0, 2: 0}
var claimed_patterns := {1: {}, 2: {}}
# Every shape that has paid this round, in order, to show where the points came
# from: {"player", "name", "points", "cells", "at"}. "at" is where it was made;
# "cells" is where its marks are now, or [] once one of them is lost.
var paid_shapes: Array = []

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
# When playing for points: whether a shape that paid and was broken up pays again
# if it's finished again in the same squares with a new mark. Off, each set of
# squares pays each player once a game (GameLogic.score_once).
var rebuilt_pays := true

# ---- Computer opponent ----
# Who you're playing. Opponent.HUMAN is hot-seat play; the others hand the other
# side to AIPlayer at that difficulty (the ids match AIPlayer.EASY / MEDIUM / HARD). Picked in
# the New Game dialog, and set per round during a run. Ignored in networked
# games, where O is always the remote player.
enum Opponent { HUMAN = 0, EASY = 1, MEDIUM = 2, HARD = 3 }
const AI_SIDE := 2
# The side the computer plays: AI_SIDE in a run, and whichever you don't in free
# play.
var ai_side := AI_SIDE
# Free play's settings for who's who: the side you play against the computer,
# and the side that goes first. TAKE_TURNS swaps after every finished game.
const TAKE_TURNS := 0
var your_side := 1
var starter := 1
# The side that went first in this game, and that TAKE_TURNS has go first next.
var first_player := 1
var _next_first := 1
var side_option: OptionButton
var starter_option: OptionButton
var ai_level: int = Opponent.HUMAN
# Seconds the computer "thinks" before moving, so its move doesn't land the
# same frame as yours. The tests set this to 0, which makes it reply
# synchronously.
var ai_move_delay := 0.45

# Fits the board and dialogs to the screen, phones included.
var layout: ScreenLayout

const SYMBOL_FONT: Font = preload("res://fonts/DejaVuSans.ttf")
# Kana and the 3,000 or so commonest kanji, cut from Noto Sans JP.
const JAPANESE_FONT: Font = preload("res://fonts/NotoSansJP-Medium-subset.otf")
# Bumped whenever a pending computer move should be dropped (New Game, a run
# starting or ending), so a timer from the old board can't move on the new one.
var _ai_token := 0
# How long the computer thinks at a stretch before letting the game draw a
# frame, in milliseconds: most of a frame at 60 a second. And when it started
# this stretch.
var ai_think_ms := 12
var _ai_think_from := 0
# True while the computer's own move is being applied, which is what lets it
# past the "not your turn" gate in _on_cell_pressed and _on_shift.
var _ai_acting := false
var opponent_option: OptionButton

# Every random roll that sets up a board (the Random ★ layout) comes from
# `rng`, and the computer's noise from `ai_rng`. Free play randomizes both. A
# run seeds them from the run seed, so the same seed sets up the same boards.
var rng := RandomNumberGenerator.new()
var ai_rng := RandomNumberGenerator.new()

# ---- Terrain ----
# The board's terrain tiles (GameLogic.TILE_*), one per cell, "" for plain
# ground, and empty for a plain board. Laid down at each New Game: a run's
# round brings its own (see RunController.terrain_for), and free play scatters
# `tile_counts` (tile kind -> how many) at random.
var tiles: Array = []
var tile_counts: Dictionary = {}
# The pieces standing on fire tiles: cell -> [turns left, whose piece].
var fires: Dictionary = {}
# The bonus powers picked in the New Game dialog, which RunController plays:
# id -> how many of an item each side starts with, or 1 for a relic that's on.
# Empty in a run, which has its own.
var powers: Dictionary = {}
# The host's terrain, for the New Game an online message starts. Like the ★
# cells, it's rolled once, by the host.
var _remote_tiles: Variant = null
# Notes from things that happen outside scoring (a trap going off, a run's
# rival or boss rule acting) that the next _resolve_board should add to the
# status line.
var _pending_notes: Array = []
# The cell the move being resolved put a new mark on, or -1 (a slide). Set just
# before _resolve_board, which uses it up.
var placed_cell := -1
# Set while a boss rule re-scores the board as the turn passes, so the note
# about what the move itself scored is added to rather than replaced.
var _keep_note := false

# ---- Roguelike run ----
# The run mode lives in RunController.gd, on the RunMode node: the Start Run
# screen and profile, round setup, rewards, the map and its stops, relics,
# items, rivals and boss rules. This script plays the board and hands over to
# `run_mode` wherever a run can change how a round plays: a click, a
# placement, a score, the turn passing, the round ending. Outside a run those
# hooks leave the game as it is.
var run_mode: RunController

# ---- Board animations ----
# BoardFX draws what the rules just did (slides, quakes, drops, marks going
# down, walls rising) and the arrow preview, over the board. Purely visual:
# every handler here changes the game first, all at once, and then hands the
# change to `board_fx` to show. Nothing waits on it.
var board_fx: BoardFX
# The arrow the mouse is over ("up", "down", "left", "right"), whose shift the
# board previews, or "" for none.
var _preview_dir := ""
# The cell the mouse (or a finger, or the keyboard) is on, or -1: the board
# shows what a mark there would score.
var _preview_cell := -1
# The board before an arrow press or a Nudge that has yet to be scored.
var _slid_from: Array = []
# True from a finger lifting until the next touch or real mouse event. The
# emulated mouse stays where the finger was, so nothing is really hovered.
var _finger_lifted := false
var help_button: Button
var sound_button: Button
var music: Music
var undo_button: Button
# The positions Undo goes back to, the latest last (see remember_position).
var _undo: Array = []
var tutorial: Tutorial
var keyboard: Keyboard
var gamepad: Gamepad
var settings_dialog: SettingsDialog
var puzzle: PuzzleMode
var achievements: AchievementsDialog
# For the achievements: whether an arrow press made the last move, and whether
# this game has had a move taken back.
var _by_shift := false
var _undone := false
var size_button: Button
var hold_zoom: HoldZoom
var settings_button: Button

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
var rebuilt_pays_checkbox: CheckBox
var points_row: HBoxContainer
var points_label_x: Label
var points_label_o: Label
var win_mode_option: OptionButton
var points_target_spin: SpinBox
var points_target_label: Label
var notakto_boards_spin: SpinBox
var notakto_boards_label: Label
var pattern_warn_label: Label
# Per-pattern-kind dialog controls, keyed by GameLogic.KIND_*. Each entry is
# {"check": CheckBox, "points": SpinBox, "icon": PatternIcon} plus, for the
# edges kind, "count".
var pattern_controls: Dictionary = {}
# Tile kind -> the SpinBox for how many to scatter.
var tile_controls: Dictionary = {}
# The bonus power controls: item id -> SpinBox, relic id -> CheckBox.
var power_controls: Dictionary = {}
# Item or relic id -> the Label saying what it does.
var power_hints: Dictionary = {}
# Turns the New Game dialog to its page of powers and back.
var powers_button: Button
var preset_option: OptionButton
var preset_text: Label
# True while code is filling in the dialog, which then checks once at the end
# which preset it shows rather than at every control.
var _filling_dialog := false

# Cells to light up in each win condition's little diagram. All drawn on a 3x3
# so the shapes sit side by side and compare directly — they illustrate the
# shape, not the live board size or K value.
const PATTERN_DIAGRAMS := {
	GameLogic.KIND_LINE: [0, 1, 2],        # a row (also stands for cols/diagonals)
	GameLogic.KIND_CORNERS: [0, 2, 6, 8],  # the four corners
	GameLogic.KIND_EDGES: [1, 3, 5],       # three of the four side squares
	GameLogic.KIND_SQUARE: [0, 1, 3, 4],   # a 2x2 block
	GameLogic.KIND_DIAMOND: [1, 3, 5, 7],  # the four cells around the center
	# The run's reward shapes, drawn on their cards too.
	GameLogic.KIND_L: [0, 3, 6, 7],
	GameLogic.KIND_T: [0, 1, 2, 4],
	GameLogic.KIND_X: [0, 2, 4, 6, 8],
	GameLogic.KIND_RING: [0, 1, 2, 3, 5, 6, 7, 8],
	GameLogic.KIND_KNIGHT: [0, 5, 6],
}
var mnk_row: Container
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
# How big the New Game dialog is on a wide screen: with every option showing,
# and with just the preset (which is as tall as it needs).
const CONFIG_SIZE := Vector2i(1160, 660)
const CONFIG_SIZE_PRESET := Vector2i(600, 0)
# The text and control height while it shows only the preset, and the space
# between the lines of its lists. The whole preset list still fits the screen.
const MENU_TEXT := 26
const MENU_HEIGHT := 60
const MENU_LIST_GAP := 14
var more_button: Button
var puzzles_button: Button

# ---- Multiplayer (WebSocket relay) ----
# When `multiplayer_enabled` is true, input is gated by whose turn it is,
# and every user action is broadcast to everyone else via the Multiplayer
# autoload. `my_side` is the side this instance controls (1 = X, 2 = O, 0 = an
# observer, who only watches).
# `applying_remote` is true while we're processing an inbound network
# message, which suppresses re-broadcasting the action we're applying.
var multiplayer_enabled := false
var is_net_host := false
var my_side := 0
var applying_remote := false
# True while a move would have nowhere to go: someone's connection dropped, or
# the host's game hasn't reached us yet.
var mp_paused := false
# True once our board matches the host's. Always true for the host.
var mp_synced := false
# (Host) True once a guest has joined and the online game is under way.
var mp_started := false
# Counts the games in a room and goes with every move, so that one still on
# its way when the host starts a new game isn't played on the new board.
var mp_game := 0

var mp_host_button: Button
var mp_join_button: Button
var mp_lobby_edit: LineEdit
var mp_copy_button: Button
var mp_leave_button: Button
var mp_status_label: Label
# The chevron that opens and closes the online-play controls.
var mp_toggle: Button

func _ready() -> void:
	# The scene is drawn in the standard colors; apply() changes them below.
	CellScript.use_palette("classic")
	_add_symbol_font()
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
	# Hovering an arrow previews its shift on the board.
	for dir in _arrow_buttons():
		var arrow: Button = _arrow_buttons()[dir]
		arrow.mouse_entered.connect(_on_arrow_hovered.bind(dir))
		arrow.mouse_exited.connect(_on_arrow_unhovered.bind(dir))

	# The animation layer goes just above the board's layout, so the run's
	# map and dialogs still draw over it.
	board_fx = BoardFX.new()
	board_fx.name = "BoardFX"
	add_child(board_fx)
	move_child(board_fx, $VBox.get_index() + 1)
	board_fx.setup(self)
	music = Music.new()
	music.name = "Music"
	add_child(music)
	music.setup(self)
	sound_button = $VBox/ButtonRow/SoundButton
	sound_button.toggled.connect(_on_sound_toggled)
	help_button = $VBox/ButtonRow/HelpButton
	help_button.pressed.connect(func(): run_mode.show_help())
	undo_button = $VBox/ButtonRow/UndoButton
	undo_button.pressed.connect(_on_undo_pressed)
	tutorial = Tutorial.new()
	add_child(tutorial)
	tutorial.setup(self)
	puzzle = PuzzleMode.new()
	add_child(puzzle)
	puzzle.setup(self)
	achievements = AchievementsDialog.new()
	achievements.name = "AchievementsDialog"
	add_child(achievements)
	achievements.setup(self)
	keyboard = Keyboard.new()
	add_child(keyboard)
	keyboard.setup(self)
	gamepad = Gamepad.new()
	add_child(gamepad)
	gamepad.setup(self)
	add_child(WebApp.new())
	settings_dialog = SettingsDialog.new()
	settings_dialog.name = "SettingsDialog"
	add_child(settings_dialog)
	settings_dialog.setup(self)
	settings_button = $VBox/ButtonRow/SettingsButton
	settings_button.pressed.connect(settings_dialog.open)
	size_button = $VBox/ButtonRow/SizeButton
	size_button.toggled.connect(_on_size_toggled)
	hold_zoom = HoldZoom.new()
	add_child(hold_zoom)
	move_child(hold_zoom, board_fx.get_index() + 1)
	hold_zoom.setup(self)
	grid_container.gui_input.connect(_on_gap_input)

	# Config-dialog controls all live under ConfigDialog/ConfigScroll/ConfigBox in the scene.
	config_dialog = $ConfigDialog
	$ConfigDialog/ConfigScroll.add_child(TouchScroll.new())
	config_dialog.confirmed.connect(_on_start_game_pressed)
	# If the user cancels (X button, Escape, or Cancel), re-sync the dialog's
	# controls to the currently-applied state so stray edits don't leak.
	config_dialog.canceled.connect(_sync_ui_to_applied_state)

	shift_limit_spin = $ConfigDialog/ConfigScroll/ConfigBox/Columns/Left/ShiftLimitRow/ShiftLimitSpinBox
	shift_remaining_x = $VBox/ShiftRemainingRow/ShiftRemainingX
	shift_remaining_o = $VBox/ShiftRemainingRow/ShiftRemainingO
	max_shifts = int(shift_limit_spin.value)
	shifts_left = {1: max_shifts, 2: max_shifts}

	grid_size_option = $ConfigDialog/ConfigScroll/ConfigBox/Columns/Left/GridSizeRow/GridSizeOption
	grid_size_option.clear()
	grid_size_option.add_item("3x3", GridMode.THREE)
	grid_size_option.add_item("4x4", GridMode.FOUR)
	grid_size_option.add_item("MNK (custom)", GridMode.MNK)
	# Default selection matches current grid_mode.
	grid_size_option.select(grid_size_option.get_item_index(grid_mode))
	grid_size_option.item_selected.connect(_on_grid_size_selected)

	mnk_row = $ConfigDialog/ConfigScroll/ConfigBox/Columns/Left/MNKRow
	mnk_m_spin = $ConfigDialog/ConfigScroll/ConfigBox/Columns/Left/MNKRow/MSpin
	mnk_n_spin = $ConfigDialog/ConfigScroll/ConfigBox/Columns/Left/MNKRow/NSpin
	mnk_k_spin = $ConfigDialog/ConfigScroll/ConfigBox/Columns/Left/MNKRow/KSpin
	_refresh_mnk_row_visibility()

	bonus_option = $ConfigDialog/ConfigScroll/ConfigBox/Columns/Left/BonusRow/BonusOption
	bonus_option.clear()
	bonus_option.add_item("Off", BonusMode.OFF)
	bonus_option.add_item("Corners", BonusMode.CORNERS)
	bonus_option.add_item("Random", BonusMode.RANDOM)
	bonus_option.select(bonus_option.get_item_index(bonus_mode))

	arrows_end_turn_checkbox = $ConfigDialog/ConfigScroll/ConfigBox/Columns/Left/ArrowsEndTurnRow/ArrowsEndTurnCheckBox
	arrows_end_turn_checkbox.button_pressed = arrows_end_turn
	rebuilt_pays_checkbox = $ConfigDialog/ConfigScroll/ConfigBox/Columns/Left/RebuiltPaysRow/RebuiltPaysCheckBox
	rebuilt_pays_checkbox.button_pressed = rebuilt_pays

	opponent_option = $ConfigDialog/ConfigScroll/ConfigBox/TopRow/OpponentRow/OpponentOption
	opponent_option.clear()
	opponent_option.add_item("Human (hot-seat)", Opponent.HUMAN)
	opponent_option.add_item("Computer: Easy", Opponent.EASY)
	opponent_option.add_item("Computer: Medium", Opponent.MEDIUM)
	opponent_option.add_item("Computer: Hard", Opponent.HARD)
	opponent_option.select(opponent_option.get_item_index(ai_level))
	side_option = $ConfigDialog/ConfigScroll/ConfigBox/Columns/Left/SideRow/SideOption
	starter_option = $ConfigDialog/ConfigScroll/ConfigBox/Columns/Left/SideRow/StarterOption
	for option in [side_option, starter_option]:
		option.clear()
		option.add_item("X", 1)
		option.add_item("O", 2)
	starter_option.add_item("Take turns", TAKE_TURNS)
	side_option.item_selected.connect(_on_pattern_control_changed.unbind(1))
	starter_option.item_selected.connect(_on_pattern_control_changed.unbind(1))

	points_row = $VBox/PointsRow
	points_label_x = $VBox/PointsRow/PointsX
	points_label_o = $VBox/PointsRow/PointsO

	# Win-condition / scoring controls.
	win_mode_option = $ConfigDialog/ConfigScroll/ConfigBox/Columns/Left/WinRuleRow/WinModeOption
	win_mode_option.clear()
	win_mode_option.add_item("First win condition", WinMode.FIRST)
	win_mode_option.add_item("Points target", WinMode.POINTS)
	win_mode_option.add_item("Notakto", WinMode.NOTAKTO)
	win_mode_option.select(win_mode_option.get_item_index(win_mode))
	win_mode_option.item_selected.connect(_on_win_mode_selected)
	points_target_label = $ConfigDialog/ConfigScroll/ConfigBox/Columns/Left/WinRuleRow/PointsTargetLabel
	points_target_spin = $ConfigDialog/ConfigScroll/ConfigBox/Columns/Left/WinRuleRow/PointsTargetSpinBox
	points_target_spin.value = float(points_target)
	notakto_boards_label = $ConfigDialog/ConfigScroll/ConfigBox/Columns/Left/WinRuleRow/NotaktoBoardsLabel
	notakto_boards_spin = $ConfigDialog/ConfigScroll/ConfigBox/Columns/Left/WinRuleRow/NotaktoBoardsSpinBox
	notakto_boards_spin.max_value = GameLogic.NOTAKTO_MAX_BOARDS
	pattern_warn_label = $ConfigDialog/ConfigScroll/ConfigBox/PatternWarnRow/PatternWarnLabel

	var grid := $ConfigDialog/ConfigScroll/ConfigBox/Columns/Right/PatternGrid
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
	var reward_rows := {
		GameLogic.KIND_L: "L", GameLogic.KIND_T: "T", GameLogic.KIND_X: "X",
		GameLogic.KIND_RING: "Ring", GameLogic.KIND_KNIGHT: "Knight",
	}
	for kind in reward_rows:
		pattern_controls[kind] = {
			"check": grid.get_node(reward_rows[kind] + "Check"),
			"points": grid.get_node(reward_rows[kind] + "PointsSpin"),
			"icon": grid.get_node(reward_rows[kind] + "Icon"),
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
	_build_tile_controls()
	_build_power_controls()
	_setup_presets()
	_sync_ui_to_applied_state()

	turn_x_box = $VBox/TurnIndicatorRow/TurnXBox
	turn_o_box = $VBox/TurnIndicatorRow/TurnOBox
	turn_x_label = $VBox/TurnIndicatorRow/TurnXBox/TurnXLabel
	turn_o_label = $VBox/TurnIndicatorRow/TurnOBox/TurnOLabel

	# Run mode: the run bar, the Start Run button, and the run's dialogs and
	# map, wired up by its own script.
	run_mode = $RunMode
	run_mode.setup(self)

	# Multiplayer UI + autoload wiring.
	mp_host_button = $VBox/MPRow/HostButton
	mp_join_button = $VBox/MPRow/JoinButton
	mp_lobby_edit = $VBox/MPRow/LobbyIdEdit
	mp_copy_button = $VBox/MPRow/CopyButton
	mp_leave_button = $VBox/MPRow/LeaveButton
	mp_status_label = $VBox/MPStatusLabel
	mp_toggle = $VBox/MPToggle
	mp_toggle.toggled.connect(func(_open: bool): _refresh_mp_section())
	mp_host_button.pressed.connect(_on_host_pressed)
	mp_join_button.pressed.connect(_on_join_pressed)
	mp_copy_button.pressed.connect(_on_copy_pressed)
	mp_leave_button.pressed.connect(_on_leave_pressed)
	Multiplayer.joined.connect(_on_mp_joined)
	Multiplayer.presence_changed.connect(_on_mp_presence_changed)
	Multiplayer.sync_requested.connect(_on_mp_sync_requested)
	Multiplayer.message_received.connect(_on_mp_message)
	Multiplayer.connection_lost.connect(_on_mp_connection_lost)
	Multiplayer.ended.connect(_on_mp_disconnected)
	if not Multiplayer.is_relay_configured():
		mp_status_label.text = "Online play isn't set up yet: this build has no relay server."

	layout = ScreenLayout.new()
	add_child(layout)
	layout.setup(self)

	_rebuild_board()
	_init_bonuses(_bonus_indices(bonus_mode))
	_refresh_bonus_icons()
	_update_shift_ui()
	_update_points_ui()
	_refresh_turn_indicator()
	run_mode.update_run_ui()
	_update_mp_ui()
	_before_notakto = _capture_settings()
	_restore_free_play()
	settings_dialog.apply()
	achievements.catch_up()

	# Opened from a shared link: go straight to that game.
	_open_page_link()
	tutorial.offer.call_deferred()
	SessionLink.on_page_code_changed(_open_page_link)

# Godot's built-in font has no arrows, stars, hearts or ticks. On a desktop it
# borrows them from the system's fonts, but a browser has none to lend and
# shows boxes instead, so the game brings its own.
func _add_symbol_font() -> void:
	var font := ThemeDB.get_default_theme().default_font
	if font == null:
		font = ThemeDB.fallback_font
	for bundled in [SYMBOL_FONT, JAPANESE_FONT]:
		if not font.fallbacks.has(bundled):
			var fallbacks := font.fallbacks.duplicate()
			fallbacks.append(bundled)
			font.fallbacks = fallbacks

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
#
# Not in a browser: there the page sizes the canvas, and resizing the window
# as well leaves black strips and puts clicks in the wrong place.
func _fit_window_to_screen() -> void:
	if OS.has_feature("web"):
		return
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
	_preview_cell = -1

	grid_container.columns = grid_cols
	var total := grid_cols * grid_rows
	board = []
	board.resize(total)
	for i in range(total):
		board[i] = 0

	for i in range(total):
		var b := Button.new()
		b.set_script(CellScript)
		grid_container.add_child(b)
		b.setup(i)
		b.pressed.connect(_on_cell_clicked.bind(i))
		b.gui_input.connect(hold_zoom.on_cell_input.bind(b))
		b.gui_input.connect(_on_cell_input.bind(i))
		b.mouse_entered.connect(_on_cell_hovered.bind(i))
		b.mouse_exited.connect(_on_cell_unhovered.bind(i))
		b.focus_exited.connect(_on_cell_unhovered.bind(i))
		cells.append(b)
	keyboard.on_new_board()
	hold_zoom.cancel()
	# The layout sizes the cells to fill the screen.
	layout.fit()
	layout.queue_fit()

	_rebuild_patterns()

# Regenerate the scored win-condition set for the current dimensions and
# pattern config. Split out from _rebuild_board because the patterns can
# change while the dimensions stay put (the user ticks "Four corners" on the
# same 3x3 board), and clears the round's claim bookkeeping either way — a
# banked pattern id is only meaningful against the set it came from.
#
# In a run each side has its own shapes (`run_mode.round_shape_configs`), so
# each side's set is built separately, tagged with its owner, and the two
# lists are joined.
func _rebuild_patterns() -> void:
	var side_configs: Dictionary = run_mode.round_shape_configs
	if side_configs.is_empty():
		win_patterns = GameLogic.build_patterns(grid_cols, grid_rows, win_length, pattern_config)
	else:
		win_patterns = []
		for player in [1, 2]:
			win_patterns.append_array(GameLogic.build_patterns(
				grid_cols, grid_rows, win_length, side_configs.get(player, {}), player))
	# Terrain: no shape through a wall, pit or gap, and +1 per gold cell.
	win_patterns = GameLogic.apply_tiles(win_patterns, tiles)
	# A run's curses can take shapes away (Crooked Lines: your diagonals).
	win_patterns = run_mode.apply_curses(win_patterns)
	if not rebuilt_pays:
		GameLogic.score_once(win_patterns)
	claimed_patterns = {1: {}, 2: {}}
	paid_shapes = []
	run_mode.update_free_shapes()

# ---------------------------------------------------------------------------
# Play & shift
# ---------------------------------------------------------------------------

func _on_cell_clicked(index: int) -> void:
	if not hold_zoom.takes_click():
		_on_cell_pressed(index)

# How far a press in a gap can slide and still count as a tap.
const TAP_SLIP := 20.0
# Where a press in a gap between squares went down, or INF when there's none.
var _gap_press := Vector2.INF

# The gaps between squares belong to the grid. A tap in one plays the square
# nearest to it.
func _on_gap_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if event.pressed:
		_gap_press = event.position
		return
	var slip: float = _gap_press.distance_to(event.position)
	if slip <= TAP_SLIP:
		_tap_near(grid_container.get_global_transform() * _gap_press)
	_gap_press = Vector2.INF

# A finger that lands on a square and rolls into the gap beside it still means
# that square, though its button lets go once the finger is off it.
func _on_cell_input(event: InputEvent, index: int) -> void:
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT or event.pressed:
		return
	var cell: Button = cells[index]
	# Still held as far as the button knows, so it will play this itself.
	if cell.get_draw_mode() in [BaseButton.DRAW_PRESSED, BaseButton.DRAW_HOVER_PRESSED]:
		return
	var at: Vector2 = cell.get_global_transform() * event.position
	if not Rect2(Vector2.ZERO, cell.size).has_point(event.position) and hold_zoom.cell_at(at) == index:
		_tap_near(at)

func _tap_near(at: Vector2) -> void:
	var index := hold_zoom.cell_at(at)
	if index >= 0 and not cells[index].disabled:
		_on_cell_clicked(index)

# The button that gives the board all the room there is.
func _on_size_toggled(on: bool) -> void:
	run_mode.profile.big_board = on
	run_mode.profile.save()
	layout.relayout()

func _on_cell_pressed(index: int) -> void:
	if tutorial.blocks_cell(index) or puzzle.blocks():
		return
	# A run's item waiting for a target takes the click instead of a placement.
	if run_mode.take_click(index):
		return
	if game_over:
		return
	if board[index] != 0:
		# Under a run's fog a hidden mark still blocks the cell; the run says so.
		run_mode.on_taken_cell_clicked(index)
		return
	# Walls, pits and gaps can't take a mark.
	if not GameLogic.is_open(tiles, index):
		return
	# Nor can a dead Notakto board.
	if is_dead_cell(index):
		return
	# While the computer is on move, clicks are ignored; its own move comes
	# through here with _ai_acting set.
	if _is_ai_turn() and not _ai_acting:
		return
	# In a network game, only the local side's player can initiate a move;
	# moves received from the opponent arrive through _on_mp_message with
	# applying_remote=true and bypass this gate.
	if multiplayer_enabled and not applying_remote:
		if current_player != my_side or mp_paused:
			return
		Multiplayer.send({"t": "click", "i": index, "g": mp_game})
	# Under the Gravity boss rule the mark falls to where it lands, and can't
	# go down at all (-1) when it would fall into a hole.
	var clicked := index
	index = run_mode.landing_cell(index)
	if index < 0:
		# Show the mark falling into the hole, so it's clear why not.
		if not _ai_acting and run_mode.boss_rule == "gravity":
			var drop := BoardMotion.drop_path(board, grid_cols, grid_rows, clicked, tiles)
			if int(drop.get("to", 0)) < 0:
				board_fx.play_failed_drop(board, clicked, drop["path"], current_player)
		return
	remember_position()
	var before: Array = board.duplicate()
	run_mode.note_placement(index, current_player)
	# In Notakto everyone's mark is the same X.
	var mark := 1 if is_notakto() else current_player
	board[index] = mark
	_show_mark(index)
	board_fx.play_place(before, clicked, index, mark, current_player)
	placed_cell = index
	# A trap hands the other side a point, once, then it's plain ground.
	if GameLogic.tile_at(tiles, index) == GameLogic.TILE_TRAP:
		var other := 3 - current_player
		round_points[other] = int(round_points.get(other, 0)) + 1
		tiles[index] = ""
		cells[index].set_tile("")
		cells[index].set_mark(current_player)
		_pending_notes.append(Lang.t("Trap! %s +1", ("X" if other == 1 else "O")))
		board_fx.play_trap(index, other)
	# A run's Anchor relic may bolt the mark where it stands.
	run_mode.after_placement(index, current_player)
	# If this cell was armed with a bonus ★, grant the current player +1
	# arrow use and consume the bonus. Note: the bonus only triggers on
	# direct placement (cell click), not when a piece is shifted onto an
	# armed cell, because shifts don't call _on_cell_pressed.
	if bonus_armed.get(index, false):
		bonus_armed[index] = false
		# A run's Star Seeker relic doubles what a ★ gives you.
		var gain := run_mode.star_gain(current_player)
		shifts_left[current_player] = shifts_left.get(current_player, 0) + gain
	_refresh_bonus_icons()
	# An extra placement in a run (First Strike, Double Move, the Twins'
	# second mark) keeps the turn going.
	_resolve_board(not run_mode.use_extra_placement(current_player))
	_save_online_game()
	tutorial.on_moved()
	puzzle.on_moved(clicked)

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
	_by_shift = by_shift
	# It's always your turn in a puzzle.
	advance_turn = advance_turn and not puzzle.active
	var points_before: Dictionary = round_points.duplicate()
	# The scoring rules themselves live in GameLogic.resolve_round, shared with
	# the computer opponent. Here we just adopt the result.
	var result: Dictionary
	if is_notakto():
		result = GameLogic.resolve_notakto(board, win_patterns, notakto_boards, mover)
		var already := _dead_boards
		_refresh_dead_boards()
		for at in _dead_boards:
			if notakto_boards > 1 and not already.has(at):
				_pending_notes.append(Lang.t("Board %d is dead", (at + 1)))
	else:
		result = GameLogic.resolve_round(
			board, win_patterns, claimed_patterns, round_points,
			win_mode == WinMode.POINTS, targets(), current_player, tiles, {
				"opening": advance_turn and not GameLogic.tend_fires(board, tiles, fires)["burnt"].is_empty(),
				"shifts_left": shifts_left, "cols": grid_cols, "rows": grid_rows,
				"next": 3 - current_player if advance_turn else current_player,
				"wrap": run_mode.wrap_players(),
			})
	var placed := placed_cell
	placed_cell = -1
	var was: Array = _slid_from
	_slid_from = []
	if placed >= 0:
		was = board.duplicate()
		was[placed] = 0
	round_points = result["points"]
	claimed_patterns = result["claimed"]
	# The payouts arrive most valuable first, so the status note leads with
	# the best of a simultaneous batch.
	var notes: Array = _pending_notes.duplicate()
	_pending_notes.clear()
	for entry in result["awarded"]:
		notes.append(_score_note(int(entry["player"]), entry["pattern"]))
		var made: Array = GameLogic.pattern_cells(entry["pattern"]).duplicate()
		var paid := {"player": int(entry["player"]), "name": GameLogic.pattern_name(entry["pattern"]),
			"points": GameLogic.pattern_points(entry["pattern"]), "cells": made, "at": made}
		paid_shapes.append(paid)
		board_fx.play_score(made, paid["player"], paid["points"], paid["name"])
	if _against_computer() and mover != ai_side \
			and result["awarded"].filter(func(entry): return int(entry["player"]) == mover).size() >= 3:
		achievements.earn(["triple"])
	# A shape you finished that pays nothing says why.
	var unscored := run_mode.unscored_note(mover, was, result["awarded"])
	if unscored != "":
		notes.append(unscored)
	# What a run adds once the board is scored: the Banker's toll, Momentum
	# handing back an arrow that scored.
	notes.append_array(run_mode.after_scoring(mover, points_before, by_shift))
	# The computer replies within half a second, so its move adds to the note
	# rather than wiping what you just scored before you can read it.
	var replying: bool = mover == ai_side and ai_level != Opponent.HUMAN and not multiplayer_enabled
	if (replying or _keep_note) and last_score_note != "":
		notes.push_front(last_score_note)
	_keep_note = false
	last_score_note = Lang.list(notes)

	var winner: int = int(result["winner"])
	if winner != 0:
		_end_round(winner)
		return

	if advance_turn:
		current_player = 2 if current_player == 1 else 1
		_tend_fires()
		# A run counts the turn: extra placements run out, the Twins' extra
		# mark comes round, and a Quake or a Closing In wall may go off. One
		# that does has re-scored the board and finished the turn itself.
		_keep_note = true
		var finished := run_mode.on_turn_passed()
		_keep_note = false
		if finished:
			return
	# On a full board only an arrow can be played, so a side that has none (or
	# is ahead, and needn't) is passed over.
	var full_turn := int(result["turn"])
	if full_turn != 0:
		if full_turn != current_player:
			current_player = full_turn
			run_mode.on_turn_skipped()
	_update_status()
	_update_shift_ui()
	_update_points_ui()
	_refresh_turn_indicator()
	run_mode.save_board()
	# Keep this last: with no move delay (the tests) the computer replies
	# synchronously, re-entering this function for its own move.
	_maybe_schedule_ai()

# The turn is over: every piece on a fire tile is a turn closer to burning up,
# and the ones whose time has come are gone. What they scored stays scored.
func _tend_fires() -> void:
	if not tiles.has(GameLogic.TILE_FIRE):
		return
	var tended := GameLogic.tend_fires(board, tiles, fires)
	fires = tended["fires"]
	for index in tended["burnt"]:
		var note := Lang.t("%s burned up", ("X" if int(board[index]) == 1 else "O"))
		last_score_note = note if last_score_note == "" else "%s, %s" % [last_score_note, note]
		var before := board.duplicate()
		board[index] = 0
		_refresh_cells()
		board_fx.play_burn(before, index)
	if not tended["burnt"].is_empty():
		GameLogic.refresh_claims(claimed_patterns, board, GameLogic.completed_patterns(board, win_patterns))
		_refresh_bonus_icons()
	_show_fires()

# Put the countdowns on the fire tiles.
func _show_fires() -> void:
	for i in range(mini(tiles.size(), cells.size())):
		if String(tiles[i]) == GameLogic.TILE_FIRE:
			var fire: Array = fires.get(i, [0, 0])
			var burning: bool = int(fire[1]) == int(board[i]) and not cells[i].fogged
			cells[i].set_fuse(int(fire[0]) if burning else 0)

# "X +2 Four corners" — one scoring event, for the status line.
func _score_note(player: int, pattern: Variant) -> String:
	var pname := "X" if player == 1 else "O"
	return "%s +%d %s" % [pname, GameLogic.pattern_points(pattern), Lang.t(GameLogic.pattern_name(pattern))]

# Close out the round: -1 for a draw, otherwise the winning mark.
func _end_round(winner: int) -> void:
	game_over = true
	# A run drops a pending item or extra placement, and lifts its fog so
	# the whole board can be seen.
	run_mode.on_round_ending()
	if winner == -1:
		scores["draw"] += 1
	else:
		scores[winner] += 1
	if not run_mode.is_active() and not multiplayer_enabled:
		_next_first = 3 - first_player
	_show_scores()
	_show_round_result(winner)
	if _against_computer() and winner == 3 - ai_side:
		achievements.earn(Achievements.for_win({"by_arrow": _by_shift, "hard": ai_level == Opponent.HARD,
			"k": win_length, "notakto": is_notakto(), "run": run_mode.is_active(), "undone": _undone}))
	# A run records the round; its result screen follows.
	run_mode.on_round_over(winner)

# The points each side needs. The same, unless a run gives the computer less to do.
func targets() -> Dictionary:
	var theirs: int = run_mode.computer_target
	return {1: points_target, 2: theirs if theirs > 0 else points_target}

func _against_computer() -> bool:
	return ai_level != Opponent.HUMAN and not (multiplayer_enabled or tutorial.active or puzzle.active)

func _show_scores() -> void:
	score_x.text = str(scores[1])
	score_o.text = str(scores[2])
	score_draw.text = str(scores["draw"])

# Show how the finished round came out: -1 for a draw, or the winning mark.
func _show_round_result(winner: int) -> void:
	round_winner = winner
	if winner == -1:
		status_label.text = "It's a draw!"
		status_label.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
	else:
		var pname := player_name(winner)
		var text := Lang.t("You win!") if pname == "You" else Lang.t("%s wins!", pname)
		if win_mode == WinMode.POINTS and not paid_shapes.is_empty():
			text = "%s %d–%d%s" % [text.trim_suffix("!"), round_points[winner], round_points[3 - winner], _tally(winner)]
		elif last_score_note != "":
			text = "%s — %s" % [last_score_note, text]
		status_label.text = text
		var col := CellScript.color_x if winner == 1 else CellScript.color_o
		status_label.add_theme_color_override("font_color", col)
		_highlight_winner(winner)
	_disable_all_cells()
	_update_shift_ui()
	_update_points_ui()
	_refresh_turn_indicator()

# Shift all pieces on the board in a direction, working on any N x N board.
# Pieces that slide off the edge are removed. Uses the current player's
# arrow budget.
func _on_shift(direction: String) -> void:
	if game_over or tutorial.blocks_shift(direction) or puzzle.blocks():
		return
	# A run's Nudge, with its cell picked, takes the press: just that row or
	# column slides, and no arrow is spent.
	if run_mode.take_shift(direction):
		return
	if shifts_left.get(current_player, 0) <= 0:
		return
	if _is_ai_turn() and not _ai_acting:
		return
	# Only the side whose turn it is may press arrows; remote shifts arrive
	# via _on_mp_message with applying_remote=true.
	if multiplayer_enabled and not applying_remote:
		if current_player != my_side or mp_paused:
			return
		Multiplayer.send({"t": "shift", "d": direction, "g": mp_game})

	remember_position()
	run_mode.on_shift(current_player)
	var again := not is_notakto() and not puzzle.active \
		and GameLogic.arrow_keeps_turn(board, tiles, shifts_left, current_player)
	if again and arrows_end_turn:
		_pending_notes.append(Lang.t("%s is out of arrows", player_name(3 - current_player)) if player_name(3 - current_player) != "You"
			else Lang.t("You're out of arrows"))
	shifts_left[current_player] -= 1

	# The slide itself is pure board math, shared with the computer opponent.
	# Wraparound pieces come back in on the far edge instead of falling off.
	slide_board(direction)
	# After pieces move, update the bonus icons — they should show only on
	# empty, still-armed corner cells.
	_refresh_bonus_icons()

	# After pieces move, score the new board and check for a winner. A shift
	# only ends the turn when the "arrows end turn" rule is on.
	_resolve_board(arrows_end_turn and not again and not run_mode.free_shift(current_player), true)
	_save_online_game()
	tutorial.on_moved()
	puzzle.on_moved(direction)

# Slide the marks one cell in `direction` and show it: an arrow press, a Quake
# when `quake`, or a Nudge's one row or column through `only_cell`.
func slide_board(direction: String, quake: bool = false, only_cell: int = -1) -> void:
	var before: Array = board.duplicate()
	var wraps := run_mode.wrap_players()
	var ground := _slide_tiles()
	board = GameLogic.shift_board(before, grid_cols, grid_rows, direction, wraps, ground, only_cell)
	var trips := BoardMotion.shift_moves(before, grid_cols, grid_rows, direction, wraps, ground, only_cell)
	# Only a slide someone chose has to account for what it didn't score.
	_slid_from = [] if quake else before
	carry_claims(BoardMotion.moved_cells(trips))
	_refresh_cells()
	board_fx.play_shift(before, trips, direction, quake)

# Marks have moved (cell -> cell, or -1 when lost): what they've been paid for
# goes with them.
func carry_claims(moved: Dictionary) -> void:
	claimed_patterns = GameLogic.carry_claims(claimed_patterns, moved)
	for paid in paid_shapes:
		var now: Array = paid["cells"].map(func(idx): return int(moved.get(idx, idx)))
		paid["cells"] = [] if now.has(-1) else now
	fires = GameLogic.carry_fires(fires, moved)

# ---------------------------------------------------------------------------
# Arrow preview
# ---------------------------------------------------------------------------
#
# While the mouse is over an arrow the player could press, the board shows
# where every piece would end up: GameLogic.shift_board with the same wrap and
# terrain arguments _on_shift passes, worked out again after every move so it
# never goes stale. Under Fog it only knows the marks you can see, so it can't
# give a hidden one away.

func _arrow_buttons() -> Dictionary:
	return {
		"up": shift_up_button,
		"down": shift_down_button,
		"left": shift_left_button,
		"right": shift_right_button,
	}

# Touch reaches us as emulated mouse events. Lifting the finger sends no
# mouse_exited, so without this the arrow just tapped would go on previewing
# on the next turn.
func _input(event: InputEvent) -> void:
	if not event is InputEventMouse:
		return
	var lifted: bool = event.device == InputEvent.DEVICE_ID_EMULATION \
		and event is InputEventMouseButton and not event.pressed
	if lifted != _finger_lifted:
		_finger_lifted = lifted
		_refresh_preview()

func _on_arrow_hovered(direction: String) -> void:
	_preview_dir = direction
	_refresh_preview()

# The keyboard has moved onto an arrow, wherever the mouse or a finger is.
func preview_from_keyboard(direction: String) -> void:
	_finger_lifted = false
	_on_arrow_hovered(direction)

func _on_arrow_unhovered(direction: String) -> void:
	if _preview_dir == direction:
		_preview_dir = ""
	_refresh_preview()

func _on_cell_hovered(index: int) -> void:
	_preview_cell = index
	_refresh_preview()

# The keyboard's cursor has moved onto a cell.
func preview_cell_from_keyboard(index: int) -> void:
	_finger_lifted = false
	_on_cell_hovered(index)

func _on_cell_unhovered(index: int) -> void:
	if _preview_cell == index:
		_preview_cell = -1
		_refresh_preview()

# Show, update or take down the preview for the arrow or the cell under the
# mouse, with what the move would score.
func _refresh_preview() -> void:
	if board_fx == null:
		return
	var arrow: Button = _arrow_buttons().get(_preview_dir, null)
	if _finger_lifted or arrow == null or arrow.disabled or game_over or cells.size() != board.size():
		board_fx.hide_preview()
		board_fx.show_forecast(_cell_forecast())
		return
	var seen := _visible_board()
	var wraps := run_mode.wrap_players()
	# With a Nudge picked, only its row or column would move.
	var only := run_mode.nudge_cell()
	var ground := _slide_tiles()
	var after := GameLogic.shift_board(seen, grid_cols, grid_rows, _preview_dir, wraps, ground, only)
	var trips := BoardMotion.shift_moves(seen, grid_cols, grid_rows, _preview_dir, wraps, ground, only)
	board_fx.show_preview(seen, after, trips, _preview_dir)
	board_fx.show_forecast(_forecast(seen, after, GameLogic.carry_claims(claimed_patterns, BoardMotion.moved_cells(trips))))

# What a mark on the cell under the mouse would score, or {} when nothing can
# be placed there now.
func _cell_forecast() -> Dictionary:
	if _preview_cell < 0 or _preview_cell >= cells.size() or cells.size() != board.size():
		return {}
	if _finger_lifted or game_over or cells[_preview_cell].disabled or _is_ai_turn() or run_mode.is_aiming():
		return {}
	if multiplayer_enabled and (current_player != my_side or mp_paused):
		return {}
	if tutorial.blocks_cell(_preview_cell) or puzzle.blocks():
		return {}
	var at := run_mode.landing_cell(_preview_cell)
	var seen := _visible_board()
	if at < 0 or int(seen[at]) != 0:
		return {}
	var after := seen.duplicate()
	after[at] = current_player
	return _forecast(seen, after, claimed_patterns)

# What the player on turn's move from `seen` to `after` would score, by the
# rules the move itself will be scored with: "paid", the shapes that would pay
# either side, and "unpaid", one of theirs that wouldn't and why (see
# RunController.unpaid_shape). Only a game played for points needs it: in the
# others any finished shape settles it.
func _forecast(seen: Array, after: Array, claimed: Dictionary) -> Dictionary:
	if win_mode != WinMode.POINTS:
		return {}
	var result := GameLogic.resolve_round(after, win_patterns, claimed, round_points, true, targets(), current_player)
	var paid: Array = result["awarded"].map(func(entry): return {"player": int(entry["player"]),
		"name": GameLogic.pattern_name(entry["pattern"]), "points": GameLogic.pattern_points(entry["pattern"]),
		"cells": GameLogic.pattern_cells(entry["pattern"])})
	return {"paid": paid,
		"unpaid": run_mode.unpaid_shape(current_player, seen, after, result["claimed"], result["awarded"])}

# The board as the player can see it: a mark hidden in the Fog counts as an
# empty cell.
func _visible_board() -> Array:
	var seen: Array = board.duplicate()
	for i in range(mini(seen.size(), cells.size())):
		if cells[i].fogged:
			seen[i] = 0
	return seen

# Change the two sides' colors: everything on screen now, and everything drawn
# from here on.
func show_palette(id: String) -> void:
	var old := [CellScript.color_x, CellScript.color_o, CellScript.color_win_x, CellScript.color_win_o]
	CellScript.use_palette(id)
	var now := [CellScript.color_x, CellScript.color_o, CellScript.color_win_x, CellScript.color_win_o]
	if old == now:
		return
	for control in find_children("*", "Control", true, false):
		for key in ["font_color", "font_disabled_color"]:
			if control.has_theme_color_override(key):
				var at := old.find(control.get_theme_color(key))
				if at >= 0:
					control.add_theme_color_override(key, now[at])
		for key in ["normal", "hover", "disabled", "panel"]:
			var style: StyleBoxFlat = control.get_theme_stylebox(key) as StyleBoxFlat if control.has_theme_stylebox_override(key) else null
			if style == null:
				continue
			if old.has(style.border_color):
				style.border_color = now[old.find(style.border_color)]
			if old.has(style.bg_color):
				style.bg_color = now[old.find(style.bg_color)]
		control.queue_redraw()
	_refresh_turn_indicator()

# The speaker silences the effects and the music, and brings back whichever of
# them Settings has on, or both if that's neither.
func _on_sound_toggled(on: bool) -> void:
	var profile: Profile = run_mode.profile
	profile.muted = not on
	if on and not (profile.sound or profile.music):
		profile.sound = true
		profile.music = true
	profile.save()
	apply_sound()

# Put the profile's sound settings into effect.
func apply_sound() -> void:
	var profile: Profile = run_mode.profile
	board_fx.sound_on = profile.sound and not profile.muted
	music.on = profile.music
	music.muted = profile.muted
	var on := not profile.muted and (profile.sound or profile.music)
	sound_button.set_pressed_no_signal(on)
	sound_button.queue_redraw()
	sound_button.tooltip_text = "Sound is on" if on else "Sound is off"

# ---------------------------------------------------------------------------
# Computer opponent
# ---------------------------------------------------------------------------

# True when the side on move is played by the computer.
func _is_ai_turn() -> bool:
	return (
		ai_level != Opponent.HUMAN
		and not multiplayer_enabled
		and not game_over
		and current_player == ai_side)

# If the computer is on move, have it move: after `ai_move_delay` seconds, or
# right away when the delay is 0.
func _maybe_schedule_ai() -> void:
	# The tutorial makes the other side's moves itself.
	if not _is_ai_turn() or tutorial.active:
		return
	_ai_token += 1
	var token := _ai_token
	if ai_move_delay <= 0.0 or not is_inside_tree():
		_take_ai_turn(token)
	else:
		get_tree().create_timer(ai_move_delay).timeout.connect(_take_ai_turn.bind(token, _ai_pause.bind(token)))

# Ask AIPlayer for a move and play it through the normal handlers. `token`
# drops a move scheduled for a board that has since been replaced. With a
# `pause` (see AIPlayer.think_move) the thinking is spread over as many frames
# as it needs; without one it's all done before this returns.
func _take_ai_turn(token: int, pause := Callable()) -> void:
	if token != _ai_token or not _is_ai_turn():
		return
	var armed: Array = []
	for idx in bonus_armed:
		if bonus_armed[idx]:
			armed.append(int(idx))
	var state := _ai_state(armed)
	_ai_think_from = Time.get_ticks_msec()
	# In a run the round's rival may move in the computer's place (the
	# Twins' random second mark) or change the move it picks (the Mirror).
	var move: Dictionary = run_mode.rival_move()
	if move.is_empty() and await run_mode.ai_use_item(state, pause):
		return
	# The board may have been replaced while it thought.
	if token != _ai_token:
		return
	if move.is_empty():
		move = run_mode.ai_planned_move()
	if move.is_empty():
		move = await AIPlayer.think_move(state, ai_rng, pause)
	if token != _ai_token:
		return
	move = run_mode.adjust_ai_move(state, move)
	if move.is_empty():
		return
	_ai_acting = true
	match String(move["type"]):
		"shift":
			_on_shift(String(move["dir"]))
		"steal":
			# Only a run's Thief has a steal to make.
			run_mode.ai_steal(int(move["index"]))
		_:
			_on_cell_pressed(int(move["index"]))
	_ai_acting = false

# The computer's breather while it thinks: waits for the next frame once it has
# thought for ai_think_ms. False when the move is no longer wanted.
func _ai_pause(token: int) -> bool:
	if Time.get_ticks_msec() - _ai_think_from >= ai_think_ms:
		if not is_inside_tree():
			return false
		await get_tree().process_frame
		_ai_think_from = Time.get_ticks_msec()
	return token == _ai_token and _is_ai_turn()

# What AIPlayer is told about the round, with a run round's rival and boss
# rule.
func _ai_state(armed: Array) -> Dictionary:
	return {
		"board": board,
		"cols": grid_cols,
		"rows": grid_rows,
		"patterns": win_patterns,
		"claimed": claimed_patterns,
		"round_points": round_points,
		"points_mode": win_mode == WinMode.POINTS,
		"target": targets(),
		"player": ai_side,
		"shifts_left": shifts_left,
		"arrows_end_turn": arrows_end_turn,
		"difficulty": ai_level,
		"bonus_cells": armed,
		"wrap_players": run_mode.wrap_players(),
		"tiles": tiles,
		"fires": fires,
		"gravity": run_mode.boss_rule == "gravity",
		"steals_left": run_mode.steals_left,
		"notakto_boards": notakto_boards if is_notakto() else 0,
		"shift_cost": RunState.SHIFTER_SHIFT_COST if run_mode.rival == "shifter" else AIPlayer.SHIFT_COST,
	}

# The language has changed. Plain text looks after itself; this does again
# whatever was put together from parts.
func refresh_text() -> void:
	for i in range(GamePresets.LIST.size()):
		preset_option.set_item_text(i + 1, GamePresets.title(GamePresets.LIST[i]))
	_label_powers_button()
	if not game_over:
		_update_status()
	_update_shift_ui()
	_update_points_ui()
	_refresh_turn_indicator()
	_update_mp_ui()
	run_mode.update_run_ui()
	run_mode.relayout()
	if puzzle.active:
		puzzle._show()
	if tutorial.active:
		tutorial._show()
	layout.queue_fit()

# A one-off line in the status bar that doesn't change the game.
func _show_hint(text: String) -> void:
	status_label.text = text
	status_label.add_theme_color_override("font_color", Color(0.8, 0.8, 0.85))

# ---------------------------------------------------------------------------
# Settings snapshots
# ---------------------------------------------------------------------------
#
# A whole game setup as one Dictionary. A run uses these to set up each of its
# rounds and to put the free-play game back when it ends.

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
		"rebuilt_pays": rebuilt_pays,
		"win_mode": win_mode,
		"points_target": points_target,
		"notakto_boards": notakto_boards,
		"pattern_config": pattern_config.duplicate(true),
		"tiles": tile_counts.duplicate(),
		"powers": powers.duplicate(),
		"ai_level": ai_level,
		"your_side": your_side,
		"starter": starter,
	}

# ---------------------------------------------------------------------------
# Undo
# ---------------------------------------------------------------------------
#
# Free play only: a run is played for keeps, and an online game is someone
# else's too. Against the computer it goes back to before your last move, which
# takes its reply back as well.

# Everything about the game on the board that a move can change.
func _position() -> Dictionary:
	return {
		"board": board,
		"tiles": tiles,
		"fires": fires,
		"stars": bonus_armed,
		"player": current_player,
		"over": game_over,
		"winner": round_winner,
		"note": last_score_note,
		"shifts": shifts_left,
		"points": round_points,
		"claimed": claimed_patterns,
		"paid": paid_shapes,
		"scores": scores,
		"next_first": _next_first,
		"powers": run_mode.power_state(),
		# So that the same move gets the same answer.
		"dice": ai_rng.state,
	}.duplicate(true)

# Put back what _position gave, for a game with the same settings.
func _restore_position(at: Dictionary) -> void:
	# Whatever the computer was about to do, or the board was still showing, is off.
	_ai_token += 1
	run_mode._cancel_targeting()
	board_fx.clear()
	_pending_notes.clear()
	tiles = at["tiles"]
	board = at["board"]
	fires = at["fires"]
	bonus_armed = at["stars"]
	current_player = at["player"]
	game_over = at["over"]
	round_winner = at["winner"]
	last_score_note = at["note"]
	shifts_left = at["shifts"]
	round_points = at["points"]
	scores = at["scores"]
	_next_first = at["next_first"]
	ai_rng.state = at["dice"]
	run_mode.restore_power_state(at["powers"])
	# This starts the claims afresh, so they come after it.
	_rebuild_patterns()
	claimed_patterns = at["claimed"]
	paid_shapes = at.get("paid", [])
	_apply_tile_visuals()
	_refresh_cells()
	_refresh_bonus_icons()
	_show_scores()
	if game_over:
		_show_round_result(round_winner)
		return
	_update_status()
	_update_shift_ui()
	_update_points_ui()
	_refresh_turn_indicator()

# Called just before a move changes anything, so Undo can come back to here.
# The computer's own moves aren't places to come back to.
func remember_position() -> void:
	if run_mode.is_active() or multiplayer_enabled or tutorial.active or _is_ai_turn():
		return
	_undo.append(_position())

func _on_undo_pressed() -> void:
	if _undo.is_empty() or run_mode.is_active() or multiplayer_enabled or tutorial.active:
		return
	_restore_position(_undo.pop_back())
	_refresh_undo()
	_undone = true
	puzzle.on_undone()

func _refresh_undo() -> void:
	undo_button.visible = not (run_mode.is_active() or multiplayer_enabled or tutorial.active)
	undo_button.disabled = _undo.is_empty()

# Start Game in the New Game dialog: play it, and remember it for next time.
# An online game isn't remembered, since it's never against the computer.
func _on_start_game_pressed() -> void:
	_on_restart_pressed()
	if multiplayer_enabled or run_mode.is_active():
		return
	run_mode.profile.free_play = _capture_settings()
	run_mode.profile.save()

# Start on the free-play game you last set up, if there is one. It comes from
# a file, so anything missing or odd in it keeps its default.
func _restore_free_play() -> void:
	var saved: Dictionary = run_mode.profile.free_play
	if saved.is_empty():
		return
	var settings := _capture_settings()
	for key in settings:
		if typeof(saved.get(key)) == typeof(settings[key]):
			settings[key] = saved[key]
	settings["pattern_config"] = _sanitize_pattern_config(settings["pattern_config"])
	var options := {"grid_mode": grid_size_option, "bonus_mode": bonus_option,
		"win_mode": win_mode_option, "ai_level": opponent_option,
		"your_side": side_option, "starter": starter_option}
	for key in options:
		if options[key].get_item_index(settings[key]) < 0:
			settings[key] = get(key)
	_apply_settings(settings)

# Push `settings` onto the New Game dialog's controls and start a game with
# them. Going through the controls means the game starts by exactly the path
# a player's Start Game click takes.
func _apply_settings(settings: Dictionary) -> void:
	pattern_config = (settings["pattern_config"] as Dictionary).duplicate(true)
	_fill_dialog(settings)
	_on_restart_pressed()

# Show `settings` on the dialog's controls, without starting anything. The
# opponent, and who plays what, stay as they are if they don't say.
func _fill_dialog(settings: Dictionary) -> void:
	_filling_dialog = true
	_arrows_aside = -1
	grid_size_option.select(grid_size_option.get_item_index(int(settings["grid_mode"])))
	# M = rows, N = columns, as in _dialog_dims.
	mnk_m_spin.value = float(int(settings["rows"]))
	mnk_n_spin.value = float(int(settings["cols"]))
	mnk_k_spin.value = float(int(settings["k"]))
	shift_limit_spin.value = float(int(settings["max_shifts"]))
	bonus_option.select(bonus_option.get_item_index(int(settings["bonus_mode"])))
	arrows_end_turn_checkbox.button_pressed = bool(settings["arrows_end_turn"])
	# A run's rounds don't say: there, rebuilding always pays.
	rebuilt_pays_checkbox.button_pressed = bool(settings.get("rebuilt_pays", true))
	win_mode_option.select(win_mode_option.get_item_index(int(settings["win_mode"])))
	points_target_spin.value = float(int(settings["points_target"]))
	# Only free play's settings have this.
	notakto_boards_spin.value = float(int(settings.get("notakto_boards", 1)))
	_show_pattern_config(settings["pattern_config"])
	# A run's rounds don't list any: their terrain comes from the round.
	_show_tile_counts(settings.get("tiles", {}))
	# Nor powers: in a run those are yours to find.
	_show_powers(settings.get("powers", {}))
	if settings.has("ai_level"):
		opponent_option.select(opponent_option.get_item_index(int(settings["ai_level"])))
	if settings.has("your_side"):
		side_option.select(maxi(0, side_option.get_item_index(int(settings["your_side"]))))
	if settings.has("starter"):
		starter_option.select(maxi(0, starter_option.get_item_index(int(settings["starter"]))))
	_refresh_mnk_row_visibility()
	_filling_dialog = false
	_refresh_win_rule_visibility()

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _refresh_cells() -> void:
	for i in range(cells.size()):
		cells[i].reset()
		cells[i].apply_base_style()
		if board[i] != 0:
			_show_mark(i)
	_refresh_dead_boards()
	_show_fires()

func is_notakto() -> bool:
	return win_mode == WinMode.NOTAKTO

# Whether this game has arrows at all: some to start with, or ★ cells to earn
# them from. Without them the board has their room.
func has_arrows() -> bool:
	return max_shifts > 0 or (not is_notakto() and bonus_mode != BonusMode.OFF) or run_mode.is_active()

# True for a cell of a dead Notakto board.
func is_dead_cell(index: int) -> bool:
	return is_notakto() and _dead_boards.has(GameLogic.notakto_board_of(index, notakto_boards))

# The terrain as a slide meets it: a dead Notakto board is bolted down.
func _slide_tiles() -> Array:
	return GameLogic.notakto_slide_tiles(tiles, _dead_boards.keys(), notakto_boards) if is_notakto() else tiles

func _show_mark(index: int) -> void:
	cells[index].set_mark(board[index], mark_color(board[index]))

# The color of a mark on the board. Notakto's belong to nobody.
func mark_color(mark: int) -> Color:
	if is_notakto():
		return CellScript.COLOR_NEUTRAL
	return CellScript.color_x if mark == 1 else CellScript.color_o

# What to call a side: its mark, except in Notakto, where both play X.
func player_name(player: int) -> String:
	if not is_notakto():
		return "X" if player == 1 else "O"
	if multiplayer_enabled:
		return "You" if player == my_side else Lang.t("Player %d", player)
	if ai_level != Opponent.HUMAN:
		return "CPU" if player == ai_side else "You"
	return Lang.t("Player %d", player)

# Work out which Notakto boards are dead, and close and dim them.
func _refresh_dead_boards() -> void:
	_dead_boards = GameLogic.notakto_dead(board, win_patterns, notakto_boards) if is_notakto() else {}
	for at in _dead_boards:
		for cell in range(9):
			var index := GameLogic.notakto_cell(at, cell, notakto_boards)
			cells[index].set_dead(_dead_boards[at].any(func(line): return line.has(index)))
	board_fx.queue_redraw()

# The lines that killed boards, which BoardFX strikes through.
func dead_lines() -> Array:
	var lines: Array = []
	for at in _dead_boards:
		lines.append_array(_dead_boards[at])
	return lines

# Where `player`'s points came from: ": L shape +2 ×2, 2x2 square +2". What
# didn't come from shapes (a trap, a head start) is a bonus.
func _tally(player: int) -> String:
	var parts: Dictionary = {}
	var rest := int(round_points[player])
	for paid in paid_shapes:
		if int(paid["player"]) == player:
			var line := "%s +%d" % [Lang.t(paid["name"]), paid["points"]]
			parts[line] = int(parts.get(line, 0)) + 1
			rest -= int(paid["points"])
	if rest > 0:
		parts[Lang.t("bonus +%d", rest)] = 1
	if parts.is_empty():
		return ""
	return ": " + ", ".join(parts.keys().map(func(line): return line if parts[line] == 1 else "%s ×%d" % [line, parts[line]]))

# The shapes that have paid and are still on the board in one piece.
func standing_shapes() -> Array:
	return paid_shapes.filter(func(paid):
		return not paid["cells"].is_empty() and paid["cells"].all(func(idx): return int(board[idx]) == int(paid["player"])))

# Paid shapes that came over the network, without anything that isn't one.
func _clean_paid(raw: Variant) -> Array:
	var out: Array = []
	for paid in raw if raw is Array else []:
		if not paid is Dictionary:
			continue
		var clean := {"player": 2 if int(paid.get("player", 1)) == 2 else 1, "name": str(paid.get("name", "")).left(30),
			"points": int(paid.get("points", 0))}
		for field in ["cells", "at"]:
			clean[field] = _ints(paid.get(field)).filter(func(idx): return idx >= 0 and idx < board.size())
		out.append(clean)
	return out

# Show what won. When it was played for points the board goes through the shapes
# that paid, one at a time (BoardFX.play_recap), since they can overlap. In
# classic mode:
# highlight every cell of every win condition the winner currently holds.
func _highlight_winner(winner: int) -> void:
	# Notakto's lines are the loser's, and already struck through.
	if is_notakto():
		return
	if win_mode == WinMode.POINTS:
		board_fx.play_recap(standing_shapes())
		return
	for entry in GameLogic.completed_patterns(board, win_patterns):
		if int(entry["player"]) != winner:
			continue
		for idx in GameLogic.pattern_cells(entry["pattern"]):
			cells[idx].highlight_win(winner)

func _disable_all_cells() -> void:
	for cell in cells:
		cell.disabled = true

func _update_status() -> void:
	var pname := player_name(current_player)
	var text := Lang.t("Your turn") if pname == "You" else Lang.t("%s's turn", pname)
	# A run may be waiting on you for something: an item's target, more marks.
	var prompt := run_mode.turn_prompt(pname)
	if _is_ai_turn():
		text = Lang.t("%s is thinking…", pname)
	elif prompt != "":
		text = prompt
	elif GameLogic.is_board_full(board, tiles):
		text = Lang.t("Board full: %s must press an arrow", pname)
	# Lead with what just scored, if anything, so a point payout doesn't
	# vanish the instant play passes to the other side.
	if last_score_note != "":
		text = "%s — %s" % [last_score_note, text]
	status_label.text = text
	var col := CellScript.color_x if current_player == 1 else CellScript.color_o
	status_label.add_theme_color_override("font_color", col)
	# Every move passes through here, so it's where a run's fog and rule line
	# (the quake countdown) catch up with the board.
	run_mode.sync_to_board()
	# The arrow preview goes after the fog, so it knows what can be seen.
	_refresh_preview()

func _on_reset_scores_pressed() -> void:
	# A run sets up its own rounds; resetting mid-run would restart one.
	if run_mode.is_active():
		return
	# In a network game, only the host may reset the shared scores.
	if multiplayer_enabled and not applying_remote:
		if not is_net_host:
			return
		Multiplayer.send({"t": "reset_scores"})
	scores = {1: 0, 2: 0, "draw": 0}
	_show_scores()
	_on_restart_pressed()

func _on_restart_pressed() -> void:
	# In a network game, only the host may start a new game. Clients reach
	# this function only via _on_mp_message (applying_remote=true), which
	# means we should skip the broadcast branch and apply settings locally.
	if multiplayer_enabled and not applying_remote and not is_net_host:
		return
	# A new board: whatever the old one was still animating is moot.
	if board_fx != null:
		board_fx.clear()

	_apply_notakto_limits()
	# Compute pending settings for the new game. Grid dimensions have to be
	# resolved BEFORE we compute bonus indices, because RANDOM mode rolls
	# against the new cell count, not the previous board's.
	var selected_mode := int(grid_size_option.get_selected_id())
	var dims := _dialog_dims()
	var new_cols := dims.x
	var new_rows := dims.y
	var new_k := dims.z
	var dimensions_changed: bool = (
		selected_mode != grid_mode
		or new_cols != grid_cols
		or new_rows != grid_rows
		or new_k != win_length
	)
	_dead_boards = {}
	grid_mode = selected_mode
	grid_cols = new_cols
	grid_rows = new_rows
	win_length = new_k
	_pending_notes.clear()

	# Read the win-condition settings before (re)generating patterns, since
	# both the dimensions and the enabled shapes feed into them.
	_read_win_rule_settings()
	rebuilt_pays = rebuilt_pays_checkbox.button_pressed
	# Terrain comes before the patterns are built: they skip closed cells and
	# pay extra for gold.
	tile_counts = _dialog_tile_counts()
	fires = {}
	powers = _dialog_powers()
	if run_mode.is_active():
		tiles = run_mode.terrain_for(grid_cols * grid_rows)
	elif is_notakto():
		tiles = GameLogic.notakto_tiles(notakto_boards)
	elif applying_remote:
		tiles = _clean_tiles(_remote_tiles, grid_cols * grid_rows)
	else:
		tiles = _roll_tiles()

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
		mp_game += 1
		Multiplayer.send({
			"t": "new_game",
			"g": mp_game,
			"grid_mode": int(grid_size_option.get_selected_id()),
			"mnk_m": int(mnk_m_spin.value),
			"mnk_n": int(mnk_n_spin.value),
			"mnk_k": int(mnk_k_spin.value),
			"max_shifts": int(shift_limit_spin.value),
			"bonus_mode": int(bonus_option.get_selected_id()),
			"bonus_indices": new_bonus_indices,
			"arrows_end_turn": arrows_end_turn_checkbox.button_pressed,
			"rebuilt_pays": rebuilt_pays,
			# Win conditions are deterministic given the dimensions plus this
			# config, so the client rebuilds the same pattern set from it —
			# no need to ship the patterns themselves.
			"win_mode": win_mode,
			"points_target": points_target,
			"notakto_boards": notakto_boards,
			"pattern_config": pattern_config,
			"tile_counts": tile_counts,
			"powers": powers,
			"tiles": tiles,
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
	# Drop any computer move still pending from the previous board, and
	# anything a run round left over from it (an item, an extra placement,
	# a rival's or boss rule's count).
	_ai_token += 1
	_undo.clear()
	_undone = false
	# In a run you're X and go first, and online the host is and does.
	if run_mode.is_active() or multiplayer_enabled:
		ai_side = AI_SIDE
		first_player = 1
	else:
		your_side = int(side_option.get_selected_id())
		starter = int(starter_option.get_selected_id())
		ai_side = 3 - your_side
		first_player = _next_first if starter == TAKE_TURNS else starter
	run_mode.reset_round_state()

	current_player = first_player
	game_over = false
	round_winner = 0
	_update_shift_ui()
	_update_points_ui()
	_update_status()
	_refresh_turn_indicator()
	_update_mp_ui()
	_save_online_game()
	if not is_notakto() and not run_mode.is_active():
		_before_notakto = _capture_settings()
	_maybe_schedule_ai()

# The board the dialog is set to, as (columns, rows, in a row).
func _dialog_dims() -> Vector3i:
	if _dialog_is_notakto():
		return Vector3i(GameLogic.notakto_cols(int(notakto_boards_spin.value)), 3, 3)
	match int(grid_size_option.get_selected_id()):
		GridMode.THREE:
			return Vector3i(3, 3, 3)
		GridMode.FOUR:
			return Vector3i(4, 4, 4)
	# M = rows, N = columns (matches the m,n,k-game convention on Wikipedia:
	# "played on an m-by-n board").
	var rows := int(mnk_m_spin.value)
	var cols := int(mnk_n_spin.value)
	# K can't exceed the longest dimension or there'd be no possible win.
	return Vector3i(cols, rows, mini(int(mnk_k_spin.value), maxi(cols, rows)))

func _dialog_is_notakto() -> bool:
	return win_mode_option != null and win_mode_option.get_selected_id() == WinMode.NOTAKTO

# Notakto is played with lines alone. Clear whatever else the dialog asks for.
func _apply_notakto_limits() -> void:
	if not _dialog_is_notakto():
		return
	_filling_dialog = true
	bonus_option.select(bonus_option.get_item_index(BonusMode.OFF))
	for kind in pattern_controls:
		pattern_controls[kind]["check"].button_pressed = kind == GameLogic.KIND_LINE
	_show_tile_counts({})
	_show_powers({})
	_filling_dialog = false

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
	if notakto_boards_spin != null:
		notakto_boards = int(notakto_boards_spin.value)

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
	_show_pattern_config(pattern_config)

func _show_pattern_config(config: Dictionary) -> void:
	for kind in pattern_controls:
		var controls: Dictionary = pattern_controls[kind]
		var entry: Dictionary = config.get(kind, {})
		controls["check"].button_pressed = bool(entry.get("enabled", false))
		controls["points"].value = float(int(entry.get("points", 1)))
		if controls.has("count"):
			controls["count"].value = float(int(entry.get("count", 3)))
	_refresh_win_rule_visibility()

func _on_win_mode_selected(_index: int) -> void:
	# Leaving Notakto brings back the arrows, shapes and so on it cleared.
	if is_notakto() and not _dialog_is_notakto() and not _before_notakto.is_empty():
		var settings := _before_notakto.duplicate()
		settings["win_mode"] = win_mode_option.get_selected_id()
		settings.erase("ai_level")
		_fill_dialog(settings)
	elif _dialog_is_notakto() and _arrows_aside < 0 and not is_notakto():
		_arrows_aside = int(shift_limit_spin.value)
		shift_limit_spin.value = 0.0
	elif not _dialog_is_notakto() and _arrows_aside >= 0:
		shift_limit_spin.value = _arrows_aside
		_arrows_aside = -1
	_refresh_mnk_row_visibility()
	_refresh_win_rule_visibility()

func _on_pattern_control_changed() -> void:
	_refresh_win_rule_visibility()

# Grey out the points target when it doesn't apply, and surface any warning
# about the shapes the user has ticked. Runs live as the dialog is edited.
func _refresh_win_rule_visibility() -> void:
	if win_mode_option == null or _filling_dialog:
		return
	_refresh_preset()
	var points_active: bool = int(win_mode_option.get_selected_id()) == WinMode.POINTS
	if points_target_spin != null:
		# Only editable when it applies, and never by a connected client —
		# rules belong to the host.
		points_target_spin.editable = points_active and not _is_client_locked()
	if points_target_label != null:
		points_target_label.modulate = Color(1, 1, 1, 1.0 if points_active else 0.45)
	# Notakto has a number of boards where the others have a points target.
	var notakto := _dialog_is_notakto()
	points_target_label.visible = not notakto
	points_target_spin.visible = not notakto
	notakto_boards_label.visible = notakto
	notakto_boards_spin.visible = notakto
	# You only pick a side against the computer. In Notakto both sides play X.
	for option in [side_option, starter_option]:
		option.set_item_text(0, "Player 1" if notakto else "X")
		option.set_item_text(1, "Player 2" if notakto else "O")
	side_option.disabled = multiplayer_enabled or opponent_option.get_selected_id() == Opponent.HUMAN
	starter_option.disabled = multiplayer_enabled
	_refresh_rule_locks()
	if pattern_warn_label != null:
		pattern_warn_label.text = _win_rule_warning()
	# Fade the diagram of any condition that isn't in play, so which shapes
	# actually count is readable from the diagrams alone.
	for kind in pattern_controls:
		var controls: Dictionary = pattern_controls[kind]
		var on: bool = kind == GameLogic.KIND_LINE if notakto else bool(controls["check"].button_pressed)
		controls["icon"].modulate = Color(1, 1, 1, 1.0 if on else 0.3)

# Open the rule controls, or close them: all of them to a connected client,
# and those that Notakto has no use for.
func _refresh_rule_locks() -> void:
	var client_locked := _is_client_locked()
	var locked := client_locked or _dialog_is_notakto()
	grid_size_option.disabled = locked
	shift_limit_spin.editable = not client_locked
	bonus_option.disabled = locked
	arrows_end_turn_checkbox.disabled = client_locked
	# Only a game for points can pay twice.
	rebuilt_pays_checkbox.disabled = client_locked or int(win_mode_option.get_selected_id()) != WinMode.POINTS
	win_mode_option.disabled = client_locked
	notakto_boards_spin.editable = not client_locked
	for kind in pattern_controls:
		var controls: Dictionary = pattern_controls[kind]
		controls["check"].disabled = locked
		controls["points"].editable = not locked
		if controls.has("count"):
			controls["count"].editable = not locked
	for kind in tile_controls:
		tile_controls[kind].editable = not locked
	for id in power_controls:
		if power_controls[id] is SpinBox:
			power_controls[id].editable = not locked
		else:
			power_controls[id].disabled = locked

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
	for kind in GameLogic.KIND_NAMES:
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
	if _dialog_is_notakto():
		# Solved, without arrows: with an even number of boards, going second wins.
		if int(shift_limit_spin.value) == 0 and int(notakto_boards_spin.value) == 2 and opponent_option.get_selected_id() == Opponent.HARD \
				and starter_option.get_selected_id() == side_option.get_selected_id():
			return "On two boards whoever goes second can always win, and that's the computer. On Hard, it will."
		return ""
	# Warn against the dimensions the dialog will actually apply, not the
	# board currently on screen.
	var dims := _dialog_dims()
	var cols := dims.x
	var rows := dims.y

	var edges: Dictionary = pattern_controls[GameLogic.KIND_EDGES]
	if bool(edges["check"].button_pressed):
		var count := int(edges["count"].value)
		var available: int = GameLogic.edge_indices(cols, rows).size()
		if available < count:
			return Lang.t("Side squares: a %dx%d board has only %d non-corner edge cells, "
				+ "so \"any %d\" can never happen — that condition will be skipped.", [
					cols, rows, available, count])
		if not GameLogic.edge_patterns_available(cols, rows, count):
			return Lang.t("Side squares: \"any %d of %d\" edge cells is %d combinations, over the "
				+ "%d limit — that condition will be skipped. Lower the count or the board size.", [
					count, available, GameLogic.edge_combination_count(cols, rows, count),
					GameLogic.MAX_EDGE_COMBINATIONS])

	var any_ticked := false
	for kind in pattern_controls:
		if bool(pattern_controls[kind]["check"].button_pressed):
			any_ticked = true
			break
	if not any_ticked:
		return "No win condition ticked — \"K in a row\" will be turned back on so the round can be won."
	var tile_note := _tile_warning(cols * rows)
	return tile_note if tile_note != "" else _power_warning(cols, rows)

# ---------------------------------------------------------------------------
# Special tiles
# ---------------------------------------------------------------------------

# A few words on each tile for the dialog; TILE_TEXT has the full version, on
# the tooltip.
const TILE_HINTS := {
	GameLogic.TILE_WALL: "stops slides",
	GameLogic.TILE_PIT: "swallows pieces",
	GameLogic.TILE_VOID: "no square",
	GameLogic.TILE_ICE: "slides go on",
	GameLogic.TILE_GOLD: "+1 per shape",
	GameLogic.TILE_TRAP: "costs a point",
	GameLogic.TILE_BOLT: "holds its piece",
	GameLogic.TILE_FIRE: "burns in 4 turns",
}
const MAX_TILES_EACH := 40

# One swatch, name, count and hint per kind of tile.
func _build_tile_controls() -> void:
	var grid: GridContainer = $ConfigDialog/ConfigScroll/ConfigBox/Columns/Left/TileGrid
	for kind in GameLogic.TILE_NAMES:
		var swatch := Panel.new()
		swatch.custom_minimum_size = Vector2(22, 22)
		swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		# Drawn like the board's cells. A gap has no look of its own.
		var look: Dictionary = CellScript.TILE_LOOKS.get(kind, {})
		var style := StyleBoxFlat.new()
		style.bg_color = look.get("bg", Color.TRANSPARENT)
		style.border_color = look.get("border", Color(0.3, 0.3, 0.36))
		style.set_border_width_all(2)
		style.set_corner_radius_all(4)
		swatch.add_theme_stylebox_override("panel", style)
		var name_label := Label.new()
		name_label.text = GameLogic.TILE_NAMES[kind]
		name_label.add_theme_font_size_override("font_size", 17)
		var spin := SpinBox.new()
		spin.name = String(GameLogic.TILE_NAMES[kind]) + "CountSpin"
		spin.max_value = MAX_TILES_EACH
		spin.value_changed.connect(_on_pattern_control_changed.unbind(1))
		var hint := Label.new()
		hint.text = TILE_HINTS[kind]
		hint.custom_minimum_size.x = 118
		hint.add_theme_font_size_override("font_size", 15)
		hint.add_theme_color_override("font_color", Color(0.74, 0.74, 0.82))
		for control in [swatch, name_label, spin, hint]:
			control.tooltip_text = GameLogic.TILE_TEXT[kind]
			if control != spin:
				control.mouse_filter = Control.MOUSE_FILTER_PASS
			grid.add_child(control)
		tile_controls[kind] = spin

# The tiles the dialog asks for; kinds set to 0 are left out.
func _dialog_tile_counts() -> Dictionary:
	var counts: Dictionary = {}
	for kind in tile_controls:
		if int(tile_controls[kind].value) > 0:
			counts[kind] = int(tile_controls[kind].value)
	return counts

# `raw` may have come over the network, so anything odd in it counts as none.
func _show_tile_counts(raw: Variant) -> void:
	var counts: Dictionary = raw if raw is Dictionary else {}
	for kind in tile_controls:
		var n: Variant = counts.get(kind, 0)
		tile_controls[kind].value = float(n) if n is int or n is float else 0.0

# Scatter the free-play tiles over the new board. Rolled again if the walls
# and holes happen to leave no win condition possible.
func _roll_tiles() -> Array:
	var total := grid_cols * grid_rows
	var rolled := GameLogic.scatter_tiles(total, tile_counts, rng)
	if rolled.is_empty():
		return rolled
	var patterns := GameLogic.build_patterns(grid_cols, grid_rows, win_length, pattern_config)
	for attempt in range(50):
		if not GameLogic.drop_blocked(patterns, rolled).is_empty():
			return rolled
		rolled = GameLogic.scatter_tiles(total, tile_counts, rng)
	# No luck: leave the walls and holes out.
	return rolled.map(func(kind): return "" if GameLogic.CLOSED_TILES.has(kind) else kind)

# The host's terrain as sent, or a plain board if it isn't one for `total` cells.
func _clean_tiles(raw: Variant, total: int) -> Array:
	if not raw is Array or raw.size() != total:
		return []
	return raw.map(func(kind): return kind if kind is String and GameLogic.TILE_NAMES.has(kind) else "")

# A note about special tiles that won't all fit on `total` cells, or won't do
# anything.
func _tile_warning(total: int) -> String:
	var counts := _dialog_tile_counts()
	var closed := 0
	var open := 0
	for kind in counts:
		if GameLogic.CLOSED_TILES.has(kind):
			closed += int(counts[kind])
		else:
			open += int(counts[kind])
	var room := GameLogic.max_closed_tiles(total)
	if closed > room:
		return Lang.t("Special tiles: this board has room for %d walls, pits and gaps, so some will be left out.", room)
	if closed + open > total:
		return Lang.t("Special tiles: that's more than the board's %d squares, so some will be left out.", total)
	if (int(win_mode_option.get_selected_id()) == WinMode.FIRST
			and (counts.has(GameLogic.TILE_GOLD) or counts.has(GameLogic.TILE_TRAP))):
		return "Gold and traps only change points, so they need \"Ends on\" set to Points target."
	return ""

# The powers a run hands out as items and relics, offered here to both sides:
# how many of each item everyone starts with, and which relics are on.
const POWER_HINTS := {
	"eraser": "remove their mark",
	"double_move": "two marks at once",
	"rotate": "turn the board",
	"convert": "take their mark",
	"pin": "bolt your mark",
	"swap": "trade two marks",
	"nudge": "slide one line",
	"anchor": "bolts your 1st mark",
	"first_strike": "2 marks on turn 1",
	"momentum": "scoring arrows free",
	"star_seeker": "★ gives 2 arrows",
	"wraparound": "pieces wrap round",
}
const MAX_POWER_EACH := 9

# One name, control and hint per power: a count for an item, a tick for a relic.
func _build_power_controls() -> void:
	var grid: GridContainer = $ConfigDialog/ConfigScroll/ConfigBox/Powers/PowerGrid
	for id in POWER_HINTS:
		var is_item: bool = RunState.ITEMS.has(id)
		var info: Dictionary = RunState.ITEMS[id] if is_item else RunState.RELICS[id]
		var name_label := Label.new()
		name_label.text = info["name"]
		name_label.add_theme_font_size_override("font_size", 17)
		var control: Control
		if is_item:
			var spin := SpinBox.new()
			spin.max_value = MAX_POWER_EACH
			spin.value_changed.connect(_on_pattern_control_changed.unbind(1))
			control = spin
		else:
			var check := CheckBox.new()
			check.text = "On"
			check.toggled.connect(_on_pattern_control_changed.unbind(1))
			control = check
		control.name = String(info["name"]).replace(" ", "") + "Power"
		var hint := Label.new()
		hint.add_theme_font_size_override("font_size", 15)
		hint.add_theme_color_override("font_color", Color(0.74, 0.74, 0.82))
		for part in [name_label, control, hint]:
			part.tooltip_text = RunController.power_text(id)
			if part != control:
				part.mouse_filter = Control.MOUSE_FILTER_PASS
			grid.add_child(part)
		power_controls[id] = control
		power_hints[id] = hint
	powers_button = $ConfigDialog/ConfigScroll/ConfigBox/MoreRow/PowersButton
	powers_button.toggled.connect(_show_powers_page)
	more_button = $ConfigDialog/ConfigScroll/ConfigBox/MoreRow/MoreButton
	more_button.toggled.connect(_on_more_toggled)
	puzzles_button = Button.new()
	puzzles_button.name = "PuzzlesButton"
	puzzles_button.text = "Puzzles"
	puzzles_button.pressed.connect(func():
		config_dialog.hide()
		puzzle.open_list())
	more_button.add_sibling(puzzles_button)

# On a phone the powers are the end of one long list, with a few words on each.
# A wide screen has no room for them under the rules, so they get a page of
# their own, with the full descriptions.
func lay_out_powers(compact: bool) -> void:
	for id in power_hints:
		power_hints[id].text = POWER_HINTS[id] if compact else RunController.power_text(id)
	_show_powers_page(false)

# The dialog opens on just the preset and opponent. More options brings out every setting.
func _show_more_options(on: bool) -> void:
	more_button.set_pressed_no_signal(on)
	more_button.text = "Fewer options" if on else "More options"
	puzzles_button.visible = not on
	_show_powers_page(false)

func _on_more_toggled(on: bool) -> void:
	_show_more_options(on)
	layout.refit(config_dialog)

func _show_powers_page(on: bool) -> void:
	powers_button.set_pressed_no_signal(on)
	var more := more_button.button_pressed
	powers_button.visible = more and not layout.compact
	var box := $ConfigDialog/ConfigScroll/ConfigBox
	box.get_node("Columns").visible = more and (layout.compact or not on)
	box.get_node("Powers").visible = more and (layout.compact or on)
	config_dialog.set_meta("wide_size", CONFIG_SIZE if more else CONFIG_SIZE_PRESET)
	_size_menu(not more)
	_label_powers_button()

# With only a few controls to show, the dialog and its lists are drawn large:
# easy to read, and to hit with a thumb. All the settings need the normal size.
func _size_menu(big: bool) -> void:
	var box := $ConfigDialog/ConfigScroll/ConfigBox
	box.add_theme_constant_override("separation", 14 if big else 4)
	box.get_node("TopRow").add_theme_constant_override("v_separation", 14 if big else 6)
	preset_text.add_theme_font_size_override("font_size", 21 if big else layout.text_px(16))
	for row in ["Preset", "Opponent"]:
		var label: Label = box.get_node("TopRow/%sRow/%sLabel" % [row, row])
		label.add_theme_font_size_override("font_size", MENU_TEXT if big else layout.text_px(17))
		label.custom_minimum_size.x = 135 if big else 0
	for option in [preset_option, opponent_option]:
		option.custom_minimum_size = Vector2(315, MENU_HEIGHT) if big else Vector2(190, 0)
		_size_button(option, big)
		var list: PopupMenu = option.get_popup()
		if big:
			list.add_theme_font_size_override("font_size", MENU_TEXT)
			list.add_theme_constant_override("v_separation", MENU_LIST_GAP)
		else:
			list.remove_theme_font_size_override("font_size")
			list.remove_theme_constant_override("v_separation")
	more_button.custom_minimum_size = Vector2(220, MENU_HEIGHT) if big else \
		Vector2(0, ScreenLayout.TOUCH_HEIGHT if layout.compact else 0)
	puzzles_button.custom_minimum_size = more_button.custom_minimum_size * Vector2(0.75, 1)
	for button in [more_button, puzzles_button, config_dialog.get_ok_button(), config_dialog.get_cancel_button()]:
		_size_button(button, big)
	config_dialog.set_meta("buttons_height", MENU_HEIGHT if big else 0)

func _size_button(button: Button, big: bool) -> void:
	if big:
		button.add_theme_font_size_override("font_size", MENU_TEXT)
	else:
		button.remove_theme_font_size_override("font_size")

# Says how many powers are on, since they're out of sight on the rules page.
func _label_powers_button() -> void:
	var n := _dialog_powers().size()
	powers_button.text = "Back to the rules" if powers_button.button_pressed else \
		Lang.t("Bonus powers") + (Lang.t(" (%d on)", n) if n > 0 else "")

# The powers the dialog asks for (id -> how many, 1 for a relic); those left
# at none aren't listed.
func _dialog_powers() -> Dictionary:
	var out: Dictionary = {}
	for id in power_controls:
		var control: Control = power_controls[id]
		var n := int(control.value) if control is SpinBox else int(control.button_pressed)
		if n > 0:
			out[id] = n
	return out

# `raw` may have come over the network, so anything odd in it counts as none.
func _show_powers(raw: Variant) -> void:
	var wanted: Dictionary = raw if raw is Dictionary else {}
	for id in power_controls:
		var n: Variant = wanted.get(id, 0)
		var count := int(n) if n is int or n is float else 0
		if power_controls[id] is SpinBox:
			power_controls[id].value = count
		else:
			power_controls[id].button_pressed = count > 0

# A note about powers that won't do anything in the game being set up.
func _power_warning(cols: int, rows: int) -> String:
	var wanted := _dialog_powers()
	if wanted.has("rotate") and cols != rows:
		return "Rotate only works on a square board."
	if wanted.has("star_seeker") and bonus_option.get_selected_id() == BonusMode.OFF:
		return "Star Seeker needs ★ cells, and they're switched off."
	if wanted.has("momentum") and int(win_mode_option.get_selected_id()) == WinMode.FIRST:
		return "Momentum only matters with \"Ends on\" set to Points target."
	return ""

# ---------------------------------------------------------------------------
# Presets
# ---------------------------------------------------------------------------

const STAR_MODES := {"off": BonusMode.OFF, "corners": BonusMode.CORNERS, "random": BonusMode.RANDOM}

func _setup_presets() -> void:
	preset_option = $ConfigDialog/ConfigScroll/ConfigBox/TopRow/PresetRow/PresetOption
	preset_text = $ConfigDialog/ConfigScroll/ConfigBox/PresetText
	preset_option.clear()
	preset_option.add_item("Custom")
	for preset in GamePresets.LIST:
		preset_option.add_item(GamePresets.title(preset))
	preset_option.item_selected.connect(_on_preset_selected)
	# The pattern, tile, grid size and win rule controls already report in.
	for spin in [mnk_m_spin, mnk_n_spin, mnk_k_spin, shift_limit_spin, points_target_spin, notakto_boards_spin]:
		spin.value_changed.connect(_on_pattern_control_changed.unbind(1))
	for kind in pattern_controls:
		pattern_controls[kind]["points"].value_changed.connect(_on_pattern_control_changed.unbind(1))
	opponent_option.item_selected.connect(_on_pattern_control_changed.unbind(1))
	bonus_option.item_selected.connect(_on_pattern_control_changed.unbind(1))
	arrows_end_turn_checkbox.toggled.connect(_on_pattern_control_changed.unbind(1))
	rebuilt_pays_checkbox.toggled.connect(_on_pattern_control_changed.unbind(1))

# Item 0 is Custom, which leaves the controls as they are.
func _on_preset_selected(index: int) -> void:
	if index > 0:
		_fill_dialog(_preset_settings(GamePresets.LIST[index - 1]))
	else:
		_show_preset_text()
	# Some take two lines to describe.
	if config_dialog.visible and not more_button.button_pressed:
		layout.refit(config_dialog)

# A preset in the shape _fill_dialog takes, without an opponent.
func _preset_settings(preset: Dictionary) -> Dictionary:
	var config: Dictionary = {}
	for kind in GameLogic.KIND_NAMES:
		config[kind] = {
			"enabled": preset["shapes"].has(kind),
			"points": int(preset["shapes"].get(kind, GameLogic.DEFAULT_POINTS[kind])),
		}
	config[GameLogic.KIND_EDGES]["count"] = 3
	var mode := GridMode.MNK
	match [preset["rows"], preset["cols"], preset["k"]]:
		[3, 3, 3]:
			mode = GridMode.THREE
		[4, 4, 4]:
			mode = GridMode.FOUR
	var notakto := int(preset.get("notakto", 0))
	if notakto > 0:
		# Its boards set the grid's size, whatever this says.
		mode = GridMode.THREE
	return {
		"grid_mode": mode,
		"rows": preset["rows"],
		"cols": preset["cols"],
		"k": preset["k"],
		"max_shifts": preset["arrows"],
		"bonus_mode": STAR_MODES[preset["stars"]],
		"arrows_end_turn": preset.get("arrows_end_turn", true),
		"rebuilt_pays": true,
		"win_mode": WinMode.NOTAKTO if notakto > 0 else WinMode.POINTS if preset["target"] > 0 else WinMode.FIRST,
		"notakto_boards": maxi(notakto, 1),
		"points_target": preset["target"] if preset["target"] > 0 else 5,
		"pattern_config": config,
		"tiles": preset.get("tiles", {}),
		"powers": preset.get("powers", {}),
	}

# Point the dropdown at the preset the controls add up to, or Custom.
func _refresh_preset() -> void:
	if preset_option == null:
		return
	var at := 0
	for i in range(GamePresets.LIST.size()):
		if _dialog_matches(_preset_settings(GamePresets.LIST[i])):
			at = i + 1
			break
	preset_option.select(at)
	_label_powers_button()
	_show_preset_text()

func _show_preset_text() -> void:
	var at := preset_option.selected
	preset_text.text = GamePresets.LIST[at - 1]["text"] if at > 0 else "Your own mix of settings."

# True when starting from the dialog would play the game `settings` describes.
# Settings that make no difference to it (the target, or what shapes are
# worth, when the first one wins) don't count.
func _dialog_matches(settings: Dictionary) -> bool:
	# Notakto's boards and arrows are all there is to set.
	if _dialog_is_notakto() and settings["win_mode"] == WinMode.NOTAKTO:
		return (int(notakto_boards_spin.value) == settings["notakto_boards"]
			and int(shift_limit_spin.value) == settings["max_shifts"])
	if _dialog_dims() != Vector3i(settings["cols"], settings["rows"], settings["k"]):
		return false
	if (int(shift_limit_spin.value) != settings["max_shifts"]
			or bonus_option.get_selected_id() != settings["bonus_mode"]
			or arrows_end_turn_checkbox.button_pressed != settings["arrows_end_turn"]
			or win_mode_option.get_selected_id() != settings["win_mode"]):
		return false
	var points: bool = settings["win_mode"] == WinMode.POINTS
	if points and (int(points_target_spin.value) != settings["points_target"]
			or rebuilt_pays_checkbox.button_pressed != settings["rebuilt_pays"]):
		return false
	for kind in pattern_controls:
		var controls: Dictionary = pattern_controls[kind]
		var entry: Dictionary = settings["pattern_config"][kind]
		if controls["check"].button_pressed != entry["enabled"]:
			return false
		if not entry["enabled"]:
			continue
		if points and int(controls["points"].value) != entry["points"]:
			return false
		if controls.has("count") and int(controls["count"].value) != entry["count"]:
			return false
	return _dialog_tile_counts() == settings["tiles"] and _dialog_powers() == settings["powers"]

# Called when the user clicks the "New Game" button. Pre-fills the config
# dialog's controls with the currently-applied game settings, then shows
# the dialog. The actual reset happens when the user clicks "Start Game"
# (the dialog's OK button), which fires `confirmed` and calls
# `_on_start_game_pressed`.
func _on_new_game_pressed() -> void:
	# In a network game, only the host can change settings / start a new game.
	if multiplayer_enabled and not is_net_host:
		return
	# A run picks each round's settings itself.
	if run_mode.is_active():
		return
	_sync_ui_to_applied_state()
	_show_more_options(false)
	puzzles_button.disabled = not puzzle.can_start()
	layout.popup(config_dialog)

# Reset every dialog control so it shows the game's currently-applied state.
# Called on dialog open (so opening always reflects reality) and on cancel
# (so a discarded edit doesn't stick around for the next open).
func _sync_ui_to_applied_state() -> void:
	_fill_dialog(_capture_settings())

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
	var mnk_active: bool = int(grid_size_option.get_selected_id()) == GridMode.MNK and not _dialog_is_notakto()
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
	_apply_turn_chip(turn_x_box, turn_x_label, x_active, CellScript.color_x)
	_apply_turn_chip(turn_o_box, turn_o_label, o_active, CellScript.color_o)
	%ScoreContainer.get_node("ScoreX/ScoreLabelX").text = player_name(1)
	%ScoreContainer.get_node("ScoreO/ScoreLabelO").text = player_name(2)
	# Mark which side the local user controls in a networked game, and which
	# side is the computer in a game against it.
	if is_notakto():
		_label_turn_chips(player_name(1), player_name(2))
	elif multiplayer_enabled:
		_label_turn_chips("X (You)" if my_side == 1 else "X", "O (You)" if my_side == 2 else "O")
	elif ai_level != Opponent.HUMAN:
		_label_turn_chips("X (CPU)" if ai_side == 1 else "X (You)", "O (CPU)" if ai_side == 2 else "O (You)")
	else:
		_label_turn_chips("X", "O")

# Set the turn chips' text. A bare "X"/"O" is drawn large in a square chip;
# a labeled one like "O (CPU)" gets a smaller font and a wider chip so the
# text stays inside it.
func _label_turn_chips(x_text: String, o_text: String) -> void:
	var labeled := x_text.length() > 1 or o_text.length() > 1
	var small := layout != null and (layout.compact or layout.big)
	var font_px := 22 if labeled else (30 if small else 36)
	var chip := Vector2(94 if small and labeled else 108 if labeled else 70, 54 if small else 70)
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
	run_mode.update_free_shapes()
	points_row.visible = win_mode == WinMode.POINTS
	if not points_row.visible:
		return
	points_label_x.text = Lang.t("X points: %d / %d", [round_points.get(1, 0), GameLogic.target_of(targets(), 1)])
	points_label_o.text = Lang.t("O points: %d / %d", [round_points.get(2, 0), GameLogic.target_of(targets(), 2)])

func _update_shift_ui() -> void:
	# Without arrows, the board can use the room.
	for control in [shift_remaining_x, shift_remaining_o] + _arrow_buttons().values():
		if control != null and control.visible != has_arrows():
			control.visible = has_arrows()
			if layout != null:
				layout.queue_fit()
	if shift_remaining_x != null:
		shift_remaining_x.text = Lang.t("%s: %d", ["Arrows" if is_notakto() else "X arrows", shifts_left.get(1, 0)])
	if shift_remaining_o != null:
		shift_remaining_o.text = Lang.t("%s: %d", ["Arrows" if is_notakto() else "O arrows", shifts_left.get(2, 0)])
	var out_of_shifts: bool = shifts_left.get(current_player, 0) <= 0
	var disabled: bool = game_over or out_of_shifts
	# In a network game, the opponent's arrows are locked on your machine, and
	# the computer's arrows are never yours to press.
	if multiplayer_enabled and (current_player != my_side or mp_paused):
		disabled = true
	if _is_ai_turn():
		disabled = true
	# A run's Nudge, picked and waiting for its arrow, needs no arrows left.
	if run_mode.nudge_cell() >= 0 and not game_over and not _is_ai_turn():
		disabled = false
	if shift_up_button != null:
		shift_up_button.disabled = disabled
	if shift_down_button != null:
		shift_down_button.disabled = disabled
	if shift_left_button != null:
		shift_left_button.disabled = disabled
	if shift_right_button != null:
		shift_right_button.disabled = disabled
	# A run's item bar follows the same turn changes as the arrows.
	run_mode.update_items_ui()
	_refresh_undo()
	# In the tutorial, only what it asks for is open.
	tutorial.sync_controls()
	# And the arrow preview follows the board.
	_refresh_preview()

# ---------------------------------------------------------------------------
# Multiplayer button / signal handlers
# ---------------------------------------------------------------------------

func _on_host_pressed() -> void:
	Multiplayer.host()
	_refresh_online()

func _on_join_pressed() -> void:
	var code := SessionLink.code_in(mp_lobby_edit.text)
	if code == "":
		mp_status_label.text = "Paste a game link or a room code first."
		return
	_join_room(code)

func _join_room(code: String) -> void:
	mp_lobby_edit.text = code
	Multiplayer.join(code)
	_refresh_online()

# Join the game in the page's address, if there's one there.
func _open_page_link() -> void:
	var code := SessionLink.page_code()
	if code == "":
		return
	if run_mode.is_active():
		SessionLink.set_page_code("")
		_show_hint("Finish or abandon your run before joining an online game.")
		return
	tutorial.stop()
	puzzle.stop()
	mp_toggle.button_pressed = true
	_join_room(code)

func _on_copy_pressed() -> void:
	if not Multiplayer.is_in_room():
		return
	DisplayServer.clipboard_set(SessionLink.link_to(Multiplayer.room_code))
	mp_status_label.text = "Link copied. Send it to whoever you want to play."

func _on_leave_pressed() -> void:
	Multiplayer.leave()
	# Local teardown; _on_mp_disconnected will handle UI refresh.

# We have a place in the room, for the first time or again after our
# connection dropped or the page was reloaded.
func _on_mp_joined() -> void:
	is_net_host = Multiplayer.role == Multiplayer.HOST
	my_side = {Multiplayer.HOST: 1, Multiplayer.GUEST: 2}.get(Multiplayer.role, 0)
	mp_lobby_edit.text = Multiplayer.room_code
	mp_synced = is_net_host
	if not is_net_host:
		multiplayer_enabled = true
		_set_opponent_human()
	elif not mp_started:
		# After a reload, pick the game up where the page left it.
		var saved: Variant = Multiplayer.take_saved_game()
		if typeof(saved) == TYPE_DICTIONARY:
			mp_started = true
			multiplayer_enabled = true
			_apply_snapshot(saved)
			_save_online_game()
	_refresh_online()

func _on_mp_presence_changed() -> void:
	# The host will send its game again when it's back.
	if not Multiplayer.host_here:
		mp_synced = false
	_refresh_online()

func _on_mp_connection_lost() -> void:
	mp_synced = is_net_host
	_refresh_online()

# (Host) Someone arrived, or came back, and needs the game as it stands. The
# first guest to arrive starts it.
func _on_mp_sync_requested(id: int, _role: String) -> void:
	if not is_net_host:
		return
	if not mp_started:
		mp_started = true
		multiplayer_enabled = true
		_set_opponent_human()
		# Bring the board up from behind a dialog opened while waiting.
		config_dialog.hide()
		_sync_ui_to_applied_state()
		_on_reset_scores_pressed()
	Multiplayer.send_to(id, _snapshot())
	_refresh_online()

# Bring the online status, the pause and the controls up to date with the room.
func _refresh_online() -> void:
	var was_paused := mp_paused
	mp_paused = multiplayer_enabled and not (
		Multiplayer.is_in_room() and Multiplayer.host_here
		and Multiplayer.guest_seat == "here" and mp_synced)
	if Multiplayer.is_busy():
		mp_status_label.text = _online_status()
	# Don't leave a stopped game unexplained behind a closed chevron.
	if mp_paused and not was_paused:
		mp_toggle.button_pressed = true
	_update_mp_ui()
	_refresh_turn_indicator()
	_update_shift_ui()

func _online_status() -> String:
	match Multiplayer.state:
		Multiplayer.ConnState.CONNECTING:
			return "Connecting… (the server can take half a minute to wake up)"
		Multiplayer.ConnState.RECONNECTING:
			return "Connection lost. Reconnecting…"
		Multiplayer.ConnState.LEAVING:
			return "Leaving…"
	if is_net_host and not mp_started:
		return "Copy the link and share it. The first to open it plays O; anyone after that watches."
	var text: String
	if not Multiplayer.host_here:
		text = "X lost their connection. Waiting for them to come back…"
	elif Multiplayer.guest_seat == "away":
		text = "O lost their connection. Waiting for them to come back…"
	elif Multiplayer.guest_seat == "empty":
		if is_net_host:
			text = "O left. The next to open the link takes over."
		else:
			text = "O left. To take over, press Leave, then open the link again."
	elif not mp_synced:
		text = "Waiting for X. Their game has to be open on their screen."
	else:
		text = {1: "You are X.", 2: "You are O."}.get(my_side, "You're watching this game.")
	if Multiplayer.watching > 0:
		text = Lang.t(text) + Lang.t(" (%d watching)", Multiplayer.watching)
	return text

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
	mp_paused = false
	mp_synced = false
	mp_started = false
	mp_game = 0
	mp_status_label.text = reason
	# Don't let a dropped game go unexplained behind a closed chevron.
	mp_toggle.button_pressed = true
	_update_mp_ui()
	_refresh_turn_indicator()
	_update_shift_ui()

# ---------------------------------------------------------------------------
# Online snapshots
# ---------------------------------------------------------------------------
#
# The whole game in one message, for someone who wasn't here for the moves.

func _snapshot() -> Dictionary:
	return {
		"t": "snapshot",
		"g": mp_game,
		"settings": _capture_settings(),
		"board": board,
		"tiles": tiles,
		"fires": fires.keys().map(func(i): return [i, fires[i][0]]),
		"stars": bonus_armed.keys().filter(func(i): return bonus_armed[i]),
		"player": current_player,
		"over": game_over,
		"winner": round_winner,
		"note": last_score_note,
		"shifts": [shifts_left[1], shifts_left[2]],
		"points": [round_points[1], round_points[2]],
		"scores": [scores[1], scores[2], scores["draw"]],
		# JSON would turn its number keys into text.
		"claimed": Marshalls.variant_to_base64(claimed_patterns),
		"paid": paid_shapes,
		"power_state": run_mode.power_state(),
	}

# Put the game in `data`, which came from _snapshot by way of JSON, on the
# board. False if it isn't one.
func _apply_snapshot(data: Dictionary) -> bool:
	var raw: Variant = data.get("settings")
	if typeof(raw) != TYPE_DICTIONARY:
		return false
	var settings: Dictionary = raw.duplicate()
	settings.merge(_capture_settings())
	var shapes: Variant = settings["pattern_config"]
	settings["pattern_config"] = _sanitize_pattern_config(shapes if typeof(shapes) == TYPE_DICTIONARY else {})
	settings["ai_level"] = Opponent.HUMAN

	# Start a game with those settings, then move it on to where theirs is.
	var was_applying := applying_remote
	applying_remote = true
	_remote_bonus_indices = []
	_remote_tiles = data.get("tiles")
	_apply_settings(settings)
	_remote_bonus_indices = null
	_remote_tiles = null
	applying_remote = was_applying

	var marks := _ints(data.get("board"))
	var shifts := _ints(data.get("shifts"))
	var points := _ints(data.get("points"))
	var tally := _ints(data.get("scores"))
	if marks.size() != board.size() or shifts.size() != 2 or points.size() != 2 or tally.size() != 3:
		return false
	mp_game = int(data.get("g", 0))
	for i in range(marks.size()):
		board[i] = clampi(marks[i], 0, 2)
	fires = {}
	var burning: Variant = data.get("fires")
	for pair in burning if burning is Array else []:
		var fire := _ints(pair)
		if fire.size() == 2 and GameLogic.tile_at(tiles, fire[0]) == GameLogic.TILE_FIRE and board[fire[0]] != 0:
			fires[fire[0]] = [clampi(fire[1], 1, GameLogic.FIRE_TURNS), board[fire[0]]]
	_refresh_cells()
	_init_bonuses(_ints(data.get("stars")))
	_refresh_bonus_icons()
	shifts_left = {1: shifts[0], 2: shifts[1]}
	round_points = {1: points[0], 2: points[1]}
	scores = {1: tally[0], 2: tally[1], "draw": tally[2]}
	_show_scores()
	var claimed: Variant = Marshalls.base64_to_variant(str(data.get("claimed", "")))
	if typeof(claimed) == TYPE_DICTIONARY and claimed.has_all([1, 2]):
		claimed_patterns = claimed
	paid_shapes = _clean_paid(data.get("paid"))
	run_mode.restore_power_state(data.get("power_state"))
	last_score_note = str(data.get("note", ""))
	current_player = 2 if int(data.get("player", 1)) == 2 else 1
	game_over = bool(data.get("over", false))
	if game_over:
		_show_round_result(int(data.get("winner", -1)))
	else:
		_update_status()
		_update_shift_ui()
		_update_points_ui()
		_refresh_turn_indicator()
	return true

# The whole numbers in a JSON array, which has them as floats.
func _ints(raw: Variant) -> Array:
	return raw.map(func(v): return int(v)) if raw is Array else []

# The host's game is the only one that counts, so keep it safe from a reload.
func _save_online_game() -> void:
	if multiplayer_enabled and is_net_host:
		Multiplayer.save_game(_snapshot())

# Whether a move from the host or the guest belongs on our board: it's for this
# game, and it's their turn.
func _is_their_move(data: Dictionary, from_host: bool) -> bool:
	return mp_synced and int(data.get("g", -1)) == mp_game and current_player == (1 if from_host else 2)

# Handle a message from the host or the guest. Each message describes one user
# action; we re-apply it locally with `applying_remote=true` so the same
# handlers run but don't echo the action back over the network.
func _on_mp_message(data: Variant, from_host: bool) -> void:
	if typeof(data) != TYPE_DICTIONARY:
		return
	applying_remote = true
	var t := str(data.get("t", ""))
	match t:
		"click":
			var i := int(data.get("i", -1))
			if i >= 0 and i < cells.size() and _is_their_move(data, from_host):
				_on_cell_pressed(i)
		"shift":
			var d := str(data.get("d", ""))
			if d in ["up", "down", "left", "right"] and _is_their_move(data, from_host):
				_on_shift(d)
		"snapshot":
			if from_host:
				mp_synced = _apply_snapshot(data)
				_refresh_online()
		"new_game":
			# Only the host starts games.
			if from_host:
				mp_game = int(data.get("g", 0))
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
				# A host on an older version doesn't say, and pays.
				rebuilt_pays_checkbox.button_pressed = bool(data.get("rebuilt_pays", true))
				# Win conditions: adopt the host's rule set verbatim, then push
				# it onto our dialog controls so _read_win_rule_settings (run
				# from _on_restart_pressed just below) reads back the same
				# values rather than whatever this machine had selected.
				var wm := int(data.get("win_mode", win_mode))
				var widx := win_mode_option.get_item_index(wm)
				if widx >= 0:
					win_mode_option.select(widx)
				points_target_spin.value = float(int(data.get("points_target", points_target)))
				notakto_boards_spin.value = float(int(data.get("notakto_boards", 1)))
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
				# The same goes for the special tiles.
				_show_tile_counts(data.get("tile_counts"))
				_show_powers(data.get("powers"))
				_remote_tiles = data.get("tiles")
				_on_restart_pressed()
				_remote_bonus_indices = null
				_remote_tiles = null
		"item":
			if _is_their_move(data, from_host):
				run_mode.play_remote_item(data)
		"reset_scores":
			# Only zero the scores here — don't trigger a full New Game.
			# The host is about to (or just did) send a separate "new_game"
			# message with the freshly-rolled bonus indices, and we need to
			# wait for that so the client applies the host's pattern rather
			# than rolling its own.
			if from_host:
				scores = {1: 0, 2: 0, "draw": 0}
				_show_scores()
	applying_remote = false

# Update enabled/disabled state for every multiplayer-affected control.
# Online play stays folded away behind its chevron until it's wanted.
func _refresh_mp_section() -> void:
	# Nor is there room or use for it during a puzzle.
	var run_active := run_mode.is_active() or puzzle.active
	var open := mp_toggle.button_pressed
	mp_toggle.visible = not run_active
	mp_toggle.text = ("▼" if open else "▶") + Lang.t(" Online play")
	%MPRow.visible = open and not run_active
	mp_status_label.visible = open and not run_active
	if layout != null:
		layout.queue_fit()

func _update_mp_ui() -> void:
	if mp_host_button == null:
		return
	var plugin_ok: bool = Multiplayer.is_relay_configured()
	var in_lobby: bool = multiplayer_enabled or Multiplayer.is_busy()
	var teaching := tutorial.active or puzzle.active
	var run_active := run_mode.is_active()
	# Multiplayer is off-limits during a run, so its controls step aside and
	# leave the room to the run bar.
	_refresh_mp_section()
	# A run is single-player, so hosting or joining waits until it's over.
	mp_host_button.disabled = (not plugin_ok) or in_lobby or run_active or teaching
	mp_join_button.disabled = (not plugin_ok) or in_lobby or run_active or teaching
	mp_lobby_edit.editable = not in_lobby
	mp_leave_button.disabled = not in_lobby
	mp_copy_button.disabled = not Multiplayer.is_in_room()
	# When connected as the non-host, lock all rule-setting controls — only
	# the host decides grid size, arrow rules, etc.
	var client_locked: bool = multiplayer_enabled and not is_net_host
	_refresh_rule_locks()
	if mnk_m_spin != null:
		mnk_m_spin.editable = not client_locked
		mnk_n_spin.editable = not client_locked
		mnk_k_spin.editable = not client_locked
	if preset_option != null:
		preset_option.disabled = client_locked
	# Owns the points-target spinbox's editable state (it also depends on the
	# selected win mode), so run it after the lock flags above.
	_refresh_win_rule_visibility()
	# A connected game is always two people, so the opponent can't be changed.
	if opponent_option != null:
		opponent_option.disabled = multiplayer_enabled
	%RestartButton.disabled = client_locked or run_active or teaching
	%ResetScoresButton.disabled = client_locked or run_active or teaching
	run_mode.update_run_button(in_lobby)
