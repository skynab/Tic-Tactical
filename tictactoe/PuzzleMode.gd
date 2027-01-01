class_name PuzzleMode
extends Node

# Plays the puzzles (Puzzles.LIST and the daily one) on the real board through the real handlers:
# you're X, it's always your turn, and you've a few moves to reach the points.
# Undo works as usual. The game you were in the middle of comes back when you
# leave.
#
# Main owns one, asks it which moves are allowed (`blocks`), and tells it when
# one has been made (`on_moved`) or taken back (`on_undone`).

const COLUMNS := 6

var main: Main
var active := false
var panel: PanelContainer
var text_label: Label
var moves_label: Label
var hint_button: Button
var next_button: Button
var dialog: AcceptDialog
var dialog_text: Label
var dialog_grid: GridContainer
var daily_button: Button
# The puzzle being played, and where it is in Puzzles.LIST: -1 for a daily one,
# which has a "day".
var _puzzle: Dictionary = {}
var _at := 0
# The moves made so far: cells and arrows, as in a puzzle's solution.
var _line: Array = []
# The game to go back to.
var _before: Dictionary = {}

func setup(board_owner: Main) -> void:
	main = board_owner
	# Like the tutorial's, the panel takes the status line's place.
	panel = PanelContainer.new()
	panel.name = "PuzzlePanel"
	panel.visible = false
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.17, 0.15, 0.24)
	style.border_color = Color(0.6, 0.48, 1.0)
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	panel.add_child(box)
	text_label = Label.new()
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text_label.custom_minimum_size = Vector2(440, 54)
	text_label.add_theme_font_size_override("font_size", 17)
	box.add_child(text_label)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	moves_label = Label.new()
	moves_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	moves_label.add_theme_font_size_override("font_size", 17)
	moves_label.add_theme_color_override("font_color", Main.CellScript.color_x)
	row.add_child(moves_label)
	_add_button(row, "Leave", stop)
	_add_button(row, "List", open_list)
	hint_button = _add_button(row, "Hint", show_hint)
	next_button = _add_button(row, "Restart", _on_next_pressed)
	var status: Node = main.status_label
	status.get_parent().add_child(panel)
	status.get_parent().move_child(panel, status.get_index() + 1)

	dialog = AcceptDialog.new()
	dialog.name = "PuzzleDialog"
	dialog.title = "Puzzles"
	dialog.ok_button_text = "Close"
	dialog.size = Vector2i(520, 0)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 12)
	dialog.add_child(list)
	dialog_text = Label.new()
	dialog_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialog_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dialog_text.custom_minimum_size.x = 440
	dialog_text.add_theme_font_size_override("font_size", 17)
	list.add_child(dialog_text)
	daily_button = Button.new()
	daily_button.name = "DailyPuzzleButton"
	daily_button.custom_minimum_size.y = 52
	daily_button.add_theme_font_size_override("font_size", 20)
	daily_button.pressed.connect(func():
		dialog.hide()
		start_daily())
	list.add_child(daily_button)
	dialog_grid = GridContainer.new()
	dialog_grid.columns = COLUMNS
	dialog_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	list.add_child(dialog_grid)
	for i in range(Puzzles.LIST.size()):
		var button := Button.new()
		button.custom_minimum_size = Vector2(74, 56)
		button.tooltip_text = Puzzles.LIST[i]["name"]
		button.pressed.connect(_on_picked.bind(i))
		dialog_grid.add_child(button)
	main.add_child(dialog)

