class_name Tutorial
extends Node

# A short guided game for someone new: finish a shape, earn an arrow from a ★,
# save the game with it, and win. It's played on the real board through the real
# handlers, from positions set up here, with only the move it's asking for open.
# The game you were in the middle of comes back when it ends.
#
# Main owns one, asks it which moves are allowed (`blocks_cell`,
# `blocks_shift`), and tells it when one has been made (`on_moved`).

# Each step:
#   ask, done  — what the panel says before and after the move
#   cells      — the cells you may place on, or
#   arrow      — the arrow you're to press
#   board      — (optional) the position to set up, 1 for X and 2 for O; without
#                one it plays on
#   stars      — ★ cells in it
#   arrows     — your arrows in it
#   points     — your points in it
#   reply      — (optional) where O plays before you're asked
const STEPS := [
	{
		"ask": "You're X, and three in a row is a shape. Finish the top row: place a mark on the outlined square.",
		"done": "That's a shape! A row pays 3 points here, and the first to 6 wins. Other games add more shapes. The Shapes box always shows which ones count.",
		"board": [1, 1, 0, 2, 2, 0, 0, 0, 0], "arrows": 0, "points": 0,
		"cells": [2],
	},
	{
		"ask": "The arrows around the board are moves too, but you're out of them. Placing on a ★ earns you one, so take any ★.",
		"done": "You have an arrow now. The count is next to your X at the top. Time to use it.",
		"board": [2, 0, 0, 0, 1, 0, 0, 0, 0], "arrows": 0, "points": 3, "stars": [2, 6, 8],
		"cells": [2, 6, 8],
	},
	{
		"ask": "Trouble: O can finish the top row or the left column, and you can only block one. Press ▲ instead. It pushes every piece up a step, and the ones at the top fall off.",
		"done": "Two O's gone! An arrow takes your turn, just as placing does. Now look at your X's: they're one short of a shape in two places.",
		"board": [2, 2, 0, 2, 1, 1, 0, 1, 0], "arrows": 1, "points": 3,
		"arrow": "up",
	},
	{
		"ask": "O could only block one of them. Finish the other to win.",
		"done": "You win! That's the heart of the game. New Game has more boards and shapes, Start Run is a climb with upgrades, and the ? button explains the rest.",
		"reply": 7,
		"cells": [6],
	},
]
const TARGET := 6

var main: Main
var active := false
var panel: PanelContainer
var text_label: Label
var step_label: Label
var quit_button: Button
var next_button: Button
var offer_dialog: ConfirmationDialog
var _step := 0
# True once this step's move has been made.
var _done := false
# The game to go back to.
var _before: Dictionary = {}

# Build the panel, which takes the status line's place while the tutorial is on.
func setup(board_owner: Main) -> void:
	main = board_owner
	panel = PanelContainer.new()
	panel.name = "TutorialPanel"
	panel.visible = false
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.13, 0.2, 0.27)
	style.border_color = Main.CellScript.color_x
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	panel.add_child(box)
	text_label = Label.new()
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# Room for the longest step on a phone, so the board stays put.
	text_label.custom_minimum_size = Vector2(440, 104)
	text_label.add_theme_font_size_override("font_size", 17)
	box.add_child(text_label)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	step_label = Label.new()
	step_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	step_label.add_theme_font_size_override("font_size", 16)
	step_label.add_theme_color_override("font_color", Color(0.75, 0.75, 0.82))
	row.add_child(step_label)
	quit_button = Button.new()
	quit_button.name = "TutorialQuit"
	quit_button.pressed.connect(stop)
	next_button = Button.new()
	next_button.name = "TutorialNext"
	next_button.pressed.connect(_on_next_pressed)
	for button in [quit_button, next_button]:
		button.custom_minimum_size = Vector2(90, ScreenLayout.TOUCH_HEIGHT)
		row.add_child(button)
	var status: Node = main.status_label
	status.get_parent().add_child(panel)
	status.get_parent().move_child(panel, status.get_index() + 1)

	offer_dialog = ConfirmationDialog.new()
	offer_dialog.title = "Welcome to Tic-Tactical"
	offer_dialog.dialog_text = "It's tic-tac-toe with a twist: you can push the whole board around.\n\nNew here? The tutorial takes about a minute. You can also find it under the ? button."
	offer_dialog.dialog_autowrap = true
	offer_dialog.size = Vector2i(480, 220)
	offer_dialog.ok_button_text = "Play the tutorial"
	offer_dialog.cancel_button_text = "Not now"
	offer_dialog.confirmed.connect(start)
	main.add_child(offer_dialog)

# Only free play can make way for it: not a run, or an online game.
func can_start() -> bool:
	return not (active or main.puzzle.active or main.run_mode.is_active() or main.multiplayer_enabled or Multiplayer.is_busy())

