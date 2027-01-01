class_name Keyboard
extends Node

# Playing without a mouse. The board has a cursor, which is simply the cell
# with the keyboard focus, so Enter and Space press it as Godot always does.
#
#   arrow keys       move the cursor; past the board's edge they land on the
#                    arrow button there, which previews its shift
#   Shift + arrow    press that arrow button straight away
#   1 to 9           use an item
#   Ctrl+Z or U      undo
#   N, M, S, H or ?  New Game, the run's map, Settings, How to play
#   Escape           put an aimed item away, or close the map
#
# Everything goes through the buttons' own `pressed`, so a key can't do what a
# click couldn't. Dialogs are windows of their own and get their keys first.

const STEPS := {
	KEY_UP: ["up", Vector2i(0, -1)],
	KEY_DOWN: ["down", Vector2i(0, 1)],
	KEY_LEFT: ["left", Vector2i(-1, 0)],
	KEY_RIGHT: ["right", Vector2i(1, 0)],
}

var main: Main
var new_game_button: Button
# Where the cursor is, or was before the focus went elsewhere. -1 on a new board.
var cursor := -1

func setup(board_owner: Main) -> void:
	main = board_owner
	# ScreenLayout moves the buttons about later on.
	new_game_button = main.get_node("VBox/ButtonRow/RestartButton")
	var arrows := main._arrow_buttons()
	for direction in arrows:
		arrows[direction].focus_exited.connect(main._on_arrow_unhovered.bind(direction))

# The cells have been replaced.
func on_new_board() -> void:
	cursor = -1

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and _takes_keys() and _press(event):
		get_viewport().set_input_as_handled()

# Not while a dialog is up, or someone is typing a room code.
func _takes_keys() -> bool:
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return false
	return not is_dialog_open()

func is_dialog_open() -> bool:
	for window in get_viewport().get_embedded_subwindows():
		if window is AcceptDialog and window.visible:
			return true
	return false

# Act on a key. False when it isn't one of ours.
func _press(event: InputEventKey) -> bool:
	var map_open: bool = main.run_mode.between.map_overlay.visible
	var plain := not (event.ctrl_pressed or event.alt_pressed or event.meta_pressed)
	if STEPS.has(event.keycode) and plain:
		if map_open or not event.shift_pressed:
			step(STEPS[event.keycode][0])
		elif not event.echo:
			click(main._arrow_buttons()[STEPS[event.keycode][0]])
		return true
	if event.echo:
		return false
	if event.keycode == KEY_Z and event.is_command_or_control_pressed() and not event.shift_pressed:
		return not map_open and click(main.undo_button)
	if not plain:
		return false
	if event.keycode == KEY_ESCAPE:
		return click(main.run_mode.between.map_close_button) if map_open else main.run_mode.item_bar.put_item_away()
	if event.keycode == KEY_M:
		return click(main.run_mode.between.map_close_button if map_open else main.run_mode.between.run_map_button)
	if map_open:
		return false
	if event.keycode >= KEY_1 and event.keycode <= KEY_9:
		return _use_item(event.keycode - KEY_1)
	if event.keycode == KEY_U:
		return click(main.undo_button)
	if event.keycode == KEY_N:
		return click(new_game_button)
	if event.keycode == KEY_B:
		return _toggle(main.size_button)
	if event.keycode == KEY_S:
		return click(main.settings_button)
	if event.keycode == KEY_H or event.unicode == 63: # "?", wherever the layout has it
		return click(main.help_button)
	return false

# Move the cursor one step, or go on to the next stop if the map's open.
func step(direction: String) -> void:
	if main.run_mode.between.map_overlay.visible:
		_move_on_map(1 if direction in ["right", "down"] else -1)
		return
	for entry in STEPS.values():
		if entry[0] == direction:
			_move(direction, entry[1])

func _toggle(button: BaseButton) -> bool:
	button.button_pressed = not button.button_pressed
	return true

func click(button: BaseButton) -> bool:
	if not button.is_visible_in_tree() or button.disabled:
		return false
	button.pressed.emit()
	return true

func item_buttons() -> Array:
	return main.run_mode.item_bar.items_row.get_children().filter(func(c): return c is Button and c.is_visible_in_tree())

func _use_item(at: int) -> bool:
	var items := item_buttons()
	return at < items.size() and click(items[at])

# Move the cursor one step, over any gaps in the board.
func _move(direction: String, step: Vector2i) -> void:
	var focus := get_viewport().gui_get_focus_owner()
	var arrows := main._arrow_buttons()
	var on_arrow = arrows.find_key(focus) if focus != null else null
	if focus in main.cells:
		cursor = main.cells.find(focus)
	elif on_arrow == null or cursor < 0:
		# The first key only shows where the cursor is.
		_focus_cell(cursor if cursor >= 0 else _first_cell())
		return
	elif on_arrow != null:
		# Back onto the board, or stay put.
		if STEPS.values().any(func(s): return s[0] == on_arrow and s[1] == -step):
			_focus_cell(cursor)
		return
	var at := Vector2i(cursor % main.grid_cols, cursor / main.grid_cols) + step
	while Rect2i(0, 0, main.grid_cols, main.grid_rows).has_point(at):
		var index := at.y * main.grid_cols + at.x
		if not _is_gap(index):
			_focus_cell(index)
			return
		at += step
	var arrow: Button = arrows[direction]
	if arrow.is_visible_in_tree() and not arrow.disabled:
		arrow.grab_focus()
		main.preview_from_keyboard(direction)

func _focus_cell(index: int) -> void:
	if index < 0:
		return
	cursor = index
	main.cells[index].grab_focus()
	main.preview_cell_from_keyboard(index)

func _is_gap(index: int) -> bool:
	return GameLogic.tile_at(main.tiles, index) == GameLogic.TILE_VOID

# The middle of the board, or the nearest cell to it that's there.
func _first_cell() -> int:
	var middle := Vector2i((main.grid_cols - 1) / 2, (main.grid_rows - 1) / 2)
	var best := -1
	var nearest := INF
	for i in range(main.cells.size()):
		var away := Vector2i(i % main.grid_cols, i / main.grid_cols).distance_squared_to(middle)
		if not _is_gap(i) and away < nearest:
			nearest = away
			best = i
	return best

# Go round the stops you can pick on the map.
func _move_on_map(by: int) -> void:
	var stops: Array = []
	for row in main.run_mode.between.map_road.stops:
		stops.append_array(row.filter(func(icon): return icon.state == "open"))
	if main.run_mode.between.map_close_button.visible:
		stops.append(main.run_mode.between.map_close_button)
	if stops.is_empty():
		return
	var at := stops.find(get_viewport().gui_get_focus_owner())
	stops[0 if at < 0 else posmod(at + by, stops.size())].grab_focus()