func _add_button(row: Container, text: String, on_press: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(70, ScreenLayout.TOUCH_HEIGHT)
	button.add_theme_font_size_override("font_size", 17)
	button.pressed.connect(on_press)
	row.add_child(button)
	return button

# Only free play can make way for puzzles: not a run, or an online game.
func can_start() -> bool:
	return active or main.tutorial.can_start()

func open_list() -> void:
	var solved: Array = main.run_mode.profile.puzzles
	dialog_text.text = Lang.t("Reach the points in the moves you're given. You're X, and O never moves.\nSolved %d of %d.", [
		Puzzles.LIST.filter(func(p): return solved.has(p["name"])).size(), Puzzles.LIST.size()])
	var today := RunState.today_key()
	var days: int = main.run_mode.profile.puzzle_streak(today)
	var daily_done: bool = main.run_mode.profile.daily_puzzles.has(today)
	daily_button.text = Lang.t("Today's puzzle ✓") if daily_done else Lang.t("Today's puzzle")
	if days > 0:
		daily_button.text += Lang.t(" · Streak: %d day%s", [days, "" if days == 1 else "s"])
	_color_done(daily_button, daily_done)
	for i in range(dialog_grid.get_child_count()):
		var button: Button = dialog_grid.get_child(i)
		var done := solved.has(Puzzles.LIST[i]["name"])
		button.text = "%d ✓" % (i + 1) if done else str(i + 1)
		button.add_theme_font_size_override("font_size", 22)
		_color_done(button, done)
	main.layout.popup(dialog)

func _color_done(button: Button, done: bool) -> void:
	for state in ["font_color", "font_hover_color"]:
		button.add_theme_color_override(state, Color(1.0, 0.85, 0.35) if done else Color.WHITE)

func _on_picked(at: int) -> void:
	dialog.hide()
	start(at)

func start(at: int) -> void:
	_start(Puzzles.LIST[at], at)

# The puzzle for `day`, or today's.
func start_daily(day := RunState.today_key()) -> void:
	_start(DailyPuzzles.for_day(day), -1)

func _start(puzzle: Dictionary, at: int) -> void:
	if not can_start():
		return
	if not active:
		_before = {"settings": main._capture_settings(), "position": main._position(), "undo": main._undo.duplicate(),
			"first": main.first_player, "before_notakto": main._before_notakto}
	active = true
	_at = at
	_puzzle = puzzle
	_line = []
	# Only your shapes count.
	main.run_mode.round_shape_configs = {1: Puzzles.config_of(puzzle), 2: {}}
	var settings: Dictionary = main.new_game._preset_settings({"rows": puzzle["board"].size(), "cols": Puzzles.cols(puzzle),
		"k": puzzle["k"], "arrows": puzzle["arrows"], "stars": "off", "target": puzzle["goal"], "shapes": puzzle["shapes"]})
	settings.merge({"ai_level": Main.Opponent.HUMAN, "your_side": 1, "starter": 1})
	main._apply_settings(settings)
	var position := main._position()
	position["board"] = Puzzles.board_of(puzzle)
	position["tiles"] = Puzzles.tiles_of(puzzle)
	position["shifts"] = {1: puzzle["arrows"], 2: 0}
	main._restore_position(position)
	main.status_label.visible = false
	panel.visible = true
	_show_o(false)
	main.layout.sync_run()
	_show()
	main.layout.queue_fit()

# Leave, and go back to the game there was.
func stop() -> void:
	if not active:
		return
	active = false
	_clear_hint()
	panel.visible = false
	main.status_label.visible = true
	_show_o(true)
	main.layout.sync_run()
	main.run_mode.round_shape_configs = {}
	main._apply_settings(_before["settings"])
	main.first_player = _before["first"]
	main._before_notakto = _before["before_notakto"]
	main._undo = _before["undo"]
	main._restore_position(_before["position"])
	main._refresh_undo()
	_before = {}
	main.layout.queue_fit()
	main._maybe_schedule_ai()

# O takes no part, so its half of the turn row goes.
func _show_o(on: bool) -> void:
	main.turn_o_box.visible = on
	var stats: Node = main.turn_o_box.get_parent().get_node_or_null("StatsO")
	if stats != null:
		stats.visible = on

func moves_left() -> int:
	return int(_puzzle["moves"]) - _line.size()

func is_solved() -> bool:
	return active and int(main.round_points.get(1, 0)) >= int(_puzzle["goal"])

# Out of moves: nothing more to play, but Undo and Restart.
func blocks() -> bool:
	return active and moves_left() <= 0

# `move` is the cell just played on, or the arrow just pressed.
func on_moved(move: Variant) -> void:
	if not active:
		return
	_line.append(move)
	_clear_hint()
	if is_solved():
		var profile: Profile = main.run_mode.profile
		var won := ["first_puzzle"]
		if _at < 0:
			profile.daily_puzzles[_puzzle["day"]] = true
			profile.save()
			if profile.puzzle_streak(_puzzle["day"]) >= 7:
				won.append("puzzle_week")
		elif not profile.puzzles.has(_puzzle["name"]):
			profile.puzzles.append(_puzzle["name"])
			profile.save()
		if Puzzles.LIST.all(func(p): return profile.puzzles.has(p["name"])):
			won.append("all_puzzles")
		main.achievements.earn(won)
	_show()

func on_undone() -> void:
	if active:
		_line.pop_back()
		_clear_hint()
		_show()

# Point out the next move of the solution, from the start again if you've left it.
func show_hint() -> void:
	if not active or is_solved():
		return
	var solution: Array = _puzzle["solution"]
	if _line.size() >= solution.size() or _line != solution.slice(0, _line.size()):
		_start(_puzzle, _at)
	_clear_hint()
	var move: Variant = solution[_line.size()]
	if move is String:
		main.tutorial._mark_arrow(main._arrow_buttons()[move], true)
	else:
		main.cells[int(move)].set_target(true, 1)

func _clear_hint() -> void:
	for arrow in main._arrow_buttons().values():
		main.tutorial._mark_arrow(arrow, false)
	for i in range(main.cells.size()):
		if main.board[i] == 0 and not main.game_over:
			main.cells[i].set_target(false, 1)

func _on_next_pressed() -> void:
	if not is_solved():
		_start(_puzzle, _at)
		return
	# The next one you haven't solved, or the list once you have them all.
	var solved: Array = main.run_mode.profile.puzzles
	for step in range(1, Puzzles.LIST.size() + 1):
		var at := (_at + step) % Puzzles.LIST.size()
		if not solved.has(Puzzles.LIST[at]["name"]):
			start(at)
			return
	open_list()

func _show() -> void:
	var puzzle := _puzzle
	var left := moves_left()
	var solved := is_solved()
	var goal := Lang.t("%d. %s: score %d points in %d moves. ", [_at + 1, puzzle["name"], puzzle["goal"], puzzle["moves"]]) if _at >= 0 \
		else Lang.t("Daily puzzle: score %d points in %d moves. ", [puzzle["goal"], puzzle["moves"]])
	goal += Lang.t("One can be an arrow.") if puzzle["arrows"] == 1 else Lang.t("Up to %d can be arrows.", puzzle["arrows"])
	if solved:
		text_label.text = Lang.t("Solved! That's all %d points.", main.round_points[1])
		if _at < 0:
			var days: int = main.run_mode.profile.puzzle_streak(puzzle["day"])
			text_label.text += Lang.t(" Streak: %d day%s. There's another tomorrow.", [days, "" if days == 1 else "s"])
	elif left <= 0 or main.game_over:
		text_label.text = Lang.t("Out of moves, with %d of the %d points. Undo, or start again.", [main.round_points[1], puzzle["goal"]])
	else:
		text_label.text = goal
	moves_label.text = "" if solved else Lang.t("%d move%s left", [left, "" if left == 1 else "s"])
	hint_button.visible = not solved
	next_button.text = "Next" if solved else "Restart"
	for arrow in main._arrow_buttons().values():
		arrow.disabled = arrow.disabled or left <= 0
	main._refresh_preview()