# Offer it, once, to someone who hasn't played before.
func offer() -> void:
	var profile: Profile = main.run_mode.profile
	if profile.tutorial_seen or not can_start():
		return
	if profile.runs_started > 0 or profile.has_saved_run() or not profile.free_play.is_empty():
		return
	profile.tutorial_seen = true
	profile.save()
	main.layout.popup(offer_dialog)

func start() -> void:
	if not can_start():
		return
	_before = {"settings": main._capture_settings(), "position": main._position(), "undo": main._undo.duplicate(),
		"first": main.first_player, "before_notakto": main._before_notakto}
	active = true
	main._apply_settings(_classic({"win_mode": Main.WinMode.POINTS, "points_target": TARGET,
		"bonus_mode": Main.BonusMode.OFF}))
	main.status_label.visible = false
	panel.visible = true
	_begin(0)

# Leave, finished or not, and go back to the game there was.
func stop() -> void:
	if not active:
		return
	active = false
	panel.visible = false
	main.status_label.visible = true
	for arrow in main._arrow_buttons().values():
		_mark_arrow(arrow, false)
	main._apply_settings(_before["settings"])
	main.first_player = _before["first"]
	main._before_notakto = _before["before_notakto"]
	main._undo = _before["undo"]
	main._restore_position(_before["position"])
	_before = {}
	main._maybe_schedule_ai()

# The Classic preset against the Easy computer, with `changes`.
func _classic(changes: Dictionary = {}) -> Dictionary:
	var settings: Dictionary = main.new_game._preset_settings(GamePresets.LIST[0])
	settings.merge({"ai_level": Main.Opponent.EASY, "your_side": 1, "starter": 1})
	settings.merge(changes, true)
	return settings

func _begin(at: int) -> void:
	_step = at
	_done = false
	var step: Dictionary = STEPS[at]
	if step.has("board"):
		var position := main._position()
		position["board"] = step["board"].duplicate()
		position["stars"] = {}
		for cell in step.get("stars", []):
			position["stars"][cell] = true
		position["player"] = 1
		position["note"] = ""
		position["shifts"] = {1: step["arrows"], 2: 0}
		position["points"] = {1: step["points"], 2: 0}
		position["claimed"] = {1: {}, 2: {}}
		main._restore_position(position)
	if step.has("reply"):
		main._ai_acting = true
		main._on_cell_pressed(step["reply"])
		main._ai_acting = false
	_show()

func _on_next_pressed() -> void:
	if _step + 1 < STEPS.size():
		_begin(_step + 1)
		return
	# Finished: straight into a real game, set up as Start Game would.
	stop()
	main.new_game._fill_dialog(_classic())
	main.new_game._on_start_game_pressed()

# Whether a click on `index` isn't what's being asked for. O's reply always is.
func blocks_cell(index: int) -> bool:
	if not active or main._ai_acting:
		return false
	return _done or not STEPS[_step].get("cells", []).has(index)

func blocks_shift(direction: String) -> bool:
	return active and (_done or STEPS[_step].get("arrow", "") != direction)

# A move has just been played. Only the one asked for gets that far.
func on_moved() -> void:
	if not active or main._ai_acting or _done:
		return
	_done = true
	_show()

func _show() -> void:
	var step: Dictionary = STEPS[_step]
	var last := _step == STEPS.size() - 1
	text_label.text = step["done" if _done else "ask"]
	step_label.text = Lang.t("Tutorial: %d of %d", [_step + 1, STEPS.size()])
	quit_button.text = "Done" if last and _done else "Quit"
	next_button.text = "Play a real game" if last else "Next"
	next_button.visible = _done
	sync_controls()
	# The mouse may still be on the arrow just pressed.
	main._refresh_preview()

# Point out the move being asked for, and close the arrows that aren't it. Main
# calls this whenever it has set the arrows itself.
func sync_controls() -> void:
	if not active:
		return
	for i in range(main.cells.size()):
		if main.board[i] == 0:
			main.cells[i].set_target(not blocks_cell(i), 1)
	var arrows := main._arrow_buttons()
	for direction in arrows:
		arrows[direction].disabled = blocks_shift(direction)
		_mark_arrow(arrows[direction], not blocks_shift(direction))

func _mark_arrow(arrow: Button, on: bool) -> void:
	for state in ["normal", "hover"]:
		if not on:
			arrow.remove_theme_stylebox_override(state)
			continue
		var style := StyleBoxFlat.new()
		style.bg_color = Main.CellScript.COLOR_HOVER if state == "hover" else Main.CellScript.COLOR_BG
		style.border_color = Main.CellScript.color_x
		style.set_border_width_all(3)
		style.set_corner_radius_all(6)
		arrow.add_theme_stylebox_override(state, style)
